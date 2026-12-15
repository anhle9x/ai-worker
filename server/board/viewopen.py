"""The open window of AI Worker Viewer on staff computers: the person signed in lets admins in without a click for a while, and only an
admin gets the password. The board never opens a window: the staff computer's Tunnel service asks (packaging/tunnel/viewopen.go), with a
fresh random password, and the board may only shorten or refuse it, by the longest time an admin set here (0, the default, turns the
feature off for everyone). The board keeps each window and its password in memory only: a restart forgets them, and the Tunnel gives
them again at its next round. Every opening, closing, password handed to an admin and session is in the audit log, and every Telegram chat
of an admin is told, never the password, an address or a Viewer ID.
  Cửa mở của AI Worker Viewer trên máy nhân viên: người đăng nhập cho quản trị vào không cần bấm trong một thời gian, và chỉ quản trị lấy
  được mật khẩu. Bảng không bao giờ tự mở cửa: dịch vụ Tunnel của máy nhân viên xin (packaging/tunnel/viewopen.go), kèm một mật khẩu
  ngẫu nhiên mới, và bảng chỉ được rút ngắn hay từ chối, theo thời gian dài nhất quản trị đặt ở đây (0, mặc định, tắt tính năng cho mọi
  người). Bảng chỉ giữ mỗi cửa và mật khẩu của nó trong bộ nhớ: khởi động lại là quên, và Tunnel đưa lại ở vòng kế tiếp. Mỗi lần mở, đóng,
  đưa mật khẩu cho quản trị và mỗi phiên đều vào nhật ký kiểm toán, và mọi chat Telegram của quản trị được báo, không bao giờ có mật khẩu,
  địa chỉ hay mã Viewer."""

import re
import threading

from board.db import data_db
from board.lang import tx
from board.stores import AUDIT_LOG, DocumentStore
from board import tunnel

# the longest windows an admin may allow, in hours; 0 turns the feature off
# các mức dài nhất quản trị được cho phép, tính bằng giờ; 0 tắt tính năng
LIMIT_HOURS = (0, 1, 4, 8, 12)
# no window asked by a computer is longer than this, whatever the limit (the Viewer refuses more too)
# không cửa nào máy xin dài hơn mức này, mức đặt là gì cũng vậy (Viewer cũng từ chối dài hơn)
MAX_SECONDS = 24 * 3600
PASSWORD_RE = re.compile(r"[A-Za-z0-9]{16,64}\Z")
# a session that starts this soon after an admin took the password is that admin's
# phiên bắt đầu trong khoảng này sau khi một quản trị lấy mật khẩu được coi là của quản trị đó
CONTROL_MATCH_SECONDS = 120
# why a computer says its window closed
# lý do máy báo cửa của nó đã đóng
CLOSE_REASONS = ("off", "expired", "gone", "board", "admin", "restart")

LIMIT = DocumentStore(data_db(), "viewer-open")


class Windows:
    def __init__(self):
        self.lock = threading.Lock()
        # Tunnel address -> {"until", "password", "openedAt"}
        # địa chỉ Tunnel -> {"until", "password", "openedAt"}
        self.open = {}
        # Tunnel address -> [(when, admin)] of the passwords handed out, newest last
        # địa chỉ Tunnel -> [(lúc, quản trị)] các lần đưa mật khẩu, mới nhất ở cuối
        self.controls = {}
        # what the Telegram chats of admins are told at the bot's next round (board/chat.py, viewer_open_due)
        # những gì các chat Telegram của quản trị được báo ở vòng kế tiếp của bot (board/chat.py, viewer_open_due)
        self.told = []

    def tell(self, what: str, name: str, **more) -> None:
        self.told.append(dict(more, what=what, name=str(name or "")[:40]))
        del self.told[:-40]


WINDOWS = Windows()


def limit_seconds() -> int:
    hours = LIMIT.read().get("hours")
    return int(hours) * 3600 if hours in LIMIT_HOURS else 0


def place_name(ip: str) -> str:
    for v in (tunnel.STORE.d.get("devices") or {}).values():
        if v.get("staff") and v["address"] == ip:
            return v.get("name") or ""
    return ""


def _sweep(now: float) -> None:
    """Windows whose time is up are forgotten, with a line in the log; the computer says so too, but may be off. Holds WINDOWS.lock.
    Cửa hết giờ bị quên, kèm một dòng nhật ký; máy cũng báo, nhưng có thể đang tắt. Đang giữ WINDOWS.lock."""
    for ip in [ip for ip, w in WINDOWS.open.items() if w["until"] <= now]:
        WINDOWS.open.pop(ip)
        _mark_closed(ip, now)
        AUDIT_LOG.write(action="viewer-open-expired", address=ip, tv=place_name(ip))
        WINDOWS.tell("expired", place_name(ip))


