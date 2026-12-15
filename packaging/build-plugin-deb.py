#!/usr/bin/env python3
# Builds the Ubuntu installer of the AI Worker plugin, one .deb, from the setup/ folder packaging/build.sh makes, with the standard library
# only. Usage: python3 build-plugin-deb.py <setup folder> <INSTALL-Linux.sh> <out.deb> [<Ubuntu Viewer folder>] [--shell <folder>]
# The package puts the installer in /opt/ai-worker (apt installs it for the whole computer, with the computer's password) and adds the
# menu entry "Finish AI Worker setup". That entry opens the setup window (INSTALL-Linux.sh --window, setup/setup-window.py, GTK 3) as the
# person signed in, because the plugin goes into their own home folder, like "Finish AI Worker setup" of the Windows .msi. apt remove takes
# the installer away; the plugin in the home folder stays, as it does on Windows.
# Dựng bộ cài Ubuntu của plugin AI Worker, một file .deb, từ thư mục setup/ mà packaging/build.sh tạo, chỉ bằng thư viện chuẩn.
# Cách dùng: python3 build-plugin-deb.py <thư mục setup> <INSTALL-Linux.sh> <file.deb> [<thư mục Viewer Ubuntu>] [--shell <thư mục>]
# Gói đặt bộ cài vào /opt/ai-worker (apt cài cho cả máy, bằng mật khẩu máy) và thêm mục menu "Finish AI Worker setup". Mục đó mở cửa sổ
# cài (INSTALL-Linux.sh --window, setup/setup-window.py, GTK 3) bằng tài khoản đang đăng nhập, vì plugin nằm trong thư mục nhà của người
# đó, giống "Finish AI Worker setup" của gói .msi trên Windows. apt remove gỡ bộ cài; plugin trong thư mục nhà vẫn ở lại, như trên Windows.
import hashlib
import io
import json
import os
import sys
import tarfile

NAME = "ai-worker"
OPT = "opt/" + NAME
MTIME = 1767225600
# The Windows installer files next to the plugin stay out (the Windows setup window too): the .deb is for Ubuntu only. The plugin
# itself goes in whole.
# Các file cài Windows cạnh plugin để ngoài (cả cửa sổ cài của Windows): gói .deb chỉ cho Ubuntu. Bản thân plugin vào nguyên vẹn.
SKIP_SUFFIXES = (".ps1", ".cmd", ".bat", ".exe")

# The Vietnamese name of the menu entry, as escapes: only dictionaries and comments hold Vietnamese text in code (tests/check-i18n.py)
# Tên tiếng Việt của mục menu, viết bằng mã thoát: trong mã chỉ từ điển và chú thích mới chứa chữ tiếng Việt (tests/check-i18n.py)
VI_NAME = "Ho\u00e0n t\u1ea5t c\u00e0i AI Worker"
VI_COMMENT = "Ch\u1ecdn AI Lead v\u00e0 tr\u1ee3 l\u00fd, r\u1ed3i c\u00e0i AI Worker cho t\u00e0i kho\u1ea3n c\u1ee7a b\u1ea1n"
DESKTOP = """[Desktop Entry]
Type=Application
Name=Finish AI Worker setup
Name[vi]=%s
Comment=Choose your AI Lead and helpers, then install AI Worker for your account
Comment[vi]=%s
Exec=bash /%s/INSTALL-Linux.sh --window
Icon=/%s/icon.png
Terminal=false
StartupWMClass=ai-worker-setup
Categories=Development;Utility;
""" % (VI_NAME, VI_COMMENT, OPT, OPT)

