# "Let IT see my screen": a person shares their screen in the browser, view only, with one admin. Nothing is installed and nothing
# controls the computer: the browser asks the person each time, and the picture goes from browser to browser (WebRTC). This server only
# passes the two short descriptions the browsers trade (the offer and the answer), and keeps everything in memory.
#
# A session starts from a one-time ticket: the plugin asks for one with this computer's own key (/share/ticket), or an admin makes one on
# the Admin page. The page shows a 4-digit code the person reads to IT; an admin types it with their OTP, the page then names that admin,
# and only a click on "Share" opens the browser's own picker.
#
# "Cho IT xem màn hình": một người chia sẻ màn hình trong trình duyệt, chỉ xem, cho một quản trị. Không cài gì và không gì điều khiển
# máy: trình duyệt hỏi người đó mỗi lần, và hình đi thẳng từ trình duyệt này sang trình duyệt kia (WebRTC). Máy chủ này chỉ chuyển hai
# đoạn mô tả ngắn mà hai trình duyệt trao nhau (offer và answer), và giữ mọi thứ trong bộ nhớ.
#
# Một phiên bắt đầu từ một vé dùng một lần: plugin xin vé bằng khoá riêng của máy này (/share/ticket), hoặc quản trị tạo vé trên trang
# Quản trị. Trang hiện một mã 4 số để người đó đọc cho IT; quản trị nhập mã kèm OTP, khi đó trang nêu tên quản trị đó, và chỉ khi bấm
# "Cho xem" thì hộp chọn của chính trình duyệt mới mở.
import base64
import hashlib
import hmac
import re
import secrets
import threading

from board import settings
from board.db import data_db
from board.lang import tx
from board.stores import DocumentStore

TICKET_SECONDS = 600
# a code not taken by an admin, or a request not answered by the person, ends after this
# mã chưa được quản trị nhận, hay lời xin chưa được người đó trả lời, hết sau ngần này
CODE_SECONDS = 600
# the browsers have this long to connect once the person said yes
# hai trình duyệt có ngần này để nối với nhau khi người đó đã đồng ý
CONNECT_SECONDS = 120
MAX_SECONDS = 1800
# a side that stops asking for this long has gone (tab closed, computer asleep): the session ends
# một bên không hỏi trong ngần này là đã đi (đóng tab, máy ngủ): phiên kết thúc
QUIET_SECONDS = 45
# an ended session is kept a little, so the other side is told why
# phiên đã kết thúc được giữ thêm một chút, để bên kia được báo lý do
KEEP_ENDED_SECONDS = 120
MAX_LIVE = 10
MAX_PER_IP = 3
MAX_TICKETS = 50
SDP_MAX = 32768
# the person's cookie outlives the longest session
# cookie của người dùng sống lâu hơn phiên dài nhất
COOKIE_SECONDS = CODE_SECONDS + CONNECT_SECONDS + MAX_SECONDS + 300
# wrong codes one admin may type in the window
# số mã sai một quản trị được nhập trong khoảng thời gian
CLAIM_TRIES = 5
CLAIM_WINDOW = 600

WAITING, ASKED, OFFERED, LIVE, ENDED = "waiting", "asked", "offered", "live", "ended"


def ice_servers(now: float) -> list:
    """What the two browsers may use to find each other: the STUN addresses, and the TURN relay with a password good for the longest
    session (coturn's use-auth-secret: the name is the time it stops working, the password its HMAC with the shared secret).
    Thứ hai trình duyệt được dùng để tìm nhau: các địa chỉ STUN, và trạm TURN với mật khẩu dùng được bằng phiên dài nhất
    (use-auth-secret của coturn: tên là lúc hết hạn, mật khẩu là HMAC của tên với bí mật dùng chung)."""
    out = []
    if settings.SHARE_STUN_URLS:
        out.append({"urls": list(settings.SHARE_STUN_URLS)})
    if settings.SHARE_TURN_URLS and settings.SHARE_TURN_SECRET:
        name = "%d:aiw" % int(now + CODE_SECONDS + CONNECT_SECONDS + MAX_SECONDS)
        password = base64.b64encode(hmac.new(settings.SHARE_TURN_SECRET.encode(), name.encode(), hashlib.sha1).digest()).decode()
        out.append({"urls": list(settings.SHARE_TURN_URLS), "username": name, "credential": password})
    return out