def _closed_by_admin(ip: str, now: float) -> bool:
    """An admin closed this address's window, or its time ran out by the board's clock, within the longest window; kept on disk so a
    restart of the board does not undo it.
    Một quản trị đã đóng cửa của địa chỉ này, hay cửa hết giờ theo đồng hồ của bảng, trong khoảng cửa dài nhất; lưu trên đĩa để bảng
    khởi động lại không xoá được."""
    at = (LIMIT.read().get("closed") or {}).get(ip)
    return isinstance(at, (int, float)) and now * 1000 - at < MAX_SECONDS * 1000


def _mark_closed(ip: str, now: float) -> None:
    def edit(d):
        closed = {k: v for k, v in (d.get("closed") or {}).items() if isinstance(v, (int, float)) and now * 1000 - v < MAX_SECONDS * 1000}
        closed[ip] = int(now * 1000)
        d["closed"] = closed
    LIMIT.mutate(edit)


def _forget_closed(ip: str) -> None:
    """The person opened a new window: an admin's earlier close no longer holds.
    Người đó mở cửa mới: lần quản trị đóng trước đó không còn giá trị."""
    if ip in (LIMIT.read().get("closed") or {}):
        LIMIT.mutate(lambda d: (d.get("closed") or {}).pop(ip, None))


def set_limit(body: dict, user: str, now: float) -> dict:
    """The admin's limit (with the OTP). Lowering it shortens every open window at once; 0 closes them all. The computers hear of it
    within a minute (their Tunnel asks every minute while a window is open).
    Mức của quản trị (có OTP). Hạ mức thì rút ngắn ngay mọi cửa đang mở; 0 đóng hết. Máy biết trong vòng một phút (Tunnel của máy hỏi
    mỗi phút khi cửa đang mở)."""
    hours = body.get("hours") if isinstance(body, dict) else None
    if isinstance(hours, bool) or hours not in LIMIT_HOURS:
        raise ValueError(tx("Invalid settings"))
    LIMIT.mutate(lambda d: d.update(hours=hours, setBy=user, setAt=int(now * 1000)))
    with WINDOWS.lock:
        for ip in list(WINDOWS.open):
            w = WINDOWS.open[ip]
            end = w["openedAt"] + hours * 3600
            if hours == 0 or end <= now:
                WINDOWS.open.pop(ip)
                WINDOWS.tell("closed", place_name(ip), by=user)
            elif end < w["until"]:
                w["until"] = end
        WINDOWS.tell("limit", "", by=user, hours=hours)
    return {"action": "viewer-open-limit", "hours": hours}


def staff_state(ip: str, now: float) -> dict:
    """What a staff computer's Tunnel reads: whether its window is open here, the seconds left, the limit, and whether the board still
    holds the password. Never the password.
    Điều Tunnel của máy nhân viên đọc: cửa của nó còn mở ở đây không, số giây còn lại, mức đặt, và bảng còn giữ mật khẩu không.
    Không bao giờ có mật khẩu."""
    with WINDOWS.lock:
        _sweep(now)
        w = WINDOWS.open.get(ip)
        limit = limit_seconds()
        if not w and limit > 0 and not _closed_by_admin(ip, now):
            # the board may have restarted and forgotten the window: the computer, if its window is open, gives it again (known false)
            # bảng có thể vừa khởi động lại và quên cửa: máy, nếu cửa của nó đang mở, đưa lại (known false)
            return {"open": True, "seconds": limit, "max": limit, "known": False}
        left = int(w["until"] - now) if w else 0
        return {"open": bool(w), "seconds": left, "max": limit, "known": bool(w)}


