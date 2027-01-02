#!/usr/bin/env python3
"""Webhook of the AI Worker team board: takes numbers from the computers and gives them back to the manager's computer.

Standard library only, Python 3.8+. Settings come from environment variables:
  PORT             port to listen on (default 8788)
  BIND_ADDR        address to listen on (default 127.0.0.1)
  INGEST_KEY       key the computers use to send numbers (required)
  DATA_DIR         where the numbers database board.db is kept (default ./data)
  KEYS_DIR         where the accounts database accounts.db with the OTP keys is kept, apart from the backed-up data (default ./keys)
  OTP              only to import accounts once: "name:SECRET,name2:SECRET2" (SECRET in base32); manage them on /admin afterwards
  OTP_ADMINS       names in OTP imported as admin: "name,name2"; anyone not named here or in OTP_WALL can only view
  OTP_WALL         names in OTP imported as wall display: long session, sees no email, IP or /board
  USD_RATE         dong per US dollar on the dashboard, Vietnamese pages only (default 26000)
  TZ_OFFSET        hours from UTC used to split "today" (default 7)
  DEFAULT_LANG     language of the pages when the visitor has not chosen: en or vi; empty (default) follows the browser
  All settings, with notes: ai-worker.env.example

  POST /ingest   Authorization: Bearer <INGEST_KEY>   body: the numbers of one computer (JSON)
  GET  /health                                answers: ok
  GET  /                                        operations dashboard of the whole team (text board: /board), login with a 6-digit OTP
  GET  /data, /static/<file>                   numbers and files of the board page (login required)
  POST /locations, /team-csv, /team-sale         name locations, load the Team plan CSV, mark the sales team (login required)
  POST /mcp      Authorization: Bearer <key approved by an admin>   one MCP message; read-only, the wall view as text (MCP=0 removes it)

Each computer (device-...) is tied to the account + name of its first send (table identities): even someone with
INGEST_KEY cannot overwrite another person's row. To give a computer to someone else: stop the webhook, run
webhook.py --forget-device <device-id> as the webhook's user, start it again.

  webhook.py --export-json <folder>    write the databases back as the JSON files of the version before SQLite
  webhook.py --forget-usage <email or name>    delete one person's totals per day (kept 13 months); run it as the webhook's user
  webhook.py --revoke-device <device-id>    cut one computer off: its own key stops working and the shared key no longer sends for it
  webhook.py --rotate-device-secret [--drop-old]    a new secret to sign computer keys with; every computer gets a new key (stop the webhook first)

Each computer gets a key of its own (awd1.…) in the answer to its first send and uses it from then on; SHARED_KEY_MODE says what
the shared INGEST_KEY may still do (allow, known-only, off).

Use over weeks and months comes from one total per person per day, added up from the hours the computers already send. Before the
first start on an older database the server copies it to board.db.schema-<old version>.bak next to it; see docs/OPERATIONS.md.

Only numbers are stored (sessions, tokens, money, tasks delegated); a computer never sends chat content or file names.

  Webhook của bảng nhóm AI Worker: nhận số liệu từ các máy, trả lại cho máy quản lý.

  Chỉ dùng thư viện chuẩn của Python 3.8+. Cấu hình qua biến môi trường:
  PORT             cổng nghe (mặc định 8788)
  BIND_ADDR        địa chỉ nghe (mặc định 127.0.0.1)
  INGEST_KEY       mã các máy dùng để gửi số liệu (bắt buộc)
  DATA_DIR         nơi lưu cơ sở dữ liệu số liệu board.db (mặc định ./data)
  KEYS_DIR         nơi lưu cơ sở dữ liệu tài khoản accounts.db cùng khoá OTP, tách khỏi dữ liệu sao lưu (mặc định ./keys)
  OTP              chỉ để nhập một lần vào tài khoản: "name:SECRET,name2:SECRET2" (SECRET base32); sau đó quản lý ở /admin
  OTP_ADMINS       tên trong OTP nhập với vai quản trị: "name,name2"; ai không có tên ở đây và OTP_WALL thì chỉ xem
  OTP_WALL         tên trong OTP nhập với vai màn hình treo tường: phiên dài, không thấy email, IP và /board
  USD_RATE         đô la ra đồng trên trang bảng nhóm, chỉ cho trang tiếng Việt (mặc định 26000)
  TZ_OFFSET        giờ lệch UTC để chia "hôm nay" (mặc định 7)
  DEFAULT_LANG     ngôn ngữ của trang khi người xem chưa chọn: en hoặc vi; để trống (mặc định) thì theo trình duyệt

  POST /ingest   Authorization: Bearer <INGEST_KEY>   thân: số liệu một máy (JSON)
  GET  /health                                trả: ok
  GET  /                                        bảng điều khiển vận hành cả team (bảng chữ: /board), đăng nhập bằng mã OTP 6 số
  GET  /data, /static/<file>                   số liệu và file của trang bảng (cần đăng nhập)
  POST /locations, /team-csv, /team-sale         đặt tên địa điểm, nạp CSV gói Team, đánh dấu đội sale (cần đăng nhập)
  POST /mcp      Authorization: Bearer <khoá do quản trị duyệt>   một thông điệp MCP; chỉ đọc, phần treo tường dạng chữ (MCP=0 thì gỡ)

  Mỗi máy (device-...) gắn với tài khoản + tên gửi lần đầu (bảng identities): ai có INGEST_KEY cũng không
  ghi đè được dòng của người khác. Chuyển máy cho người khác: dừng webhook, chạy webhook.py --forget-device <mã-máy>
  bằng tài khoản của webhook, rồi bật lại.

  webhook.py --export-json <thư-mục>   ghi cơ sở dữ liệu ngược ra file JSON của bản trước SQLite
  webhook.py --forget-usage <email hoặc tên>   xoá tổng theo ngày của một người (giữ 13 tháng); chạy bằng tài khoản của webhook
  webhook.py --revoke-device <mã-máy>   cắt một máy: khoá riêng của nó thôi có hiệu lực và khoá chung cũng không gửi cho nó được nữa
  webhook.py --rotate-device-secret [--drop-old]   bí mật mới để ký khoá máy; mọi máy nhận khoá mới (dừng webhook trước)

  Mỗi máy nhận khoá riêng (awd1.…) trong câu trả lời của lần gửi đầu và dùng nó từ đó; SHARED_KEY_MODE cho biết khoá chung
  INGEST_KEY còn được làm gì (allow, known-only, off).

  Mức dùng theo tuần và theo tháng lấy từ một con số tổng cho mỗi người mỗi ngày, cộng từ số liệu theo giờ mà các máy vốn đã gửi. Trước
  lần chạy đầu trên cơ sở dữ liệu cũ, máy chủ chép nó thành board.db.schema-<phiên bản cũ>.bak nằm ngay cạnh; xem docs/OPERATIONS.vi.md.

  Chỉ lưu số liệu (số phiên, token, tiền, số việc giao); máy gửi không bao giờ gửi nội dung chat hay tên file.
"""
import base64
import contextlib
import csv
import json
import os
import re
import signal
import socket
import sqlite3
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Callable, NamedTuple, Optional
from urllib.parse import parse_qs, quote, urlparse

from board import approvals, assets, chat, db, gemma, mcp, packages, phone, pluginpolicy, projects, receiver, settings, share, tgapp, tunnel, viewopen
from board.assets import RELEASE_NAME_RE, STATIC_DIR, STATIC_FILES, has_3d_page
from board.devicekeys import DEVICE_KEYS, PREFIX
from board.devices import BOOT_ID, DEVICES, NEED_FULL, SAVED, SEND_PACE, clean_delegations, clean_payload, key_matches, person_key, refuse_constant, save_ingest, send_kind, state_loop
from board.lang import REQUEST, lang_from, tx
from board.login import SESSIONS
from board.share import COOKIE_SECONDS as SHARE_COOKIE_SECONDS
from board.share import SDP_MAX as SHARE_SDP_MAX
from board.share import SHARES, clean_sdp
from board.telegram import TELEGRAM
from board.telegram import bot_id as telegram_bot_id
from board.telegram import enabled as telegram_enabled
from board.packages import (
    MENUBAR_ICON_DIR,
    TV_INSTALL_WINDOWS,
    menubar_deb,
    menubar_extension,
    menubar_mac_dmg,
    menubar_tunnel_deb,
    menubar_tunnel_pkg,
    app_package,
    menubar_msi,
    menubar_zip,
    tv_mac_zip,
)
from board.pages import (
    JS_LOGIN,
    MINI_PAIR_JS,
    ext_state,
    js_share,
    js_tv,
    mini_state,
    page_3d,
    page_admin,
    page_board,
    page_login,
    page_telegram,
    page_telegram_back,
    js_mcp_connect,
    page_mcp_connect,
    page_mini,
    page_mini_pair,
    page_projects,
    page_share,
    page_tv,
)
from board.security import (
    ADMIN,
    BLOCKED,
    BOT,
    BOT_BLOCK_SECONDS,
    VIEWER,
    WALL,
    CallLimit,
    in_networks,
    session_lifetime,
)
from board.settings import (
    BIND_ADDR,
    BUSY_READ_BYTES,
    BUSY_REQUESTS,
    BUSY_RETRY_SECONDS,
    CONNECTION_DEADLINE_SECONDS,
    DATA_DIR,
    KIND_EXTENSION,
    KIND_MCP,
    KIND_PROJECT,
    KIND_TELEGRAM,
    KIND_PLUGIN,
    MAX_BODY_BYTES,
    MCP_CALLS_PER_KEY,
    MCP_CALLS_WINDOW_SECONDS,
    MAX_CONNECTIONS,
    MAX_CONNECTIONS_PER_IP,
    MINI_HANDOFF_SECONDS,
    MINI_NOTIFY_MINUTES,
    PORT,
    PROJECT_SEND_MAX_BYTES,
    PROJECT_SENDS_PER_KEY,
    PROJECT_SENDS_WINDOW_SECONDS,
    TV_CODE_SECONDS,
    TV_SESSION_SECONDS,
)
from board.stores import (
    ACCOUNTS,
    AUDIT_LOG,
    LOCATIONS,
    MINI_HANDOFF,
    APP_TICKETS,
    REVOKED_KEYS,
    TEAM,
    TEAM_CSV_MAX_BYTES,
    TV,
    TV_PAIRING,
    TV_STATUS,
    MenubarLimit,
    chat_key,
    clean_tv_name,
    device_label,
    is_menubar_client,
    is_plugin_client,
    is_tv,
)
from board.views import (
    DAILY,
    INGEST_GATE,
    admin_data,
    daily_loop,
    edit_location,
    history_loop,
    history_view,
    manage_account,
    parse_scope,
    parse_team_csv,
    record_history,
    VIEWS,
    role_view,
    same_place,
    totals_view,
    tv_action,
)


