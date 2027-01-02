"""Approving a permission prompt of Claude Code from the person's own phone, while they are away from their own computer. Only the kind of
tool leaves the computer (one word of KINDS), and for a file whether it is inside the folder Claude works in (PLACES), with a random id:
never a command, a path, a file or a project. The one exception, a shell command, crosses this server sealed (SHELL). The computer asks, the server never calls it: /approve/open with the computer's own key (awd1.), then /approve/poll, which the server holds up to POLL_SECONDS.
Any trouble on the way and the computer shows its own prompt as if nothing had happened (fail-open).
Three locks, all off by default: PHONE_APPROVE=1 on the server, the admin's switch with the OTP (SWITCH), and the person's own "away mode"
on the computer (start_away), which ends by itself and comes with a long code. A chat types that code once: the server then keeps for
VERIFIED_DAYS that this chat proved it sees its computer's screen (VERIFIED, in board.db), across away modes, and asks again after an
unpairing, a new pairing or VERIFIED_DAYS. Until then a leaked bot token, which can sign the window's fields, cannot approve anything.
Only the owner of the computer approves: the chat paired with it (board/phone.py), never an admin for them. One answer per request,
"allow once" or "deny", within REQUEST_SECONDS. Requests and away modes are in memory: a restart ends them all, not VERIFIED.
  Duyệt hộp xin quyền của Claude Code từ điện thoại của chính người dùng, khi họ rời máy của mình. Chỉ loại công cụ rời khỏi máy (một chữ
  trong KINDS), và với file thì là nó nằm trong hay ngoài thư mục Claude đang làm (PLACES), kèm một mã ngẫu nhiên: không bao giờ có lệnh,
  đường dẫn, file hay dự án. Ngoại lệ duy nhất, lệnh shell, đi qua máy chủ này trong hộp niêm phong (SHELL). Máy hỏi, máy chủ không bao giờ gọi máy:
  /approve/open bằng khoá riêng của máy (awd1.), rồi /approve/poll, máy chủ giữ lời gọi này tối đa POLL_SECONDS. Trục trặc bất kỳ ở giữa
  thì máy hiện hộp hỏi của chính nó như chưa có gì xảy ra (fail-open).
  Ba lớp khoá, đều tắt mặc định: PHONE_APPROVE=1 trên máy chủ, công tắc của quản trị có OTP (SWITCH), và "chế độ rời máy" do chính người
  dùng bật trên máy (start_away), chế độ này tự tắt và đi kèm một mã dài. Một chat gõ mã đó một lần: máy chủ khi đó nhớ trong
  VERIFIED_DAYS ngày rằng chat này đã chứng minh nó thấy màn hình máy của mình (VERIFIED, trong board.db), qua nhiều lần rời máy, và hỏi
  lại sau khi bỏ ghép, ghép mới hoặc quá VERIFIED_DAYS ngày. Trước đó, khoá bot bị lộ, thứ ký được các trường của khung, không duyệt được gì.
  Chỉ chủ máy được duyệt: chat đã ghép với máy đó (board/phone.py), không bao giờ là quản trị duyệt thay. Mỗi yêu cầu một câu trả lời,
  "cho phép một lần" hoặc "từ chối", trong REQUEST_SECONDS. Yêu cầu và chế độ rời máy nằm trong bộ nhớ: khởi động lại là hết cả, trừ VERIFIED."""

import hashlib
import hmac
import re
import secrets
import threading

from board import settings
from board.db import data_db
from board.lang import tx
from board.phone import CODE_ALPHABET, CODE_LENGTH, normal_code
from board.security import CallLimit
from board.stores import AUDIT_LOG, DocumentStore

