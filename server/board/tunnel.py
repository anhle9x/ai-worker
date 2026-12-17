# Tunnel: admins' computers join the server's tunnel (the Tunnel server, set up by tunnel-server.sh) without anyone running a command.
# An admin makes a one-time invite on /admin for one of their paired menu bar computers; the computer gets it through /mini/state,
# its tunnel service sends only its public key with the invite to /tunnel/enroll, and gets back an address and the server's lines.
# The web process never touches the tunnel: it writes the wanted peers to DATA_DIR/tunnel/peers, and the Tunnel server
# (aiw-tunnel server, the service ai-worker-tunnel-server) applies them to its own range of addresses only, and reports the server's
# public key, port and last handshakes in TUNNEL_STATUS. A server still on the setup from before 0.71.0 has the root service
# tunnel-peers.sh doing the same, with the same files; server_status reads whichever of the two is running.
# Tunnel: máy của quản trị vào đường hầm của máy chủ (máy chủ Tunnel, do tunnel-server.sh dựng) mà không ai phải chạy lệnh.
# Quản trị tạo một mã mời dùng một lần trên /admin cho một máy thanh menu đã ghép của mình; máy nhận mã qua /mini/state,
# dịch vụ đường hầm của máy chỉ gửi khoá công khai kèm mã tới /tunnel/enroll, và nhận lại một địa chỉ cùng các dòng của máy chủ.
# Tiến trình web không bao giờ đụng đường hầm: nó ghi các peer mong muốn vào DATA_DIR/tunnel/peers, và máy chủ Tunnel
# (aiw-tunnel server, dịch vụ ai-worker-tunnel-server) áp chúng chỉ vào dải địa chỉ riêng của nó, rồi báo khoá công khai, cổng và lần
# bắt tay gần nhất của máy chủ trong TUNNEL_STATUS. Máy chủ còn ở cách dựng trước 0.71.0 có dịch vụ root tunnel-peers.sh làm cùng việc,
# với cùng các file; server_status đọc bên nào đang chạy.
import base64
import ipaddress
import json
import os
import re
import secrets
import socket
import threading

from board import settings
from board.db import data_db
from board.stores import DocumentStore, sha256_hex

# the range the Tunnel server takes from the board; tunnel-server.sh hands out the lowest free numbers from .2 to .127, so the two never meet
# dải máy chủ Tunnel nhận từ bảng; tunnel-server.sh cấp số trống nhỏ nhất từ .2 tới .127, nên hai bên không bao giờ gặp nhau
NET = "10.99.0."
FIRST, LAST = 128, 254
# admins' and managers' computers (invites) take .128 to .191; staff computers (the Windows package with Tunnel) take .192 to .254.
# The board lets the staff part reach only what a staff computer needs (webhook.py, staff_gate), whatever Caddy and OFFICE_NETS say
# of the whole /24, and the server's firewall keeps it to the board and the Viewer ports (docs/INSTALL.md)
# máy quản trị và quản lý (mã mời) lấy .128 tới .191; máy nhân viên (gói Windows kèm Tunnel) lấy .192 tới .254.
# Bảng chỉ cho phần nhân viên tới những gì máy nhân viên cần (webhook.py, staff_gate), dù Caddy và OFFICE_NETS nói gì về cả /24,
# và tường lửa của máy chủ giữ nó ở bảng và các cổng Viewer (docs/INSTALL.vi.md)
ADMIN_LAST = 191
STAFF_FIRST = 192
STAFF_NET = ipaddress.ip_network("10.99.0.192/26")
# at most this many computers in all; the Tunnel server holds its own ceiling (packaging/tunnel/server.go boardMax) and does not trust this one
# tối đa bấy nhiêu máy tất cả; máy chủ Tunnel giữ trần riêng của nó (packaging/tunnel/server.go boardMax), không tin con số này
MAX_DEVICES = 64
INVITE_SECONDS = 15 * 60
# a staff place downloaded again under the same name within this time, and never connected, is reused (make_staff)
# chỗ nhân viên được tải lại cùng tên trong khoảng này, mà chưa từng kết nối, thì được dùng lại (make_staff)
REDO_SECONDS = 24 * 3600
# the status is written every few seconds (each minute on the older setup): older than this, the service is taken as not running
# trạng thái được ghi mỗi vài giây (mỗi phút ở cách dựng cũ): cũ hơn mức này thì coi như dịch vụ không chạy
STATUS_FRESH_SECONDS = 5 * 60
KEY = re.compile(r"^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$")