# apt runs this as root. Installed from a Terminal with sudo, it opens the finish window for the person who typed it, as that person;
# installed from App Center there is no such person to find, and the menu entry is there instead. sudo drops WAYLAND_DISPLAY: it is
# found again from the person's own runtime folder, so the GTK window opens on Wayland, where X11 would also need the Xwayland key.
# The window stays in the person's login session (runuser opens no new one), so pkexec finds the session's password agent.
# setsid -f takes it out of apt's process group: when apt finishes it ends that group, and a window started with a plain & closed with it.
# The session's desktop variables (XDG_DATA_DIRS, XDG_CURRENT_DESKTOP...) come from the person's own systemd manager: without
# XDG_DATA_DIRS, xdg-open in the window and in the tray icon it starts found no snap Firefox and showed links in the text editor.
# Never XDG_SESSION_TYPE: with it the tray's launcher picks X11, and without XAUTHORITY GTK aborts (Trace/breakpoint trap).
# apt chạy file này bằng root. Cài từ Terminal bằng sudo thì nó mở cửa sổ hoàn tất cho đúng người đã gõ lệnh, bằng tài khoản của họ;
# cài từ App Center thì không tìm ra người đó, và mục menu nằm sẵn ở đó. sudo bỏ WAYLAND_DISPLAY: biến này được tìm lại từ thư mục chạy
# của chính người đó, để cửa sổ GTK mở được trên Wayland, nơi X11 còn cần thêm khoá của Xwayland.
# Cửa sổ vẫn ở trong phiên đăng nhập của người đó (runuser không mở phiên mới), nên pkexec tìm được trình hỏi mật khẩu của phiên.
# setsid -f tách nó khỏi nhóm tiến trình của apt: apt xong thì kết thúc nhóm đó, và cửa sổ mở bằng & thường đã bị đóng theo.
# Các biến màn hình của phiên (XDG_DATA_DIRS, XDG_CURRENT_DESKTOP...) lấy từ trình quản lý systemd của chính người đó: thiếu
# XDG_DATA_DIRS thì xdg-open trong cửa sổ và trong biểu tượng khay nó mở không thấy Firefox bản snap và mở đường dẫn bằng trình soạn văn bản.
# Không bao giờ chuyển XDG_SESSION_TYPE: có nó thì file chạy khay chọn X11, và thiếu XAUTHORITY thì GTK dừng hẳn (Trace/breakpoint trap).
POSTINST = """#!/bin/sh
set -e
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q /usr/share/applications || true
# the AI Worker Viewer role file, while dpkg holds its lock; the Viewer itself is installed by the setup window (setup/viewer/install-linux.sh)
# file vai trò của AI Worker Viewer, lúc dpkg đang giữ khoá; bản thân Viewer do cửa sổ thiết lập cài (setup/viewer/install-linux.sh)
if [ "$1" = configure ] && [ -f /%s/setup/viewer/install-linux.sh ]; then bash /%s/setup/viewer/install-linux.sh --role-only || true; fi
if [ "$1" = configure ] && [ -n "${SUDO_UID:-}" ] && [ "$SUDO_UID" != 0 ] && [ -S "/run/user/$SUDO_UID/bus" ]; then
  user=$(getent passwd "$SUDO_UID" | cut -d: -f1)
  wl=""
  for s in /run/user/$SUDO_UID/wayland-*; do if [ -S "$s" ]; then wl=$(basename "$s"); break; fi; done
  desk=""
  [ -n "$user" ] && desk=$(runuser -u "$user" -- env XDG_RUNTIME_DIR="/run/user/$SUDO_UID" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$SUDO_UID/bus" \\
    systemctl --user show-environment 2>/dev/null | grep -E '^(XDG_DATA_DIRS|XDG_CURRENT_DESKTOP|XDG_SESSION_DESKTOP|DESKTOP_SESSION)=[A-Za-z0-9_:./+-]*$' | tr '\\n' ' ') || desk=""
  [ -n "$user" ] && setsid -f runuser -u "$user" -- env XDG_RUNTIME_DIR="/run/user/$SUDO_UID" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$SUDO_UID/bus" \\
    DISPLAY="${DISPLAY:-:0}" ${wl:+WAYLAND_DISPLAY="$wl"} $desk gio launch /usr/share/applications/ai-worker-setup.desktop </dev/null >/dev/null 2>&1 || true
fi
exit 0
""" % (OPT, OPT)

# apt purge: the staff role file the postinst wrote goes too (an admin's file is left as it is); apt remove keeps it, for the Viewer that
# stays installed
# apt purge: file vai trò nhân viên do postinst ghi cũng bị xoá (file của quản trị để nguyên); apt remove giữ nó, cho Viewer vẫn còn cài
POSTRM_VIEWER = """[ "$1" = purge ] && grep -qs '"role" *: *"staff"' /etc/ai-worker-viewer/ai-worker-viewer.json && rm -f /etc/ai-worker-viewer/ai-worker-viewer.json && rmdir /etc/ai-worker-viewer 2>/dev/null
"""
POSTRM = "#!/bin/sh\n" + POSTRM_VIEWER + "exit 0\n"


