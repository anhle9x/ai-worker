#!/bin/bash
# Checks the staff installers the board hands out before they go to the server: every part each one must carry is really inside, and
# nothing from the build computer came along. Usage: check-staff-installers.sh <AI-Worker-Plugin-Mac.zip> <AI-Worker-Plugin.deb>
# Kiểm các bộ cài nhân viên bảng nhóm phát ra trước khi đưa lên máy chủ: mọi phần mỗi bộ phải có đều thật sự nằm bên trong, và không có
# gì của máy dựng lọt vào. Cách dùng: check-staff-installers.sh <AI-Worker-Plugin-Mac.zip> <AI-Worker-Plugin.deb>
set -u
ZIP="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; DEB="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
HERE="$(cd "$(dirname "$0")" && pwd)"
TUNNEL_VERSION=$(tr -d '[:space:]' < "$HERE/tunnel/VERSION")
MAC_APP_VERSION=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["mac"])' "$HERE/../server/menubar/app-versions.json")
BAD=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; BAD=1; }
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

# Mac: the installer app with Tunnel, the Viewer, the staff menu bar app and the place for one computer's Tunnel lines
# Mac: app cài với Tunnel, Viewer, app thanh menu nhân viên và chỗ cho các dòng Tunnel của một máy
mkdir "$T/mac" && unzip -q "$ZIP" -d "$T/mac" || bad "Mac zip opens"
APP=$(find "$T/mac" -maxdepth 2 -name 'Install AI Worker.app' | head -1)
S="$APP/Contents/Resources/setup"
[ -d "$APP" ] && ok "Mac: Install AI Worker.app" || bad "Mac: Install AI Worker.app"
codesign --verify --strict --deep "$APP" 2>/dev/null && ok "Mac: seal valid" || bad "Mac: seal valid"
[ "$("$S/tunnel/aiw-tunnel" version 2>/dev/null)" = "$TUNNEL_VERSION" ] && ok "Mac: Tunnel $TUNNEL_VERSION" || bad "Mac: Tunnel $TUNNEL_VERSION"
for f in install-staff.sh uninstall.sh com.ai-worker.tunnel.plist com.ai-worker.tunnel-update.plist LICENSES.txt; do [ -s "$S/tunnel/$f" ] && ok "Mac: tunnel/$f" || bad "Mac: tunnel/$f"; done
[ "$(head -c 16 "$S/tunnel.conf" 2>/dev/null)" = AIWORKER-TUNNEL- ] && [ "$(wc -c < "$S/tunnel.conf" | tr -d ' ')" = 1024 ] && ok "Mac: place for the Tunnel lines" || bad "Mac: place for the Tunnel lines"
for arch in arm64 x86_64; do
  if [ -s "$S/viewer/AI-Worker-Viewer-$arch.pkg" ] && pkgutil --payload-files "$S/viewer/AI-Worker-Viewer-$arch.pkg" | grep -q 'AIWorkerViewer.app$'; then ok "Mac: Viewer ($arch)"
  else bad "Mac: Viewer ($arch)"; fi
done
MB=$(find "$S/menubar" -maxdepth 1 -name '*.app' 2>/dev/null | head -1)
if [ -n "$MB" ] && [ "$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["version"])' "$MB/Contents/Resources/config.json")" = "$MAC_APP_VERSION" ] &&
   strings "$MB/Contents/MacOS/"* | grep -q turnTunnelOn; then ok "Mac: menu bar app $MAC_APP_VERSION with the staff menu"; else bad "Mac: menu bar app $MAC_APP_VERSION with the staff menu"; fi