STORE = DocumentStore(data_db(), "tunnel")


def peers_path() -> str:
    return os.path.join(settings.DATA_DIR, "tunnel", "peers")


# where each kind of server writes its state: the Tunnel server, then the setup from before 0.71.0
# nơi mỗi kiểu máy chủ ghi trạng thái: máy chủ Tunnel, rồi cách dựng trước 0.71.0
STATUS_PLACES = ("/run/ai-worker-tunnel-server/status", "/run/ai-worker-tunnel-peers/status")


def _read_status(path: str, now: float) -> dict:
    try:
        with open(path) as f:
            s = json.load(f)
    except (OSError, ValueError):
        return {}
    if not isinstance(s, dict) or not KEY.match(str(s.get("publicKey", ""))) or not isinstance(s.get("port"), int):
        return {}
    try:
        at = float(s.get("at", 0))
    except (TypeError, ValueError):
        return {}
    if now - at > STATUS_FRESH_SECONDS:
        return {}
    return s


def server_status(now: float) -> dict:
    """What the Tunnel server last wrote, or {} when it is missing, unreadable or stale. TUNNEL_STATUS first, then the other known
    place, so the board follows a server switched to the Tunnel server program, or back, without a change to its settings.
    Những gì máy chủ Tunnel ghi gần nhất, hoặc {} khi thiếu, không đọc được hay đã cũ. TUNNEL_STATUS trước, rồi chỗ đã biết còn lại,
    để bảng theo được máy chủ đã chuyển sang chương trình máy chủ Tunnel, hay quay lại, mà không phải sửa cấu hình."""
    for path in dict.fromkeys((settings.TUNNEL_STATUS,) + STATUS_PLACES):
        s = _read_status(path, now)
        if s:
            return s
    return {}


def ready(now: float) -> bool:
    return bool(server_status(now))


def _live(d: dict, now: float) -> dict:
    """Drop invites past their time; the edit is kept only if the caller writes.
    Bỏ các mã mời đã hết giờ; chỉ giữ thay đổi khi bên gọi ghi lại."""
    d["invites"] = {h: i for h, i in (d.get("invites") or {}).items() if i.get("expiresAt", 0) > now}
    d.setdefault("devices", {})
    return d


def write_peers(devices: dict) -> None:
    """The file the Tunnel server reads: one line per computer, address then public key, replaced whole; mode 640, for the group the
    Tunnel server's user is in.
    File máy chủ Tunnel đọc: mỗi máy một dòng, địa chỉ rồi khoá công khai, thay nguyên file; quyền 640, cho nhóm mà người dùng của máy
    chủ Tunnel ở trong."""
    path = peers_path()
    os.makedirs(os.path.dirname(path), mode=0o750, exist_ok=True)
    text = "".join("%s %s\n" % (v["address"], v["publicKey"]) for v in sorted(devices.values(), key=lambda v: v["address"]))
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(text)
    os.chmod(tmp, 0o640)
    os.replace(tmp, path)


def invite(tv_id: str, name: str, by: str, now: float) -> dict:
    """A one-time invite for one paired computer; an older invite for the same computer is replaced. The code is kept until the computer
    has fetched it once (it has to be handed over), and only its hash after that.
    Mã mời dùng một lần cho một máy đã ghép; mã cũ hơn cho cùng máy bị thay. Mã được giữ tới khi máy lấy một lần (vì phải trao đi),
    sau đó chỉ giữ bản băm."""
    name = re.sub(r"\s+", " ", str(name or "")).strip()[:40]
    if not name:
        raise ValueError("name")
    code = secrets.token_urlsafe(18)

    def edit(d):
        _live(d, now)
        if len(d["devices"]) >= MAX_DEVICES:
            raise ValueError("full")
        d["invites"] = {h: i for h, i in d["invites"].items() if i["tv"] != tv_id}
        d["invites"][sha256_hex(code)] = {"tv": tv_id, "name": name, "by": by, "createdAt": int(now * 1000),
                                          "expiresAt": now + INVITE_SECONDS, "code": code}
    STORE.mutate(edit)
    return {"code": code, "expiresAt": int((now + INVITE_SECONDS) * 1000)}


