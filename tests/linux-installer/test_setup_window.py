#!/usr/bin/env python3
# Tests the Ubuntu setup window (packaging/linux-installer/setup-window.py) without a screen: its logic, its words, and the .deb around it.
# Kiểm cửa sổ cài Ubuntu (packaging/linux-installer/setup-window.py) khi không có màn hình: logic, chữ, và gói .deb bọc nó.
# The window itself is checked by hand on an Ubuntu desktop: open it from the menu, go through every screen, light and dark.
# Bản thân cửa sổ được kiểm bằng tay trên Ubuntu có màn hình: mở từ menu, đi qua mọi màn, giao diện sáng và tối.
# Run: python3 tests/linux-installer/test_setup_window.py
# Chạy: python3 tests/linux-installer/test_setup_window.py
import importlib.util
import io
import json
import os
import re
import tarfile
import tempfile
import threading
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WINDOW = os.path.join(ROOT, "packaging", "linux-installer", "setup-window.py")
VI = os.path.join(ROOT, "packaging", "setup-strings.vi.json")


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


W = load(WINDOW, "setup_window")


def probed(**found):
    m = W.Model()
    m.take_probe(["%s=%s" % kv for kv in found.items()])
    return m


class Words(unittest.TestCase):
    def test_every_text_has_vietnamese(self):
        """Every English text of the window is in setup-strings.vi.json, so the three windows say the same words in both languages.
        Mọi chữ tiếng Anh của cửa sổ đều có trong setup-strings.vi.json, để ba cửa sổ nói cùng một lời ở cả hai ngôn ngữ."""
        with open(WINDOW, encoding="utf-8") as f:
            src = f.read()
        with open(VI, encoding="utf-8") as f:
            vi = json.load(f)
        texts = {a or b for a, b in re.findall(r'''tx\(\s*(?:"((?:\\.|[^"\\])*)"|'((?:\\.|[^'\\])*)')''', src)}
        texts = {t.replace("\\'", "'") for t in texts}
        self.assertGreater(len(texts), 60)
        self.assertEqual(sorted(t for t in texts if t not in vi), [])

    def test_language(self):
        self.assertEqual(W.first_language({"AI_WORKER_LANG": "vi", "LANG": "en_US.UTF-8"}), "vi")
        self.assertEqual(W.first_language({"LANG": "vi_VN.UTF-8"}), "vi")
        self.assertEqual(W.first_language({"LC_ALL": "C"}), "en")
        self.assertEqual(W.first_language({}), "en")
        W.LANGUAGE[0] = "vi"
        try:
            self.assertEqual(W.tx("Install AI Worker"), W.VIETNAMESE["Install AI Worker"])
            self.assertIn("Codex", W.tx("AI Worker for {lead}", lead="Codex"))
        finally:
            W.LANGUAGE[0] = "en"


class Pages(unittest.TestCase):
    def test_pages_like_the_mac(self):
        self.assertEqual(probed().pages, ["welcome", "lead", "helpers", "install", "done"])
        self.assertEqual(probed(askname=1).pages, ["welcome", "lead", "account", "helpers", "install", "done"])
        self.assertEqual(probed(askname=1, hasname=1, skiphelpers=1).pages, ["welcome", "lead", "install", "done"])

    def test_lead_must_be_here(self):
        m = probed(claude="/usr/bin/claude", fullname="An Nguyen", login="an")
        m.page = "lead"
        self.assertTrue(m.can_continue())
        self.assertEqual(m.name, "An Nguyen")
        m.lead = "codex"
        self.assertFalse(m.can_continue())
        m.lead = "cursor"
        self.assertFalse(m.can_continue())
        m.found["cursor"] = "1"
        self.assertTrue(m.can_continue())

    def test_name(self):
        m = probed(askname=1, login="an.nguyen")
        m.page = "account"
        self.assertEqual(m.name, "an.nguyen")
        self.assertTrue(m.name_needs_look)
        m.name = "  "
        self.assertFalse(m.can_continue())
        m.name = "An Nguyen"
        self.assertFalse(m.name_needs_look)
        self.assertTrue(m.can_continue())

    def test_next_and_back(self):
        m = probed(claude="/usr/bin/claude")
        m.next_page()
        self.assertEqual(m.page, "lead")
        m.next_page()
        self.assertEqual(m.page, "helpers")
        self.assertTrue(m.next_is_install())
        m.back_page()
        self.assertEqual(m.page, "lead")

    def test_helpers_never_the_lead(self):
        m = probed()
        for lead in ("claude", "codex", "cursor"):
            m.lead = lead
            self.assertNotIn(lead, m.helpers)

    def test_install_env(self):
        m = probed(claude="/usr/bin/claude")
        m.name = " An Nguyen "
        env = m.install_env()
        self.assertEqual(env["AI_WORKER_NAME"], "An Nguyen")
        self.assertEqual((env["AI_WORKER_CODEX"], env["AI_WORKER_GEMMA"], env["AI_WORKER_GEMINI"]), ("y", "y", "n"))
        m.lead = "codex"
        self.assertEqual(m.install_env()["AI_WORKER_CODEX"], "n")
        m.found["devtools"] = "0"
        self.assertEqual(m.install_env()["AI_WORKER_DEVTOOLS"], "n")


