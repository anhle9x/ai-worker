#!/bin/bash
# The staff Ubuntu installer with Tunnel (server/board/packages.py plugin_deb_tunnel) on a real Ubuntu: apt installs it, Tunnel is on at
# once with the computer's lines, a person who is not an admin may read it and turn it back on but never off, and apt remove tells the
# board the computer leaves before Tunnel stops, then takes the key away.
# With a Viewer pinned for Ubuntu, it also checks the Viewer part: the role file postinst writes and the package install-linux.sh installs.
# Bộ cài nhân viên Ubuntu kèm Tunnel (server/board/packages.py plugin_deb_tunnel) trên Ubuntu thật: apt cài, Tunnel bật ngay với các dòng
# của máy, người không phải quản trị xem được và bật lại được nhưng không tắt được, và apt remove báo bảng máy rời đi trước khi Tunnel
# dừng, rồi mang khoá đi. Khi đã ghim Viewer cho Ubuntu, bài này kiểm luôn phần Viewer: file vai trò postinst ghi và gói install-linux.sh cài.
# Needs root and Go (GitHub's Ubuntu runner has both): sudo bash tests/linux/test-staff-tunnel-deb.sh
# Cần root và Go (máy Ubuntu của GitHub có cả hai): sudo bash tests/linux/test-staff-tunnel-deb.sh
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
fail=0
check() { if [ "$1" = ok ]; then echo "PASS $2"; else echo "FAIL $2"; fail=1; fi; }
[ "$(id -u)" = 0 ] || { echo "Run it with sudo"; exit 1; }
PORT=8796

# the two Tunnel packages the server keeps in menubar/, built from this checkout, in a folder of their own
# hai gói Tunnel máy chủ giữ trong menubar/, dựng từ bản mã này, trong một thư mục riêng
MENUBAR="$TMP/menubar"
mkdir -p "$MENUBAR" "$TMP/tunnel/dist"
for arch in amd64 arm64; do
  (cd "$ROOT/packaging/tunnel" && GOOS=linux GOARCH=$arch CGO_ENABLED=0 go build -trimpath -ldflags=-s -o "$TMP/tunnel/dist/aiw-tunnel-linux-$arch" .) \
    || { echo "FAIL go build for $arch"; exit 1; }
done
# the Ubuntu Viewer as packaging/build.sh adds it: the pinned package, the role file of the build, install-linux.sh (skipped when none is pinned)
# Viewer Ubuntu như packaging/build.sh thêm vào: gói đã ghim, file vai trò lúc dựng, install-linux.sh (bỏ qua khi chưa ghim bản nào)
VIEWER="$TMP/viewer-linux"
mkdir -p "$VIEWER"
if bash "$ROOT/packaging/fetch-viewer.sh" linux-deb "$VIEWER/ai-worker-viewer-amd64.deb"; then
  printf '{"role":"staff","server":"build.example.com","key":"%s"}\n' "QUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUE=" > "$VIEWER/ai-worker-viewer.json"
  cp "$ROOT/packaging/viewer/install-linux.sh" "$VIEWER/"
else
  echo "SKIP the Viewer: no linux-deb pinned in packaging/viewer-lock.json"
  rm -rf "$VIEWER"; VIEWER=""
fi
python3 - "$ROOT" "$TMP" "$MENUBAR" "$PORT" "$VIEWER" <<'EOF'
import importlib.util, os, sys
root, tmp, menubar, port, viewer = sys.argv[1:6]
spec = importlib.util.spec_from_file_location("build_deb", os.path.join(root, "packaging", "tunnel", "build-deb.py"))
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)
build.HERE = os.path.join(tmp, "tunnel")
with open(os.path.join(root, "packaging", "tunnel", "LICENSES.txt"), "rb") as f, open(os.path.join(build.HERE, "LICENSES.txt"), "wb") as g:
    g.write(f.read())
for arch in ("amd64", "arm64"):
    os.replace(build.deb(arch, "0.0.1"), os.path.join(menubar, "ai-worker-tunnel_%s.deb" % arch))
sys.path.insert(0, os.path.join(root, "server"))
from board import packages
packages.MENUBAR_DIR = menubar
# the staff installer as packaging/build-plugin-deb.py makes it, with only its company.json: the board is the fake server below
# bộ cài nhân viên như packaging/build-plugin-deb.py dựng, chỉ có company.json: bảng là máy chủ giả bên dưới
company = ('{"sharing": {"enabled": true, "webhook": "http://127.0.0.1:%s", "ingestKey": "test"}}' % port).encode()
control = (b"Package: ai-worker\nVersion: 0.0.1\nArchitecture: all\nMaintainer: AI Worker <noreply@localhost>\nDepends: bash, curl\n"
           b"Installed-Size: 1\nDescription: AI Worker installer\n test\n")