def clean_sdp(value) -> str:
    """An offer or an answer as the browser wrote it; anything else is refused. Never written to a log.
    Offer hay answer đúng như trình duyệt viết; thứ khác bị từ chối. Không bao giờ ghi vào nhật ký."""
    if not isinstance(value, str) or not value.startswith("v=0") or len(value) > SDP_MAX:
        return ""
    return value


class Shares:
    def __init__(self):
        self.lock = threading.Lock()
        self.tickets = {}
        # session key (the person's cookie) -> session; the admin's side finds it by its id
        # khoá phiên (cookie của người đó) -> phiên; phía quản trị tìm nó theo id
        self.sessions = {}
        self.tries = {}
        # what the Telegram chats of admins are told at the bot's next round (board/chat.py, share_due)
        # những gì các chat Telegram của quản trị được báo ở vòng kế tiếp của bot (board/chat.py, share_due)
        self.told = []

    def ticket(self, who: dict, now: float) -> str:
        """A one-time ticket for who (device, account, name, by); empty when too many wait.
        Một vé dùng một lần cho who (device, account, name, by); rỗng khi có quá nhiều vé đang chờ."""
        with self.lock:
            self._sweep(now)
            if len(self.tickets) >= MAX_TICKETS:
                return ""
            token = secrets.token_urlsafe(24)
            self.tickets[token] = dict(who, at=now)
            return token

    def open(self, token: str, ip: str, device_label: str, now: float):
        """Trades a ticket for a session: (key, view) or (None, reason).
        Đổi vé lấy một phiên: (key, view) hoặc (None, lý do)."""
        with self.lock:
            ended = self._sweep(now)
            t = self.tickets.pop(token, None) if isinstance(token, str) and len(token) <= 64 else None
            if not t:
                return None, "ticket", ended
            live = [s for s in self.sessions.values() if s["state"] != ENDED]
            if len(live) >= MAX_LIVE or sum(1 for s in live if s["ip"] == ip) >= MAX_PER_IP:
                return None, "busy", ended
            taken = {s["code"] for s in live}
            code = "%04d" % secrets.randbelow(10000)
            while code in taken:
                code = "%04d" % secrets.randbelow(10000)
            key = secrets.token_urlsafe(32)
            self.sessions[key] = {"id": secrets.token_urlsafe(12), "key": key, "code": code, "state": WAITING, "ip": ip, "deviceLabel": device_label[:80],
                                  "device": t.get("device", ""), "account": t.get("account", ""), "name": t.get("name", ""), "source": t.get("by", ""),
                                  "createdAt": now, "staffSeen": now, "adminSeen": 0.0, "by": "", "byIp": "", "offer": "", "answer": "",
                                  "allowedAt": 0.0, "liveAt": 0.0, "endedAt": 0.0, "reason": ""}
            return key, self._staff_view(self.sessions[key], now), ended

    def has_key(self, key: str) -> bool:
        with self.lock:
            return bool(key) and key in self.sessions

    def staff_poll(self, key: str, now: float):
        with self.lock:
            ended = self._sweep(now)
            s = self.sessions.get(key)
            if not s:
                return None, ended
            s["staffSeen"] = now
            return self._staff_view(s, now), ended

    def allow(self, key: str, offer: str, now: float) -> str:
        """The person clicked Share and picked what to show: their browser's offer. "" when done, else why not.
        Người đó bấm Cho xem và đã chọn thứ để hiện: offer của trình duyệt họ. "" khi xong, nếu không thì lý do."""
        with self.lock:
            s = self.sessions.get(key)
            if not s or s["state"] != ASKED:
                return "state"
            s.update(state=OFFERED, offer=offer, allowedAt=now, staffSeen=now)
            self.told.append({"what": "share", "by": s["by"], "name": self._who(s), "at": now})
            del self.told[:-20]
            return ""

    def end_by_staff(self, key: str, reason: str, now: float):
        with self.lock:
            s = self.sessions.get(key)
            if not s or s["state"] == ENDED:
                return None
            return self._end(s, reason, now)

    def claim(self, code: str, user: str, ip: str, now: float):
        """An admin typed a code: (view, "") or (None, why). Wrong codes are counted per admin.
        Quản trị nhập một mã: (view, "") hoặc (None, lý do). Mã sai được đếm theo từng quản trị."""
        with self.lock:
            self._sweep(now)
            tries = [t for t in self.tries.get(user, []) if now - t < CLAIM_WINDOW]
            if len(tries) >= CLAIM_TRIES:
                self.tries[user] = tries
                return None, "tries"
            typed = str(code or "").replace(" ", "").strip()
            s = next((s for s in self.sessions.values() if s["state"] != ENDED and re.fullmatch(r"[0-9]{4}", typed) and hmac.compare_digest(s["code"], typed)), None)
            if not s:
                self.tries[user] = tries + [now]
                return None, "wrong"
            if s["state"] != WAITING:
                return None, "taken"
            s.update(state=ASKED, by=user, byIp=ip, adminSeen=now)
            return self._admin_view(s), ""

    def admin_poll(self, sid: str, user: str, now: float):
        with self.lock:
            ended = self._sweep(now)
            s = self._mine(sid, user)
            if not s:
                return None, ended
            s["adminSeen"] = now
            return self._admin_view(s), ended

    def answer(self, sid: str, user: str, answer: str, now: float) -> str:
        with self.lock:
            s = self._mine(sid, user)
            if not s or s["state"] != OFFERED:
                return "state"
            s.update(state=LIVE, answer=answer, liveAt=now, adminSeen=now)
            return ""

    def end_by_admin(self, sid: str, user: str, now: float, failed: bool = False):
        """The admin stopped, or their browser could not reach the person's (failed): the person's page then says which, not "stopped".
        Quản trị dừng, hoặc trình duyệt của họ không nối được tới trình duyệt người kia (failed): trang của người đó nói đúng việc nào,
        không nói "đã dừng"."""
        with self.lock:
            s = self._mine(sid, user)
            if not s or s["state"] == ENDED:
                return None
            return self._end(s, "failed" if failed else "admin", now)

    def take_told(self) -> list:
        with self.lock:
            out, self.told = self.told, []
        return out

    def live_count(self, now: float) -> int:
        with self.lock:
            self._sweep(now)
            return sum(1 for s in self.sessions.values() if s["state"] != ENDED)

    def sweep(self, now: float) -> list:
        with self.lock:
            return self._sweep(now)

    # below: called with the lock held
    # bên dưới: gọi khi đang giữ khoá

    def _mine(self, sid: str, user: str):
        if not isinstance(sid, str) or not user:
            return None
        return next((s for s in self.sessions.values() if s["id"] == sid and s["by"] == user), None)

    @staticmethod
    def _who(s: dict) -> str:
        return s["name"] or s["account"] or s["deviceLabel"]

    def _end(self, s: dict, reason: str, now: float) -> dict:
        s.update(state=ENDED, reason=reason, endedAt=now, offer="", answer="")
        return self._record(s, now)

    @staticmethod
    def _record(s: dict, now: float) -> dict:
        """What the audit log keeps of an ended session: who saw whom, from where, for how long. No picture, no offer or answer.
        Thứ nhật ký giữ lại của một phiên đã kết thúc: ai xem ai, từ đâu, bao lâu. Không có hình, không có offer hay answer."""
        return {"viewer": s["by"], "viewerIp": s["byIp"], "clientIp": s["ip"], "device": s["deviceLabel"], "account": s["account"], "name": s["name"],
                "source": s["source"], "reason": s["reason"], "seconds": int(now - s["liveAt"]) if s["liveAt"] else 0}

    def _sweep(self, now: float) -> list:
        """Ends what ran out, drops what ended long ago and old tickets; returns the records of what it ended.
        Kết thúc phiên đã hết hạn, bỏ phiên đã kết thúc từ lâu và vé cũ; trả về biên bản của các phiên nó vừa kết thúc."""
        for token in [k for k, t in self.tickets.items() if now - t["at"] > TICKET_SECONDS]:
            del self.tickets[token]
        ended = []
        for key, s in list(self.sessions.items()):
            if s["state"] == ENDED:
                if now - s["endedAt"] > KEEP_ENDED_SECONDS:
                    del self.sessions[key]
                continue
            reason = ""
            if s["state"] in (WAITING, ASKED) and now - s["createdAt"] > CODE_SECONDS:
                reason = "expired"
            elif s["state"] == OFFERED and now - s["allowedAt"] > CONNECT_SECONDS:
                reason = "no-answer"
            elif s["state"] == LIVE and now - s["allowedAt"] > MAX_SECONDS:
                reason = "time"
            elif now - s["staffSeen"] > QUIET_SECONDS:
                reason = "staff-gone"
            elif s["state"] != WAITING and now - s["adminSeen"] > QUIET_SECONDS:
                reason = "admin-gone"
            if reason:
                ended.append(self._end(s, reason, now))
        for user in [u for u, t in self.tries.items() if not any(now - x < CLAIM_WINDOW for x in t)]:
            del self.tries[user]
        return ended

    def _staff_view(self, s: dict, now: float) -> dict:
        view = {"status": s["state"], "code": s["code"] if s["state"] == WAITING else "", "by": s["by"],
                "secondsLeft": max(0, int(s["createdAt"] + CODE_SECONDS - now)) if s["state"] in (WAITING, ASKED) else
                max(0, int(s["allowedAt"] + MAX_SECONDS - now)) if s["state"] == LIVE else 0}
        if s["state"] == ASKED:
            view["ice"] = ice_servers(now)
        if s["state"] == LIVE:
            view["answer"] = s["answer"]
        if s["state"] == ENDED:
            view["reason"] = s["reason"]
        return view

    def _admin_view(self, s: dict) -> dict:
        view = {"id": s["id"], "status": s["state"], "name": s["name"], "account": s["account"], "device": s["deviceLabel"], "ip": s["ip"],
                "fromAdmin": s["source"].startswith("admin:")}
        if s["state"] == OFFERED:
            view["offer"] = s["offer"]
            view["ice"] = ice_servers(s["allowedAt"])
        if s["state"] == ENDED:
            view["reason"] = s["reason"]
        return view


