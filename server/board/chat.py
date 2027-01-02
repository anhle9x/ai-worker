"""What the board says back to one message from a Telegram chat. The bot process on this machine receives the message from Telegram
and hands it over on /bot/telegram; every decision is made here, not in that process: is this chat approved, what may it read, has it
asked too often. board/ask.py picks the command and writes the answer; this module pairs the chat, limits it and writes the log.
Nothing here talks to Telegram, and the words a person typed are neither stored nor logged: only the command they came to.
  Bảng trả lời gì cho một tin nhắn từ một chat Telegram. Tiến trình bot trên máy này nhận tin từ Telegram rồi đưa tới /bot/telegram;
  mọi quyết định nằm ở đây, không nằm ở tiến trình đó: chat này đã được duyệt chưa, được đọc gì, đã hỏi quá nhiều chưa.
  board/ask.py chọn lệnh và viết câu trả lời; module này ghép chat, giới hạn nó và ghi nhật ký.
  Ở đây không có gì nói chuyện với Telegram, và chữ người dùng gõ không được lưu hay ghi nhật ký: chỉ ghi lệnh mà nó ứng với."""

import re
import threading
from datetime import datetime

from board import approvals, ask, lang, phone, settings, share, tgapp, tunnel, viewopen
from board.alerts import ALERTS, quiet
from webhook_vi import ALERT_WORDS
from board.lang import speaking, tx
from board.security import ADMIN, WALL, CallLimit
from board.settings import KIND_TELEGRAM, TELEGRAM_CALLS_PER_CHAT, TELEGRAM_CALLS_WINDOW_SECONDS, TELEGRAM_STRANGER_SECONDS
from board.db import data_db
from board.stores import ACCOUNTS, AUDIT_LOG, TELEGRAM_BOT, TV, TV_PAIRING, TV_STATUS, DocumentStore, chat_key
from board.summary import SCOPE_PEOPLE
from board.provinces import PROVINCES
from board.views import INGEST_GATE, role_view

# one message with its few fields is far below this; Telegram's own limit is 4096 characters of text
# một tin nhắn cùng vài trường của nó còn cách rất xa mức này; giới hạn của chính Telegram là 4096 ký tự chữ
MAX_MESSAGE_BYTES = 32 * 1024
# how the bot process names the kind of chat a message came from; only this one is answered
# cách tiến trình bot gọi tên loại chat mà tin nhắn tới từ đó; chỉ loại này được trả lời
PRIVATE = "private"

LIMIT = CallLimit(TELEGRAM_CALLS_PER_CHAT, TELEGRAM_CALLS_WINDOW_SECONDS)

# whether the bot's messages go protected (Telegram's protect_content: no forwarding, no saving, no screenshot on a phone). An admin's
# switch on the Admin page; nothing saved means not protected, since people read the board's numbers off screenshots
# tin của bot có được bảo vệ không (protect_content của Telegram: không chuyển tiếp, không lưu, không chụp màn hình trên điện thoại).
# Công tắc của quản trị trên trang Quản trị; chưa lưu gì nghĩa là không bảo vệ, vì mọi người hay chụp số của bảng để gửi nhau
PROTECT = DocumentStore(data_db(), "telegram-protect")


def protected() -> bool:
    return PROTECT.read().get("protect") is True


def set_protected(body: dict, user: str, now: float) -> dict:
    """Saves the switch and returns the audit details. ValueError when "protect" is not true or false.
    Lưu công tắc và trả về chi tiết cho nhật ký. ValueError khi "protect" không phải true hay false."""
    on = body.get("protect") if isinstance(body, dict) else None
    if not isinstance(on, bool):
        raise ValueError(tx("Invalid settings"))
    PROTECT.mutate(lambda d: d.update(protect=on, setBy=user, setAt=int(now * 1000)))
    return {"action": "telegram-protect-on" if on else "telegram-protect-off"}


class Strangers:
    """When each chat that is not approved was last told so, in memory: it is told once in a while, then gets no answer,
    so the bot cannot be made to send message after message.
    Lần gần nhất mỗi chat chưa được duyệt được báo điều đó, giữ trong bộ nhớ: lâu lâu báo một lần, còn lại không trả lời,
    để không ai bắt bot gửi hết tin này tới tin khác được."""

    def __init__(self):
        self.lock = threading.Lock()
        # Telegram user id -> when it was last told
        # số của người dùng Telegram -> lần gần nhất được báo
        self.told = {}

    def may_tell(self, telegram_id: str, now: float) -> bool:
        with self.lock:
            if telegram_id in self.told and now - self.told[telegram_id] < TELEGRAM_STRANGER_SECONDS:
                return False
            if len(self.told) > 1000:
                self.told = {k: t for k, t in self.told.items() if now - t < TELEGRAM_STRANGER_SECONDS}
            self.told[telegram_id] = now
            return True


