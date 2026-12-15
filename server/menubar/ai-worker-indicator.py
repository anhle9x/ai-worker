#!/usr/bin/env python3
# Ubuntu menu bar icon for managers, as an AppIndicator (the tray icons Ubuntu shows by default): no Argos needed.
# Biểu tượng thanh menu Ubuntu cho quản lý, dạng AppIndicator (biểu tượng khay Ubuntu hiện sẵn): không cần Argos.
# The talking to the server is shared with ai-worker.1m.py; this file only adds the icon, the menu and a timer.
# Phần nói chuyện với máy chủ dùng chung với ai-worker.1m.py; file này chỉ thêm biểu tượng, menu và hẹn giờ.
# Run with --once to print what the icon would show, as JSON, without a screen (used by the tests).
# Chạy với --once để in ra những gì biểu tượng sẽ hiện, dạng JSON, không cần màn hình (dùng cho bài thử).
import importlib.util
import json
import math
import os
import re
import subprocess
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("menubar_core", os.path.join(HERE, "ai-worker.1m.py"))
core = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(core)

# Staff mode: the staff installer (packaging/install-steps.sh) copies this app into the person's own folder and writes a file named
# menubar-staff in its data folder. The icon then opens a short menu (Open board, Tunnel, Language); no window, no pairing, no count. A copy
# installed by the managers' .deb under /usr never takes this mode, so a manager's icon is never turned into a staff one.
# Chế độ nhân viên: bộ cài nhân viên (packaging/install-steps.sh) chép app này vào thư mục riêng của người dùng và ghi một file tên
# menubar-staff trong thư mục dữ liệu của nó. Biểu tượng khi đó mở một menu ngắn (Mở bảng, Tunnel, Ngôn ngữ); không khung, không ghép, không số.
# Bản do gói .deb của quản lý cài dưới /usr không bao giờ vào chế độ này, nên biểu tượng của quản lý không bao giờ thành của nhân viên.
STAFF_MARK = os.path.join(core.CONFIG_DIR, "menubar-staff")
STAFF = os.path.isfile(STAFF_MARK) and not HERE.startswith("/usr/")

# the .deb puts the board's address in config.json next to this file; a per-user menubar.json still wins, except in staff mode,
# where only the address the installer wrote next to this file counts: this computer's own key works on that server only
# gói .deb để địa chỉ bảng trong config.json cạnh file này; menubar.json riêng của người dùng vẫn được ưu tiên, trừ ở chế độ nhân viên,
# nơi chỉ địa chỉ bộ cài ghi cạnh file này mới tính: khoá riêng của máy này chỉ dùng được trên máy chủ đó
# the language the person chose in the window's Settings is kept in their own menubar.json and wins over everything
# ngôn ngữ người dùng chọn trong Cài đặt của khung được giữ trong menubar.json của họ và thắng mọi thứ khác
CHOSEN_LANG = core.CFG.get("lang") if core.CFG.get("lang") in ("en", "vi") else ""
if STAFF or not core.CFG.get("server"):
    core.CFG = core.load_json(os.path.join(HERE, "config.json"), {})
    # a staff computer starts in English until the person picks a language in the menu
    # máy nhân viên bắt đầu bằng tiếng Anh cho tới khi người dùng chọn ngôn ngữ trong menu
    lang = CHOSEN_LANG or ("en" if STAFF else core.CFG.get("lang") or "auto")
    core.LANG = lang if lang in ("en", "vi") else ("vi" if os.environ.get("LANG", "").startswith("vi") else "en")


def set_language(code):
    """Keep the language chosen in the window's Settings for this person, for the menu and the notifications.
    Giữ ngôn ngữ chọn trong Cài đặt của khung cho người dùng này, cho menu và thông báo."""
    if code not in ("en", "vi") or code == core.LANG:
        return False
    core.LANG = code
    mine = core.load_json(core.CONFIG, {})
    mine["lang"] = code
    core.save_private(core.CONFIG, json.dumps(mine))
    return True
tx = core.tx

# Tunnel (packaging/tunnel, the ai-worker-tunnel package): the service holds the key and the tunnel; this icon only asks it,
# through /usr/bin/aiw-tunnel, which a person in the sudo group may run. Without the package none of these lines show.
# Tunnel (packaging/tunnel, gói ai-worker-tunnel): dịch vụ giữ khoá và đường hầm; biểu tượng này chỉ hỏi nó, qua
# /usr/bin/aiw-tunnel, mà người trong nhóm sudo được chạy. Không có gói đó thì không dòng nào hiện ra.
TUNNEL_TOOL = "/usr/bin/aiw-tunnel"
TUNNEL_SOCKET = "/run/ai-worker-tunnel.sock"


def tunnel_ask(*args, body=None):
    """One JSON line from the service, or None when it is not there or does not answer.
    Một dòng JSON từ dịch vụ, hoặc None khi chưa cài hay không trả lời."""
    if not (os.path.exists(TUNNEL_SOCKET) and os.access(TUNNEL_TOOL, os.X_OK)):
        return None
    try:
        r = subprocess.run([TUNNEL_TOOL, *args], input=(body or "").encode(), capture_output=True, timeout=30)
    except (OSError, subprocess.SubprocessError):
        return None
    try:
        return json.loads(r.stdout.decode().strip().splitlines()[-1]) if r.returncode == 0 else {"error": r.stderr.decode().strip().removeprefix("Error: ")}
    except (ValueError, IndexError):
        return None


TUNNEL_STOPPED_NOTIFIED = os.path.join(core.CONFIG_DIR, "tunnel-stopped-notified")


def tunnel_stopped_line(st):
    """The service turned the tunnel off by itself because the server stopped answering (packaging/tunnel/serve.go): say so, and when.
    Dịch vụ tự tắt đường hầm vì máy chủ không trả lời nữa (packaging/tunnel/serve.go): nói rõ điều đó, và lúc nào."""
    if not st or st.get("stopped") != "no-handshake" or not isinstance(st.get("stoppedAt"), (int, float)):
        return ""
    return tx("Turned off by itself at {t}: lost the connection to the server",
              t=time.strftime("%H:%M", time.localtime(st["stoppedAt"])))


def tunnel_line(st, now=None):
    """The line under Tunnel: what went wrong, why it is off, or when it last reached the server.
    Dòng dưới Tunnel: lỗi gì, vì sao nó tắt, hay lần gần nhất tới được máy chủ."""
    if st.get("error"):
        return tx(st["error"])
    if not st.get("on"):
        return tunnel_stopped_line(st)
    hs = st.get("handshake") or 0
    now = time.time() if now is None else now
    return tx("Connected at {t}", t=time.strftime("%H:%M", time.localtime(hs))) if now - hs < 180 else tx("Connecting…")


def check_tunnel_stopped():
    """Asked at each round: one notification for each time the service turned the tunnel off by itself.
    Hỏi ở mỗi lượt: một thông báo cho mỗi lần dịch vụ tự tắt đường hầm."""
    if not os.path.exists(TUNNEL_SOCKET):
        return
    st = tunnel_ask("status")
    line = tunnel_stopped_line(st)
    if not line or read_text(TUNNEL_STOPPED_NOTIFIED) == str(int(st["stoppedAt"])):
        return
    core.save_private(TUNNEL_STOPPED_NOTIFIED, str(int(st["stoppedAt"])))
    core.notify(tx("Tunnel turned off"), line)


def join_tunnel(server, code):
    """Joins Tunnel with an invite: aiw-tunnel enroll sends only the public key with it; the code goes on its input, never its command line.
    Vào Tunnel bằng mã mời: aiw-tunnel enroll chỉ gửi khoá công khai kèm mã; mã đi vào đầu vào, không bao giờ nằm trên dòng lệnh."""
    if not re.fullmatch(r"[A-Za-z0-9_-]{16,64}", code or "") or not os.access(TUNNEL_TOOL, os.X_OK):
        core.notify(tx("Tunnel"), tx("Install the ai-worker-tunnel package on this computer (Admin page), then make a new invite."))
        return
    r = tunnel_ask("enroll", server, body=code)
    if r and not r.get("error"):
        core.notify(tx("Tunnel"), tx("Tunnel is on for this computer: the Admin page opens from outside the office."))
    else:
        core.notify(tx("Tunnel"), tx((r or {}).get("error") or "The tunnel service on this computer is not responding. Install the ai-worker-tunnel package again if it keeps happening."))

# Letting admins in without asking (packaging/tunnel/viewopen.go): the Tunnel service holds the door and asks the board; this icon only
# asks the service, through aiw-tunnel viewer-open. The lengths, in seconds; "today" ends at midnight.
# Cho quản trị vào không cần hỏi (packaging/tunnel/viewopen.go): dịch vụ Tunnel giữ cửa và hỏi bảng; biểu tượng này chỉ hỏi dịch vụ,
# qua aiw-tunnel viewer-open. Các thời lượng tính bằng giây; "today" kết thúc lúc nửa đêm.
DOOR_LENGTHS = (("1 hour", "3600", 3600), ("4 hours", "14400", 14400), ("8 hours", "28800", 28800))


