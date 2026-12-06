#!/bin/bash
# Build the part of an AI Worker installer that sets up AI Worker Viewer on a Mac: one component package with the app as built
# (its signature kept), the role file and the script that runs after the copy (mac-postinstall.sh).
# Dựng phần cài AI Worker Viewer trên Mac của một bộ cài AI Worker: một gói thành phần gồm app nguyên như đã dựng
# (giữ chữ ký), file vai trò và script chạy sau khi chép (mac-postinstall.sh).
#   VIEWER_SERVER=host[:port] VIEWER_KEY=<44 characters> bash packaging/viewer/build-mac-pkg.sh <staff|admin> <AIWorkerViewer.app> <out.pkg>
# staff: the computer can only be controlled. admin: it can only control, and the AI tools on it get the Viewer's MCP server.
# staff: máy chỉ bị điều khiển. admin: máy chỉ điều khiển, và các công cụ AI trên máy được biết máy chủ MCP của Viewer.
# It is never handed out by itself: packaging/build.sh puts it inside the staff installer, packaging/tunnel/build-pkg.sh inside AI-Worker.pkg.
# Gói này không bao giờ phát riêng: packaging/build.sh đặt nó trong bộ cài nhân viên, packaging/tunnel/build-pkg.sh đặt trong AI-Worker.pkg.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROLE="${1:?usage: build-mac-pkg.sh <staff|admin> <AIWorkerViewer.app> <out.pkg>}"
APP="${2:?usage: build-mac-pkg.sh <staff|admin> <AIWorkerViewer.app> <out.pkg>}"
OUT="${3:?usage: build-mac-pkg.sh <staff|admin> <AIWorkerViewer.app> <out.pkg>}"
case "$ROLE" in staff|admin) ;; *) echo "the role is staff or admin" >&2; exit 1 ;; esac
[ -x "$APP/Contents/MacOS/AIWorkerViewer" ] || { echo "$APP is not AI Worker Viewer" >&2; exit 1; }
[ "$(basename "$APP")" = AIWorkerViewer.app ] || { echo "the app must be named AIWorkerViewer.app (its service looks for that name)" >&2; exit 1; }
SERVER="${VIEWER_SERVER:-}"; KEY="${VIEWER_KEY:-}"
[[ "$SERVER" =~ ^[A-Za-z0-9.-]{1,253}(:[0-9]{1,5})?$ ]] || { echo "VIEWER_SERVER is needed: host or host:port" >&2; exit 1; }
[[ "$KEY" =~ ^[A-Za-z0-9+/]{43}=$ ]] || { echo "VIEWER_KEY is needed: the 44-character public key of the ID server" >&2; exit 1; }

BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
mkdir -p "$BUILD/root" "$BUILD/scripts"
ditto "$APP" "$BUILD/root/AIWorkerViewer.app"
codesign --verify --deep --strict "$BUILD/root/AIWorkerViewer.app" || { echo "the app's signature does not verify" >&2; exit 1; }
cp "$HERE/mac-postinstall.sh" "$BUILD/scripts/postinstall"
printf '{"role":"%s","server":"%s","key":"%s"}\n' "$ROLE" "$SERVER" "$KEY" > "$BUILD/scripts/role.json"
if [ "$ROLE" = admin ]; then cp "$HERE/register-mcp.sh" "$HERE/../merge-mcp.js" "$BUILD/scripts/"; fi
chmod 755 "$BUILD/scripts/postinstall"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
# always to /Applications: without this the installer would put it over a copy it finds anywhere else on the disk
# luôn vào /Applications: không có dòng này thì bộ cài sẽ đè lên một bản nó tìm thấy ở chỗ khác trên ổ
pkgbuild --quiet --analyze --root "$BUILD/root" "$BUILD/component.plist"
/usr/libexec/PlistBuddy -c "Set :0:BundleIsRelocatable false" "$BUILD/component.plist" 2>/dev/null \
  || /usr/libexec/PlistBuddy -c "Add :0:BundleIsRelocatable bool false" "$BUILD/component.plist"
# our builds keep the upstream version number, so the copy on the disk must never be "new enough" to skip
# các bản dựng của ta giữ số bản của mã gốc, nên bản trên ổ không bao giờ được coi là "đủ mới" để bỏ qua
/usr/libexec/PlistBuddy -c "Set :0:BundleIsVersionChecked false" "$BUILD/component.plist"
mkdir -p "$(dirname "$OUT")"
pkgbuild --quiet --root "$BUILD/root" --component-plist "$BUILD/component.plist" --install-location /Applications --scripts "$BUILD/scripts" \
  --identifier com.ai-worker.viewer --version "$VERSION" "$OUT"
echo "Built the Viewer part ($ROLE, $VERSION): $OUT"