STRANGERS = Strangers()


def tunnel_due(now: float) -> list:
    """Tunnel changes (board/tunnel.py) told to every Telegram chat linked to an admin account, at any hour: an invite made, a
    computer joined, a computer revoked. A taken-over admin account adding its own computer is then seen at once by the other admins.
    Only the computer's name and who did it, never an address or a key. One row in the log for each message.
    Thay đổi về Tunnel (board/tunnel.py) báo tới mọi chat Telegram đã liên kết với tài khoản quản trị, bất kể giờ nào: tạo mã mời,
    một máy vào, một máy bị thu hồi. Tài khoản quản trị bị chiếm mà thêm máy của mình thì các quản trị khác thấy ngay.
    Chỉ tên máy và ai làm, không bao giờ có địa chỉ hay khoá. Mỗi tin một dòng nhật ký."""
    events = tunnel.take_told()
    if not events:
        return []
    chats = [dict(v, id=k) for k, v in TV.d.items() if v.get("kind") == KIND_TELEGRAM and v["expiresAt"] > now]
    admins = [c for c in chats if re.fullmatch(r"[0-9]{1,20}", str(c.get("telegramId", ""))) and ACCOUNTS.role_of(ACCOUNTS.find_by_telegram(c["telegramId"]) or "") == ADMIN]
    out = []
    for c in admins:
        language = c.get("notifyLang") if c.get("notifyLang") in ("en", "vi") else (lang.DEFAULT_LANG or "en")
        with speaking(language):
            for e in events:
                if e["what"] == "invite":
                    said = tx("{by} made a Tunnel invite for {name}.", name=e["name"], by=e["by"])
                elif e["what"] == "enroll":
                    said = tx("{name} joined Tunnel (invited by {by}).", name=e["name"], by=e["by"])
                elif e["what"] == "staff":
                    said = tx("{by} downloaded the Windows installer with Tunnel for {name}.", name=e["name"], by=e["by"])
                elif e["what"] == "staff-mac":
                    said = tx("{by} downloaded the Mac installer with Tunnel for {name}.", name=e["name"], by=e["by"])
                elif e["what"] == "staff-ubuntu":
                    said = tx("{by} downloaded the Ubuntu installer with Tunnel for {name}.", name=e["name"], by=e["by"])
                elif e["what"] == "leave":
                    said = tx("{name} left Tunnel: AI Worker was removed from that computer.", name=e["name"])
                else:
                    said = tx("{by} revoked {name} from Tunnel.", name=e["name"], by=e["by"])
                text = "🔐 AI Worker · " + said
                out.append({"to": int(c["telegramId"]), "text": text + " " + tx("Not you? Check Paired devices and keys on the Admin page."), "app": None})
        AUDIT_LOG.write(action="telegram-tunnel", tv=c["name"], id=c["id"], kind=KIND_TELEGRAM, events=len(events))
    return out


def share_due(now: float) -> list:
    """Each time someone lets an admin see their screen (board/share.py), every Telegram chat linked to an admin account is told at once:
    an admin account taken over that looks at a screen is then seen by the other admins. Only names, never an address.
    Mỗi lần có người cho một quản trị xem màn hình (board/share.py), mọi chat Telegram liên kết với tài khoản quản trị được báo ngay:
    tài khoản quản trị bị chiếm mà xem màn hình thì các quản trị khác thấy ngay. Chỉ có tên, không bao giờ có địa chỉ."""
    events = share.SHARES.take_told()
    if not events:
        return []
    chats = [dict(v, id=k) for k, v in TV.d.items() if v.get("kind") == KIND_TELEGRAM and v["expiresAt"] > now]
    admins = [c for c in chats if re.fullmatch(r"[0-9]{1,20}", str(c.get("telegramId", ""))) and ACCOUNTS.role_of(ACCOUNTS.find_by_telegram(c["telegramId"]) or "") == ADMIN]
    out = []
    for c in admins:
        language = c.get("notifyLang") if c.get("notifyLang") in ("en", "vi") else (lang.DEFAULT_LANG or "en")
        with speaking(language):
            for e in events:
                # the switch on the Admin page turned on or off (board/share.py, set_switch), else someone said yes to a viewer
                # công tắc trên trang Quản trị được bật hay tắt (board/share.py, set_switch), còn lại là có người đồng ý cho xem
                if e.get("what") == "switch-on":
                    said = tx("{by} turned screen sharing on.", by=e["by"])
                elif e.get("what") == "switch-off":
                    said = tx("{by} turned screen sharing off.", by=e["by"])
                else:
                    said = tx("{by} is looking at the screen of {name}.", by=e["by"], name=e["name"])
                out.append({"to": int(c["telegramId"]), "text": "👁 AI Worker · " + said + " " + tx("Not you? Check the audit log on the Admin page."), "app": None})
        AUDIT_LOG.write(action="telegram-share", tv=c["name"], id=c["id"], kind=KIND_TELEGRAM, events=len(events))
    return out


