"""A person's own phone for their own computer: the bot tells a Telegram chat when Claude on the computer it is paired with has waited
for a permission longer than a minute, and the window inside Telegram shows that computer's state. Nothing new leaves the computer: the
server reads what /ingest already holds (the waiting count and its reason), never a command, a file or a project.
Pairing: /ai-worker:phone on the computer asks /phone/code with the computer's own key (awd1.) and shows a code; the person types it in
the window, whose session says which chat it is. The code is long, used once and lives 10 minutes, in memory only. A chat holds at most
PAIRED_MAX computers, kept in its own row (board/stores.py), so revoking the chat on the Admin page ends the pairing too.
  Điện thoại của chính một người cho máy của chính họ: bot báo cho một chat Telegram khi Claude trên máy đã ghép với nó chờ xin quyền
  lâu hơn một phút, và khung bên trong Telegram hiện trạng thái máy đó. Không có gì mới rời khỏi máy: máy chủ đọc những gì /ingest đã có
  (số đang chờ và lý do), không bao giờ có lệnh, file hay dự án.
  Ghép: /ai-worker:phone trên máy xin /phone/code bằng khoá riêng của máy (awd1.) và hiện một mã; người đó gõ mã vào khung, phiên của
  khung cho biết đó là chat nào. Mã dài, dùng một lần, sống 10 phút, chỉ trong bộ nhớ. Một chat giữ tối đa PAIRED_MAX máy, nằm trong
  dòng của chính nó (board/stores.py), nên thu hồi chat ở trang Quản trị là bỏ luôn việc ghép."""

import re
import secrets
import threading

from board import lang
from board.devices import DEVICES, from_connector, is_fresh
from board.lang import speaking, tx
from board.security import CallLimit

# a pairing code: 12 letters and digits a person cannot mix up (no 0/O, 1/I/L, U), shown as three groups of four: about 60 bits
# mã ghép: 12 chữ và số không nhầm được với nhau (không có 0/O, 1/I/L, U), hiện thành ba nhóm bốn ký tự: khoảng 60 bit
CODE_ALPHABET = "ABCDEFGHJKMNPQRSTVWXYZ23456789"
CODE_LENGTH = 12
CODE_SECONDS = 600
CODES_MAX = 500
PAIRED_MAX = 3
# /phone/code per computer; codes typed in the window per chat, right or wrong
# /phone/code theo máy; mã gõ trong khung theo chat, đúng hay sai đều đếm
CODE_LIMIT = CallLimit(5, 600)
CLAIM_LIMIT = CallLimit(5, 600)
# a wait for a permission is told once it is this old; a chat gets at most one message in GAP_SECONDS and PER_HOUR in an hour
# lần chờ xin quyền được báo khi đã lâu chừng này; một chat nhận tối đa một tin trong GAP_SECONDS và PER_HOUR tin trong một giờ
TELL_AFTER_SECONDS = 60
GAP_SECONDS = 60
PER_HOUR = 20
# a wait longer than this is a session left open, not a person away for a moment: it is not told
# lần chờ dài hơn mức này là phiên bị bỏ mở, không phải người vắng một lúc: không báo
STALE_SECONDS = 4 * 3600

# what a computer is doing, as the window shows it
# máy đang làm gì, theo cách khung hiện
PERMISSION, WAITING, WORKING, IDLE, OFFLINE = "permission", "waiting", "working", "idle", "offline"


def normal_code(text) -> str:
    """The code as kept: capitals, no spaces or dashes; "" when it cannot be one.
    Mã theo dạng được giữ: chữ hoa, không khoảng trắng hay gạch; "" khi không thể là một mã."""
    if not isinstance(text, str) or len(text) > 40:
        return ""
    code = re.sub(r"[\s-]", "", text).upper()
    return code if len(code) == CODE_LENGTH and all(c in CODE_ALPHABET for c in code) else ""


def shown(code: str) -> str:
    return "-".join(code[i:i + 4] for i in range(0, len(code), 4))


