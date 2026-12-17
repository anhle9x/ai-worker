#!/bin/bash
# The Tunnel part of the staff Mac installer (packaging/install-steps.sh, step "tunnel"), run as root through macOS's admin password box.
# The installer app carries one computer's lines in setup/tunnel.conf (written by the server, board/packages.py plugin_mac_zip).
# Phần Tunnel của bộ cài nhân viên Mac (packaging/install-steps.sh, bước "tunnel"), chạy bằng root qua hộp mật khẩu quản trị của macOS.
# App cài mang các dòng của một máy trong setup/tunnel.conf (máy chủ ghi vào, board/packages.py plugin_mac_zip).
# Usage: install-staff.sh <tunnel.conf> <folder with aiw-tunnel> <board address> [AI Worker Viewer .pkg]
# Cách dùng: install-staff.sh <tunnel.conf> <thư mục có aiw-tunnel> <địa chỉ bảng> [gói .pkg AI Worker Viewer]
# What it does: the program and uninstall.sh into /Library/Application Support/AI Worker Tunnel (root only may write), the lines with
# the computer's private key there (root only may read), Tunnel on, and the mark that lets the person turn it back on, never off
# (serve.go usersMaySwitch, staffMay); the board's address for uninstall.sh to say goodbye; and Tunnel's updater, its own copy
# aiw-tunnel-update and its own LaunchDaemon com.ai-worker.tunnel-update (tunnelupdate.go). With a Viewer package it installs that too,
# so the person types the password once. Exit 0: done; 3: Tunnel done, the Viewer not; 1: Tunnel not done (the reason on stderr).
# Việc nó làm: chương trình và uninstall.sh vào /Library/Application Support/AI Worker Tunnel (chỉ root ghi được), các dòng có khoá
# riêng của máy ở đó (chỉ root đọc được), bật Tunnel, và dấu cho người dùng bật lại được, không tắt được (serve.go usersMaySwitch,
# staffMay); địa chỉ bảng để uninstall.sh báo rời đi; và bộ cập nhật của Tunnel, bản sao riêng aiw-tunnel-update và LaunchDaemon riêng
# com.ai-worker.tunnel-update (tunnelupdate.go). Có gói Viewer thì cài luôn, để người dùng chỉ nhập mật khẩu một lần.
# Thoát 0: xong; 3: Tunnel xong, Viewer chưa; 1: Tunnel chưa xong (lý do ở stderr).
set -u
CONF="${1:-}"
FROM="${2:-}"
BOARD="${3:-}"
VIEWER="${4:-}"
DIR="/Library/Application Support/AI Worker Tunnel"
PLIST=/Library/LaunchDaemons/com.ai-worker.tunnel.plist
UPDATE_PLIST=/Library/LaunchDaemons/com.ai-worker.tunnel-update.plist
fail() { echo "$1" >&2; exit 1; }
[ "$(id -u)" = 0 ] || fail "install-staff.sh runs as root"
[ -f "$CONF" ] && [ -x "$FROM/aiw-tunnel" ] || fail "this installer has no Tunnel"

# The lines, checked here again: this runs as root. Only a staff address (10.99.0.192 to .254) and single addresses for the server.
# Các dòng, kiểm lại ở đây: phần này chạy bằng root. Chỉ địa chỉ nhân viên (10.99.0.192 tới .254) và địa chỉ lẻ cho máy chủ.
LINES=$(grep -v '^[[:space:]]*$' "$CONF")
KEY='[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]='
IP='((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])'
has() { printf '%s\n' "$LINES" | grep -Eq "^$1\$" || fail "the Tunnel $2 in this installer is not valid"; }
has 'PrivateKey = [A-Za-z0-9+/]{43}=' key
has 'Address = 10\.99\.0\.(19[2-9]|2[0-4][0-9]|25[0-4])/32' address
has "PublicKey = $KEY" "server key"
has "Endpoint = $IP:[0-9]{1,5}" "server address"
has "AllowedIPs = $IP/32" "board address"
if printf '%s\n' "$LINES" | grep -Evq '^(\[Interface\]|\[Peer\]|(PrivateKey|Address|PublicKey|Endpoint|AllowedIPs|PersistentKeepalive) = [A-Za-z0-9+/=.:]+)$'; then
  fail "the Tunnel settings in this installer hold an unknown line"
fi
case "$BOARD" in http://* | https://*) printf '%s' "$BOARD" | grep -Eq '^https?://[A-Za-z0-9.:-]+/?$' || BOARD="" ;; *) BOARD="" ;; esac

