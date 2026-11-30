#!/bin/bash
# Builds "AI Worker.app" into packaging/locate-mac/build/ on a Mac with swiftc, signed ad-hoc (or with SIGN_IDENTITY).
# It does nothing when the app is already built: macOS ties the location permission to the signature, so a rebuilt app is a new app and
# every computer would be asked again. Delete build/ only to change the app on purpose.
# Dựng "AI Worker.app" vào packaging/locate-mac/build/ trên Mac có swiftc, ký ad-hoc (hoặc bằng SIGN_IDENTITY).
# Không làm gì khi app đã dựng: macOS gắn quyền vị trí với chữ ký, nên app dựng lại là app mới và mọi máy sẽ bị hỏi lại. Chỉ xoá build/
# khi cố ý đổi app.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$HERE/build/AI Worker.app"
if [ -d "$APP" ]; then
  echo "$APP (kept: already built)"
  exit 0
fi
command -v swiftc >/dev/null || { echo "swiftc is needed (Xcode or the Command Line Tools)" >&2; exit 1; }
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$HERE/Info.plist" "$APP/Contents/Info.plist"
swiftc -O -target "$(uname -m)-apple-macos12.0" "$HERE/locate.swift" -o "$APP/Contents/MacOS/locate.native"
# both kinds of Mac: Apple silicon and Intel
# cả hai loại Mac: Apple silicon và Intel
OTHER=$([ "$(uname -m)" = arm64 ] && echo x86_64 || echo arm64)
if swiftc -O -target "$OTHER-apple-macos12.0" "$HERE/locate.swift" -o "$APP/Contents/MacOS/locate.other" 2>/dev/null; then
  lipo -create "$APP/Contents/MacOS/locate.native" "$APP/Contents/MacOS/locate.other" -output "$APP/Contents/MacOS/locate"
  rm "$APP/Contents/MacOS/locate.native" "$APP/Contents/MacOS/locate.other"
else
  mv "$APP/Contents/MacOS/locate.native" "$APP/Contents/MacOS/locate"
fi
# the icon: app-icon.png (drawn by draw-icon.swift) in every size macOS asks for
# biểu tượng: app-icon.png (do draw-icon.swift vẽ) ở mọi cỡ macOS cần
ICONSET="$HERE/build/AppIcon.iconset"
mkdir -p "$ICONSET"
for px in 16 32 128 256 512; do
  sips -z $px $px "$HERE/app-icon.png" --out "$ICONSET/icon_${px}x${px}.png" >/dev/null
  sips -z $((px * 2)) $((px * 2)) "$HERE/app-icon.png" --out "$ICONSET/icon_${px}x${px}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"
codesign --force --sign "${SIGN_IDENTITY:--}" --options runtime --timestamp=none "$APP"
codesign --verify --strict "$APP"
echo "$APP"
