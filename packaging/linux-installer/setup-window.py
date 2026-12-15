#!/usr/bin/env python3
# "Install AI Worker" on Ubuntu: the same window as the Mac app (packaging/macos-installer/main.swift), in place of a Terminal.
# "Install AI Worker" trên Ubuntu: cùng cửa sổ với app Mac (packaging/macos-installer/main.swift), thay cho Terminal.
# It asks the questions here (language, AI Lead, account and display name, helpers), then runs install-steps.sh next to it and turns its
# @@ lines into the Installation and Done screens, exactly as the Mac app does (docs/SETUP-WINDOW.md). Text: setup-strings.vi.json,
# shared with the Mac and Windows windows.
# Cửa sổ hỏi ở đây (ngôn ngữ, AI Lead, tài khoản và tên hiển thị, trợ lý), rồi chạy install-steps.sh cạnh nó và biến các dòng @@ thành
# màn Cài đặt và Xong, đúng như app Mac (docs/SETUP-WINDOW.vi.md). Chữ: setup-strings.vi.json, dùng chung với cửa sổ Mac và Windows.
# It needs only what Ubuntu 22.04 and 24.04 desktops have: Python 3 and GTK 3 (python3-gi, gir1.2-gtk-3.0); the .deb depends on them.
# Chỉ cần những gì Ubuntu 22.04 và 24.04 bản desktop có sẵn: Python 3 và GTK 3 (python3-gi, gir1.2-gtk-3.0); gói .deb ghi cần chúng.
# The logic (pages, @@ lines, labels, the answers given to install-steps.sh) needs no GTK, so the tests run it without a screen.
# Phần logic (trang, dòng @@, nhãn, câu trả lời đưa cho install-steps.sh) không cần GTK, nên bài kiểm chạy được khi không có màn hình.
import json
import os
import re
import signal
import subprocess
import sys
import threading

HERE = os.path.dirname(os.path.abspath(__file__))


def first_language(env=None):
    """AI_WORKER_LANG wins (en or vi), else the system's language, else English: the same rule as lang.sh.
    AI_WORKER_LANG thắng (en hoặc vi), không có thì theo ngôn ngữ của hệ thống, không nữa thì tiếng Anh: cùng quy tắc với lang.sh."""
    env = os.environ if env is None else env
    for key in ("AI_WORKER_LANG", "LC_ALL", "LC_MESSAGES", "LANG"):
        value = env.get(key, "")
        if value:
            return "vi" if value.startswith("vi") else "en"
    return "en"


def load_vietnamese(folder=HERE):
    """The Vietnamese text keyed by the English text: setup-strings.vi.json in the setup folder, else the one in packaging/ of the repo.
    Chữ tiếng Việt theo khoá là chữ tiếng Anh: setup-strings.vi.json trong thư mục setup, không có thì file trong packaging/ của repo."""
    for path in (os.path.join(folder, "setup-strings.vi.json"), os.path.join(folder, "..", "setup-strings.vi.json")):
        try:
            with open(path, encoding="utf-8") as f:
                return json.load(f)
        except (OSError, ValueError):
            continue
    return {}


VIETNAMESE = load_vietnamese()
LANGUAGE = [first_language()]


def tx(text, **params):
    """The text in the language chosen now, with {name} filled in.
    Chữ theo ngôn ngữ đang chọn, điền sẵn các chỗ {tên}."""
    out = VIETNAMESE.get(text, text) if LANGUAGE[0] == "vi" else text
    for k, v in params.items():
        out = out.replace("{%s}" % k, v)
    return out


LEADS = {"claude": ("Claude Code", "Claude"), "codex": ("Codex", "ChatGPT"), "cursor": ("Cursor", "Cursor")}


def lead_name(lead):
    return LEADS[lead][0]


def lead_service(lead):
    """The account the Lead signs in with.
    Tài khoản mà Lead dùng để đăng nhập."""
    return LEADS[lead][1]


def helper_name(key):
    return {"codex": tx("ChatGPT (Codex)"), "claude": "Claude Code", "gemma": tx("Gemma (runs on this computer)")}.get(key, tx("Gemini (Antigravity)"))


def helper_detail(key):
    return {
        "codex": tx("Reviews code and finds bugs. You sign in to ChatGPT at the last step."),
        "claude": tx("Writes and fixes long code, challenges plans."),
        "gemma": tx("Handles sensitive data, which never leaves this computer. About 17 GB, downloaded in the background."),
    }.get(key, tx("Web research, with your own Google account."))


