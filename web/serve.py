#!/usr/bin/env python3
# Serves the My sessions page of this folder on http://127.0.0.1, for Linux browsers that cannot open the folder.
# Phục vụ trang Phiên của tôi trong thư mục này ở http://127.0.0.1, cho trình duyệt Linux không mở được thư mục này.
# Ubuntu's default Firefox is a snap: it may not read hidden folders in the home folder, so file:// of
# ~/.local/share/ai-worker/index.html shows "Access to the file was denied".
# Firefox mặc định của Ubuntu là bản snap: nó không được đọc thư mục ẩn trong thư mục nhà, nên file:// tới
# ~/.local/share/ai-worker/index.html báo "Access to the file was denied".
# Run with no arguments: it prints the page's address and returns at once. A server already running for this folder
# is reused; otherwise one starts in the background, listens on 127.0.0.1 only, answers only under a secret first path
# part, and stops after 30 minutes with no request (the open page asks every 3 seconds).
# Chạy không tham số: in địa chỉ trang rồi trả về ngay. Máy chủ đang chạy cho thư mục này thì dùng lại; không thì khởi
# động một cái chạy nền, chỉ nghe ở 127.0.0.1, chỉ trả lời dưới một phần đường dẫn bí mật, và tự tắt sau 30 phút không
# có yêu cầu nào (trang đang mở hỏi 3 giây một lần).
# Python standard library only, Python 3.8+.
# Chỉ dùng thư viện chuẩn của Python, Python 3.8+.

import http.server
import json
import os
import re
import secrets
import socket
import sys
import time
import urllib.parse
import urllib.request
import warnings

# the folder served: the one this file sits in
# thư mục được phục vụ: thư mục chứa file này
ROOT = os.path.dirname(os.path.realpath(__file__))
# the running server's port and secret; never served (only the types below are)
# cổng và mã bí mật của máy chủ đang chạy; không bao giờ được phục vụ (chỉ các loại dưới đây)
STATE = os.path.join(ROOT, "page-server.json")
IDLE_SECONDS = 30 * 60
TYPES = {
    ".html": "text/html; charset=utf-8",
    ".js": "text/javascript; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".gif": "image/gif",
    ".webp": "image/webp",
    ".svg": "image/svg+xml",
}
TOKEN_RE = re.compile(r"^[A-Za-z0-9_-]{16,64}$")


def read_state():
    """The saved port and secret, or (0, "") when there are none.
    Cổng và mã bí mật đã lưu, hoặc (0, "") khi chưa có."""
    try:
        with open(STATE, encoding="utf-8") as f:
            data = json.load(f)
        port, token = int(data.get("port", 0)), str(data.get("token", ""))
        if 0 < port < 65536 and TOKEN_RE.match(token):
            return port, token
    except (OSError, ValueError, TypeError, AttributeError):
        pass
    return 0, ""


def write_state(port, token, pid=0):
    """Saves the port, secret and the server's process id, readable by this person only.
    Lưu cổng, mã bí mật và mã tiến trình của máy chủ, chỉ người này đọc được."""
    tmp = STATE + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump({"port": port, "token": token, "pid": pid}, f)
    os.replace(tmp, STATE)


def page_url(port, token):
    """The page's address.
    Địa chỉ của trang."""
    return "http://127.0.0.1:%d/%s/index.html" % (port, token)


def alive(port, token):
    """Whether a server of this folder answers at the port with the secret.
    Máy chủ của thư mục này có trả lời ở cổng đó với mã bí mật không."""
    try:
        with urllib.request.urlopen("http://127.0.0.1:%d/%s/.alive" % (port, token), timeout=2) as r:
            return r.status == 204 and r.headers.get("X-AI-Worker-Page") == "1"
    except (OSError, ValueError):
        return False