def door_choices(door, now=None):
    """The lengths the menu offers, each with whether it may be picked: longer than the board allows is greyed out; an empty list when
    the admins turned it off. None when this computer's Tunnel holds no door.
    Các thời lượng menu đưa ra, kèm có chọn được không: dài hơn mức bảng cho phép thì mờ; danh sách rỗng khi quản trị đã tắt.
    None khi Tunnel của máy này không giữ cửa."""
    if not isinstance(door, dict):
        return None
    until, most = door.get("until") or 0, door.get("max", -1)
    if most == 0 and not until:
        return []
    out = [(tx(label), arg, most < 0 or seconds <= most) for label, arg, seconds in DOOR_LENGTHS]
    return out + [(tx("Until the end of today"), "today", True)]


def door_line(door):
    """The line under the item while the door is open.
    Dòng dưới mục khi cửa đang mở."""
    until = (door or {}).get("until") or 0
    return tx("Admins can come in without asking until {t}", t=time.strftime("%H:%M", time.localtime(until))) if until else ""


def door_notes(seen, door, now=None):
    """What to tell the person since the last look: 10 minutes before the end, at the end, a session starting while it is open.
    seen holds what was known (until, session, warned) and is updated.
    Điều cần báo người dùng kể từ lần xem trước: trước 10 phút, lúc hết, một phiên bắt đầu khi cửa đang mở.
    seen giữ những gì đã biết (until, session, warned) và được cập nhật."""
    now = time.time() if now is None else now
    until, session = (door or {}).get("until") or 0, bool((door or {}).get("session"))
    notes = []
    if seen.get("until") and not until:
        notes.append((tx("Admins can no longer come in without asking"), tx("A session already in goes on until it ends.") if session else ""))
    elif until and not seen.get("warned") and until - now <= 600:
        seen["warned"] = True
        notes.append((tx("Admins can come in without asking"), tx("In 10 minutes admins can no longer come in without asking. A session already in goes on.")))
    if until and session and not seen.get("session"):
        notes.append((tx("An admin is controlling this computer"), tx("Let in without asking. To end it, turn this off in the AI Worker menu.")))
    if until != seen.get("until"):
        seen["warned"] = bool(until) and until - now <= 600
    seen["until"], seen["session"] = until, session
    return notes


POLL_SECONDS = 60
PAIR_POLL_SECONDS = 5
NAME = core.CFG.get("name") or "AI Worker"