class Model:
    """What the window knows: what probe found, the answers, and how the install goes. The same fields as Installer in main.swift.
    Những gì cửa sổ biết: probe tìm thấy gì, các câu trả lời, và việc cài đang ra sao. Cùng các trường với Installer trong main.swift."""

    def __init__(self):
        self.page = "welcome"
        self.probed = False
        self.found = {}
        self.lead = "claude"
        self.name = ""
        self.help = {"codex": True, "claude": True, "gemma": True, "gemini": False}
        # probe said gemma=weak: this computer cannot run Gemma, so it is unticked and greyed out
        # probe báo gemma=weak: máy này không chạy nổi Gemma, nên nó bị bỏ tích và làm mờ
        self.gemma_weak = False
        # a tool being installed from the AI Lead screen: its log, and which one did not install
        # công cụ đang được cài từ màn AI Lead: nhật ký của nó, và công cụ nào chưa cài được
        self.busy = False
        self.side_log = ""
        self.side_failed = ""
        self.claude_opened = False
        # the install
        # việc cài
        self.installing = False
        self.steps = []
        self.log = ""
        self.notes = []
        self.manual = []
        self.outcome = None
        # install-deps.sh found no Google Chrome (@@chrome): the Done screen offers the download page
        # install-deps.sh không thấy Google Chrome (@@chrome): màn Xong đưa trang tải
        self.chrome_missing = False
        self.codex_command = ""
        # Gemini to sign in to, and the location app: read like the Mac and Windows windows, though no step on Ubuntu sends them yet
        # Gemini cần đăng nhập, và app định vị: đọc như cửa sổ Mac và Windows, dù chưa bước nào trên Ubuntu gửi chúng
        self.gemini_command = ""
        self.locate_path = ""
        self.codex_sign_in = "idle"
        self.office_page = ""
        self.open_page = True
        self.skills = 0
        self.board_names = ""
        self.show_log = False

    # ---- what probe found ----
    # ---- những gì probe tìm thấy ----
    def take_probe(self, lines):
        """The key=value lines of 'install-steps.sh probe'. The first time it also fills in the name and the Claude helper tick.
        Các dòng khoá=giá trị của 'install-steps.sh probe'. Lần đầu nó điền luôn tên và ô tích trợ lý Claude."""
        found = {}
        for line in lines:
            if "=" in line:
                k, v = line.split("=", 1)
                found[k] = v
        first = not self.probed
        self.found = found
        if first:
            # the full name of the computer's account, never the computer's name; the person can change it
            # tên đầy đủ của tài khoản máy, không bao giờ là tên máy tính; người dùng sửa được
            self.name = found.get("fullname") or found.get("login", "")
            self.help["claude"] = self.claude_here
        self.gemma_weak = found.get("gemma") == "weak"
        if self.gemma_weak:
            self.help["gemma"] = False
        self.probed = True

    def flag(self, key):
        return self.found.get(key) == "1"

    @property
    def claude_here(self):
        return bool(self.found.get("claude")) or self.flag("app")

    @property
    def claude_signed_in(self):
        return bool(self.found.get("account"))

    @property
    def has_app(self):
        return self.flag("app")

    @property
    def board(self):
        return self.flag("board")

    @property
    def dev_tools(self):
        return self.found.get("devtools") != "0"

    @property
    def skip_helpers(self):
        return self.flag("skiphelpers")

    @property
    def lead_here(self):
        """Whether the chosen Lead is on this computer: without it, the install cannot go on.
        Lead đã chọn có trên máy chưa: chưa có thì chưa cài tiếp được."""
        if self.lead == "claude":
            return self.claude_here
        if self.lead == "codex":
            return bool(self.found.get("codex"))
        return self.flag("cursor")

    @property
    def lead_account(self):
        """The email of the Lead's account, empty when the Lead is not signed in.
        Email tài khoản của Lead, rỗng khi Lead chưa đăng nhập."""
        if self.lead == "claude":
            return self.found.get("account", "")
        if self.lead == "codex":
            return self.found.get("codexaccount", "") if self.flag("codexin") else ""
        return self.found.get("cursoraccount", "")

    @property
    def pages(self):
        out = ["welcome", "lead"]
        if self.flag("askname") and not self.flag("hasname"):
            out.append("account")
        if not self.skip_helpers:
            out.append("helpers")
        out += ["install", "done"]
        return out

    @property
    def helpers(self):
        """The helpers offered for this Lead: never the Lead itself.
        Các trợ lý cho Lead này: không bao giờ có chính Lead."""
        return {"claude": ["codex", "gemma", "gemini"], "codex": ["claude", "gemma", "gemini"],
                "cursor": ["claude", "codex", "gemma", "gemini"]}[self.lead]

    @property
    def chosen_helpers(self):
        names = [helper_name(h) for h in self.helpers if self.help.get(h)]
        return ", ".join(names) if names else tx("none chosen")

    @property
    def others(self):
        """Claude Code, Codex and Cursor on this computer that are not the Lead: shown on the board (the rule of install-steps.sh).
        Claude Code, Codex và Cursor có trên máy mà không phải Lead: hiện lên bảng (quy tắc của install-steps.sh)."""
        if not self.board:
            return ""
        out = []
        if self.lead != "claude" and self.found.get("claude"):
            out.append("Claude Code")
        if self.lead != "codex" and self.found.get("codex"):
            out.append("Codex")
        if self.lead != "cursor" and self.flag("cursor"):
            out.append("Cursor")
        return ", ".join(out)

    @property
    def name_ok(self):
        return bool(self.name.strip())

    @property
    def name_needs_look(self):
        """The display name needs a second look: empty, the login name, or a single word.
        Tên hiển thị cần xem lại: trống, là tên đăng nhập, hoặc chỉ một chữ."""
        n = self.name.strip()
        return not n or n == self.found.get("login") or " " not in n

    def can_continue(self):
        if self.page == "lead":
            return self.probed and not self.busy and self.lead_here
        if self.page == "account":
            return self.name_ok
        if self.page == "install":
            return not self.installing
        return not self.busy

    def next_page(self):
        pages = self.pages
        i = pages.index(self.page) if self.page in pages else 0
        if i + 1 < len(pages):
            self.page = pages[i + 1]

    def back_page(self):
        pages = self.pages
        i = pages.index(self.page) if self.page in pages else 0
        if i > 0:
            self.page = pages[i - 1]

    def next_is_install(self):
        pages = self.pages
        i = pages.index(self.page) if self.page in pages else 0
        return i + 1 < len(pages) and pages[i + 1] == "install"

    # ---- the install ----
    # ---- việc cài ----
    def install_env(self):
        """The answers, as install-steps.sh reads them.
        Các câu trả lời, theo cách install-steps.sh đọc."""
        yn = lambda b: "y" if b else "n"  # noqa: E731
        return {"AI_WORKER_LANG": LANGUAGE[0], "AI_WORKER_LEAD": self.lead, "AI_WORKER_NAME": self.name.strip(),
                "AI_WORKER_CODEX": "n" if self.lead == "codex" else yn(self.help.get("codex")),
                "AI_WORKER_GEMMA": yn(self.help.get("gemma")), "AI_WORKER_GEMINI": yn(self.help.get("gemini")),
                "AI_WORKER_DEVTOOLS": yn(self.dev_tools)}

    def start_install(self):
        self.installing = True
        self.log = ""
        self.steps = []
        self.notes = []
        self.manual = []
        self.outcome = None
        self.chrome_missing = False
        self.codex_command = ""
        self.gemini_command = ""
        self.office_page = ""
        self.locate_path = ""
        self.skills = 0
        self.board_names = ""

    def take(self, line):
        """One line from install-steps.sh: an @@ line changes the screen (returns True), anything else goes to the log (False).
        The rules are in docs/SETUP-WINDOW.md, the same as StepLines.swift on the Mac and Read-StepLine on Windows.
        Một dòng từ install-steps.sh: dòng @@ đổi màn hình (trả về True), dòng khác vào nhật ký (False).
        Quy tắc ghi trong docs/SETUP-WINDOW.vi.md, giống StepLines.swift trên Mac và Read-StepLine trên Windows."""
        line = line.replace("\0", "").replace("\ufeff", "").rstrip("\r")
        if not line.startswith("@@"):
            self.log += line + "\n"
            return False
        key, _, value = line[2:].partition(" ")
        value = value.strip()
        if key == "steps":
            self.steps = [[s, "waiting"] for s in value.split()]
        elif key == "step":
            for s in self.steps:
                if s[1] == "running":
                    s[1] = "done"
            found = [s for s in self.steps if s[0] == value]
            if found:
                found[0][1] = "running"
            else:
                # a step the list did not announce: it goes before the steps still waiting, so the order stays the real one
                # bước danh sách chưa báo trước: đặt trước các bước còn chờ, để thứ tự đúng như khi chạy
                at = next((i for i, s in enumerate(self.steps) if s[1] == "waiting"), len(self.steps))
                self.steps.insert(at, [value, "running"])
        elif key == "manual":
            if value:
                self.manual.append(value)
        elif key == "note":
            if value:
                self.notes.append(value)
        elif key == "codex-login":
            self.codex_command = value
        elif key == "gemini-login":
            self.gemini_command = value
        elif key == "page":
            self.office_page = value
        elif key == "locate":
            self.locate_path = value
        elif key == "skills":
            self.skills = int(value) if re.fullmatch(r"[0-9]+", value) else 0
        elif key == "board":
            self.board_names = value
        elif key == "chrome":
            self.chrome_missing = True
        elif key == "done":
            self.close(value)
        else:
            self.log += line + "\n"
            return False
        return True

    def close(self, how):
        """The install has ended: the first ending counts. The step running is done (failed when it failed); the steps that never ran
        leave the list, unless it failed.
        Phần cài đã xong: lần kết thúc đầu tiên mới tính. Bước đang chạy là xong (lỗi nếu cài lỗi); các bước không chạy tới bị bỏ khỏi
        danh sách, trừ khi cài lỗi."""
        if self.outcome is not None:
            return
        self.outcome = how if how in ("ok", "manual") else "failed"
        for s in self.steps:
            if s[1] == "running":
                s[1] = "failed" if self.outcome == "failed" else "done"
        if self.outcome != "failed":
            self.steps = [s for s in self.steps if s[1] != "waiting"]

    def end_install(self, status):
        """install-steps.sh has stopped. Without an @@done line the install did not succeed, whatever its exit code.
        install-steps.sh đã dừng. Không có dòng @@done thì việc cài chưa thành, dù mã thoát là gì."""
        for s in self.steps:
            if s[1] == "running":
                s[1] = "done" if status == 0 else "waiting"
        if self.outcome is None:
            self.outcome = "failed"
        self.installing = False
        self.show_log = self.outcome == "failed"

    def label(self, step):
        """What a step is called on the Installation screen; None for the quick ones that are not shown (name, copy, network).
        Tên một bước trên màn Cài đặt; None với các bước nhanh không hiện (tên, chép, mạng)."""
        return {
            "lead": lambda: tx("AI Worker for {lead}", lead=lead_name(self.lead)),
            "skills": lambda: tx("Skills"),
            "helpers": lambda: tx("Helper assistants: {names}", names=self.chosen_helpers),
            "board": lambda: tx("Show {tools} on the team board", tools=self.others),
            "node": lambda: tx("Node.js (for the coding tools)"),
            "playwright": lambda: tx("MCP Playwright (web testing)"),
            "chromedevtools": lambda: tx("MCP Chrome DevTools (console, network)"),
            "menubar": lambda: tx("Menu bar app (Share my screen)"),
            "viewer": lambda: tx("Remote support (asks for the admin password)"),
            "tunnel": lambda: tx("Tunnel and remote support (asks for the admin password)"),
        }.get(step, lambda: None)()

    def shown_steps(self):
        return [s for s in self.steps if self.label(s[0]) is not None]


