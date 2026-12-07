#!/bin/bash
# Builds dist/AI-Worker-tunnel-<version>.pkg: the program for Apple silicon and Intel, the background service, and uninstall.sh.
# When the menu bar app is built (server/menubar/macos-app/dist/AI Worker.app, or the app given as $1), it also builds the one
# installer for admins and managers: dist/AI-Worker.pkg at the top of the repo, with the app and Tunnel together.
# Đóng gói dist/AI-Worker-tunnel-<số bản>.pkg: chương trình cho Mac chip Apple lẫn Intel, dịch vụ nền, và uninstall.sh.
# Khi app thanh menu đã dựng (server/menubar/macos-app/dist/AI Worker.app, hoặc app truyền vào ở $1), dựng thêm bộ cài duy nhất cho
# quản trị và quản lý: dist/AI-Worker.pkg ở gốc repo, gồm cả app lẫn Tunnel.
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

# The menu bar app and remote access in one installer: the app goes to /Applications (or over the copy already there), the
# service is installed switched off and runs only once the Admin page invites this Mac
# App thanh menu và truy cập từ xa trong một bộ cài: app vào /Applications (hoặc đè lên bản đã có), dịch vụ được cài ở trạng
# thái tắt và chỉ chạy khi trang Quản trị mời máy Mac này
APP="${1:-$HERE/../../server/menubar/macos-app/dist/AI Worker.app}"
if [ -d "$APP" ]; then
  APP_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
  # postinstall gives the app to the person at the screen, so its own updates can replace it
  # postinstall giao app cho người đang ở màn hình, để app tự cập nhật thay được chính nó
  pkgbuild --quiet --component "$APP" --install-location /Applications --scripts pkg/scripts-app --identifier com.ai-worker.menubar \
    --version "$APP_VERSION" "$BUILD/app.pkg"
  # "Open AI Worker when done" in the installer: a package with no files, only a script that opens the app
  # ô "Mở AI Worker sau khi cài" trong bộ cài: gói không có tệp, chỉ có một script mở app
  pkgbuild --quiet --nopayload --scripts pkg/scripts-open --identifier com.ai-worker.open --version "$APP_VERSION" "$BUILD/open.pkg"
  sed -e "s/__VERSION__/$VERSION/" -e "s/__APP_VERSION__/$APP_VERSION/" pkg/distribution-menubar.xml > "$BUILD/distribution-menubar.xml"
  # AI Worker Viewer for admins and managers (control staff computers; its MCP server for the AI tools): part of this installer when
  # VIEWER_SERVER / VIEWER_KEY name the team's ID server. VIEWER_APP names the built AIWorkerViewer.app; without it the Mac build
  # packaging/viewer-lock.json pins is fetched and checked. A Mac of the other kind (Apple silicon or Intel) skips this part.
  # Without the settings or a build: left out.
  # AI Worker Viewer cho quản trị và quản lý (điều khiển máy nhân viên; máy chủ MCP cho các công cụ AI): nằm trong bộ cài này khi
  # VIEWER_SERVER / VIEWER_KEY là máy chủ ID của nhóm. VIEWER_APP trỏ tới AIWorkerViewer.app đã dựng; không có thì tải và kiểm bản
  # Mac mà packaging/viewer-lock.json ghim. Máy Mac khác loại (chip Apple hay Intel) bỏ qua phần này. Thiếu cài đặt hay bản dựng thì bỏ qua.
  VIEWER_SRC="${VIEWER_APP:-}"
  if [ -z "$VIEWER_SRC" ] && [ -n "${VIEWER_SERVER:-}" ] && [ -n "${VIEWER_KEY:-}" ]; then
    for VIEWER_PIN in mac-arm64 mac-x64; do
      if bash "$HERE/../fetch-viewer.sh" "$VIEWER_PIN" "$BUILD/viewer.dmg" 2>/dev/null; then
        mkdir -p "$BUILD/mnt" "$BUILD/viewer-app"
        if hdiutil attach -quiet -nobrowse -readonly -mountpoint "$BUILD/mnt" "$BUILD/viewer.dmg"; then
          ditto "$BUILD/mnt/AIWorkerViewer.app" "$BUILD/viewer-app/AIWorkerViewer.app" && VIEWER_SRC="$BUILD/viewer-app/AIWorkerViewer.app"
          hdiutil detach -quiet "$BUILD/mnt" || true
        fi
        rm -f "$BUILD/viewer.dmg"
        break
      fi
    done
  fi
  if [ -n "$VIEWER_SRC" ]; then
    bash "$HERE/../viewer/build-mac-pkg.sh" admin "$VIEWER_SRC" "$BUILD/viewer.pkg"
    VIEWER_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$VIEWER_SRC/Contents/Info.plist")
    # the Macs the build runs on: both kinds for a universal app, else only its own kind
    # máy Mac bản dựng chạy được: cả hai loại với app universal, không thì chỉ loại của nó
    VIEWER_ARCHS=$(lipo -archs "$VIEWER_SRC/Contents/MacOS/AIWorkerViewer")
    case " $VIEWER_ARCHS " in
      *" arm64 "*" x86_64 "*|*" x86_64 "*" arm64 "*) VIEWER_FITS="true" ;;
      *" arm64 "*) VIEWER_FITS="system.sysctl('hw.optional.arm64') == 1" ;;
      *) VIEWER_FITS="system.sysctl('hw.optional.arm64') != 1" ;;
    esac
    sed -i '' -e 's/<!--VIEWER //' -e 's/ VIEWER-->//' -e "s/__VIEWER_VERSION__/$VIEWER_VERSION/" \
      -e "s/__VIEWER_FITS__/$VIEWER_FITS/" "$BUILD/distribution-menubar.xml"
    echo "With AI Worker Viewer $VIEWER_VERSION ($VIEWER_ARCHS)"
  else
    echo "Without AI Worker Viewer (set VIEWER_SERVER and VIEWER_KEY, and VIEWER_APP or a Mac pin in packaging/viewer-lock.json)"
  fi
  # the server offers it from next to MENUBAR_MAC_APP (on the company server /opt/ai-worker-mac/AI-Worker.pkg)
  # máy chủ phát nó từ cạnh MENUBAR_MAC_APP (trên máy chủ công ty là /opt/ai-worker-mac/AI-Worker.pkg)
  mkdir -p "$HERE/../../dist"
  BOTH="$(cd "$HERE/../../dist" && pwd)/AI-Worker.pkg"
  productbuild --quiet --distribution "$BUILD/distribution-menubar.xml" --resources pkg/resources-menubar --package-path "$BUILD" \
    "${SIGN[@]+"${SIGN[@]}"}" "$BOTH"
  shasum -a 256 "$BOTH"
  echo "Built the app with Tunnel: $BOTH"
else
  echo "No menu bar app at $APP: built remote access alone"
fi