def tar_gz(entries: list) -> bytes:
    out = io.BytesIO()
    with tarfile.open(fileobj=out, mode="w:gz", format=tarfile.GNU_FORMAT) as tar:
        made = set()
        for path, data, mode in entries:
            parts = path.split("/")[:-1]
            for i in range(1, len(parts) + 1):
                d = "/".join(parts[:i])
                if d and d not in made:
                    made.add(d)
                    info = tarfile.TarInfo("./" + d)
                    info.type, info.mode, info.mtime = tarfile.DIRTYPE, 0o755, MTIME
                    tar.addfile(info)
            info = tarfile.TarInfo("./" + path)
            info.size, info.mode, info.mtime = len(data), mode, MTIME
            tar.addfile(info, io.BytesIO(data))
    return out.getvalue()


def files_of(setup: str, installer: str, icon: str, viewer: str = "", shell: str = "") -> list:
    """Every file of the installer as (path in the package, bytes, mode): setup/ under /opt/ai-worker/setup, the menu entry, the icon, and
    the files of the folder 'viewer' (the Ubuntu AI Worker Viewer part, kept out of setup/ so the Mac and zip packages stay small) in
    setup/viewer/, and the files of the folder 'shell' (the setup window for each chip, ai-worker-setup-linux-<chip>) in setup/.
    Mọi file của bộ cài dạng (đường dẫn trong gói, nội dung, quyền): setup/ vào /opt/ai-worker/setup, mục menu, biểu tượng, và các file
    của thư mục 'viewer' (phần AI Worker Viewer cho Ubuntu, để ngoài setup/ cho gói Mac và gói zip khỏi nặng) vào setup/viewer/, và các file
    của thư mục 'shell' (cửa sổ cài cho từng loại chip, ai-worker-setup-linux-<chip>) vào setup/."""
    out = []
    with open(installer, "rb") as f:
        out.append((OPT + "/INSTALL-Linux.sh", f.read(), 0o755))
    for root, dirs, names in os.walk(setup):
        dirs.sort()
        for n in sorted(names):
            if (root == setup and n.endswith(SKIP_SUFFIXES)) or n == ".DS_Store":
                continue
            full = os.path.join(root, n)
            if os.path.islink(full):
                continue
            rel = os.path.relpath(full, setup).replace(os.sep, "/")
            # the AI Worker Viewer part in setup/viewer/ is the one for Macs (a .pkg and its uninstall script): no use on Ubuntu
            # phần AI Worker Viewer trong setup/viewer/ là của Mac (một file .pkg và script gỡ): không dùng trên Ubuntu
            if rel.startswith("viewer/") and (n.endswith(".pkg") or n == "uninstall-mac.sh"):
                continue
            # the Mac menu bar app in setup/menubar/ is for Macs too; Ubuntu gets its own in setup/menubar-linux/
            # app thanh menu Mac trong setup/menubar/ cũng là của Mac; Ubuntu có bản riêng trong setup/menubar-linux/
            if rel.startswith("menubar/") and ".app/" in rel:
                continue
            with open(full, "rb") as f:
                data = f.read()
            executable = n.endswith(".sh") or os.access(full, os.X_OK)
            # company.json holds the board's send code: readable by everyone on the computer, as the plugin copy in a home folder is to its owner
            # company.json chứa mã gửi của bảng: ai trên máy cũng đọc được, như bản plugin trong thư mục nhà đọc được với chủ của nó
            out.append((OPT + "/setup/" + rel, data, 0o755 if executable else 0o644))
    if viewer:
        for n in sorted(os.listdir(viewer)):
            with open(os.path.join(viewer, n), "rb") as f:
                out.append((OPT + "/setup/viewer/" + n, f.read(), 0o755 if n.endswith(".sh") else 0o644))
    if shell:
        for n in sorted(os.listdir(shell)):
            if n.startswith("ai-worker-setup-linux-"):
                with open(os.path.join(shell, n), "rb") as f:
                    out.append((OPT + "/setup/" + n, f.read(), 0o755))
    out.append(("usr/share/applications/ai-worker-setup.desktop", DESKTOP.encode(), 0o644))
    if icon and os.path.isfile(icon):
        with open(icon, "rb") as f:
            out.append((OPT + "/icon.png", f.read(), 0o644))
    return out