def pending_for(tv_id: str, now: float) -> str:
    """The invite waiting for this computer, handed out once: after this call only its hash is left.
    Mã mời đang chờ máy này, trao một lần: sau lần gọi này chỉ còn bản băm."""
    if not tv_id or not any(i["tv"] == tv_id and i.get("code") and i["expiresAt"] > now for i in (STORE.d.get("invites") or {}).values()):
        return ""

    def edit(d):
        _live(d, now)
        for i in d["invites"].values():
            if i["tv"] == tv_id and i.get("code"):
                return i.pop("code")
        return ""
    return STORE.mutate(edit)


def enroll(code: str, public_key: str, board_ip: str, now: float) -> tuple:
    """Spend an invite: (device record, the lines for the computer). A device the same computer enrolled before is replaced.
    ValueError("invite") when the code is unknown or used,
    ValueError("key") for a malformed key or one already in use, ValueError("full"), ValueError("not-ready").
    Dùng một mã mời: (bản ghi thiết bị, các dòng cho máy). Thiết bị mà cùng máy đã ghép trước đó bị thay.
    ValueError("invite") khi mã lạ hay đã dùng, ValueError("key") khi khoá
    sai dạng hay đã có, ValueError("full"), ValueError("not-ready")."""
    status = server_status(now)
    if not status:
        raise ValueError("not-ready")
    if not isinstance(code, str) or not 16 <= len(code) <= 64:
        raise ValueError("invite")
    if not isinstance(public_key, str) or not KEY.match(public_key) or public_key == status["publicKey"]:
        raise ValueError("key")
    h = sha256_hex(code)

    def edit(d):
        _live(d, now)
        inv = d["invites"].pop(h, None)
        if not inv:
            raise ValueError("invite")
        # the same computer enrolling again (reinstalled, so a new key): its old key can no longer connect, so the new one takes its place
        # cùng một máy ghép lại (cài lại nên có khoá mới): khoá cũ không kết nối được nữa, nên khoá mới thế chỗ
        for old in [k for k, v in d["devices"].items() if inv.get("tv") and v.get("tv") == inv["tv"]]:
            d["devices"].pop(old)
        if any(v["publicKey"] == public_key for v in d["devices"].values()) or public_key in (status.get("otherKeys") or []):
            raise ValueError("key")
        if len(d["devices"]) >= MAX_DEVICES:
            raise ValueError("full")
        used = {v["address"] for v in d["devices"].values()}
        free = next((NET + str(n) for n in range(FIRST, ADMIN_LAST + 1) if NET + str(n) not in used), "")
        if not free:
            raise ValueError("full")
        dev_id = secrets.token_hex(6)
        d["devices"][dev_id] = {"name": inv["name"], "address": free, "publicKey": public_key, "tv": inv["tv"], "by": inv["by"],
                                "createdAt": int(now * 1000)}
        write_peers(d["devices"])
        return dict(d["devices"][dev_id], id=dev_id)
    dev = STORE.mutate(edit)
    lines = {"address": dev["address"] + "/32", "serverKey": status["publicKey"], "endpoint": "%s:%d" % (board_ip, status["port"]),
             "allowedIPs": board_ip + "/32", "keepalive": 25}
    return dev, lines


def revoke(dev_id: str) -> str:
    """Take one computer out; the Tunnel server removes it within seconds. Returns its name.
    Gỡ một máy; máy chủ Tunnel gỡ nó trong vài giây. Trả tên của nó."""
    def edit(d):
        d.setdefault("devices", {})
        dev = d["devices"].pop(dev_id, None)
        if not dev:
            raise ValueError("unknown device")
        write_peers(d["devices"])
        return dev["name"]
    return STORE.mutate(edit)