class Codes:
    """Pairing codes in memory: one live code per computer, a new one replaces it; a restart of the server ends them all.
    Mã ghép trong bộ nhớ: mỗi máy một mã còn sống, mã mới thay mã cũ; khởi động lại máy chủ là hết tất cả."""

    def __init__(self):
        self.lock = threading.Lock()
        # code -> {"device", "at"}
        # mã -> {"device", "at"}
        self.rows = {}

    def issue(self, device: str, now: float) -> str:
        code = "".join(secrets.choice(CODE_ALPHABET) for _ in range(CODE_LENGTH))
        with self.lock:
            self.rows = {c: r for c, r in self.rows.items() if now - r["at"] < CODE_SECONDS and r["device"] != device}
            if len(self.rows) >= CODES_MAX:
                return ""
            self.rows[code] = {"device": device, "at": now}
        return code

    def claim(self, text, now: float) -> str:
        """The computer of a live code, which is then gone; "" for a wrong, used or old code.
        Máy của một mã còn sống, mã đó mất ngay sau; "" cho mã sai, đã dùng hay đã cũ."""
        code = normal_code(text)
        with self.lock:
            r = self.rows.pop(code, None) if code else None
        return r["device"] if r and now - r["at"] < CODE_SECONDS else ""


CODES = Codes()


def device_state(m, now: float) -> str:
    """What one computer's newest report says, in one word. The connector for other tools does not say why it waits: its wait counts as waiting.
    Báo cáo mới nhất của một máy nói gì, gói trong một chữ. Bộ nối cho công cụ khác không nói vì sao nó chờ: lần chờ của nó tính là đang chờ."""
    if not isinstance(m, dict) or not isinstance(m.get("updatedAt"), (int, float)) or not is_fresh(m, now):
        return OFFLINE
    if (m.get("waiting") or 0) > 0:
        reasons = m.get("waitingFor") if isinstance(m.get("waitingFor"), dict) else {}
        return PERMISSION if not from_connector(m) and (reasons.get("permission") or 0) > 0 else WAITING
    if (m.get("working") or 0) > 0:
        return WORKING
    return IDLE


def device_waits(m, now: float) -> set:
    """Every kind of wait one computer's newest report holds, not only the most pressing: a question left open in one session and a
    permission asked in another are two waits, each with its own beginning.
    Mọi loại chờ trong báo cáo mới nhất của một máy, không chỉ loại gấp nhất: một câu hỏi bỏ ngỏ ở phiên này và một lần xin quyền ở phiên
    khác là hai lần chờ, mỗi lần có lúc bắt đầu riêng."""
    state = device_state(m, now)
    if state == WAITING:
        return {WAITING}
    if state != PERMISSION:
        return set()
    return {PERMISSION, WAITING} if (m.get("waiting") or 0) > m["waitingFor"]["permission"] else {PERMISSION}


def waits_of(device: str, identities: dict, now: float) -> set:
    """The kinds of wait of a paired computer and what is watched with it.
    Các loại chờ của một máy đã ghép và những gì được theo dõi cùng nó."""
    kinds = set()
    for one in watched(device, identities):
        with DEVICES.lock:
            kinds |= device_waits(DEVICES.get(one), now)
    return kinds


def watched(device: str, identities: dict) -> list:
    """The computers a chat paired with this computer hears about: the computer itself, and the connector of the same person (Codex,
    Cursor, Gemini CLI), which has no command to show a code.
    Các máy mà chat đã ghép với máy này được nghe báo: chính máy đó, và bộ nối của cùng người (Codex, Cursor, Gemini CLI), thứ không có
    lệnh để hiện mã."""
    who = identities.get(device)
    out = [device]
    if not who or not any(who):
        return out
    with DEVICES.lock:
        for other, ident in identities.items():
            if other != device and ident == who:
                m = DEVICES.get(other)
                if m and from_connector(m):
                    out.append(other)
    return out


def states(devices: list, identities: dict, now: float) -> list:
    """[{"id", "state", "since"}] of a chat's computers, for the window: "id" is the last 4 letters of the computer's id, enough to tell
    two apart; "since" is when the wait in "state" began (server time, ms), 0 when not waiting.
    [{"id", "state", "since"}] các máy của một chat, cho khung: "id" là 4 ký tự cuối của mã máy, đủ để phân biệt hai máy;
    "since" là lúc bắt đầu lần chờ ghi ở "state" (giờ máy chủ, ms), 0 khi không chờ."""
    out = []
    for device in devices[:PAIRED_MAX]:
        best = OFFLINE
        for one in watched(device, identities):
            with DEVICES.lock:
                state = device_state(DEVICES.get(one), now)
            if ORDER.index(state) < ORDER.index(best):
                best = state
        out.append({"id": device[-4:], "state": best, "since": int(WAITS.since(device, best, now) * 1000) if best in (PERMISSION, WAITING) else 0})
    return out