[ -s "$S/ai-worker/web/company.json" ] && ok "Mac: company settings" || bad "Mac: company settings"
# the Vietnamese words of the setup window: the same file as packaging/setup-strings.vi.json (docs/SETUP-WINDOW.md)
# chữ tiếng Việt của cửa sổ cài: đúng file packaging/setup-strings.vi.json (docs/SETUP-WINDOW.vi.md)
cmp -s "$APP/Contents/Resources/setup-strings.vi.json" "$HERE/setup-strings.vi.json" && ok "Mac: setup window words" || bad "Mac: setup window words (setup-strings.vi.json)"
# the window: once packaging/setup-shell-lock.json pins a shell, the app runs it (both chips) with the pages of packaging/setup-ui, and
# keeps the Swift window as Installer-classic
# cửa sổ: khi packaging/setup-shell-lock.json đã ghim vỏ, app chạy vỏ đó (cả hai loại chip) với các trang của packaging/setup-ui, và
# giữ cửa sổ Swift dưới tên Installer-classic
# (signing changes the shell's bytes: the app says which pinned file it took, in Resources/setup-shell.lock)
# (ký app làm đổi byte của vỏ: app ghi nó đã lấy file ghim nào, trong Resources/setup-shell.lock)
SHELL_PIN=$(python3 -c 'import json, sys; l = json.load(open(sys.argv[1])); f = l["files"]["macos-universal"]; print((l["tag"] + " " + f["sha256"]) if f["sha256"] else "")' "$HERE/setup-shell-lock.json")
if [ -n "$SHELL_PIN" ]; then
  [ "$(cat "$APP/Contents/Resources/setup-shell.lock" 2>/dev/null)" = "$SHELL_PIN" ] && strings "$APP/Contents/MacOS/Installer" | grep -q 'the setup window could not start' &&
    ok "Mac: setup window shell as pinned" || bad "Mac: setup window shell as pinned (macos-universal in packaging/setup-shell-lock.json)"
  for f in Installer Installer-classic; do
    case "$(lipo -archs "$APP/Contents/MacOS/$f" 2>/dev/null)" in *arm64*x86_64*|*x86_64*arm64*) ok "Mac: $f for both chips" ;; *) bad "Mac: $f for both chips" ;; esac
  done
  for f in index.html style.css logic.js app.js setup-strings.vi.json; do
    src="$HERE/setup-ui/$f"; [ "$f" = setup-strings.vi.json ] && src="$HERE/setup-strings.vi.json"
    cmp -s "$APP/Contents/Resources/ui/$f" "$src" && ok "Mac: setup page $f" || bad "Mac: setup page $f"
  done
fi

# Ubuntu: the plugin package the board puts Tunnel into (board/packages.py plugin_deb_tunnel)
# Ubuntu: gói plugin mà bảng ghép Tunnel vào (board/packages.py plugin_deb_tunnel)
mkdir -p "$T/deb/d" && (cd "$T/deb" && ar x "$DEB" && tar -xf data.tar.* -C d) || bad "Ubuntu deb opens"
L="$T/deb/d/opt/ai-worker/setup"
grep -q 'switching"] and not on)' "$L/menubar-linux/ai-worker-indicator.py" 2>/dev/null && ok "Ubuntu: indicator with the staff menu" || bad "Ubuntu: indicator with the staff menu"
[ -s "$L/ai-worker/web/company.json" ] && ok "Ubuntu: company settings" || bad "Ubuntu: company settings"
[ -s "$L/setup-window.py" ] && cmp -s "$L/setup-strings.vi.json" "$HERE/setup-strings.vi.json" && ok "Ubuntu: setup window and its words" || bad "Ubuntu: setup window and its words (setup-window.py, setup-strings.vi.json)"
# the new window: the shells packaging/setup-shell-lock.json pins, both chips, byte for byte, with the pages of packaging/setup-ui
# cửa sổ mới: các vỏ mà packaging/setup-shell-lock.json ghim, cả hai loại chip, đúng từng byte, cùng các trang của packaging/setup-ui
for chip in amd64 arm64; do
  PIN=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["files"]["linux-" + sys.argv[2]]["sha256"])' "$HERE/setup-shell-lock.json" "$chip")
  [ -n "$PIN" ] || continue
  if command -v sha256sum >/dev/null 2>&1; then GOT=$(sha256sum "$L/ai-worker-setup-linux-$chip" 2>/dev/null | cut -d' ' -f1)
  else GOT=$(shasum -a 256 "$L/ai-worker-setup-linux-$chip" 2>/dev/null | cut -d' ' -f1); fi
  [ "$GOT" = "$PIN" ] && [ -x "$L/ai-worker-setup-linux-$chip" ] && ok "Ubuntu: setup window shell for $chip as pinned" ||
    bad "Ubuntu: setup window shell for $chip as pinned (linux-$chip in packaging/setup-shell-lock.json)"
  SHELL_SEEN=1
