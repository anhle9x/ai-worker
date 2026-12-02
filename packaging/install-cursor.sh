#!/bin/bash
# Installs Cursor on a Mac from cursor.com, when the person chose it as the AI Lead. Exit 0 installed, 1 not installed.
# Cài Cursor trên Mac từ cursor.com, khi người dùng chọn nó làm AI Lead. Thoát 0 là đã cài, 1 là chưa cài.
# The address comes from cursor.com's own download service and must be on downloads.cursor.com. Before the app is copied it must be
# signed, accepted by macOS (notarized) and signed by Anysphere, the company that makes Cursor; anything else stops the install.
# Địa chỉ tải lấy từ dịch vụ tải của chính cursor.com và phải nằm trên downloads.cursor.com. Trước khi chép, app phải có chữ ký,
# được macOS chấp nhận (đã xác thực) và do Anysphere, công ty làm Cursor, ký; khác đi là dừng.
set -u
cd "$(dirname "$0")" || exit 1
[ -f ./lang.sh ] || { echo "lang.sh is missing next to this file." >&2; exit 1; }
. ./lang.sh

API="https://cursor.com/api/download?platform=darwin-universal&releaseTrack=stable"

not_installed() {
  say "Cursor was not installed. Download it at https://cursor.com/download, then come back here." "Chưa cài được Cursor. Tải tại https://cursor.com/download, rồi quay lại đây."
  exit 1
}

[ "$(uname -s)" = Darwin ] || not_installed
TMP=$(mktemp -d) || not_installed
MNT="$TMP/mnt"
trap 'hdiutil detach -quiet "$MNT" 2>/dev/null; rm -rf "$TMP"' EXIT

say "Downloading Cursor from cursor.com..." "Đang tải Cursor từ cursor.com..."
URL=$(curl -fsSL -m 30 "$API" 2>/dev/null | sed -n 's/.*"downloadUrl": *"\([^"]*\)".*/\1/p' | head -1)
case "$URL" in
  https://downloads.cursor.com/*.dmg) ;;
  *)
    say "The download address is not from cursor.com: stopped." "Địa chỉ tải không phải của cursor.com: đã dừng."
    not_installed
    ;;
esac
if ! curl -fL --progress-bar -m 1800 -o "$TMP/cursor.dmg" "$URL"; then
  say "The download failed." "Tải về thất bại."
  not_installed
fi
mkdir -p "$MNT"
if ! hdiutil attach -quiet -nobrowse -readonly -noautoopen -mountpoint "$MNT" "$TMP/cursor.dmg"; then
  say "Cannot open the download." "Không mở được file tải về."
  not_installed
fi
APP="$MNT/Cursor.app"
if ! [ -d "$APP" ]; then
  say "The download does not contain Cursor.app." "File tải về không có Cursor.app."
  not_installed
fi
if ! codesign --verify --deep --strict "$APP" 2>/dev/null; then
  say "The app's signature is not valid: stopped." "Chữ ký của app không hợp lệ: đã dừng."
  not_installed
fi
if ! codesign -dv --verbose=2 "$APP" 2>&1 | grep -q '^Authority=Developer ID Application: Anysphere'; then
  say "The app is not signed by Anysphere, the maker of Cursor: stopped." "App không do Anysphere, công ty làm Cursor, ký: đã dừng."
  not_installed
fi
if ! spctl -a -t exec "$APP" 2>/dev/null; then
  say "macOS does not accept this app: stopped." "macOS không chấp nhận app này: đã dừng."
  not_installed
fi

DEST=/Applications
[ -w "$DEST" ] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }
if ! ditto "$APP" "$DEST/Cursor.app"; then
  say "Cannot copy the app to $DEST." "Không chép được app vào $DEST."
  not_installed
fi
say "Cursor is installed in $DEST. Sign in when you open it the first time." "Đã cài Cursor vào $DEST. Đăng nhập khi mở lần đầu."
exit 0
