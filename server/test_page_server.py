"""web/serve.py: the My sessions page over http://127.0.0.1 for Linux browsers that cannot read the hidden folder.
web/serve.py: trang Phiên của tôi qua http://127.0.0.1 cho trình duyệt Linux không đọc được thư mục ẩn."""

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.error
import importlib.util
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
SERVE = os.path.join(HERE, "..", "web", "serve.py")


def indicator():
    """The Ubuntu tray icon's module, loaded without starting its window.
    Mô-đun của biểu tượng khay Ubuntu, nạp mà không mở cửa sổ của nó."""
    spec = importlib.util.spec_from_file_location("indicator", os.path.join(HERE, "menubar", "ai-worker-indicator.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def status(url, host=None):
    """The HTTP status of a GET.
    Mã trạng thái HTTP của một lần GET."""
    req = urllib.request.Request(url, headers={"Host": host} if host else {})
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            return r.status
    except urllib.error.HTTPError as e:
        e.close()
        return e.code


@unittest.skipUnless(hasattr(os, "fork"), "serve.py runs on Linux only")
class PageServerTest(unittest.TestCase):
    """The server answers only its page's files, keeps its secret private and its address across restarts.
    Máy chủ chỉ trả các file của trang, giữ kín mã bí mật và giữ nguyên địa chỉ qua các lần khởi động lại."""

    def setUp(self):
        self.dir = tempfile.mkdtemp()
        os.mkdir(os.path.join(self.dir, "sessions"))
        shutil.copy(SERVE, self.dir)
        for name, text in (("index.html", "<p>hi</p>"), ("sessions/a b.js", "x=1"), ("locate.txt", "private")):
            with open(os.path.join(self.dir, name), "w") as f:
                f.write(text)

    def tearDown(self):
        self.stop()
        shutil.rmtree(self.dir, ignore_errors=True)

    def start(self):
        """Runs serve.py as /me does and returns what it printed.
        Chạy serve.py như /me chạy và trả về những gì nó in ra."""
        out = subprocess.run([sys.executable, os.path.join(self.dir, "serve.py")], capture_output=True, text=True, timeout=20)
        self.assertEqual(out.returncode, 0, out.stderr)
        return out.stdout.strip()

    def state(self):
        """The saved port, secret and process id.
        Cổng, mã bí mật và mã tiến trình đã lưu."""
        with open(os.path.join(self.dir, "page-server.json")) as f:
            return json.load(f)

    def stop(self):
        """Stops the server this test started, if any.
        Dừng máy chủ bài kiểm này đã khởi động, nếu có."""
        try:
            self.wait_pid()
            pid = self.state().get("pid", 0)
        except (OSError, ValueError):
            return
        if pid:
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError:
                pass
        time.sleep(0.3)

    def wait_pid(self):
        """Waits until the background server wrote its process id.
        Chờ tới khi máy chủ chạy nền ghi mã tiến trình của nó."""
        for _ in range(50):
            if self.state().get("pid"):
                return
            time.sleep(0.1)

    def test_serves_the_page_and_nothing_else(self):
        url = self.start()
        self.assertRegex(url, r"^http://127\.0\.0\.1:\d+/[A-Za-z0-9_-]{16,64}/index\.html$")
        base = url[: -len("index.html")]
        self.assertEqual(status(url), 200)
        self.assertEqual(status(base + "sessions/a%20b.js?t=1"), 200)
        # its own secret, other kinds of file, climbing out, no secret, another site's name: all turned away
        # chính mã bí mật, loại file khác, leo ra ngoài, thiếu mã bí mật, tên của site khác: đều bị từ chối
        self.assertEqual(status(base + "page-server.json"), 404)
        self.assertEqual(status(base + "serve.py"), 404)
        self.assertEqual(status(base + "locate.txt"), 404)
        self.assertEqual(status(base + "%2e%2e%2findex.html"), 404)
        self.assertEqual(status(base + "sessions%2f..%2f..%2findex.html"), 404)
        self.assertEqual(status(url.replace(base, base.rsplit("/", 2)[0] + "/wrongwrongwrongwrong/")), 404)
        self.assertEqual(status(url, host="aiworker.example.com"), 403)
        self.assertEqual(os.stat(os.path.join(self.dir, "page-server.json")).st_mode & 0o077, 0)

    def test_a_running_server_is_reused_and_a_new_one_keeps_the_address(self):
        url = self.start()
        self.wait_pid()
        self.assertEqual(self.start(), url)
        self.stop()
        # the same address after a restart, so a tab left open keeps working
        # cùng địa chỉ sau khi khởi động lại, để tab còn mở vẫn chạy tiếp
        self.assertEqual(self.start(), url)
        self.assertEqual(status(url), 200)

    def test_the_tray_icon_opens_the_same_address(self):
        url = self.start()
        self.wait_pid()
        tray = indicator()
        self.assertEqual(tray.served_page(os.path.join(self.dir, "index.html")), url)
        # an older plugin left no serve.py: the tray opens the file as before
        # plugin cũ không để lại serve.py: khay mở file như cũ
        os.remove(os.path.join(self.dir, "serve.py"))
        self.assertEqual(tray.served_page(os.path.join(self.dir, "index.html")), "")
        self.assertEqual(tray.served_page(""), "")

    def test_the_tray_icon_finds_snap_firefox(self):
        # started by the setup window right after apt, the icon may lack the snap folder in XDG_DATA_DIRS
        # khi cửa sổ cài khởi động ngay sau apt, biểu tượng có thể thiếu thư mục snap trong XDG_DATA_DIRS
        tray = indicator()
        tray.SNAP_APPS = self.dir
        self.assertEqual(tray.browser_env({})["XDG_DATA_DIRS"], "/usr/local/share:/usr/share:" + self.dir)
        self.assertEqual(tray.browser_env({"XDG_DATA_DIRS": self.dir})["XDG_DATA_DIRS"], self.dir)
        tray.SNAP_APPS = os.path.join(self.dir, "none")
        self.assertEqual(tray.browser_env({"XDG_DATA_DIRS": "/a"})["XDG_DATA_DIRS"], "/a")


if __name__ == "__main__":
    unittest.main()