# the only words about a request that leave the computer; the plugin picks one from the tool's name (hooks/approve.ts)
# những chữ duy nhất về một yêu cầu rời khỏi máy; plugin chọn một chữ theo tên công cụ (hooks/approve.ts)
KINDS = ("edit", "read", "web", "mcp")
# a shell command, only with PHONE_APPROVE_SHELL=1: it comes with a sealed box this server carries and cannot open (hooks/shellbox.ts), and
# its answer with the phone's signature, handed back as it came: the computer checks it, this server cannot make one
# một lệnh shell, chỉ khi có PHONE_APPROVE_SHELL=1: nó đi kèm một hộp niêm phong mà máy chủ này chở nhưng không mở được
# (hooks/shellbox.ts), và câu trả lời kèm chữ ký của điện thoại, trao lại y nguyên: máy tự kiểm, máy chủ này không tạo ra được
SHELL = "shell"
BOX = re.compile(r"1\.[A-Za-z0-9_-]{12}\.[A-Za-z0-9_-]{22}\.[0-9]{13}\.[A-Za-z0-9_-]{22}\.[A-Za-z0-9_-]{600,22000}\.[A-Za-z0-9_-]{43}")
SEAL = re.compile(r"[A-Za-z0-9_-]{43}")
BODY_MAX, SHELL_BODY_MAX = 512, 23000
# where the file of an edit or read is, worked out on the computer; "" from a plugin older than this word, and for the other kinds
# file của lệnh sửa hay đọc nằm ở đâu, do máy tự tính; "" khi plugin cũ hơn chữ này, và với các loại khác
PLACES = ("inside", "outside")
PLACE_KINDS = ("edit", "read")
REQUEST_SECONDS = 120
POLL_SECONDS = 25
OPEN_PER_DEVICE = 3
# polls held at once, for the whole server and per computer: each holds one of the server's MAX_CONNECTIONS threads, so a held poll never
# takes more than an eighth of them and /ingest keeps its room; past the ceiling a poll answers at once, and the computer's own waiting
# ends sooner and shows its prompt (fail-open)
# số lần hỏi được giữ cùng lúc, cho cả máy chủ và cho mỗi máy: mỗi lần giữ một trong MAX_CONNECTIONS luồng của máy chủ, nên các lần hỏi
# bị giữ không bao giờ chiếm quá một phần tám số đó và /ingest vẫn còn chỗ; quá trần thì lần hỏi trả lời ngay, và việc chờ của máy kết
# thúc sớm hơn rồi hiện hộp hỏi của nó (fail-open)
HELD_MAX = max(4, settings.MAX_CONNECTIONS // 8)
# one for each request a computer may have open: with fewer, a second command asked at the same time stops waiting at once
# mỗi yêu cầu một máy được mở thì một lần giữ: ít hơn thì lệnh thứ hai hỏi cùng lúc sẽ thôi chờ ngay
HELD_PER_DEVICE = OPEN_PER_DEVICE
AWAY_HOURS, AWAY_HOURS_MAX = 4, 8
OPEN_LIMIT = CallLimit(30, 600)
AWAY_LIMIT = CallLimit(10, 600)
DECIDE_LIMIT = CallLimit(30, 600)
# wrong away codes typed in a window, per chat; past it the chat cannot approve for 10 minutes
# mã rời máy gõ sai trong khung, theo chat; quá mức thì chat không duyệt được trong 10 phút
WRONG_CODE_LIMIT = CallLimit(5, 600)
OPEN, ALLOWED, DENIED, EXPIRED = "open", "allow", "deny", "expired"
# how long a chat that typed a right away code answers without it
# chat đã gõ đúng mã rời máy được trả lời mà không cần mã trong bao lâu
VERIFIED_DAYS = 30
VERIFIED_SECONDS = VERIFIED_DAYS * 86400


class Verified:
    """The chats that typed a right away code, and when (the table phone_verified). A chat is forgotten when it unpairs or pairs again,
    so a code always comes from a computer the chat has now; a row past VERIFIED_SECONDS counts for nothing and goes at the next write.
    Các chat đã gõ đúng mã rời máy, và lúc nào (bảng phone_verified). Chat bị quên khi bỏ ghép hoặc ghép lại, nên mã luôn đến từ một
    máy mà chat đang có; dòng quá VERIFIED_SECONDS không còn tác dụng và bị xoá ở lần ghi kế tiếp."""

    def __init__(self, database):
        self.db = database

    def until(self, chat: str, now: float) -> float:
        """Until when this chat answers without the code; 0 when it must type it.
        Chat này được trả lời không cần mã tới lúc nào; 0 khi phải gõ mã."""
        if not isinstance(chat, str) or not chat:
            return 0
        rows = self.db.rows("SELECT at FROM phone_verified WHERE chat = ?", (chat,))
        end = rows[0][0] + VERIFIED_SECONDS if rows else 0
        return end if end > now else 0

    def note(self, chat: str, now: float) -> None:
        with self.db.tx() as c:
            c.execute("DELETE FROM phone_verified WHERE at <= ?", (int(now) - VERIFIED_SECONDS,))
            c.execute("INSERT OR REPLACE INTO phone_verified (chat, at) VALUES (?, ?)", (chat, int(now)))

    def forget(self, chat: str) -> bool:
        with self.db.tx() as c:
            return c.execute("DELETE FROM phone_verified WHERE chat = ?", (chat,)).rowcount > 0


VERIFIED = Verified(data_db())


def place_field(place) -> dict:
    """The place for a row of the audit log, left out when the computer sent none.
    Vị trí cho một dòng nhật ký, bỏ đi khi máy không gửi."""
    return {"place": place} if place in PLACES else {}


def note_wrong(telegram_id: str, now: float) -> None:
    WRONG_CODE_LIMIT.allow(telegram_id, now)


def too_many_wrong(telegram_id: str, now: float) -> bool:
    """Whether this chat typed WRONG_CODE_LIMIT wrong away codes in its window of time.
    Chat này đã gõ sai mã rời máy đủ WRONG_CODE_LIMIT lần trong khoảng thời gian của nó chưa."""
    with WRONG_CODE_LIMIT.lock:
        recent = [t for t in WRONG_CODE_LIMIT.seen.get(telegram_id, []) if t > now - WRONG_CODE_LIMIT.window_seconds]
    return len(recent) >= WRONG_CODE_LIMIT.per_window


def own_phone(user: str, now: float) -> dict:
    """The admin's own phone, through the Telegram linked to their board account: whether it is linked, whether its chat is paired with
    a computer, and until when that chat needs no away code (ms, 0 when it does). The same row the away code writes, so both agree.
    Điện thoại của chính quản trị, qua Telegram đã liên kết với tài khoản bảng của họ: đã liên kết chưa, chat của nó đã ghép với máy nào
    chưa, và chat đó không cần mã rời máy tới lúc nào (ms, 0 khi cần). Cùng một dòng mà mã rời máy ghi, nên hai cách luôn khớp nhau."""
    from board.stores import ACCOUNTS, TV, chat_key
    KIND_TELEGRAM = settings.KIND_TELEGRAM
    telegram_id = str(ACCOUNTS.d.get("accounts", {}).get(user, {}).get("telegramId") or "")
    if not telegram_id:
        return {"linked": False, "paired": False, "until": 0}
    chat = TV.id_of(chat_key(telegram_id))
    row = TV.d.get(chat) or {}
    paired = row.get("kind") == KIND_TELEGRAM and row.get("expiresAt", 0) > now and row.get("app") is True and bool(row.get("phoneDevices"))
    return {"linked": True, "paired": paired, "chat": chat if paired else "", "name": row.get("name", "") if paired else "",
            "until": int(VERIFIED.until(chat, now) * 1000) if paired else 0}


def verify_own_phone(user: str, now: float) -> dict:
    """The second way to verify a phone: an admin who just typed their OTP marks the chat of their own linked Telegram, as if it had
    typed the away code. Never someone else's chat. Raises when there is nothing to verify.
    Cách thứ hai để xác minh điện thoại: quản trị vừa gõ OTP đánh dấu chat của chính Telegram đã liên kết của họ, như thể nó đã gõ
    mã rời máy. Không bao giờ là chat của người khác. Báo lỗi khi không có gì để xác minh."""
    if not turned_on():
        raise ValueError(tx("Approving from a phone is turned off."))
    mine = own_phone(user, now)
    if not mine["linked"]:
        raise ValueError(tx("Link your Telegram first: Telegram page, Link Telegram."))
    if not mine["paired"]:
        raise ValueError(tx("Pair your phone first: type /ai-worker:phone."))
    VERIFIED.note(mine["chat"], now)
    return {"action": "approve-verified-admin", "days": VERIFIED_DAYS, "tv": mine["name"], "id": mine["chat"], "kind": settings.KIND_TELEGRAM}


SWITCH = DocumentStore(data_db(), "phone-approve")


def turned_on() -> bool:
    """All the server's locks open: the window, PHONE_APPROVE=1 and the admin's switch.
    Mọi lớp khoá phía máy chủ đã mở: khung, PHONE_APPROVE=1 và công tắc của quản trị."""
    return settings.TELEGRAM_APP_ENABLED and settings.PHONE_APPROVE_ENABLED and SWITCH.read().get("on") is True


def shell_on() -> bool:
    """Whether shell commands may be put to the phone: every lock above and PHONE_APPROVE_SHELL=1.
    Lệnh shell có được đưa lên điện thoại không: mọi khoá ở trên và PHONE_APPROVE_SHELL=1."""
    return turned_on() and settings.PHONE_APPROVE_SHELL_ENABLED


def set_switch(body: dict, user: str, now: float) -> dict:
    """The admin's switch (with the OTP). Turning it off drops every request and away mode at once. Every admin chat is told.
    Công tắc của quản trị (có OTP). Tắt thì bỏ ngay mọi yêu cầu và chế độ rời máy. Mọi chat của quản trị đều được báo."""
    on = body.get("on") if isinstance(body, dict) else None
    if not isinstance(on, bool):
        raise ValueError(tx("Invalid settings"))
    if not settings.PHONE_APPROVE_ENABLED:
        raise ValueError(tx("Turned off on the server (PHONE_APPROVE is not 1)."))
    SWITCH.mutate(lambda d: d.update(on=on, setBy=user, setAt=int(now * 1000)))
    with REQUESTS.lock:
        if not on:
            REQUESTS.rows.clear()
            REQUESTS.away.clear()
            REQUESTS.changed.notify_all()
        REQUESTS.told.append({"what": "switch-on" if on else "switch-off", "by": str(user or "")[:80]})
        del REQUESTS.told[:-20]
    return {"action": "phone-approve-on" if on else "phone-approve-off"}


def _hash(code: str) -> str:
    return hashlib.sha256(code.encode("utf-8")).hexdigest()


class Requests:
    def __init__(self):
        self.lock = threading.Lock()
        self.changed = threading.Condition(self.lock)
        # request id -> {"device", "kind", "at", "state", "by"}; a shell command also has "box" and "seal", in this memory only
        # mã yêu cầu -> {"device", "kind", "at", "state", "by"}; lệnh shell còn có "box" và "seal", chỉ nằm trong bộ nhớ này
        self.rows = {}
        # device -> {"until", "hash"}: away mode, with the hash of its code
        # máy -> {"until", "hash"}: chế độ rời máy, kèm băm của mã
        self.away = {}
        # requests opened since the bot's last round, and the switch's changes, for board/chat.py
        # các yêu cầu mở từ vòng trước của bot, và thay đổi của công tắc, cho board/chat.py
        self.fresh = []
        self.told = []
        # device -> polls being held for it now; their sum is checked against HELD_MAX
        # máy -> số lần hỏi đang được giữ cho nó; tổng được so với HELD_MAX
        self.held = {}

    def _sweep(self, now: float) -> None:
        for r in self.rows.values():
            if r["state"] == OPEN and now - r["at"] >= REQUEST_SECONDS:
                r["state"] = EXPIRED
                r["box"] = ""
                AUDIT_LOG.write(action="approve-expire", tool=r["kind"], **r["who"])
        self.rows = {rid: r for rid, r in self.rows.items() if now - r["at"] < REQUEST_SECONDS + 60}
        self.away = {d: a for d, a in self.away.items() if a["until"] > now}

    def start_away(self, device: str, hours, now: float) -> tuple:
        """Away mode for this computer, and its code, shown once on the computer. (code, until).
        Chế độ rời máy cho máy này, và mã của nó, hiện một lần trên máy. (mã, đến lúc)."""
        hours = hours if isinstance(hours, int) and not isinstance(hours, bool) and 1 <= hours <= AWAY_HOURS_MAX else AWAY_HOURS
        code = "".join(secrets.choice(CODE_ALPHABET) for _ in range(CODE_LENGTH))
        until = now + hours * 3600
        with self.lock:
            self._sweep(now)
            self.away[device] = {"until": until, "hash": _hash(code)}
        return code, until

    def stop_away(self, device: str) -> bool:
        with self.lock:
            gone = self.away.pop(device, None) is not None
            for r in self.rows.values():
                if r["device"] == device and r["state"] == OPEN:
                    r["state"] = EXPIRED
                    r["box"] = ""
            self.changed.notify_all()
            return gone

    def away_until(self, device: str, now: float) -> float:
        with self.lock:
            a = self.away.get(device)
            return a["until"] if a and a["until"] > now else 0

    def open(self, device: str, kind, who: dict, now: float, place=None, box=None) -> tuple:
        """A new request: (id, "") or ("", why). Refused when the kind is not one of KINDS, the place is not one of PLACES, the computer
        is not in away mode, or it has OPEN_PER_DEVICE requests open already.
        Một yêu cầu mới: (mã, "") hoặc ("", lý do). Từ chối khi loại không thuộc KINDS, vị trí không thuộc PLACES, máy không ở chế độ
        rời máy, hoặc máy đã có OPEN_PER_DEVICE yêu cầu đang mở."""
        if kind not in KINDS and not (kind == SHELL and shell_on()):
            return "", "kind"
        if (kind == SHELL) != (box is not None) or (box is not None and not (isinstance(box, str) and BOX.fullmatch(box))):
            return "", "box"
        if place is not None and (place not in PLACES or kind not in PLACE_KINDS):
            return "", "place"
        with self.lock:
            self._sweep(now)
            if device not in self.away:
                return "", "not-away"
            if sum(1 for r in self.rows.values() if r["device"] == device and r["state"] == OPEN) >= OPEN_PER_DEVICE:
                return "", "busy"
            rid = secrets.token_urlsafe(16)
            self.rows[rid] = {"device": device, "kind": kind, "place": place or "", "at": now, "state": OPEN, "by": "", "who": dict(who), "box": box or "", "seal": ""}
            self.fresh.append(rid)
            del self.fresh[:-100]
            return rid, ""

    def wait(self, device: str, rid, now: float, clock, seconds: float = POLL_SECONDS) -> str:
        """The state of the computer's own request, waiting up to seconds for an answer; "" for an id that is not this computer's.
        Trạng thái yêu cầu của chính máy này, chờ tối đa bấy nhiêu giây để có câu trả lời; "" cho mã không phải của máy này."""
        if not isinstance(rid, str) or len(rid) > 64:
            return ""
        with self.lock:
            if sum(self.held.values()) >= HELD_MAX or self.held.get(device, 0) >= HELD_PER_DEVICE:
                seconds = 0
            end = now + seconds
            self.held[device] = self.held.get(device, 0) + 1
            try:
                while True:
                    t = clock()
                    self._sweep(t)
                    r = self.rows.get(rid)
                    if not r or r["device"] != device:
                        return ""
                    if r["state"] != OPEN or t >= end:
                        return r["state"]
                    self.changed.wait(min(end - t, max(0.05, r["at"] + REQUEST_SECONDS - t)))
            finally:
                self.held[device] -= 1
                if not self.held[device]:
                    del self.held[device]

    def close(self, device: str, rid) -> bool:
        """The computer no longer waits for its own request: its card leaves the phone. False when it is not open any more.
        Máy không còn chờ yêu cầu của chính nó: thẻ của nó rời điện thoại. False khi nó không còn mở."""
        with self.lock:
            r = self.rows.get(rid) if isinstance(rid, str) else None
            if not r or r["device"] != device or r["state"] != OPEN:
                return False
            r["state"], r["box"] = EXPIRED, ""
            self.changed.notify_all()
            return True

    def seal_of(self, device: str, rid) -> str:
        """The phone's signature on the answer to this computer's own shell request, as it came; "" when there is none.
        Chữ ký của điện thoại trên câu trả lời cho yêu cầu shell của chính máy này, y nguyên như đã tới; "" khi không có."""
        with self.lock:
            r = self.rows.get(rid) if isinstance(rid, str) else None
            return r["seal"] if r and r["device"] == device else ""

    def open_for(self, devices: list, now: float) -> list:
        """The open requests of these computers, oldest first, for the window: id, the computer's last 4 letters, kind, place, when.
        Các yêu cầu đang mở của các máy này, cũ nhất trước, cho khung: mã, 4 ký tự cuối của máy, loại, vị trí, lúc nào."""
        with self.lock:
            self._sweep(now)
            rows = sorted((r["at"], rid, r) for rid, r in self.rows.items() if r["device"] in devices and r["state"] == OPEN)
            return [dict({"id": rid, "computer": r["device"][-4:], "kind": r["kind"], "place": r["place"], "at": int(r["at"] * 1000)}, **({"box": r["box"]} if r["box"] else {}))
                    for _, rid, r in rows]

    def decide(self, rid, devices: list, decision, code, chat: str, now: float, verified: bool = False, seal=None) -> str:
        """The owner's answer: "ok", or why not ("gone", "code", "decision"). The away code of the request's computer must match,
        unless the chat is verified (VERIFIED); a request is answered once.
        Câu trả lời của chủ máy: "ok", hoặc vì sao không ("gone", "code", "decision"). Mã rời máy của máy có yêu cầu phải khớp, trừ
        khi chat đã được xác minh (VERIFIED); mỗi yêu cầu chỉ được trả lời một lần."""
        if decision not in (ALLOWED, DENIED):
            return "decision"
        with self.lock:
            self._sweep(now)
            r = self.rows.get(rid) if isinstance(rid, str) else None
            if not r or r["device"] not in devices or r["state"] != OPEN:
                return "gone"
            away = self.away.get(r["device"])
            given = normal_code(code)
            if not away:
                return "gone"
            if not verified and (not given or not hmac.compare_digest(away["hash"], _hash(given))):
                return "code"
            # an answer to a shell command counts only with the phone's signature; a window too old to sign one is refused here
            # câu trả lời cho lệnh shell chỉ được tính khi có chữ ký của điện thoại; khung quá cũ để ký thì bị từ chối ở đây
            if r["kind"] == SHELL:
                if not isinstance(seal, str) or not SEAL.fullmatch(seal):
                    return "seal"
                r["seal"], r["box"] = seal, ""
            r["state"], r["by"] = decision, chat
            self.changed.notify_all()
            return "ok"

    def take_fresh(self, now: float) -> list:
        """The requests opened since last asked that are still open: [(id, row)].
        Các yêu cầu mở từ lần hỏi trước và vẫn đang mở: [(mã, dòng)]."""
        with self.lock:
            self._sweep(now)
            out = [(rid, {k: v for k, v in self.rows[rid].items() if k not in ("box", "seal")}) for rid in self.fresh if rid in self.rows and self.rows[rid]["state"] == OPEN]
            self.fresh = []
            return out

    def take_told(self) -> list:
        with self.lock:
            out, self.told = self.told, []
            return out


REQUESTS = Requests()
