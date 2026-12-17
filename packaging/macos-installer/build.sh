#!/bin/bash
# Builds "Install AI Worker.app", the Mac installer with a window: bash build.sh <setup-folder> <out-folder> [file.dmg]
# Đóng gói "Install AI Worker.app", bộ cài có cửa sổ cho Mac: bash build.sh <thư-mục-setup> <thư-mục-ra> [file.dmg]
# packaging/build.sh calls it with the setup/ folder of the package, so the app carries the same plugin and company settings as the zip.
# packaging/build.sh gọi file này với thư mục setup/ của gói, nên app mang đúng plugin và thiết lập công ty như gói zip.
# Runs on a Mac with Apple's Command Line Tools (xcode-select --install); the people who install need nothing.
# Chạy trên máy Mac có Command Line Tools của Apple (xcode-select --install); người cài không cần gì cả.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SETUP="${1:-}"
OUT="${2:-}"
DMG="${3:-}"
[ -d "$SETUP/ai-worker" ] && [ -d "$SETUP/.claude-plugin" ] && [ -n "$OUT" ] || { echo "Usage: bash build.sh <setup-folder> <out-folder> [file.dmg]"; exit 1; }
command -v swiftc >/dev/null || { echo "Needs Apple's Command Line Tools: run xcode-select --install, then run this again."; exit 1; }
VERSION=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$SETUP/ai-worker/.claude-plugin/plugin.json" | head -1)
NAME="Install AI Worker"
APP="$OUT/$NAME.app"
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/setup"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT

# one program for both Apple silicon and Intel Macs, macOS 13 or newer
# một chương trình chạy cả Mac chip Apple lẫn Intel, macOS 13 trở lên
for arch in arm64 x86_64; do
  swiftc -O -target "$arch-apple-macos13.0" -o "$BUILD/app-$arch" "$HERE/main.swift" "$HERE/StepLines.swift"
done
lipo -create "$BUILD/app-arm64" "$BUILD/app-x86_64" -output "$APP/Contents/MacOS/Installer"

# The window: the setup shell that packaging/setup-shell-lock.json pins (github.com/anhle9x/ai-worker-setup-shell), showing the pages of
# packaging/setup-ui (docs/SETUP-WINDOW.md). The Swift window above stays next to it as Installer-classic: AIW_SETUP_WINDOW=classic
# opens it. AIW_SETUP_SHELL=<file> uses a shell built here; AIW_SETUP_SHELL=none, or no shell pinned, keeps the Swift window alone.
# Cửa sổ: vỏ cài mà packaging/setup-shell-lock.json ghim (github.com/anhle9x/ai-worker-setup-shell), hiện các trang của
# packaging/setup-ui (docs/SETUP-WINDOW.vi.md). Cửa sổ Swift ở trên ở lại bên cạnh dưới tên Installer-classic: AIW_SETUP_WINDOW=classic
# mở nó. AIW_SETUP_SHELL=<file> dùng vỏ dựng tại máy; AIW_SETUP_SHELL=none, hoặc chưa ghim vỏ, thì chỉ giữ cửa sổ Swift.
SHELL_BIN="${AIW_SETUP_SHELL:-}"
SHELL_FROM="a shell built here: $SHELL_BIN"
if [ -z "$SHELL_BIN" ]; then
  if bash "$HERE/../fetch-setup-shell.sh" macos-universal "$BUILD/setup-shell"; then
    SHELL_BIN="$BUILD/setup-shell"
    # signing below changes the file, so the app keeps which pinned file it was (its SHA-256 checked by the fetch)
    # bước ký bên dưới đổi file, nên app giữ lại nó là file đã ghim nào (SHA-256 đã kiểm lúc tải)
    SHELL_FROM=$(python3 -c 'import json, sys; l = json.load(open(sys.argv[1])); f = l["files"]["macos-universal"]; print(l["tag"], f["sha256"])' \
      "$HERE/../setup-shell-lock.json")
  else code=$?; [ "$code" -eq 3 ] || exit "$code"; fi