def read_session():
    try:
        with open(core.SESSION, encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        return ""


def pair_step(server):
    """One pairing step: returns ('paired', '') once approved, ('pair', code) while waiting, ('off', '') when refused.
    Một bước ghép: trả ('paired', '') khi đã duyệt, ('pair', mã) khi đang chờ, ('off', '') khi bị từ chối."""
    pending = core.load_json(core.PENDING, {})
    if pending.get("key"):
        status, d, cookies = core.call(server, "POST", "/tv/poll", cookie="tv-pending=" + pending["key"])
        if status == 200 and d.get("status") == "done":
            token = core.cookie_value(cookies, "session")
            if token:
                core.save_private(core.SESSION, token)
                core.remove(core.PENDING)
                return "paired", ""
        if status == 200 and d.get("status") == "pending":
            return "pair", pending["code"]
        core.remove(core.PENDING)
    status, d, cookies = core.call(server, "POST", "/tv/request-code", headers={"X-Machine": core.machine_hash(server)})
    key = core.cookie_value(cookies, "tv-pending")
    if status != 200 or not key or not re.fullmatch(r"\d{8}", str(d.get("code", ""))):
        return "off", ""
    core.save_private(core.PENDING, json.dumps({"key": key, "code": d["code"]}))
    return "pair", d["code"]


# this app's own version, written by the .deb into config.json; without it (run from the source) no update is offered
# số bản của app này, gói .deb ghi vào config.json; không có (chạy từ mã nguồn) thì không báo bản mới
VERSION = str(core.load_json(os.path.join(HERE, "config.json"), {}).get("version") or "")


def is_newer(a, b):
    """Whether version a is newer than version b, number by number ("2.10" is newer than "2.9"); an empty or odd version is never newer.
    Bản a có mới hơn bản b không, so từng số ("2.10" mới hơn "2.9"); số bản rỗng hay sai dạng không bao giờ mới hơn."""
    pattern = r"\d{1,6}(\.\d{1,6}){0,3}"
    if not (isinstance(a, str) and isinstance(b, str) and re.fullmatch(pattern, a) and re.fullmatch(pattern, b)):
        return False
    x, y = [int(n) for n in a.split(".")], [int(n) for n in b.split(".")]
    size = max(len(x), len(y))
    return x + [0] * (size - len(x)) > y + [0] * (size - len(y))


def update_of(data, server):
    """The newer .deb the server hands out, as {version, url}, or None. The path must be this server's own .deb download.
    Gói .deb mới hơn máy chủ đang phát, dạng {version, url}, hoặc None. Đường tải phải đúng là đường tải .deb của chính máy chủ này."""
    linux = (data.get("apps") or {}).get("linux") if isinstance(data.get("apps"), dict) else None
    if not isinstance(linux, dict) or linux.get("path") != "/menubar/install-ubuntu.deb" or not is_newer(linux.get("version"), VERSION):
        return None
    return {"version": linux["version"], "url": server.rstrip("/") + linux["path"], "auto": linux.get("auto") is True}


# ---- updating itself: the server only hands out files; the signature in the manifest decides ----
# ---- tự cập nhật: máy chủ chỉ phát file; chữ ký trong bản kê quyết định ----
HELPER = os.path.join(HERE, "update-helper")
# the command the .deb puts in /usr/bin to start this icon
# lệnh gói .deb đặt trong /usr/bin để mở biểu tượng này
MENUBAR_LAUNCHER = "ai-worker-menubar"
SIGNERS = os.path.join(HERE, "update-signers")
UPDATE_FROM = os.path.join(os.path.dirname(core.SESSION), "menubar-update-from")
UPDATE_FAILED = os.path.join(os.path.dirname(core.SESSION), "menubar-update-failed")
AUTO_UPDATE = os.path.join(os.path.dirname(core.SESSION), "menubar-auto-update")


def read_text(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        return ""


def can_update_itself():
    """Installed by the .deb with its helper and the release key's public half, with pkexec and ssh-keygen there. Whether it may,
    not whether it should: Update in the menu installs in place even with the automatic-update switch off (auto_update_on).
    Được gói .deb cài kèm chương trình phụ và nửa công khai của khoá phát hành, có pkexec và ssh-keygen. Đây là làm được hay không,
    không phải có nên làm: Update trong menu vẫn cài tại chỗ khi công tắc tự cập nhật tắt (auto_update_on)."""
    import shutil
    has_files = os.path.isfile(HELPER) and os.path.getsize(SIGNERS) > 20 if os.path.isfile(SIGNERS) else False
    # a staff copy lives in the person's own folder: the helper runs as them, no password asked
    # bản của nhân viên nằm trong thư mục riêng của người dùng: chương trình phụ chạy bằng tài khoản của họ, không hỏi mật khẩu
    if STAFF:
        return has_files and os.access(HERE, os.W_OK) and bool(shutil.which("ssh-keygen"))
    return has_files and bool(shutil.which("pkexec")) and bool(shutil.which("ssh-keygen"))


def auto_update_on():
    """The person's switch: off means the icon never installs a new version on its own, only when Update is clicked.
    Công tắc của người dùng: tắt nghĩa là biểu tượng không bao giờ tự cài bản mới, chỉ cài khi bấm Update."""
    return read_text(AUTO_UPDATE) != "off"


def fetch_update(server, version, progress=lambda pct: None, key=""):
    """Fetch the signed manifest, check it with the installed key (the helper checks again as root), fetch the package with a
    one-time ticket and check its size and sha256. Returns the folder holding package.tar, manifest and manifest.sig; ValueError says why not.
    With key (staff mode: this computer's own key, as there is no manager's sign-in) it asks /app/staff/linux instead, with no ticket.
    Lấy bản kê có chữ ký, kiểm bằng khoá đã cài (chương trình phụ kiểm lại bằng root), lấy gói bằng vé dùng một lần và kiểm cỡ, sha256.
    Trả thư mục chứa package.tar, manifest và manifest.sig; ValueError nói lý do khi không được.
    Có key (chế độ nhân viên: khoá riêng của máy này, vì không có phiên đăng nhập của quản lý) thì hỏi /app/staff/linux, không cần vé."""
    import hashlib
    import tempfile
    import urllib.request
    cookie = "session=" + read_session()
    auth = {"Authorization": "Bearer " + key} if key else {}
    if key:
        status, data, _ = core.call(server, "GET", "/app/staff/linux", headers=auth)
    else:
        status, data, _ = core.call(server, "GET", "/mini/app/linux", cookie=cookie)
    manifest, signature = (data or {}).get("manifest"), (data or {}).get("signature")
    if status != 200 or not isinstance(manifest, str) or not isinstance(signature, str):
        raise ValueError(tx("Cannot reach the server"))
    work = tempfile.mkdtemp(prefix="ai-worker-update-")
    for name, text in (("manifest", manifest), ("manifest.sig", signature)):
        with open(os.path.join(work, name), "w", encoding="utf-8") as f:
            f.write(text)
    with open(os.path.join(work, "manifest"), "rb") as f:
        checked = subprocess.run(["ssh-keygen", "-Y", "verify", "-f", SIGNERS, "-I", "ai-worker", "-n", "ai-worker-app",
                                  "-s", os.path.join(work, "manifest.sig")], stdin=f, capture_output=True, timeout=30)
    if checked.returncode != 0:
        raise ValueError(tx("the update is not signed with this app's key"))
    fields = dict(line.split("=", 1) for line in manifest.splitlines() if "=" in line)
    size = int(fields["size"]) if fields.get("size", "").isdigit() else 0
    if fields.get("app") != "ai-worker-menubar-linux" or fields.get("version") != version or not is_newer(version, VERSION) \
            or not 0 < size < 20_000_000 or not re.fullmatch(r"[0-9a-f]{64}", fields.get("sha256", "")):
        raise ValueError(tx("the update is for another app or is not newer"))
    if key:
        req = urllib.request.Request(server.rstrip("/") + "/app/staff/linux/package", headers={"User-Agent": core.UA, **auth})
    else:
        status, data, _ = core.call(server, "POST", "/mini/app/ticket", cookie=cookie)
        if status != 200 or not isinstance((data or {}).get("ticket"), str):
            raise ValueError(tx("Cannot reach the server"))
        req = urllib.request.Request(server.rstrip("/") + "/mini/app/linux/package", headers={"User-Agent": core.UA, "Cookie": cookie, "X-Ticket": data["ticket"]})
    got, digest, last = bytearray(), hashlib.sha256(), -1
    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, *args, **kwargs):
            return None
    try:
        with urllib.request.build_opener(NoRedirect).open(req, timeout=60) as r:
            while True:
                chunk = r.read(65536)
                if not chunk:
                    break
                got += chunk
                digest.update(chunk)
                if len(got) > size:
                    break
                pct = len(got) * 100 // size
                if pct // 5 != last:
                    last = pct // 5
                    progress(pct)
    except OSError:
        raise ValueError(tx("Cannot reach the server")) from None
    if len(got) != size or digest.hexdigest() != fields["sha256"]:
        raise ValueError(tx("the download is damaged"))
    with open(os.path.join(work, "package.tar"), "wb") as f:
        f.write(got)
    return work


def after_update():
    """At start: after an update, say it worked, or that the old version stayed.
    Lúc mở: sau khi cập nhật, báo đã xong, hoặc vẫn giữ bản cũ."""
    came_from = read_text(UPDATE_FROM)
    if not came_from:
        return
    core.remove(UPDATE_FROM)
    if came_from != VERSION:
        core.remove(UPDATE_FAILED)
        core.notify(tx("{name} is now version {v}", name=NAME, v=VERSION), tx("Updated from version {old}", old=came_from))


def remind_update(update):
    """One notification per new version, remembered across restarts.
    Mỗi bản mới chỉ báo một lần, nhớ cả khi app mở lại."""
    seen = os.path.join(os.path.dirname(core.SESSION), "menubar-update-notified")
    try:
        with open(seen, encoding="utf-8") as f:
            if f.read().strip() == update["version"]:
                return
    except OSError:
        pass
    core.save_private(seen, update["version"])
    core.notify(tx("A new version of {name} is ready", name=NAME), tx("Open the icon's menu and choose Update to version {v}", v=update["version"]))


# ---- staff mode: what the short menu needs, read from the AI Worker plugin's store and asked of the server with this computer's own key ----
# ---- chế độ nhân viên: những gì menu ngắn cần, đọc từ kho của plugin AI Worker và hỏi máy chủ bằng khoá riêng của máy này ----
STORE_DIR = os.path.join(os.path.expanduser("~"), ".claude", "plugins", "store")
DEVICE_KEY = re.compile(r"awd1\.[A-Za-z0-9._-]{16,2048}")


def plugin_stores():
    """The AI Worker plugin's stores in Claude Code (ai-worker_*.json, more than one when the plugin was installed more than once),
    newest first, as dicts. A file that is too big or not JSON is skipped.
    Các kho của plugin AI Worker trong Claude Code (ai-worker_*.json, nhiều hơn một khi plugin được cài nhiều lần), mới nhất trước,
    dạng dict. File quá lớn hay không phải JSON thì bỏ qua."""
    try:
        names = [n for n in os.listdir(STORE_DIR) if n.startswith("ai-worker_") and n.endswith(".json")]
    except OSError:
        return []
    found = []
    for name in names:
        path = os.path.join(STORE_DIR, name)
        try:
            if os.path.getsize(path) >= 5_000_000:
                continue
            with open(path, encoding="utf-8") as f:
                data = json.load(f)
            found.append((os.path.getmtime(path), data))
        except (OSError, ValueError):
            continue
    return [d for _, d in sorted(found, key=lambda pair: -pair[0]) if isinstance(d, dict)]


def device_key():
    """This computer's own key from the team server ("awd1.…"), as the plugin keeps it; the newest store with a key of the right shape.
    The key goes into a header, so only the shape the server issues is taken. Empty when there is none.
    Khoá riêng của máy này từ máy chủ nhóm ("awd1.…"), như plugin giữ; kho mới nhất có khoá đúng dạng.
    Khoá đi vào một header, nên chỉ nhận đúng dạng máy chủ cấp. Rỗng khi không có."""
    for store in plugin_stores():
        key = store.get("deviceKey")
        if isinstance(key, str) and DEVICE_KEY.fullmatch(key):
            return key
    return ""


def last_sent_line(now=None):
    """The last time this computer's usage reached the team board, as the plugin keeps it (hooks/send.ts, sharedLast and shareRefused):
    a line for the menu, the time alone when it is today.
    Lần gần nhất số liệu của máy này tới được bảng nhóm, như plugin giữ (hooks/send.ts, sharedLast và shareRefused):
    một dòng cho menu, chỉ giờ khi là hôm nay."""
    def number(value):
        return value if isinstance(value, (int, float)) and not isinstance(value, bool) else 0
    at = refused_until = 0
    for store in plugin_stores():
        shared, refused = store.get("sharedLast"), store.get("shareRefused")
        at = max(at, number(shared.get("at")) if isinstance(shared, dict) else 0)
        refused_until = max(refused_until, number(refused.get("until")) if isinstance(refused, dict) else 0)
    now = time.time() if now is None else now
    if refused_until > now * 1000:
        return tx("The team board is not taking this computer's usage")
    if at <= 0:
        return tx("No usage sent yet")
    when = time.localtime(at / 1000)
    today = time.strftime("%Y-%m-%d", when) == time.strftime("%Y-%m-%d", time.localtime(now))
    return tx("Usage sent at {t}", t=time.strftime("%H:%M" if today else "%d/%m %H:%M", when))


def board_page():
    """The page of this computer's sessions, the one /me opens in Claude: the plugin copies it next to the session files
    (hooks/register.tsx, WEB_DIR). Empty before Claude has run once with the plugin.
    Trang các phiên của máy này, trang mà /me mở trong Claude: plugin chép nó vào cạnh các file phiên (hooks/register.tsx, WEB_DIR).
    Rỗng khi Claude chưa chạy lần nào với plugin."""
    page = os.path.join(os.path.expanduser("~"), ".local", "share", "ai-worker", "index.html")
    return page if os.path.isfile(page) else ""


def staff_update_version(server):
    """The newer app the team server hands out to staff computers (/app/staff/linux, asked with this computer's own key), or "" when
    there is none, no key, or no answer. Only the version is read here; fetch_update checks the signature before anything is installed.
    App mới hơn máy chủ nhóm phát cho máy nhân viên (/app/staff/linux, hỏi bằng khoá riêng của máy này), hoặc "" khi không có, không có
    khoá hay không trả lời. Ở đây chỉ đọc số bản; fetch_update kiểm chữ ký trước khi cài bất cứ thứ gì."""
    key = device_key()
    if not core.server_ok(server) or not key:
        return ""
    try:
        status, data, _ = core.call(server, "GET", "/app/staff/linux", headers={"Authorization": "Bearer " + key})
    except (OSError, ValueError):
        return ""
    manifest = data.get("manifest") if status == 200 and isinstance(data, dict) else None
    if not isinstance(manifest, str):
        return ""
    version = next((line[8:] for line in manifest.splitlines() if line.startswith("version=")), "")
    return version if is_newer(version, VERSION) else ""


def served_page(page):
    """The page's http://127.0.0.1 address from serve.py next to it (the plugin copies it there), or "" when there is no
    serve.py or it gave no such address. Ubuntu's snap Firefox may not read the hidden folder the page is in.
    Địa chỉ http://127.0.0.1 của trang do serve.py nằm cạnh nó trả (plugin chép nó vào đó), hoặc "" khi không có serve.py
    hay nó không trả địa chỉ như vậy. Firefox bản snap của Ubuntu không được đọc thư mục ẩn chứa trang."""
    serve = os.path.join(os.path.dirname(page), "serve.py")
    if not page or not os.path.isfile(serve):
        return ""
    try:
        out = subprocess.run([sys.executable, serve], capture_output=True, text=True, timeout=15).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""
    return out if re.match(r"^http://127\.0\.0\.1:\d{1,5}/[A-Za-z0-9_-]{16,64}/index\.html$", out) else ""


# where snapd puts the menu entries of snap apps, such as Ubuntu's own Firefox
# nơi snapd đặt mục menu của các app snap, như Firefox có sẵn của Ubuntu
SNAP_APPS = "/var/lib/snapd/desktop"


def browser_env(env=None):
    """The environment with snap apps' menu entries in XDG_DATA_DIRS. Started by the setup window right after `sudo apt install`,
    the icon lacks that variable until the next login, and xdg-open then finds no browser and shows a link in the text editor.
    Môi trường có mục menu của app snap trong XDG_DATA_DIRS. Khi cửa sổ cài khởi động biểu tượng ngay sau `sudo apt install`,
    biểu tượng thiếu biến đó tới lần đăng nhập sau, và xdg-open khi ấy không tìm ra trình duyệt nên mở đường dẫn bằng trình soạn văn bản."""
    env = dict(os.environ if env is None else env)
    dirs = env.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    if os.path.isdir(SNAP_APPS) and SNAP_APPS not in dirs.split(":"):
        dirs += ":" + SNAP_APPS
    env["XDG_DATA_DIRS"] = dirs
    return env


def open_link(url):
    """Open a link in the person's browser; False when there is no way to.
    Mở đường dẫn bằng trình duyệt của người dùng; False khi không có cách nào."""
    import shutil
    opener = shutil.which("xdg-open")
    if not opener:
        return False
    try:
        subprocess.Popen([opener, url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True, env=browser_env())
        return True
    except OSError:
        return False


def staff_look():
    """What the staff menu shows now, for --once: {state: staff, server, sent, key, update, board, lang}.
    Menu nhân viên đang hiện gì, cho --once: {state: staff, server, sent, key, update, board, lang}."""
    server = core.CFG.get("server", "").rstrip("/")
    return {"state": "staff" if core.server_ok(server) else "unset", "server": server, "sent": last_sent_line(),
            "key": bool(device_key()), "update": staff_update_version(server), "version": VERSION,
            "board": board_page(), "lang": core.LANG}


def look():
    """What the icon shows now: {state, count, people, code, server}. state is ok, long, off, pair or unset.
    Biểu tượng đang hiện gì: {state, count, people, code, server}. state là ok, long, off, pair hoặc unset."""
    server = core.CFG.get("server", "")
    view = {"state": "off", "count": 0, "people": [], "code": "", "server": server.rstrip("/")}
    if not core.server_ok(server):
        return dict(view, state="unset")
    try:
        token = read_session()
        if not token:
            state, code = pair_step(server)
            if state != "paired":
                return dict(view, state=state, code=code)
            token = read_session()
        status, data, _ = core.call(server, "GET", "/mini/state", cookie="session=" + token)
        # only the board itself, which answers with an error in JSON, can say the session is gone; a 403 page from the proxy in front of it
        # means this network may not reach the board, and the session is kept for when the computer is back on one that may
        # chỉ chính bảng, trả lời bằng một lỗi dạng JSON, mới nói được phiên đã mất; trang 403 của proxy đứng trước nó nghĩa là mạng này
        # không được tới bảng, và phiên được giữ cho lúc máy về lại mạng được phép
        if status in (401, 403) and isinstance(data, dict) and "error" in data:
            core.remove(core.SESSION)
            state, code = pair_step(server)
            return dict(view, state=state, code=code)
        if status == 403:
            return dict(view, blocked=True)
        if status != 200:
            return view
    except (OSError, ValueError):
        return view
    core.remind(data)
    # an invite an admin made for this computer on /admin: the tunnel service joins with it by itself
    # mã mời quản trị tạo cho máy này trên /admin: dịch vụ đường hầm tự dùng nó để vào
    if isinstance(data.get("tunnelInvite"), str):
        threading.Thread(target=join_tunnel, args=(server, data["tunnelInvite"]), daemon=True).start()
    threading.Thread(target=check_tunnel_stopped, daemon=True).start()
    update = update_of(data, server)
    # an update this icon will install by itself is announced when it starts, not with the "open the menu" reminder
    # bản cập nhật biểu tượng này sẽ tự cài thì được báo lúc bắt đầu, không bằng lời nhắc "mở menu"
    if update and not (update["auto"] and can_update_itself() and auto_update_on() and read_text(UPDATE_FAILED) != update["version"]):
        remind_update(update)
    now_ms = time.time() * 1000
    limit = data.get("notifyMinutes", 10)
    people, long_wait = [], False
    for p in sorted(data.get("waiting", []), key=lambda p: p.get("since") or now_ms):
        minutes = int((now_ms - p["since"]) / 60000) if p.get("since") else 0
        long_wait = long_wait or (bool(p.get("since")) and minutes >= limit)
        people.append({"name": str(p.get("name", "?"))[:40], "minutes": minutes})
    view = dict(view, state="long" if long_wait else "ok", count=len(people), people=people,
                notify=bool(data.get("notify", True)), notifyMinutes=limit, working=[], quota=[], cost=[], rate=0, update=update)
    # the same wall view the small window reads, for the Working, Quota and Cost today sections
    # cùng phần màn hình treo tường mà khung nhỏ đọc, cho các mục Đang làm, Hạn mức, Chi phí hôm nay
    try:
        status, wall, _ = core.call(server, "GET", "/data", cookie="session=" + token)
    except (OSError, ValueError):
        status, wall = 0, {}
    if status == 200:
        view.update(sections(wall))
    return view


KINDS = {"five_hour": "5-hour", "seven_day": "7-day", "seven_day_opus": "7-day Opus", "seven_day_sonnet": "7-day Sonnet", "spend_limit": "spending"}


def model_label(model):
    """claude-opus-4-1 becomes Opus 4.1, as in the small window.
    claude-opus-4-1 thành Opus 4.1, như trong khung nhỏ."""
    m = re.match(r"^claude-([a-z]+)-(\d+)(?:-(\d{1,2}))?", model or "")
    return "%s %s%s" % (m.group(1).capitalize(), m.group(2), "." + m.group(3) if m.group(3) else "") if m else (model or "")


def sections(wall):
    """Working, Quota and Cost today from the wall view, the way the small window draws its tabs.
    Đang làm, Hạn mức và Chi phí hôm nay từ phần treo tường, như cách khung nhỏ vẽ các thẻ."""
    everyone = [p for p in wall.get("people", []) if isinstance(p, dict)]
    online = [p for p in everyone if p.get("status") != "offline"]
    working = [{"name": str(p.get("name", "?"))[:40], "model": model_label(next(iter(p.get("models") or {}), ""))}
               for p in online if p.get("working")]
    quota = []
    for p in everyone:
        windows = [w for w in (p.get("quota") or {}).get("windows", []) if isinstance(w, dict) and isinstance(w.get("pct"), (int, float))]
        if windows:
            worst = max(windows, key=lambda w: w["pct"])
            quota.append({"name": str(p.get("name", "?"))[:40], "pct": round(worst["pct"]), "kind": KINDS.get(worst.get("kind"), str(worst.get("kind", "")))})
    cost = sorted(({"name": str(p.get("name", "?"))[:40], "usd": float(p.get("usdToday") or 0)} for p in everyone if p.get("usdToday")),
                  key=lambda c: -c["usd"])
    return {"working": working, "quota": quota, "cost": cost, "rate": float(wall.get("usdRate") or 0)}


AUTOSTART = os.path.join(os.path.expanduser("~"), ".config", "autostart", "ai-worker-menubar.desktop")


def starts_at_login():
    """The .deb starts the icon for everyone; a user turns it off with their own copy marked Hidden.
    A staff copy starts only from the person's own entry, which the installer writes (with the same name, so it stands in for the .deb's).
    Gói .deb cho biểu tượng chạy với mọi người; mỗi người tắt bằng bản riêng có Hidden.
    Bản của nhân viên chỉ chạy từ mục riêng của người dùng do bộ cài ghi (cùng tên, nên nó thay cho mục của gói .deb)."""
    try:
        with open(AUTOSTART, encoding="utf-8") as f:
            return "Hidden=true" not in f.read()
    except OSError:
        return not STAFF


def staff_launcher():
    """The command that starts this staff copy: the launcher the installer put next to it, else this file with Python.
    Lệnh mở bản của nhân viên này: chương trình mở bộ cài đặt cạnh nó, không có thì chạy file này bằng Python."""
    launcher = os.path.join(HERE, MENUBAR_LAUNCHER)
    return [launcher] if os.access(launcher, os.X_OK) else [sys.executable, os.path.abspath(__file__)]


def set_start_at_login(on):
    if STAFF:
        # the entry names this copy in the person's folder; off keeps it, marked Hidden
        # mục ghi đúng bản này trong thư mục của người dùng; tắt thì giữ mục, đánh dấu Hidden
        command = " ".join('"%s"' % part.replace("\\", "\\\\").replace('"', '\\"').replace("$", "\\$").replace("`", "\\`")
                           for part in staff_launcher())
        os.makedirs(os.path.dirname(AUTOSTART), exist_ok=True)
        with open(AUTOSTART, "w", encoding="utf-8") as f:
            f.write("[Desktop Entry]\nType=Application\nName=AI Worker\nExec=%s\nIcon=%s\nTerminal=false\n%s" % (
                command, MENUBAR_LAUNCHER, "" if on else "Hidden=true\n"))
        return
    if on:
        core.remove(AUTOSTART)
        return
    os.makedirs(os.path.dirname(AUTOSTART), exist_ok=True)
    with open(AUTOSTART, "w", encoding="utf-8") as f:
        f.write("[Desktop Entry]\nType=Application\nName=AI Worker\nExec=/usr/bin/ai-worker-menubar\nHidden=true\n")


def window_url(server):
    """The small window's address with a one-time code, so the browser opens it already signed in; the board when that fails.
    Địa chỉ khung nhỏ kèm mã dùng một lần, để trình duyệt mở ra đã đăng nhập; không được thì mở bảng."""
    token = read_session()
    try:
        _, handoff, _ = core.call(server, "POST", "/mini/handoff", cookie="session=" + token)
        code = str(handoff.get("code", ""))
        if core.HANDOFF_CODE.fullmatch(code):
            return "%s/mini?h=%s&lang=%s" % (server, code, core.LANG)
    except (OSError, ValueError):
        pass
    return server + "/board"


def icon_file(state):
    """A picture file for the icon, or a theme icon name when there is no logo.
    File ảnh cho biểu tượng, hoặc tên biểu tượng của giao diện khi không có logo."""
    if state in ("ok", "long"):
        for path in (os.path.join(core.CONFIG_DIR, "icon-white.png"), os.path.join(HERE, "icons", "icon-white.png"), os.path.join(HERE, "icons", "generic-white.png")):
            if os.path.isfile(path):
                if state == "ok":
                    return path
                try:
                    with open(path, "rb") as f:
                        alert = core.recolor_png(f.read(), core.ALERT_RGB)
                    out = os.path.join(core.CONFIG_DIR, "icon-alert.png")
                    os.makedirs(core.CONFIG_DIR, mode=0o700, exist_ok=True)
                    with open(out, "wb") as f:
                        f.write(alert)
                    return out
                except (OSError, ValueError):
                    return path
    return {"off": "network-offline-symbolic", "pair": "dialog-password-symbolic", "unset": "dialog-warning-symbolic"}.get(state, "system-users-symbolic")


def run_gui():
    import gi
    gi.require_version("Gtk", "3.0")
    try:
        gi.require_version("AyatanaAppIndicator3", "0.1")
        from gi.repository import AyatanaAppIndicator3 as Indicator
    except (ValueError, ImportError):
        gi.require_version("AppIndicator3", "0.1")
        from gi.repository import AppIndicator3 as Indicator
    from gi.repository import GLib, Gtk

    ind = Indicator.Indicator.new("ai-worker-menubar", "system-users-symbolic", Indicator.IndicatorCategory.APPLICATION_STATUS)
    ind.set_status(Indicator.IndicatorStatus.ACTIVE)
    ind.set_title(NAME)
    busy = threading.Lock()
    latest = {}
    # what the update is doing ("Downloading version 2.7… 40%"), shown in the menu and the window; "" when idle
    # việc cập nhật đang làm ("Đang tải bản 2.7… 40%"), hiện trong menu và khung; "" khi rảnh
    updating = {"text": ""}

    def set_updating(text):
        updating["text"] = text
        if STAFF:
            show_staff()
        elif latest.get("view"):
            show(latest["view"])
        if web.get("tell"):
            web["tell"]()
        return False

    def start_update(version):
        """Fetch and check in the background, then let the root helper install it (Ubuntu asks for the password), then start again.
        Tải và kiểm ở nền, rồi để chương trình phụ chạy root cài (Ubuntu hỏi mật khẩu), rồi mở lại."""
        if updating["text"]:
            return
        set_updating(tx("Checking version {v}…", v=version))
        server = core.CFG.get("server", "").rstrip("/")

        def work():
            import shutil
            folder = ""
            try:
                # a staff computer has no manager's sign-in: it asks with this computer's own key instead, and needs no ticket
                # máy nhân viên không có phiên đăng nhập của quản lý: hỏi bằng khoá riêng của máy này, và không cần vé
                key = device_key() if STAFF else ""
                if STAFF and not key:
                    raise ValueError(tx("This computer has no key of its own from the team server yet."))
                folder = fetch_update(server, version, lambda pct: GLib.idle_add(set_updating, tx("Downloading version {v}… {p}%", v=version, p=pct)), key=key)
                GLib.idle_add(set_updating, tx("Installing version {v}…", v=version))
                files = [os.path.join(folder, n) for n in ("package.tar", "manifest", "manifest.sig")]
                # the staff copy is in the person's own folder: the helper checks again and swaps the files as them, with no password
                # bản của nhân viên nằm trong thư mục của người dùng: chương trình phụ kiểm lại và thay file bằng tài khoản của họ, không hỏi mật khẩu
                done = subprocess.run(([sys.executable, HELPER] if STAFF else ["pkexec", HELPER]) + files, capture_output=True, text=True, timeout=600)
                if done.returncode != 0:
                    # 126/127: the password box was cancelled or refused
                    # 126/127: hộp mật khẩu bị huỷ hoặc từ chối
                    raise ValueError(tx("the password was not given") if done.returncode in (126, 127) and not STAFF else (done.stderr.strip() or "helper"))
                core.save_private(UPDATE_FROM, VERSION)
                if STAFF:
                    again = staff_launcher()
                else:
                    again = ["/usr/bin/" + MENUBAR_LAUNCHER] if os.path.exists("/usr/bin/" + MENUBAR_LAUNCHER) else [sys.executable, os.path.abspath(__file__)]
                subprocess.Popen(again, start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                GLib.idle_add(Gtk.main_quit)
            except (ValueError, OSError, subprocess.SubprocessError) as e:
                core.save_private(UPDATE_FAILED, version)
                core.notify(tx("Could not update to version {v}", v=version), tx("Still on version {v}: {why}", v=VERSION, why=str(e)[:160]))
                GLib.idle_add(set_updating, "")
            finally:
                if folder:
                    shutil.rmtree(folder, ignore_errors=True)
        in_background(work)

    def item(label, action=None):
        it = Gtk.MenuItem(label=label)
        if action:
            it.connect("activate", lambda _w: action())
        else:
            it.set_sensitive(False)
        return it

    def in_background(work):
        threading.Thread(target=work, daemon=True).start()

    # The small window: the same /mini page the Mac app shows, in a window of its own with no address bar.
    # Without the web view library (an older or newer Ubuntu) it falls back to a compact browser window.
    # Khung nhỏ: đúng trang /mini app Mac hiện, trong cửa sổ riêng không có thanh địa chỉ.
    # Không có thư viện hiển thị trang web (Ubuntu cũ hoặc mới hơn) thì quay về cửa sổ trình duyệt gọn.
    web = {}
    try:
        for version in ("4.1", "4.0"):
            try:
                gi.require_version("WebKit2", version)
                break
            except ValueError:
                continue
        from gi.repository import Gdk, WebKit2
        web["kit"] = WebKit2
    except (ValueError, ImportError):
        pass

    def window():
        if "window" in web:
            return web["window"]
        WebKit2 = web["kit"]
        win = Gtk.Window(title=NAME)
        win.set_default_size(380, 420)
        win.set_decorated(False)
        win.set_skip_taskbar_hint(True)
        win.set_keep_above(True)
        win.set_type_hint(Gdk.WindowTypeHint.DIALOG)
        # near the icon where the desktop lets a window choose its place (X11); Wayland places it itself
        # gần biểu tượng nếu màn hình cho cửa sổ tự chọn chỗ (X11); Wayland tự đặt
        screen = Gdk.Screen.get_default()
        display = Gdk.Display.get_default()
        monitor = display.get_primary_monitor() or display.get_monitor(0) if display is not None else None
        if monitor is not None:
            area = monitor.get_geometry()
            win.move(max(0, area.x + area.width - 400), area.y + 36)
        # the page reports its height, as it does for the Mac app, and the window follows it (between 220 and 640 pixels)
        # trang báo chiều cao, như với app Mac, và cửa sổ co theo (từ 220 tới 640 điểm ảnh)
        content = WebKit2.UserContentManager()
        content.add_script(WebKit2.UserScript(
            "(function(){var last=0;function send(){var m=document.querySelector('main');"
            "var h=Math.ceil(m?m.offsetTop+m.offsetHeight+16:document.body.scrollHeight);"
            "if(h!==last){last=h;window.webkit.messageHandlers.size.postMessage(h)}}"
            "var r=new ResizeObserver(send);r.observe(document.documentElement);"
            "var m=document.querySelector('main');if(m)r.observe(m);send()})()",
            WebKit2.UserContentInjectedFrames.TOP_FRAME, WebKit2.UserScriptInjectionTime.END, None, None))
        content.register_script_message_handler("size")
        # short messages from the page: lang:en|vi, hello, login:on|off; the start-at-login row is shown (class host-login)
        # tin ngắn từ trang: lang:en|vi, hello, login:on|off; dòng tự chạy khi đăng nhập được hiện (lớp host-login)
        content.add_script(WebKit2.UserScript("addEventListener('DOMContentLoaded',function(){document.documentElement.classList.add('host-login')})",
                                              WebKit2.UserContentInjectedFrames.TOP_FRAME, WebKit2.UserScriptInjectionTime.START, None, None))
        content.register_script_message_handler("host")

        def tell_login():
            # with this app's version, when the server last answered and a newer version: the page's Version row in Settings
            # kèm số bản của app, lúc máy chủ trả lời gần nhất và bản mới hơn: dòng Phiên bản trong Cài đặt của trang
            newer = (latest.get("view") or {}).get("update") or {}
            state = {"login": starts_at_login(), "version": VERSION if is_newer(VERSION, "0") else None,
                     "checked": int(latest.get("checked", 0) * 1000), "update": newer.get("version", ""), "status": updating["text"],
                     "auto": (read_text(AUTO_UPDATE) != "off") if os.path.isfile(HELPER) else None}
            web["view"].run_javascript("window.appState&&window.appState(%s)" % json.dumps(state), None, None, None)

        web["tell"] = tell_login

        def heard(_content, message):
            # only the small window's own page may ask for these; a page the window was led to elsewhere is ignored
            # chỉ chính trang của khung nhỏ được xin mấy việc này; trang lạ mà khung bị dẫn tới thì bỏ qua
            if not (web["view"].get_uri() or "").startswith(server + "/mini"):
                return
            try:
                text = message.get_js_value().to_string()
            except (AttributeError, TypeError):
                return
            if text.startswith("lang:"):
                if set_language(text[5:]):
                    in_background(refresh)
            elif text == "hello":
                tell_login()
            elif text in ("login:on", "login:off"):
                set_start_at_login(text == "login:on")
                tell_login()
            elif text == "uninstall":
                win.hide()
                in_background(remove_app)
            elif text == "quit":
                Gtk.main_quit()
            elif text == "check":
                def check():
                    view = look()
                    GLib.idle_add(show, view)
                    GLib.idle_add(tell_login)
                in_background(check)
            elif text in ("auto:on", "auto:off"):
                core.save_private(AUTO_UPDATE, text[5:])
                tell_login()
            elif text == "update":
                update_now((latest.get("view") or {}).get("update"))

        # The package is installed for the whole computer, so removing it asks for an admin password in Ubuntu's own dialog (pkexec).
        # Cancelled or refused: nothing changes. Removed: this person's settings go too, and the icon quits.
        # Gói cài cho cả máy, nên gỡ thì hỏi mật khẩu quản trị bằng hộp có sẵn của Ubuntu (pkexec).
        # Huỷ hay bị từ chối: không đổi gì. Gỡ xong: cài đặt của người dùng này cũng xoá, và biểu tượng thoát.
        def remove_app():
            import shutil
            import subprocess
            try:
                done = subprocess.run(["pkexec", "/usr/bin/apt-get", "remove", "-y", "ai-worker-menubar"], capture_output=True, timeout=600).returncode == 0
            except (OSError, subprocess.SubprocessError):
                done = False
            if done:
                shutil.rmtree(core.CONFIG_DIR, ignore_errors=True)
                GLib.idle_add(Gtk.main_quit)
        content.connect("script-message-received::host", heard)

        # while the window shows, it grows or shrinks smoothly (about 0.24 s, slowing at the end); while hidden it is set at once
        # khung đang hiện thì co giãn từ từ (khoảng 0,24 giây, chậm dần về cuối); đang ẩn thì đặt ngay
        motion = {"from": 0, "to": 0, "start": 0.0, "running": False}

        def animate_to(target):
            current = win.get_size()[1]
            if not win.get_visible() or target == current:
                win.resize(380, target)
                return
            motion.update({"from": current, "to": target, "start": time.time()})
            if not motion["running"]:
                motion["running"] = True
                GLib.timeout_add(15, step)

        def step():
            x = min(1.0, (time.time() - motion["start"]) / 0.24)
            eased = 1 - (1 - x) ** 3
            win.resize(380, int(round(motion["from"] + (motion["to"] - motion["from"]) * eased)))
            if x >= 1:
                motion["running"] = False
                return False
            return True

        def fit(_content, message):
            try:
                value = message.get_js_value()
                height = int(value.to_double())
            except (AttributeError, TypeError, ValueError):
                return
            animate_to(min(640, max(220, height)))
        content.connect("script-message-received::size", fit)
        # rounded corners like the Mac popover: a see-through window, and the page draws its own rounded frame.
        # Only where the desktop composites windows; elsewhere the corners stay square instead of turning black.
        # góc bo như khung trên Mac: cửa sổ trong suốt, trang tự vẽ khung bo góc.
        # Chỉ khi màn hình có hiệu ứng trong suốt; không có thì góc giữ vuông thay vì bị đen.
        visual = screen.get_rgba_visual() if screen is not None and screen.is_composited() else None
        print("rounded corners: %s" % ("on" if visual is not None else "off, the desktop does not composite windows"), file=sys.stderr, flush=True)
        if visual is not None:
            win.set_visual(visual)
            win.set_app_paintable(True)
            # the theme paints a background behind the page; take it away so the page's rounded corners show
            # giao diện sơn một lớp nền sau trang; bỏ lớp đó để góc bo của trang hiện ra
            css = Gtk.CssProvider()
            css.load_from_data(b"window, window.background, decoration { background: transparent; box-shadow: none; border-radius: 14px; }")
            win.get_style_context().add_provider(css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
            content.add_style_sheet(WebKit2.UserStyleSheet(
                "html{background:transparent!important}"
                "body{position:fixed;top:0;right:0;bottom:0;left:0;overflow-y:auto;border-radius:14px;box-sizing:border-box;border:1px solid rgba(127,127,127,.28)}",
                WebKit2.UserContentInjectedFrames.TOP_FRAME, WebKit2.UserStyleLevel.USER, None, None))
        view = WebKit2.WebView.new_with_user_content_manager(content)
        if visual is not None:
            view.set_background_color(Gdk.RGBA(0, 0, 0, 0))
            # the web view keeps a see-through background only when it draws without graphics acceleration; the page is small
            # phần hiển thị trang chỉ giữ nền trong suốt khi vẽ không dùng tăng tốc đồ hoạ; trang nhỏ nên vẫn mượt
            view.get_settings().set_hardware_acceleration_policy(WebKit2.HardwareAccelerationPolicy.NEVER)
        # On X11 the window itself is cut to a rounded rectangle, so the corners are round even when see-through drawing fails
        # Trên X11 cửa sổ được cắt hẳn thành chữ nhật bo góc, để góc vẫn tròn khi vẽ trong suốt không được
        if os.environ.get("XDG_SESSION_TYPE", "x11") == "x11":
            try:
                import cairo

                def round_shape(widget, alloc):
                    w, h, r = alloc.width, alloc.height, 14
                    region = cairo.Region(cairo.RectangleInt(0, r, w, max(0, h - 2 * r)))
                    for y in range(r):
                        inset = r - int(math.sqrt(r * r - (r - y - 0.5) ** 2))
                        region.union(cairo.RectangleInt(inset, y, w - 2 * inset, 1))
                        region.union(cairo.RectangleInt(inset, h - 1 - y, w - 2 * inset, 1))
                    widget.shape_combine_region(region)
                win.connect("size-allocate", round_shape)
            except ImportError:
                pass
        view.get_settings().set_user_agent_with_application_details("AIWorkerLinux", "1")
        server = core.CFG.get("server", "").rstrip("/")

        def keep_inside(_view, decision, kind):
            # pages of the small window stay here; anything else (the board, a link) goes to the browser
            # trang của khung nhỏ ở lại đây; còn lại (bảng, đường dẫn) mở bằng trình duyệt
            if kind != WebKit2.PolicyDecisionType.NAVIGATION_ACTION:
                return False
            uri = decision.get_navigation_action().get_request().get_uri() or ""
            if uri.startswith(server + "/mini") or uri.startswith(server + "/tinh/") or uri.startswith(server + "/static/") or uri == "about:blank":
                return False
            decision.ignore()
            core.open_window(uri)
            return True
        view.connect("decide-policy", keep_inside)
        win.add(view)
        # like the Mac popover: a click elsewhere or Escape closes it
        # như khung trên Mac: bấm ra ngoài hoặc Escape là đóng
        win.connect("focus-out-event", lambda w, _e: w.hide() or False)
        win.connect("key-press-event", lambda w, e: e.keyval == Gdk.KEY_Escape and (w.hide() or True))
        win.connect("delete-event", lambda w, _e: w.hide() or True)
        web.update(window=win, view=view)
        # the window is open: the person already sees the list, so no notification on top of it
        # khung đang mở: người dùng đã thấy danh sách, khỏi bật thông báo đè lên
        plain_notify = core.notify
        core.notify = lambda title, text, who=None: None if win.get_visible() else plain_notify(title, text, who)
        return win

    def show_page(url, server):
        if "kit" not in web:
            core.open_window(url)
            return
        win = window()
        web["view"].load_uri(url)
        win.show_all()
        win.present()

    def open_small(server):
        # the one-time code is fetched off the screen's thread, then the page loads in the window
        # mã dùng một lần được lấy ngoài luồng màn hình, rồi trang mở trong cửa sổ
        in_background(lambda: (lambda url: GLib.idle_add(show_page, url, server))(window_url(server)))

    def show(view):
        # the newest view, for the page's Version row; a view from the server is a fresh check
        # cái nhìn mới nhất, cho dòng Phiên bản của trang; cái nhìn từ máy chủ là một lần kiểm mới
        latest["view"] = view
        if view["state"] in ("ok", "long"):
            latest["checked"] = time.time()
        menu = Gtk.Menu()
        server = view["server"]
        state = view["state"]
        icon = icon_file(state)
        ind.set_icon_full(icon, NAME)
        ind.set_label(str(view["count"]) if view["count"] else "", "99")
        if state == "unset":
            menu.append(item(tx("Not set up: run the installer again")))
        elif state == "off":
            menu.append(item(tx("This network may not reach the board") if view.get("blocked")
                             else tx("Cannot reach the server") if not view["code"] else tx("The server refused the pairing, try again later")))
            if server:
                menu.append(item(tx("Open board"), lambda: core.open_window(server + "/board")))
        elif state == "pair":
            code = view["code"]
            menu.append(item(tx("Pair with my account"), lambda: show_page("%s/mini/pair#c=%s" % (server, code), server)))
            menu.append(item("%s: %s-%s" % (tx("Pairing code"), code[:4], code[4:])))
            menu.append(item(tx("Copy the code"), lambda: core.copy_code(code)))
            menu.append(item(tx("Open the approval page"), lambda: core.open_window("%s/admin#pair=%s" % (server, code))))
            menu.append(item(tx("Ask an admin to approve this code on the Admin page")))
        else:
            # a newer .deb on the server: the browser downloads it, and opening it upgrades the installed one
            # gói .deb mới hơn trên máy chủ: trình duyệt tải về, mở file là nâng cấp bản đang cài
            if updating["text"]:
                menu.append(item(updating["text"]))
                menu.append(Gtk.SeparatorMenuItem())
            elif view.get("update"):
                newer = view["update"]
                menu.append(item(tx("Update to version {v}", v=newer["version"]), lambda: update_now(newer)))
                menu.append(Gtk.SeparatorMenuItem())
            # the menu stays short; the small window is where everything is, as on the Mac
            # menu giữ ngắn; mọi thứ nằm trong khung nhỏ, như trên Mac
            if view["people"]:
                first = view["people"][0]
                summary = "%s · %s %s" % (tx("{n} waiting", n=view["count"]), first["name"], tx("{n} min", n=first["minutes"]) if first["minutes"] else tx("just now"))
            else:
                summary = tx("Nobody is waiting")
            menu.append(item(summary, lambda: open_small(server)))
            menu.append(Gtk.SeparatorMenuItem())
            menu.append(item(tx("Open {name}", name=NAME), lambda: open_small(server)))
            menu.append(item(tx("Open board"), lambda: core.open_window(server + "/board")))
        if state != "unset":
            add_tunnel_items(menu, server)
        menu.append(Gtk.SeparatorMenuItem())
        menu.append(item(tx("Quit"), Gtk.main_quit))
        menu.show_all()
        ind.set_menu(menu)
        return False

    def add_tunnel_items(menu, server):
        """Tunnel lines, in every state but "not set up": away from the office the board itself may not answer, and that is when
        the tunnel is needed. Dòng Tunnel, ở mọi trạng thái trừ "chưa thiết lập": ở ngoài văn phòng chính bảng có thể không
        trả lời, và đó là lúc cần đường hầm."""
        st = tunnel_ask("status")
        if st is None and not os.path.exists(TUNNEL_SOCKET):
            return
        menu.append(Gtk.SeparatorMenuItem())
        if st is None:
            menu.append(item(tx("The tunnel service on this computer is not responding. Install the ai-worker-tunnel package again if it keeps happening.")))
            return
        if st.get("configured") is False:
            menu.append(item(tx("Tunnel: not set up")))
            menu.append(item(tx("Enter Tunnel code"), lambda: enter_code(server)))
            return
        on = bool(st.get("on"))
        toggle = Gtk.CheckMenuItem(label=tx("Tunnel"))
        toggle.set_active(on)
        toggle.connect("activate", lambda _w: in_background(lambda: tunnel_switch("off" if on else "on")))
        menu.append(toggle)
        line = tunnel_line(st)
        if line:
            menu.append(item(line))

    def tunnel_switch(want):
        r = tunnel_ask(want)
        if want == "on" and r and r.get("error"):
            core.notify(tx("Tunnel"), tx(r["error"]))

    def enter_code(server):
        dialog = Gtk.Dialog(title=tx("Enter Tunnel code"))
        dialog.add_buttons(tx("Cancel"), Gtk.ResponseType.CANCEL, tx("Connect"), Gtk.ResponseType.OK)
        box = dialog.get_content_area()
        box.set_spacing(8)
        box.set_border_width(12)
        box.add(Gtk.Label(label=tx("Paste the code from Tunnel on the Admin page.")))
        entry = Gtk.Entry()
        entry.set_activates_default(True)
        dialog.set_default_response(Gtk.ResponseType.OK)
        box.add(entry)
        dialog.show_all()
        answer, code = dialog.run(), entry.get_text().strip()
        dialog.destroy()
        if answer == Gtk.ResponseType.OK and code:
            in_background(lambda: join_tunnel(server, code))

    def update_now(newer):
        """The menu line or the window's Download: install it here when this icon can, else open the board's download.
        Dòng trong menu hay nút Tải về của khung: tự cài khi biểu tượng làm được, không thì mở chỗ tải trên bảng."""
        if not newer:
            return
        if newer.get("auto") and can_update_itself():
            core.remove(UPDATE_FAILED)
            start_update(newer["version"])
        else:
            subprocess.Popen(["xdg-open", newer["url"]], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def refresh():
        # after a change from the menu: look again now, without starting a second timer
        # sau khi đổi từ menu: xem lại ngay, không bật thêm bộ hẹn giờ thứ hai
        view = look()
        GLib.idle_add(show, view)

    def tick():
        # the server is asked off the screen's thread, so a slow network never freezes the menu
        # hỏi máy chủ ngoài luồng của màn hình, nên mạng chậm không làm đơ menu
        def work():
            if not busy.acquire(blocking=False):
                return
            try:
                view = look()
            finally:
                busy.release()
            GLib.idle_add(show, view)
            # a signed update and nothing against it: start it now, quietly
            # có bản cập nhật có chữ ký và không có gì cản: bắt đầu ngay, lặng lẽ
            newer = view.get("update")
            if newer and newer.get("auto") and not updating["text"] and read_text(UPDATE_FAILED) != newer["version"] and can_update_itself() and auto_update_on():
                core.notify(tx("A new version of {name} is ready", name=NAME), tx("Updating to version {v}…", v=newer["version"]))
                GLib.idle_add(start_update, newer["version"])
            GLib.timeout_add_seconds(PAIR_POLL_SECONDS if view["state"] == "pair" else POLL_SECONDS, tick)
        in_background(work)
        return False

    # ---- staff mode: the short menu ----
    # ---- chế độ nhân viên: menu ngắn ----
    staff = {"update": "", "sent": None, "tunnel": None, "switching": False, "door_busy": False, "door": {}}

    def show_staff():
        menu = Gtk.Menu()
        if updating["text"]:
            menu.append(item(updating["text"]))
            menu.append(Gtk.SeparatorMenuItem())
        elif staff["update"]:
            newer = staff["update"]
            menu.append(item(tx("Update to version {v}", v=newer), lambda: staff_update_now(newer)))
            menu.append(Gtk.SeparatorMenuItem())
        menu.append(item(tx("Open board"), open_board))
        st = staff["tunnel"]
        # Tunnel, when this computer has it and it is set up: staff keep it on (packaging/tunnel/serve.go staffMay), so the item only
        # turns it back on when it is off, like the Windows tray; ticked and greyed while it is on
        # Tunnel, khi máy này có nó và đã thiết lập: nhân viên giữ nó bật (packaging/tunnel/serve.go staffMay), nên mục này chỉ bật lại
        # khi nó đang tắt, như khay Windows; đang bật thì có dấu tích và mờ
        if st is not None and st.get("configured") is not False:
            on = bool(st.get("on"))
            toggle = Gtk.CheckMenuItem(label=tx("Tunnel"))
            toggle.set_active(on)
            toggle.set_sensitive(not staff["switching"] and not on)
            toggle.connect("activate", lambda _w: switch_tunnel("on"))
            menu.append(toggle)
            line = tx("Connecting…") if staff["switching"] else tunnel_line(st)
            if line:
                menu.append(item(line))
            # letting admins in without asking, when this computer's Tunnel holds a door
            # cho quản trị vào không cần hỏi, khi Tunnel của máy này có giữ cửa
            door = st.get("viewerOpen")
            choices = door_choices(door)
            if choices is not None:
                until = door.get("until") or 0
                doors = Gtk.CheckMenuItem(label=tx("Let admins in without asking"))
                doors.set_active(bool(until))
                doors.set_sensitive(not staff["door_busy"])
                lengths = Gtk.Menu()
                if not choices:
                    lengths.append(item(tx("Turned off by the admins")))
                for label, arg, allowed in choices:
                    # the length picked is ticked, so nobody picks it again thinking it is off (Tunnel 0.6.2 and later say which)
                    # thời lượng đã chọn được tích, để không ai chọn lại vì tưởng chưa bật (Tunnel 0.6.2 trở lên báo đó là mục nào)
                    choice = Gtk.CheckMenuItem(label=label)
                    choice.set_active(bool(until) and door.get("choice") == arg)
                    choice.connect("activate", lambda _w, a=arg: ask_door(a))
                    choice.set_sensitive(allowed)
                    lengths.append(choice)
                if choices:
                    off = item(tx("Off"), lambda: ask_door("off"))
                    off.set_sensitive(bool(until))
                    lengths.append(off)
                doors.set_submenu(lengths)
                menu.append(doors)
                if door_line(door):
                    menu.append(item(door_line(door)))
        staff["sent"] = item(last_sent_line())
        menu.append(staff["sent"])
        menu.append(Gtk.SeparatorMenuItem())
        login = Gtk.CheckMenuItem(label=tx("Start at login"))
        login.set_active(starts_at_login())
        login.connect("toggled", lambda w: set_start_at_login(w.get_active()))
        menu.append(login)
        language = Gtk.MenuItem(label=tx("Language"))
        languages = Gtk.Menu()
        for code, name in (("en", "English"), ("vi", "Tiếng Việt")):  # i18n-allow
            choice = Gtk.CheckMenuItem(label=name)
            choice.set_draw_as_radio(True)
            choice.set_active(core.LANG == code)
            choice.connect("activate", lambda _w, c=code: pick_language(c))
            languages.append(choice)
        language.set_submenu(languages)
        menu.append(language)
        menu.append(Gtk.SeparatorMenuItem())
        menu.append(item(tx("Quit"), Gtk.main_quit))
        menu.show_all()
        ind.set_menu(menu)
        return False

    def pick_language(code):
        if set_language(code):
            GLib.idle_add(show_staff)

    def open_board():
        page = board_page()
        if not page:
            staff_alert(tx("Open Claude once, then try again."), "")
            return

        # over http://127.0.0.1 when serve.py is there, else the file as before; starting the server stays off the screen's thread
        # qua http://127.0.0.1 khi có serve.py, không thì mở file như cũ; việc khởi động máy chủ nằm ngoài luồng của màn hình
        def work():
            if not open_link(served_page(page) or page):
                GLib.idle_add(staff_alert, tx("Could not open the browser."), "")
        in_background(work)

    def tunnel_poll():
        """Asks the tunnel service off the screen's thread; the menu is drawn again only when what it shows changed.
        Hỏi dịch vụ đường hầm ngoài luồng của màn hình; menu chỉ được vẽ lại khi điều nó hiện đã đổi."""
        def work():
            st = tunnel_ask("status") if os.path.exists(TUNNEL_SOCKET) else None
            GLib.idle_add(tunnel_seen, st)
        if not staff["switching"]:
            in_background(work)
        return True

    def tunnel_seen(st):
        before = staff["tunnel"]
        staff["tunnel"] = st
        door, old_door = (st or {}).get("viewerOpen"), (before or {}).get("viewerOpen")
        if door is not None and not staff["door_busy"]:
            for title, text in door_notes(staff["door"], door):
                core.notify(title, text)
        if (before or {}).get("on") != (st or {}).get("on") or (before is None) != (st is None) or tunnel_line(before or {}) != tunnel_line(st or {}) \
                or door_choices(door) != door_choices(old_door) or door_line(door) != door_line(old_door):
            show_staff()
        return False

    def ask_door(arg):
        """Asks the service off the screen's thread: it asks the board, which may take a few seconds.
        Hỏi dịch vụ ngoài luồng của màn hình: dịch vụ hỏi bảng, có thể mất vài giây."""
        if staff["door_busy"]:
            return
        staff["door_busy"] = True
        GLib.idle_add(show_staff)

        def work():
            r = tunnel_ask("viewer-open", arg)
            GLib.idle_add(door_asked, r)
        in_background(work)

    def door_asked(r):
        staff["door_busy"] = False
        if r is None:
            staff_alert(tx("Tunnel is not responding"), tx("Restart the computer, then try again. If it keeps happening, ask IT."))
        elif r.get("error"):
            staff_alert(tx("Let admins in without asking"), tx(r["error"]))
        else:
            door = r.get("viewerOpen") or {}
            staff["door"] = {"until": door.get("until") or 0, "session": bool(door.get("session")), "warned": False}
            if door.get("until"):
                core.notify(tx("Admins can come in without asking"), door_line(door))
        tunnel_poll()
        return False

    def switch_tunnel(want):
        if staff["switching"]:
            return
        staff["switching"] = True
        GLib.idle_add(show_staff)
        def work():
            r = tunnel_ask(want)
            GLib.idle_add(switched, r)
        in_background(work)

    def switched(r):
        staff["switching"] = False
        if r is None:
            staff_alert(tx("Tunnel is not responding"), tx("Restart the computer, then try again. If it keeps happening, ask IT."))
        elif r.get("error"):
            staff_alert(tx("Tunnel"), tx(r["error"]))
        tunnel_poll()
        return False

    def refresh_sent():
        # the usage line changes as the plugin sends: its label is set in place, so an open menu is not rebuilt under the pointer
        # dòng số liệu đổi theo lúc plugin gửi: nhãn được đặt tại chỗ, để menu đang mở không bị dựng lại dưới con trỏ
        if staff["sent"] is not None:
            staff["sent"].set_label(last_sent_line())
        return True

    def staff_update_now(version):
        if can_update_itself() and not updating["text"]:
            core.remove(UPDATE_FAILED)
            start_update(version)

    def staff_check():
        """Asks the team server with this computer's own key which app it hands out; a newer one installs by itself (the signature is
        checked in fetch_update and again by the helper), and stays in the menu if that fails. Says nothing when the server cannot be reached.
        Hỏi máy chủ nhóm bằng khoá riêng của máy này xem nó đang phát app nào; bản mới hơn tự cài (chữ ký được kiểm trong fetch_update và
        lại một lần bởi chương trình phụ), và nằm lại trong menu nếu cài hỏng. Không báo gì khi không tới được máy chủ."""
        def work():
            newer = staff_update_version(core.CFG.get("server", "").rstrip("/"))
            GLib.idle_add(staff_found, newer)
        if not updating["text"]:
            in_background(work)
        return True

    def staff_found(newer):
        staff["update"] = newer
        if newer and not updating["text"] and can_update_itself() and read_text(UPDATE_FAILED) != newer:
            start_update(newer)
        else:
            show_staff()
        return False

    def staff_alert(title, detail):
        dialog = Gtk.MessageDialog(message_type=Gtk.MessageType.INFO, buttons=Gtk.ButtonsType.OK, text=title)
        if detail:
            dialog.format_secondary_text(detail)
        dialog.set_title(NAME)
        dialog.set_keep_above(True)
        dialog.run()
        dialog.destroy()

    after_update()
    if STAFF:
        # only the icon at start: the server is asked nothing but the update check a minute later, then every six hours
        # lúc mở chỉ có biểu tượng: không hỏi máy chủ gì ngoài lần kiểm bản mới một phút sau, rồi sáu giờ một lần
        ind.set_icon_full(icon_file("ok"), NAME)
        ind.set_label("", "99")
        show_staff()
        GLib.timeout_add_seconds(60, lambda: staff_check() and False)
        GLib.timeout_add_seconds(6 * 3600, staff_check)
        GLib.timeout_add_seconds(60, refresh_sent)
        tunnel_poll()
        GLib.timeout_add_seconds(20, tunnel_poll)
        Gtk.main()
        return
    show({"state": "off", "count": 0, "people": [], "code": "", "server": core.CFG.get("server", "").rstrip("/")})
    tick()
    Gtk.main()


if __name__ == "__main__":
    if sys.argv[1:] == ["--once"]:
        print(json.dumps(staff_look() if STAFF else look(), ensure_ascii=False))
    else:
        run_gui()