# its postinst and Viewer files as packaging/build-plugin-deb.py writes them
# postinst và các file Viewer như packaging/build-plugin-deb.py ghi
spec = importlib.util.spec_from_file_location("build_plugin_deb", os.path.join(root, "packaging", "build-plugin-deb.py"))
plugin_deb = importlib.util.module_from_spec(spec)
spec.loader.exec_module(plugin_deb)
data = [("opt/ai-worker/setup/ai-worker/web/company.json", company, 0o644)]
for n in sorted(os.listdir(viewer)) if viewer else []:
    with open(os.path.join(viewer, n), "rb") as f:
        data.append(("opt/ai-worker/setup/viewer/" + n, f.read(), 0o755 if n.endswith(".sh") else 0o644))
plugin = packages._ar([("debian-binary", b"2.0\n"),
                       ("control.tar.gz", packages._tar_gz([("control", control, 0o644), ("postinst", plugin_deb.POSTINST.encode(), 0o755)])),
                       ("data.tar.gz", packages._tar_gz(data))])
with open(os.path.join(menubar, "AI-Worker-Plugin.deb"), "wb") as f:
    f.write(plugin)
lines = {"privateKey": "QUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUE=", "address": "10.99.0.200/32",
         "serverKey": "QkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkE=", "endpoint": "198.51.100.7:51820", "allowedIPs": "198.51.100.7/32",
         "keepalive": 25}
with open(os.path.join(tmp, "staff.deb"), "wb") as f:
    f.write(packages.plugin_deb_tunnel(lines, {"server": "board.example.com:21116", "key": "QkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkE="}))
EOF
[ -s "$TMP/staff.deb" ] && check ok "the server makes the staff package" || { check no "the server makes the staff package"; exit 1; }

# the board: a server that writes down each request it gets
# bảng: một máy chủ ghi lại mỗi yêu cầu nó nhận
python3 - "$PORT" "$TMP/board.log" <<'EOF' &
import http.server, sys
log = sys.argv[2]
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length") or 0))
        with open(log, "a") as f:
            f.write("POST %s\n" % self.path)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"{}")
    def log_message(self, *a):
        pass
http.server.HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
EOF
BOARD=$!
trap 'kill $BOARD 2>/dev/null; userdel -r aiwstaff >/dev/null 2>&1' EXIT

timeout 600 env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq -o DPkg::Lock::Timeout=120 --no-install-recommends "$TMP/staff.deb" > "$TMP/apt.log" 2>&1 \
  && check ok "apt installs it" || { check no "apt installs it"; tail -20 "$TMP/apt.log"; }
systemctl is-active --quiet ai-worker-tunnel.service && check ok "the Tunnel service runs" || { check no "the Tunnel service runs"; journalctl -u ai-worker-tunnel -n 20 --no-pager; }
[ "$(stat -c %a /var/lib/ai-worker-tunnel/tunnel.conf 2>/dev/null)" = 600 ] && check ok "the key is readable by root only" || check no "the key is readable by root only"
[ "$(stat -c %a /run/ai-worker-tunnel.sock 2>/dev/null)" = 666 ] && check ok "every account may knock on the socket" || check no "every account may knock on the socket"
for _ in $(seq 1 20); do ip -4 addr | grep -q 10.99.0.200 && break; sleep 0.5; done
ip -4 addr | grep -q "10.99.0.200" && check ok "Tunnel is on with the computer's address" || check no "Tunnel is on with the computer's address"
ip route get 198.51.100.7 | grep -q "dev aiw0" && check ok "the board's address goes through Tunnel" \
  || check no "the board's address goes through Tunnel: $(ip route get 198.51.100.7)"

# a person who is not an admin of the computer
# một người không phải quản trị máy
useradd -m aiwstaff
st=$(sudo -u aiwstaff /usr/bin/aiw-tunnel status 2>&1)
case "$st" in *'"configured":true'*'"on":true'* | *'"on":true'*'"configured":true'*) check ok "a person reads that Tunnel is on" ;; *) check no "a person reads that Tunnel is on: $st" ;; esac
off=$(sudo -u aiwstaff /usr/bin/aiw-tunnel off 2>&1)
case "$off" in *"stays on"*) check ok "a person cannot turn it off" ;; *) check no "a person cannot turn it off: $off" ;; esac
ip -4 addr | grep -q "10.99.0.200" && check ok "it is still on after that" || check no "it is still on after that"
on=$(sudo -u aiwstaff /usr/bin/aiw-tunnel on 2>&1)
case "$on" in *'"on":true'*) check ok "a person may turn it on" ;; *) check no "a person may turn it on: $on" ;; esac