def viewer_open_words(e: dict) -> str:
    """One event of AI Worker Viewer's open window (board/viewopen.py), in the language being spoken: the computer's name, who, until
    when. Never a password, an address or a Viewer ID.
    Một sự kiện của cửa mở AI Worker Viewer (board/viewopen.py), theo ngôn ngữ đang nói: tên máy, ai, tới lúc nào. Không bao giờ có mật
    khẩu, địa chỉ hay mã Viewer."""
    what, name, by = e["what"], e["name"], e.get("by", "")
    until = datetime.fromtimestamp(e["until"], settings.LOCAL_TZ).strftime("%H:%M") if e.get("until") else ""
    if what == "on":
        return "🔓 " + tx("{name} lets admins in without asking until {until}.", name=name, until=until)
    if what == "changed":
        return "🔓 " + tx("{name} opened again with a new password, until {until}.", name=name, until=until)
    if what == "off":
        return "🔒 " + tx("{name} turned off letting admins in without asking.", name=name)
    if what == "expired":
        return "🔒 " + tx("{name}: the time to let admins in without asking is over. A session already in goes on.", name=name)
    if what == "closed":
        return "🔒 " + tx("{by} closed letting admins in without asking on {name}.", name=name, by=by)
    if what == "limit":
        if not e.get("hours"):
            return "⚙️ " + tx("{by} turned letting admins in without asking off for every computer.", by=by)
        return "⚙️ " + tx("{by} set the longest time staff may let admins in without asking: {n} hours.", by=by, n=e["hours"])
    if what == "control":
        return "🖥 " + tx("{by} took the password to control {name} without asking.", name=name, by=by)
    if what == "session":
        return "🖥 " + tx("{by} is controlling {name} without asking.", name=name, by=by)
    if what == "session-unknown":
        return "⚠️ " + tx("Someone came into {name} without asking, but no admin took its password on the board in the last 2 minutes.", name=name)
    # the window ended for another reason: its file went, the board was out of reach, the computer restarted
    # cửa đóng vì lý do khác: file mất, không tới được bảng, máy khởi động lại
    return "🔒 " + tx("{name} no longer lets admins in without asking.", name=name)


def viewer_open_due(now: float) -> list:
    """AI Worker Viewer's open window on staff computers (board/viewopen.py), told to every Telegram chat linked to an admin account at
    once, at any hour: a window opened or closed, a password handed to an admin, a session, the limit changed. An admin account taken
    over that comes into a computer is then seen by the other admins. One row in the log for each chat.
    Cửa mở của AI Worker Viewer trên máy nhân viên (board/viewopen.py), báo ngay tới mọi chat Telegram liên kết với tài khoản quản trị,
    bất kể giờ nào: cửa mở hay đóng, mật khẩu đưa cho quản trị, một phiên, mức đặt bị đổi. Tài khoản quản trị bị chiếm mà vào một máy thì
    các quản trị khác thấy ngay. Mỗi chat một dòng nhật ký."""
    events = viewopen.take_told(now)
    if not events:
        return []
    chats = [dict(v, id=k) for k, v in TV.d.items() if v.get("kind") == KIND_TELEGRAM and v["expiresAt"] > now]
    admins = [c for c in chats if re.fullmatch(r"[0-9]{1,20}", str(c.get("telegramId", ""))) and ACCOUNTS.role_of(ACCOUNTS.find_by_telegram(c["telegramId"]) or "") == ADMIN]
    out = []
    for c in admins:
        language = c.get("notifyLang") if c.get("notifyLang") in ("en", "vi") else (lang.DEFAULT_LANG or "en")
        with speaking(language):
            for e in events:
                out.append({"to": int(c["telegramId"]), "text": "AI Worker · " + viewer_open_words(e) + " " + tx("Not you? Check the audit log on the Admin page."), "app": None})
        AUDIT_LOG.write(action="telegram-viewer-open", tv=c["name"], id=c["id"], kind=KIND_TELEGRAM, events=len(events))
    return out