def run_steps(command, env, on_line, on_done, later, folder=HERE):
    """Runs install-steps.sh with one command in its own process group; each line (both streams) and the exit code come back through
    later(), which puts them on the window's thread. Returns the process.
    Chạy install-steps.sh với một lệnh trong nhóm tiến trình riêng; mỗi dòng (cả hai luồng) và mã thoát quay về qua later(), hàm đưa
    chúng về luồng của cửa sổ. Trả về tiến trình."""
    full = dict(os.environ)
    full["AI_WORKER_LANG"] = LANGUAGE[0]
    full.update(env)
    try:
        p = subprocess.Popen(["/bin/bash", os.path.join(folder, "install-steps.sh"), command], cwd=folder, env=full,
                             stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
    except OSError as e:
        later(on_line, str(e))
        later(on_done, 127)
        return None

    def read():
        for raw in p.stdout:
            later(on_line, raw.decode("utf-8", "replace").rstrip("\r\n"))
        later(on_done, p.wait())

    threading.Thread(target=read, daemon=True).start()
    return p


# where snapd puts the menu entries of snap apps, such as Ubuntu's own Firefox
# nơi snapd đặt mục menu của các app snap, như Firefox có sẵn của Ubuntu
SNAP_APPS = "/var/lib/snapd/desktop"


def browser_env(env=None):
    """The environment with snap apps' menu entries in XDG_DATA_DIRS. Opened by the .deb right after `sudo apt install`, the window
    lacks that variable, and xdg-open then finds no browser and shows a link in the text editor.
    Môi trường có mục menu của app snap trong XDG_DATA_DIRS. Khi gói .deb mở cửa sổ ngay sau `sudo apt install`, cửa sổ thiếu biến
    đó, và xdg-open khi ấy không tìm ra trình duyệt nên mở đường dẫn bằng trình soạn văn bản."""
    env = dict(os.environ if env is None else env)
    dirs = env.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    if os.path.isdir(SNAP_APPS) and SNAP_APPS not in dirs.split(":"):
        dirs += ":" + SNAP_APPS
    env["XDG_DATA_DIRS"] = dirs
    return env


def served_page(page):
    """The page's http://127.0.0.1 address from serve.py next to it, or "" when there is none: Ubuntu's snap Firefox may not read
    the hidden folder the page is in (the same as /me, hooks/register.tsx, and the tray icon).
    Địa chỉ http://127.0.0.1 của trang do serve.py nằm cạnh nó trả, hoặc "" khi không có: Firefox bản snap của Ubuntu không được
    đọc thư mục ẩn chứa trang (giống /me, hooks/register.tsx, và biểu tượng khay)."""
    if not page:
        return ""
    serve = os.path.join(os.path.dirname(page), "serve.py")
    if not os.path.isfile(serve):
        return ""
    try:
        out = subprocess.run([sys.executable, serve], capture_output=True, text=True, timeout=15).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""
    return out if re.match(r"^http://127\.0\.0\.1:\d{1,5}/[A-Za-z0-9_-]{16,64}/index\.html$", out) else ""


def run_quiet(args):
    """Starts a program on its own (a sign-in, a browser), with no input and no output.
    Chạy riêng một chương trình (đăng nhập, trình duyệt), không đầu vào, không đầu ra."""
    try:
        return subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True,
                                env=browser_env())
    except OSError:
        return None