SHARES = Shares()


# The admin's switch on the Admin page. SHARE_SCREEN=0 written in /etc/ai-worker.env locks it off: the page cannot turn it back on.
# SHARE_SCREEN=1 means on until an admin turns it off; nothing written means off until an admin turns it on.
# Công tắc của quản trị trên trang Quản trị. SHARE_SCREEN=0 ghi trong /etc/ai-worker.env khoá nó ở trạng thái tắt: trang không bật lại
# được. SHARE_SCREEN=1 nghĩa là bật cho tới khi quản trị tắt; không ghi gì nghĩa là tắt cho tới khi quản trị bật.
SWITCH = DocumentStore(data_db(), "share-screen")


def locked() -> bool:
    return settings.SHARE_SCREEN_LOCKED


def turned_on() -> bool:
    if settings.SHARE_SCREEN_LOCKED:
        return False
    saved = SWITCH.read().get("on")
    return saved if isinstance(saved, bool) else settings.SHARE_SCREEN_ENABLED


def set_switch(body: dict, user: str, now: float) -> dict:
    """Saves the switch, tells every Telegram chat of an admin, and returns the audit details. Turning it off drops every link and session
    at once. ValueError when locked on the server or "on" is not true or false.
    Lưu công tắc, báo mọi chat Telegram của quản trị, và trả về chi tiết cho nhật ký. Tắt thì bỏ ngay mọi đường dẫn và phiên. ValueError
    khi bị khoá trên máy chủ hoặc "on" không phải true hay false."""
    on = body.get("on") if isinstance(body, dict) else None
    if not isinstance(on, bool):
        raise ValueError(tx("Invalid settings"))
    if settings.SHARE_SCREEN_LOCKED:
        raise ValueError(tx("Turned off on the server (SHARE_SCREEN=0)."))
    SWITCH.mutate(lambda d: d.update(on=on, setBy=user, setAt=int(now * 1000)))
    with SHARES.lock:
        if not on:
            SHARES.tickets.clear()
            SHARES.sessions.clear()
        SHARES.told.append({"what": "switch-on" if on else "switch-off", "by": str(user or "")[:80], "name": "", "at": now})
        del SHARES.told[:-20]
    return {"action": "share-screen-on" if on else "share-screen-off"}