class Lines(unittest.TestCase):
    def test_at_lines(self):
        m = probed(claude="/usr/bin/claude", board="1", codex="/usr/bin/codex")
        m.start_install()
        for line in ["@@steps name copy lead skills helpers board viewer", "@@step name", "plain log line", "@@step lead",
                     "@@note Remote support: choose Share", "@@codex-login /usr/bin/codex", "@@skills 31", "@@board Codex",
                     "@@page /home/an/.local/share/ai-worker/web/index.html", "@@step viewer", "@@unknown x"]:
            m.take(line)
        self.assertEqual([s[1] for s in m.steps], ["done", "waiting", "done", "waiting", "waiting", "waiting", "running"])
        self.assertEqual(m.notes, ["Remote support: choose Share"])
        self.assertEqual((m.codex_command, m.skills, m.board_names), ("/usr/bin/codex", 31, "Codex"))
        self.assertIn("plain log line", m.log)
        self.assertIn("@@unknown x", m.log)
        self.assertEqual([s[0] for s in m.shown_steps()], ["lead", "skills", "helpers", "board", "viewer"])
        self.assertIn("Codex", m.label("board"))
        m.take("@@done ok")
        m.end_install(0)
        self.assertEqual((m.outcome, m.installing, m.steps[-1][1]), ("ok", False, "done"))

    def test_chrome_missing(self):
        m = probed()
        m.start_install()
        self.assertFalse(m.chrome_missing)
        self.assertTrue(m.take("@@chrome"))
        self.assertTrue(m.chrome_missing)
        m.start_install()
        self.assertFalse(m.chrome_missing)

    def test_gemma_weak(self):
        m = probed(gemma="weak")
        self.assertTrue(m.gemma_weak)
        self.assertFalse(m.help["gemma"])
        self.assertEqual(m.install_env()["AI_WORKER_GEMMA"], "n")
        m = probed()
        self.assertFalse(m.gemma_weak)
        self.assertTrue(m.help["gemma"])

    def test_no_done_line_is_a_failure(self):
        m = probed()
        m.start_install()
        m.take("@@steps name lead")
        m.take("@@step lead")
        m.end_install(1)
        self.assertEqual((m.outcome, m.steps[-1][1], m.show_log), ("failed", "waiting", True))

    def test_run_steps(self):
        """run_steps gives every line of both streams, in order, then the exit code, with the answers in the environment.
        run_steps trả mọi dòng của cả hai luồng, đúng thứ tự, rồi mã thoát, với câu trả lời nằm trong biến môi trường."""
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "install-steps.sh"), "w") as f:
                f.write('echo "@@steps lead"\necho "lead=$AI_WORKER_LEAD lang=$AI_WORKER_LANG cmd=$1"\necho oops >&2\nexit 3\n')
            lines, codes, finished = [], [], threading.Event()

            def done(code):
                codes.append(code)
                finished.set()
            W.run_steps("install", {"AI_WORKER_LEAD": "cursor"}, lines.append, done, lambda fn, *a: fn(*a), folder=d)
            self.assertTrue(finished.wait(10))
        self.assertEqual(lines, ["@@steps lead", "lead=cursor lang=en cmd=install", "oops"])
        self.assertEqual(codes, [3])