class Handler(BaseHTTPRequestHandler):
    server_version = "Webhook"
    sys_version = ""
    # a hanging connection must not hold a thread forever
    # kết nối treo không được giữ luồng mãi
    timeout = 30

    def bot_guard(self) -> bool:
        """A request that is not logged in, from an IP that is probing or calling too much, gets 429. True means it has been answered.
        Yêu cầu chưa đăng nhập từ IP đang dò hoặc gọi quá nhiều thì trả 429. True nghĩa là đã trả lời."""
        now = time.time()
        cookie = self.headers.get("Cookie", "")
        # a TV waiting for approval asks every 10 seconds; many TVs on one IP are not counted as probing
        # TV đang chờ duyệt hỏi đều mỗi 10 giây, nhiều TV chung một IP cũng không tính là dò
        if self.path == "/tv/poll" and self.pending_key() and TV_PAIRING.has_key(self.pending_key()):
            return False
        # nor is a person whose page shares, or waits to share, their screen: it asks every second or few
        # người có trang đang chia sẻ, hay đang chờ chia sẻ, màn hình cũng vậy: trang hỏi mỗi giây hay vài giây
        if self.path.startswith("/share/") and SHARES.has_key(self.share_key()):
            return False
        # the browser extension holds its key in a header, not a cookie: a paired or waiting extension is not probing either
        # tiện ích trình duyệt giữ khoá trong header, không trong cookie: tiện ích đã ghép hoặc đang chờ cũng không phải đang dò
        bearer = self.bearer()
        if bearer and ((self.path in ("/ext/poll", "/mcp/poll") and TV_PAIRING.has_key(bearer)) or
                       (self.path.split("?", 1)[0] in EXT_KEY_PATHS and bearer.startswith("tv_") and TV.find(bearer, now))):
            return False
        # an AI tool with a live MCP key is not probing either; how often it may ask is counted per key, in mcp_post
        # công cụ AI có khoá MCP còn hạn cũng không phải đang dò; nó được hỏi bao nhiêu lần thì đếm theo khoá, trong mcp_post
        if bearer.startswith("mcp_") and self.path == "/mcp" and settings.MCP_ENABLED and TV.find(bearer, now, side=KIND_MCP):
            return False
        # nor is an AI project or application sending with a live key of its own; how often it may send is counted per key, in project_ingest
        # dự án hay ứng dụng AI gửi bằng khoá còn hạn của chính nó cũng vậy; nó được gửi bao nhiêu lần thì đếm theo khoá, trong project_ingest
        if bearer.startswith("prj_") and self.path == "/projects/ingest" and settings.PROJECTS_ENABLED and TV.find(bearer, now, side=KIND_PROJECT):
            return False
        # nor is the board's window inside Telegram holding a live session; /tg/session counts its own tries per IP and per chat
        # khung bảng bên trong Telegram đang giữ phiên còn sống cũng vậy; /tg/session tự đếm số lần thử theo IP và theo chat
        if bearer.startswith(tgapp.SESSION_PREFIX) and self.path in TG_SESSION_PATHS and settings.TELEGRAM_APP_ENABLED and tgapp.SESSIONS.owner(bearer, now):
            return False
        # nor is the Telegram bot process of this machine, which shows its own key on its own path
        # tiến trình bot Telegram của chính máy này cũng vậy, nó trình khoá riêng trên đường riêng
        if self.path == "/bot/telegram" and settings.TELEGRAM_ASK_ENABLED and self.from_this_machine() and key_matches(self.headers.get("Authorization", ""), settings.TELEGRAM_ASK_KEY):
            return False
        # nor is the Go receiver of this machine on its internal paths
        # bộ nhận Go của chính máy này trên các đường nội bộ của nó cũng vậy
        if self.path.startswith("/internal/") and settings.RECEIVER_ENABLED and self.from_this_machine():
            return False
        # nor is a board whose session ended (this server started again) loading the login page: a whole office shares one address and
        # reloads together, which would pass the limit of a minute; the page and its script are small and the same for everyone
        # bảng có phiên đã hết (máy chủ này khởi động lại) tải trang đăng nhập cũng vậy: cả văn phòng chung một địa chỉ và cùng tải lại,
        # sẽ vượt giới hạn mỗi phút; trang và script của nó nhỏ và như nhau cho mọi người
        if self.command == "GET" and self.path.split("?", 1)[0] in ("/", "/login.js") and SESSIONS.token_of(cookie):
            return False
        if SESSIONS.user_of(cookie, now) or not BOT.is_blocked(self.client_ip(), now):
            return False
        self.send_response(429)
        self.send_header("Retry-After", str(BOT_BLOCK_SECONDS))
        self.send_header("X-Robots-Tag", "noindex, nofollow")
        self.send_header("Content-Length", "0")
        self.end_headers()
        return True

    def reply(self, status: int, body, quiet: bool = False, headers: tuple = ()) -> None:
        """quiet: a 401 or 404 that is an ordinary answer, not a sign of probing, so it is not counted against the IP.
        quiet: một 401 hay 404 là câu trả lời bình thường, không phải dấu hiệu dò, nên không tính vào IP."""
        b = json.dumps(body, ensure_ascii=False, allow_nan=False).encode()
        if status in (401, 404) and self.path not in ("/ingest", "/internal/ingest") and not quiet:
            BOT.record_error(self.client_ip(), time.time())
        self.send_response(status)
        for name, value in headers:
            self.send_header(name, value)
        self.send_header("X-Robots-Tag", "noindex, nofollow")
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(b)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(b)

    def reply_page(self, status: int, b: bytes, cookie: str = "", content_type: str = "text/html; charset=utf-8", cache_control: str = "no-store") -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(b)))
        self.send_header("Cache-Control", cache_control)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Robots-Tag", "noindex, nofollow")
        # the board's page may also reach the Go receiver's live feed, when it is set up (RECEIVER_LIVE_URL)
        # trang của bảng còn được tới luồng số trực tiếp của bộ nhận Go, khi luồng đã được cài (RECEIVER_LIVE_URL)
        connect = "'self' " + settings.RECEIVER_LIVE_URL if settings.live_enabled() else "'self'"
        self.send_header("Content-Security-Policy", "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; connect-src %s; img-src 'self' data:; form-action 'self'; frame-ancestors 'none'" % connect)
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Referrer-Policy", "no-referrer")
        # only the page for sharing a screen may ask the browser to capture it
        # chỉ trang chia sẻ màn hình mới được xin trình duyệt ghi màn hình
        self.send_header("Permissions-Policy", "display-capture=(self)" if self.path.split("?", 1)[0] == "/share" else "display-capture=()")
        if cookie:
            # reached over HTTPS (through Caddy): the cookie is only sent on an encrypted connection
            # vào bằng HTTPS (qua Caddy): cookie chỉ gửi trên kết nối mã hoá
            if self.via_proxy() and self.headers.get("X-Forwarded-Proto", "") == "https":
                cookie += "; Secure"
            self.send_header("Set-Cookie", cookie)
        self.end_headers()
        self.wfile.write(b)

    def board_url_from_host(self) -> str:
        """The board address written into the file for the TV computer; Host comes from the browser, so check it before it goes into a file that runs.
        Địa chỉ bảng ghi vào file cho máy cắm TV; Host do trình duyệt gửi nên phải kiểm trước khi đưa vào file chạy."""
        host = self.headers.get("Host", "")
        if not re.fullmatch(r"[A-Za-z0-9.-]+(:[0-9]{1,5})?", host):
            return ""
        https = self.via_proxy() and self.headers.get("X-Forwarded-Proto", "") == "https"
        return "%s://%s/" % ("https" if https else "http", host)

    def pending_key(self) -> str:
        for part in (self.headers.get("Cookie", "") or "").split(";"):
            k, _, v = part.strip().partition("=")
            if k == "tv-pending":
                return v
        return ""

    def bearer(self) -> str:
        header = self.headers.get("Authorization", "") or ""
        return header[7:].strip()[:200] if header.startswith("Bearer ") else ""

    def note_revoked_key(self, token: str, now: float) -> None:
        """A revoked screen or extension that still asks is written to the audit log, at most once an hour per key.
        Màn hình hay tiện ích đã bị thu hồi mà vẫn hỏi thì ghi vào nhật ký, mỗi khoá tối đa mỗi giờ một lần."""
        r = REVOKED_KEYS.used(token, now)
        if r:
            AUDIT_LOG.write(action="tv-revoked-key-used", tv=r["name"], **({"kind": r["kind"]} if r.get("kind") else {}), clientIp=self.client_ip(),
                            device=device_label(self.headers.get("User-Agent", "")))

    def redirect_home(self, cookie: str = "", dest: str = "/", extra_cookies: tuple = ()) -> None:
        self.send_response(303)
        self.send_header("Location", dest)
        self.send_header("Content-Length", "0")
        for c in ((cookie,) if cookie else ()) + tuple(extra_cookies):
            if self.via_proxy() and self.headers.get("X-Forwarded-Proto", "") == "https":
                c += "; Secure"
            self.send_header("Set-Cookie", c)
        self.end_headers()

    def set_request_lang(self) -> None:
        REQUEST.lang = lang_from(self.headers.get("Cookie", ""), self.headers.get("Accept-Language", ""))

    def do_GET(self):
        with LOAD.request():
            self.set_request_lang()
            if self.shed() or (self.path != "/health" and self.bot_guard()) or self.staff_gate():
                return
            self.dispatch(find_get_route(self.path))

    def do_POST(self):
        with LOAD.request():
            self.set_request_lang()
            if self.shed() or (self.path != "/ingest" and self.bot_guard()) or self.staff_gate():
                return
            # POST matches the whole string: a path with a query must not slip into another path's action
            # POST so khớp cả chuỗi: đường có query không được lọt vào việc của đường khác
            self.dispatch(POST_ROUTES.get(self.path))

    def do_DELETE(self):
        # only the MCP endpoint is ever asked with DELETE, by an AI tool closing a session this server never opened: it gets the 405 a GET gets
        # chỉ cổng MCP mới bị hỏi bằng DELETE, do công cụ AI đóng một phiên mà máy chủ này chưa từng mở: trả 405 như với GET
        with LOAD.request():
            self.set_request_lang()
            if self.shed() or self.bot_guard() or self.staff_gate():
                return
            self.dispatch(GET_ROUTES.get(self.path) if self.path == "/mcp" else None)

    def staff_gate(self) -> bool:
        """A staff computer in Tunnel (10.99.0.192 to .254, board/tunnel.py) counts as the office for Caddy and OFFICE_NETS, which see the
        whole tunnel as one network: here it reaches only what a staff computer needs (STAFF_PATHS), never the board, /admin or a login.
        True means the request has been answered (403).
        Máy nhân viên trong Tunnel (10.99.0.192 tới .254, board/tunnel.py) được Caddy và OFFICE_NETS tính là văn phòng, vì chúng thấy cả
        đường hầm là một mạng: ở đây nó chỉ tới được những gì máy nhân viên cần (STAFF_PATHS), không bao giờ là bảng, /admin hay đăng nhập.
        True nghĩa là yêu cầu đã được trả lời (403)."""
        if not tunnel.is_staff_ip(self.client_ip()):
            return False
        path = self.path.split("?", 1)[0]
        if path in STAFF_PATHS or path.startswith(STAFF_PREFIXES):
            return False
        self.reply(403, {"error": tx("A staff computer in Tunnel only sends numbers and fetches updates here.")}, quiet=True)
        return True

    def tunnel_out_with(self, device: str, user: str) -> None:
        """Take out of Tunnel the staff place a computer sent through, when its key is revoked or it is deleted, and say so in the log.
        Gỡ khỏi Tunnel chỗ nhân viên mà một máy đã gửi qua, khi khoá của nó bị thu hồi hay máy bị xoá, và ghi vào nhật ký."""
        for name in tunnel.revoke_for_device(device):
            AUDIT_LOG.write(action="tunnel-revoke", by=user, tv=name, device=device)
            tunnel.tell_admins("revoke", name, user, time.time())

    def shed(self) -> bool:
        """When the server is busy, answer a send or a request from someone not logged in with 503 at once, so it costs almost nothing
        and the people looking at the board still get through. A computer sends again after the Retry-After it is told, 30 to 90 seconds at random.
        /health always answers, for whoever watches the server. True means the request has been answered.
        Khi máy chủ đang bận, trả ngay 503 cho một lần gửi hay yêu cầu của người chưa đăng nhập, để nó gần như không tốn gì
        và những người đang xem bảng vẫn vào được. Máy sẽ gửi lại sau Retry-After được báo, ngẫu nhiên 30 tới 90 giây. /health luôn trả lời, cho người theo dõi máy chủ.
        True nghĩa là yêu cầu đã được trả lời."""
        path = self.path.split("?", 1)[0]
        if path == "/health" or not LOAD.busy():
            return False
        sending = path in ("/ingest", "/projects/ingest")
        # a screen being shared stays, like a board being looked at
        # màn hình đang được chia sẻ được giữ lại, như bảng đang có người xem
        if path.startswith("/share/") and SHARES.has_key(self.share_key()):
            return False
        if not sending and (self.headers.get("Authorization") or SESSIONS.user_of(self.headers.get("Cookie", ""), time.time())):
            return False
        LOAD.note_shed(time.time())
        # a small body is read and dropped, so the computer reads this answer instead of finding the connection reset;
        # a larger one is not read at all, so a busy server spends nothing on it, and the connection is closed after the answer
        # thân nhỏ được đọc rồi bỏ, để máy đọc được câu trả lời này thay vì thấy kết nối bị cắt;
        # thân lớn hơn thì không đọc, để máy chủ đang bận không tốn gì cho nó, và kết nối được đóng sau câu trả lời
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if 0 < n <= BUSY_READ_BYTES:
            self.rfile.read(n)
        self.close_connection = True
        self.send_response(503)
        self.send_header("Retry-After", settings.retry_after(BUSY_RETRY_SECONDS))
        self.send_header("X-Robots-Tag", "noindex, nofollow")
        self.send_header("Content-Length", "0")
        self.send_header("Connection", "close")
        self.end_headers()
        return True

    def dispatch(self, d: Optional["Route"]) -> None:
        # with MCP=0 the MCP paths are gone: 404, the same as a path that was never there
        # với MCP=0 các đường MCP biến mất: 404, như một đường chưa từng có
        if d and d.mcp and not settings.MCP_ENABLED:
            d = None
        # the same for the Telegram bot's path, which is there only when the server's owner turned asking from Telegram on
        # đường của bot Telegram cũng thế, nó chỉ có mặt khi chủ máy chủ đã bật việc hỏi qua Telegram
        if d and d.telegram_ask and not settings.TELEGRAM_ASK_ENABLED:
            d = None
        # and for the window inside Telegram, which is there only with TELEGRAM_APP=1 as well
        # và cho khung bên trong Telegram, chỉ có mặt khi cũng có TELEGRAM_APP=1
        if d and d.telegram_app and not settings.TELEGRAM_APP_ENABLED:
            d = None
        # and for AI projects and applications, which are there only with AI_PROJECTS=1
        # và cho dự án hay ứng dụng AI, chỉ có mặt khi có AI_PROJECTS=1
        if d and d.projects and not settings.PROJECTS_ENABLED:
            d = None
        # and for the Go receiver's internal paths, which are there only with RECEIVER=1
        # và cho các đường nội bộ của bộ nhận Go, chỉ có mặt khi có RECEIVER=1
        # and for "Let IT see my screen", which is there only while the switch on the Admin page is on (board/share.py, turned_on)
        # và cho "Cho IT xem màn hình", chỉ có mặt khi công tắc trên trang Quản trị đang bật (board/share.py, turned_on)
        if d and d.share and not share.turned_on():
            d = None
        # and for approving from a phone, which is there only with PHONE_APPROVE=1 and the admin's switch on (board/approvals.py)
        # và cho việc duyệt từ điện thoại, chỉ có mặt khi có PHONE_APPROVE=1 và công tắc của quản trị đang bật (board/approvals.py)
        if d and d.phone_approve and not approvals.turned_on():
            d = None
        off = bool(d and d.receiver and not settings.RECEIVER_ENABLED)
        if off:
            d = None
        if not d:
            # a board opened while logged in asks /sse/ticket, which is not there without the receiver: an ordinary 404, not probing
            # bảng mở khi đã đăng nhập đều hỏi /sse/ticket, đường không có khi không có bộ nhận: 404 bình thường, không phải dò
            return self.reply(404, {"error": tx("Not found")}, quiet=off and bool(SESSIONS.user_of(self.headers.get("Cookie", ""), time.time())))
        y = self.gate(d)
        if y:
            d.handler(self, y)

    def gate(self, d: "Route") -> Optional["RequestCtx"]:
        """The only permission gate, in order: send key or login, origin, role. None means a refusal has been sent.
        Cổng kiểm quyền duy nhất, theo thứ tự: mã gửi hoặc đăng nhập, nguồn gửi, vai. None nghĩa là đã trả lời từ chối."""
        now, cookie = time.time(), self.headers.get("Cookie", "")
        self.receiver_ip = None
        if d.permission == PERM_INGEST_KEY:
            away = self.from_away()
            # from outside the office only a computer's own key is looked at: the shared key every package carries is refused before it
            # is compared, so nobody outside can try it. 403, not 401: on a 401 the plugin drops its own key (hooks/register.tsx)
            # từ ngoài văn phòng chỉ xét khoá riêng của máy: khoá chung mà mọi gói cài mang bị từ chối trước khi được so, để không ai ở
            # ngoài thử được nó. 403, không phải 401: gặp 401 plugin sẽ bỏ khoá riêng của nó (hooks/register.tsx)
            if away and not self.bearer().startswith(PREFIX + "."):
                self.reply(403, {"error": "outside the office network"})
                return None
            if not self.ingest_auth(self.headers.get("Authorization", ""), now):
                return None
            if away and not DEVICE_KEYS.roams(self.device_claims["device"]):
                self.reply(403, {"error": "this computer may not send from outside the office"})
                return None
            return RequestCtx(None, None, cookie, now)
        if d.permission in (PERM_RECEIVER, PERM_RECEIVER_SEND):
            # the Go receiver on this same machine, calling the webhook's port directly with the internal code of the file of secrets
            # (board/receiver.py). Anything that came through the proxy, or with a wrong code, is told the path does not exist
            # bộ nhận Go trên chính máy này, gọi thẳng cổng của webhook bằng mã nội bộ trong file bí mật (board/receiver.py).
            # Mọi thứ đi qua proxy, hoặc mang mã sai, được báo là đường này không tồn tại
            local = self.from_this_machine()
            if not local or not key_matches(self.headers.get("Authorization", ""), DEVICE_KEYS.internal_code()):
                self.reply(404, {"error": tx("Not found")}, quiet=local)
                return None
            if d.permission == PERM_RECEIVER:
                return RequestCtx("receiver", None, "", now)
            # a send the receiver passes on as it came: the address of the computer is what the receiver saw on its socket, and the
            # computer's own Authorization is checked exactly as on /ingest
            # một lần gửi bộ nhận chuyển nguyên văn: địa chỉ của máy là thứ bộ nhận thấy trên socket của nó, và Authorization của chính
            # máy được kiểm đúng như ở /ingest
            ip = (self.headers.get("X-Receiver-Client-Ip") or "").strip()
            if not re.fullmatch(r"[0-9A-Fa-f.:]{2,45}", ip):
                self.reply(400, {"error": "no client address"})
                return None
            self.receiver_ip = ip
            return RequestCtx(None, None, "", now) if self.ingest_auth(self.headers.get("X-Receiver-Authorization", ""), now) else None
        if d.permission == PERM_DEVICE_KEY:
            # a paired browser extension: the key is in the Authorization header, cookies are ignored, the role is always wall
            # tiện ích trình duyệt đã ghép: khoá nằm trong header Authorization, bỏ qua cookie, vai luôn là treo tường
            token = self.bearer()
            # a POST with the key is still refused from a foreign web page; the extension's own pages send chrome-extension://...
            # POST kèm khoá vẫn bị từ chối nếu từ trang web lạ; trang của chính tiện ích gửi chrome-extension://...
            origin = self.headers.get("Origin")
            if d.origin_policy == ORIGIN_EXTENSION and origin and not origin.startswith("chrome-extension://") and urlparse(origin).netloc != self.headers.get("Host"):
                self.reply(403, {"error": tx("Wrong origin")})
                return None
            tv = TV.find(token, now) if token.startswith("tv_") else None
            if tv:
                return RequestCtx("tv:" + tv["name"], WALL, "", now)
            self.note_revoked_key(token, now)
            self.reply(401, {"error": tx("Not paired")})
            return None
        if d.permission == PERM_BOT_KEY:
            # the Telegram bot process on this same machine, calling the webhook's port directly with the key the installer gave both.
            # Anything that came through the proxy, from any network, is told the path does not exist; cookies and logins count for nothing
            # tiến trình bot Telegram trên chính máy này, gọi thẳng cổng của webhook bằng khoá mà bộ cài giao cho cả hai.
            # Mọi thứ đi qua proxy, từ mạng nào cũng vậy, được báo là đường này không tồn tại; cookie và phiên đăng nhập không có giá trị gì
            if not self.from_this_machine():
                self.reply(404, {"error": tx("Not found")})
                return None
            if key_matches(self.headers.get("Authorization", ""), settings.TELEGRAM_ASK_KEY):
                return RequestCtx("bot:telegram", WALL, "", now)
            self.reply(401, {"error": "wrong bot key"})
            return None
        if d.permission == PERM_TG_SESSION:
            # the window inside Telegram: a session from /tg/session, in the Authorization header; cookies count for nothing. The chat is
            # found again on every call, so a chat revoked or no longer allowed the window is refused at once
            # khung bên trong Telegram: phiên lấy ở /tg/session, nằm trong header Authorization; cookie không có giá trị gì. Chat được
            # tìm lại ở mỗi lần gọi, nên chat bị thu hồi hay không còn được mở khung bị từ chối ngay
            origin = self.headers.get("Origin")
            if origin and urlparse(origin).netloc != self.headers.get("Host"):
                self.reply(403, {"error": tx("Wrong origin")})
                return None
            telegram_id = tgapp.SESSIONS.owner(self.bearer(), now)
            chat_row = tgapp.allowed_chat(telegram_id, now) if telegram_id else None
            if chat_row and not tgapp.opens_from_here(chat_row, self.from_away()):
                # a session taken in the office, used from outside by a chat kept to the office: refused, the session stays
                # phiên lấy ở văn phòng, dùng từ ngoài bởi chat chỉ được ở văn phòng: từ chối, phiên vẫn giữ
                self.reply(403, {"error": tx("This chat opens the board's window from the office network only. Ask an admin of the board.")}, quiet=True)
                return None
            if chat_row:
                return RequestCtx("tg:" + telegram_id, WALL, "", now)
            if telegram_id:
                tgapp.SESSIONS.end_chat(telegram_id)
            self.reply(401, {"error": tx("Close this window and open it again from the chat.")}, quiet=True)
            return None
        if d.permission == PERM_PROJECT_KEY:
            # an AI project or application sending what it measured: its key is in the Authorization header, cookies are ignored. It sends
            # from its own server, never from a browser: a request with an Origin is refused whatever key it holds, so a key put in a web page is useless
            # dự án hay ứng dụng AI gửi số nó đã đo: khoá nằm trong header Authorization, bỏ qua cookie. Nó gửi từ máy chủ của chính nó,
            # không bao giờ từ trình duyệt: yêu cầu có Origin bị từ chối dù cầm khoá nào, nên khoá đặt trong trang web là vô dụng
            if self.headers.get("Origin"):
                self.reply(403, {"error": tx("Wrong origin")})
                return None
            token = self.bearer()
            key = TV.find(token, now, side=KIND_PROJECT) if token.startswith("prj_") else None
            if key:
                return RequestCtx("project:" + key["name"], None, "", now)
            self.note_revoked_key(token, now)
            self.reply(401, {"error": tx("This path needs a key for an AI project or application, sent as Authorization: Bearer. An admin makes one on the Admin page.")})
            return None
        if d.permission == PERM_MCP_KEY:
            # an AI tool on the MCP endpoint: its key is in the Authorization header and cookies are ignored. A tool sends no Origin;
            # a web page on another site does, and is refused whatever key it holds (the MCP transport asks for this check)
            # công cụ AI ở cổng MCP: khoá của nó nằm trong header Authorization và cookie bị bỏ qua. Công cụ thì không gửi Origin;
            # trang web ở nơi khác thì có gửi, và bị từ chối dù cầm khoá nào (kiểu truyền của MCP đòi bước kiểm này)
            origin = self.headers.get("Origin")
            if origin and urlparse(origin).netloc != self.headers.get("Host"):
                self.reply(403, {"error": tx("Wrong origin")})
                return None
            token = self.bearer()
            key = TV.find(token, now, side=KIND_MCP) if token.startswith("mcp_") else None
            if key:
                return RequestCtx("mcp:" + key["name"], WALL, "", now)
            self.note_revoked_key(token, now)
            self.reply(401, {"error": tx("This endpoint needs a key from the board, sent as Authorization: Bearer. Open /mcp/connect on the board to ask for one; an admin approves each key.")},
                       headers=(("WWW-Authenticate", 'Bearer realm="AI Worker board"'),))
            return None
        user, role = SESSIONS.user_and_role(cookie, now)
        if not user and SESSIONS.token_of(cookie).startswith("tv_"):
            self.note_revoked_key(SESSIONS.token_of(cookie), now)
        if d.permission != PERM_PUBLIC and not user:
            if d.is_page:
                self.reply_page(200, page_login())
            else:
                # a session that ended (this server started again, or it ran out) is an ordinary 401, not probing: an office shares one
                # address, and counting each open board would lock the whole office out of the login page. 404s and the limit of requests
                # per minute still count (security.BOT)
                # phiên đã hết (máy chủ này khởi động lại, hoặc hết hạn) là 401 bình thường, không phải dò: cả văn phòng chung một địa chỉ,
                # và đếm từng bảng đang mở sẽ khoá cả văn phòng khỏi trang đăng nhập. 404 và giới hạn số yêu cầu mỗi phút vẫn được đếm
                self.reply(401, {"error": tx("Not logged in")}, quiet=bool(SESSIONS.token_of(cookie)))
            return None
        # the browser always sends Origin with a fetch POST; account actions require it
        # trình duyệt luôn gửi Origin với fetch POST; thao tác về tài khoản thì bắt buộc phải có
        origin = self.headers.get("Origin")
        # a form on a page with no-referrer sends Origin: null, treated as no Origin; actions that require the exact origin still refuse it
        # form trên trang có no-referrer gửi Origin: null, coi như không có Origin; thao tác bắt buộc đúng nguồn vẫn từ chối
        if origin == "null" and d.origin_policy == ORIGIN_IF_PRESENT:
            # a page on another site can also choose no-referrer and send null; the browser's own Sec-Fetch-Site tells the two apart
            # một trang ở site khác cũng có thể chọn no-referrer và gửi null; Sec-Fetch-Site do chính trình duyệt gắn phân biệt được hai trường hợp
            if self.headers.get("Sec-Fetch-Site", "same-origin") not in ("same-origin", "none"):
                self.reply(403, {"error": tx("Wrong origin")})
                return None
            origin = None
        # a browser extension's own pages and service worker send their own origin; any other foreign page is refused
        # trang và service worker của tiện ích trình duyệt gửi nguồn của chính nó; mọi trang lạ khác bị từ chối
        if d.origin_policy == ORIGIN_EXTENSION and origin and origin.startswith("chrome-extension://"):
            origin = None
        if (d.origin_policy and origin and urlparse(origin).netloc != self.headers.get("Host")) or (d.origin_policy == ORIGIN_REQUIRED and not origin):
            self.reply(403, {"error": tx("Wrong origin")})
            return None
        y = RequestCtx(user, role, cookie, now)
        if d.permission in ROLES_ALLOWED and role not in ROLES_ALLOWED[d.permission]:
            if self.command == "POST":
                sys.stderr.write("%s: denied %s (%s)\n" % (self.path, user, role))
                self.audit_request(y, action="role-denied")
            if d.is_page:
                self.redirect_home()
            else:
                self.reply(403, {"error": tx("This account can only view")})
            return None
        return y

    def ingest_auth(self, header: str, now: float) -> bool:
        """A computer's own key (board/devicekeys.py) or the send key every package carries; which computer a key may send for is checked
        in ingest, once the body says which computer this is. False means a refusal has been sent.
        Khoá riêng của một máy (board/devicekeys.py) hoặc khoá gửi mà mọi gói cài đều mang; khoá được gửi cho máy nào thì kiểm ở ingest,
        khi phần thân đã nói đây là máy nào. False nghĩa là đã trả lời từ chối."""
        self.device_claims = None
        token = header[7:].strip()[:200] if header.startswith("Bearer ") else ""
        if token.startswith(PREFIX + "."):
            claims, reason = DEVICE_KEYS.check(token, now)
            if claims:
                self.device_claims = claims
                return True
            self.reply(401, {"error": reason})
            return False
        if key_matches(header, settings.INGEST_KEY):
            return True
        self.reply(401, {"error": "wrong ingest key"})
        return False

    def audit_request(self, y: "RequestCtx", **fields) -> None:
        AUDIT_LOG.write(actor=y.user, role=y.role, clientIp=self.client_ip(), path=self.path, **fields)

    def get_robots(self, y: "RequestCtx") -> None:
        self.reply_page(200, b"User-agent: *\nDisallow: /\n", content_type="text/plain; charset=utf-8")

    def get_home(self, y: "RequestCtx") -> None:
        if not y.user:
            if is_tv(self.headers.get("User-Agent", "")):
                return self.redirect_home(dest="/tv")
            return self.reply_page(200, page_login())
        if y.role == WALL and not has_3d_page():
            return self.reply(503, {"error": tx("The wall display page is missing")})
        self.reply_page(200, page_3d(y.user, y.role) if has_3d_page() else page_board(y.user, y.now, y.role))

    def get_board(self, y: "RequestCtx") -> None:
        self.reply_page(200, page_board(y.user, y.now, y.role))

    def get_tv(self, y: "RequestCtx") -> None:
        if y.user:
            return self.redirect_home()
        self.reply_page(200, page_tv(self.headers.get("User-Agent", "")))

    def is_paired_computer(self, y: "RequestCtx") -> bool:
        return bool(y.user) and SESSIONS.token_of(y.cookie).startswith("tv_")

    def get_mini(self, y: "RequestCtx") -> None:
        """The menu bar window. With ?h=<one-time code> it takes the paired computer's session and comes back without the code in the address.
        Khung thanh menu. Có ?h=<mã dùng một lần> thì nhận phiên của máy đã ghép rồi quay lại, địa chỉ không còn mã."""
        query = parse_qs(urlparse(self.path).query)
        code = query.get("h", [""])[0]
        # the tray opening the window says which language the person chose (?lang=en|vi), so the page and the tray menu agree
        # khay mở khung kèm ngôn ngữ người dùng đã chọn (?lang=en|vi), để trang và menu ở khay khớp nhau
        lang = query.get("lang", [""])[0]
        lang_cookie = ("lang=%s; Path=/; Max-Age=31536000; SameSite=Lax" % lang,) if lang in ("en", "vi") else ()
        if code:
            # a link from another site must not swap the browser's session (login CSRF): the real clients open this address themselves,
            # so the browser sends Sec-Fetch-Site: none, or no such header at all in an older web view
            # đường dẫn từ trang khác không được đổi phiên của trình duyệt (CSRF đăng nhập): ứng dụng thật tự mở địa chỉ này,
            # nên trình duyệt gửi Sec-Fetch-Site: none, hoặc không có header đó ở web view cũ
            if self.headers.get("Sec-Fetch-Site", "none") not in ("none", "same-origin"):
                return self.redirect_home(dest="/mini", extra_cookies=lang_cookie)
            # a person already logged in to this browser keeps their own session; only a paired computer's session is replaced
            # người đã đăng nhập trong trình duyệt này giữ phiên của mình; chỉ phiên của máy đã ghép mới bị thay
            if y.user and not self.is_paired_computer(y):
                return self.redirect_home(dest="/mini", extra_cookies=lang_cookie)
            token = MINI_HANDOFF.take(code, y.now)
            if token and TV.find(token, y.now):
                return self.redirect_home("session=%s; Path=/; Max-Age=%d; HttpOnly; SameSite=Strict" % (token, TV_SESSION_SECONDS), dest="/mini",
                                          extra_cookies=lang_cookie)
            return self.redirect_home(dest="/mini", extra_cookies=lang_cookie)
        if lang_cookie:
            return self.redirect_home(dest="/mini", extra_cookies=lang_cookie)
        self.reply_page(200, page_mini(bool(y.user)))

    def get_mini_logo(self, y: "RequestCtx") -> None:
        """The logo at the top of the small window, the same one the menu bar icon uses (MENUBAR_ICON_DIR, else the shipped one); black or white for a light or dark background.
        Logo ở đầu khung nhỏ, đúng logo biểu tượng thanh menu đang dùng (MENUBAR_ICON_DIR, không thì logo đi kèm); bản đen hoặc trắng cho nền sáng hay tối."""
        self.reply_page(200, self.mini_logo("white" if self.path.endswith("white.png") else "black"), content_type="image/png", cache_control="private, max-age=86400")

    @staticmethod
    def mini_logo(color: str) -> bytes:
        own = os.path.join(MENUBAR_ICON_DIR, "icon-%s.png" % color) if MENUBAR_ICON_DIR else ""
        path = own if own and os.path.isfile(own) else os.path.join(packages.MENUBAR_DIR, "icons", "generic-%s.png" % color)
        with open(path, "rb") as f:
            return f.read()

    def get_mini_pair(self, y: "RequestCtx") -> None:
        self.reply_page(200, page_mini_pair())

    def get_mini_pair_js(self, y: "RequestCtx") -> None:
        self.reply_page(200, MINI_PAIR_JS.encode(), content_type="text/javascript; charset=utf-8", cache_control="no-cache")

    def mini_self_pair(self, y: "RequestCtx") -> None:
        """A manager pairs their own menu bar computer with their account and OTP: same limits as logging in, the request must come from the same IP,
        at most MENUBAR_PER_ACCOUNT computers, viewer or admin only. Nobody else needs to approve.
        Quản lý tự ghép máy thanh menu bằng tài khoản và OTP: cùng giới hạn như đăng nhập, yêu cầu phải cùng IP,
        tối đa MENUBAR_PER_ACCOUNT máy, chỉ vai xem hoặc quản trị. Không cần ai khác duyệt."""
        ip = self.client_ip()
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if n <= 0 or n > 1024:
            return self.reply(413, {"error": tx("Too large")})
        try:
            body = json.loads(self.rfile.read(n), parse_constant=refuse_constant)
            if not isinstance(body, dict):
                raise ValueError("body")
        except (ValueError, RecursionError):
            return self.reply(400, {"error": tx("Invalid format")})
        code = str(body.get("code") or "")
        if not re.fullmatch(r"[0-9]{8}", code):
            return self.reply(400, {"error": tx("The code is wrong or has expired")})
        now = time.time()
        account = SESSIONS.check_otp(str(body.get("account") or "")[:120], str(body.get("otp") or "").strip(), ip, now)
        if account == BLOCKED:
            return self.reply(429, {"error": tx("Too many wrong tries. Try again in 15 minutes.")})
        if not account:
            AUDIT_LOG.write(action="menubar-pair-failed", clientIp=ip)
            return self.reply(401, {"error": tx("Wrong name or code, or the code was already used. Wait for a new code and enter it again.")})
        if ACCOUNTS.role_of(account) not in (ADMIN, VIEWER):
            return self.reply(403, {"error": tx("This account cannot pair a menu bar computer")})
        try:
            replaced = TV_PAIRING.self_approve(code, account, ip, now, TV.owned_by(account, now), same_place,
                                               lambda a, m: TV.owned_row(a, m, now))
        except MenubarLimit as e:
            return self.reply(409, {"error": str(e)})
        except ValueError as e:
            AUDIT_LOG.write(action="menubar-pair-refused", actor=account, clientIp=ip)
            return self.reply(400, {"error": str(e)})
        # the same computer pairing again: its old row goes when the new one is made, and the log says which
        # chính máy đó ghép lại: dòng cũ của nó bị bỏ khi dòng mới được tạo, và nhật ký ghi rõ dòng nào
        AUDIT_LOG.write(action="menubar-self-pair", actor=account, clientIp=ip, **({"replaces": replaced} if replaced else {}))
        self.reply(200, {"ok": True})

    def get_mini_state(self, y: "RequestCtx") -> None:
        if not self.is_paired_computer(y):
            return self.reply(403, {"error": tx("Only a paired computer can do this")})
        token = SESSIONS.token_of(y.cookie)
        # the menu bar script asks every minute: a computer still in use is renewed like a TV screen, up to TV_CEILING_SECONDS
        # script thanh menu hỏi mỗi phút: máy còn dùng thì gia hạn như màn hình TV, tới TV_CEILING_SECONDS thì phải ghép lại
        TV.touch(token, self.client_ip(), y.now)
        self.reply(200, mini_state(token, y.now, invite=not self.headers.get("X-Mini-Panel")))

    def get_app_update(self, y: "RequestCtx") -> None:
        """A paired menu bar app updating itself. /mini/app/mac gives the signed manifest; /mini/app/mac/package gives the package,
        only against a one-time ticket from POST /mini/app/ticket sent in the X-Ticket header, so a copied request or address fetches nothing.
        App thanh menu đã ghép tự cập nhật. /mini/app/mac trả bản kê có chữ ký; /mini/app/mac/package trả gói, chỉ khi có vé dùng
        một lần từ POST /mini/app/ticket gửi trong header X-Ticket, nên chép lại yêu cầu hay địa chỉ cũng không tải được gì."""
        if not self.is_paired_computer(y):
            return self.reply(403, {"error": tx("Only a paired computer can do this")})
        system = self.path.split("/")[3]
        package = app_package(system)
        if not package:
            return self.reply(404, {"error": tx("Not found")})
        if not self.path.endswith("/package"):
            return self.reply(200, {"manifest": package["manifest"], "signature": package["signature"]})
        token = SESSIONS.token_of(y.cookie)
        if not token or APP_TICKETS.take(self.headers.get("X-Ticket", "")[:64], y.now) != token:
            return self.reply(403, {"error": tx("Ticket missing or used")})
        with open(package["path"], "rb") as f:
            body = f.read()
        AUDIT_LOG.write(action="menubar-app-update", tv=TV.id_of(token), system=system, clientIp=self.client_ip())
        self.reply_page(200, body, content_type={"mac": "application/zip", "windows": "application/x-msi"}.get(system, "application/x-tar"))

    def get_staff_app_update(self, y: "RequestCtx") -> None:
        """The menu bar app on a staff computer updating itself with this computer's own key, as it has no manager's sign-in. /app/staff/mac
        (windows, linux) gives the same signed manifest as /mini/app/mac; /app/staff/mac/package gives the package, a few times an hour per computer. The app checks
        the signature against the key it carries, so the server only hands out what an admin's release signed. Never from a web page.
        App thanh menu trên máy nhân viên tự cập nhật bằng khoá riêng của máy này, vì máy không có phiên đăng nhập của quản lý.
        /app/staff/mac (windows, linux) trả cùng bản kê có chữ ký như /mini/app/mac; /app/staff/mac/package trả gói, vài lần mỗi giờ cho mỗi máy. App kiểm
        chữ ký bằng khoá nó mang theo, nên máy chủ chỉ phát được thứ mà bản phát hành của quản trị đã ký. Không bao giờ từ trang web."""
        if self.headers.get("Origin"):
            return self.reply(403, {"error": tx("Wrong origin")})
        token = self.bearer()
        claims, reason = DEVICE_KEYS.check(token, y.now) if token.startswith(PREFIX + ".") else (None, "use this computer's own key")
        if not claims:
            return self.reply(401, {"error": reason}, quiet=True)
        system = self.path.split("/")[3]
        package = app_package(system)
        if not package:
            return self.reply(404, {"error": tx("Not found")})
        if not self.path.endswith("/package"):
            return self.reply(200, {"manifest": package["manifest"], "signature": package["signature"]})
        if not STAFF_APP_LIMIT.allow(claims["device"], y.now):
            return self.reply(429, {"error": tx("Too many tries. Wait a few minutes, then try again.")})
        with open(package["path"], "rb") as f:
            body = f.read()
        AUDIT_LOG.write(action="menubar-app-update", device=claims["device"], system=system, clientIp=self.client_ip())
        self.reply_page(200, body, content_type={"mac": "application/zip", "windows": "application/x-msi"}.get(system, "application/x-tar"))

    def get_staff_viewer_update(self, y: "RequestCtx") -> None:
        """AI Worker Viewer updates for a staff computer's Tunnel (packaging/tunnel/viewerupdate.go): /app/staff/viewer/<system-chip> gives
        the signed manifest, /package the package, a few times an hour per computer. Only through Tunnel, from an address a staff place
        holds: the Tunnel service has no other key. It checks the signature with keys compiled into it, so the server only hands out what
        an admin signed. Never from a web page.
        Bản cập nhật AI Worker Viewer cho Tunnel của máy nhân viên (packaging/tunnel/viewerupdate.go): /app/staff/viewer/<hệ-chip> trả
        bản kê có chữ ký, /package trả gói, vài lần mỗi giờ cho mỗi máy. Chỉ qua Tunnel, từ địa chỉ một chỗ nhân viên đang giữ: dịch vụ
        Tunnel không có khoá nào khác. Nó kiểm chữ ký bằng khoá biên dịch sẵn, nên máy chủ chỉ phát được thứ quản trị đã ký. Không bao giờ
        từ trang web."""
        ip = self.client_ip()
        if self.headers.get("Origin"):
            return self.reply(403, {"error": tx("Wrong origin")})
        if not tunnel.staff_place(ip):
            return self.reply(403, {"error": tx("Only a staff computer in Tunnel can fetch this.")}, quiet=True)
        target = self.path.split("/")[4]
        update = packages.viewer_update(target)
        if not update:
            return self.reply(404, {"error": tx("Not found")}, quiet=True)
        if not self.path.endswith("/package"):
            return self.reply(200, {"manifest": update["manifest"], "signature": update["signature"]})
        if not STAFF_APP_LIMIT.allow("viewer " + ip, y.now):
            return self.reply(429, {"error": tx("Too many tries. Wait a few minutes, then try again.")})
        with open(update["path"], "rb") as f:
            body = f.read()
        AUDIT_LOG.write(action="viewer-update-download", address=ip, system=target, clientIp=ip)
        self.reply_page(200, body, content_type="application/octet-stream")

    def post_staff_viewer_state(self, y: "RequestCtx") -> None:
        """What a staff computer's Tunnel says after a Viewer update round: the version, the update's serial and how it went, nothing else
        (board/tunnel.py viewer_report). Only through Tunnel, for the place that address holds.
        Những gì Tunnel của máy nhân viên báo sau một vòng cập nhật Viewer: số bản, số thứ tự bản cập nhật và kết quả, không gì khác
        (board/tunnel.py viewer_report). Chỉ qua Tunnel, cho chỗ mà địa chỉ đó giữ."""
        ip = self.client_ip()
        if self.headers.get("Origin"):
            return self.reply(403, {"error": tx("Wrong origin")})
        if not tunnel.staff_place(ip):
            return self.reply(403, {"error": tx("Only a staff computer in Tunnel can fetch this.")}, quiet=True)
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if not 0 < n <= 1024:
            return self.reply(413 if n else 400, {"error": tx("Invalid request")})
        try:
            body = json.loads(self.rfile.read(n), parse_constant=refuse_constant)
        except ValueError:
            return self.reply(400, {"error": tx("Invalid request")})
        if not tunnel.viewer_report(ip, body, y.now):
            return self.reply(400, {"error": tx("Invalid request")})
        if body.get("result") in ("installed", "failed"):
            AUDIT_LOG.write(action="viewer-update-" + body["result"], address=ip, version=str(body.get("version") or "")[:20], clientIp=ip)
        self.reply(200, {"ok": True})

    def get_staff_tunnel_update(self, y: "RequestCtx") -> None:
        """Tunnel's own updates for a staff computer's Tunnel (packaging/tunnel/tunnelupdate.go): /app/staff/tunnel/<system-chip> gives the
        signed manifest, /package the program. The same checks as the Viewer's (get_staff_viewer_update): only through Tunnel, from an
        address a staff place holds, never from a web page, a few times an hour. An update not yet opened to every computer goes only to
        the ones an admin ticked to try it first (board/tunnel.py may_take_update); the others hear there is none.
        Bản cập nhật của chính Tunnel cho Tunnel của máy nhân viên (packaging/tunnel/tunnelupdate.go): /app/staff/tunnel/<hệ-chip> trả bản
        kê có chữ ký, /package trả chương trình. Cùng phép kiểm như của Viewer (get_staff_viewer_update): chỉ qua Tunnel, từ địa chỉ một chỗ
        nhân viên đang giữ, không bao giờ từ trang web, vài lần mỗi giờ. Bản cập nhật chưa mở cho mọi máy chỉ tới các máy quản trị đã tích
        để thử trước (board/tunnel.py may_take_update); máy khác được báo là không có."""
        ip = self.client_ip()
        if self.headers.get("Origin"):
            return self.reply(403, {"error": tx("Wrong origin")})
        if not tunnel.staff_place(ip):
            return self.reply(403, {"error": tx("Only a staff computer in Tunnel can fetch this.")}, quiet=True)
        target = self.path.split("/")[4]
        update = packages.tunnel_update(target)
        if not update or not tunnel.may_take_update(ip, update["serial"]):
            return self.reply(404, {"error": tx("Not found")}, quiet=True)
        if not self.path.endswith("/package"):
            return self.reply(200, {"manifest": update["manifest"], "signature": update["signature"]})
        if not STAFF_APP_LIMIT.allow("tunnel " + ip, y.now):
            return self.reply(429, {"error": tx("Too many tries. Wait a few minutes, then try again.")})
        with open(update["path"], "rb") as f:
            body = f.read()
        AUDIT_LOG.write(action="tunnel-update-download", address=ip, system=target, version=update["version"], clientIp=ip)
        self.reply_page(200, body, content_type="application/octet-stream")

    def post_staff_tunnel_state(self, y: "RequestCtx") -> None:
        """What a staff computer's Tunnel says about its own update (board/tunnel.py tunnel_report). Only through Tunnel, for the place that
        address holds: a 200 here is what a new Tunnel waits for before it counts itself as working, so it must never come any other way.
        Những gì Tunnel của máy nhân viên báo về bản cập nhật của chính nó (board/tunnel.py tunnel_report). Chỉ qua Tunnel, cho chỗ mà địa
        chỉ đó giữ: 200 ở đây là thứ Tunnel mới chờ trước khi tự coi là chạy được, nên không bao giờ được tới bằng đường khác."""
        ip = self.client_ip()
        if self.headers.get("Origin"):
            return self.reply(403, {"error": tx("Wrong origin")})
        if not tunnel.staff_place(ip):
            return self.reply(403, {"error": tx("Only a staff computer in Tunnel can fetch this.")}, quiet=True)
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if not 0 < n <= 1024:
            return self.reply(413 if n else 400, {"error": tx("Invalid request")})
        try:
            body = json.loads(self.rfile.read(n), parse_constant=refuse_constant)
        except ValueError:
            return self.reply(400, {"error": tx("Invalid request")})
        if not tunnel.tunnel_report(ip, body, y.now):
            return self.reply(400, {"error": tx("Invalid request")})
        if body.get("result") in ("installed", "rolled-back", "failed"):
            AUDIT_LOG.write(action="tunnel-update-" + body["result"], address=ip, version=str(body.get("offered") or body.get("version") or "")[:20],
                            clientIp=ip)
        self.reply(200, {"ok": True})

    def staff_viewer_open(self, y: "RequestCtx") -> None:
        """The open window of a staff computer's AI Worker Viewer (board/viewopen.py), for that computer's Tunnel service
        (packaging/tunnel/viewopen.go): GET reads its state and the limit, never the password; POST opens it, closes it or reports a
        session. Only through Tunnel, for the place that address holds, never from a web page, a few times a minute at most.
        Cửa mở của AI Worker Viewer trên máy nhân viên (board/viewopen.py), cho dịch vụ Tunnel của máy đó (packaging/tunnel/viewopen.go):
        GET đọc trạng thái và mức đặt, không bao giờ có mật khẩu; POST mở, đóng hay báo một phiên. Chỉ qua Tunnel, cho chỗ mà địa chỉ đó
        giữ, không bao giờ từ trang web, nhiều nhất vài lần một phút."""
        ip = self.client_ip()
        if self.headers.get("Origin"):
            return self.reply(403, {"error": tx("Wrong origin")})
        if not tunnel.staff_place(ip):
            return self.reply(403, {"error": tx("Only a staff computer in Tunnel can fetch this.")}, quiet=True)
        if not VIEWER_OPEN_LIMIT.allow(ip, y.now):
            return self.reply(429, {"error": tx("Too many tries. Wait a few minutes, then try again.")})
        if self.command == "GET":
            return self.reply(200, viewopen.staff_state(ip, y.now))
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if not 0 < n <= 1024:
            return self.reply(413 if n else 400, {"error": tx("Invalid request")})
        try:
            body = json.loads(self.rfile.read(n), parse_constant=refuse_constant)
            answer = viewopen.staff_post(ip, body, y.now)
        except ValueError:
            return self.reply(400, {"error": tx("Invalid request")})
        if "seconds" in body and not answer["open"]:
            return self.reply(403, dict(answer, error=tx("The admins have turned this off.")))
        self.reply(200, answer)

    def post_app_ticket(self, y: "RequestCtx") -> None:
        if not self.is_paired_computer(y):
            return self.reply(403, {"error": tx("Only a paired computer can do this")})
        try:
            ticket = APP_TICKETS.issue(SESSIONS.token_of(y.cookie), y.now)
        except ValueError as e:
            return self.reply(429, {"error": str(e)})
        self.reply(200, {"ticket": ticket})

    def get_ext_state(self, y: "RequestCtx") -> None:
        """The browser extension asks every minute with its key: renewed like a TV screen, seen on the Admin page like one.
        Tiện ích trình duyệt hỏi mỗi phút bằng khoá của nó: gia hạn như màn hình TV, hiện trên trang Quản trị như màn hình."""
        token = self.bearer()
        TV.touch(token, self.client_ip(), y.now)
        TV_STATUS.mark_seen(TV.id_of(token), "", y.now)
        self.reply(200, ext_state(y.now))

    def get_ext_mini(self, y: "RequestCtx") -> None:
        """The menu bar window's page for the extension's popup, in ?lang=en|vi (else the request's language). Needs no cookie:
        the popup copies its words and layout and runs its own copy of mini.js, which reads /ext/data.
        Trang khung thanh menu cho cửa sổ nhỏ của tiện ích, theo ?lang=en|vi (không có thì theo ngôn ngữ của yêu cầu). Không cần cookie:
        cửa sổ nhỏ chép chữ và bố cục rồi chạy bản mini.js của nó, bản này đọc /ext/data."""
        lang = parse_qs(urlparse(self.path).query).get("lang", [""])[0]
        if lang in ("en", "vi"):
            REQUEST.lang = lang
        self.reply_page(200, page_mini(True, browser=True))

    def get_ext_data(self, y: "RequestCtx") -> None:
        """What /data gives a wall screen, for the extension's popup: the same view the menu bar window reads, renewed like /ext/state.
        Những gì /data đưa cho màn hình treo tường, cho cửa sổ nhỏ của tiện ích: cùng phần khung thanh menu đọc, gia hạn như /ext/state."""
        token = self.bearer()
        TV.touch(token, self.client_ip(), y.now)
        TV_STATUS.mark_seen(TV.id_of(token), "", y.now)
        self.reply_page(200, VIEWS.json(WALL, y.now), content_type="application/json; charset=utf-8")

    def ext_unpair(self, y: "RequestCtx") -> None:
        """The browser extension unpairs itself: its key stops working on the server at once, not only in the browser.
        Tiện ích trình duyệt tự bỏ ghép: khoá của nó hết dùng được trên máy chủ ngay, không chỉ bị quên trong trình duyệt."""
        tv_id = TV.id_of(self.bearer())
        kind = TV.d.get(tv_id, {}).get("kind", "")
        try:
            name = TV.revoke(tv_id)
        except ValueError as e:
            return self.reply(400, {"error": str(e)[:200]})
        AUDIT_LOG.write(action="tv-unpaired-itself", tv=name, id=tv_id, **({"kind": kind} if kind else {}), clientIp=self.client_ip())
        self.reply(200, {"ok": True})

    def get_tg_app(self, y: "RequestCtx") -> None:
        """The board's window inside Telegram, in ?lang=en|vi (else the request's language). The page holds no numbers: its script
        reads Telegram's signed fields from the address and asks /tg/session for a session first.
        Khung bảng bên trong Telegram, theo ?lang=en|vi (không có thì theo ngôn ngữ của yêu cầu). Trang không chứa số liệu: script của nó
        đọc các trường Telegram đã ký trong địa chỉ và xin /tg/session một phiên trước."""
        lang = parse_qs(urlparse(self.path).query).get("lang", [""])[0]
        if lang in ("en", "vi"):
            REQUEST.lang = lang
        self.reply_page(200, page_mini(True, telegram=True))

    def get_tg_file(self, y: "RequestCtx") -> None:
        """The window's own script and the menu bar window's script and style, served under /tg/ with no login.
        Script riêng của khung và script, kiểu trình bày của khung thanh menu, phục vụ dưới /tg/ không cần đăng nhập."""
        file_name = {"/tg/app.js": "tg-app.js", "/tg/mini.js": "mini.js", "/tg/mini.css": "mini.css"}[self.path.split("?", 1)[0]]
        with open(os.path.join(assets.STATIC_DIR, file_name), "rb") as f:
            data = f.read()
        if file_name == "mini.css":
            # the logo inside the style: a phone away from the office may reach only the /tg/ paths, not /mini/
            # logo nằm ngay trong kiểu trình bày: điện thoại ở ngoài văn phòng chỉ tới được các đường /tg/, không tới được /mini/
            for color in ("black", "white"):
                data = data.replace(b"/mini/logo-%s.png" % color.encode(), b"data:image/png;base64," + base64.b64encode(self.mini_logo(color)))
        self.reply_page(200, data, content_type=("text/css" if file_name.endswith(".css") else "text/javascript") + "; charset=utf-8", cache_control="no-cache")

    def tg_session(self, y: "RequestCtx") -> None:
        """Telegram's signed fields in, a session out, for a chat an admin approved and allowed the window. A wrong signature counts as
        probing; fields that are only too old do not, so a phone left open for a while cannot get its office blocked.
        Nhận các trường Telegram đã ký, trả một phiên, cho chat đã được quản trị duyệt và cho mở khung. Chữ ký sai tính là dò;
        các trường chỉ quá cũ thì không, để một điện thoại để mở lâu không làm cả văn phòng bị chặn."""
        ip = self.client_ip()
        if not tgapp.SESSION_LIMIT_IP.allow(ip, y.now):
            return self.reply(429, {"error": tx("Too many tries. Try again in a minute.")})
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if n <= 0 or n > tgapp.INIT_DATA_MAX_BYTES + 256:
            return self.reply(413, {"error": tx("Too large")})
        try:
            body = json.loads(self.rfile.read(n), parse_constant=refuse_constant)
            raw = body.get("initData") if isinstance(body, dict) else None
        except ValueError:
            return self.reply(400, {"error": tx("Not JSON")})
        telegram_id = tgapp.check_init_data(raw, settings.TELEGRAM_APP_KEY, y.now)
        if not telegram_id:
            # the same fields with a signature that still holds, only too old: a quiet answer; anything else is counted against the IP
            # cùng các trường với chữ ký vẫn đúng, chỉ quá cũ: trả lời êm; mọi thứ khác bị tính vào IP
            stale = self.signed_but_old(raw)
            # once per address in a while, and a cap for all addresses together: /tg/ may be open to the Internet
            # mỗi địa chỉ một lần trong một khoảng, và một mức chung cho mọi địa chỉ: /tg/ có thể đang mở ra Internet
            logged = tgapp.refusal_to_log(ip, y.now)
            if logged:
                AUDIT_LOG.write(action="telegram-app-refused", reason="many" if logged == "many" else ("old" if stale else "signature"), clientIp=ip)
            return self.reply(401, {"error": tx("Close this window and open it again from the chat.")}, quiet=stale)
        chat_row = tgapp.allowed_chat(telegram_id, y.now)
        if not chat_row or not tgapp.SESSION_LIMIT_CHAT.allow(telegram_id, y.now):
            AUDIT_LOG.write(action="telegram-app-refused", reason="not-allowed" if not chat_row else "rate", telegramId=telegram_id, clientIp=ip)
            return self.reply(403, {"error": tx("This chat may not open the board's window. Ask an admin of the board.")}, quiet=True)
        if not tgapp.opens_from_here(chat_row, self.from_away()):
            AUDIT_LOG.write(action="telegram-app-refused", reason="away", telegramId=telegram_id, clientIp=ip)
            return self.reply(403, {"error": tx("This chat opens the board's window from the office network only. Ask an admin of the board.")}, quiet=True)
        token = tgapp.SESSIONS.issue(telegram_id, y.now)
        # opening the window is use of the chat, as a message to the bot is: without this a chat that only opens it ends after 30 days
        # mở khung là có dùng chat, như nhắn tin cho bot: thiếu dòng này thì chat chỉ mở khung sẽ hết hạn sau 30 ngày
        TV.touch(chat_key(telegram_id), "", y.now, KIND_TELEGRAM)
        chat_id = TV.id_of(chat_key(telegram_id))
        TV_STATUS.mark_seen(chat_id, "", y.now)
        AUDIT_LOG.write(action="telegram-app-open", tv=chat_row["name"], id=chat_id, kind=KIND_TELEGRAM, clientIp=ip)
        self.reply(200, {"token": token})

    @staticmethod
    def signed_but_old(raw) -> bool:
        """Whether Telegram signed these fields, whatever their age: told apart from a forged signature only to choose how to answer.
        Telegram có ký các trường này không, bất kể chúng cũ bao lâu: chỉ để phân biệt với chữ ký giả khi chọn cách trả lời."""
        if not isinstance(raw, str):
            return False
        signed = re.search(r"(?:^|&)auth_date=([0-9]{1,12})(?:&|$)", raw)
        return bool(signed) and tgapp.check_init_data(raw, settings.TELEGRAM_APP_KEY, int(signed.group(1))) is not None

    def get_tg_data(self, y: "RequestCtx") -> None:
        """What the menu bar window reads, for the window inside Telegram: the wall view, as for the browser extension, to a chat that reads
        each person; the team's totals and no person to a chat that reads totals only. Neither shows more than the chat's own answers do.
        Thứ khung thanh menu đọc, cho khung bên trong Telegram: phần màn hình treo tường, như với tiện ích trình duyệt, cho chat được đọc
        từng người; số tổng của cả team và không có người nào cho chat chỉ được đọc tổng. Không bên nào thấy hơn các câu trả lời của chính chat đó."""
        telegram_id = y.user[len("tg:"):]
        if not tgapp.DATA_LIMIT.allow(telegram_id, y.now):
            return self.reply(429, {"error": tx("Too many tries. Try again in a minute.")}, quiet=True)
        TV_STATUS.mark_seen(TV.id_of(chat_key(telegram_id)), "", y.now)
        chat = TV.d.get(TV.id_of(chat_key(telegram_id)), {})
        b = json.dumps(totals_view(y.now), ensure_ascii=False).encode() if tgapp.totals_only(chat) else VIEWS.json(WALL, y.now)
        self.reply_page(200, b, content_type="application/json; charset=utf-8")

    def get_tg_state(self, y: "RequestCtx") -> None:
        """The chat's own alert setting, for the window's settings tab: off until the chat turns it on (board/alerts.py).
        Cài đặt báo của chính chat, cho thẻ cài đặt của khung: tắt cho tới khi chat tự bật (board/alerts.py)."""
        row = TV.d.get(TV.id_of(chat_key(y.user[len("tg:"):])), {})
        minutes = row.get("notifyMinutes") if row.get("notifyMinutes") in MINI_NOTIFY_MINUTES else 10
        self.reply(200, {"notify": row.get("notify") is True, "notifyMinutes": minutes})

    def tg_settings(self, y: "RequestCtx") -> None:
        """The window turns the chat's alerts on or off and sets the minutes, in the window's language.
        Khung bật hay tắt tin báo của chat và đặt số phút, theo ngôn ngữ của khung."""
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if n <= 0 or n > 1024:
            return self.reply(413, {"error": tx("Too large")})
        try:
            body = json.loads(self.rfile.read(n), parse_constant=refuse_constant)
            minutes = body.get("notifyMinutes") if isinstance(body, dict) else None
            if not isinstance(body.get("notify"), bool) or minutes not in MINI_NOTIFY_MINUTES or isinstance(minutes, bool):
                raise ValueError
        except (ValueError, AttributeError):
            return self.reply(400, {"error": tx("Invalid settings")})
        telegram_id = y.user[len("tg:"):]
        chat_id = TV.id_of(chat_key(telegram_id))
        row = TV.set_alerts(chat_id, body["notify"], minutes, body.get("lang") if body.get("lang") in ("en", "vi") else "")
        AUDIT_LOG.write(action="telegram-alerts-on" if body["notify"] else "telegram-alerts-off", tv=row["name"], id=chat_id, kind=KIND_TELEGRAM, minutes=minutes)
        self.reply(200, {"ok": True})

    def tg_unpair(self, y: "RequestCtx") -> None:
        """The window disconnects its own chat, as /stop in the chat does: the chat reads nothing more until an admin approves it again.
        Khung ngắt chính chat của nó, như gõ /stop trong chat: chat không đọc được gì nữa cho tới khi quản trị duyệt lại."""
        telegram_id = y.user[len("tg:"):]
        chat_id = TV.id_of(chat_key(telegram_id))
        try:
            name = TV.revoke(chat_id)
        except ValueError as e:
            return self.reply(400, {"error": str(e)[:200]})
        tgapp.SESSIONS.end_chat(telegram_id)
        AUDIT_LOG.write(action="telegram-stop", tv=name, id=chat_id, kind=KIND_TELEGRAM, via="window")
        self.reply(200, {"ok": True})

    def phone_code(self, y: "RequestCtx") -> None:
        """/ai-worker:phone asks for a pairing code with this computer's own key, never with the shared key and never from a web page:
        the code carries which computer asked, so the chat that types it hears only about that computer (board/phone.py).
        /ai-worker:phone xin mã ghép bằng khoá riêng của máy này, không bao giờ bằng khoá chung và không bao giờ từ trang web:
        mã mang theo máy đã xin, nên chat gõ mã đó chỉ nghe báo về đúng máy đó (board/phone.py)."""
        if self.headers.get("Origin"):
            return self.reply(403, {"error": tx("Wrong origin")})
        token = self.bearer()
        claims, reason = DEVICE_KEYS.check(token, y.now) if token.startswith(PREFIX + ".") else (None, "use this computer's own key")
        if not claims:
            return self.reply(401, {"error": reason}, quiet=True)
        if not phone.CODE_LIMIT.allow(claims["device"], y.now):
            return self.reply(429, {"error": tx("Too many tries. Try again in a few minutes.")}, quiet=True)
        code = phone.CODES.issue(claims["device"], y.now)
        if not code:
            return self.reply(429, {"error": tx("Too many tries. Try again in a few minutes.")})
        account, name = (INGEST_GATE.identities.get(claims["device"]) or ["", ""])[:2]
        AUDIT_LOG.write(action="phone-code", account=account, name=name, clientIp=self.client_ip())
        self.reply(200, {"code": phone.shown(code), "minutes": phone.CODE_SECONDS // 60})

    def tg_chat_of(self, y: "RequestCtx") -> tuple:
        telegram_id = y.user[len("tg:"):]
        chat_id = TV.id_of(chat_key(telegram_id))
        return telegram_id, chat_id, TV.d.get(chat_id, {})

    def get_tg_phone(self, y: "RequestCtx") -> None:
        """The chat's own computers and what each is doing now, for the window. Nothing about anyone else.
        Các máy của chính chat và mỗi máy đang làm gì, cho khung. Không có gì về người khác."""
        _, chat_id, row = self.tg_chat_of(y)
        devices = [d for d in row.get("phoneDevices") or [] if isinstance(d, str)]
        out = {"computers": phone.states(devices, INGEST_GATE.identities, y.now), "max": phone.PAIRED_MAX}
        # with approving from a phone turned on: which computers are in away mode, and their open requests (kind only)
        # khi việc duyệt từ điện thoại đang bật: máy nào đang ở chế độ rời máy, và các yêu cầu đang mở của chúng (chỉ có loại)
        if approvals.turned_on():
            for c, device in zip(out["computers"], devices):
                c["away"] = int(approvals.REQUESTS.away_until(device, y.now) * 1000)
            out["asks"] = approvals.REQUESTS.open_for(devices, y.now)
            # whether this chat still has to type the away code: once in VERIFIED_DAYS, not at every away mode
            # chat này còn phải gõ mã rời máy không: một lần trong VERIFIED_DAYS ngày, không phải mỗi lần rời máy
            out["needsCode"] = not approvals.VERIFIED.until(chat_id, y.now)
            out["shell"] = approvals.shell_on()
        self.reply(200, out)

    def tg_phone_pair(self, y: "RequestCtx") -> None:
        """The window pairs its own chat with the computer that showed the code. Every try counts, right or wrong.
        Khung ghép chính chat của nó với máy đã hiện mã. Mỗi lần thử đều đếm, đúng hay sai."""
        body = self.read_small_json(512)
        if body is None:
            return
        telegram_id, chat_id, row = self.tg_chat_of(y)
        if not phone.CLAIM_LIMIT.allow(telegram_id, y.now):
            return self.reply(429, {"error": tx("Too many tries. Try again in a few minutes.")}, quiet=True)
        device = phone.CODES.claim(body.get("code"), y.now)
        if not device:
            AUDIT_LOG.write(action="phone-pair-refused", tv=row.get("name", ""), id=chat_id, kind=KIND_TELEGRAM)
            return self.reply(400, {"error": tx("Wrong or old code. Type /ai-worker:phone on your computer for a new one.")}, quiet=True)
        devices = [d for d in row.get("phoneDevices") or [] if isinstance(d, str) and d != device] + [device]
        TV.set_phone(chat_id, devices[-phone.PAIRED_MAX:])
        # a new pairing asks for the away code again
        # ghép mới thì hỏi lại mã rời máy
        approvals.VERIFIED.forget(chat_id)
        account, name = (INGEST_GATE.identities.get(device) or ["", ""])[:2]
        AUDIT_LOG.write(action="phone-pair", tv=row.get("name", ""), id=chat_id, kind=KIND_TELEGRAM, account=account, name=name)
        self.reply(200, {"ok": True})

    def tg_phone_unpair(self, y: "RequestCtx") -> None:
        """The window unpairs every computer of its chat; the chat itself stays.
        Khung bỏ ghép mọi máy của chat; chính chat vẫn còn."""
        telegram_id, chat_id, row = self.tg_chat_of(y)
        TV.set_phone(chat_id, [])
        phone.WAITS.forget(telegram_id)
        approvals.VERIFIED.forget(chat_id)
        AUDIT_LOG.write(action="phone-unpair", tv=row.get("name", ""), id=chat_id, kind=KIND_TELEGRAM)
        self.reply(200, {"ok": True})

    def device_of(self, y: "RequestCtx"):
        """The computer of this computer's own key in the Authorization header, never the shared key, never from a web page; None
        means a refusal has been sent.
        Máy của khoá riêng nằm trong header Authorization, không bao giờ là khoá chung, không bao giờ từ trang web; None nghĩa là đã
        trả lời từ chối."""
        if self.headers.get("Origin"):
            self.reply(403, {"error": tx("Wrong origin")})
            return None
        token = self.bearer()
        claims, reason = DEVICE_KEYS.check(token, y.now) if token.startswith(PREFIX + ".") else (None, "use this computer's own key")
        if not claims:
            self.reply(401, {"error": reason}, quiet=True)
            return None
        return claims["device"]

    def who_of(self, device: str) -> dict:
        account, name = (INGEST_GATE.identities.get(device) or ["", ""])[:2]
        return {"account": account, "name": name}

    def approve_device(self, y: "RequestCtx") -> None:
        """What the computer asks while its person is away: /approve/away turns away mode on or off (and gives its code), /approve/open
        puts one request with only its kind and, for a file, inside or outside the folder Claude works in,
        /approve/poll waits for the owner's answer. Only a computer paired with a chat (board/phone.py).
        Những gì máy hỏi khi người dùng vắng mặt: /approve/away bật hay tắt chế độ rời máy (và cấp mã của nó), /approve/open đặt một yêu cầu
        chỉ kèm loại của nó và, với file, là trong hay ngoài thư mục Claude đang làm, /approve/poll
        chờ câu trả lời của chủ máy. Chỉ máy đã ghép với một chat (board/phone.py)."""
        device = self.device_of(y)
        if device is None:
            return
        # only a shell command, with its sealed box, may be longer than the few words of the others
        # chỉ lệnh shell, kèm hộp niêm phong của nó, mới được dài hơn vài chữ của các loại khác
        boxed = self.path == "/approve/open" and approvals.shell_on()
        body = self.read_small_json(approvals.SHELL_BODY_MAX if boxed else approvals.BODY_MAX)
        if body is None:
            return
        if boxed and body.get("kind") != approvals.SHELL and int(self.headers.get("Content-Length") or 0) > approvals.BODY_MAX:
            return self.reply(413, {"error": tx("Too large")})
        who = self.who_of(device)
        if self.path == "/approve/poll":
            # the prompt was answered at the computer: no new path, so a Caddy file that lists the paths needs no change
            # hộp hỏi đã được trả lời ở máy: không thêm đường mới, nên file Caddy liệt kê các đường không phải sửa
            if body.get("close") is True and approvals.REQUESTS.close(device, body.get("id")):
                AUDIT_LOG.write(action="approve-close", **who)
            state = approvals.REQUESTS.wait(device, body.get("id"), time.time(), time.time)
            if not state:
                return self.reply(404, {"error": tx("Not found")}, quiet=True)
            seal = approvals.REQUESTS.seal_of(device, body.get("id"))
            return self.reply(200, dict({"state": state}, **({"seal": seal} if seal else {})), quiet=True)
        chats = [k for k, v in TV.d.items() if v.get("kind") == KIND_TELEGRAM and v["expiresAt"] > y.now and v.get("app") is True and device in (v.get("phoneDevices") or [])]
        paired = bool(chats)
        if self.path == "/approve/away":
            if body.get("on") is False:
                if approvals.REQUESTS.stop_away(device):
                    AUDIT_LOG.write(action="approve-away-off", **who)
                return self.reply(200, {"ok": True})
            if not paired:
                return self.reply(409, {"error": tx("Pair your phone first: type /ai-worker:phone.")})
            if not approvals.AWAY_LIMIT.allow(device, y.now):
                return self.reply(429, {"error": tx("Too many tries. Try again in a few minutes.")}, quiet=True)
            code, until = approvals.REQUESTS.start_away(device, body.get("hours"), y.now)
            # the computer shows the code only when a chat paired with it must type it before this away mode ends; the code is sent
            # either way, for a plugin older than needsCode
            # máy chỉ hiện mã khi có chat đã ghép với nó phải gõ mã trước khi lần rời máy này hết; mã vẫn được gửi, cho plugin cũ hơn needsCode
            needs = any(approvals.VERIFIED.until(chat, y.now) < until for chat in chats)
            AUDIT_LOG.write(action="approve-away-on", hours=round((until - y.now) / 3600), needsCode=needs, **who)
            return self.reply(200, {"code": phone.shown(code), "until": int(until * 1000), "needsCode": needs, "shell": approvals.shell_on()})
        if not paired or not approvals.OPEN_LIMIT.allow(device, y.now):
            return self.reply(409, {"error": "not now"}, quiet=True)
        rid, why = approvals.REQUESTS.open(device, body.get("kind"), who, y.now, body.get("place"), body.get("box"))
        if not rid:
            return self.reply(409, {"error": why}, quiet=True)
        AUDIT_LOG.write(action="approve-open", tool=body.get("kind"), **approvals.place_field(body.get("place")), **who)
        self.reply(200, {"id": rid, "seconds": approvals.REQUEST_SECONDS})

    def tg_approve(self, y: "RequestCtx") -> None:
        """The owner answers one request from the window: allow once or deny, with the away code their computer showed. Never an admin
        for someone else: only the chat paired with the request's computer.
        Chủ máy trả lời một yêu cầu từ khung: cho phép một lần hoặc từ chối, kèm mã rời máy máy của họ đã hiện. Không bao giờ là quản trị
        thay người khác: chỉ chat đã ghép với máy của yêu cầu."""
        body = self.read_small_json(512)
        if body is None:
            return
        telegram_id, chat_id, row = self.tg_chat_of(y)
        if not approvals.DECIDE_LIMIT.allow(telegram_id, y.now):
            return self.reply(429, {"error": tx("Too many tries. Try again in a few minutes.")}, quiet=True)
        if approvals.too_many_wrong(telegram_id, y.now):
            return self.reply(429, {"error": tx("Too many wrong codes. Try again in 10 minutes.")}, quiet=True)
        devices = [d for d in row.get("phoneDevices") or [] if isinstance(d, str)]
        with approvals.REQUESTS.lock:
            r = dict(approvals.REQUESTS.rows.get(body.get("id")) or {}) if isinstance(body.get("id"), str) else {}
        verified = approvals.VERIFIED.until(chat_id, y.now) > 0
        result = approvals.REQUESTS.decide(body.get("id"), devices, body.get("decision"), body.get("code"), chat_id, y.now, verified, body.get("seal"))
        if result == "code":
            approvals.note_wrong(telegram_id, y.now)
            AUDIT_LOG.write(action="approve-refused", reason="code", tv=row.get("name", ""), id=chat_id, kind=KIND_TELEGRAM)
            return self.reply(403, {"error": tx("Wrong away code. Use the code your computer showed when you turned away mode on."), "needsCode": True})
        if result != "ok":
            return self.reply(410 if result == "gone" else 400, {"error": tx("This request was already answered or ran out.") if result == "gone" else
                                                                        tx("This window is too old to answer a shell command. Close it and open it again.") if result == "seal" else tx("Invalid settings")})
        if not verified:
            # the right code: this chat answers without it for VERIFIED_DAYS, until it unpairs or pairs again
            # mã đúng: chat này trả lời không cần mã trong VERIFIED_DAYS ngày, cho tới khi bỏ ghép hoặc ghép lại
            approvals.VERIFIED.note(chat_id, y.now)
            AUDIT_LOG.write(action="approve-verified", days=approvals.VERIFIED_DAYS, tv=row.get("name", ""), id=chat_id, kind=KIND_TELEGRAM, **(r.get("who") or {}))
        AUDIT_LOG.write(action="approve-" + body["decision"], tool=r.get("kind", ""), **approvals.place_field(r.get("place")), tv=row.get("name", ""), id=chat_id, kind=KIND_TELEGRAM, **(r.get("who") or {}))
        self.reply(200, {"ok": True})

    def share_key(self) -> str:
        for part in (self.headers.get("Cookie", "") or "").split(";"):
            k, _, v = part.strip().partition("=")
            if k == "share-key":
                return v[:64]
        return ""

    def read_small_json(self, limit: int):
        """The body as a JSON object of at most limit bytes; None means a refusal has been sent.
        Phần thân là một đối tượng JSON tối đa limit byte; None nghĩa là đã trả lời từ chối."""
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if n < 0 or n > limit:
            self.reply(413, {"error": tx("Too large")})
            return None
        try:
            body = json.loads(self.rfile.read(n)) if n else {}
            if not isinstance(body, dict):
                raise ValueError
        except ValueError:
            self.reply(400, {"error": tx("Not JSON")})
            return None
        return body

    def audit_shares(self, ended: list) -> None:
        for record in ended or ():
            AUDIT_LOG.write(action="share-end", **record)

    def get_share(self, y: "RequestCtx") -> None:
        self.reply_page(200, page_share())

    def get_share_js(self, y: "RequestCtx") -> None:
        self.reply_page(200, js_share(), content_type="text/javascript; charset=utf-8", cache_control="no-cache")

    def share_ticket(self, y: "RequestCtx") -> None:
        """The plugin asks for a ticket with this computer's own key, from any network Caddy lets through. Never from a web page, never with the
        shared key: the ticket carries which computer and person asked, so the admin sees a name the server checked.
        Plugin xin vé bằng khoá riêng của máy này, từ bất kỳ mạng nào Caddy cho qua. Không bao giờ từ trang web, không bao giờ bằng khoá
        chung: vé mang theo máy và người đã xin, để quản trị thấy một cái tên máy chủ đã kiểm."""
        if self.headers.get("Origin"):
            return self.reply(403, {"error": tx("Wrong origin")})
        token, now = self.bearer(), time.time()
        claims, reason = DEVICE_KEYS.check(token, now) if token.startswith(PREFIX + ".") else (None, "use this computer's own key")
        if not claims:
            return self.reply(401, {"error": reason}, quiet=True)
        account, name = (INGEST_GATE.identities.get(claims["device"]) or ["", ""])[:2]
        ticket = SHARES.ticket({"device": claims["device"], "account": account, "name": name, "by": "device"}, now)
        if not ticket:
            return self.reply(429, {"error": tx("Too many people are waiting for an admin right now. Try again in a few minutes.")})
        AUDIT_LOG.write(action="share-ticket", account=account, name=name, clientIp=self.client_ip())
        self.reply(200, {"ticket": ticket, "path": "/share#t=" + ticket})

    def share_staff(self, y: "RequestCtx") -> None:
        """The person's page: trade the ticket for a session, ask what is happening, say yes with the browser's offer, say no, or stop.
        Always 200 with a status, so a page that waits is never counted as probing.
        Trang của người dùng: đổi vé lấy phiên, hỏi đang thế nào, đồng ý kèm offer của trình duyệt, từ chối, hoặc dừng.
        Luôn trả 200 kèm trạng thái, để trang đang chờ không bao giờ bị tính là dò."""
        body = self.read_small_json(SHARE_SDP_MAX + 1024)
        if body is None:
            return
        now, key = time.time(), self.share_key()
        if self.path == "/share/open":
            key, view, ended = SHARES.open(str(body.get("ticket") or ""), self.client_ip(), device_label(self.headers.get("User-Agent", "")), now)
            self.audit_shares(ended)
            if not key:
                return self.reply(200, {"status": "ended", "reason": view})
            AUDIT_LOG.write(action="share-request", clientIp=self.client_ip(), device=device_label(self.headers.get("User-Agent", "")))
            b = json.dumps(view).encode()
            return self.reply_page(200, b, cookie="share-key=%s; Path=/share; Max-Age=%d; HttpOnly; SameSite=Strict" % (key, SHARE_COOKIE_SECONDS),
                                   content_type="application/json; charset=utf-8")
        if self.path == "/share/allow":
            offer = clean_sdp(body.get("offer"))
            if not offer:
                return self.reply(400, {"error": tx("Not JSON")})
            if SHARES.allow(key, offer, now):
                return self.reply(200, {"status": "ended", "reason": "state"})
            AUDIT_LOG.write(action="share-allow", clientIp=self.client_ip())
        elif self.path in ("/share/refuse", "/share/end"):
            record = SHARES.end_by_staff(key, "refused" if self.path == "/share/refuse" else "staff", now)
            if record:
                AUDIT_LOG.write(action="share-refuse" if self.path == "/share/refuse" else "share-end", **record)
        view, ended = SHARES.staff_poll(key, now)
        self.audit_shares(ended)
        self.reply(200, view or {"status": "ended", "reason": "gone"})

    def share_admin(self, y: "RequestCtx") -> None:
        """The admin's side: make a ticket to hand out, take a code, ask what is happening, send the answer, or stop. The code and the
        ticket need the OTP again; the rest only work on a session this admin took.
        Phía quản trị: tạo vé để đưa cho người dùng, nhận một mã, hỏi đang thế nào, gửi answer, hoặc dừng. Mã và vé cần nhập lại OTP;
        phần còn lại chỉ dùng được với phiên chính quản trị này đã nhận."""
        body = self.read_small_json(SHARE_SDP_MAX + 1024)
        if body is None:
            return
        now, ip = time.time(), self.client_ip()
        if POST_ROUTES[self.path].require_otp and not SESSIONS.is_confirmed(y.cookie, now):
            self.audit_request(y, action="confirm-required")
            return self.reply(403, {"error": tx("Enter the OTP code again"), "needsConfirm": True})
        if self.path == "/admin/share-ticket":
            ticket = SHARES.ticket({"by": "admin:" + y.user}, now)
            if not ticket:
                return self.reply(429, {"error": tx("Too many people are waiting for an admin right now. Try again in a few minutes.")})
            self.audit_request(y, action="share-ticket")
            return self.reply(200, {"ticket": ticket, "path": "/share#t=" + ticket})
        if self.path == "/admin/share-claim":
            view, why = SHARES.claim(str(body.get("code") or ""), y.user, ip, now)
            if not view:
                self.audit_request(y, action="share-claim-failed", result=why)
                return self.reply(403 if why == "tries" else 404, {"error": tx("Too many wrong codes. Wait ten minutes.") if why == "tries" else
                                  tx("Someone else already took this code.") if why == "taken" else tx("Wrong or expired code.")}, quiet=True)
            self.audit_request(y, action="share-claim", name=view["name"], account=view["account"], device=view["device"], targetIp=view["ip"])
            return self.reply(200, view)
        sid = str(body.get("id") or "")[:40]
        if self.path == "/admin/share-answer":
            answer = clean_sdp(body.get("answer"))
            if not answer:
                return self.reply(400, {"error": tx("Not JSON")})
            if SHARES.answer(sid, y.user, answer, now):
                return self.reply(200, {"status": "ended", "reason": "state"})
        elif self.path == "/admin/share-end":
            record = SHARES.end_by_admin(sid, y.user, now, failed=body.get("reason") == "failed")
            if record:
                AUDIT_LOG.write(action="share-end", **record)
        view, ended = SHARES.admin_poll(sid, y.user, now)
        self.audit_shares(ended)
        self.reply(200, view or {"status": "ended", "reason": "gone"})

    def post_tunnel_enroll(self, y: "RequestCtx") -> None:
        """A computer's tunnel service spends a one-time invite from /admin: it sends its public key, gets an address and the server's lines.
        Gone (404) while the Tunnel server is not running. Behind Caddy's office gate like the rest of the board, unless the admin
        opened this one path for computers away from the office (docs/INSTALL.md); so it is limited per IP and answers the same to every bad invite.
        Dịch vụ đường hầm của một máy dùng mã mời một lần từ /admin: gửi khoá công khai, nhận một địa chỉ và các dòng của máy chủ.
        Biến mất (404) khi máy chủ Tunnel không chạy. Nằm sau cổng văn phòng của Caddy như phần còn lại của bảng, trừ khi quản trị
        mở riêng đường này cho máy ở ngoài văn phòng (docs/INSTALL.vi.md); nên có giới hạn theo IP và trả lời giống nhau cho mọi mã sai."""
        ip = self.client_ip()
        if not tunnel.ready(y.now):
            return self.reply(404, {"error": tx("Not found")})
        if not TUNNEL_LIMIT.allow(ip, y.now):
            return self.reply(429, {"error": tx("Too many tries. Wait a few minutes, then try again.")})
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if not 0 < n <= 512:
            return self.reply(413 if n else 400, {"error": tx("Invalid request")})
        try:
            body = json.loads(self.rfile.read(n), parse_constant=refuse_constant)
            if not isinstance(body, dict):
                raise ValueError("invite")
            host = self.headers.get("Host", "").rsplit(":", 1)[0] if re.fullmatch(r"[A-Za-z0-9.-]+(:[0-9]{1,5})?", self.headers.get("Host", "")) else ""
            board_ip = tunnel.board_ip(host)
            if not board_ip:
                raise ValueError("not-ready")
            dev, lines = tunnel.enroll(body.get("code"), body.get("publicKey"), board_ip, y.now)
        except ValueError as e:
            why = str(e)
            AUDIT_LOG.write(action="tunnel-enroll-failed", why=why, clientIp=ip)
            words = {"key": tx("This computer's key is already in use or malformed."), "full": tx("Tunnel is full: revoke a computer on the Admin page first."),
                     "not-ready": tx("Tunnel is not running on the server.")}
            return self.reply(400 if why in words else 403, {"error": words.get(why, tx("This invite cannot be used. Make a new one on the Admin page."))})
        AUDIT_LOG.write(action="tunnel-enroll", id=dev["id"], tv=dev["name"], address=dev["address"], key=dev["publicKey"][:8], invitedBy=dev["by"], clientIp=ip)
        tunnel.tell_admins("enroll", dev["name"], dev["by"], y.now)
        self.reply(200, lines)

    def post_ingest_leave(self, y: "RequestCtx") -> None:
        """A staff computer in Tunnel takes its own place out while AI Worker is being removed from it (the Windows uninstall step): the
        request comes through Tunnel, so its address is the one its key holds, and only that place goes. Every other address gets 403.
        Máy nhân viên trong Tunnel tự gỡ chỗ của mình khi AI Worker đang bị gỡ khỏi máy (bước gỡ cài trên Windows): yêu cầu đi qua Tunnel,
        nên địa chỉ của nó đúng là địa chỉ khoá của nó giữ, và chỉ chỗ đó bị gỡ. Mọi địa chỉ khác nhận 403."""
        ip = self.client_ip()
        if not tunnel.is_staff_ip(ip):
            return self.reply(403, {"error": tx("Only a staff computer in Tunnel can leave it.")})
        name = tunnel.leave(ip)
        if not name:
            return self.reply(404, {"error": tx("This computer is not in Tunnel.")})
        AUDIT_LOG.write(action="tunnel-leave", tv=name, address=ip, clientIp=ip)
        tunnel.tell_admins("leave", name, "", y.now)
        self.reply(200, {"ok": True})

    def mini_action(self, y: "RequestCtx") -> None:
        """Handoff, settings and unpair for a paired computer. Only the computer's own pairing is touched.
        Đổi mã, cài đặt và bỏ ghép cho máy đã ghép. Chỉ đụng tới lần ghép của chính máy đó."""
        if not self.is_paired_computer(y):
            return self.reply(403, {"error": tx("Only a paired computer can do this")})
        token = SESSIONS.token_of(y.cookie)
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if n > 1024:
            return self.reply(413, {"error": tx("Too large")})
        try:
            body = json.loads(self.rfile.read(n) or b"{}", parse_constant=refuse_constant) if n else {}
            if not isinstance(body, dict):
                raise ValueError("body")
            if self.path == "/mini/handoff":
                return self.reply(200, {"code": MINI_HANDOFF.issue(token, y.now), "secondsLeft": MINI_HANDOFF_SECONDS})
            if self.path == "/mini/settings":
                minutes = body.get("notifyMinutes")
                if not isinstance(body.get("notify"), bool) or minutes not in MINI_NOTIFY_MINUTES or isinstance(minutes, bool):
                    raise ValueError(tx("Invalid settings"))
                TV.set_mini_settings(token, body["notify"], minutes)
                return self.reply(200, {"ok": True})
            name = TV.revoke(TV.id_of(token))
            AUDIT_LOG.write(action="tv-unpaired-itself", tv=name, clientIp=self.client_ip())
            return self.reply_page(200, b'{"ok": true}', cookie="session=; Path=/; Max-Age=0; HttpOnly; SameSite=Strict",
                                   content_type="application/json; charset=utf-8")
        except (ValueError, RecursionError) as e:
            return self.reply(400, {"error": str(e)[:200]})

    def get_tv_installer(self, y: "RequestCtx") -> None:
        board_url = self.board_url_from_host()
        if not board_url:
            return self.reply(400, {"error": tx("Invalid address")})
        if self.path.endswith(".bat"):
            return self.reply_page(200, TV_INSTALL_WINDOWS.replace("__BOARD_URL__", board_url).encode(), content_type="application/octet-stream")
        self.reply_page(200, tv_mac_zip(board_url), content_type="application/zip")

    def get_plugin_installer(self, y: "RequestCtx") -> None:
        """The plugin .msi for staff computers on Windows, with this server's address, the send code and the update keys filled in.
        It carries the send code, so it is for admins only, never cached, and every download goes into the log.
        Gói .msi plugin cho máy nhân viên Windows, đã điền địa chỉ máy chủ này, mã gửi và khoá cập nhật.
        Gói mang mã gửi, nên chỉ cho quản trị, không cho lưu đệm, và lần tải nào cũng vào nhật ký."""
        board_url = self.board_url_from_host()
        if not board_url:
            return self.reply(400, {"error": tx("Invalid address")})
        package = packages.plugin_msi(board_url, settings.INGEST_KEY, packages.release_signers(assets.RELEASES_DIR),
                                      {"server": settings.VIEWER_SERVER, "key": settings.VIEWER_KEY})
        if package is None:
            return self.reply(404, {"error": tx("Not found")})
        self.audit_request(y, action="plugin-msi")
        self.reply_page(200, package, content_type="application/x-msi", cache_control="no-store")

    def post_plugin_tunnel_msi(self, y: "RequestCtx") -> None:
        """The same .msi with a place in Tunnel for one staff computer written in (board/tunnel.py make_staff): installed at home, the
        computer sends through Tunnel at once and an admin can help on it with the Viewer. The server makes the key pair; the package
        holds the private key, so it is for one person, the OTP is asked again, and the place can be turned off in Paired devices and keys.
        Cùng gói .msi đó, có ghi thêm một chỗ trong Tunnel cho một máy nhân viên (board/tunnel.py make_staff): cài ở nhà, máy gửi qua Tunnel
        ngay và quản trị hỗ trợ được bằng Viewer. Máy chủ tạo cặp khoá; gói giữ khoá riêng, nên chỉ cho một người, phải nhập lại OTP, và chỗ
        đó tắt được ở Thiết bị và khoá đã ghép."""
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if not 0 < n <= 256:
            return self.reply(413, {"error": tx("Too large")})
        try:
            body = json.loads(self.rfile.read(n))
        except ValueError:
            body = None
        if not SESSIONS.is_confirmed(y.cookie, y.now):
            self.audit_request(y, action="confirm-required")
            return self.reply(403, {"error": tx("Enter the OTP code again"), "needsConfirm": True})
        # the same place for Mac (/admin/plugin-tunnel.zip, packages.plugin_mac_zip) and Ubuntu (/admin/plugin-tunnel.deb, plugin_deb_tunnel)
        # cùng một chỗ cho Mac (/admin/plugin-tunnel.zip, packages.plugin_mac_zip) và Ubuntu (/admin/plugin-tunnel.deb, plugin_deb_tunnel)
        system = {".zip": "mac", ".deb": "ubuntu"}.get(self.path[-4:], "windows")
        board_url = self.board_url_from_host()
        if not board_url or not packages.plugin_tunnel_available(system):
            return self.reply(404 if board_url else 400, {"error": tx("Not found") if board_url else tx("Invalid address")})
        name = body.get("name") if isinstance(body, dict) else None
        host = urlparse(board_url).hostname or ""
        try:
            dev, lines = tunnel.make_staff(name, y.user, tunnel.board_ip(host), y.now)
        except ValueError as e:
            return self.reply(400, {"error": {"name": tx("Give the computer a name, such as the person's name"),
                                              "full": tx("Tunnel is full: revoke a computer on the Admin page first.")}.get(str(e), tx("Tunnel is not running on the server."))})
        if system == "mac":
            package, kind = packages.plugin_mac_zip(lines), "application/zip"
        elif system == "ubuntu":
            package, kind = (packages.plugin_deb_tunnel(lines, {"server": settings.VIEWER_SERVER, "key": settings.VIEWER_KEY}),
                             packages.PLUGIN_STAFF_FILES["ubuntu"][1])
        else:
            package, kind = packages.plugin_msi(board_url, settings.INGEST_KEY, packages.release_signers(assets.RELEASES_DIR),
                                                {"server": settings.VIEWER_SERVER, "key": settings.VIEWER_KEY}, tunnel=lines), "application/x-msi"
        if package is None:
            # no package to carry it: the place is given back at once
            # không có gói nào mang nó: trả lại chỗ ngay
            tunnel.revoke(dev["id"])
            return self.reply(404, {"error": tx("Not found")})
        action = {"mac": "plugin-mac-tunnel", "ubuntu": "plugin-ubuntu-tunnel"}.get(system, "plugin-msi-tunnel")
        self.audit_request(y, action=action, id=dev["id"], tv=dev["name"], address=dev["address"], key=dev["publicKey"][:8])
        # the Telegram line names the system of the installer: "staff" alone is the Windows one
        # dòng Telegram ghi đúng hệ điều hành của bộ cài: "staff" trơn là bộ cài Windows
        tunnel.tell_admins({"mac": "staff-mac", "ubuntu": "staff-ubuntu"}.get(system, "staff"), dev["name"], y.user, y.now)
        self.reply_page(200, package, content_type=kind, cache_control="no-store")

    def get_plugin_staff_file(self, y: "RequestCtx") -> None:
        """The staff installer for Mac (.dmg) or Ubuntu (.deb), built with the company settings: like the .msi it carries the send code,
        so it is for admins only, never cached, and every download goes into the log.
        Bộ cài nhân viên cho Mac (.dmg) hay Ubuntu (.deb), dựng với cấu hình công ty: như .msi, nó mang mã gửi, nên chỉ cho quản trị,
        không cho lưu đệm, và lần tải nào cũng vào nhật ký."""
        system = "mac" if self.path.endswith(".dmg") else "ubuntu"
        path = packages.plugin_staff_file(system)
        if not path:
            return self.reply(404, {"error": tx("Not found")})
        with open(path, "rb") as f:
            package = f.read()
        self.audit_request(y, action="plugin-" + system)
        self.reply_page(200, package, content_type=packages.PLUGIN_STAFF_FILES[system][1], cache_control="no-store")

    def get_menubar_installer(self, y: "RequestCtx") -> None:
        board_url = self.board_url_from_host()
        if not board_url:
            return self.reply(400, {"error": tx("Invalid address")})
        # Tunnel for Ubuntu first: its path also ends in .deb
        # Tunnel cho Ubuntu trước: đường của nó cũng kết thúc bằng .deb
        if "-tunnel-" in self.path and self.path.endswith(".deb"):
            tunnel = menubar_tunnel_deb(self.path.rsplit("-", 1)[1][:-4])
            if not tunnel:
                return self.reply(404, {"error": tx("Not found")})
            with open(tunnel, "rb") as f:
                return self.reply_page(200, f.read(), content_type="application/vnd.debian.binary-package")
        # the icon with Tunnel for one architecture: the installer for admins and managers
        # biểu tượng kèm Tunnel cho một kiến trúc: bộ cài cho quản trị và quản lý
        arch = re.fullmatch(r"/menubar/install-ubuntu-(amd64|arm64)\.deb|/install/ai-worker_(amd64|arm64)\.deb", self.path)
        if arch:
            chip = arch.group(1) or arch.group(2)
            if not menubar_tunnel_deb(chip):
                return self.reply(404, {"error": tx("Not found")})
            return self.reply_page(200, menubar_deb(board_url, chip), content_type="application/vnd.debian.binary-package")
        if self.path.endswith(".deb"):
            return self.reply_page(200, menubar_deb(board_url), content_type="application/vnd.debian.binary-package")
        if self.path.endswith(".msi"):
            package = menubar_msi(board_url)
            if package is None:
                return self.reply(404, {"error": tx("Not found")})
            return self.reply_page(200, package, content_type="application/x-msi")
        if self.path.endswith("extension.zip"):
            extension = menubar_extension()
            if not extension:
                return self.reply(404, {"error": tx("Not found")})
            with open(extension, "rb") as f:
                return self.reply_page(200, f.read(), content_type="application/zip")
        # the menu bar app and Tunnel in one installer, for admins and managers
        # app thanh menu và Tunnel trong một bộ cài, cho quản trị và quản lý
        if self.path in ("/install/AI-Worker.pkg", "/menubar/install-mac.pkg"):
            both = packages.menubar_mac_pkg()
            if not both:
                return self.reply(404, {"error": tx("Not found")})
            with open(both, "rb") as f:
                return self.reply_page(200, f.read(), content_type="application/octet-stream")
        if self.path.endswith("tunnel.pkg"):
            tunnel = menubar_tunnel_pkg()
            if not tunnel:
                return self.reply(404, {"error": tx("Not found")})
            with open(tunnel, "rb") as f:
                return self.reply_page(200, f.read(), content_type="application/octet-stream")
        if self.path.endswith(".dmg"):
            dmg = menubar_mac_dmg()
            if not dmg:
                return self.reply(404, {"error": tx("Not found")})
            with open(dmg, "rb") as f:
                return self.reply_page(200, f.read(), content_type="application/x-apple-diskimage")
        system = "windows" if self.path.endswith("windows.zip") else "mac"
        if system == "mac" and packages.MENUBAR_MAC_APP and os.path.isfile(packages.MENUBAR_MAC_APP):
            with open(packages.MENUBAR_MAC_APP, "rb") as f:
                return self.reply_page(200, f.read(), content_type="application/zip")
        self.reply_page(200, menubar_zip(board_url, system), content_type="application/zip")

    def get_tv_qr(self, y: "RequestCtx") -> None:
        # the QR drawing library, holds no data; a TV that is not logged in needs it to show the code
        # thư viện vẽ QR, không chứa dữ liệu; TV chưa đăng nhập cần nó để hiện mã
        try:
            with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "static", "qrcode.js"), "rb") as f:
                return self.reply_page(200, f.read(), content_type="text/javascript; charset=utf-8", cache_control="max-age=86400")
        except OSError:
            return self.reply(404, {"error": tx("Not found")})

    def get_tv_js(self, y: "RequestCtx") -> None:
        self.reply_page(200, js_tv(), content_type="text/javascript; charset=utf-8", cache_control="no-cache")

    def get_admin(self, y: "RequestCtx") -> None:
        self.reply_page(200, page_admin(y.user))

    def get_admin_data(self, y: "RequestCtx") -> None:
        month = parse_qs(urlparse(self.path).query).get("month", [""])[0]
        data = admin_data(y.now, y.cookie, month)
        # whether the admin looking now is counted as outside the office: an office address counted as outside shows that the list in
        # OFFICE_NETS and the one in Caddy differ, before any computer is shut out by it
        # quản trị đang xem có bị tính là ở ngoài văn phòng không: một địa chỉ văn phòng bị tính là ở ngoài cho thấy danh sách trong
        # OFFICE_NETS và trong Caddy lệch nhau, trước khi máy nào bị chặn vì nó
        data["computerKeys"]["viewerAway"] = self.from_away()
        # through Tunnel (the tunnel, board/tunnel.py) an admin counts as outside on purpose (docs/INSTALL.md): the page
        # says so plainly instead of pointing at OFFICE_NETS
        # qua Tunnel (đường hầm, board/tunnel.py) quản trị được tính là ở ngoài một cách cố ý (docs/INSTALL.vi.md): trang
        # nói rõ điều đó thay vì chỉ vào OFFICE_NETS
        data["computerKeys"]["viewerTunnel"] = self.client_ip().startswith(tunnel.NET)
        # the address this page is opened from, so the Tunnel list can mark the computer the admin is on
        # địa chỉ đang mở trang này, để danh sách Tunnel đánh dấu được máy quản trị đang dùng
        data["tunnel"]["viewerIp"] = self.client_ip()
        self.reply(200, data)

    def get_history(self, y: "RequestCtx") -> None:
        b = json.dumps(history_view(y.role, y.now), ensure_ascii=False).encode()
        self.reply_page(200, b, content_type="application/json; charset=utf-8")

    def get_data(self, y: "RequestCtx") -> None:
        # every board of a role gets the same bytes, built at most once every VIEW_CACHE_SECONDS; a TV told to reload gets its own copy
        # mọi bảng cùng vai nhận cùng một chuỗi byte, dựng nhiều nhất một lần mỗi VIEW_CACHE_SECONDS; TV được bảo tải lại thì nhận bản riêng
        q = parse_qs(urlparse(self.path).query)
        # ?scope= gives the whole organisation or one branch, a page at a time (board/views.py, scoped_view); without it, the whole board
        # ?scope= cho cả tổ chức hoặc một chi nhánh, từng trang một (board/views.py, scoped_view); không có thì cả bảng
        scope, page = None, 0
        if "scope" in q:
            scope = parse_scope(q["scope"][0])
            if scope is None:
                return self.reply(400, {"error": "unknown scope"})
            page = int(q["page"][0][:6]) if q.get("page", [""])[0].isdigit() else 0
        b = VIEWS.json(y.role, y.now) if scope is None else VIEWS.scoped_json(y.role, y.now, scope, page)
        token = SESSIONS.token_of(y.cookie)
        if token.startswith("tv_"):
            ui_version = q.get("ui", [""])[0]
            if TV_STATUS.mark_seen(TV.id_of(token), ui_version if ui_version.isdigit() else "", y.now):
                d = VIEWS.view(y.role, y.now) if scope is None else VIEWS.scoped(y.role, y.now, scope, page)
                b = json.dumps(dict(d, reload=True), ensure_ascii=False).encode()
        # a TV screen still in use is renewed; TV_CEILING_SECONDS is the cap, after that it must be paired again
        # màn hình TV còn dùng thì gia hạn; TV_CEILING_SECONDS là trần, tới đó phải ghép lại
        renewed = token.startswith("tv_") and TV.touch(token, self.client_ip(), y.now)
        cookie = "session=%s; Path=/; Max-Age=%d; HttpOnly; SameSite=Strict" % (token, TV_SESSION_SECONDS) if renewed else ""
        self.reply_page(200, b, cookie=cookie, content_type="application/json; charset=utf-8")

    def get_static(self, y: "RequestCtx") -> None:
        file_name = self.path[len("/static/"):].split("?")[0]
        if file_name not in STATIC_FILES:
            return self.reply(404, {"error": tx("Not found")})
        with open(os.path.join(STATIC_DIR, file_name), "rb") as f:
            # three.js is heavy (~2 MB) and does not change: let the browser keep it for a long time
            # three.js nặng (~2 MB) và không đổi: cho trình duyệt giữ lâu
            cache_control = "private, max-age=604800" if file_name == "three.js" or file_name.endswith(".json") else "private, max-age=300"
            self.reply_page(200, f.read(), content_type=STATIC_FILES[file_name] + "; charset=utf-8", cache_control=cache_control)

    def get_release(self, y: "RequestCtx") -> None:
        """Plugin updates. The server signs nothing: the receiving machine checks the signature itself.
        Bản cập nhật plugin. Máy chủ không ký gì: máy nhận tự kiểm chữ ký."""
        file_name = self.path[len("/releases/"):]
        file_path = os.path.join(assets.RELEASES_DIR, file_name)
        if not RELEASE_NAME_RE.match(file_name):
            return self.reply(404, {"error": tx("Not found")})
        if not os.path.isfile(file_path):
            # not released yet is normal: every device asks, it must not count as probing paths
            # chưa phát hành là bình thường: mọi máy đều hỏi, không được tính là dò đường dẫn
            return self.reply_page(200, b"{}", content_type="application/json; charset=utf-8", cache_control="no-store")
        with open(file_path, "rb") as f:
            self.reply_page(200, f.read(), content_type="application/zip" if file_name.endswith(".zip") else "text/plain; charset=utf-8", cache_control="no-store")

    def get_login_js(self, y: "RequestCtx") -> None:
        self.reply_page(200, JS_LOGIN, content_type="text/javascript; charset=utf-8", cache_control="no-cache")

    def get_health(self, y: "RequestCtx") -> None:
        self.reply(200, {"ok": True})

    def logout(self, y: "RequestCtx") -> None:
        SESSIONS.logout(y.cookie)
        # a TV screen that exits by itself loses its session on disk and must pair with a code to come back; the row and the name are kept
        # màn hình TV tự thoát thì bỏ luôn phiên trên đĩa, muốn vào lại phải ghép mã; dòng và tên vẫn giữ
        tv_name = TV.exit_screen(SESSIONS.token_of(y.cookie), time.time())
        if tv_name:
            AUDIT_LOG.write(action="tv-self-exit", tv=tv_name, clientIp=self.client_ip())
        self.redirect_home("session=; Path=/; Max-Age=0; HttpOnly; SameSite=Strict")

    def ingest(self, y: "RequestCtx") -> None:
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if n <= 0 or n > MAX_BODY_BYTES:
            return self.reply(413, {"error": "too large"})
        try:
            raw = json.loads(self.rfile.read(n), parse_constant=refuse_constant)
            d = clean_payload(raw, time.time())
        except (ValueError, RecursionError):
            return self.reply(400, {"error": "not JSON"})
        if not d:
            return self.reply(400, {"error": "invalid format"})
        refusal = self.key_refusal(d["device"], time.time())
        if refusal:
            sys.stderr.write("rejected ingest from %s: %s\n" % (d["device"], refusal[1]))
            return self.reply(refusal[0], {"error": refusal[1]})
        # the IP is written by the server, the sending device cannot claim one; a send the Go receiver passes on carries what it saw
        # IP do máy chủ tự ghi, máy gửi không tự khai được; lần gửi bộ nhận Go chuyển tới mang địa chỉ bộ nhận đã thấy
        d["ip"] = self.receiver_ip or self.client_ip()
        # a staff computer sending through Tunnel: remember which computer holds that place, for revoking (board/tunnel.py)
        # máy nhân viên gửi qua Tunnel: nhớ máy nào giữ chỗ đó, để thu hồi (board/tunnel.py)
        tunnel.link_device(d["ip"], d["device"])
        rejection = INGEST_GATE.check(d, d["ip"], time.time(), DEVICES.count(), own_key=self.device_claims is not None)
        if rejection:
            sys.stderr.write("rejected ingest from %s at %s: %s\n" % (d["device"], d["ip"], rejection[1]))
            return self.reply(rejection[0], {"error": rejection[1]})
        # its own key accepted: from now on the shared key no longer sends for this computer
        # khoá riêng được nhận: từ giờ khoá chung không gửi thay máy này được nữa
        if self.device_claims is not None:
            DEVICE_KEYS.note_used(d["device"], self.device_claims["iat"], time.time())
        outcome = save_ingest(d, time.time(), send_kind(raw))
        # the records of work handed to helpers go to the audit log, once each, and are not kept with the computer's numbers
        # biên bản giao việc vào nhật ký, mỗi cái một lần, và không giữ cùng số liệu của máy
        AUDIT_LOG.write_delegations(d["device"], d.get("name", ""), d.get("account", ""), clean_delegations(raw.get("delegations"), time.time() * 1000))
        # only the person who just sent can have changed; history_loop still looks at everyone every 30 seconds for computers that went quiet
        # chỉ người vừa gửi mới có thể đổi; history_loop vẫn xem mọi người mỗi 30 giây cho những máy đã im
        if outcome == SAVED:
            record_history(person_key(d))
            # written here, not by the Go receiver: it drops the book it may hold for this computer (board/receiver.py)
            # ghi ở đây, không phải do bộ nhận Go: nó bỏ sổ nó có thể đang giữ cho máy này (board/receiver.py)
            receiver.POLICY.note_written(d["device"])
        # which formats this server reads, the pace it wants, whether it needs the whole hour book, and which start of the server this is
        # (docs/DATA-MODEL.md, "Format v: 2"). An older plugin reads only ok and deviceKey
        # máy chủ này đọc được định dạng nào, muốn nhịp gửi ra sao, có cần cả sổ giờ không, và đây là lần khởi động nào của máy chủ
        # (docs/DATA-MODEL.vi.md, "Định dạng v: 2"). Plugin cũ chỉ đọc ok và deviceKey
        answer = {"ok": True, "accepts": [1, 2], "minGapMs": SEND_PACE.note(d["device"], time.time()), "stateGapMs": settings.INGEST_STATE_GAP_MS,
                  "maxGapMs": settings.INGEST_MAX_GAP_MS, "needFull": outcome == NEED_FULL, "boot": BOOT_ID, "routerMark": settings.ROUTER_MARK,
                  "placeHint": settings.PLACE_HINT}
        # a computer that sent with the shared key gets its own key; one whose key is getting old gets a new one
        # máy gửi bằng khoá chung nhận khoá riêng; máy có khoá sắp cũ nhận khoá mới
        claims = self.device_claims
        # an email or a name filled in for the first time, or changed by an admin, is not the person (pid) the key was signed for: a new
        # key carries the new one
        # email hay tên lần đầu được điền, hoặc được quản trị đổi, không còn là người (pid) mà khoá đã ký cho: khoá mới mang người mới
        if claims is None or not DEVICE_KEYS.signed_for(claims, d.get("account", ""), d.get("name", "")) or DEVICE_KEYS.needs_renewal(claims, time.time()):
            answer["deviceKey"] = DEVICE_KEYS.issue(d["device"], d.get("account", ""), d.get("name", ""), time.time())
        # a computer sending with its own key, in v: 2, and chosen for the Go receiver is told where to send (docs/RECEIVER.md, section 4);
        # never one sending v: 1, whose whole book of 8 days in every send ran the receiver out of memory at 40,000 computers
        # máy gửi bằng khoá riêng, theo v: 2, và được chọn cho bộ nhận Go được báo nơi gửi (docs/RECEIVER.vi.md, mục 4); không bao giờ
        # báo cho máy gửi v: 1, vì cả sổ 8 ngày trong mỗi lần gửi đã làm bộ nhận hết bộ nhớ ở 40.000 máy
        route = receiver.ingest_route(d["device"]) if claims is not None and send_kind(raw) != "v1" else None
        if route:
            answer.update(route)
        # a computer with its own key is told the Gemma server an admin set (or null once it is taken away); the shared key could not use it
        # máy có khoá riêng được báo máy chủ Gemma quản trị đã đặt (hoặc null khi đã bỏ); khoá chung thì không dùng được nó
        if claims is not None:
            answer.update(gemma.for_computer())
        # what the admin asks of the plugin: the lowest version and whether a signed new version goes in by itself (board/pluginpolicy.py)
        # điều quản trị yêu cầu với plugin: bản thấp nhất và bản mới có chữ ký có tự cài không (board/pluginpolicy.py)
        answer.update(pluginpolicy.for_computer())
        self.reply(200, answer)

    def get_ingest_route(self, y: "RequestCtx") -> None:
        """Where a computer holding an address of the receiver sends now, asked when that address is past its time; writes nothing. Only a
        computer's own key: the receiver never takes the shared key. An empty list sends the computer back here.
        Máy đang giữ địa chỉ của bộ nhận giờ gửi tới đâu, hỏi khi địa chỉ đó đã hết hạn; không ghi gì. Chỉ khoá riêng của máy: bộ nhận
        không bao giờ nhận khoá chung. Danh sách rỗng đưa máy về lại đây."""
        claims = self.device_claims
        if claims is None:
            return self.reply(403, {"error": "use this computer's own key"})
        # only a plugin that sends v: 2 asks with ?v=2; an older one (0.50.13 sends v: 1) is sent back here
        # chỉ plugin gửi v: 2 mới hỏi kèm ?v=2; bản cũ hơn (0.50.13 gửi v: 1) được đưa về lại đây
        v2 = (parse_qs(urlparse(self.path).query).get("v") or [""])[0] == "2"
        route = receiver.ingest_route(claims["device"]) if v2 else None
        # a computer sending to the Go receiver hears of the Gemma server here, since the receiver's answers do not carry it
        # máy đang gửi tới bộ nhận Go được báo máy chủ Gemma ở đây, vì câu trả lời của bộ nhận không mang nó
        self.reply(200, {**(route or {"ingestUrls": [], "ingestTtlMs": settings.RECEIVER_INGEST_TTL_SECONDS * 1000}), **gemma.for_computer(), **pluginpolicy.for_computer()})

    def get_gemma_auth(self, y: "RequestCtx") -> None:
        """Whether this computer may use Gemma on the company's server, asked by Caddy (forward_auth) in front of Ollama with the head of
        the request only: the text for Gemma never comes here. Only a computer's own key; from outside the office the gate has already
        kept it to a computer an admin let send from any network. Writes nothing (server/gemma.caddy).
        Máy này có được dùng Gemma trên máy chủ của công ty không, do Caddy (forward_auth) đứng trước Ollama hỏi, chỉ kèm phần đầu của
        yêu cầu: chữ gửi cho Gemma không bao giờ tới đây. Chỉ khoá riêng của máy; từ ngoài văn phòng thì cổng kiểm đã giới hạn ở máy
        quản trị cho gửi từ mọi mạng. Không ghi gì (server/gemma.caddy)."""
        if self.device_claims is None:
            return self.reply(403, {"error": "use this computer's own key"})
        self.reply(200, {})

    def internal_rows(self, y: "RequestCtx") -> None:
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if n <= 0 or n > RECEIVER_BATCH_MAX_BYTES:
            return self.reply(413, {"error": "too large"})
        try:
            answer = receiver.apply_rows(json.loads(self.rfile.read(n), parse_constant=refuse_constant), time.time())
        except (ValueError, RecursionError):
            return self.reply(400, {"error": "not JSON"})
        if answer is None:
            return self.reply(400, {"error": "not a batch"})
        self.reply(200, answer)

    def internal_policy(self, y: "RequestCtx") -> None:
        q = parse_qs(urlparse(self.path).query)
        since = (q.get("since") or ["0"])[0]
        self.reply(200, receiver.POLICY.document(int(since) if since.isdigit() else 0, (q.get("boot") or [""])[0]))

    def internal_devices(self, y: "RequestCtx") -> None:
        q = parse_qs(urlparse(self.path).query)
        limit = (q.get("limit") or ["1000"])[0]
        self.reply(200, receiver.devices_page((q.get("after") or [""])[0], int(limit) if limit.isdigit() else 1000, (q.get("device") or [""])[0],
                                              (q.get("whole") or [""])[0] == "1"))

    def internal_people(self, y: "RequestCtx") -> None:
        # the table the receiver joins its live numbers with: computer -> (code of the row, scope), the changes since a number
        # bảng bộ nhận dùng để ghép số trực tiếp: máy -> (mã dòng, phạm vi), các thay đổi kể từ một số thứ tự
        q = parse_qs(urlparse(self.path).query)
        since, limit = (q.get("since") or ["0"])[0], (q.get("limit") or ["5000"])[0]
        self.reply(200, receiver.PEOPLE.page(int(since) if since.isdigit() else 0, (q.get("boot") or [""])[0],
                                             int(limit) if limit.isdigit() else 5000, time.time(), (q.get("loading") or [""])[0] == "1"))

    def sse_ticket(self, y: "RequestCtx") -> None:
        """A ticket for the board's live feed on the Go receiver (board/receiver.py, Tickets), for one scope of /data?scope=. Every role
        that may read /data may read every scope, and the feed carries the same numbers for every role; there only when the feed is set up.
        Vé cho luồng số trực tiếp của bảng trên bộ nhận Go (board/receiver.py, Tickets), cho một phạm vi của /data?scope=. Vai nào đọc
        được /data thì đọc được mọi phạm vi, và luồng mang cùng các con số cho mọi vai; chỉ có khi luồng đã được cài."""
        if not settings.live_enabled():
            return self.reply(404, {"error": tx("Not found")})
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = -1
        if n < 0 or n > 1024:
            return self.reply(413, {"error": tx("Too large")})
        try:
            body = json.loads(self.rfile.read(n) or b"{}", parse_constant=refuse_constant) if n else {}
        except ValueError:
            body = None
        scope = parse_scope(body.get("scope")) if isinstance(body, dict) and isinstance(body.get("scope"), str) else None
        ticket = receiver.TICKETS.issue(SESSIONS.token_of(y.cookie), y.role, scope, y.now) if scope is not None else None
        if ticket is None:
            return self.reply(400, {"error": "unknown scope"})
        self.reply(200, ticket)

    def key_refusal(self, device: str, now: float):
        """None when the key this request carries may send for this computer; else (HTTP code, reason).
        A computer's own key sends only for that computer. The shared key sends only for a computer that has no key of its own yet,
        and only as far as SHARED_KEY_MODE allows. A revoked computer is refused whatever it carries.
        None khi khoá của yêu cầu này được gửi cho máy này; nếu không thì (mã HTTP, lý do).
        Khoá riêng của một máy chỉ gửi cho đúng máy đó. Khoá chung chỉ gửi cho máy chưa có khoá riêng, và chỉ trong phạm vi
        SHARED_KEY_MODE cho phép. Máy bị thu hồi bị từ chối dù mang khoá nào."""
        claims = self.device_claims
        if claims is not None:
            return None if claims["device"] == device else (403, "this key belongs to another computer")
        state = DEVICE_KEYS.state(device, now)
        if state == "revoked":
            return 403, "device revoked"
        if state == "active":
            return 401, "use this computer's own key"
        if settings.SHARED_KEY_MODE == "off":
            return 401, "the shared key is turned off"
        if settings.SHARED_KEY_MODE == "known-only" and device not in INGEST_GATE.identities:
            return 401, "the shared key no longer adds computers"
        return None

    def tv_pair(self, y: "RequestCtx") -> None:
        """A TV that is not logged in asks for a code and asks whether it is approved. Always returns 200 so it is not counted as probing paths.
        TV chưa đăng nhập xin mã và hỏi đã được duyệt chưa. Luôn trả 200 để không bị tính là dò đường dẫn."""
        now, ip = time.time(), self.client_ip()
        user_agent = re.sub(r"[^\x20-\x7e]", "", self.headers.get("User-Agent", ""))[:200]
        # the browser extension (/ext/...) uses the same flow, but its keys travel in the Authorization header and the JSON reply:
        # a cookie would land in the manager's own browser and replace their login to the board
        # tiện ích trình duyệt (/ext/...) dùng cùng quy trình, nhưng khoá đi trong header Authorization và trong JSON trả về:
        # cookie sẽ nằm trong chính trình duyệt của quản lý và đè lên phiên đăng nhập bảng của họ
        mcp_key = self.path.startswith("/mcp/")
        extension = self.path.startswith("/ext/") or mcp_key
        # a manager's Claude plugin pairs on the extension's paths and names itself, so /admin can tell the two apart.
        # A key for the MCP endpoint is asked for on its own paths, by the board's own page: the kind is set by the path, not by a name the client gives
        # plugin Claude của quản lý ghép trên các đường dẫn của tiện ích và tự xưng tên, để /admin phân biệt được hai loại.
        # Khoá cho cổng MCP được xin trên các đường riêng của nó, từ trang của chính bảng: loại do đường dẫn quyết, không do tên client tự khai
        kind = KIND_MCP if mcp_key else (KIND_PLUGIN if is_plugin_client(user_agent) else KIND_EXTENSION) if extension else ""
        key = self.bearer() if extension else self.pending_key()
        if self.path in ("/tv/request-code", "/ext/request-code", "/mcp/request-code"):
            # only a menu bar client's code may later be approved by its owner on /mini/pair; a TV's or an extension's needs an admin
            # chỉ mã của ứng dụng thanh menu mới được chủ máy tự duyệt ở /mini/pair; mã của TV hay tiện ích cần quản trị duyệt
            result = TV_PAIRING.request_code(key, ip, user_agent, now, kind, menubar=not extension and is_menubar_client(user_agent),
                                             machine=self.headers.get("X-Machine", "").strip().lower())
            if not result:
                AUDIT_LOG.write(action="tv-refused", **({"kind": kind} if kind else {}), clientIp=ip, device=user_agent)
                return self.reply(429, {"error": tx("Too many screens are waiting, try again later.")})
            AUDIT_LOG.write(action="tv-request-code", **({"kind": kind} if kind else {}), clientIp=ip, device=user_agent)
            if extension:
                return self.reply(200, {"code": result[0], "key": result[1], "secondsLeft": TV_CODE_SECONDS})
            b = json.dumps({"code": result[0], "secondsLeft": TV_CODE_SECONDS}).encode()
            return self.reply_page(200, b, cookie="tv-pending=%s; Path=/tv; Max-Age=%d; HttpOnly; SameSite=Strict" % (result[1], TV_CODE_SECONDS + 300),
                                  content_type="application/json; charset=utf-8")
        r = TV_PAIRING.poll(key, now) if key else "expired"
        if isinstance(r, str):
            return self.reply(200, {"status": r})
        try:
            tv_id, token = TV.create(r, now)
        except ValueError as e:
            AUDIT_LOG.write(action="error", error=str(e)[:200], clientIp=ip)
            return self.reply(200, {"status": "expired"})
        AUDIT_LOG.write(action="tv-joined", tv=r["name"], id=tv_id, **({"kind": r["kind"]} if r.get("kind") else {}), clientIp=ip, approvedBy=r["approvedBy"])
        sys.stderr.write("screen %s joined from %s, approved by %s\n" % (r["name"], ip, r["approvedBy"]))
        if extension:
            return self.reply(200, {"status": "done", "name": r["name"], "token": token, **({"scope": TV.d[tv_id]["scope"]} if r.get("kind") == KIND_MCP else {})})
        b = json.dumps({"status": "done", "name": r["name"]}, ensure_ascii=False).encode()
        return self.reply_page(200, b, cookie="session=%s; Path=/; Max-Age=%d; HttpOnly; SameSite=Strict" % (token, TV_SESSION_SECONDS),
                              content_type="application/json; charset=utf-8")

    def project_ingest(self, y: "RequestCtx") -> None:
        """Turns an AI project or application measured, in the meter's line format: {"turns": [...]}. Each is cleaned like the report cleans it,
        an unknown field dropped and a bad turn refused; a turn sent again is kept once. Write-only: the answer is three counts.
        Các lượt mà một dự án hay ứng dụng AI đã đo, theo định dạng dòng của bộ đo: {"turns": [...]}. Mỗi lượt được làm sạch như báo cáo làm,
        trường lạ bị bỏ và lượt sai bị từ chối; lượt gửi lại chỉ giữ một lần. Chỉ ghi: câu trả lời là ba con số."""
        token, ip = self.bearer(), self.client_ip()
        key, key_id = TV.find(token, y.now, side=KIND_PROJECT), TV.id_of(token)
        if not key:
            return self.reply(401, {"error": tx("Not paired")}, quiet=True)
        if not PROJECT_LIMIT.allow(key_id, y.now):
            if PROJECT_LIMIT.first_refusal(key_id, y.now):
                AUDIT_LOG.write(action="project-rate-limited", tv=key["name"], id=key_id, clientIp=ip)
            return self.reply(429, {"error": tx("This key has sent too often. Try again in a few minutes.")},
                              headers=(("Retry-After", str(PROJECT_LIMIT.retry_after(key_id, y.now))),))
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if n <= 0 or n > PROJECT_SEND_MAX_BYTES:
            return self.reply(413, {"error": tx("Too large")})
        try:
            body = json.loads(self.rfile.read(n))
        except ValueError:
            return self.reply(400, {"error": tx("Not JSON")})
        turns, refused = projects.clean_batch(body, y.now)
        if turns is None:
            return self.reply(400, {"error": tx("Send a JSON object whose turns field is a list of at most {n} turns", n=settings.PROJECT_SEND_MAX_TURNS)})
        TV.touch(token, ip, y.now, side=KIND_PROJECT)
        TV_STATUS.mark_seen(key_id, "", y.now)
        counts = projects.PROJECTS.add(key_id, key["name"], turns, y.now)
        self.reply(200, dict(counts, refused=refused), quiet=True)

    def project_choice(self, y: "RequestCtx") -> tuple:
        """The project, days and environment asked for in the query; the project must be one the board knows.
        Dự án, các ngày và môi trường hỏi trong query; dự án phải là dự án bảng đã biết."""
        q = parse_qs(urlparse(self.path).query)
        one = lambda k: (q.get(k) or [""])[0][:40]
        known = projects.known(y.now)
        project = one("project") if one("project") in known else (next(iter(known)) if known else "")
        first, last = projects.span(one("from"), one("to"), y.now)
        env = one("env") if one("env") in ("prod", "test", "all") else "prod"
        return known, project, first, last, env

    def get_projects(self, y: "RequestCtx") -> None:
        known, project, first, last, env = self.project_choice(y)
        self.reply_page(200, page_projects(known, project, first, last, env, y.now))

    def get_projects_report(self, y: "RequestCtx") -> None:
        known, project, first, last, env = self.project_choice(y)
        if not project:
            return self.reply(404, {"error": tx("Not found")})
        lang = REQUEST.lang if REQUEST.lang in ("en", "vi") else "en"
        name = known[project]
        stem = "ai-cost-report-%s-%s" % (re.sub(r"[^A-Za-z0-9_-]+", "-", name)[:40].strip("-") or project, last)
        if self.path.startswith("/projects/report.csv"):
            body, kind, ext = projects.report_csv(project, name, first, last, env, lang, y.now).encode("utf-8"), "text/csv; charset=utf-8", "csv"
        else:
            body, kind, ext = projects.report_html(project, name, first, last, env, lang, y.now).encode("utf-8"), "text/html; charset=utf-8", "html"
        self.send_response(200)
        self.send_header("Content-Type", kind)
        # the report opens in its own tab, where the browser saves it as a PDF; only the CSV is a file to keep
        # báo cáo mở trong tab riêng, nơi trình duyệt lưu thành PDF; chỉ CSV là file để giữ lại
        self.send_header("Content-Disposition", '%s; filename="%s.%s"' % ("attachment" if ext == "csv" else "inline", stem, ext))
        # a downloaded report runs no script and loads nothing: names in it came from people
        # báo cáo tải về không chạy script và không tải gì thêm: tên trong đó do người nhập
        self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; img-src data:; sandbox")
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Robots-Tag", "noindex, nofollow")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def mcp_post(self, y: "RequestCtx") -> None:
        """One MCP message from an AI tool that holds a key an admin approved. Read-only: the tool gets the wall view as text, cut down to what
        its key may read. board/mcp.py speaks the protocol; this method counts, logs and sends. The gate has already checked the key and the origin.
        Một thông điệp MCP từ công cụ AI cầm khoá đã được quản trị duyệt. Chỉ đọc: công cụ nhận phần treo tường dạng chữ, rút gọn theo thứ
        khoá của nó được đọc. board/mcp.py lo phần giao thức; hàm này đếm, ghi nhật ký và gửi. Cổng đã kiểm khoá và nguồn gửi."""
        token, ip = self.bearer(), self.client_ip()
        key, key_id = TV.find(token, y.now, side=KIND_MCP), TV.id_of(token)
        if not key:
            # revoked between the gate and here
            # bị thu hồi giữa lúc qua cổng và lúc tới đây
            return self.reply(401, {"error": tx("Not paired")}, quiet=True)
        if not MCP_LIMIT.allow(key_id, y.now):
            if MCP_LIMIT.first_refusal(key_id, y.now):
                AUDIT_LOG.write(action="mcp-rate-limited", tv=key["name"], id=key_id, clientIp=ip)
            return self.reply(429, {"error": tx("This key has asked too often. Try again in a few minutes.")}, headers=(("Retry-After", str(MCP_LIMIT.retry_after(key_id, y.now))),))
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if n <= 0 or n > mcp.MAX_REQUEST_BYTES:
            return self.reply(413, {"error": tx("Too large")})
        raw = self.rfile.read(n)
        TV.touch(token, ip, y.now, side=KIND_MCP)
        TV_STATUS.mark_seen(key_id, "", y.now)
        r = mcp.handle(raw, {k.lower(): v for k, v in self.headers.items()}, key.get("scope", ""), lambda: role_view(WALL, y.now), y.now * 1000)
        # an older tool names itself once, in initialize: remember the name for its later calls. For the log only, it can be faked
        # công cụ đời cũ chỉ xưng tên một lần, trong initialize: nhớ tên cho các lần gọi sau. Chỉ để ghi nhật ký, giả được
        if r.client:
            MCP_CLIENTS[key_id] = r.client
        if r.method == "tools/call":
            client = MCP_CLIENTS.get(key_id) or re.sub(r"[^A-Za-z0-9 ._+/-]", "", self.headers.get("User-Agent", ""))[:60]
            AUDIT_LOG.write(action=AUDIT_LOG.MCP_CALL, tv=key["name"], id=key_id, tool=r.tool, ok=bool(r.tool), clientIp=ip, client=client, protocol=r.era)
        if r.body is None:
            self.send_response(r.status)
            self.send_header("X-Robots-Tag", "noindex, nofollow")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", "0")
            return self.end_headers()
        # a 404 here answers a method this server does not offer: the tool is paired, it is not probing
        # 404 ở đây là trả lời cho một phương thức máy chủ không có: công cụ đã ghép, không phải đang dò
        self.reply(r.status, r.body, quiet=True)

    def bot_telegram(self, y: "RequestCtx") -> None:
        """One message the Telegram bot process on this machine got from Telegram. The answer says what to send back, or nothing.
        board/chat.py decides: whether the chat is approved, what it may read, how often it may ask. The gate has already checked the key.
        Một tin nhắn tiến trình bot Telegram trên máy này nhận từ Telegram. Câu trả lời cho biết gửi lại gì, hoặc không gửi gì.
        board/chat.py quyết định: chat đã được duyệt chưa, được đọc gì, được hỏi bao nhiêu lần. Cổng đã kiểm khoá."""
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if n <= 0 or n > chat.MAX_MESSAGE_BYTES:
            return self.reply(413, {"error": tx("Too large")})
        try:
            msg = json.loads(self.rfile.read(n), parse_constant=refuse_constant)
            if not isinstance(msg, dict):
                raise ValueError
        except ValueError:
            return self.reply(400, {"error": tx("Not JSON")})
        answer = chat.on_call(msg, y.now)
        # every answer but the one to a report also says whether the bot sends its messages protected (an admin's switch)
        # mọi câu trả lời trừ câu cho lời báo đều nói luôn bot có gửi tin ở dạng bảo vệ không (công tắc của quản trị)
        if "report" not in msg:
            answer = dict(answer, protect=chat.protected())
        self.reply(200, answer, quiet=True)

    def get_mcp_connect(self, y: "RequestCtx") -> None:
        self.reply_page(200, page_mcp_connect())

    def get_mcp_connect_js(self, y: "RequestCtx") -> None:
        self.reply_page(200, js_mcp_connect(), content_type="text/javascript; charset=utf-8", cache_control="no-cache")

    def mcp_not_allowed(self, y: "RequestCtx") -> None:
        """GET or DELETE on the MCP endpoint: this server opens no stream and keeps no session, which the protocol answers with 405.
        GET hoặc DELETE ở cổng MCP: máy chủ này không mở luồng và không giữ phiên, giao thức quy định trả 405."""
        self.reply(405, {"error": "Use POST"}, headers=(("Allow", "POST"),))

    def get_no_oauth(self, y: "RequestCtx") -> None:
        """Some AI tools look for OAuth settings after a 401 from the MCP endpoint. There are none: a plain 404, not counted as probing,
        so a tool holding a wrong key cannot get its whole office blocked.
        Vài công cụ AI đi tìm cấu hình OAuth sau khi nhận 401 từ cổng MCP. Không có cấu hình nào: trả 404 thường, không tính là dò,
        để một công cụ cầm khoá sai không làm cả văn phòng bị chặn."""
        self.reply(404, {"error": "This server has no OAuth: the MCP endpoint takes a key from the board in the Authorization header."}, quiet=True)

    def admin_action(self, y: "RequestCtx") -> None:
        """Manager actions on the board: name locations, load the Team plan CSV, mark the sales team. The gate has already checked login, origin and role.
        Việc của quản lý trên bảng: đặt tên địa điểm, nạp CSV gói Team, đánh dấu đội sale. Cổng đã kiểm đăng nhập, nguồn gửi và vai."""
        user, cookie = y.user, y.cookie
        audit = lambda **fields: self.audit_request(y, **fields)
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        if n <= 0 or n > (TEAM_CSV_MAX_BYTES if self.path == "/team-csv" else projects.PRICES_MAX_BYTES if self.path == "/admin/project-prices" else 4096):
            return self.reply(413, {"error": tx("Too large")})
        try:
            body = json.loads(self.rfile.read(n))
            if not isinstance(body, dict):
                raise ValueError
        except ValueError:
            return self.reply(400, {"error": tx("Not JSON")})
        if self.path == "/admin/confirm":
            now, ip = time.time(), self.client_ip()
            # only a logged-in admin gets here, and wrong tries end the session: a stranger's wrong logins must not lock this
            # chỉ quản trị đã đăng nhập mới tới đây, và nhập sai nhiều sẽ kết thúc phiên: người lạ nhập sai không được khoá bước này
            result = SESSIONS.confirm(cookie, str(body.get("code") or ""), ip, now)
            audit(action="confirmed" if result == "ok" else "confirm-failed", result=result)
            if result == "ok":
                return self.reply(200, {"ok": True})
            if result == "cancelled":
                return self.reply(401, {"error": tx("Too many wrong tries, the session has ended")})
            return self.reply(403, {"error": tx("Wrong or already used code. Wait for a new code and enter it again.")})
        if POST_ROUTES[self.path].require_otp and not SESSIONS.is_confirmed(cookie, time.time()):
            audit(action="confirm-required")
            return self.reply(403, {"error": tx("Enter the OTP code again"), "needsConfirm": True})
        extra = {}
        try:
            if self.path == "/admin/accounts":
                details, extra = manage_account(body, user, SESSIONS.token_of(cookie))
            elif self.path.startswith("/admin/tv-"):
                details, extra = tv_action(self.path, body, user)
            elif self.path == "/admin/sessions":
                account_name = str(body.get("name") or "")
                details = {"action": "end-session", "accountName": account_name, "sessionCount": SESSIONS.end_sessions_of(account_name, SESSIONS.token_of(cookie)),
                           "menuBarRevoked": len(TV.revoke_owner(account_name))}
            elif self.path == "/locations":
                outcome = LOCATIONS.mutate(lambda d: edit_location(d, body))
                details = outcome or {"action": "assign", **{k: body.get(k) for k in ("ip", "id", "name", "lat", "lon", "isHq") if k in body}}
            elif self.path == "/team-sale":
                email = str(body.get("email") or "").strip().lower()[:120]
                if "@" not in email:
                    raise ValueError(tx("invalid email"))
                def set_sales(d):
                    rest = set(d.get("salesTeam", [])) - {email}
                    d["salesTeam"] = sorted(rest | {email}) if body.get("isSales") is True else sorted(rest)
                LOCATIONS.mutate(set_sales)
                details = {"action": "set-sales", "email": email, "isSales": body.get("isSales") is True}
            elif self.path == "/admin/project-key":
                name = clean_tv_name(body.get("name"))
                if not name:
                    raise ValueError(tx("Give the project a name"))
                TV.check_name(name, "", time.time())
                key_id, token = TV.create({"name": name, "approvedBy": user, "ip": self.client_ip(), "device": "AI project", "kind": KIND_PROJECT}, time.time())
                # the key goes back to this admin once; only its hash and first characters are kept
                # khoá được trả cho quản trị này một lần; chỉ giữ băm và vài ký tự đầu
                details, extra = {"action": "project-key-created", "tv": name, "id": key_id, "kind": KIND_PROJECT}, {"token": token, "id": key_id}
            elif self.path in ("/admin/device-revoke", "/admin/device-forget"):
                device = str(body.get("device") or "")
                if not re.fullmatch(r"device-[a-z0-9]{1,40}", device):
                    raise ValueError(tx("invalid computer"))
                account, name = INGEST_GATE.identities.get(device, ["", ""])
                if self.path == "/admin/device-revoke":
                    # its key stops at once and the shared key no longer sends for it
                    # khoá của máy thôi hiệu lực ngay và khoá chung cũng không gửi cho nó được nữa
                    if not DEVICE_KEYS.revoke(device, time.time()):
                        raise ValueError(tx("This computer has no key to revoke"))
                    details = {"action": "device-revoked", "device": device, "personName": name, "personAccount": account}
                    # a staff computer that came through Tunnel (the Windows package with Tunnel) loses its place in it too
                    # máy nhân viên vào qua Tunnel (gói Windows kèm Tunnel) cũng mất chỗ trong đó
                    self.tunnel_out_with(device, user)
                else:
                    # let it back: it enrols again with the shared key at its next send, as a new computer would
                    # cho máy quay lại: ở lần gửi sau nó ghi danh lại bằng khoá chung, như một máy mới
                    DEVICE_KEYS.forget(device)
                    details = {"action": "device-forgotten", "device": device, "personName": name, "personAccount": account}
            elif self.path == "/admin/device-relink":
                # the computer signs in to Claude with another email, or changed hands: tie it to the person it asks for; its key and its
                # rights stay. What it asks for is compared again, so a change since the page was loaded is refused
                # máy đăng nhập Claude bằng email khác, hoặc đã đổi người dùng: gắn nó với người nó đang xin; khoá và quyền giữ nguyên.
                # Điều nó xin được so lại, nên có thay đổi từ lúc tải trang thì bị từ chối
                device, account, name = str(body.get("device") or ""), str(body.get("account") or ""), str(body.get("name") or "")
                if not re.fullmatch(r"device-[a-z0-9]{1,40}", device):
                    raise ValueError(tx("invalid computer"))
                before = INGEST_GATE.relink(device, account, name)
                if before is None:
                    raise ValueError(tx("This computer does not ask for that change now: reload the page"))
                details = {"action": "device-relinked", "device": device, "personName": name, "personAccount": account.strip().lower(),
                           "beforeName": before[1], "beforeAccount": before[0]}
            elif self.path == "/admin/device-delete":
                # a silent computer leaves the board now, with its hours and days; if it sends again it comes back as a new computer
                # máy im lặng rời bảng ngay, cùng các giờ và ngày của nó; nếu nó gửi lại thì quay lại như một máy mới
                device = str(body.get("device") or "")
                if not re.fullmatch(r"device-[a-z0-9]{1,40}", device):
                    raise ValueError(tx("invalid computer"))
                account, name = INGEST_GATE.identities.get(device, ["", ""])
                gone = DEVICES.delete(device, time.time())
                if gone is None:
                    raise ValueError(tx("This computer is not on the board"))
                if gone is False:
                    raise ValueError(tx("This computer is still sending: only a silent computer can be deleted"))
                INGEST_GATE.forget(device)
                DEVICE_KEYS.forget(device)
                details = {"action": "device-deleted", "device": device, "personName": name, "personAccount": account}
                self.tunnel_out_with(device, user)
            elif self.path == "/admin/plugin-policy":
                details = pluginpolicy.set_policy(body, user, time.time())
            elif self.path == "/admin/telegram-protect":
                # whether the bot's messages can be forwarded, saved and screenshot; the bot hears of it with its next message
                # tin của bot có được chuyển tiếp, lưu và chụp màn hình không; bot nghe được ở tin kế tiếp
                details = chat.set_protected(body, user, time.time())
            elif self.path == "/admin/phone-approve":
                # the admin's lock on approving from a phone; never gated by it, or it could not be turned back on
                # khoá của quản trị cho việc duyệt từ điện thoại; tự nó không bị khoá đó chặn, nếu không sẽ không bật lại được
                details = approvals.set_switch(body, user, time.time())
            elif self.path == "/admin/phone-verify":
                # the second way to verify a phone, next to typing the away code: the admin's own linked Telegram, after the OTP
                # cách thứ hai để xác minh điện thoại, bên cạnh gõ mã rời máy: Telegram đã liên kết của chính quản trị, sau OTP
                details = approvals.verify_own_phone(user, time.time())
            elif self.path == "/admin/viewer-open-limit":
                # the longest time a staff computer may let admins in without asking (board/viewopen.py); 0 turns it off for everyone
                # thời gian dài nhất máy nhân viên được cho quản trị vào không cần hỏi (board/viewopen.py); 0 tắt cho mọi người
                details = viewopen.set_limit(body, user, time.time())
            elif self.path == "/admin/viewer-open-control":
                # the password of a staff computer's open window, for this admin's Viewer; logged with who and from where, told on Telegram
                # mật khẩu cửa mở của một máy nhân viên, cho Viewer của quản trị này; ghi ai và từ đâu, báo qua Telegram
                address = str(body.get("address") or "")
                if not tunnel.staff_place(address):
                    raise ValueError(tx("Unknown computer"))
                extra = {"password": viewopen.control(address, user, time.time())}
                details = {"action": "viewer-open-control", "address": address, "tv": viewopen.place_name(address)}
            elif self.path == "/admin/tunnel-update-pilot":
                # a staff computer ticked (or not) to try Tunnel updates first (board/tunnel.py may_take_update)
                # một máy nhân viên được tích (hay bỏ tích) để thử bản cập nhật Tunnel trước (board/tunnel.py may_take_update)
                dev_id = str(body.get("id") or "")
                if not re.fullmatch(r"[0-9a-f]{12}", dev_id) or not isinstance(body.get("on"), bool):
                    raise ValueError(tx("Unknown computer"))
                try:
                    name = tunnel.set_pilot(dev_id, body["on"])
                except ValueError:
                    raise ValueError(tx("Unknown computer")) from None
                details = {"action": "tunnel-update-pilot" if body["on"] else "tunnel-update-pilot-off", "tv": name, "id": dev_id}
            elif self.path == "/admin/tunnel-update-release":
                # the Tunnel update on offer goes to every staff computer, not only those trying it first; the serial must be one on offer
                # bản cập nhật Tunnel đang đưa ra tới mọi máy nhân viên, không chỉ các máy thử trước; số thứ tự phải là một bản đang đưa ra
                serial = body.get("serial")
                offered = {u["serial"]: (t, u["version"]) for t, u in packages.tunnel_updates().items()}
                if not isinstance(serial, int) or serial not in offered:
                    raise ValueError(tx("No such Tunnel update on offer"))
                tunnel.release_update(serial)
                details = {"action": "tunnel-update-release", "version": offered[serial][1], "serial": serial}
            elif self.path == "/admin/viewer-open-close":
                address = str(body.get("address") or "")
                if not tunnel.staff_place(address):
                    raise ValueError(tx("Unknown computer"))
                details = viewopen.admin_close(address, user, time.time())
            elif self.path == "/admin/share-screen":
                # the switch for "Let IT see my screen"; never a share route itself, or it could not be turned back on
                # công tắc của "Cho IT xem màn hình"; tự nó không phải đường share, nếu không sẽ không bật lại được
                details = share.set_switch(body, user, time.time())
            elif self.path == "/admin/tunnel-invite":
                # for a menu bar computer paired by its owner, an admin or a manager (never a TV screen), and only while the root service runs
                # cho máy thanh menu do chủ của nó ghép, quản trị hay quản lý (không bao giờ là màn hình TV), và chỉ khi dịch vụ root đang chạy
                tv_id = str(body.get("tv") or "")
                row = TV.d.get(tv_id)
                if not row or not row.get("owner") or row.get("kind") or row.get("exitedAt"):
                    raise ValueError(tx("Pick a paired menu bar computer"))
                if not tunnel.ready(time.time()):
                    raise ValueError(tx("Tunnel is not running on the server."))
                try:
                    made = tunnel.invite(tv_id, body.get("name") or row.get("name"), user, time.time())
                except ValueError as e:
                    raise ValueError(tx("Tunnel is full: revoke a computer on the Admin page first.") if str(e) == "full" else tx("Give the computer a name")) from None
                extra = made
                details = {"action": "tunnel-invite", "tv": row.get("name"), "id": tv_id}
                tunnel.tell_admins("invite", row.get("name"), user, time.time())
            elif self.path == "/admin/tunnel-revoke":
                dev_id = str(body.get("id") or "")
                if not re.fullmatch(r"[0-9a-f]{12}", dev_id):
                    raise ValueError(tx("Unknown computer"))
                try:
                    name = tunnel.revoke(dev_id)
                except ValueError:
                    raise ValueError(tx("Unknown computer")) from None
                details = {"action": "tunnel-revoke", "tv": name, "id": dev_id}
                tunnel.tell_admins("revoke", name, user, time.time())
            elif self.path == "/admin/device-roam":
                device = str(body.get("device") or "")
                if not re.fullmatch(r"device-[a-z0-9]{1,40}", device):
                    raise ValueError(tx("invalid computer"))
                on = body.get("roaming") is True
                account, name = INGEST_GATE.identities.get(device, ["", ""])
                # only a computer sending with its own key now: it is that key the server looks at when the computer is away
                # chỉ máy đang gửi bằng khoá riêng: đó là khoá máy chủ xét khi máy ở ngoài
                if not DEVICE_KEYS.set_roaming(device, on, user, time.time()) and on and not DEVICE_KEYS.roams(device):
                    raise ValueError(tx("Only a computer sending with its own key can send from any network"))
                details = {"action": "device-roaming-on" if on else "device-roaming-off", "device": device, "personName": name, "personAccount": account}
            elif self.path == "/admin/gemma-server":
                # the address the staff computers ask Gemma at; empty turns it off. Each computer hears of it at its next send
                # địa chỉ mà máy nhân viên hỏi Gemma; trống là tắt. Mỗi máy nghe được ở lần gửi kế tiếp
                details = gemma.set_server(body.get("url"), body.get("model"), user, time.time())
            elif self.path == "/admin/gemma-check":
                # reads only: asks the address with no key and Ollama on this server for its models
                # chỉ đọc: hỏi địa chỉ mà không kèm khoá, và hỏi Ollama trên máy chủ này danh sách mô hình
                cleaned = gemma.clean(body.get("url"), body.get("model"))
                if not cleaned:
                    raise ValueError(tx("the address must start with https:// and hold no password or ?"))
                # the address this admin reached the page by, to tell when the checked address is the dashboard's own
                # địa chỉ quản trị này dùng để vào trang, để biết khi địa chỉ được kiểm là của chính bảng nhóm
                own_host = (self.headers.get("Host") or "").strip().lower().rsplit(":", 1)[0] if not (self.headers.get("Host") or "").strip().startswith("[") else ""
                result = gemma.probe(cleaned["url"], cleaned.get("model", ""), own_host=own_host)
                details, extra = {"action": "gemma-check", "toUrl": cleaned["url"], "status": result["status"]}, {"check": result}
            elif self.path == "/admin/project-delete":
                # only a project whose key is already revoked: a live project would only send again
                # chỉ dự án đã thu hồi khoá: dự án còn khoá sẽ lại gửi tiếp
                project = str(body.get("id") or "")
                gone = projects.revoked(time.time())
                if project not in gone:
                    raise ValueError(tx("Revoke the project's key first"))
                details = {"action": "project-deleted", "tv": gone[project], "id": project, **projects.PROJECTS.delete(project)}
            elif self.path == "/admin/project-prices":
                doc = body.get("prices")
                try:
                    cleaned = projects.clean_prices(doc) if doc else {}
                except ValueError:
                    raise ValueError(tx("The price file is not in the shape of my-prices.example.json")) from None
                projects.PRICES.mutate(lambda d: (d.clear(), d.update(cleaned)))
                details = {"action": "project-prices", "modelCount": len(cleaned.get("models", [])), "byte": n}
            elif self.path == "/team-csv":
                people = parse_team_csv(str(body.get("csv") or ""))
                date_from, date_to = (str(body.get(k) or "") for k in ("dateFrom", "dateTo"))
                if not all(re.fullmatch(r"(\d{4}-\d{2}-\d{2})?", x) for x in (date_from, date_to)):
                    raise ValueError(tx("invalid date"))
                TEAM.mutate(lambda d: d.update(updatedAt=int(time.time() * 1000), dateFrom=date_from, dateTo=date_to, people=people))
                details = {"action": "csv", "dateFrom": date_from, "dateTo": date_to, "personCount": len(people), "byte": n}
            else:
                raise ValueError(tx("no such action"))
            # a menu bar computer that is no longer paired leaves Tunnel too, whichever way it went (revoked, account removed, sessions ended)
            # máy thanh menu không còn ghép thì cũng ra khỏi Tunnel, dù bị gỡ theo cách nào (gỡ ghép, xoá tài khoản, kết thúc phiên)
            if self.path in ("/admin/tv-revoke", "/admin/accounts", "/admin/sessions"):
                left = tunnel.forget_missing(set(TV.d))
                if left:
                    details["tunnelRevoked"] = left
                    for name in left:
                        tunnel.tell_admins("revoke", name, user, time.time())
        except (ValueError, TypeError, csv.Error) as e:
            audit(action="error", error=str(e)[:200])
            return self.reply(400, {"error": str(e)[:200] or tx("invalid data")})
        sys.stderr.write("%s: changed by %s\n" % (self.path, user))
        audit(**details)
        return self.reply(200, {"ok": True, **extra})

    def login(self, y: "RequestCtx") -> None:
        now, ip = time.time(), self.client_ip()
        # the browser does not tell a web page the computer name or internal IP; only the device/browser type is there to tell them apart
        # trình duyệt không cho trang web biết tên máy hay IP nội bộ; chỉ có loại máy/trình duyệt để phân biệt thêm
        user_agent = re.sub(r"[^\x20-\x7e]", "", self.headers.get("User-Agent", ""))[:120]
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        form = parse_qs(self.rfile.read(min(max(n, 0), 1024)).decode("utf-8", "replace"))
        # the time and the limit are checked after the body arrives, however long the client took to send it
        # thời điểm và giới hạn được xét sau khi đã nhận thân yêu cầu, dù máy gửi có gửi chậm bao lâu
        now = time.time()
        account_name, token = SESSIONS.login(form.get("account", [""])[0], form.get("code", [""])[0].strip(), ip, now)
        if account_name == BLOCKED:
            return self.reply_page(429, page_login(tx("Too many wrong tries. Try again in 15 minutes.")))
        if not account_name:
            sys.stderr.write("failed login from %s · %s\n" % (ip, user_agent))
            AUDIT_LOG.write(action="login-failed", clientIp=ip, device=user_agent)
            return self.reply_page(401, page_login(tx("Wrong name or code, or the code was already used. Wait for a new code and enter it again.")))
        role = ACCOUNTS.role_of(account_name)
        ACCOUNTS.mark_logged_in(account_name)
        sys.stderr.write("login: %s (%s) from %s · %s\n" % (account_name, role, ip, user_agent))
        AUDIT_LOG.write(action="login", actor=account_name, role=role, clientIp=ip, device=user_agent)
        self.redirect_home("session=%s; Path=/; Max-Age=%d; HttpOnly; SameSite=Strict" % (token, session_lifetime(role)))

    def login_telegram(self, y: "RequestCtx") -> None:
        """Telegram's button sends the browser here with the signed fields. Only an account linked before can log in this way.
        Nút của Telegram đưa trình duyệt tới đây kèm các trường đã ký. Chỉ tài khoản đã liên kết trước mới đăng nhập được kiểu này."""
        now, ip = time.time(), self.client_ip()
        user_agent = re.sub(r"[^\x20-\x7e]", "", self.headers.get("User-Agent", ""))[:120]
        if not telegram_enabled():
            return self.reply(404, {"error": tx("Not found")})
        if SESSIONS.is_blocked(ip, now):
            return self.reply_page(429, page_login(tx("Too many wrong tries. Try again in 15 minutes.")))
        who = TELEGRAM.verify(parse_qs(urlparse(self.path).query, keep_blank_values=True), now)
        if not who:
            SESSIONS.note_failure(ip, now)
            AUDIT_LOG.write(action="login-failed", method="telegram", clientIp=ip, device=user_agent)
            return self.reply_page(401, page_login(tx("The Telegram login could not be checked or has expired. Press the Telegram button again.")))
        account_name, token = SESSIONS.login_telegram(who["id"], ip, now)
        if account_name == BLOCKED:
            return self.reply_page(429, page_login(tx("Too many wrong tries. Try again in 15 minutes.")))
        if not account_name:
            AUDIT_LOG.write(action="login-failed", method="telegram", reason="not-linked", clientIp=ip, device=user_agent)
            return self.reply_page(401, page_login(tx("This Telegram account is not linked yet. Log in with your name and code, then link Telegram from the team board.")))
        role = ACCOUNTS.role_of(account_name)
        ACCOUNTS.mark_logged_in(account_name)
        sys.stderr.write("login: %s (%s) with Telegram from %s · %s\n" % (account_name, role, ip, user_agent))
        AUDIT_LOG.write(action="login", method="telegram", actor=account_name, role=role, clientIp=ip, device=user_agent)
        self.redirect_home("session=%s; Path=/; Max-Age=%d; HttpOnly; SameSite=Strict" % (token, session_lifetime(role)))

    def telegram_go(self, y: "RequestCtx") -> None:
        """The Telegram button: send the browser to Telegram's login page, which comes back to /telegram/back with the signed login.
        Nút Telegram: đưa trình duyệt sang trang đăng nhập của Telegram, trang đó quay về /telegram/back kèm phần đăng nhập đã ký."""
        if not telegram_bot_id():
            return self.reply(404, {"error": tx("Not found")})
        # Telegram checks the origin against the bot's domain (/setdomain), so a made-up Host only gets refused there
        # Telegram so nguồn với tên miền của bot (/setdomain), nên Host giả chỉ bị Telegram từ chối
        scheme = "https" if self.via_proxy() and self.headers.get("X-Forwarded-Proto", "") == "https" else "http"
        host = re.sub(r"[^A-Za-z0-9.:\[\]-]", "", self.headers.get("Host", ""))[:255]
        origin = "%s://%s" % (scheme, host)
        n = parse_qs(urlparse(self.path).query).get("n", [""])[0]
        back = origin + "/telegram/back" + ("?n=" + n if re.fullmatch(r"[A-Za-z0-9_-]{10,40}", n) else "")
        dest = "https://oauth.telegram.org/auth?bot_id=%s&origin=%s&return_to=%s" % (telegram_bot_id(), quote(origin, safe=""), quote(back, safe=""))
        self.redirect_home(dest=dest)

    def telegram_back(self, y: "RequestCtx") -> None:
        if not telegram_enabled():
            return self.reply(404, {"error": tx("Not found")})
        self.reply_page(200, page_telegram_back())

    def get_telegram(self, y: "RequestCtx") -> None:
        if not telegram_enabled():
            return self.redirect_home()
        # ?done=unlinked: back here after unlinking, so a reload does not post the form again
        # ?done=unlinked: quay lại đây sau khi gỡ, để tải lại trang không gửi lại biểu mẫu
        done = parse_qs(urlparse(self.path).query).get("done", [""])[0]
        notice = tx("Telegram is unlinked. From now on, log in with your name and code, or link again below.") if done == "unlinked" else ""
        self.reply_page(200, page_telegram(y.user, notice=notice))

    def telegram_code(self, y: "RequestCtx"):
        """Check the 6-digit code posted from the Telegram page; replies and returns False when it is wrong.
        Kiểm mã 6 số gửi từ trang Telegram; trả lời và trả False khi sai."""
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            n = 0
        code = parse_qs(self.rfile.read(min(max(n, 0), 256)).decode("utf-8", "replace")).get("code", [""])[0].strip()
        if SESSIONS.is_blocked(self.client_ip(), y.now):
            self.reply_page(429, page_telegram(y.user, error=tx("Too many wrong tries. Try again in 15 minutes.")))
            return False
        result = SESSIONS.confirm(y.cookie, code, self.client_ip(), y.now)
        if result == "ok":
            return True
        self.audit_request(y, action="confirm-failed", result=result)
        if result == "cancelled":
            self.redirect_home("session=; Path=/; Max-Age=0; HttpOnly; SameSite=Strict")
        else:
            self.reply_page(403, page_telegram(y.user, error=tx("Wrong or already used code. Wait for a new code and enter it again.")))
        return False

    def telegram_start(self, y: "RequestCtx") -> None:
        if not telegram_enabled():
            return self.redirect_home()
        if self.telegram_code(y):
            self.reply_page(200, page_telegram(y.user, link_code=TELEGRAM.start_link(SESSIONS.token_of(y.cookie), y.now)))

    def telegram_link(self, y: "RequestCtx") -> None:
        if not telegram_enabled():
            return self.redirect_home()
        query = parse_qs(urlparse(self.path).query, keep_blank_values=True)
        if not TELEGRAM.take_link(SESSIONS.token_of(y.cookie), query.get("n", [""])[0], y.now):
            self.audit_request(y, action="telegram-link-failed", reason="no-code")
            return self.reply_page(403, page_telegram(y.user, error=tx("This link step has expired. Enter the code again.")))
        who = TELEGRAM.verify(query, y.now)
        if not who:
            SESSIONS.note_failure(self.client_ip(), y.now)
            self.audit_request(y, action="telegram-link-failed", reason="signature")
            return self.reply_page(403, page_telegram(y.user, error=tx("The Telegram login could not be checked or has expired. Press the Telegram button again.")))
        try:
            ACCOUNTS.link_telegram(y.user, who["id"], who["username"])
        except ValueError as e:
            self.audit_request(y, action="telegram-link-failed", reason=str(e)[:100])
            return self.reply_page(409, page_telegram(y.user, error=str(e)))
        self.audit_request(y, action="telegram-link", accountName=y.user, telegramUser=who["username"])
        self.reply_page(200, page_telegram(y.user, notice=tx("Telegram is linked. Next time, press the Telegram button on the login page."), go_home=True))

    def telegram_unlink(self, y: "RequestCtx") -> None:
        if not telegram_enabled():
            return self.redirect_home()
        if self.telegram_code(y):
            ACCOUNTS.unlink_telegram(y.user)
            self.audit_request(y, action="telegram-unlink", accountName=y.user)
            self.redirect_home(dest="/telegram?done=unlinked")

    def from_this_machine(self) -> bool:
        """A program on the server itself calling the webhook's port directly, not a request a proxy passed on. Caddy and nginx connect
        from this machine too, but they add forwarding headers that the caller cannot take off; a browser adds Origin.
        Một chương trình trên chính máy chủ gọi thẳng cổng của webhook, không phải yêu cầu do proxy chuyển tới. Caddy và nginx cũng kết nối
        từ máy này, nhưng chúng gắn các header chuyển tiếp mà bên gọi không gỡ được; trình duyệt thì gắn Origin."""
        return self.client_address[0] in ("127.0.0.1", "::1") and not any(self.headers.get(h) is not None for h in FORWARDED_HEADERS)

    def via_proxy(self) -> bool:
        """A request forwarded by Caddy/nginx on the server itself: only then are the X-Forwarded-* headers trusted.
        Someone calling the webhook port directly from another machine cannot fake the IP (the wrong-login lock counts by IP).
        Yêu cầu do Caddy/nginx trên chính máy chủ chuyển tới: chỉ khi đó mới tin các header X-Forwarded-*.
        Ai gọi thẳng cổng webhook từ máy khác thì không giả được IP (khoá đăng nhập sai tính theo IP)."""
        return settings.TRUST_PROXY and self.client_address[0] in ("127.0.0.1", "::1")

    def from_away(self) -> bool:
        """True when this request comes from outside the office: its address is not in OFFICE_NETS, or Caddy marked it with X-AiWorker-Away.
        Either one is enough, so a sender that adds the mark itself only shuts itself out. With neither set, nothing is away (as before).
        True khi yêu cầu này tới từ ngoài văn phòng: địa chỉ không nằm trong OFFICE_NETS, hoặc Caddy đã đánh dấu bằng X-AiWorker-Away.
        Chỉ cần một trong hai, nên máy gửi tự thêm dấu đó chỉ tự khoá mình. Không đặt cả hai thì không gì bị tính là ở ngoài (như trước)."""
        # a staff computer in Tunnel (.192 to .254) is never away: it reaches only its own paths (staff_gate), and Caddy's template keeps
        # the whole tunnel in @away so admins' phones and computers in Tunnel still count as outside
        # máy nhân viên trong Tunnel (.192 tới .254) không bao giờ ở ngoài: nó chỉ tới được các đường của nó (staff_gate), và mẫu Caddy giữ
        # cả đường hầm trong @away để điện thoại và máy của quản trị trong Tunnel vẫn tính là ở ngoài
        if tunnel.is_staff_ip(self.client_ip()):
            return False
        if self.headers.get("X-AiWorker-Away") is not None:
            return True
        return bool(settings.OFFICE_NETS) and not in_networks(self.client_ip(), settings.OFFICE_NETS)

    def client_ip(self) -> str:
        if self.via_proxy():
            # Caddy appends the IP it sees at the end: the first part is what the sending device claims, do not trust it
            # Caddy ghi IP nó thấy vào cuối: phần đầu là thứ máy gửi tự khai, không tin
            xff = self.headers.get("X-Forwarded-For", "").split(",")[-1].strip()
            if xff:
                return xff[:45]
        return self.client_address[0]

    def log_message(self, fmt, *args):
        # only log errors; do not log every send
        # chỉ ghi lỗi; không ghi từng lần gửi
        if len(args) > 1 and str(args[1])[:1] in "45":
            sys.stderr.write("%s %s\n" % (self.address_string(), fmt % args))