def staff_post(ip: str, body, now: float) -> dict:
    """A staff computer's Tunnel opens its window (seconds, password; again: given anew after the board's restart), says it closed it
    (close), or says a Viewer session started or ended (session). The window is never longer than the limit, and no other address's
    window is touched. Raises ValueError for anything else.
    Tunnel của máy nhân viên mở cửa (seconds, password; again: đưa lại sau khi bảng khởi động lại), báo đã đóng (close), hay báo một phiên
    Viewer bắt đầu hoặc kết thúc (session). Cửa không bao giờ dài hơn mức đặt, và không đụng tới cửa của địa chỉ khác. Sai khác thì
    ValueError."""
    if not isinstance(body, dict):
        raise ValueError("body")
    name = place_name(ip)
    with WINDOWS.lock:
        _sweep(now)
        if "seconds" in body:
            seconds, password = body.get("seconds"), body.get("password")
            if isinstance(seconds, bool) or not isinstance(seconds, int) or not 0 < seconds <= MAX_SECONDS:
                raise ValueError("seconds")
            if not isinstance(password, str) or not PASSWORD_RE.match(password):
                raise ValueError("password")
            limit = limit_seconds()
            if limit <= 0:
                AUDIT_LOG.write(action="viewer-open-refused", address=ip, tv=name)
                return {"open": False, "seconds": 0, "max": 0, "known": False}
            granted = min(seconds, limit)
            old = WINDOWS.open.get(ip)
            again = body.get("again") is True
            if again and not old and _closed_by_admin(ip, now):
                # an admin closed this window before the board restarted: it is not opened again
                # một quản trị đã đóng cửa này trước khi bảng khởi động lại: không mở lại
                return {"open": False, "seconds": 0, "max": limit, "known": False}
            if not again:
                _forget_closed(ip)
            if again and old and old["password"] == password:
                return {"open": True, "seconds": int(old["until"] - now), "max": limit, "known": True}
            opened = old["openedAt"] if again and old else now
            WINDOWS.open[ip] = {"until": now + granted, "password": password, "openedAt": opened}
            if again:
                # the board restarted, or the computer's Tunnel says so: logged, not told
                # bảng vừa khởi động lại, hay Tunnel của máy nói vậy: ghi lại, không báo
                AUDIT_LOG.write(action="viewer-open-again", address=ip, tv=name, seconds=granted)
            else:
                AUDIT_LOG.write(action="viewer-open-changed" if old else "viewer-open-on", address=ip, tv=name, seconds=granted, asked=seconds)
                WINDOWS.tell("changed" if old else "on", name, until=now + granted)
            return {"open": True, "seconds": granted, "max": limit, "known": True}
        if "close" in body:
            why = body.get("close") if body.get("close") in CLOSE_REASONS else "off"
            if WINDOWS.open.pop(ip, None):
                AUDIT_LOG.write(action="viewer-open-" + ("off" if why in ("off", "admin") else why), address=ip, tv=name)
                if why != "admin":
                    WINDOWS.tell(why, name)
            return {"open": False, "seconds": 0, "max": limit_seconds(), "known": False}
        if body.get("session") in ("start", "end"):
            w = WINDOWS.open.get(ip)
            AUDIT_LOG.write(action="viewer-open-session-" + body["session"], address=ip, tv=name, window=bool(w))
            if body["session"] == "start" and w:
                recent = [by for at, by in WINDOWS.controls.get(ip, []) if now - at <= CONTROL_MATCH_SECONDS]
                WINDOWS.tell("session" if recent else "session-unknown", name, by=recent[-1] if recent else "")
            return {"open": bool(w), "seconds": int(w["until"] - now) if w else 0, "max": limit_seconds(), "known": bool(w)}
    raise ValueError("body")


def control(address: str, user: str, now: float) -> str:
    """The password of a staff computer's open window, for an admin about to control it; logged and told each time.
    Mật khẩu cửa mở của một máy nhân viên, cho quản trị sắp điều khiển máy đó; lần nào cũng ghi lại và báo."""
    with WINDOWS.lock:
        _sweep(now)
        w = WINDOWS.open.get(str(address))
        if not w:
            raise ValueError(tx("This computer does not let admins in without asking now."))
        taken = WINDOWS.controls.setdefault(str(address), [])
        taken.append((now, str(user or "")[:80]))
        del taken[:-10]
        WINDOWS.tell("control", place_name(address), by=user)
        return w["password"]


def admin_close(address: str, user: str, now: float) -> dict:
    """An admin closes a staff computer's window: the password is forgotten here at once, and the computer closes it within a minute,
    ending a session let in by it.
    Quản trị đóng cửa của một máy nhân viên: mật khẩu bị quên ở đây ngay, và máy đóng cửa trong vòng một phút, kết thúc cả phiên vào bằng
    cửa đó."""
    with WINDOWS.lock:
        if not WINDOWS.open.pop(str(address), None):
            raise ValueError(tx("This computer does not let admins in without asking now."))
        _mark_closed(str(address), now)
        WINDOWS.tell("closed", place_name(address), by=user)
    return {"action": "viewer-open-close", "address": str(address), "tv": place_name(address)}


def admin_view(now: float) -> dict:
    """For /admin: the limit in hours, and the end of each open window by Tunnel address, in milliseconds. Never a password.
    Cho /admin: mức đặt tính bằng giờ, và giờ đóng của mỗi cửa đang mở theo địa chỉ Tunnel, tính bằng mili giây. Không bao giờ có mật khẩu."""
    with WINDOWS.lock:
        _sweep(now)
        windows = {ip: int(w["until"] * 1000) for ip, w in WINDOWS.open.items()}
    d = LIMIT.read()
    return {"hours": d.get("hours") if d.get("hours") in LIMIT_HOURS else 0, "setBy": d.get("setBy", ""), "windows": windows}


def take_told(now: float) -> list:
    with WINDOWS.lock:
        _sweep(now)
        out = WINDOWS.told[:]
        WINDOWS.told.clear()
    return out