done
if [ -n "${SHELL_SEEN:-}" ]; then
  for f in index.html style.css logic.js app.js setup-strings.vi.json; do
    src="$HERE/setup-ui/$f"; [ "$f" = setup-strings.vi.json ] && src="$HERE/setup-strings.vi.json"
    cmp -s "$L/ui/$f" "$src" && ok "Ubuntu: setup page $f" || bad "Ubuntu: setup page $f"
  done
  [ ! -e "$L/ai-worker-setup.exe" ] && ok "Ubuntu: no Windows setup window" || bad "Ubuntu: the Windows setup window came along"
fi
# the Viewer: the package packaging/viewer-lock.json pins (linux-deb), whole, with only AI Worker names; the staff role file with the ID
# server and key; install-linux.sh; and the plugin's postinst that writes the role file
# Viewer: đúng gói packaging/viewer-lock.json ghim (linux-deb), nguyên vẹn, chỉ mang tên AI Worker; file vai trò staff có máy chủ ID và
# khoá; install-linux.sh; và postinst của plugin ghi file vai trò
V="$L/viewer/ai-worker-viewer-amd64.deb"
PIN=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["files"]["linux-deb"]["sha256"])' "$HERE/viewer-lock.json")
if command -v sha256sum >/dev/null 2>&1; then GOT=$(sha256sum "$V" 2>/dev/null | cut -d' ' -f1); else GOT=$(shasum -a 256 "$V" 2>/dev/null | cut -d' ' -f1); fi
[ -n "$PIN" ] && [ "$GOT" = "$PIN" ] && ok "Ubuntu: Viewer package as pinned" || bad "Ubuntu: Viewer package as pinned (linux-deb in packaging/viewer-lock.json)"
mkdir -p "$T/viewer/d" && (cd "$T/viewer" && ar x "$V" 2>/dev/null && tar -xf data.tar.* -C d 2>/dev/null && tar -xf control.tar.* 2>/dev/null)
grep -qx 'Package: ai-worker-viewer' "$T/viewer/control" 2>/dev/null && ok "Ubuntu: Viewer package name" || bad "Ubuntu: Viewer package name"
for f in usr/share/aiworkerviewer/aiworkerviewer usr/share/aiworkerviewer/lib/libaiworkerviewer.so usr/share/aiworkerviewer/files/systemd/aiworkerviewer.service; do
  [ -s "$T/viewer/d/$f" ] && ok "Ubuntu: Viewer /$f" || bad "Ubuntu: Viewer /$f"
done
grep -q 'aiworkerviewer' "$T/viewer/postinst" 2>/dev/null && ok "Ubuntu: Viewer starts its service" || bad "Ubuntu: Viewer starts its service"
seen=$( (cd "$T/viewer" && find d -print; cat control postinst prerm postrm preinst 2>/dev/null) | grep -i -m3 'rustdesk')
[ -z "$seen" ] && ok "Ubuntu: no original name in the Viewer's files and scripts" || bad "Ubuntu: original name in the Viewer: $seen"
python3 - "$L/viewer/ai-worker-viewer.json" <<'PYEOF' && ok "Ubuntu: Viewer role file (staff, ID server, key)" || bad "Ubuntu: Viewer role file (staff, ID server, key)"
import json, re, sys
v = json.load(open(sys.argv[1]))
ok = v.get("role") == "staff" and re.fullmatch(r"[A-Za-z0-9.\-]{1,253}(:[0-9]{1,5})?", v.get("server", "")) and re.fullmatch(r"[A-Za-z0-9+/]{43}=", v.get("key", ""))
sys.exit(0 if ok else 1)
PYEOF
[ -s "$L/viewer/install-linux.sh" ] && ok "Ubuntu: viewer/install-linux.sh" || bad "Ubuntu: viewer/install-linux.sh"
(cd "$T/deb" && tar -xf control.tar.* ./postinst 2>/dev/null || tar -xf control.tar.* postinst) 2>/dev/null
grep -q 'viewer/install-linux.sh --role-only' "$T/deb/postinst" 2>/dev/null && ok "Ubuntu: postinst writes the Viewer role file" || bad "Ubuntu: postinst writes the Viewer role file"