# X25519 (RFC 7748), for the keys of a staff computer made on the server: the standard library has no such curve, and the server
# installs nothing else. Only a key pair is made with it, once per download; the Tunnel itself is the Go library's.
# X25519 (RFC 7748), cho khoá của máy nhân viên tạo trên máy chủ: thư viện chuẩn không có đường cong này, và máy chủ không cài thêm
# gì. Chỉ dùng để tạo một cặp khoá, mỗi lần tải một cặp; bản thân Tunnel là của thư viện Go.
_P = 2 ** 255 - 19
_A24 = 121665


def x25519(scalar: bytes, point: bytes) -> bytes:
    k = bytearray(scalar)
    k[0] &= 248
    k[31] = (k[31] & 127) | 64
    k = int.from_bytes(k, "little")
    u = int.from_bytes(point, "little") & ((1 << 255) - 1)
    x1, x2, z2, x3, z3, swap = u, 1, 0, u, 1, 0
    for t in reversed(range(255)):
        bit = (k >> t) & 1
        swap ^= bit
        if swap:
            x2, x3, z2, z3 = x3, x2, z3, z2
        swap = bit
        a, b = (x2 + z2) % _P, (x2 - z2) % _P
        aa, bb = a * a % _P, b * b % _P
        e = (aa - bb) % _P
        c, d = (x3 + z3) % _P, (x3 - z3) % _P
        da, cb = d * a % _P, c * b % _P
        x3, z3 = (da + cb) ** 2 % _P, x1 * (da - cb) ** 2 % _P
        x2, z2 = aa * bb % _P, e * (aa + _A24 * e) % _P
    if swap:
        x2, z2 = x3, z3
    return (x2 * pow(z2, _P - 2, _P) % _P).to_bytes(32, "little")


def new_key_pair() -> tuple:
    """(private, public), each 44 characters of base64 as the Tunnel config writes them.
    (riêng, công khai), mỗi khoá 44 ký tự base64 như cấu hình Tunnel ghi."""
    priv = bytearray(secrets.token_bytes(32))
    priv[0] &= 248
    priv[31] = (priv[31] & 127) | 64
    pub = x25519(bytes(priv), (9).to_bytes(32, "little"))
    return base64.b64encode(bytes(priv)).decode(), base64.b64encode(pub).decode()


def is_staff_ip(ip: str) -> bool:
    """Whether an address is one the board gives staff computers in Tunnel (.192 to .254).
    Địa chỉ có thuộc phần bảng cấp cho máy nhân viên trong Tunnel không (.192 tới .254)."""
    try:
        return ipaddress.ip_address(str(ip or "").strip()) in STAFF_NET
    except ValueError:
        return False


def make_staff(name: str, by: str, board_ip: str, now: float) -> tuple:
    """A staff computer's place in Tunnel, for the Windows package an admin downloads: the server makes the key pair, keeps only the
    public half, and returns (device record, the lines for the package, private key included). Whoever holds the package holds the
    key until an admin turns it off (the package's row in Paired devices and keys, or revoking the computer's own key). A second download
    for the same name, while the first never connected, takes back that place with a new key. ValueError("name"), ("full") or ("not-ready").
    Chỗ của một máy nhân viên trong Tunnel, cho gói Windows quản trị tải: máy chủ tạo cặp khoá, chỉ giữ nửa công khai, và trả
    (bản ghi thiết bị, các dòng cho gói, gồm cả khoá riêng). Ai cầm gói là cầm khoá tới khi quản trị tắt nó (dòng của gói ở Thiết bị và
    khoá đã ghép, hoặc thu hồi khoá riêng của máy). Tải lần nữa cho cùng tên khi gói đầu chưa từng kết nối thì lấy lại chỗ đó với khoá
    mới. ValueError("name"), ("full") hay ("not-ready")."""
    status = server_status(now)
    if not status or not board_ip:
        raise ValueError("not-ready")
    name = re.sub(r"\s+", " ", str(name or "")).strip()[:40]
    if not name:
        raise ValueError("name")
    priv, pub = new_key_pair()

    def edit(d):
        _live(d, now)
        # downloading again for the same name, while the earlier package never connected: the same place with a new key, so the
        # Admin page keeps one row and only the newest package works
        # tải lại cho cùng tên khi gói trước chưa từng kết nối: cùng chỗ với khoá mới, để trang Quản trị giữ một dòng và chỉ gói
        # mới nhất dùng được
        seen = status.get("handshakes") or {}
        again = next((k for k, v in d["devices"].items()
                      if v.get("staff") and v["name"].casefold() == name.casefold() and not v.get("device")
                      and not seen.get(v["publicKey"]) and now * 1000 - v.get("createdAt", 0) < REDO_SECONDS * 1000), "")
        if again:
            free, dev_id = d["devices"][again]["address"], again
        else:
            if len(d["devices"]) >= MAX_DEVICES:
                raise ValueError("full")
            used = {v["address"] for v in d["devices"].values()}
            free = next((NET + str(n) for n in range(STAFF_FIRST, LAST + 1) if NET + str(n) not in used), "")
            if not free:
                raise ValueError("full")
            dev_id = secrets.token_hex(6)
        d["devices"][dev_id] = {"name": name, "address": free, "publicKey": pub, "tv": "", "staff": True, "by": by,
                                "createdAt": int(now * 1000)}
        write_peers(d["devices"])
        return dict(d["devices"][dev_id], id=dev_id)
    dev = STORE.mutate(edit)
    lines = {"privateKey": priv, "address": dev["address"] + "/32", "serverKey": status["publicKey"],
             "endpoint": "%s:%d" % (board_ip, status["port"]), "allowedIPs": board_ip + "/32", "keepalive": 25}
    return dev, lines


