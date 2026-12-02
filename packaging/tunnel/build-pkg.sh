#!/bin/bash
# Builds dist/AI-Worker-tunnel-<version>.pkg: the program for Apple silicon and Intel, the background service, and uninstall.sh.
# Đóng gói dist/AI-Worker-tunnel-<số bản>.pkg: chương trình cho Mac chip Apple lẫn Intel, dịch vụ nền, và uninstall.sh.
# Without an Apple Developer ID the package is not signed: the first open asks for Open Anyway in System Settings > Privacy & Security.
# With one, set SIGN_INSTALLER_IDENTITY="Developer ID Installer: ..." (and still notarize it: not done here).
# Không có Apple Developer ID thì gói không được ký: lần mở đầu phải bấm Open Anyway trong System Settings > Privacy & Security.
# Có thì đặt SIGN_INSTALLER_IDENTITY="Developer ID Installer: ..." (vẫn còn bước notarize: chưa làm ở đây).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE"
VERSION="$(tr -d '[:space:]' < VERSION)"
bash build.sh "$VERSION"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
# the payload is only the tunnel's own folder: system folders such as /Library are never part of it, so their owners and
# permissions are left as they are; postinstall copies the service file into /Library/LaunchDaemons
# gói chỉ chứa thư mục riêng của đường hầm: thư mục hệ thống như /Library không nằm trong gói, nên chủ và quyền của chúng giữ nguyên;
# postinstall chép file dịch vụ vào /Library/LaunchDaemons
ROOT="$BUILD/root"
mkdir -p "$ROOT"
# LICENSES.txt: the licenses of the Go libraries built into aiw-tunnel (wireguard-go and golang.org/x), which must travel with it
# LICENSES.txt: giấy phép của các thư viện Go dựng vào aiw-tunnel (wireguard-go và golang.org/x), bắt buộc đi kèm chương trình
cp dist/aiw-tunnel uninstall.sh pkg/com.ai-worker.tunnel.plist LICENSES.txt "$ROOT/"
chmod 755 "$ROOT" "$ROOT/aiw-tunnel" "$ROOT/uninstall.sh"
chmod 644 "$ROOT/com.ai-worker.tunnel.plist" "$ROOT/LICENSES.txt"
OUT="dist/AI-Worker-tunnel-$VERSION.pkg"
# the component package, then the installer around it with its title and its pages
# gói thành phần, rồi trình cài bao quanh với tiêu đề và các trang của nó
pkgbuild --quiet --root "$ROOT" --scripts pkg/scripts --identifier com.ai-worker.tunnel --version "$VERSION" \
  --install-location "/Library/Application Support/AI Worker Tunnel" --ownership recommended "$BUILD/tunnel.pkg"
sed "s/__VERSION__/$VERSION/" pkg/distribution.xml > "$BUILD/distribution.xml"
SIGN=()
[ -n "${SIGN_INSTALLER_IDENTITY:-}" ] && SIGN=(--sign "$SIGN_INSTALLER_IDENTITY")
productbuild --quiet --distribution "$BUILD/distribution.xml" --resources pkg/resources --package-path "$BUILD" "${SIGN[@]+"${SIGN[@]}"}" "$OUT"
shasum -a 256 "$OUT"
echo "Done: $HERE/$OUT"
# the server hands it out from Admin (Menu bar icon > Download for macOS) once server/ is copied over
# máy chủ cho tải ở trang Quản trị (Biểu tượng thanh menu > Tải cho macOS) sau khi chép server/ lên
cp "$OUT" "$HERE/../../server/menubar/AI-Worker-tunnel.pkg"
echo "Copied to server/menubar/AI-Worker-tunnel.pkg"