class Load:
    """How many requests are being answered right now, and how many were turned away as busy: the server tells it in its log once a minute
    while it turns requests away.
    Bao nhiêu yêu cầu đang được trả lời lúc này, và bao nhiêu bị từ chối vì bận: máy chủ ghi vào nhật ký mỗi phút một lần
    trong lúc đang từ chối yêu cầu."""

    def __init__(self, limit: int):
        self.limit = limit
        self.lock = threading.Lock()
        self.active = 0
        self.turned_away = 0
        self.told_at = 0.0

    @contextlib.contextmanager
    def request(self):
        with self.lock:
            self.active += 1
        try:
            yield
        finally:
            with self.lock:
                self.active -= 1

    def busy(self) -> bool:
        # the request asking is counted in active already, so the others are active - 1
        # yêu cầu đang hỏi đã nằm trong active, nên các yêu cầu khác là active - 1
        with self.lock:
            return self.active - 1 >= self.limit

    def note_shed(self, now: float) -> None:
        with self.lock:
            self.turned_away += 1
            if now - self.told_at < 60:
                return
            count, self.turned_away, self.told_at = self.turned_away, 0, now
        sys.stderr.write("busy: %d requests at once, %d sends or requests from people not logged in answered 503 in the last minute\n" % (self.limit, count))