def _say(text: str, keyboard=None, remove_keyboard: bool = False) -> dict:
    """What the bot process should send. An empty text means: send nothing.
    Thứ tiến trình bot cần gửi. Chữ rỗng nghĩa là: không gửi gì."""
    return {"text": text, **({"keyboard": keyboard} if keyboard else {}), **({"removeKeyboard": True} if remove_keyboard else {})}


def on_call(msg, now: float) -> dict:
    """Everything the bot process sends comes through here: a message from a chat, or a word about itself ({"report", "bot"}).
    A report is answered with the list of commands Telegram should show, in both languages: the bot process holds no texts of its own.
    Mọi thứ tiến trình bot gửi đều đi qua đây: một tin nhắn từ một chat, hoặc một lời về chính nó ({"report", "bot"}).
    Lời báo được trả lời bằng danh sách lệnh mà Telegram cần hiện, bằng cả hai ngôn ngữ: tiến trình bot không giữ chữ nào của riêng nó."""
    if isinstance(msg, dict) and "report" in msg:
        TELEGRAM_BOT.report(msg.get("report"), msg.get("bot"), now)
        return {"ok": True, "commands": {language: [list(row) for row in ask.menu(language)] for language in ("en", "vi")}}
    # once a round the bot process asks which chats' menu buttons to change: the board's window for a chat an admin allowed, the plain
    # menu for one that lost it (board/tgapp.py)
    # mỗi vòng tiến trình bot hỏi cần đổi nút menu của chat nào: khung của bảng cho chat được quản trị cho phép, menu thường cho chat
    # bị bỏ quyền đó (board/tgapp.py)
    if isinstance(msg, dict) and msg.get("tick") is True:
        return {"ok": True, "menus": tgapp.MENUS.changes(now), "menuText": tgapp.MENU_TEXT, "send": alerts_due(now) + approvals_due(now) + phone_due(now) + seals_due(now) + places_due(now) + tunnel_due(now) + share_due(now) + viewer_open_due(now)}
    TELEGRAM_BOT.seen(now)
    return on_message(msg, now)


def on_message(msg, now: float) -> dict:
    """The answer to one message: {"text", "keyboard"?, "removeKeyboard"?, "leave"?}. msg is what the bot process took from Telegram's
    update: "from" (the sender's Telegram number), "chat" (the kind of chat), "username", "lang" (the language of their app) and "text".
    Câu trả lời cho một tin nhắn: {"text", "keyboard"?, "removeKeyboard"?, "leave"?}. msg là những gì tiến trình bot lấy từ tin của
    Telegram: "from" (số Telegram của người gửi), "chat" (loại chat), "username", "lang" (ngôn ngữ app của họ) và "text"."""
    if not isinstance(msg, dict):
        return _say("")
    telegram_id = msg.get("from")
    if isinstance(telegram_id, int) and not isinstance(telegram_id, bool):
        telegram_id = str(telegram_id)
    if not isinstance(telegram_id, str) or not re.fullmatch(r"[0-9]{1,20}", telegram_id):
        return _say("")
    # a group or a channel: everyone there would read the answer, and who is there changes without the board's admin knowing
    # nhóm hay kênh: ai ở đó cũng đọc được câu trả lời, và người ra vào thì quản trị của bảng không biết
    if msg.get("chat") != PRIVATE:
        return dict(_say(""), leave=True)
    username = msg.get("username")
    username = username if isinstance(username, str) and re.fullmatch(r"[A-Za-z0-9_]{1,32}", username) else ""
    asked = ask.match(msg.get("text"))
    language = ask.language_for(asked.lang, msg.get("lang"))
    with speaking(language):
        return _answer(telegram_id, username, asked.command, language, now, msg.get("text"))


def alerts_due(now: float) -> list:
    """The messages the bot process should send now to chats that turned alerts on (board/alerts.py), each with the window's address
    when the chat may open it. One row in the log for each, with how many people and never who.
    Các tin tiến trình bot cần gửi ngay tới các chat đã bật báo (board/alerts.py), mỗi tin kèm địa chỉ của khung khi chat được mở khung.
    Mỗi tin một dòng nhật ký, ghi bao nhiêu người và không bao giờ ghi là ai."""
    chats = [dict(v, id=k) for k, v in TV.d.items() if v.get("kind") == KIND_TELEGRAM and v["expiresAt"] > now and v.get("notify") is True]
    if not chats:
        return []
    out = []
    for m in ALERTS.due(chats, role_view(WALL, now), now):
        chat = m["chat"]
        AUDIT_LOG.write(action="telegram-alert", tv=chat["name"], id=chat["id"], kind=KIND_TELEGRAM, people=m["count"])
        window = settings.TELEGRAM_APP_ENABLED and chat.get("app") is True and chat.get("scope") == SCOPE_PEOPLE
        out.append({"to": m["to"], "text": m["text"], "app": settings.TELEGRAM_APP_URL if window else None})
    return out