# a service already there is stopped first, so its files can be replaced; the updater first, so it does not start the service again
# dịch vụ đã có thì dừng trước, để thay được file của nó; bộ cập nhật trước, để nó không bật lại dịch vụ
launchctl bootout system/com.ai-worker.tunnel-update 2>/dev/null || true
launchctl bootout system/com.ai-worker.tunnel 2>/dev/null || true
mkdir -p "$DIR" && chown root:wheel "$DIR" && chmod 755 "$DIR" || fail "could not make $DIR"
for f in aiw-tunnel uninstall.sh; do
  cp "$FROM/$f" "$DIR/.$f.new" && chown root:wheel "$DIR/.$f.new" && chmod 755 "$DIR/.$f.new" && mv -f "$DIR/.$f.new" "$DIR/$f" || fail "could not copy $f"
done
# the updater runs its own copy, never the program it replaces
# bộ cập nhật chạy bản sao riêng, không bao giờ chạy chương trình nó thay
cp "$FROM/aiw-tunnel" "$DIR/.aiw-tunnel-update.new" && chown root:wheel "$DIR/.aiw-tunnel-update.new" && chmod 755 "$DIR/.aiw-tunnel-update.new" &&
  mv -f "$DIR/.aiw-tunnel-update.new" "$DIR/aiw-tunnel-update" || fail "could not copy the updater"
# an update this install replaces is forgotten, so its updater never puts back what it found; the serial stays
# bản cập nhật mà lần cài này thay thế bị quên đi, để bộ cập nhật của nó không đặt lại thứ nó gặp; số thứ tự giữ lại
rm -f "$DIR/tunnel-update.journal" "$DIR/tunnel-confirmed" "$DIR/tunnel-failed" "$DIR/aiw-tunnel.old" "$DIR/aiw-tunnel.new" \
  "$DIR/update/tunnel.go" "$DIR/update/tunnel.manifest" "$DIR/update/tunnel.manifest.sig" "$DIR/update/aiw-tunnel-new"
[ -f "$FROM/LICENSES.txt" ] && cp "$FROM/LICENSES.txt" "$DIR/LICENSES.txt" && chmod 644 "$DIR/LICENSES.txt"
# copied from an app macOS marked as downloaded: the copies lose that mark, so launchd starts the program without asking
# chép từ app mà macOS đánh dấu là tải về: bản chép bỏ dấu đó, để launchd chạy chương trình mà không hỏi
xattr -cr "$DIR" 2>/dev/null || true
umask 077
printf '%s\n' "$LINES" > "$DIR/.tunnel.conf.new" && chmod 600 "$DIR/.tunnel.conf.new" && mv -f "$DIR/.tunnel.conf.new" "$DIR/tunnel.conf" || fail "could not write the settings"
printf 'on\n' > "$DIR/state" && printf 'staff\n' > "$DIR/users-may-switch" && chmod 600 "$DIR/state" "$DIR/users-may-switch" || fail "could not write the state"
if [ -n "$BOARD" ]; then printf '%s\n' "${BOARD%/}" > "$DIR/board" && chmod 644 "$DIR/board"; fi
cp "$FROM/com.ai-worker.tunnel.plist" "$PLIST" && chown root:wheel "$PLIST" && chmod 644 "$PLIST" || fail "could not install the service"
launchctl bootstrap system "$PLIST" || fail "launchd did not take the Tunnel service"
# the updater's LaunchDaemon: it runs at once and at each start of the Mac, ending when there is nothing to do
# LaunchDaemon của bộ cập nhật: chạy ngay và mỗi lần Mac khởi động, kết thúc khi không có việc
if [ -f "$FROM/com.ai-worker.tunnel-update.plist" ]; then
  cp "$FROM/com.ai-worker.tunnel-update.plist" "$UPDATE_PLIST" && chown root:wheel "$UPDATE_PLIST" && chmod 644 "$UPDATE_PLIST" &&
    launchctl bootstrap system "$UPDATE_PLIST" || fail "launchd did not take the Tunnel updater"
fi
# the service answers on its socket within seconds; its state says whether the settings were taken
# dịch vụ trả lời trên socket trong vài giây; trạng thái của nó cho biết thiết lập đã được nhận chưa
ANSWER=""
i=0
while [ $i -lt 20 ]; do
  ANSWER=$("$DIR/aiw-tunnel" status 2>&1 | head -1)
  case "$ANSWER" in *'"configured":true'*) break ;; esac
  sleep 1
  i=$((i + 1))
done
case "$ANSWER" in *'"configured":true'*) ;; *) fail "the Tunnel service did not take its settings: $ANSWER" ;; esac
echo "Tunnel is set up and on."

# AI Worker Viewer in the same go, so the password is typed once; it reaches the board through Tunnel from now on
# AI Worker Viewer trong cùng lần này, để mật khẩu chỉ nhập một lần; từ giờ nó tới bảng qua Tunnel
if [ -n "$VIEWER" ]; then
  /usr/sbin/installer -pkg "$VIEWER" -target / >&2 || exit 3
fi
exit 0