def link_device(ip: str, device: str) -> None:
    """Note which computer (its device id on the board) sends through a staff place in Tunnel, so revoking that computer's own key
    turns its Tunnel off too, and its older places from an earlier install go. Written only when it changes.
    Ghi máy nào (mã thiết bị trên bảng) đang gửi qua một chỗ nhân viên trong Tunnel, để thu hồi khoá riêng của máy đó cũng tắt luôn
    Tunnel của nó, và các chỗ cũ từ lần cài trước bị gỡ. Chỉ ghi khi có thay đổi."""
    if not device or not is_staff_ip(ip):
        return
    if not any(v.get("staff") and v["address"] == ip and v.get("device") != device for v in (STORE.d.get("devices") or {}).values()):
        return

    def edit(d):
        devices = d.get("devices") or {}
        for v in devices.values():
            if v.get("staff") and v["address"] == ip:
                v["device"] = device
        # the computer was installed again from a newer package: its older places go, so it keeps one row and one way in
        # máy được cài lại bằng gói mới hơn: các chỗ cũ của nó bị gỡ, để nó còn một dòng và một đường vào
        old = [k for k, v in devices.items() if v.get("staff") and v.get("device") == device and v["address"] != ip]
        for k in old:
            del devices[k]
        if old:
            write_peers(devices)
    STORE.mutate(edit)


# what a staff computer's Tunnel says after each Viewer update round (packaging/tunnel/viewerupdate.go), shown on the Admin page
# những gì Tunnel của máy nhân viên báo sau mỗi vòng cập nhật Viewer (packaging/tunnel/viewerupdate.go), hiện trên trang Quản trị
VIEWER_RESULTS = frozenset(("installed", "current", "none", "waiting", "failed", "refused", "error", "no-viewer"))


def staff_place(ip: str) -> bool:
    """Whether a staff place in Tunnel holds this address: a request from it came through Tunnel with that place's key.
    Có chỗ nhân viên nào trong Tunnel giữ địa chỉ này không: yêu cầu từ nó đã đi qua Tunnel bằng khoá của chỗ đó."""
    ip = str(ip or "").strip()
    return is_staff_ip(ip) and any(v.get("staff") and v["address"] == ip for v in (STORE.d.get("devices") or {}).values())


