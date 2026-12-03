"""What an admin asks of the plugin on the staff computers, set on the Admin page, and how long a silent computer stays on the board.
  Điều quản trị yêu cầu với plugin trên máy nhân viên, đặt trên trang Quản trị, và một máy im lặng nằm trên bảng bao lâu.

The lowest version and the automatic update go down to the computers in the answer to their sends (pluginPolicy); a plugin
below the lowest version keeps a band above the prompt with only an Update button, and still sends its numbers as before. The
automatic update installs a signed version only, a day after it was signed, and never reopens the app by itself (hooks/update.ts).
  Bản thấp nhất và việc tự cập nhật đi xuống máy trong câu trả lời cho các lần gửi (pluginPolicy); plugin thấp hơn bản thấp nhất
  giữ một dải nhắc trên ô nhập chỉ có nút Cập nhật, và vẫn gửi số liệu như trước. Việc tự cập nhật chỉ cài bản có chữ ký, sau một
  ngày kể từ lúc ký, và không bao giờ tự mở lại app (hooks/update.ts).
"""
import re

from board.db import data_db
from board.lang import tx
from board.stores import DocumentStore

POLICY = DocumentStore(data_db(), "plugin-policy")
# the same shape the plugin accepts (hooks/update.ts, policyIn)
# cùng dạng mà plugin chấp nhận (hooks/update.ts, policyIn)
VERSION_RE = re.compile(r"[0-9][0-9A-Za-z.+-]{0,19}")
# a computer silent this many days leaves the board until it sends again; 0 keeps it (its rows still go after KEEP_DAYS)
# máy im lặng ngần này ngày thì rời bảng cho tới khi gửi lại; 0 là giữ nó (các dòng của nó vẫn bị xoá sau KEEP_DAYS)
DEFAULT_HIDE_DAYS = 7
MAX_HIDE_DAYS = 29


def current() -> dict:
    """The policy in force: {"minVersion", "autoUpdate", "hideAfterDays"}, with the defaults where nothing was set.
    Chính sách đang có hiệu lực: {"minVersion", "autoUpdate", "hideAfterDays"}, lấy mặc định ở chỗ chưa đặt."""
    d = POLICY.read()
    days = d.get("hideAfterDays")
    return {
        "minVersion": d["minVersion"] if isinstance(d.get("minVersion"), str) and VERSION_RE.fullmatch(d["minVersion"]) else "",
        "autoUpdate": d.get("autoUpdate") is True,
        "hideAfterDays": days if isinstance(days, int) and not isinstance(days, bool) and 0 <= days <= MAX_HIDE_DAYS else DEFAULT_HIDE_DAYS,
    }


def clean(body: dict) -> dict:
    """The policy an admin sent, cleaned; ValueError for a wrong field.
    Chính sách quản trị gửi, đã làm sạch; ValueError khi một trường sai."""
    version = body.get("minVersion")
    version = (version if isinstance(version, str) else "").strip().lstrip("vV")
    if version and not VERSION_RE.fullmatch(version):
        raise ValueError(tx("The version must look like 0.63.1"))
    days = body.get("hideAfterDays")
    if isinstance(days, str) and days.strip().isdigit():
        days = int(days.strip())
    if not isinstance(days, int) or isinstance(days, bool) or not 0 <= days <= MAX_HIDE_DAYS:
        raise ValueError(tx("The number of days must be from 0 to {n}", n=MAX_HIDE_DAYS))
    return {"minVersion": version, "autoUpdate": body.get("autoUpdate") is True, "hideAfterDays": days}


def set_policy(body: dict, user: str, now: float) -> dict:
    """Saves the policy and returns the audit details: what it was and what it is now.
    Lưu chính sách và trả về chi tiết cho nhật ký: trước đây là gì và bây giờ là gì."""
    new = clean(body)
    old = current()

    def edit(d):
        d.clear()
        d.update(new, setBy=user, setAt=int(now * 1000))
    POLICY.mutate(edit)
    return {"action": "plugin-policy", "fromMinVersion": old["minVersion"], "toMinVersion": new["minVersion"], "fromAutoUpdate": old["autoUpdate"],
            "toAutoUpdate": new["autoUpdate"], "fromHideAfterDays": old["hideAfterDays"], "toHideAfterDays": new["hideAfterDays"]}


def for_admin() -> dict:
    """The policy for the Admin page, with who set it and when.
    Chính sách cho trang Quản trị, kèm ai đặt và lúc nào."""
    d = POLICY.read()
    return dict(current(), **{k: d[k] for k in ("setBy", "setAt") if k in d})


def for_computer() -> dict:
    """The field the answer to a computer's send carries, once an admin saved a policy; until then nothing, so the answer stays as it was.
    A plugin before 0.66.0 does not read it.
    Trường mà câu trả lời cho lần gửi của một máy mang theo, từ khi quản trị lưu một chính sách; trước đó không có gì, để câu trả lời giữ
    như cũ. Plugin trước 0.66.0 không đọc nó."""
    if not POLICY.read():
        return {}
    p = current()
    return {"pluginPolicy": {"minVersion": p["minVersion"], "autoUpdate": p["autoUpdate"]}}


def hide_after_seconds() -> float:
    """How long a computer may be silent before it leaves the board; 0 when it never does.
    Một máy được im lặng bao lâu trước khi rời bảng; 0 khi không bao giờ."""
    return current()["hideAfterDays"] * 86400.0