class Handler(http.server.BaseHTTPRequestHandler):
    """Answers GET and HEAD for the page's own files under /<secret>/, and nothing else.
    Trả lời GET và HEAD cho đúng các file của trang dưới /<mã bí mật>/, ngoài ra không gì cả."""

    server_version = "ai-worker-page"
    sys_version = ""

    def log_message(self, *args):
        # no log: the output is closed
        # không ghi log: đầu ra đã đóng
        pass

    def deny(self, code):
        self.send_response(code)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_HEAD(self):
        self.answer(False)

    def do_GET(self):
        self.answer(True)

    def answer(self, body):
        srv = self.server
        srv.last = time.time()
        # another site's page reaching 127.0.0.1 through its own name (DNS rebinding) is turned away
        # trang của site khác gọi tới 127.0.0.1 bằng tên của nó (DNS rebinding) bị từ chối
        if self.headers.get("Host", "") not in srv.hosts:
            return self.deny(403)
        path = self.path.split("?", 1)[0].split("#", 1)[0]
        prefix = "/" + srv.token + "/"
        if not path.startswith(prefix):
            return self.deny(404)
        rest = path[len(prefix):]
        if rest == ".alive":
            self.send_response(204)
            self.send_header("X-AI-Worker-Page", "1")
            self.end_headers()
            return
        if rest == "":
            rest = "index.html"
        # a session's file name comes encoded (encodeURIComponent in index.html)
        # tên file của một phiên đến ở dạng đã mã hoá (encodeURIComponent trong index.html)
        parts = [urllib.parse.unquote(p) for p in rest.split("/")]
        # no hidden names, no climbing out, no folder listings, only the page's own kinds of file
        # không tên ẩn, không leo ra ngoài, không liệt kê thư mục, chỉ các loại file của trang
        if any(p == "" or p.startswith(".") or "/" in p or "\\" in p or "\0" in p for p in parts):
            return self.deny(404)
        kind = TYPES.get(os.path.splitext(parts[-1])[1].lower())
        file = os.path.realpath(os.path.join(ROOT, *parts))
        if not kind or not file.startswith(ROOT + os.sep) or not os.path.isfile(file):
            return self.deny(404)
        try:
            with open(file, "rb") as f:
                data = f.read()
        except OSError:
            return self.deny(404)
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        # the page reloads its data files every few seconds: never an old copy
        # trang nạp lại các file số liệu vài giây một lần: không bao giờ dùng bản cũ
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        # the secret in the address never goes to another site through a link
        # mã bí mật trong địa chỉ không bao giờ sang site khác qua một liên kết
        self.send_header("Referrer-Policy", "no-referrer")
        self.end_headers()
        if body:
            self.wfile.write(data)


def bind(port):
    """A server bound to 127.0.0.1 at the port, or at any free port when that one is taken.
    Máy chủ gắn vào 127.0.0.1 ở cổng đó, hoặc ở một cổng trống bất kỳ khi cổng đó đã bận."""
    for p in ([port] if port else []) + [0]:
        try:
            return http.server.ThreadingHTTPServer(("127.0.0.1", p), Handler)
        except OSError:
            continue
    raise OSError("no free port")


def serve(srv):
    """Answers until no request came for IDLE_SECONDS.
    Trả lời tới khi không có yêu cầu nào trong IDLE_SECONDS."""
    srv.timeout = 30
    while time.time() - srv.last < IDLE_SECONDS:
        srv.handle_request()
    srv.server_close()


def start():
    """Prints the page's address, starting a server in the background when none is running; 1 when it cannot.
    In địa chỉ trang, khởi động máy chủ chạy nền khi chưa có cái nào; trả 1 khi không làm được."""
    port, token = read_state()
    if port and alive(port, token):
        print(page_url(port, token))
        return 0
    # the same address as last time when it is free, so a tab still open keeps working
    # cùng địa chỉ như lần trước khi cổng còn trống, để tab còn mở vẫn chạy tiếp
    token = token or secrets.token_urlsafe(24)
    try:
        srv = bind(port)
    except OSError:
        return 1
    port = srv.server_address[1]
    srv.token, srv.last = token, time.time()
    srv.daemon_threads = True
    srv.hosts = {"127.0.0.1:%d" % port, "localhost:%d" % port}
    write_state(port, token)
    sys.stdout.flush()
    if os.fork():
        # the caller reads this line and moves on; the server lives on in the grandchild
        # bên gọi đọc dòng này rồi đi tiếp; máy chủ sống tiếp ở tiến trình cháu
        srv.socket.close()
        print(page_url(port, token))
        sys.stdout.flush()
        os._exit(0)
    os.setsid()
    if os.fork():
        os._exit(0)
    devnull = os.open(os.devnull, os.O_RDWR)
    for fd in (0, 1, 2):
        os.dup2(devnull, fd)
    os.chdir(ROOT)
    write_state(port, token, os.getpid())
    serve(srv)
    os._exit(0)


if __name__ == "__main__":
    # Python 3.12+ warns about fork when the system started threads of its own (macOS); the child only serves files
    # Python 3.12+ cảnh báo fork khi hệ thống tự mở luồng (macOS); tiến trình con chỉ phục vụ file
    warnings.filterwarnings("ignore", category=DeprecationWarning)
    socket.setdefaulttimeout(10)
    sys.exit(start())
