#!/usr/bin/env python3
# Installs an update of the Ubuntu menu bar icon, run as root through pkexec (Ubuntu's own password box) by the icon itself.
# Cài bản cập nhật của biểu tượng thanh menu Ubuntu, chạy bằng quyền root qua pkexec (hộp mật khẩu có sẵn của Ubuntu), do chính biểu tượng gọi.
# It trusts nothing it is given: it copies the three files into a folder only root can write, checks the manifest's signature
# with the public key installed under /usr/lib by the .deb, checks the version is newer and the package's sha256, takes only
# the app's three code files out of it, and replaces them; config.json keeps this team's address and gets the new version.
# Nó không tin thứ gì được đưa: chép ba file vào thư mục chỉ root ghi được, kiểm chữ ký bản kê bằng khoá công khai gói .deb
# cài trong /usr/lib, kiểm số bản mới hơn và sha256 của gói, chỉ lấy ba file mã của app ra, rồi thay chúng; config.json giữ
# địa chỉ của nhóm này và nhận số bản mới.
# Usage: update-helper <package.tar> <manifest> <manifest.sig>
# Cách dùng: update-helper <gói.tar> <bản kê> <bản kê.sig>
import hashlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile

LIB = "/usr/lib/ai-worker-menubar"
# Not as root it can only change what this person may change anyway: the staff copy the staff installer put in their own folder
# (packaging/install-steps.sh), next to this file, which updates itself as them with no password. As root it is always /usr/lib.
# Không chạy root thì nó chỉ đổi được những gì người dùng này vốn đã đổi được: bản của nhân viên mà bộ cài nhân viên đặt trong
# thư mục riêng của họ (packaging/install-steps.sh), cạnh file này, tự cập nhật bằng tài khoản của họ, không hỏi mật khẩu. Chạy root thì luôn là /usr/lib.
if os.geteuid() != 0:
    LIB = os.path.dirname(os.path.abspath(__file__))
# tests only: another folder in place of /usr/lib; never honoured as root (pkexec also clears the environment)
# chỉ cho bài kiểm: thư mục khác thay cho /usr/lib; không bao giờ dùng khi chạy root (pkexec cũng xoá biến môi trường)
if os.geteuid() != 0 and os.environ.get("AI_WORKER_HELPER_TEST_LIB"):
    LIB = os.environ["AI_WORKER_HELPER_TEST_LIB"]
FILES = ("ai-worker-indicator.py", "ai-worker.1m.py", "vi.json")
VERSION = re.compile(r"\d{1,6}(\.\d{1,6}){0,3}")


def newer(a, b):
    """Whether version a is newer than version b, number by number.
    Bản a có mới hơn bản b không, so từng số."""
    if not (VERSION.fullmatch(a or "") and VERSION.fullmatch(b or "")):
        return False
    x, y = [int(n) for n in a.split(".")], [int(n) for n in b.split(".")]
    size = max(len(x), len(y))
    return x + [0] * (size - len(x)) > y + [0] * (size - len(y))


def fail(why):
    print(why, file=sys.stderr)
    sys.exit(1)


def main(argv):
    if len(argv) != 4:
        fail("usage: update-helper <package.tar> <manifest> <manifest.sig>")
    work = tempfile.mkdtemp(prefix="ai-worker-update-")
    try:
        os.chmod(work, 0o700)
        # copies, read once: the caller cannot change them while they are checked
        # bản chép, đọc một lần: người gọi không đổi được chúng trong lúc kiểm
        names = ("package.tar", "manifest", "manifest.sig")
        for source, name in zip(argv[1:], names):
            with open(source, "rb") as f:
                data = f.read(20_000_000)
            with open(os.path.join(work, name), "wb") as f:
                f.write(data)
        signers = os.path.join(LIB, "update-signers")
        with open(os.path.join(work, "manifest"), "rb") as manifest:
            checked = subprocess.run(["ssh-keygen", "-Y", "verify", "-f", signers, "-I", "ai-worker", "-n", "ai-worker-app",
                                      "-s", os.path.join(work, "manifest.sig")], stdin=manifest, capture_output=True, timeout=30)
        if checked.returncode != 0:
            fail("the update is not signed with this app's key")
        with open(os.path.join(work, "manifest"), encoding="utf-8") as f:
            fields = dict(line.split("=", 1) for line in f.read().splitlines() if "=" in line)
        with open(os.path.join(LIB, "config.json"), encoding="utf-8") as f:
            config = json.load(f)
        version = fields.get("version", "")
        if fields.get("app") != "ai-worker-menubar-linux" or not newer(version, str(config.get("version") or "0")):
            fail("the update is for another app or is not newer")
        with open(os.path.join(work, "package.tar"), "rb") as f:
            package = f.read()
        if str(len(package)) != fields.get("size") or hashlib.sha256(package).hexdigest() != fields.get("sha256"):
            fail("the download is damaged")
        # only the three code files, as plain files: no other name, folder or link from the package is ever written
        # chỉ ba file mã, dạng file thường: không tên, thư mục hay liên kết nào khác trong gói được ghi ra
        found = {}
        with tarfile.open(fileobj=io.BytesIO(package)) as tar:
            for member in tar.getmembers():
                if member.name in FILES and member.isfile() and member.size < 5_000_000:
                    found[member.name] = tar.extractfile(member).read()
        if set(found) != set(FILES):
            fail("the update is for another app or is not newer")
        for name, data in found.items():
            target = os.path.join(LIB, name)
            with open(target + ".new", "wb") as f:
                f.write(data)
            os.chmod(target + ".new", 0o755 if name == "ai-worker-indicator.py" else 0o644)
            os.replace(target + ".new", target)
        config["version"] = version
        with open(os.path.join(LIB, "config.json.new"), "w", encoding="utf-8") as f:
            json.dump(config, f)
        os.chmod(os.path.join(LIB, "config.json.new"), 0o644)
        os.replace(os.path.join(LIB, "config.json.new"), os.path.join(LIB, "config.json"))
        print(version)
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main(sys.argv)