# the Viewer: postinst wrote the role file with the server's ID server and key; the setup window's step (install-linux.sh, through
# pkexec on a desktop) installs the package and its service, with no original name in what it installs
# Viewer: postinst đã ghi file vai trò với máy chủ ID và khoá của máy chủ; bước của cửa sổ thiết lập (install-linux.sh, qua pkexec trên
# máy có màn hình) cài gói và dịch vụ của nó, không có tên gốc trong những gì nó cài
if [ -n "$VIEWER" ]; then
  role=$(cat /etc/ai-worker-viewer/ai-worker-viewer.json 2>/dev/null)
  [ "$role" = '{"role":"staff","server":"board.example.com:21116","key":"QkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkE="}' ] \
    && [ "$(stat -c %a /etc/ai-worker-viewer/ai-worker-viewer.json)" = 644 ] && check ok "postinst writes the staff role file from the server" \
    || check no "postinst writes the staff role file from the server: $role"
  timeout 900 bash /opt/ai-worker/setup/viewer/install-linux.sh > "$TMP/viewer.log" 2>&1 \
    && dpkg-query -W ai-worker-viewer >/dev/null 2>&1 && check ok "install-linux.sh installs the Viewer" \
    || { check no "install-linux.sh installs the Viewer"; tail -20 "$TMP/viewer.log"; }
  [ -x /usr/bin/aiworkerviewer ] && systemctl is-enabled --quiet aiworkerviewer.service && check ok "the Viewer and its service are set up" \
    || check no "the Viewer and its service are set up"
  missing=$(ldd /usr/share/aiworkerviewer/aiworkerviewer /usr/share/aiworkerviewer/lib/libaiworkerviewer.so 2>&1 | grep -E 'not found|No such file' | sort -u)
  [ -f /usr/share/aiworkerviewer/lib/libaiworkerviewer.so ] && [ -z "$missing" ] && check ok "every library the Viewer needs is on the computer" || check no "libraries the Viewer needs: $missing"
  seen=$(dpkg -L ai-worker-viewer | grep -i rustdesk; systemctl list-unit-files | grep -i rustdesk)
  [ -z "$seen" ] && check ok "no original name in what the Viewer installs" || check no "original name in what the Viewer installs: $seen"
  # an admin's role file stays as it is, even when the plugin is set up again
  # file vai trò của quản trị giữ nguyên, kể cả khi cài lại plugin
  printf '{"role":"admin","server":"board.example.com","key":"QkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkE="}\n' > /etc/ai-worker-viewer/ai-worker-viewer.json
  bash /opt/ai-worker/setup/viewer/install-linux.sh --role-only
  grep -q '"role":"admin"' /etc/ai-worker-viewer/ai-worker-viewer.json && check ok "an admin's role file is left as it is" || check no "an admin's role file is left as it is"
  timeout 300 apt-get purge -y -qq -o DPkg::Lock::Timeout=120 ai-worker-viewer > /dev/null 2>&1
  ! systemctl list-unit-files | grep -q aiworkerviewer && [ ! -e /usr/bin/aiworkerviewer ] && check ok "apt removes the Viewer and its service" \
    || check no "apt removes the Viewer and its service"
  rm -rf /etc/ai-worker-viewer
fi

timeout 300 apt-get remove -y -qq -o DPkg::Lock::Timeout=120 ai-worker > /dev/null 2>&1
grep -qx "POST /ingest/leave" "$TMP/board.log" 2>/dev/null && check ok "removing it tells the board the computer leaves" || check no "removing it tells the board the computer leaves"
! systemctl is-active --quiet ai-worker-tunnel.service && [ ! -e /lib/systemd/system/ai-worker-tunnel.service ] && check ok "the service is gone" || check no "the service is gone"
[ ! -e /var/lib/ai-worker-tunnel/tunnel.conf ] && check ok "the key is gone" || check no "the key is gone"
! ip -4 addr | grep -q "10.99.0.200" && check ok "the card is gone" || check no "the card is gone"
exit $fail