def phone_due(now: float) -> list:
    """Messages to chats paired with their owner's computer (board/phone.py) when Claude there has waited for a permission longer than a
    minute, each with the window's button when the chat may open it. Only with the window turned on (TELEGRAM_APP=1), since pairing
    happens in the window. One row in the log for each, with how many computers and never which.
    Tin tới các chat đã ghép với máy của chủ nó (board/phone.py) khi Claude ở đó đã chờ xin quyền lâu hơn một phút, mỗi tin kèm nút mở
    khung khi chat được mở khung. Chỉ khi khung được bật (TELEGRAM_APP=1), vì việc ghép diễn ra trong khung. Mỗi tin một dòng nhật ký,
    ghi bao nhiêu máy và không bao giờ ghi là máy nào."""
    if not settings.TELEGRAM_APP_ENABLED:
        return []
    chats = [dict(v, id=k) for k, v in TV.d.items() if v.get("kind") == KIND_TELEGRAM and v["expiresAt"] > now and v.get("phoneDevices")]
    if not chats:
        return []
    out = []
    for m in phone.WAITS.due(chats, INGEST_GATE.identities, now):
        chat = m["chat"]
        AUDIT_LOG.write(action="telegram-phone-alert", tv=chat["name"], id=chat["id"], kind=KIND_TELEGRAM, computers=m["count"])
        out.append({"to": m["to"], "text": m["text"], "app": settings.TELEGRAM_APP_URL if chat.get("app") is True else None})
    return out


def kind_words(kind: str, place: str = "") -> str:
    """The words a request's kind is told by, in the language being spoken: one fixed phrase each, never what the tool was asked to do.
    Chữ dùng để báo loại của một yêu cầu, theo ngôn ngữ đang nói: mỗi loại một cụm cố định, không bao giờ có việc công cụ được nhờ làm."""
    placed = {("edit", "inside"): tx("edit a file inside the folder it works in"), ("edit", "outside"): tx("edit a file outside the folder it works in"),
              ("read", "inside"): tx("read files inside the folder it works in"), ("read", "outside"): tx("read files outside the folder it works in")}
    return placed.get((kind, place)) or {"edit": tx("edit a file"), "read": tx("read files"), "web": tx("fetch a web page"), "mcp": tx("use a connected tool"),
                                        "shell": tx("run a shell command")}.get(kind, "")


def approvals_due(now: float) -> list:
    """Approving from a phone (board/approvals.py): each new request told to the chat paired with its computer, with the window's button
    and only the kind; and the admin's switch turned on or off, told to every admin chat. The bot's message has no button that approves:
    the answer is given in the window, with the away code.
    Duyệt từ điện thoại (board/approvals.py): mỗi yêu cầu mới báo cho chat đã ghép với máy của nó, kèm nút mở khung và chỉ có loại; và
    công tắc của quản trị được bật hay tắt, báo cho mọi chat của quản trị. Tin của bot không có nút nào duyệt: câu trả lời đưa ra trong
    khung, kèm mã rời máy."""
    out = []
    chats = [dict(v, id=k) for k, v in TV.d.items() if v.get("kind") == KIND_TELEGRAM and v["expiresAt"] > now and re.fullmatch(r"[0-9]{1,20}", str(v.get("telegramId", "")))]
    events = approvals.REQUESTS.take_told()
    admins = [c for c in chats if ACCOUNTS.role_of(ACCOUNTS.find_by_telegram(c["telegramId"]) or "") == ADMIN] if events else []
    for c in admins:
        language = c.get("notifyLang") if c.get("notifyLang") in ("en", "vi") else (lang.DEFAULT_LANG or "en")
        with speaking(language):
            for e in events:
                said = tx("{by} turned approving from a phone on.", by=e["by"]) if e["what"] == "switch-on" else tx("{by} turned approving from a phone off.", by=e["by"])
                out.append({"to": int(c["telegramId"]), "text": "📱 AI Worker · " + said + " " + tx("Not you? Check the audit log on the Admin page."), "app": None})
    if not settings.TELEGRAM_APP_ENABLED:
        return out
    for _rid, r in approvals.REQUESTS.take_fresh(now):
        for c in chats:
            if r["device"] not in (c.get("phoneDevices") or []) or c.get("app") is not True:
                continue
            language = c.get("notifyLang") if c.get("notifyLang") in ("en", "vi") else (lang.DEFAULT_LANG or "en")
            with speaking(language):
                text = "🔐 AI Worker · " + tx("Claude on your computer asks to {what}.", what=kind_words(r["kind"], r["place"])) + "\n\n" + \
                    tx("Open the window to allow it once or deny it, within 2 minutes. Not you? Deny it and turn away mode off.")
            AUDIT_LOG.write(action="telegram-approve-ask", tv=c["name"], id=c["id"], kind=KIND_TELEGRAM, tool=r["kind"])
            out.append({"to": int(c["telegramId"]), "text": text, "app": settings.TELEGRAM_APP_URL})
    return out