LOAD = Load(BUSY_REQUESTS)


class LimitedServer(ThreadingHTTPServer):
    """One thread per connection, with a ceiling: new connections past a limit are closed, and any connection is closed
    at the deadline, so slow senders cannot hold threads and memory for ever.
    Mỗi kết nối một luồng nhưng có trần: kết nối mới vượt giới hạn bị đóng, và mọi kết nối bị đóng khi hết hạn,
    để máy gửi chậm không giữ luồng và bộ nhớ mãi được."""

    daemon_threads = True
    request_queue_size = 128

    def __init__(self, address, handler):
        self.open_connections = {}
        self.open_lock = threading.Lock()
        super().__init__(address, handler)
        threading.Thread(target=self.close_overdue, daemon=True).start()

    def verify_request(self, request, client_address) -> bool:
        ip = client_address[0]
        with self.open_lock:
            same_ip = sum(1 for other, _ in self.open_connections.values() if other == ip)
            # behind a local proxy every connection has the proxy's address, so only the total applies there
            # sau proxy trên máy, mọi kết nối đều mang địa chỉ của proxy, nên chỉ áp dụng giới hạn tổng
            behind_proxy = settings.TRUST_PROXY and ip in ("127.0.0.1", "::1")
            if len(self.open_connections) >= MAX_CONNECTIONS or (not behind_proxy and same_ip >= MAX_CONNECTIONS_PER_IP):
                return False
            self.open_connections[request] = (ip, time.monotonic())
        return True

    def shutdown_request(self, request) -> None:
        with self.open_lock:
            self.open_connections.pop(request, None)
        super().shutdown_request(request)

    def close_overdue(self) -> None:
        while True:
            time.sleep(5)
            cutoff = time.monotonic() - CONNECTION_DEADLINE_SECONDS
            with self.open_lock:
                overdue = [c for c, (_, started) in self.open_connections.items() if started < cutoff]
            for connection in overdue:
                try:
                    connection.shutdown(socket.SHUT_RDWR)
                except OSError:
                    pass