# the Ubuntu Tunnel packages the board puts into the .deb are this Tunnel version: build-deb.py is run again whenever VERSION changes
# các gói Tunnel cho Ubuntu mà bảng ghép vào .deb đúng số bản Tunnel này: mỗi lần VERSION đổi phải chạy lại build-deb.py
for arch in amd64 arm64; do
  have=$(python3 - "$HERE/../server/menubar/ai-worker-tunnel_$arch.deb" <<'PYEOF' 2>/dev/null
import io, sys, tarfile
data = open(sys.argv[1], "rb").read()
pos = 8
while pos + 60 <= len(data):
    name, size = data[pos:pos + 16].decode().strip().rstrip("/"), int(data[pos + 48:pos + 58])
    if name.startswith("control.tar"):
        with tarfile.open(fileobj=io.BytesIO(data[pos + 60:pos + 60 + size])) as t:
            for m in t.getmembers():
                if m.name.lstrip("./") == "control":
                    for line in t.extractfile(m).read().decode().splitlines():
                        if line.startswith("Version:"):
                            print(line.split(":", 1)[1].strip())
    pos += 60 + size + size % 2
PYEOF
)
  [ "$have" = "$TUNNEL_VERSION" ] && ok "Ubuntu ($arch): Tunnel $TUNNEL_VERSION" || bad "Ubuntu ($arch): Tunnel $TUNNEL_VERSION, found ${have:-none} (python3 packaging/tunnel/build-deb.py)"
done

# the Viewer update key compiled into each Tunnel the staff installers carry (packaging/tunnel/viewer-signers.sh): without it the computers
# never take a newer Viewer. The Ubuntu Tunnel comes from the ai-worker-tunnel packages the board puts into the .deb
# khoá cập nhật Viewer biên dịch vào mỗi Tunnel mà bộ cài nhân viên mang (packaging/tunnel/viewer-signers.sh): thiếu nó thì máy không
# bao giờ nhận Viewer mới hơn. Tunnel cho Ubuntu lấy từ các gói ai-worker-tunnel mà bảng ghép vào .deb
VKEY=$(bash "$HERE/tunnel/viewer-signers.sh" 2>/dev/null | cut -d';' -f1 | cut -d' ' -f2)
if [ -z "$VKEY" ]; then
  bad "Viewer update key (~/.ai-worker-keys/viewer-update-signers, see packaging/sign-viewer-updates.sh)"
else
  LC_ALL=C grep -aqF "$VKEY" "$S/tunnel/aiw-tunnel" 2>/dev/null && ok "Mac: Tunnel takes Viewer updates" || bad "Mac: Tunnel takes Viewer updates (rebuild it with the key)"
  for arch in amd64 arm64; do
    python3 - "$HERE/../server/menubar/ai-worker-tunnel_$arch.deb" "$VKEY" <<'PYEOF' && ok "Ubuntu ($arch): Tunnel takes Viewer updates" || bad "Ubuntu ($arch): Tunnel takes Viewer updates (rebuild it with the key)"
import io, sys, tarfile
data = open(sys.argv[1], "rb").read()
pos, found = 8, False
while pos + 60 <= len(data):
    name, size = data[pos:pos + 16].decode().strip().rstrip("/"), int(data[pos + 48:pos + 58])
    if name.startswith("data.tar"):
        with tarfile.open(fileobj=io.BytesIO(data[pos + 60:pos + 60 + size])) as t:
            for m in t.getmembers():
                if m.name.lstrip("./") == "usr/lib/ai-worker-tunnel/aiw-tunnel":
                    found = sys.argv[2].encode() in t.extractfile(m).read()
    pos += 60 + size + size % 2
sys.exit(0 if found else 1)
PYEOF
  done
fi

# nothing of the build computer: editor, cache and agent folders
# không có gì của máy dựng: thư mục của trình soạn, bộ nhớ đệm và trợ lý
for d in "$S/ai-worker" "$L/ai-worker"; do
  junk=$(find "$d" \( -name .claude -o -name .ruff_cache -o -name __pycache__ -o -name .DS_Store -o -path '*/.claude-plugin/types' \) 2>/dev/null | head -3)
  [ -z "$junk" ] && ok "nothing from the build computer in ${d#$T/}" || bad "build computer files: ${junk//$T\//}"
done
exit $BAD