def seals_due(now: float) -> list:
    """The morning message to each Telegram chat linked to an admin account: the fingerprint the audit chain had on the newest sealed
    day (board/daily.py), so a copy of it lives outside the server. Only the day, the number of rows and the fingerprint: no name, no money.
    Once per chat for each new sealed day, never at night. One row in the log for each.
    Tin buổi sáng tới mỗi chat Telegram đã liên kết với tài khoản quản trị: dấu vân tay của chuỗi nhật ký ở ngày niêm phong mới nhất
    (board/daily.py), để có một bản nằm ngoài máy chủ. Chỉ có ngày, số dòng và dấu vân tay: không tên, không tiền.
    Mỗi chat một lần cho mỗi ngày niêm phong mới, không bao giờ vào ban đêm. Mỗi tin một dòng nhật ký."""
    if quiet(datetime.fromtimestamp(now, settings.LOCAL_TZ)):
        return []
    chats = [dict(v, id=k) for k, v in TV.d.items() if v.get("kind") == KIND_TELEGRAM and v["expiresAt"] > now]
    admins = [c for c in chats if re.fullmatch(r"[0-9]{1,20}", str(c.get("telegramId", ""))) and ACCOUNTS.role_of(ACCOUNTS.find_by_telegram(c["telegramId"]) or "") == ADMIN]
    seal = AUDIT_LOG.latest_seal() if admins else None
    out = []
    for c in admins if seal else []:
        if c.get("sealTold", "") >= seal["day"]:
            continue
        language = c.get("notifyLang") if c.get("notifyLang") in ("en", "vi") else (lang.DEFAULT_LANG or "en")
        with speaking(language):
            text = "🔏 AI Worker · " + tx("Log up to the end of {day}: fingerprint {hash}, {n} cost rows. Keep this message to compare later.",
                                         day=seal["day"], hash=seal["hash"], n=seal["rows"])
        TV.set_seal_told(c["id"], seal["day"])
        AUDIT_LOG.write(action="telegram-seal", tv=c["name"], id=c["id"], kind=KIND_TELEGRAM, day=seal["day"])
        # the text the reader copies with one tap: the bot marks it in the message so a tap on it copies it, and falls back to a
        # button with this label when the message does not contain it (telegram_bot.py)
        # đoạn chữ người đọc chép bằng một lần bấm: bot đánh dấu nó trong tin để bấm vào là chép, và lùi về một nút mang nhãn này
        # khi tin không chứa nó (telegram_bot.py)
        with speaking(language):
            copy = {"label": tx("Copy the fingerprint"), "text": seal["hash"]}
        out.append({"to": int(c["telegramId"]), "text": text, "app": None, "copy": copy})
    return out


# when the board was last read for networks with no location: at most every PLACES_EVERY seconds, since a tick of the bot comes often
# lần cuối đọc bảng tìm mạng chưa có địa điểm: nhiều nhất mỗi PLACES_EVERY giây, vì nhịp của bot đến thường xuyên
PLACES_EVERY = 5 * 60
PLACES_CHECK = {}