fi
if [ -n "$SHELL_BIN" ] && [ "$SHELL_BIN" != none ]; then
  mv "$APP/Contents/MacOS/Installer" "$APP/Contents/MacOS/Installer-classic"
  cp "$SHELL_BIN" "$APP/Contents/MacOS/Installer"
  chmod +x "$APP/Contents/MacOS/Installer"
  mkdir -p "$APP/Contents/Resources/ui"
  cp "$HERE/../setup-ui/index.html" "$HERE/../setup-ui/style.css" "$HERE/../setup-ui/logic.js" "$HERE/../setup-ui/app.js" \
    "$HERE/../setup-strings.vi.json" "$APP/Contents/Resources/ui/"
  echo "$SHELL_FROM" > "$APP/Contents/Resources/setup-shell.lock"
fi

# The plugin and only the Mac helper files go in the app, before signing: macOS runs a downloaded app from a random read-only folder, so it cannot use the setup/ next to it
# Plugin và chỉ các file phụ cho Mac vào app, trước khi ký: macOS chạy app tải về từ một thư mục ngẫu nhiên chỉ đọc, nên app không dùng được setup/ bên cạnh
cp -R "$SETUP/.claude-plugin" "$SETUP/ai-worker" "$APP/Contents/Resources/setup/"
for f in lang.sh install-steps.sh helpers.sh install-deps.sh merge-mcp.js check-network.sh install-desktop.sh install-cursor.sh ASK-NAME; do
  [ -f "$SETUP/$f" ] && cp "$SETUP/$f" "$APP/Contents/Resources/setup/"
done
[ -d "$SETUP/locate" ] && ditto "$SETUP/locate" "$APP/Contents/Resources/setup/locate"
[ -d "$SETUP/menubar" ] && ditto "$SETUP/menubar" "$APP/Contents/Resources/setup/menubar"
[ -d "$SETUP/viewer" ] && ditto "$SETUP/viewer" "$APP/Contents/Resources/setup/viewer"
# the Vietnamese words, shared with the Windows and Ubuntu windows
# chữ tiếng Việt, dùng chung với cửa sổ Windows và Ubuntu
cp "$HERE/../setup-strings.vi.json" "$APP/Contents/Resources/setup-strings.vi.json"
# Tunnel for staff Macs: the program (built from packaging/tunnel, for Apple silicon and Intel), its service file and the part that runs
# with the admin password, plus a file of fixed size the server fills with one computer's lines (board/packages.py plugin_mac_zip).
# Without Go and without a built program the app has no Tunnel, and no .zip is made for the server.
# Tunnel cho máy Mac nhân viên: chương trình (dựng từ packaging/tunnel, cho chip Apple lẫn Intel), file dịch vụ của nó và phần chạy bằng
# mật khẩu quản trị, kèm một file cỡ cố định mà máy chủ điền các dòng của một máy (board/packages.py plugin_mac_zip).
# Không có Go và chưa có chương trình dựng sẵn thì app không có Tunnel, và không tạo file .zip cho máy chủ.
# Only a company package (with a board) carries it.
# Chỉ gói công ty (có bảng) mới mang nó.
TUNNEL_SRC="$HERE/../tunnel"
TUNNEL=""
if grep -q '"webhook"[[:space:]]*:[[:space:]]*"http' "$SETUP/ai-worker/web/company.json" 2>/dev/null; then
  if command -v go >/dev/null 2>&1; then bash "$TUNNEL_SRC/build.sh" >/dev/null; fi