# The look of the Mac app: a dark left column with a large faint G, cards with a coloured border when chosen, small rounded tags,
# an orange box for what is missing. Colours of the right side come from the theme, so it follows light and dark like the Mac.
# Giao diện của app Mac: cột trái tối có chữ G lớn mờ, thẻ có viền màu khi được chọn, nhãn bo tròn nhỏ, hộp cam cho thứ còn thiếu.
# Màu nửa phải lấy theo chủ đề, nên theo sáng và tối như trên Mac.
# GTK 3 rounds only the two top corners of a window; the bottom two are rounded here too, with the dark column's own corner, like the Mac.
# GTK 3 chỉ bo hai góc trên của cửa sổ; ở đây bo cả hai góc dưới, cùng góc riêng của cột tối, như trên Mac.
CSS = b"""
decoration { border-radius: 8px; }
window.csd.background { border-radius: 0 0 8px 8px; }
.aiw-side { border-radius: 0 0 0 8px; background-image: linear-gradient(to bottom, rgb(46,46,51), rgb(22,22,28)); }
.aiw-side layout { background: transparent; }
.aiw-g { color: rgba(255,255,255,0.07); font-size: 330px; font-weight: 900; }
.aiw-brand { color: white; font-size: 20px; font-weight: bold; }
.aiw-step { color: rgba(255,255,255,0.45); }
.aiw-step.past { color: rgba(255,255,255,0.75); }
.aiw-step.now { color: white; font-weight: bold; }
.aiw-dot { color: rgba(255,255,255,0.2); font-size: 9px; }
.aiw-dot.past { color: rgba(255,255,255,0.55); }
.aiw-dot.now { color: @theme_selected_bg_color; }
.aiw-title { font-size: 17px; font-weight: bold; }
.aiw-muted { opacity: 0.65; }
.aiw-small { font-size: 11px; }
.aiw-card { border: 1px solid alpha(currentColor, 0.25); border-radius: 8px; padding: 10px; background: transparent; box-shadow: none; }
.aiw-card.chosen { border-color: @theme_selected_bg_color; background-color: alpha(@theme_selected_bg_color, 0.07); }
.aiw-card image { color: alpha(currentColor, 0.6); }
.aiw-card.chosen image { color: @theme_selected_bg_color; }
.aiw-tag { font-size: 11px; border-radius: 9px; padding: 0 7px; }
.aiw-tag.green { color: rgb(22,101,52); background-color: rgba(34,197,94,0.15); }
.aiw-tag.orange { color: rgb(154,52,18); background-color: rgba(249,115,22,0.15); }
.aiw-tag.grey { background-color: alpha(currentColor, 0.1); }
.aiw-note { border: 1px solid rgba(249,115,22,0.4); border-radius: 8px; padding: 12px; background-color: rgba(249,115,22,0.12); }
.aiw-box { border-radius: 8px; padding: 10px; background-color: alpha(currentColor, 0.08); }
.aiw-ok { color: rgb(34,160,80); }
.aiw-warn { color: rgb(234,120,20); }
.aiw-bad { color: rgb(220,38,38); }
.aiw-log { font-family: monospace; font-size: 11px; }
.aiw-name-warn { border-color: rgb(234,120,20); }
.aiw-lang button:checked { background-image: none; background-color: @theme_selected_bg_color; color: @theme_selected_fg_color; }
"""