def places_due(now: float) -> list:
    """A message to each Telegram chat linked to an admin account when networks with AUTO_LOCATION_PEOPLE people or more belong to no
    location yet: how many networks and people, and the office one of them just came from, never who or the IP, since the message passes
    through Telegram. Each network once per chat, never at night, off with NEW_PLACE_ALERTS=0. One row in the log for each.
    Tin tới mỗi chat Telegram đã liên kết với tài khoản quản trị khi có mạng từ AUTO_LOCATION_PEOPLE người trở lên chưa thuộc địa điểm nào:
    bao nhiêu mạng và người, và văn phòng một người trong đó vừa đi ra, không bao giờ là ai hay IP, vì tin đi qua Telegram. Mỗi mạng một
    lần cho mỗi chat, không bao giờ vào ban đêm, tắt bằng NEW_PLACE_ALERTS=0. Mỗi tin một dòng nhật ký."""
    if not settings.NEW_PLACE_ALERTS or quiet(datetime.fromtimestamp(now, settings.LOCAL_TZ)) or now - PLACES_CHECK.get("at", 0) < PLACES_EVERY:
        return []
    PLACES_CHECK["at"] = now
    chats = [dict(v, id=k) for k, v in TV.d.items() if v.get("kind") == KIND_TELEGRAM and v["expiresAt"] > now]
    admins = [c for c in chats if re.fullmatch(r"[0-9]{1,20}", str(c.get("telegramId", ""))) and ACCOUNTS.role_of(ACCOUNTS.find_by_telegram(c["telegramId"]) or "") == ADMIN]
    if not admins:
        return []
    view = role_view(ADMIN, now, every_branch=True)
    names = {b["id"]: b["name"] for b in view.get("branches") or []}
    groups = [g for g in view.get("unnamedGroups") or [] if len(g.get("people") or []) >= settings.AUTO_LOCATION_PEOPLE]
    out = []
    for c in admins:
        told = set(c.get("placesTold") or [])
        new = [g for g in groups if g["ip"] not in told]
        if not new:
            continue
        people = sum(len(g["people"]) for g in new)
        hint = names.get(new[0].get("suggest")) if len(new) == 1 else None
        province = new[0].get("province") if len(new) == 1 and not hint and isinstance(new[0].get("province"), int) else None
        language = c.get("notifyLang") if c.get("notifyLang") in ("en", "vi") else (lang.DEFAULT_LANG or "en")
        with speaking(language):
            text = "📍 AI Worker · " + (tx("A new network with {n} people belongs to no location yet.", n=people) if len(new) == 1
                                        else tx("{k} new networks with {n} people belong to no location yet.", k=len(new), n=people))
            if hint:
                text += " " + tx("Someone there just came from {name}.", name=hint)
            elif province is not None and 0 <= province < len(PROVINCES):
                text += " " + tx("A Mac there says it is in {name}.", name=PROVINCES[province][0])
            text += " " + tx("Open the Admin page, Locations, to name it.")
        TV.set_places_told(c["id"], [g["ip"] for g in new])
        AUDIT_LOG.write(action="telegram-new-place", tv=c["name"], id=c["id"], kind=KIND_TELEGRAM, networks=len(new), people=people)
        out.append({"to": int(c["telegramId"]), "text": text, "app": None})
    return out


def _alerts(chat_id: str, chat: dict, text, language: str) -> dict:
    """/alerts in a chat: on with a number of minutes, off, or how it stands. The chat sets this for itself; the admin chose what it reads.
    /alerts trong một chat: bật kèm số phút, tắt, hoặc cho biết đang thế nào. Chat tự đặt việc này; quản trị đã chọn nó được đọc gì."""
    m = re.match(r"/[A-Za-z0-9_]+(?:@[A-Za-z0-9_]+)?\s*(.*)", text.strip()[:80]) if isinstance(text, str) else None
    arg = m.group(1).strip().casefold() if m else ""
    minutes = chat.get("notifyMinutes") if chat.get("notifyMinutes") in settings.MINI_NOTIFY_MINUTES else 10
    if arg in ("off", "0") + ALERT_WORDS["off"]:
        TV.set_alerts(chat_id, False, minutes, language)
        return _say("\n".join([ask.HEADER, "", "🔕 " + tx("Alerts are off. Send /alerts 10 to get them again.")]))
    if arg in ("on",) + ALERT_WORDS["on"] or (arg.isdigit() and int(arg) in settings.MINI_NOTIFY_MINUTES):
        minutes = int(arg) if arg.isdigit() else minutes
        TV.set_alerts(chat_id, True, minutes, language)
        return _say("\n".join([ask.HEADER, "", "🔔 " + tx("Alerts are on: a message when someone has waited more than {m} min.", m=minutes),
                                tx("At most one message every 5 minutes, none from 19:00 to 07:00. Send /alerts off to stop.")]))
    state = tx("Alerts are on: a message when someone has waited more than {m} min.", m=minutes) if chat.get("notify") is True else tx("Alerts are off.")
    return _say("\n".join([ask.HEADER, "", "🔔 " + state, tx("Send /alerts 10 for a message after 10 minutes of waiting (or 5, 15, 30, 60), /alerts off to stop.")]))