PERM_PUBLIC, PERM_INGEST_KEY, PERM_LOGIN, PERM_NOT_WALL, PERM_ADMIN = "public", "ingest-key", "login", "not-wall", "admin"
# a paired device key in the Authorization header (the browser extension); always the wall role
# khoá thiết bị đã ghép trong header Authorization (tiện ích trình duyệt); luôn là vai treo tường
PERM_DEVICE_KEY = "device-key"
# a key for the MCP endpoint in the Authorization header: only that kind of key, and it opens nothing else
# khoá cho cổng MCP trong header Authorization: chỉ loại khoá đó, và nó không mở được gì khác
PERM_MCP_KEY = "mcp-key"
# a key of an AI project or application in the Authorization header: it may only send measurements to /projects/ingest
# khoá của dự án hay ứng dụng AI trong header Authorization: chỉ được gửi số đo tới /projects/ingest
PERM_PROJECT_KEY = "project-key"
PROJECT_LIMIT = CallLimit(PROJECT_SENDS_PER_KEY, PROJECT_SENDS_WINDOW_SECONDS)
# tries at /tunnel/enroll from one IP: an invite is spent on the first try, so this only slows guessing down; room for every computer
# the tunnel takes (they share the office's one IP) plus a few slips
# số lần thử /tunnel/enroll từ một IP: mã mời được dùng ngay lần đầu, nên giới hạn này chỉ làm chậm việc đoán; đủ chỗ cho mọi máy
# đường hầm nhận (chúng dùng chung một IP của văn phòng) cộng vài lần nhầm
TUNNEL_LIMIT = CallLimit(tunnel.MAX_DEVICES + 4, 600)
# downloads of the menu bar app by one staff computer (/app/staff/mac/package): an update and a few retries an hour
# số lần một máy nhân viên tải app thanh menu (/app/staff/mac/package): một lần cập nhật và vài lần thử lại mỗi giờ
STAFF_APP_LIMIT = CallLimit(6, 3600)
# a staff computer's Tunnel asks about its Viewer window once a minute, and once every 10 seconds when sessions start and end
# Tunnel của máy nhân viên hỏi về cửa Viewer của nó mỗi phút một lần, và mỗi 10 giây khi phiên bắt đầu và kết thúc
VIEWER_OPEN_LIMIT = CallLimit(60, 600)
# the key of the Telegram bot process, from this machine only: see Handler.from_this_machine
# khoá của tiến trình bot Telegram, chỉ từ chính máy này: xem Handler.from_this_machine
PERM_BOT_KEY = "bot-key"
# a session of the board's window inside Telegram in the Authorization header, given on /tg/session: see board/tgapp.py
# phiên của khung bảng bên trong Telegram trong header Authorization, cấp ở /tg/session: xem board/tgapp.py
PERM_TG_SESSION = "tg-session"
# the paths that take such a session; a live one there is not probing
# các đường nhận phiên đó; phiên còn sống ở đó không phải đang dò
TG_SESSION_PATHS = ("/tg/data", "/tg/state", "/tg/settings", "/tg/unpair", "/tg/phone", "/tg/phone-pair", "/tg/phone-unpair", "/tg/approve")
# the Go receiver of this machine with the internal code (board/receiver.py); PERM_RECEIVER_SEND also checks the computer's own key
# bộ nhận Go của máy này với mã nội bộ (board/receiver.py); PERM_RECEIVER_SEND còn kiểm khoá của chính máy gửi
PERM_RECEIVER, PERM_RECEIVER_SEND = "receiver", "receiver-send"
# a batch of rows from the receiver: at most a few thousand rows of changed hours
# một lô dòng từ bộ nhận: nhiều nhất vài nghìn dòng giờ đã đổi
RECEIVER_BATCH_MAX_BYTES = 32 * 1024 * 1024
# a request that carries one of these did not come straight from a program on this machine
# yêu cầu mang một trong các header này thì không tới thẳng từ một chương trình trên máy này
FORWARDED_HEADERS = ("X-Forwarded-For", "X-Forwarded-Host", "X-Forwarded-Proto", "X-Real-IP", "Forwarded", "Via", "Origin")
# how often each MCP key may ask, and the name each AI tool last gave for itself
# mỗi khoá MCP được hỏi bao nhiêu lần, và cái tên mỗi công cụ AI tự xưng gần nhất
MCP_LIMIT = CallLimit(MCP_CALLS_PER_KEY, MCP_CALLS_WINDOW_SECONDS)
MCP_CLIENTS = {}
# where an AI tool looks for OAuth settings after a 401: this server has none
# nơi công cụ AI tìm cấu hình OAuth sau khi nhận 401: máy chủ này không có
NO_OAUTH_PATHS = ("/.well-known/oauth-protected-resource", "/.well-known/oauth-protected-resource/mcp", "/.well-known/oauth-authorization-server",
                  "/.well-known/oauth-authorization-server/mcp", "/.well-known/openid-configuration", "/.well-known/openid-configuration/mcp")