fi
if [ -x "$TUNNEL_SRC/dist/aiw-tunnel" ] && grep -q '"webhook"[[:space:]]*:[[:space:]]*"http' "$SETUP/ai-worker/web/company.json" 2>/dev/null; then
  TUNNEL="$APP/Contents/Resources/setup/tunnel"
  mkdir -p "$TUNNEL"
  cp "$TUNNEL_SRC/dist/aiw-tunnel" "$TUNNEL_SRC/install-staff.sh" "$TUNNEL_SRC/uninstall.sh" "$TUNNEL_SRC/LICENSES.txt" \
    "$TUNNEL_SRC/pkg/com.ai-worker.tunnel.plist" "$TUNNEL_SRC/pkg/com.ai-worker.tunnel-update.plist" "$TUNNEL/"
  # the same text as MAC_TUNNEL_PLACEHOLDER in server/board/packages.py: 1024 bytes
  # đúng chữ MAC_TUNNEL_PLACEHOLDER trong server/board/packages.py: 1024 byte
  printf 'AIWORKER-TUNNEL-%01008d' 0 > "$APP/Contents/Resources/setup/tunnel.conf"
fi

# the app's icon: the same outline G as the menu bar app
# biểu tượng của app: cùng chữ G viền như app thanh menu
ICONSET="$BUILD/AppIcon.iconset"
mkdir -p "$ICONSET"
for px in 16 32 128 256 512; do
  sips -z $px $px "$HERE/../../server/menubar/icons/app-icon.png" --out "$ICONSET/icon_${px}x${px}.png" >/dev/null
  sips -z $((px * 2)) $((px * 2)) "$HERE/../../server/menubar/icons/app-icon.png" --out "$ICONSET/icon_${px}x${px}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.ai-worker.installer</string>
<key>CFBundleName</key><string>$NAME</string>
<key>CFBundleDisplayName</key><string>$NAME</string>
<key>CFBundleExecutable</key><string>Installer</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOF

# ad-hoc signature: the first launch asks "Open Anyway" once; with an Apple Developer ID, set SIGN_IDENTITY to sign with it instead
# chữ ký tạm: lần mở đầu phải bấm "Open Anyway" một lần; có Apple Developer ID thì đặt SIGN_IDENTITY để ký bằng nó
# the Swift window next to the shell is code of its own: it is signed first, then the app around it
# cửa sổ Swift cạnh vỏ là mã riêng: ký nó trước, rồi tới app bao quanh
if [ -f "$APP/Contents/MacOS/Installer-classic" ]; then
  codesign --force --sign "${SIGN_IDENTITY:--}" --options runtime --timestamp=none "$APP/Contents/MacOS/Installer-classic"
fi
codesign --force --sign "${SIGN_IDENTITY:--}" --options runtime --timestamp=none "$APP"
codesign --verify --strict "$APP"
echo "Built: $APP"

[ -n "$DMG" ] || exit 0
# the same app zipped, for the server's "Download for Mac" with Tunnel: copy it to server/menubar/AI-Worker-Plugin-Mac.zip at a release
# cùng app đó nén zip, cho nút "Tải cho Mac" kèm Tunnel của máy chủ: chép thành server/menubar/AI-Worker-Plugin-Mac.zip khi phát hành
if [ -n "$TUNNEL" ]; then
  rm -f "${DMG%.dmg}.zip"
  ditto -c -k --norsrc --noextattr --keepParent "$APP" "${DMG%.dmg}.zip"
  echo "Built: ${DMG%.dmg}.zip"
fi
# the same app as a disk image: opening it shows only the installer, with the app's logo on the disk
# cùng app đó dạng ổ đĩa ảo: mở ra chỉ thấy bộ cài, ổ đĩa mang logo của app
STAGE="$BUILD/dmg"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/$NAME.app"
cp "$APP/Contents/Resources/AppIcon.icns" "$STAGE/.VolumeIcon.icns"
rm -f "$DMG"
hdiutil create -quiet -volname "AI Worker $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$BUILD/rw.dmg"
MNT="$BUILD/mnt"
mkdir -p "$MNT"
hdiutil attach -quiet -nobrowse -noverify -noautoopen -mountpoint "$MNT" "$BUILD/rw.dmg"
xattr -wx com.apple.FinderInfo "0000000000000000040000000000000000000000000000000000000000000000" "$MNT" || true
hdiutil detach -quiet "$MNT"
hdiutil convert -quiet "$BUILD/rw.dmg" -format UDZO -o "$DMG" -ov
echo "Built: $DMG"