def _answer(telegram_id: str, username: str, command: str, language: str, now: float, text=None) -> dict:
    key = chat_key(telegram_id)
    chat, joined = TV.find(key, now, KIND_TELEGRAM), False
    if not chat:
        # the chat cannot be told when an admin approves its code, so its next message is what finishes the pairing
        # không báo được cho chat lúc quản trị duyệt mã của nó, nên tin nhắn kế tiếp của nó là thứ hoàn tất việc ghép
        approved = TV_PAIRING.poll(key, now, chat=True)
        if isinstance(approved, dict):
            try:
                chat_id, _ = TV.create(approved, now)
            except ValueError as e:
                AUDIT_LOG.write(action="error", error=str(e)[:200], kind=KIND_TELEGRAM)
                return _say("🚫 " + tx("This chat could not be connected: the board has no room for another Telegram chat. Ask an admin of the board."))
            AUDIT_LOG.write(action="tv-joined", tv=approved["name"], id=chat_id, kind=KIND_TELEGRAM, approvedBy=approved["approvedBy"], telegramUser=approved.get("telegramUser", ""))
            chat, joined = TV.find(key, now, KIND_TELEGRAM), True
    if not chat:
        return _stranger(telegram_id, username, command, now)
    chat_id = TV.id_of(key)
    if command == ask.STOP:
        TV.revoke(chat_id)
        AUDIT_LOG.write(action="telegram-stop", tv=chat["name"], id=chat_id, kind=KIND_TELEGRAM)
        return _say("👋 " + tx("Disconnected: this chat no longer reads the board. Send /start to ask for a new code."), remove_keyboard=True)
    if not LIMIT.allow(chat_id, now):
        if not LIMIT.first_refusal(chat_id, now):
            return _say("")
        AUDIT_LOG.write(action="telegram-rate-limited", tv=chat["name"], id=chat_id)
        return _say("🚦 " + tx("This chat has asked too often. Try again in a few minutes."))
    TV.touch(key, "", now, KIND_TELEGRAM)
    TV_STATUS.mark_seen(chat_id, "", now)
    if command == ask.ALERTS and not joined:
        return _alerts(chat_id, chat, text, language)
    keyboard = ask.keyboard(language)
    if command in ask.DATA_COMMANDS and not joined:
        text = ask.answer(command, role_view(WALL, now), chat.get("scope", ""), now * 1000, language)
        # the same fields as a call of the MCP tool, so the Admin page reads both in one list
        # cùng các trường với một lần gọi công cụ MCP, để trang Quản trị đọc cả hai trong một danh sách
        AUDIT_LOG.write(action=AUDIT_LOG.ASK_CALL, tv=chat["name"], id=chat_id, tool=command, ok=True, client="Telegram")
        return _say(text, keyboard)
    help_lines = ask.answer(ask.HELP, None, "", now * 1000, language).split("\n")
    if not joined and command != ask.START:
        return _say("\n".join(help_lines), keyboard)
    # the first line stays the neutral one: it is what a phone shows on its lock screen. Then the news, a blank line, and the commands
    # dòng đầu vẫn là dòng trung tính: đó là thứ điện thoại hiện trên màn hình khoá. Sau đó là tin báo, một dòng trống, rồi các lệnh
    return _say("\n".join(help_lines[:2] + [
        "✅ " + (tx("Connected to the board as: {name}", name=chat["name"]) if joined else tx("This chat is already connected to the board.")),
        ("👤 " + tx("This chat reads each person's numbers.")) if chat.get("scope") == SCOPE_PEOPLE else ("🔒 " + tx("This chat reads team and office totals only.")),
        "🔐 " + tx("This bot never asks for a login code or a password."),
        "",
    ] + help_lines[2:]), keyboard)


def _stranger(telegram_id: str, username: str, command: str, now: float) -> dict:
    """A chat no admin has approved. It reads nothing; with /start it gets a code to read to an admin.
    Chat chưa được quản trị nào duyệt. Nó không đọc được gì; gửi /start thì nhận một mã để đọc cho quản trị."""
    if command != ask.START:
        return _say("🔌 " + tx("This chat is not connected to the board. Send /start to get a pairing code.")) if STRANGERS.may_tell(telegram_id, now) else _say("")
    pending = TV_PAIRING.request_chat(telegram_id, username, now)
    if not pending:
        return _say("🚦 " + tx("Too many chats are waiting for approval. Try again in a few minutes.")) if STRANGERS.may_tell(telegram_id, now) else _say("")
    code, seconds_left, fresh = pending
    if fresh:
        AUDIT_LOG.write(action="tv-request-code", kind=KIND_TELEGRAM, telegramUser=username, telegramId=telegram_id)
    return _say("\n".join([
        ask.HEADER,
        "",
        "🔑 " + tx("Pairing code: {code} (good for {minutes} min).", code="%s-%s" % (code[:4], code[4:]), minutes=max(1, (seconds_left + 59) // 60)),
        tx("Read this code to an admin of the board yourself. The admin enters it on the Admin page, under Paired devices and keys, and chooses what this chat may read."),
        "",
        "🔐 " + tx("Then send any message here. This bot never asks for a login code or a password."),
    ]))