def viewer_report(ip: str, state, now: float) -> bool:
    """Keep what a staff computer's Tunnel says about its AI Worker Viewer: the version it put in, the update's serial number, how the
    last round went and when. Anything else in the report is dropped. False when no staff place holds that address.
    Giữ những gì Tunnel của máy nhân viên báo về AI Worker Viewer của nó: số bản đã cài, số thứ tự bản cập nhật, vòng gần nhất ra sao
    và lúc nào. Mọi thứ khác trong báo cáo bị bỏ. False khi không chỗ nhân viên nào giữ địa chỉ đó."""
    if not staff_place(ip) or not isinstance(state, dict):
        return False
    ip = str(ip).strip()
    result = state.get("result") if state.get("result") in VIEWER_RESULTS else "error"
    version = state.get("version") if isinstance(state.get("version"), str) and re.fullmatch(r"[0-9]{1,4}(\.[0-9]{1,4}){1,3}(-[0-9]{1,4})?", state["version"]) else ""
    serial = state.get("serial") if isinstance(state.get("serial"), int) and 0 < state["serial"] < 10 ** 16 else 0
    detail = re.sub(r"[^ -~]", "", str(state.get("detail") or ""))[:160]

    def edit(d):
        for v in (d.get("devices") or {}).values():
            if v.get("staff") and v["address"] == ip:
                old = v.get("viewer") or {}
                # the version is known only when this computer installed it; a round with nothing new keeps the last one
                # số bản chỉ biết khi chính máy này cài; vòng không có gì mới giữ số bản trước
                installed = result == "installed" and version
                v["viewer"] = {"version": version if installed else old.get("version", ""), "serial": serial or old.get("serial", 0),
                               "result": result, "offered": version if not installed else "", "detail": detail, "at": int(now * 1000)}
                if installed:
                    v["viewer"]["installedAt"] = int(now * 1000)
                elif old.get("installedAt"):
                    v["viewer"]["installedAt"] = old["installedAt"]
    STORE.mutate(edit)
    return True


# what a staff computer's Tunnel says about its own updates (packaging/tunnel/tunnelupdate.go), shown in the Tunnel column of the Admin page
# những gì Tunnel của máy nhân viên báo về bản cập nhật của chính nó (packaging/tunnel/tunnelupdate.go), hiện ở cột Tunnel của trang Quản trị
TUNNEL_RESULTS = frozenset(("installed", "current", "none", "waiting", "installing", "confirming", "failed", "rolled-back", "refused", "error"))
VERSION = re.compile(r"[0-9]{1,4}(\.[0-9]{1,4}){1,3}(-[0-9]{1,4})?")


def tunnel_report(ip: str, state, now: float) -> bool:
    """Keep what a staff computer's Tunnel says about its own updates: the version it runs, the update offered, the serial installed, how
    the last round or step went and when. Anything else is dropped. False when no staff place holds that address.
    Giữ những gì Tunnel của máy nhân viên báo về bản cập nhật của chính nó: số bản đang chạy, bản cập nhật được đưa, số thứ tự đã cài, vòng
    hay bước gần nhất ra sao và lúc nào. Mọi thứ khác bị bỏ. False khi không chỗ nhân viên nào giữ địa chỉ đó."""
    if not staff_place(ip) or not isinstance(state, dict):
        return False
    ip = str(ip).strip()
    result = state.get("result") if state.get("result") in TUNNEL_RESULTS else "error"

    def version(key):
        v = state.get(key)
        return v if isinstance(v, str) and VERSION.fullmatch(v) else ""
    serial = state.get("serial") if isinstance(state.get("serial"), int) and 0 < state["serial"] < 10 ** 16 else 0
    detail = re.sub(r"[^ -~]", "", str(state.get("detail") or ""))[:160]

    def edit(d):
        for v in (d.get("devices") or {}).values():
            if v.get("staff") and v["address"] == ip:
                old = v.get("tunnelUpdate") or {}
                v["tunnelUpdate"] = {"version": version("version"), "offered": version("offered"), "serial": serial or old.get("serial", 0),
                                     "result": result, "detail": detail, "at": int(now * 1000)}
                if result == "installed":
                    v["tunnelUpdate"]["installedAt"] = int(now * 1000)
                elif old.get("installedAt"):
                    v["tunnelUpdate"]["installedAt"] = old["installedAt"]
    STORE.mutate(edit)
    return True