class Package(unittest.TestCase):
    def test_deb_opens_the_window(self):
        """The .deb carries the window and its words, depends on GTK 3 for Python, and its menu entry opens the window, not a Terminal.
        Gói .deb mang cửa sổ và chữ của nó, ghi cần GTK 3 cho Python, và mục menu mở cửa sổ chứ không mở Terminal."""
        deb = load(os.path.join(ROOT, "packaging", "build-plugin-deb.py"), "build_plugin_deb")
        with tempfile.TemporaryDirectory() as d:
            setup = os.path.join(d, "setup")
            os.makedirs(os.path.join(setup, "ai-worker", ".claude-plugin"))
            with open(os.path.join(setup, "ai-worker", ".claude-plugin", "plugin.json"), "w") as f:
                json.dump({"version": "9.9.9"}, f)
            for name, src in (("setup-window.py", WINDOW), ("setup-strings.vi.json", VI)):
                with open(src, "rb") as a, open(os.path.join(setup, name), "wb") as b:
                    b.write(a.read())
            out = os.path.join(d, "x.deb")
            deb.build(setup, os.path.join(ROOT, "packaging", "INSTALL-Linux.sh"), out)
            members = read_ar(out)
        with tarfile.open(fileobj=io.BytesIO(members["data.tar.gz"])) as t:
            names = t.getnames()
            desktop = t.extractfile("./usr/share/applications/ai-worker-setup.desktop").read().decode()
        self.assertIn("./opt/ai-worker/setup/setup-strings.vi.json", names)
        self.assertIn("./opt/ai-worker/setup/setup-window.py", names)
        self.assertIn("Terminal=false", desktop)
        self.assertIn("Exec=bash /opt/ai-worker/INSTALL-Linux.sh --window", desktop)
        self.assertIn("StartupWMClass=ai-worker-setup", desktop)
        with tarfile.open(fileobj=io.BytesIO(members["control.tar.gz"])) as t:
            control = t.extractfile("./control").read().decode()
            postinst = t.extractfile("./postinst").read().decode()
        self.assertRegex(control, r"Depends: .*python3-gi, gir1\.2-gtk-3\.0")
        self.assertIn("WAYLAND_DISPLAY", postinst)
        self.assertIn("setsid -f runuser", postinst)
        # the window gets the session's XDG_DATA_DIRS, or xdg-open shows links in the text editor
        # cửa sổ nhận XDG_DATA_DIRS của phiên, không thì xdg-open mở đường dẫn bằng trình soạn văn bản
        self.assertIn("systemctl --user show-environment", postinst)
        self.assertIn("$desk gio launch", postinst)
        pattern = re.search(r"grep -E '([^']+)'", postinst).group(1)
        lines = ["XDG_DATA_DIRS=/usr/share/ubuntu:/usr/share/:/var/lib/snapd/desktop", "XDG_CURRENT_DESKTOP=ubuntu:GNOME",
                 "XDG_DATA_DIRS=$(touch x)", "XDG_DATA_DIRS=a b", "PATH=/usr/bin", "DISPLAY=:0"]
        self.assertEqual([x for x in lines if re.match(pattern, x)], lines[:2])
        # XDG_SESSION_TYPE=wayland makes the tray's launcher pick X11, which crashes without XAUTHORITY
        # XDG_SESSION_TYPE=wayland khiến file chạy khay chọn X11, và thiếu XAUTHORITY thì khay sập
        self.assertNotIn("XDG_SESSION_TYPE", postinst)

    def test_browser_env(self):
        """xdg-open from the window finds snap apps such as Ubuntu's Firefox, whatever environment the window was started with.
        xdg-open từ cửa sổ tìm ra app snap như Firefox của Ubuntu, dù cửa sổ được mở với môi trường nào."""
        with tempfile.TemporaryDirectory() as d:
            old = W.SNAP_APPS
            W.SNAP_APPS = d
            try:
                self.assertEqual(W.browser_env({})["XDG_DATA_DIRS"], "/usr/local/share:/usr/share:" + d)
                self.assertEqual(W.browser_env({"XDG_DATA_DIRS": "/a:" + d})["XDG_DATA_DIRS"], "/a:" + d)
                self.assertEqual(W.browser_env({"XDG_DATA_DIRS": "/a", "HOME": "/h"}), {"XDG_DATA_DIRS": "/a:" + d, "HOME": "/h"})
                W.SNAP_APPS = os.path.join(d, "none")
                self.assertEqual(W.browser_env({"XDG_DATA_DIRS": "/a"})["XDG_DATA_DIRS"], "/a")
            finally:
                W.SNAP_APPS = old

    def test_close_opens_the_served_page(self):
        """Close opens My sessions at the http://127.0.0.1 address serve.py gives, and the file when there is no serve.py.
        Nút Đóng mở Phiên của tôi ở địa chỉ http://127.0.0.1 do serve.py trả, và mở file khi không có serve.py."""
        with tempfile.TemporaryDirectory() as d:
            page = os.path.join(d, "index.html")
            self.assertEqual(W.served_page(page), "")
            self.assertEqual(W.served_page(""), "")
            serve = os.path.join(d, "serve.py")
            with open(serve, "w") as f:
                f.write("print('http://127.0.0.1:4321/abcdefghijklmnop/index.html')\n")
            self.assertEqual(W.served_page(page), "http://127.0.0.1:4321/abcdefghijklmnop/index.html")
            with open(serve, "w") as f:
                f.write("print('http://evil.example.com/abcdefghijklmnop/index.html')\n")
            self.assertEqual(W.served_page(page), "")

    def test_build_copies_the_window(self):
        with open(os.path.join(ROOT, "packaging", "build.sh"), encoding="utf-8") as f:
            build = f.read()
        self.assertIn('linux-installer/setup-window.py" "$SETUP/"', build)
        self.assertIn('packaging/setup-strings.vi.json" "$SETUP/"', build)


def read_ar(path):
    with open(path, "rb") as f:
        data = f.read()
    out, pos = {}, 8
    while pos + 60 <= len(data):
        name, size = data[pos:pos + 16].decode().strip().rstrip("/"), int(data[pos + 48:pos + 58])
        out[name] = data[pos + 60:pos + 60 + size]
        pos += 60 + size + size % 2
    return out


if __name__ == "__main__":
    unittest.main()