# the most pressing first
# gấp nhất trước
ORDER = (PERMISSION, WAITING, WORKING, IDLE, OFFLINE)


class Waits:
    """When each paired computer began each kind of wait, as the server saw it, and which waits a chat was told of. A permission is timed
    apart from a question left open in another session. In memory: after a restart a wait still going is timed from then, and may be
    told once more.
    Mỗi máy đã ghép bắt đầu từng loại chờ từ lúc nào, theo máy chủ thấy, và chat đã được báo những lần chờ nào. Lần xin quyền được tính
    giờ riêng với câu hỏi bỏ ngỏ ở phiên khác. Trong bộ nhớ: sau khi khởi động lại,
    lần chờ còn đang diễn ra được tính giờ từ lúc đó, và có thể được báo thêm một lần."""

    def __init__(self):
        self.lock = threading.Lock()
        # (device, PERMISSION or WAITING) -> when that wait began; gone when it is over
        # (máy, PERMISSION hoặc WAITING) -> lúc bắt đầu lần chờ đó; không còn khi nó đã xong
        self.began = {}
        # Telegram user's number -> {"told": set of (device, state, began), "sent": [times]}
        # số người dùng Telegram -> {"told": tập (máy, trạng thái, lúc bắt đầu), "sent": [các thời điểm]}
        self.chats = {}

    def note(self, device: str, kinds: set, now: float) -> None:
        with self.lock:
            for kind in (PERMISSION, WAITING):
                if kind in kinds:
                    self.began.setdefault((device, kind), now)
                else:
                    self.began.pop((device, kind), None)

    def since(self, device: str, state: str, now: float) -> float:
        with self.lock:
            return self.began.get((device, state), now)

    def due(self, chats: list, identities: dict, now: float) -> list:
        """[{"to", "text", "chat", "count"}] to send now. chats: the live Telegram chats that paired at least one computer.
        [{"to", "text", "chat", "count"}] cần gửi ngay. chats: các chat Telegram còn hạn đã ghép ít nhất một máy."""
        out = []
        for chat in chats:
            tg = str(chat.get("telegramId", ""))
            if not re.fullmatch(r"[0-9]{1,20}", tg):
                continue
            over = []
            for device in [d for d in chat.get("phoneDevices") or [] if isinstance(d, str)][:PAIRED_MAX]:
                rows = [s for s in states([device], identities, now)]
                state = rows[0]["state"] if rows else OFFLINE
                self.note(device, waits_of(device, identities, now), now)
                if state not in (PERMISSION, WAITING):
                    continue
                began = self.since(device, state, now)
                if TELL_AFTER_SECONDS <= now - began <= STALE_SECONDS:
                    over.append((device, began, state))
            with self.lock:
                mine = self.chats.setdefault(tg, {"told": set(), "sent": []})
                live = {(d, s, b) for d, b, s in over}
                mine["told"] = {(d, s, b) for d, s, b in mine["told"] if self.began.get((d, s)) == b}
                new = [w for w in over if (w[0], w[2], w[1]) not in mine["told"]]
                if not new:
                    continue
                mine["sent"] = [t for t in mine["sent"] if now - t < 3600]
                if mine["sent"] and now - mine["sent"][-1] < GAP_SECONDS:
                    continue
                mine["told"] |= live
                if len(mine["sent"]) >= PER_HOUR:
                    continue
                mine["sent"].append(now)
            language = chat.get("notifyLang") if chat.get("notifyLang") in ("en", "vi") else (lang.DEFAULT_LANG or "en")
            out.append({"to": int(tg), "text": message(new, now, language), "chat": chat, "count": len(new)})
        return out

    def forget(self, telegram_id: str) -> None:
        with self.lock:
            self.chats.pop(telegram_id, None)


WAITS = Waits()


def message(new: list, now: float, language: str) -> str:
    """The text for one chat. Its first line names no computer and no person, since a phone shows it on its lock screen.
    Chữ gửi cho một chat. Dòng đầu không nêu máy hay người nào, vì điện thoại hiện dòng đó trên màn hình khoá."""
    minutes = max(1, int((now - min(b for _, b, _ in new)) // 60))
    with speaking(language):
        if any(s == PERMISSION for _, _, s in new):
            first = tx("Claude on your computer has waited {m} min for your permission.", m=minutes)
        else:
            first = tx("Your computer has waited {m} min for you.", m=minutes)
        return "\n".join(["⏳ AI Worker · " + first, "", tx("Answer it on the computer. Unpair it in the window's Settings.")])