# the paths a paired extension asks with its key; the probing guard lets them through
# các đường tiện ích đã ghép hỏi bằng khoá của nó; lớp chặn dò cho đi qua
EXT_KEY_PATHS = ("/ext/state", "/ext/data", "/ext/mini")
ORIGIN_IF_PRESENT, ORIGIN_REQUIRED, ORIGIN_EXTENSION = "if-present", "required", "extension"
# a permission that is not here has no role check
# quyền nào không có ở đây thì không xét vai
ROLES_ALLOWED = {PERM_NOT_WALL: (ADMIN, VIEWER), PERM_ADMIN: (ADMIN,)}


class RequestCtx(NamedTuple):
    user: Optional[str]
    role: Optional[str]
    cookie: str
    now: float


class Route(NamedTuple):
    handler: Callable
    permission: str
    # page: not logged in shows the login page, a wrong role goes to the home page; the rest return 401/403 JSON
    # trang: chưa đăng nhập thì hiện trang đăng nhập, sai vai thì về trang chủ; còn lại trả 401/403 JSON
    is_page: bool = False
    # GET: also accepted when there is a ?...
    # GET: nhận cả khi có ?...
    allow_query: bool = False
    origin_policy: Optional[str] = None
    require_otp: bool = False
    # part of the MCP endpoint: gone (404) when MCP=0
    # thuộc cổng MCP: biến mất (404) khi MCP=0
    mcp: bool = False
    # part of asking the board from Telegram: gone (404) unless TELEGRAM_ASK=1
    # thuộc việc hỏi bảng qua Telegram: biến mất (404) trừ khi TELEGRAM_ASK=1
    telegram_ask: bool = False
    # part of the board's window inside Telegram: gone (404) unless TELEGRAM_APP=1
    # thuộc khung bảng bên trong Telegram: biến mất (404) trừ khi TELEGRAM_APP=1
    telegram_app: bool = False
    # part of AI projects and applications: gone (404) unless AI_PROJECTS=1
    # thuộc dự án hay ứng dụng AI: biến mất (404) trừ khi AI_PROJECTS=1
    projects: bool = False
    # part of the Go receiver's internal paths: gone (404) unless RECEIVER=1
    # thuộc các đường nội bộ của bộ nhận Go: biến mất (404) trừ khi RECEIVER=1
    receiver: bool = False
    # part of "Let IT see my screen": gone (404) while its switch on the Admin page is off
    # thuộc "Cho IT xem màn hình": biến mất (404) khi công tắc của nó trên trang Quản trị đang tắt
    share: bool = False
    # part of approving from a phone: gone (404) unless PHONE_APPROVE=1 and the admin's switch is on
    # thuộc việc duyệt từ điện thoại: biến mất (404) trừ khi có PHONE_APPROVE=1 và công tắc của quản trị đang bật
    phone_approve: bool = False


