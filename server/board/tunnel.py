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
# at most this many computers through invites; the Tunnel server holds its own ceiling and does not trust this one
# tối đa bấy nhiêu máy qua mã mời; máy chủ Tunnel giữ trần riêng của nó, không tin con số này
MAX_DEVICES = 16
INVITE_SECONDS = 15 * 60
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
        free = next((NET + str(n) for n in range(FIRST, LAST + 1) if NET + str(n) not in used), "")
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
                "lastHandshake": int(seen.get(v["publicKey"], 0)) * 1000 or None}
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
    return {"ready": bool(status), "devices": devices, "invites": invites, "max": MAX_DEVICES}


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