def main():
    import gi
    # Gdk too: Ubuntu 24.04 has GTK 4 as well, and Gdk alone would load its 4.0
    # cả Gdk: Ubuntu 24.04 có cả GTK 4, và nạp riêng Gdk thì nó lấy bản 4.0
    gi.require_version("Gdk", "3.0")
    gi.require_version("Gtk", "3.0")
    from gi.repository import Gdk, GLib, Gtk

    # the dock and the window list show the menu entry's icon and name: the window says it belongs to ai-worker-setup.desktop
    # thanh dock và danh sách cửa sổ hiện biểu tượng và tên của mục menu: cửa sổ báo nó thuộc về ai-worker-setup.desktop
    GLib.set_prgname("ai-worker-setup")
    m = Model()
    state = {"proc": None, "pending": False}
    provider = Gtk.CssProvider()
    provider.load_from_data(CSS)
    Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

    # Lines from install-steps.sh and redraws run at the default priority, above the frame clock: a spinner turning on the screen
    # keeps the frame clock busy, and at idle priority they would never get their turn
    # Dòng từ install-steps.sh và việc vẽ lại chạy ở mức ưu tiên mặc định, cao hơn đồng hồ khung hình: vòng quay trên màn hình giữ
    # đồng hồ khung hình bận liên tục, và ở mức idle chúng sẽ không bao giờ tới lượt
    def later(fn, *args):
        GLib.idle_add(lambda: (fn(*args), False)[1], priority=GLib.PRIORITY_DEFAULT)

    def version():
        try:
            with open(os.path.join(HERE, "ai-worker", ".claude-plugin", "plugin.json"), encoding="utf-8") as f:
                return json.load(f).get("version", "")
        except (OSError, ValueError):
            return ""

    # ---- small pieces ----
    # ---- các mảnh nhỏ ----
    def label(text, *classes, wrap=True, select=False, xalign=0.0):
        lb = Gtk.Label(label=text, xalign=xalign)
        lb.set_line_wrap(wrap)
        lb.set_max_width_chars(70)
        lb.set_selectable(select)
        for c in classes:
            lb.get_style_context().add_class(c)
        return lb

    def tag(text, color="grey"):
        t = label(text, "aiw-tag", color, wrap=False)
        t.set_valign(Gtk.Align.CENTER)
        return t

    def icon(name, cls=None, size=Gtk.IconSize.MENU):
        im = Gtk.Image.new_from_icon_name(name, size)
        if cls:
            im.get_style_context().add_class(cls)
        im.set_valign(Gtk.Align.START)
        return im

    def spinner():
        s = Gtk.Spinner()
        s.start()
        return s

    def button(text, action, primary=False):
        b = Gtk.Button(label=text)
        b.connect("clicked", lambda *_: action())
        if primary:
            b.get_style_context().add_class("suggested-action")
        return b

    def hbox(*children, spacing=8):
        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=spacing)
        for c in children:
            box.pack_start(c, False, False, 0)
        return box

    def choice(selected, title, detail, action, radio=True, tags=()):
        """One choice drawn as a card: a radio button or a tick box, the name with its tags, one line under it.
        Một lựa chọn vẽ thành thẻ: nút tròn hoặc ô tích, tên kèm nhãn, một dòng bên dưới."""
        b = Gtk.Button()
        b.set_relief(Gtk.ReliefStyle.NONE)
        b.get_style_context().add_class("aiw-card")
        if selected:
            b.get_style_context().add_class("chosen")
        name = ("radio-checked-symbolic" if selected else "radio-symbolic") if radio else \
            ("checkbox-checked-symbolic" if selected else "checkbox-symbolic")
        head = hbox(label(title, wrap=False), *tags, spacing=6)
        head.get_children()[0].set_markup("<b>%s</b>" % GLib.markup_escape_text(title))
        text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        text.pack_start(head, False, False, 0)
        text.pack_start(label(detail, "aiw-muted"), False, False, 0)
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        row.pack_start(icon(name), False, False, 0)
        row.pack_start(text, True, True, 0)
        b.add(row)
        b.connect("clicked", lambda *_: action())
        return b

    def note(text, *buttons):
        """An orange box with what is missing and the buttons that fix it.
        Hộp cam nói thứ còn thiếu và các nút để xử lý."""
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        box.get_style_context().add_class("aiw-note")
        box.pack_start(label(text), False, False, 0)
        if buttons:
            box.pack_start(hbox(*buttons), False, False, 0)
        return box

    def row(mark, text):
        """One line of the Installation and Done screens: a tick, a spinner, an empty circle or a warning, then the text.
        Một dòng của màn Cài đặt và Xong: dấu tích, vòng quay, vòng trống hoặc dấu cảnh báo, rồi tới chữ."""
        first = {"done": lambda: icon("emblem-ok-symbolic", "aiw-ok"), "running": spinner,
                 "waiting": lambda: icon("radio-symbolic", "aiw-muted"), "warn": lambda: icon("dialog-warning-symbolic", "aiw-warn"),
                 "failed": lambda: icon("dialog-error-symbolic", "aiw-bad")}[mark]()
        first.set_size_request(18, -1)
        return hbox(first, label(text, "aiw-muted" if mark == "waiting" else "aiw-plain"))

    def log_view(text):
        view = Gtk.TextView()
        view.set_editable(False)
        view.set_cursor_visible(False)
        # Break lines between words: a break inside a word gets a hyphen from Pango, and a link such as www.g-oogle.com reads wrong
        # Ngắt dòng giữa các từ: ngắt giữa một từ thì Pango chèn dấu gạch, và một đường dẫn như www.g-oogle.com đọc sai
        view.set_wrap_mode(Gtk.WrapMode.WORD)
        view.get_style_context().add_class("aiw-log")
        view.get_buffer().set_text(text)
        scroll = Gtk.ScrolledWindow()
        scroll.set_size_request(-1, 120)
        scroll.set_shadow_type(Gtk.ShadowType.IN)
        scroll.add(view)
        state["log"] = view

        def to_end(*_):
            adj = scroll.get_vadjustment()
            adj.set_value(adj.get_upper())
        view.connect("size-allocate", to_end)
        return scroll

    def details(text):
        """"Details" with the log under it: the whole line opens it.
        "Chi tiết" kèm nhật ký bên dưới: bấm cả dòng là mở."""
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        b = Gtk.Button()
        b.set_relief(Gtk.ReliefStyle.NONE)
        b.add(hbox(icon("pan-down-symbolic" if m.show_log else "pan-end-symbolic"), label(tx("Details"), wrap=False), spacing=4))
        b.set_halign(Gtk.Align.START)

        def flip():
            m.show_log = not m.show_log
            refresh()
        b.connect("clicked", lambda *_: flip())
        box.pack_start(b, False, False, 0)
        if m.show_log:
            box.pack_start(log_view(text), False, False, 0)
        return box

    def title(text):
        return label(text, "aiw-title")

    # ---- actions ----
    # ---- hành động ----
    def probe(quiet=False):
        if not quiet:
            m.busy = True
            refresh()
        lines = []

        def done(_status):
            before = dict(m.found)
            m.take_probe(lines)
            if not quiet:
                m.busy = False
            # a quiet look that found nothing new draws nothing: drawing again under the pointer would eat a click
            # một lần xem lặng lẽ không thấy gì mới thì không vẽ lại: vẽ lại ngay dưới con trỏ sẽ nuốt mất một cú bấm
            if not quiet or m.found != before:
                refresh()
        run_steps("probe", {}, lines.append, done, later)

    def install_tool(command):
        m.busy = True
        m.side_log = ""
        m.side_failed = ""
        refresh()

        def line(text):
            m.side_log += text + "\n"
            if state.get("log") is not None and m.page == "lead":
                state["log"].get_buffer().set_text(m.side_log)

        def done(status):
            m.busy = False
            if status != 0:
                m.side_failed = command
            probe()
        run_steps(command, {}, line, done, later)

    def open_claude():
        # only the claude command on Ubuntu: it signs in through the browser
        # trên Ubuntu chỉ có lệnh claude: nó đăng nhập qua trình duyệt
        m.claude_opened = True
        if m.found.get("claude"):
            run_quiet([m.found["claude"], "auth", "login", "--claudeai"])
        refresh()

    def go_next():
        m.next_page()
        if m.page == "install":
            install()
        refresh()

    def go_back():
        m.back_page()
        refresh()

    def install():
        m.start_install()

        def line(text):
            if m.take(text):
                redraw_rows()
            elif state.get("log") is not None and m.page == "install":
                buf = state["log"].get_buffer()
                buf.insert(buf.get_end_iter(), text + "\n")

        def done(status):
            m.end_install(status)
            state["proc"] = None
            refresh()
        state["proc"] = run_steps("install", m.install_env(), line, done, later)

    def codex_login():
        if not m.codex_command:
            return
        m.codex_sign_in = "waiting"
        refresh()
        p = run_quiet([m.codex_command, "login"])
        if p is None:
            m.codex_sign_in = "failed"
            refresh()
            return

        def wait():
            status = p.wait()
            later(lambda: (setattr(m, "codex_sign_in", "ok" if status == 0 else "failed"), refresh()))
        threading.Thread(target=wait, daemon=True).start()

    def finish():
        """Closing from the last screen: the My sessions page opens now, when its box is ticked.
        Đóng từ màn hình cuối: trang Phiên của tôi mở lúc này, khi ô của nó được tích."""
        if m.page == "done" and m.outcome == "ok" and m.open_page and m.office_page:
            run_quiet(["xdg-open", served_page(m.office_page) or m.office_page])

    def quit_now():
        p = state.get("proc")
        if p is not None and p.poll() is None:
            try:
                os.killpg(p.pid, signal.SIGTERM)
            except OSError:
                pass
        Gtk.main_quit()

    # ---- the screens ----
    # ---- các màn hình ----
    def welcome(box):
        top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        top.pack_start(title(tx("Install AI Worker")), True, True, 0)
        switch = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
        switch.get_style_context().add_class("linked")
        # the chosen language in the accent colour, as on the Mac: Ubuntu's theme marks it only a shade darker
        # ngôn ngữ đang chọn tô màu nhấn, như trên Mac: giao diện Ubuntu chỉ tô đậm hơn một chút
        switch.get_style_context().add_class("aiw-lang")
        first = None
        for code, text in (("en", "English"), ("vi", "Tiếng Việt")):  # i18n-allow
            rb = Gtk.RadioButton.new_with_label_from_widget(first, text)
            first = first or rb
            rb.set_mode(False)
            rb.set_active(LANGUAGE[0] == code)
            rb.connect("toggled", lambda w, c=code: w.get_active() and set_language(c))
            switch.pack_start(rb, False, False, 0)
        switch.set_valign(Gtk.Align.START)
        top.pack_end(switch, False, False, 0)
        box.pack_start(top, False, False, 0)
        box.pack_start(label(tx("AI Worker helps the whole team use AI with less mess: see who is doing what and what it costs, hand side jobs to other AI assistants, and keep AI from leaking passwords or secret keys.")), False, False, 0)
        box.pack_start(label(tx("It takes about 5 minutes. You only confirm a few things; the installer does the rest.")), False, False, 0)
        if m.board:
            box.pack_start(label(tx("Only numbers (sessions, tokens, cost) go to the team board. No chat content, no file names."), "aiw-muted"), False, False, 0)
        box.pack_end(label(tx("Version {v}", v=version()), "aiw-muted", "aiw-small"), False, False, 0)

    def set_language(code):
        if LANGUAGE[0] != code:
            LANGUAGE[0] = code
            window.set_title(tx("Install AI Worker"))
            refresh()

    def claude_tag():
        if m.claude_signed_in:
            return tag(tx("signed in"), "green")
        return tag(tx("not signed in"), "orange") if m.claude_here else tag(tx("not installed"))

    def installed_tag(here):
        return tag(tx("installed"), "green") if here else tag(tx("not installed"))

    def pick_lead(lead):
        m.lead = lead
        m.side_failed = ""
        refresh()

    def lead_page(box):
        box.pack_start(title(tx("Choose the AI Lead")), False, False, 0)
        box.pack_start(label(tx("The AI Lead is where you chat and give work. It hands side jobs to the helper assistants you choose at the next step. The installer has already looked for these tools on this computer."), "aiw-muted"), False, False, 0)
        if not m.probed:
            box.pack_start(hbox(spinner(), label(tx("Looking for AI tools on this computer…"))), False, False, 0)
            return
        box.pack_start(choice(m.lead == "claude", "Claude Code", tx("An AI coding assistant, uses your Claude account."),
                              lambda: pick_lead("claude"), tags=(tag(tx("Recommended"), "green"), claude_tag())), False, False, 0)
        box.pack_start(choice(m.lead == "codex", "Codex", tx("Uses your ChatGPT account."), lambda: pick_lead("codex"),
                              tags=(installed_tag(bool(m.found.get("codex"))),)), False, False, 0)
        box.pack_start(choice(m.lead == "cursor", "Cursor", tx("A code editor with AI, uses your Cursor account."), lambda: pick_lead("cursor"),
                              tags=(installed_tag(m.flag("cursor")),)), False, False, 0)
        missing = lead_missing()
        if missing is not None:
            box.pack_start(missing, False, False, 0)
        if m.side_log and (m.busy or m.side_failed):
            box.pack_start(log_view(m.side_log), False, False, 0)

    def lead_missing():
        """What the chosen Lead still needs, with the buttons that do it.
        Lead đã chọn còn thiếu gì, kèm các nút để làm."""
        if m.lead == "claude":
            if not m.claude_here:
                busy = hbox(spinner(), label(tx("Installing Claude Code…")))
                return note(tx("Claude Code is not on this computer. The installer uses Anthropic's official installer."),
                            busy if m.busy else button(tx("Install Claude Code"), lambda: install_tool("claude-code")))
            if not m.claude_signed_in:
                parts = [button(tx("Sign in to Claude"), open_claude), button(tx("Later"), go_next)]
                if m.claude_opened:
                    parts += [spinner(), label(tx("Waiting for you to sign in…"), "aiw-muted", wrap=False)]
                return note(tx("Claude Code is on this computer but not signed in. Sign in in the browser; the installer notices by itself."), *parts)
        elif m.lead == "codex" and not m.found.get("codex"):
            busy = hbox(spinner(), label(tx("Installing Codex…")))
            return note(tx("Codex is not on this computer. The installer uses OpenAI's official installer."),
                        busy if m.busy else button(tx("Install Codex"), lambda: install_tool("codex")))
        elif m.lead == "cursor" and not m.flag("cursor"):
            return note(tx("Cursor is not on this computer. Download it from cursor.com and install it, then come back: the installer notices it."),
                        button(tx("Cursor download page"), lambda: run_quiet(["xdg-open", "https://cursor.com/download"])),
                        button(tx("Look again"), probe))
        return None

    def account_page(box):
        service = lead_service(m.lead)
        box.set_spacing(14)
        box.pack_start(title(tx("Account")), False, False, 0)
        box.pack_start(label(tx("Your {service} account on this computer, and the name shown on the team board.", service=service), "aiw-muted"), False, False, 0)
        text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        text.pack_start(label(tx("{service} account", service=service), "aiw-muted", "aiw-small"), False, False, 0)
        if m.lead_account:
            mark = icon("emblem-ok-symbolic", "aiw-ok")
            who = label(m.lead_account)
            who.set_markup("<b>%s</b>" % GLib.markup_escape_text(m.lead_account))
        else:
            mark = icon("dialog-warning-symbolic", "aiw-warn")
            who = label(tx("Picked up by itself when you sign in to {service}; nothing to type.", service=service))
        text.pack_start(who, False, False, 0)
        acc = hbox(mark, text, spacing=10)
        acc.get_style_context().add_class("aiw-box")
        acc.set_size_request(380, -1)
        acc.set_halign(Gtk.Align.START)
        box.pack_start(acc, False, False, 0)
        field = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        field.pack_start(label(tx("Display name"), "aiw-muted", "aiw-small"), False, False, 0)
        entry = Gtk.Entry()
        entry.set_text(m.name)
        entry.set_size_request(380, -1)
        entry.set_halign(Gtk.Align.START)
        warn = label(tx("Check this name: write your full name, as your team knows you."), "aiw-warn", "aiw-small")

        def changed(*_):
            m.name = entry.get_text()
            warn.set_visible(m.name_needs_look)
            ctx = entry.get_style_context()
            (ctx.add_class if m.name_needs_look else ctx.remove_class)("aiw-name-warn")
            draw_buttons()
        entry.connect("changed", changed)
        entry.connect("activate", lambda *_: m.name_ok and go_next())
        field.pack_start(entry, False, False, 0)
        field.pack_start(warn, False, False, 0)
        box.pack_start(field, False, False, 0)
        GLib.idle_add(lambda: (changed(), entry.grab_focus(), False)[2], priority=GLib.PRIORITY_DEFAULT)

    def flip_helper(key):
        if key == "gemma" and m.gemma_weak:
            return
        m.help[key] = not m.help.get(key)
        refresh()

    def helpers_page(box):
        lead = lead_name(m.lead)
        box.pack_start(title(tx("Helpers for Lead {lead}", lead=lead)), False, False, 0)
        box.pack_start(label(tx("{lead} is the Lead: it keeps the main work and hands side jobs to the helpers you tick.", lead=lead), "aiw-muted"), False, False, 0)
        for h in m.helpers:
            tags = ()
            if h == "claude":
                tags = (tag(tx("ready"), "green") if m.claude_signed_in else tag(tx("needs sign-in"), "orange"),)
            if h == "gemma" and m.gemma_weak:
                # greyed out and not clickable, with what the computer lacks, as on the Mac
                # làm mờ và không bấm được, kèm thứ máy còn thiếu, như trên Mac
                card = choice(False, helper_name(h), tx("Needs at least 32 GB RAM, an NVIDIA graphics card and 25 GB free disk space; this computer falls short."),
                              lambda: None, radio=False, tags=(tag(tx("not for this computer")),))
                card.set_sensitive(False)
                box.pack_start(card, False, False, 0)
                continue
            box.pack_start(choice(bool(m.help.get(h)), helper_name(h), helper_detail(h), lambda k=h: flip_helper(k), radio=False, tags=tags), False, False, 0)
        if m.lead != "claude":
            box.pack_start(label(tx("Handing jobs from {lead} to these helpers comes in a later version; the installer sets them up now.", lead=lead), "aiw-muted", "aiw-small"), False, False, 0)

    def install_page(box):
        top = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        install_rows(top)
        state["install_top"] = top
        box.pack_start(top, False, False, 0)
        box.pack_start(details(m.log), False, False, 0)

    def redraw_rows():
        """A new step redraws only the rows, so the Details line under them keeps a click that lands at that moment.
        Một bước mới chỉ vẽ lại các dòng, để dòng Chi tiết bên dưới không mất cú bấm rơi đúng lúc đó."""
        top = state.get("install_top")
        if top is None or m.page != "install":
            refresh()
            return
        for c in top.get_children():
            top.remove(c)
        install_rows(top)
        top.show_all()

    def install_rows(box):
        box.pack_start(title(tx("Installing") if m.installing else tx("Installed")), False, False, 0)
        shown = m.shown_steps()
        bar = Gtk.ProgressBar()
        bar.set_fraction(len([s for s in shown if s[1] == "done"]) / max(len(shown), 1))
        box.pack_start(bar, False, False, 0)
        for s in shown:
            box.pack_start(row(s[1], m.label(s[0])), False, False, 0)
        if any(s[0] == "node" for s in m.steps):
            box.pack_start(label(tx("The coding tools run last: on a slow network everything above is done first."), "aiw-muted", "aiw-small"), False, False, 0)

    def done_page(box):
        lead = lead_name(m.lead)
        if m.outcome == "manual":
            box.pack_start(title(tx("One more step in the Claude app")), False, False, 0)
            box.pack_start(label(tx("This computer has the Claude app but the 'claude' command was not found. Open the Claude app > Code tab (start a new session if needed), then paste these commands into the chat box one at a time, pressing Enter after each:")), False, False, 0)
            for i, cmd in enumerate(m.manual):
                copy = button(tx("Copy"), lambda c=cmd: Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD).set_text(c, -1))
                line = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
                line.pack_start(label("%d." % (i + 1), wrap=False), False, False, 0)
                line.pack_start(label(cmd, "aiw-log", select=True), True, True, 0)
                line.pack_end(copy, False, False, 0)
                box.pack_start(line, False, False, 0)
            box.pack_start(label(tx("Then type /reload-plugins, then /me."), "aiw-muted"), False, False, 0)
        elif m.outcome == "ok":
            box.pack_start(title(tx("Done")), False, False, 0)
            box.pack_start(row("done", tx("AI Worker for {lead}", lead=lead)), False, False, 0)
            if not m.skip_helpers:
                box.pack_start(row("done", tx("Helper assistants: {names}", names=m.chosen_helpers)), False, False, 0)
            if m.dev_tools and any(s[0] == "node" for s in m.steps):
                box.pack_start(row("done", tx("Coding tools: Node.js, MCP Playwright, MCP Chrome DevTools")), False, False, 0)
            if m.board_names:
                box.pack_start(row("done", tx("{tools} now show on the team board (session counts only)", tools=m.board_names)), False, False, 0)
                if "Codex" in m.board_names or "Cursor" in m.board_names:
                    stop = label(tx("To stop it: bash ~/.local/share/ai-worker/connector/install.sh --uninstall"), "aiw-muted", "aiw-small", select=True)
                    stop.set_margin_start(26)
                    box.pack_start(stop, False, False, 0)
            if m.skills > 0:
                skill = tx("Skills installed, such as /make-skill (make a skill from your SOP), /qa-test (web testing), /draw-flow (diagrams). Type / in {lead} to see them all.", lead=lead) \
                    if m.lead == "claude" else tx("Skills installed, such as /qa-test (web testing), /draw-flow (diagrams). Type / in {lead} to see them all.", lead=lead)
                box.pack_start(row("done", skill), False, False, 0)
            if m.lead == "cursor" and not m.found.get("cursoraccount"):
                box.pack_start(row("warn", tx("Sign in to Cursor when you open it the first time")), False, False, 0)
            if not m.claude_signed_in and (m.lead == "claude" or m.help.get("claude")):
                box.pack_start(row("warn", tx("Sign in to Claude when you have a moment; AI Worker picks it up by itself")), False, False, 0)
            if m.lead == "claude":
                last = tx("Open Claude Code and type /me to see your sessions. If it is already open, type /reload-plugins first.")
            elif m.board:
                last = tx("Open {lead} as usual; your sessions show on the team board by themselves.", lead=lead)
            else:
                last = tx("Open {lead} as usual.", lead=lead)
            end = label(last)
            end.set_margin_top(6)
            box.pack_start(end, False, False, 0)
        else:
            head = hbox(icon("dialog-error-symbolic", "aiw-bad", Gtk.IconSize.LARGE_TOOLBAR), label(tx("The install did not succeed"), "aiw-title", "aiw-bad"))
            box.pack_start(head, False, False, 0)
            box.pack_start(label(tx("Take a screenshot of this window, with the details open, and send it to your admin.")), False, False, 0)
        for n in m.notes:
            box.pack_start(row("warn", n), False, False, 0)
        if m.chrome_missing and m.outcome != "failed":
            box.pack_start(note(tx("Google Chrome is not on this computer: the web testing skill needs it."),
                                button(tx("Download Chrome"), lambda: run_quiet(["xdg-open", "https://www.google.com/chrome/"]))), False, False, 0)
        if m.codex_command:
            box.pack_start(chatgpt(), False, False, 0)
        box.pack_start(details(m.log), False, False, 0)

    def chatgpt():
        if m.codex_sign_in == "ok":
            return row("done", tx("ChatGPT is signed in."))
        if m.codex_sign_in == "waiting":
            text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
            text.pack_start(label(tx("Waiting for you to sign in in the browser…")), False, False, 0)
            text.pack_start(label(tx("The browser has opened OpenAI's sign-in page. Sign in to ChatGPT there, then come back here."), "aiw-muted", "aiw-small"), False, False, 0)
            return hbox(spinner(), text)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        b = button(tx("Sign in to ChatGPT"), codex_login)
        b.set_halign(Gtk.Align.START)
        box.pack_start(b, False, False, 0)
        if m.codex_sign_in == "failed":
            box.pack_start(label(tx("Sign-in not finished. You can try again, or later: open Terminal and type codex login."), "aiw-muted", "aiw-small"), False, False, 0)
        return box

    # ---- the window: the left column, the page, the bar of buttons ----
    # ---- cửa sổ: cột trái, trang, thanh nút ----
    window = Gtk.Window(title=tx("Install AI Worker"))
    window.set_default_size(760, 560)
    window.set_size_request(760, 560)
    window.set_resizable(False)
    window.set_position(Gtk.WindowPosition.CENTER)
    for path in (os.path.join(HERE, "..", "icon.png"), os.path.join(HERE, "ai-worker-icon.png")):
        if os.path.isfile(path):
            try:
                window.set_icon_from_file(path)
            except GLib.Error:
                pass
            break
    outer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL)
    window.add(outer)

    # the left column: a dark gradient, a large faint G running off the left edge (a Gtk.Layout clips it), the name, the pages
    # cột trái: nền tối chuyển màu, chữ G lớn mờ tràn ra mép trái (Gtk.Layout cắt phần thừa), tên app, các trang
    side = Gtk.EventBox()
    side.get_style_context().add_class("aiw-side")
    side.set_size_request(190, -1)
    overlay = Gtk.Overlay()
    side.add(overlay)
    back = Gtk.Layout()
    back.set_size_request(190, 560)
    big = label("G", "aiw-g", wrap=False)
    back.put(big, -95, 20)
    overlay.add(back)
    column = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
    column.set_margin_start(22)
    column.set_margin_top(26)
    overlay.add_overlay(column)
    overlay.set_overlay_pass_through(column, True)
    outer.pack_start(side, False, False, 0)
    outer.pack_start(Gtk.Separator(orientation=Gtk.Orientation.VERTICAL), False, False, 0)

    right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
    outer.pack_start(right, True, True, 0)
    scroll = Gtk.ScrolledWindow()
    scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
    right.pack_start(scroll, True, True, 0)
    right.pack_start(Gtk.Separator(orientation=Gtk.Orientation.HORIZONTAL), False, False, 0)
    bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    for side_margin in (bar.set_margin_start, bar.set_margin_end, bar.set_margin_top, bar.set_margin_bottom):
        side_margin(14)
    right.pack_start(bar, False, False, 0)

    def page_title(p):
        return {"welcome": tx("Introduction"), "lead": tx("AI Lead"), "account": tx("Account"), "helpers": tx("Helper assistants"),
                "install": tx("Installation"), "done": tx("Done")}[p]

    def draw_side():
        for c in column.get_children():
            column.remove(c)
        brand = label("AI Worker", "aiw-brand", wrap=False)
        brand.set_margin_bottom(26)
        column.pack_start(brand, False, False, 0)
        pages = m.pages
        now = pages.index(m.page) if m.page in pages else 0
        for i, p in enumerate(pages):
            when = "now" if i == now else "past" if i < now else "later"
            dot = label("●", "aiw-dot", when, wrap=False)
            column.pack_start(hbox(dot, label(page_title(p), "aiw-step", when, wrap=False)), False, False, 0)
        column.show_all()

    def draw_buttons():
        for c in bar.get_children():
            bar.remove(c)
        ok = m.can_continue()
        if m.page == "done":
            if m.outcome == "ok" and m.office_page:
                tick = Gtk.CheckButton(label=tx("Open My sessions when closing"))
                tick.set_active(m.open_page)
                tick.connect("toggled", lambda w: setattr(m, "open_page", w.get_active()))
                bar.pack_start(tick, False, False, 0)
            close = button(tx("Close"), lambda: (finish(), Gtk.main_quit()), primary=True)
            bar.pack_end(close, False, False, 0)
        elif m.page == "install":
            b = button(tx("Continue"), lambda: (setattr(m, "page", "done"), refresh()), primary=True)
            b.set_sensitive(ok)
            bar.pack_end(b, False, False, 0)
        else:
            text = tx("Start") if m.page == "welcome" else tx("Install") if m.next_is_install() else tx("Continue")
            b = button(text, go_next, primary=True)
            b.set_sensitive(ok)
            bar.pack_end(b, False, False, 0)
            if m.page != "welcome":
                back_button = button(tx("Go Back"), go_back)
                back_button.set_sensitive(not m.busy)
                bar.pack_end(back_button, False, False, 0)
        bar.show_all()

    def draw_page():
        state["log"] = None
        state["install_top"] = None
        old = scroll.get_child()
        if old is not None:
            scroll.remove(old)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        for set_margin in (box.set_margin_start, box.set_margin_end, box.set_margin_top, box.set_margin_bottom):
            set_margin(24)
        {"welcome": welcome, "lead": lead_page, "account": account_page, "helpers": helpers_page,
         "install": install_page, "done": done_page}[m.page](box)
        scroll.add(box)
        scroll.show_all()

    def refresh():
        """Draws the column, the page and the buttons again from the model; several calls in a row draw once.
        Vẽ lại cột, trang và các nút từ mô hình; gọi nhiều lần liền chỉ vẽ một lần."""
        if state["pending"]:
            return
        state["pending"] = True

        def now():
            state["pending"] = False
            draw_side()
            draw_page()
            draw_buttons()
            return False
        GLib.idle_add(now, priority=GLib.PRIORITY_DEFAULT)

    def tick():
        # while Claude is chosen but not signed in, look again every few seconds: no Check again button
        # khi chọn Claude mà chưa đăng nhập, xem lại vài giây một lần: không có nút Kiểm tra lại
        if m.page == "lead" and m.lead == "claude" and m.claude_here and not m.claude_signed_in and not m.busy:
            probe(quiet=True)
        return True

    def on_close(*_):
        """Closing in the middle of the install would leave a half-copied plugin: ask first. From the last screen it closes like Close.
        Đóng giữa lúc cài sẽ để lại plugin chép dở: hỏi trước. Từ màn hình cuối thì đóng như nút Đóng."""
        if m.page == "done":
            finish()
        elif m.page == "install" and m.installing:
            ask = Gtk.MessageDialog(transient_for=window, modal=True, message_type=Gtk.MessageType.WARNING,
                                    buttons=Gtk.ButtonsType.NONE, text=tx("The install is still running. Quit anyway?"))
            ask.add_button(tx("Keep installing"), Gtk.ResponseType.CANCEL)
            ask.add_button(tx("Quit"), Gtk.ResponseType.OK)
            answer = ask.run()
            ask.destroy()
            if answer != Gtk.ResponseType.OK:
                return True
        quit_now()
        return True

    window.connect("delete-event", on_close)
    GLib.timeout_add_seconds(3, tick)
    refresh()
    window.show_all()
    probe()
    Gtk.main()


if __name__ == "__main__":
    sys.exit(main())