# What a staff computer in Tunnel may reach (Handler.staff_gate): sending and its key, updates of the plugin and of the tray app, the
# health check, and the Gemma server's key check; the Viewer has ports of its own, opened by the server's firewall
# Những gì máy nhân viên trong Tunnel được tới (Handler.staff_gate): gửi số liệu và khoá của nó, bản cập nhật của plugin và app khay,
# kiểm tra sức khoẻ, và bước kiểm khoá của máy chủ Gemma; Viewer có cổng riêng, do tường lửa của máy chủ mở
STAFF_PATHS = frozenset(("/health", "/ingest", "/ingest/route", "/ingest/leave", "/gemma/auth"))
STAFF_PREFIXES = ("/releases/", "/app/staff/")


# Every path of the server is listed here; one that is not here is 404. Add a new path to the permission table in test_webhook.py too.
# Mọi đường dẫn của máy chủ nằm ở đây, không có ở đây là 404. Thêm đường mới thì thêm vào bảng quyền trong test_webhook.py.
GET_ROUTES = {
    "/": Route(Handler.get_home, PERM_PUBLIC, allow_query=True),
    "/robots.txt": Route(Handler.get_robots, PERM_PUBLIC),
    "/health": Route(Handler.get_health, PERM_PUBLIC),
    # where a computer sends now, for a plugin holding an address of the Go receiver (docs/RECEIVER.md, section 4)
    # máy gửi tới đâu lúc này, cho plugin đang giữ địa chỉ của bộ nhận Go (docs/RECEIVER.vi.md, mục 4)
    "/ingest/route": Route(Handler.get_ingest_route, PERM_INGEST_KEY, allow_query=True),
    # Caddy in front of the Gemma server asks here whether a computer's key is good; the text for Gemma does not pass (server/gemma.caddy)
    # Caddy đứng trước máy chủ Gemma hỏi ở đây khoá của một máy có hợp lệ không; chữ gửi cho Gemma không đi qua (server/gemma.caddy)
    "/gemma/auth": Route(Handler.get_gemma_auth, PERM_INGEST_KEY),
    "/login.js": Route(Handler.get_login_js, PERM_PUBLIC),
    "/tv": Route(Handler.get_tv, PERM_PUBLIC),
    # "Let IT see my screen": the person's page and its script; nothing on them works without a ticket
    # "Cho IT xem màn hình": trang của người dùng và script của nó; không gì trên đó chạy được khi không có vé
    "/share": Route(Handler.get_share, PERM_PUBLIC, share=True),
    "/share.js": Route(Handler.get_share_js, PERM_PUBLIC, share=True),
    "/tv.js": Route(Handler.get_tv_js, PERM_PUBLIC),
    "/tv-qr.js": Route(Handler.get_tv_qr, PERM_PUBLIC),
    "/tv/install-windows.bat": Route(Handler.get_tv_installer, PERM_PUBLIC),
    "/tv/install-mac.zip": Route(Handler.get_tv_installer, PERM_PUBLIC),
    "/data": Route(Handler.get_data, PERM_LOGIN, allow_query=True),
    "/mini": Route(Handler.get_mini, PERM_PUBLIC, allow_query=True),
    "/mini/state": Route(Handler.get_mini_state, PERM_LOGIN),
    "/mini/app/mac": Route(Handler.get_app_update, PERM_LOGIN),
    "/mini/app/mac/package": Route(Handler.get_app_update, PERM_LOGIN),
    "/mini/app/windows": Route(Handler.get_app_update, PERM_LOGIN),
    "/mini/app/windows/package": Route(Handler.get_app_update, PERM_LOGIN),
    "/mini/app/linux": Route(Handler.get_app_update, PERM_LOGIN),
    "/mini/app/linux/package": Route(Handler.get_app_update, PERM_LOGIN),
    **{"/app/staff/" + system + end: Route(Handler.get_staff_app_update, PERM_PUBLIC)
       for system in ("mac", "windows", "linux") for end in ("", "/package")},
    **{"/app/staff/viewer/" + target + end: Route(Handler.get_staff_viewer_update, PERM_PUBLIC)
       for target in packages.VIEWER_TARGETS for end in ("", "/package")},
    "/app/staff/viewer/open": Route(Handler.staff_viewer_open, PERM_PUBLIC),
    **{"/app/staff/tunnel/" + target + end: Route(Handler.get_staff_tunnel_update, PERM_PUBLIC)
       for target in packages.TUNNEL_TARGETS for end in ("", "/package")},
    "/ext/state": Route(Handler.get_ext_state, PERM_DEVICE_KEY),
    "/ext/data": Route(Handler.get_ext_data, PERM_DEVICE_KEY),
    "/ext/mini": Route(Handler.get_ext_mini, PERM_DEVICE_KEY, allow_query=True),
    "/mini/pair": Route(Handler.get_mini_pair, PERM_PUBLIC),
    "/mini/logo-black.png": Route(Handler.get_mini_logo, PERM_PUBLIC),
    "/mini/logo-white.png": Route(Handler.get_mini_logo, PERM_PUBLIC),
    "/mini-pair.js": Route(Handler.get_mini_pair_js, PERM_PUBLIC),
    "/menubar/install-mac.zip": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/menubar/install-windows.zip": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/menubar/install-windows.msi": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/plugin/install-windows.msi": Route(Handler.get_plugin_installer, PERM_ADMIN),
    "/plugin/install-mac.dmg": Route(Handler.get_plugin_staff_file, PERM_ADMIN),
    "/plugin/install-ubuntu.deb": Route(Handler.get_plugin_staff_file, PERM_ADMIN),
    "/menubar/install-mac.dmg": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/menubar/install-mac.pkg": Route(Handler.get_menubar_installer, PERM_ADMIN),
    # the admin and manager installers under their own names since 0.67.0; the /menubar/ paths above stay for older links
    # bộ cài quản trị và quản lý mang tên riêng từ 0.67.0; các đường /menubar/ ở trên giữ cho liên kết cũ
    "/install/AI-Worker.pkg": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/install/ai-worker_amd64.deb": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/install/ai-worker_arm64.deb": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/menubar/install-ubuntu-amd64.deb": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/menubar/install-ubuntu-arm64.deb": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/menubar/install-mac-tunnel.pkg": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/menubar/install-ubuntu-tunnel-amd64.deb": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/menubar/install-ubuntu-tunnel-arm64.deb": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/menubar/extension.zip": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/menubar/install-ubuntu.deb": Route(Handler.get_menubar_installer, PERM_ADMIN),
    "/history": Route(Handler.get_history, PERM_LOGIN),
    # the text board has each person's email and IP: the wall display must not open it
    # bảng chữ có email và IP từng người: màn hình treo tường không được mở
    "/board": Route(Handler.get_board, PERM_NOT_WALL, is_page=True),
    "/admin": Route(Handler.get_admin, PERM_ADMIN, is_page=True, allow_query=True),
    "/login/telegram": Route(Handler.login_telegram, PERM_PUBLIC, allow_query=True),
    "/telegram/go": Route(Handler.telegram_go, PERM_PUBLIC, allow_query=True),
    "/telegram/back": Route(Handler.telegram_back, PERM_PUBLIC, allow_query=True),
    "/telegram": Route(Handler.get_telegram, PERM_NOT_WALL, is_page=True, allow_query=True),
    "/telegram/link": Route(Handler.telegram_link, PERM_NOT_WALL, is_page=True, allow_query=True),
    "/admin/data": Route(Handler.get_admin_data, PERM_ADMIN, allow_query=True),
    # what AI projects and applications measured: the page, and the report to download. Admins and viewers; never the wall display
    # số đo của dự án hay ứng dụng AI: trang xem, và báo cáo để tải. Quản trị và người xem; không bao giờ cho màn hình treo tường
    "/projects": Route(Handler.get_projects, PERM_NOT_WALL, is_page=True, allow_query=True, projects=True),
    "/projects/report.html": Route(Handler.get_projects_report, PERM_NOT_WALL, allow_query=True, projects=True),
    "/projects/report.csv": Route(Handler.get_projects_report, PERM_NOT_WALL, allow_query=True, projects=True),
    # the board's window inside Telegram: a page with no numbers and its files, all under /tg/ so a proxy can let just that part through;
    # the numbers come only with a session that /tg/session gives for Telegram's signed fields
    # khung bảng bên trong Telegram: một trang không có số liệu và các file của nó, đều nằm dưới /tg/ để proxy có thể chỉ cho riêng phần đó đi qua;
    # số liệu chỉ có khi cầm phiên mà /tg/session cấp cho các trường Telegram đã ký
    "/tg/app": Route(Handler.get_tg_app, PERM_PUBLIC, allow_query=True, telegram_app=True),
    "/tg/app.js": Route(Handler.get_tg_file, PERM_PUBLIC, allow_query=True, telegram_app=True),
    "/tg/mini.js": Route(Handler.get_tg_file, PERM_PUBLIC, allow_query=True, telegram_app=True),
    "/tg/mini.css": Route(Handler.get_tg_file, PERM_PUBLIC, allow_query=True, telegram_app=True),
    "/tg/data": Route(Handler.get_tg_data, PERM_TG_SESSION, telegram_app=True),
    "/tg/state": Route(Handler.get_tg_state, PERM_TG_SESSION, telegram_app=True),
    # the chat's own computers, paired with /ai-worker:phone (board/phone.py)
    # các máy của chính chat, ghép bằng /ai-worker:phone (board/phone.py)
    "/tg/phone": Route(Handler.get_tg_phone, PERM_TG_SESSION, telegram_app=True),
    # the MCP endpoint takes POST only; do_DELETE comes here too
    # cổng MCP chỉ nhận POST; do_DELETE cũng về đây
    "/mcp": Route(Handler.mcp_not_allowed, PERM_MCP_KEY, mcp=True),
    # where a person asks for a key for their own AI tool; nothing is given out until an admin approves the code the page shows
    # nơi một người xin khoá cho công cụ AI của chính mình; không cấp gì cho tới khi quản trị duyệt mã trang hiện ra
    "/mcp/connect": Route(Handler.get_mcp_connect, PERM_PUBLIC, mcp=True),
    "/mcp-connect.js": Route(Handler.get_mcp_connect_js, PERM_PUBLIC, mcp=True),
    **{path: Route(Handler.get_no_oauth, PERM_PUBLIC, mcp=True) for path in NO_OAUTH_PATHS},
    # the Go receiver asks for the numbered policy and loads the hour books, from this machine only
    # bộ nhận Go hỏi tài liệu chính sách và nạp sổ giờ, chỉ từ chính máy này
    "/internal/policy": Route(Handler.internal_policy, PERM_RECEIVER, allow_query=True, receiver=True),
    "/internal/devices": Route(Handler.internal_devices, PERM_RECEIVER, allow_query=True, receiver=True),
    "/internal/people": Route(Handler.internal_people, PERM_RECEIVER, allow_query=True, receiver=True),
}
STATIC_ROUTE = Route(Handler.get_static, PERM_LOGIN)
RELEASES_ROUTE = Route(Handler.get_release, PERM_INGEST_KEY)
POST_ROUTES = {
    # a login from a page on another site is refused before it counts: five wrong ones would lock out the office's IP
    # đăng nhập từ trang ở site khác bị từ chối trước khi được đếm: năm lần sai sẽ khoá IP của cả văn phòng
    "/login": Route(Handler.login, PERM_PUBLIC, origin_policy=ORIGIN_IF_PRESENT),
    "/logout": Route(Handler.logout, PERM_PUBLIC, origin_policy=ORIGIN_IF_PRESENT),
    "/telegram/start": Route(Handler.telegram_start, PERM_NOT_WALL, origin_policy=ORIGIN_IF_PRESENT),
    "/telegram/unlink": Route(Handler.telegram_unlink, PERM_NOT_WALL, origin_policy=ORIGIN_IF_PRESENT),
    "/tv/request-code": Route(Handler.tv_pair, PERM_PUBLIC, origin_policy=ORIGIN_IF_PRESENT),
    "/tunnel/enroll": Route(Handler.post_tunnel_enroll, PERM_PUBLIC, origin_policy=ORIGIN_IF_PRESENT),
    "/ingest/leave": Route(Handler.post_ingest_leave, PERM_PUBLIC, origin_policy=ORIGIN_IF_PRESENT),
    "/app/staff/viewer/state": Route(Handler.post_staff_viewer_state, PERM_PUBLIC, origin_policy=ORIGIN_IF_PRESENT),
    "/app/staff/viewer/open": Route(Handler.staff_viewer_open, PERM_PUBLIC, origin_policy=ORIGIN_IF_PRESENT),
    "/app/staff/tunnel/state": Route(Handler.post_staff_tunnel_state, PERM_PUBLIC, origin_policy=ORIGIN_IF_PRESENT),
    "/tv/poll": Route(Handler.tv_pair, PERM_PUBLIC, origin_policy=ORIGIN_IF_PRESENT),
    # "Let IT see my screen": the plugin asks for a ticket with this computer's own key (no Origin: never from a web page); the person's
    # page then holds its session in a cookie, and only from the board's own page
    # "Cho IT xem màn hình": plugin xin vé bằng khoá riêng của máy này (không có Origin: không bao giờ từ trang web); sau đó trang của
    # người dùng giữ phiên trong cookie, và chỉ từ chính trang của bảng
    "/share/ticket": Route(Handler.share_ticket, PERM_PUBLIC, share=True),
    **{path: Route(Handler.share_staff, PERM_PUBLIC, origin_policy=ORIGIN_REQUIRED, share=True)
       for path in ("/share/open", "/share/poll", "/share/allow", "/share/refuse", "/share/end")},
    # the extension sends Origin chrome-extension://... and no cookie; a foreign web page is refused like on /tv/...
    # tiện ích gửi Origin chrome-extension://... và không có cookie; trang web lạ bị từ chối như với /tv/...
    "/ext/request-code": Route(Handler.tv_pair, PERM_PUBLIC, origin_policy=ORIGIN_EXTENSION),
    "/ext/poll": Route(Handler.tv_pair, PERM_PUBLIC, origin_policy=ORIGIN_EXTENSION),
    # the extension's own key in the Authorization header revokes only that key
    # khoá của chính tiện ích trong header Authorization chỉ thu hồi khoá đó
    "/ext/unpair": Route(Handler.ext_unpair, PERM_DEVICE_KEY, origin_policy=ORIGIN_EXTENSION),
    "/ingest": Route(Handler.ingest, PERM_INGEST_KEY),
    # the Go receiver writes its batches, and passes on as they came the sends it does not handle itself (docs/RECEIVER.md)
    # bộ nhận Go ghi các lô của nó, và chuyển nguyên văn những lần gửi nó không tự xử lý (docs/RECEIVER.md)
    "/internal/rows": Route(Handler.internal_rows, PERM_RECEIVER, receiver=True),
    "/internal/ingest": Route(Handler.ingest, PERM_RECEIVER_SEND, receiver=True),
    # a logged-in board asks for a ticket to the live feed of the Go receiver; only from the board's own page, only with the feed set up
    # bảng đã đăng nhập xin vé vào luồng số trực tiếp của bộ nhận Go; chỉ từ chính trang của bảng, chỉ khi luồng đã được cài
    "/sse/ticket": Route(Handler.sse_ticket, PERM_LOGIN, origin_policy=ORIGIN_REQUIRED, receiver=True),
    # an AI project or application sends the turns it measured, with a key an admin made; write-only
    # dự án hay ứng dụng AI gửi các lượt nó đã đo, bằng khoá quản trị đã tạo; chỉ ghi
    "/projects/ingest": Route(Handler.project_ingest, PERM_PROJECT_KEY, projects=True),
    # an admin makes a key for a project (shown once), or pastes prices that go on top of the price file
    # quản trị tạo khoá cho một dự án (hiện một lần), hoặc dán giá đè lên bảng giá
    "/admin/project-key": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True, projects=True),
    "/admin/project-prices": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True, projects=True),
    "/admin/project-delete": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True, projects=True),
    "/admin/device-revoke": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/device-forget": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/device-delete": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/plugin-policy": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/telegram-protect": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/share-screen": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/phone-approve": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/phone-verify": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    # AI Worker Viewer's open window on staff computers (board/viewopen.py): the limit asks the OTP again; taking a password or closing
    # a window does not, but each is logged and told on Telegram
    # cửa mở của AI Worker Viewer trên máy nhân viên (board/viewopen.py): đổi mức hỏi lại OTP; lấy mật khẩu hay đóng cửa thì không,
    # nhưng lần nào cũng ghi lại và báo qua Telegram
    "/admin/viewer-open-limit": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/viewer-open-control": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
    "/admin/viewer-open-close": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
    # who tries a Tunnel update first, and opening it to every computer: the second one can cut every staff computer off, so it asks the OTP
    # ai thử bản cập nhật Tunnel trước, và mở nó cho mọi máy: việc sau có thể cắt mọi máy nhân viên, nên hỏi OTP
    "/admin/tunnel-update-pilot": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
    "/admin/tunnel-update-release": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    # let one computer send numbers and fetch updates from any network, or take that back (OFFICE_NETS)
    # cho một máy gửi số liệu và tải bản cập nhật từ mọi mạng, hoặc thôi cho (OFFICE_NETS)
    "/admin/device-relink": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/device-roam": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    # the .msi with a place in Tunnel for one staff computer: it holds that computer's Tunnel key, so the OTP is asked again (in the handler,
    # which answers with the file, not with JSON)
    # gói .msi kèm một chỗ trong Tunnel cho một máy nhân viên: gói giữ khoá Tunnel của máy, nên phải nhập lại OTP (trong hàm xử lý,
    # vì nó trả về file, không phải JSON)
    "/admin/plugin-tunnel.msi": Route(Handler.post_plugin_tunnel_msi, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
    "/admin/plugin-tunnel.zip": Route(Handler.post_plugin_tunnel_msi, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
    "/admin/plugin-tunnel.deb": Route(Handler.post_plugin_tunnel_msi, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
    "/admin/share-ticket": Route(Handler.share_admin, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True, share=True),
    "/admin/share-claim": Route(Handler.share_admin, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True, share=True),
    "/admin/share-poll": Route(Handler.share_admin, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, share=True),
    "/admin/share-answer": Route(Handler.share_admin, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, share=True),
    "/admin/share-end": Route(Handler.share_admin, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, share=True),
    "/admin/tunnel-invite": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/tunnel-revoke": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    # the Gemma server the staff computers are told of: setting it needs the OTP again, checking it only reads (board/gemma.py)
    # máy chủ Gemma được báo cho máy nhân viên: đặt thì phải nhập lại OTP, kiểm thì chỉ đọc (board/gemma.py)
    "/admin/gemma-server": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/gemma-check": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
    # an AI tool with a key an admin approved asks the board's numbers; read-only
    # công cụ AI có khoá đã được quản trị duyệt hỏi số liệu của bảng; chỉ đọc
    "/mcp": Route(Handler.mcp_post, PERM_MCP_KEY, mcp=True),
    # the board's own page asks for a code and then for the key; a page on another site, or a request with no Origin, is refused
    # trang của chính bảng xin mã rồi xin khoá; trang ở nơi khác, hoặc yêu cầu không có Origin, bị từ chối
    "/mcp/request-code": Route(Handler.tv_pair, PERM_PUBLIC, origin_policy=ORIGIN_REQUIRED, mcp=True),
    "/mcp/poll": Route(Handler.tv_pair, PERM_PUBLIC, origin_policy=ORIGIN_REQUIRED, mcp=True),
    # the Telegram bot process on this machine hands over each message it gets, and is told what to answer
    # tiến trình bot Telegram trên máy này đưa từng tin nó nhận được, và được cho biết phải trả lời gì
    "/bot/telegram": Route(Handler.bot_telegram, PERM_BOT_KEY, telegram_ask=True),
    # the window inside Telegram trades Telegram's signed fields for a session, and can disconnect its own chat
    # khung bên trong Telegram đổi các trường Telegram đã ký lấy một phiên, và có thể ngắt chính chat của nó
    "/tg/session": Route(Handler.tg_session, PERM_PUBLIC, origin_policy=ORIGIN_IF_PRESENT, telegram_app=True),
    "/tg/unpair": Route(Handler.tg_unpair, PERM_TG_SESSION, telegram_app=True),
    "/tg/settings": Route(Handler.tg_settings, PERM_TG_SESSION, telegram_app=True),
    "/tg/phone-pair": Route(Handler.tg_phone_pair, PERM_TG_SESSION, telegram_app=True),
    "/tg/phone-unpair": Route(Handler.tg_phone_unpair, PERM_TG_SESSION, telegram_app=True),
    # /ai-worker:phone asks for a pairing code with this computer's own key (no Origin: never from a web page)
    # /ai-worker:phone xin mã ghép bằng khoá riêng của máy này (không có Origin: không bao giờ từ trang web)
    "/phone/code": Route(Handler.phone_code, PERM_PUBLIC, telegram_app=True),
    # approving from a phone: the computer asks with its own key, the owner answers in the window (board/approvals.py)
    # duyệt từ điện thoại: máy hỏi bằng khoá riêng của nó, chủ máy trả lời trong khung (board/approvals.py)
    **{path: Route(Handler.approve_device, PERM_PUBLIC, telegram_app=True, phone_approve=True) for path in ("/approve/away", "/approve/open", "/approve/poll")},
    "/tg/approve": Route(Handler.tg_approve, PERM_TG_SESSION, telegram_app=True, phone_approve=True),
    "/mini/handoff": Route(Handler.mini_action, PERM_LOGIN, origin_policy=ORIGIN_IF_PRESENT),
    "/mini/app/ticket": Route(Handler.post_app_ticket, PERM_LOGIN, origin_policy=ORIGIN_IF_PRESENT),
    "/mini/pair": Route(Handler.mini_self_pair, PERM_PUBLIC, origin_policy=ORIGIN_REQUIRED),
    "/mini/settings": Route(Handler.mini_action, PERM_LOGIN, origin_policy=ORIGIN_REQUIRED),
    "/mini/unpair": Route(Handler.mini_action, PERM_LOGIN, origin_policy=ORIGIN_REQUIRED),
    "/locations": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
    "/team-csv": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
    "/team-sale": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
    "/admin/confirm": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
    "/admin/accounts": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/sessions": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/tv-view": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/tv-approve": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/tv-revoke": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/tv-rename": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    "/admin/tv-app": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED, require_otp=True),
    # reloading a screen changes no permission or data, so it does not require re-entering the OTP
    # tải lại màn hình không đổi quyền hay dữ liệu gì, nên không bắt nhập lại OTP
    "/admin/tv-reload": Route(Handler.admin_action, PERM_ADMIN, origin_policy=ORIGIN_REQUIRED),
}


def find_get_route(path: str) -> Optional[Route]:
    base_path = path.split("?", 1)[0]
    if base_path.startswith("/static/"):
        return STATIC_ROUTE
    if base_path.startswith("/releases/"):
        return RELEASES_ROUTE
    d = GET_ROUTES.get(base_path)
    return d if d and (base_path == path or d.allow_query) else None


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--export-json":
        for rel in db.export_json(sys.argv[2]):
            print(rel)
        sys.exit(0)
    if len(sys.argv) == 3 and sys.argv[1] == "--forget-device":
        with db.data_db().tx() as c:
            forgotten = c.execute("DELETE FROM identities WHERE device = ?", (sys.argv[2],)).rowcount
        # its own key goes too, so the computer enrols again with the shared key at its next send
        # khoá riêng của nó cũng bị bỏ, để máy ghi danh lại bằng khoá chung ở lần gửi sau
        forgotten += DEVICE_KEYS.forget(sys.argv[2])
        print("forgot %s" % sys.argv[2] if forgotten else "no such device: %s" % sys.argv[2])
        sys.exit(0 if forgotten else 1)
    if len(sys.argv) == 3 and sys.argv[1] == "--revoke-device":
        # the computer's key stops working within REVOKED_RECHECK_SECONDS in the running webhook, and the shared key no longer sends for it;
        # --forget-device lets it back
        # khoá của máy thôi có hiệu lực trong webhook đang chạy sau tối đa REVOKED_RECHECK_SECONDS, và khoá chung cũng không gửi cho nó được
        # nữa; --forget-device cho nó quay lại
        revoked = DEVICE_KEYS.revoke(sys.argv[2], time.time())
        if revoked:
            AUDIT_LOG.write(action="device-revoked", device=sys.argv[2], actor="command line")
        print("revoked %s" % sys.argv[2] if revoked else "no key to revoke for: %s" % sys.argv[2])
        sys.exit(0 if revoked else 1)
    if len(sys.argv) in (2, 3) and sys.argv[1] == "--rotate-device-secret" and sys.argv[2:] in ([], ["--drop-old"]):
        # a new signing secret, and every computer gets a new key at its next send; --drop-old also stops the old keys at once, for a
        # file of secrets that leaked: every computer then enrols again with the shared key. Run it with the webhook stopped
        # một bí mật ký mới, và mọi máy nhận khoá mới ở lần gửi kế tiếp; --drop-old còn dừng ngay các khoá cũ, khi file bí mật bị lộ:
        # khi đó mọi máy ghi danh lại bằng khoá chung. Chạy khi webhook đã dừng
        drop_old = sys.argv[2:] == ["--drop-old"]
        kid = DEVICE_KEYS.rotate(time.time(), drop_old)
        AUDIT_LOG.write(action="device-secret-rotated", kid=kid, dropOld=drop_old, actor="command line")
        if settings.RECEIVER_ENABLED:
            receiver.write_secrets(time.time())
        print("new signing secret %s; every computer gets a new key at its next send%s" % (
            kid, "; old keys stop now, computers enrol again with the shared key" + (" (SHARED_KEY_MODE is off: none can)" if settings.SHARED_KEY_MODE == "off" else "") if drop_old else ""))
        sys.exit(0)
    if len(sys.argv) == 3 and sys.argv[1] == "--forget-usage":
        forgotten = DAILY.forget(sys.argv[2], AUDIT_LOG.write)
        print("deleted %d daily rows of %s" % (forgotten, sys.argv[2]) if forgotten else "no daily rows for: %s" % sys.argv[2])
        sys.exit(0 if forgotten else 1)
    if not settings.INGEST_KEY:
        sys.exit("INGEST_KEY is required. See README.md.")
    # data files readable only by the account running the webhook
    # file dữ liệu chỉ tài khoản chạy webhook đọc được
    os.umask(0o077)
    print("AI Worker webhook listening on %s:%d, data in %s (SQLite %s)" % (BIND_ADDR, PORT, DATA_DIR, sqlite3.sqlite_version), flush=True)
    imported_count = ACCOUNTS.import_from_env()
    if imported_count:
        print("Imported %d accounts from the config file" % imported_count, flush=True)
    # sealed OTP secrets with no key, or a key that is not theirs: nobody could log in, so say why and stop
    # khoá OTP đã niêm phong mà không có khoá, hoặc khoá không phải của chúng: không ai đăng nhập được, nên nói lý do rồi dừng
    problem = ACCOUNTS.sealing_problem()
    if problem:
        sys.exit(problem)
    sealed_count = ACCOUNTS.seal_all()
    if sealed_count:
        print("Sealed %d OTP secrets with the OTP key" % sealed_count, flush=True)
    print("OTP secrets: %s" % ("sealed with the OTP key" if ACCOUNTS.key else "not sealed, no OTP key (see docs/OPERATIONS.md)"), flush=True)
    db.drop_old_legacy_accounts(db.keys_db(), settings.KEYS_DIR, time.time())
    count = [t["role"] for t in ACCOUNTS.list_accounts()]
    print("Accounts: %d admin, %d wall display, %d view only" % (count.count(ADMIN), count.count(WALL), count.count(VIEWER)), flush=True)
    if ADMIN not in count:
        print("No admin yet, nobody can open /admin: sudo bash manage-otp.sh --rescue <name>", flush=True)
    receiver.started()
    if settings.RECEIVER_ENABLED and settings.RECEIVER_FAST_APPLY:
        # the devices rows held back are written every 30 seconds, and once more when the service is stopped (systemctl stop, restart)
        # các dòng devices đang để sau được ghi mỗi 30 giây, và thêm một lần khi dịch vụ bị dừng (systemctl stop, restart)
        threading.Thread(target=state_loop, daemon=True).start()

        def stop(signum, frame):
            DEVICES.write_late()
            raise SystemExit(0)
        signal.signal(signal.SIGTERM, stop)
    sys.setswitchinterval(settings.SWITCH_MS / 1000)
    threading.Thread(target=history_loop, daemon=True).start()
    threading.Thread(target=daily_loop, daemon=True).start()
    LimitedServer((BIND_ADDR, PORT), Handler).serve_forever()