def may_take_update(ip: str, serial: int) -> bool:
    """Whether the staff computer at this address may fetch the Tunnel update with this serial: the computers an admin ticked to try it
    first always may; the others once an admin opened that update (or a later one) to every computer.
    Máy nhân viên ở địa chỉ này có được tải bản cập nhật Tunnel có số thứ tự này không: máy quản trị đã tích để thử trước thì luôn được;
    máy khác thì khi quản trị đã mở bản đó (hay bản sau nó) cho mọi máy."""
    ip = str(ip or "").strip()
    if int(STORE.d.get("tunnelRelease") or 0) >= serial:
        return True
    return any(v.get("staff") and v["address"] == ip and v.get("pilot") for v in (STORE.d.get("devices") or {}).values())


def set_pilot(dev_id: str, on: bool) -> str:
    """Tick or untick a staff place to try Tunnel updates first. Returns its name; ValueError when it is not a staff place.
    Tích hay bỏ tích một chỗ nhân viên để thử bản cập nhật Tunnel trước. Trả tên của nó; ValueError khi không phải chỗ nhân viên."""
    def edit(d):
        v = (d.get("devices") or {}).get(dev_id)
        if not v or not v.get("staff"):
            raise ValueError("unknown")
        if on:
            v["pilot"] = True
        else:
            v.pop("pilot", None)
        return v["name"]
    return STORE.mutate(edit)


def release_update(serial: int) -> None:
    """Open the Tunnel update with this serial, and every earlier one, to every staff computer. Never lowered.
    Mở bản cập nhật Tunnel có số thứ tự này, và mọi bản trước nó, cho mọi máy nhân viên. Không bao giờ hạ xuống."""
    def edit(d):
        d["tunnelRelease"] = max(int(d.get("tunnelRelease") or 0), int(serial))
    STORE.mutate(edit)


def leave(ip: str) -> str:
    """A staff computer takes its own place out when AI Worker is removed from it: it asks through Tunnel, so the address it comes from is
    the one its key holds, and it can only take out its own place. Returns the name taken out, or "" when that address holds no staff place.
    Máy nhân viên tự gỡ chỗ của mình khi AI Worker bị gỡ khỏi máy: nó hỏi qua Tunnel, nên địa chỉ nó gửi từ đúng là địa chỉ khoá của nó giữ,
    và nó chỉ gỡ được chỗ của chính mình. Trả tên đã gỡ, hoặc "" khi địa chỉ đó không giữ chỗ nhân viên nào."""
    if not is_staff_ip(ip):
        return ""
    ip = str(ip).strip()
    if not any(v.get("staff") and v["address"] == ip for v in (STORE.d.get("devices") or {}).values()):
        return ""

    def edit(d):
        d.setdefault("devices", {})
        names = [d["devices"].pop(k)["name"] for k in [k for k, v in d["devices"].items() if v.get("staff") and v["address"] == ip]]
        if names:
            write_peers(d["devices"])
        return names[0] if names else ""
    return STORE.mutate(edit)


def revoke_for_device(device: str) -> list:
    """Take out the staff places in Tunnel a computer sent through (link_device): its key was revoked or the computer deleted.
    Returns the names taken out.
    Gỡ các chỗ nhân viên trong Tunnel mà một máy đã gửi qua (link_device): khoá của nó bị thu hồi hay máy bị xoá. Trả tên các chỗ bị gỡ."""
    if not device or not any(v.get("device") == device for v in (STORE.d.get("devices") or {}).values()):
        return []

    def edit(d):
        d.setdefault("devices", {})
        names = [d["devices"].pop(k)["name"] for k in [k for k, v in d["devices"].items() if v.get("device") == device]]
        if names:
            write_peers(d["devices"])
        return names
    return STORE.mutate(edit)