def build(setup: str, installer: str, out_path: str, icon: str = "", viewer: str = "", shell: str = "") -> str:
    with open(os.path.join(setup, "ai-worker", ".claude-plugin", "plugin.json")) as f:
        version = json.load(f)["version"]
    files = files_of(setup, installer, icon, viewer, shell)
    # With the menu bar app (a team package with "menuBar": true, setup/menubar-linux/), apt also brings the system libraries it needs:
    # the app itself goes into each person's own folder, where it cannot install them. Recommends, so a missing one never stops the install.
    # Có app thanh menu (gói nhóm có "menuBar": true, setup/menubar-linux/) thì apt mang luôn các thư viện hệ thống nó cần: bản thân app
    # vào thư mục riêng của từng người, nơi nó không cài được chúng. Recommends, để thiếu một gói không bao giờ chặn việc cài.
    recommends = "zenity"
    # The setup window needs WebKitGTK 4.1: Ubuntu 24.04 has it, 22.04 gets it from apt (about 27 MB); without it the GTK window opens
    # Cửa sổ cài cần WebKitGTK 4.1: Ubuntu 24.04 có sẵn, 22.04 lấy từ apt (khoảng 27 MB); thiếu nó thì cửa sổ GTK mở thay
    if any(p.startswith(OPT + "/setup/ai-worker-setup-linux-") for p, _, _ in files):
        recommends += ", libwebkit2gtk-4.1-0"
    if os.path.isfile(os.path.join(setup, "menubar-linux", "ai-worker-indicator.py")):
        recommends += (", python3-gi, gir1.2-gtk-3.0, gir1.2-ayatanaappindicator3-0.1 | gir1.2-appindicator3-0.1, openssh-client,"
                       " libnotify-bin, wl-clipboard | xclip")
    control = ("Package: %s\nVersion: %s\nArchitecture: all\nMaintainer: AI Worker <noreply@localhost>\nSection: devel\nPriority: optional\n"
               "Depends: bash, curl, perl, xdg-utils, python3, python3-gi, gir1.2-gtk-3.0\nRecommends: %s\nInstalled-Size: %d\nDescription: AI Worker installer\n"
               " Installs AI Worker for Claude Code, Codex or Cursor in the home folder of the person signed in:\n"
               " open \"Finish AI Worker setup\" from the app menu after installing this package.\n"
               ) % (NAME, version, recommends, max(1, sum(len(d) for _, d, _ in files) // 1024))
    md5 = "".join("%s  %s\n" % (hashlib.md5(d).hexdigest(), p) for p, d, _ in files)
    members = [("debian-binary", b"2.0\n"),
               ("control.tar.gz", tar_gz([("control", control.encode(), 0o644), ("md5sums", md5.encode(), 0o644),
                                          ("postinst", POSTINST.encode(), 0o755), ("postrm", POSTRM.encode(), 0o755)])),
               ("data.tar.gz", tar_gz(files))]
    with open(out_path, "wb") as out:
        out.write(b"!<arch>\n")
        for name, data in members:
            out.write(("%-16s%-12d%-6d%-6d%-8s%-10d`\n" % (name, MTIME, 0, 0, "100644", len(data))).encode())
            out.write(data + (b"\n" if len(data) % 2 else b""))
    return out_path


if __name__ == "__main__":
    args = sys.argv[1:]
    shell_dir = ""
    # --shell <folder>: the setup window for each chip, packaging/build.sh fetches it
    # --shell <thư mục>: cửa sổ cài cho từng loại chip, packaging/build.sh tải về
    if "--shell" in args:
        i = args.index("--shell")
        shell_dir = args[i + 1] if i + 1 < len(args) else ""
        del args[i:i + 2]
    if len(args) not in (3, 4) or ("--shell" in sys.argv and not shell_dir):
        sys.exit("usage: build-plugin-deb.py <setup folder> <INSTALL-Linux.sh> <out.deb> [<Ubuntu Viewer folder>] [--shell <folder>]")
    here = os.path.dirname(os.path.abspath(__file__))
    print(build(args[0], args[1], args[2], os.path.join(here, "..", "server", "menubar", "icons", "app-icon.png"),
                args[3] if len(args) == 4 else "", shell_dir))
