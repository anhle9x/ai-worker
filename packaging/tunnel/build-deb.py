#!/usr/bin/env python3
# Builds dist/ai-worker-tunnel_<version>_<arch>.deb for Ubuntu (amd64 and arm64) from the Linux programs build.sh made, with the
# standard library only, so no Linux build machine is needed. Usage: python3 build-deb.py
# The package installs the program, a systemd service that starts at boot (switched off until someone turns it on from the AI Worker
# icon or with aiw-tunnel on), and /usr/bin/aiw-tunnel. apt remove stops it, removes its rule and card; apt purge also shreds the key.
# Đóng gói dist/ai-worker-tunnel_<số bản>_<kiến trúc>.deb cho Ubuntu (amd64 và arm64) từ chương trình Linux mà build.sh dựng, chỉ bằng
# thư viện chuẩn, nên không cần máy Linux để dựng. Cách dùng: python3 build-deb.py
# Gói cài chương trình, một dịch vụ systemd chạy khi khởi động máy (ở trạng thái tắt cho tới khi ai đó bật từ biểu tượng AI Worker hoặc
# bằng aiw-tunnel on), và /usr/bin/aiw-tunnel. apt remove dừng nó, gỡ luật và card; apt purge huỷ luôn khoá.
import hashlib
import io
import os
import tarfile

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "ai-worker-tunnel"
LIB = "usr/lib/" + NAME
STATE = "/var/lib/" + NAME
MTIME = 1767225600

UNIT = """[Unit]
Description=AI Worker Tunnel (a tunnel to the board server only)
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=/%s/aiw-tunnel serve %s/tunnel.conf
Restart=always
RestartSec=5
StateDirectory=%s
StateDirectoryMode=0700
# root, but only what a tunnel needs: the network, the TUN card, the socket's group
# root, nhưng chỉ những gì đường hầm cần: mạng, card TUN, nhóm của socket
CapabilityBoundingSet=CAP_NET_ADMIN CAP_CHOWN CAP_FOWNER
DeviceAllow=/dev/net/tun rw
NoNewPrivileges=true
ProtectSystem=full
# /etc is read-only, except the Viewer's folder, where the door that lets admins in without asking is written (viewopen_linux.go);
# the dash: a computer without the Viewer still starts
# /etc chỉ đọc, trừ thư mục của Viewer, nơi ghi cửa cho quản trị vào không cần hỏi (viewopen_linux.go); dấu gạch: máy
# không có Viewer vẫn chạy
ReadWritePaths=-/etc/ai-worker-viewer
ProtectHome=true
PrivateTmp=true
RestrictSUIDSGID=true

[Install]
WantedBy=multi-user.target
""" % (LIB, STATE, NAME)

# Tunnel's updater (tunnelupdate.go): its own copy of the program, in a unit of its own, since the service's unit may not write the
# program's folder. It runs at start-up, so an update cut by a power cut is finished or undone, and when the service hands it an update;
# with nothing to do it ends at once. It is not limited like the service: it replaces the program and restarts the service.
# Bộ cập nhật của Tunnel (tunnelupdate.go): bản sao riêng của chương trình, trong unit riêng, vì unit của dịch vụ không được ghi thư mục
# chương trình. Nó chạy lúc khởi động máy, để bản cập nhật bị mất điện cắt ngang được làm nốt hoặc hoàn lại, và khi dịch vụ giao bản cập
# nhật; không có việc thì kết thúc ngay. Nó không bị giới hạn như dịch vụ: nó thay chương trình và khởi động lại dịch vụ.
UPDATE_UNIT = """[Unit]
Description=AI Worker Tunnel updater (puts a newer Tunnel in place, or the old one back)
After=local-fs.target

[Service]
Type=simple
ExecStart=/%s/aiw-tunnel-update self-update %s/tunnel.conf
Restart=on-failure
RestartSec=30
NoNewPrivileges=true
ProtectHome=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
""" % (LIB, STATE)

POSTINST = """#!/bin/sh
set -e
# an update this install replaces is forgotten, so its updater never puts back what it found; the serial stays
# bản cập nhật mà lần cài này thay thế bị quên đi, để bộ cập nhật của nó không đặt lại thứ nó gặp; số thứ tự giữ lại
rm -f %s/tunnel-update.journal %s/tunnel-confirmed %s/tunnel-failed %s/update/tunnel.go %s/update/tunnel.manifest %s/update/tunnel.manifest.sig
systemctl daemon-reload >/dev/null 2>&1 || true
systemctl enable %s.service %s-update.service >/dev/null 2>&1 || true
systemctl restart %s.service >/dev/null 2>&1 || true
""" % ((STATE,) * 6 + (NAME, NAME, NAME))