def forget_missing(paired) -> list:
    """Take out the computers, and drop the invites, of menu bar rows that are no longer paired (revoked, or their account's sessions ended):
    unpairing a computer turns its Tunnel off too. Returns the names taken out.
    Gỡ các máy, và bỏ mã mời, của những dòng thanh menu không còn ghép (bị gỡ, hoặc tài khoản bị kết thúc phiên): gỡ ghép một máy là tắt
    luôn Tunnel của nó. Trả tên các máy bị gỡ."""
    def gone(x):
        return bool(x.get("tv")) and x["tv"] not in paired
    if not any(gone(x) for part in ("devices", "invites") for x in (STORE.d.get(part) or {}).values()):
        return []

    def edit(d):
        d.setdefault("devices", {})
        names = [d["devices"].pop(k)["name"] for k in [k for k, v in d["devices"].items() if gone(v)]]
        d["invites"] = {h: i for h, i in (d.get("invites") or {}).items() if not gone(i)}
        if names:
            write_peers(d["devices"])
        return names
    return STORE.mutate(edit)


def cancel_invite(tv_id: str, now: float) -> None:
    def edit(d):
        _live(d, now)
        d["invites"] = {h: i for h, i in d["invites"].items() if i["tv"] != tv_id}
    STORE.mutate(edit)


def admin_view(now: float) -> dict:
    """For /admin: whether Tunnel can work here, the computers in it with their last handshake, and the invites waiting.
    Never a code or a key: only the first 8 characters of a public key, to compare with the computer.
    Cho /admin: Tunnel có chạy được ở đây không, các máy đang trong đó kèm lần bắt tay gần nhất, và các mã mời đang chờ.
    Không bao giờ có mã hay khoá: chỉ 8 ký tự đầu của khoá công khai, để đối chiếu với máy."""
    status = server_status(now)
    seen = status.get("handshakes") or {}
    d = STORE.d
    devices = [{"id": k, "name": v["name"], "address": v["address"], "key": v["publicKey"][:8], "by": v["by"], "createdAt": v["createdAt"], "tv": v.get("tv", ""),
                "staff": bool(v.get("staff")), "device": v.get("device", ""), "lastHandshake": int(seen.get(v["publicKey"], 0)) * 1000 or None,
                "viewer": v.get("viewer") or None, "tunnelUpdate": v.get("tunnelUpdate") or None, "pilot": bool(v.get("pilot"))}
               for k, v in sorted((d.get("devices") or {}).items(), key=lambda kv: kv[1]["createdAt"])]
    # an invite the computer took is no longer news once that computer has connected after it was made (it already had Tunnel,
    # so it never spent the code): it stays out of the list until it runs out
    # mã mời máy đã nhận không còn gì để báo khi máy đó đã kết nối sau lúc tạo mã (máy đã có Tunnel nên không dùng tới mã):
    # không hiện nữa cho tới khi hết hạn
    connected = {}
    for v in devices:
        if v["tv"] and v["lastHandshake"]:
            connected[v["tv"]] = max(connected.get(v["tv"], 0), v["lastHandshake"])
    invites = [{"tv": i["tv"], "name": i["name"], "expiresAt": int(i["expiresAt"] * 1000), "fetched": not i.get("code")}
               for i in (d.get("invites") or {}).values()
               if i["expiresAt"] > now and not (not i.get("code") and connected.get(i["tv"], 0) >= i.get("createdAt", 0))]
    return {"ready": bool(status), "devices": devices, "invites": invites, "max": MAX_DEVICES, "release": int(d.get("tunnelRelease") or 0)}


def board_ip(host: str) -> str:
    """The IPv4 address the board's name points to: the computer sends its encrypted packets there and routes only it.
    Địa chỉ IPv4 mà tên của bảng trỏ tới: máy gửi gói mã hoá tới đó và chỉ route đúng địa chỉ đó."""
    if not host:
        return ""
    try:
        return socket.gethostbyname(host)
    except OSError:
        return ""


# what the Telegram chats of admins are told at the bot's next round (board/chat.py, tunnel_due): kept in memory only
# những gì các chat Telegram của quản trị được báo ở vòng kế tiếp của bot (board/chat.py, tunnel_due): chỉ giữ trong bộ nhớ
TOLD = []
TOLD_LOCK = threading.Lock()


def tell_admins(what: str, name: str, by: str, now: float) -> None:
    with TOLD_LOCK:
        TOLD.append({"what": what, "name": str(name or "")[:40], "by": str(by or "")[:80], "at": now})
        del TOLD[:-20]


def take_told() -> list:
    with TOLD_LOCK:
        out = TOLD[:]
        TOLD.clear()
    return out