PRERM = """#!/bin/sh
set -e
# stopping the service removes its rule, table and card
# dừng dịch vụ là gỡ luật, bảng và card của nó
systemctl disable --now %s-update.service >/dev/null 2>&1 || true
systemctl disable --now %s.service >/dev/null 2>&1 || true
""" % (NAME, NAME)

POSTRM = """#!/bin/sh
set -e
systemctl daemon-reload >/dev/null 2>&1 || true
# the door that lets admins in without asking closes with the Tunnel that opened it
# cửa cho quản trị vào không cần hỏi đóng cùng Tunnel đã mở nó
rm -f /etc/ai-worker-viewer/viewer-open.json
# what an update left next to the program / những gì bản cập nhật để lại cạnh chương trình
rm -f /%s/aiw-tunnel.old /%s/aiw-tunnel.new /%s/aiw-tunnel-update.next
# purge: the private key goes too / purge: khoá riêng cũng bị huỷ
if [ "$1" = purge ]; then
  [ -f %s/tunnel.conf ] && shred -u %s/tunnel.conf || true
  rm -rf %s
fi
""" % (LIB, LIB, LIB, STATE, STATE, STATE)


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


def deb(arch: str, version: str) -> str:
    with open(os.path.join(HERE, "dist", "aiw-tunnel-linux-" + arch), "rb") as f:
        program = f.read()
    launcher = b"#!/bin/sh\nexec /" + LIB.encode() + b"/aiw-tunnel \"$@\"\n"
    files = [(LIB + "/aiw-tunnel", program, 0o755), (LIB + "/aiw-tunnel-update", program, 0o755), ("usr/bin/aiw-tunnel", launcher, 0o755),
             ("lib/systemd/system/%s.service" % NAME, UNIT.encode(), 0o644),
             ("lib/systemd/system/%s-update.service" % NAME, UPDATE_UNIT.encode(), 0o644)]
    # the licenses of the Go libraries built into the program, where Debian keeps a package's copyright notices
    # giấy phép của các thư viện Go dựng vào chương trình, ở chỗ Debian giữ thông báo bản quyền của một gói
    with open(os.path.join(HERE, "LICENSES.txt"), "rb") as f:
        files.append(("usr/share/doc/%s/copyright" % NAME, f.read(), 0o644))
    control = ("Package: %s\nVersion: %s\nArchitecture: %s\nMaintainer: AI Worker <noreply@localhost>\nSection: net\nPriority: optional\n"
               "Depends: iproute2, systemd\nInstalled-Size: %d\nDescription: AI Worker Tunnel\n"
               " Opens the AI Worker Admin page from outside the office through a tunnel to the board server only,\n"
               " built on an open-source tunnel library (licence in /usr/share/doc). Switched on and off from the AI Worker icon.\n"
               ) % (NAME, version, arch, max(1, sum(len(d) for _, d, _ in files) // 1024))
    md5 = "".join("%s  %s\n" % (hashlib.md5(d).hexdigest(), p) for p, d, _ in files)
    members = [("debian-binary", b"2.0\n"),
               ("control.tar.gz", tar_gz([("control", control.encode(), 0o644), ("md5sums", md5.encode(), 0o644),
                                          ("postinst", POSTINST.encode(), 0o755), ("prerm", PRERM.encode(), 0o755),
                                          ("postrm", POSTRM.encode(), 0o755)])),
               ("data.tar.gz", tar_gz(files))]
    path = os.path.join(HERE, "dist", "%s_%s_%s.deb" % (NAME, version, arch))
    with open(path, "wb") as out:
        out.write(b"!<arch>\n")
        for name, data in members:
            out.write(("%-16s%-12d%-6d%-6d%-8s%-10d`\n" % (name, MTIME, 0, 0, "100644", len(data))).encode())
            out.write(data + (b"\n" if len(data) % 2 else b""))
    return path


if __name__ == "__main__":
    with open(os.path.join(HERE, "VERSION")) as f:
        v = f.read().strip()
    import shutil
    for a in ("amd64", "arm64"):
        made = deb(a, v)
        # the server hands it out from Admin (Menu bar icon > Download for Ubuntu) once server/ is copied over
        # máy chủ cho tải ở trang Quản trị (Biểu tượng thanh menu > Tải cho Ubuntu) sau khi chép server/ lên
        shutil.copyfile(made, os.path.join(HERE, "..", "..", "server", "menubar", "ai-worker-tunnel_%s.deb" % a))
        print(made)
