#!/bin/bash
# Tries server/tunnel-server.sh on a machine with systemd, with the Tunnel server program of server/tunnel-bin/ (sh
# packaging/build-tunnel-server.sh): the refusals that change nothing; a real run (the service up as its own user with only CAP_NET_ADMIN,
# one device, the QR code shown, the temporary keys gone); a second run refused; devices added with --add (a phone, a computer's pasted
# key, the refusals, the next free address); then real devices through the tunnel (tests/linux/tunnel-clients.sh): a phone played by the
# kernel's own tunnel from the lines the script prints, and the aiw-tunnel client let in through the board's list. Each reaches the server's
# IP through the tunnel; a computer added or taken out on the board's list counts within seconds; a bad list changes nothing; --add never
# drops a device already in; after a restart every device is back.
# Run with sudo from the repository root; it removes what it made.
# Thử server/tunnel-server.sh trên máy có systemd, với chương trình máy chủ Tunnel trong server/tunnel-bin/ (sh
# packaging/build-tunnel-server.sh): các lần từ chối không sửa gì; một lần chạy thật (dịch vụ lên bằng người dùng riêng chỉ có
# CAP_NET_ADMIN, một thiết bị, mã QR hiện ra, khoá tạm đã mất); lần chạy thứ hai bị từ chối; thêm thiết bị bằng --add (điện thoại, khoá
# dán từ máy tính, các lần từ chối, địa chỉ trống kế tiếp); rồi thiết bị thật qua đường hầm (tests/linux/tunnel-clients.sh): một điện
# thoại do đường hầm của chính kernel đóng vai từ các dòng script in ra, và aiw-tunnel khách vào qua danh sách của bảng. Mỗi bên tới
# được IP của máy chủ qua đường hầm; máy thêm hay gỡ trên danh sách của bảng có hiệu lực trong vài giây; danh sách sai không đổi gì;
# --add không làm rớt thiết bị đang nối; sau khi khởi động lại mọi thiết bị trở lại.
# Chạy bằng sudo ở thư mục gốc của repo; nó gỡ những gì nó tạo.
set -u
errors=0
# an address kept for documentation (RFC 5737), put on a bridge for the test only, as the server's public IP
# một địa chỉ dành cho tài liệu (RFC 5737), chỉ gắn vào một cầu nối trong lúc thử, làm IP công khai của máy chủ
IP=198.51.100.77
DIR=/etc/ai-worker-tunnel-server
DEVICES=$DIR/devices.conf
SERVICE=ai-worker-tunnel-server
STATUS=/run/ai-worker-tunnel-server/status
BOARD_LIST=/opt/ai-worker/data/tunnel/peers
OUT=$(mktemp)
TMP_BEFORE=$(mktemp)
ARCH=$(dpkg --print-architecture 2>/dev/null || echo amd64)
CLIENT_BIN=$PWD/server/tunnel-bin/aiw-tunnel-linux-$ARCH
. tests/linux/tunnel-clients.sh

check() {
  if eval "$2"; then
    echo "  PASS  $1"
  else
    echo "  FAIL  $1"
    errors=$((errors + 1))
    echo "---- output ----"; cat "$OUT"
  fi
}
# no terminal: the script must not wait for Enter
# không có terminal: script không được chờ bấm Enter
run() { AI_WORKER_LANG=en timeout 300 bash server/tunnel-server.sh "$@" > "$OUT" 2>&1 < /dev/null; RESULT=$?; }
# a key pasted on the script's input, as from a computer's tunnel app
# một khoá dán vào đầu vào của script, như chép từ app đường hầm của một máy tính
run_key() { local key=$1; shift; printf '%s\n' "$key" | AI_WORKER_LANG=en timeout 60 bash server/tunnel-server.sh "$@" > "$OUT" 2>&1; RESULT=$?; }
new_tmp_keys() { comm -13 "$TMP_BEFORE" <(find /tmp -maxdepth 1 -type d -name "tmp.*" | sort) | while read -r d; do ls "$d"/*.key "$d"/phone.conf 2>/dev/null; done | grep -q .; }
devices() { "$BIN" server-check "$DIR" | grep -c '^device='; }
BIN=/usr/local/lib/ai-worker/aiw-tunnel
genkey() { "$CLIENT_BIN" genkey; }
pubkey() { "$CLIENT_BIN" pubkey -; }
# small questions for until_true
# các câu hỏi nhỏ cho until_true
in_status() { grep -qF "\"$1\":" "$STATUS" 2>/dev/null; }
status_count() { python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))[sys.argv[2]]))' "$STATUS" "$1" 2>/dev/null; }
mac_seen() { python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); assert s["handshakes"][sys.argv[2]] > 0 and sys.argv[3] in s["otherKeys"]' "$STATUS" "$MAC_KEY" "$PHONE_KEY" 2>/dev/null; }
phone_in() { [ "$(from_phone 2)" = 10.99.0.4 ]; }
mac_in() { [ "$(from_mac 2)" = 10.99.0.130 ]; }
both_in() { phone_in && mac_in; }
board_list() {
  install -d -m 0750 -o ai-worker -g ai-worker "$(dirname "$BOARD_LIST")"
  printf '%s' "$1" > "$BOARD_LIST.tmp"; chown ai-worker:ai-worker "$BOARD_LIST.tmp"; chmod 640 "$BOARD_LIST.tmp"; mv -f "$BOARD_LIST.tmp" "$BOARD_LIST"
}
cleanup() {
  clients_down
  systemctl disable --now "$SERVICE" >/dev/null 2>&1
  rm -f "/etc/systemd/system/$SERVICE.service" "$BIN" "$BIN.prev"
  systemctl daemon-reload
  rm -rf "$DIR" /var/lib/ai-worker-tunnel-server; rmdir /run/ai-worker-tunnel-board 2>/dev/null
  userdel ai-worker-tunnel-server 2>/dev/null
  if command -v ufw >/dev/null; then ufw delete allow 51820/udp >/dev/null 2>&1; fi
  ip link del wgtestmany 2>/dev/null
  if [ -n "${BOARD_SAVED:-}" ]; then mv -f "$BOARD_SAVED" "$BOARD_LIST"; else rm -f "$BOARD_LIST"; fi
  if [ -n "${USER_MADE:-}" ]; then userdel ai-worker 2>/dev/null; fi
  rm -f "$OUT" "$TMP_BEFORE"
}

[ "$(id -u)" = 0 ] || { echo "Run with sudo"; exit 1; }
[ -x "$CLIENT_BIN" ] || { echo "No $CLIENT_BIN: run sh packaging/build-tunnel-server.sh first"; exit 1; }
[ ! -e "$DIR" ] || { echo "$DIR already exists on this machine: not touching it"; exit 1; }
[ ! -e /etc/wireguard/wg0.conf ] || { echo "This machine runs the older tunnel: not touching it"; exit 1; }
for tool in wg-quick qrencode curl; do
  command -v $tool >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y -qq wireguard-tools qrencode curl >/dev/null
done
# the board's user and its list, as install.sh leaves them; a list already there is put back at the end
# người dùng của bảng và danh sách của nó, như install.sh để lại; danh sách đã có sẵn được trả lại ở cuối
id ai-worker >/dev/null 2>&1 || { useradd --system --no-create-home --shell /usr/sbin/nologin ai-worker; USER_MADE=1; }
if [ -f "$BOARD_LIST" ]; then BOARD_SAVED=$(mktemp); cp -p "$BOARD_LIST" "$BOARD_SAVED"; fi
trap cleanup EXIT
START=$(date '+%Y-%m-%d %H:%M:%S')
clients_up
# a machine with many addresses (Docker, Tailscale...): a long `ip addr` once made the script's checks answer wrong under pipefail
# một máy có nhiều địa chỉ (Docker, Tailscale...): `ip addr` dài từng làm các bước kiểm của script trả lời sai khi có pipefail
ip link add wgtestmany type dummy
for i in $(seq 1 250); do ip addr add "192.0.2.$i/32" dev wgtestmany; done

echo "== Refusals that change nothing"
run
check "no IP given: refused" '[ "$RESULT" = 1 ] && grep -q "public IPv4" "$OUT"'
run not-an-ip
check "a word in place of the IP: refused" '[ "$RESULT" = 1 ]'
run 203.0.113.10
check "an IP that is not on this machine (behind NAT): refused" '[ "$RESULT" = 1 ] && grep -q "not on this machine" "$OUT"'
run --add mac-an "$IP"
check "--add before the first run: refused" '[ "$RESULT" = 1 ] && grep -q "set the tunnel up first" "$OUT"'
run --migrate
check "--migrate with no older tunnel: refused" '[ "$RESULT" = 1 ] && grep -q "No older tunnel" "$OUT"'
run --rollback
check "--rollback with no older setup: refused" '[ "$RESULT" = 1 ] && grep -q "no older setup" "$OUT"'
run --bogus
check "an unknown option: refused" '[ "$RESULT" = 1 ] && grep -q "Usage" "$OUT"'
check "nothing written by the refusals" '[ ! -e "$DIR" ] && [ ! -e "/etc/systemd/system/$SERVICE.service" ]'

echo "== A real run"
find /tmp -maxdepth 1 -type d -name 'tmp.*' | sort > "$TMP_BEFORE"
run "$IP"
check "it ends well without waiting for Enter" '[ "$RESULT" = 0 ] && grep -q "^DONE" "$OUT"'
check "the service runs and starts again at boot" 'systemctl is-active --quiet $SERVICE && systemctl is-enabled --quiet $SERVICE'
PID=$(systemctl show -p MainPID --value $SERVICE)
check "it runs as its own user, not root" '[ "$(ps -o user= -p "$PID")" = ai-worker-tunnel-server ]'
check "it holds only CAP_NET_ADMIN" '[ "$(sed -n "s/^CapEff:\t//p" /proc/$PID/status)" = 0000000000001000 ]'
check "it may read the board list (group ai-worker)" 'id -nG ai-worker-tunnel-server >/dev/null && grep -q "^SupplementaryGroups=ai-worker" /etc/systemd/system/$SERVICE.service'
check "its card aiws0 is a TUN card with 10.99.0.1/24, not a kernel tunnel card" 'ip -4 -o addr show dev aiws0 | grep -q " 10.99.0.1/24 " && ip -d link show aiws0 | grep -q "tun " && ! ip -d link show aiws0 | grep -q wireguard'
check "it listens on UDP 51820" 'ss -H -lun | grep -q ":51820 "'
check "one device, the phone at 10.99.0.2" '[ "$(devices)" = 1 ] && "$BIN" server-check "$DIR" | grep -q "^device=10.99.0.2 "'
check "the settings: root writes, the service reads, nobody else" '[ "$(stat -c "%a %U %G" "$DIR")" = "750 root ai-worker-tunnel-server" ] && [ "$(stat -c "%a %U %G" "$DIR/server.conf")" = "640 root ai-worker-tunnel-server" ]'
check "the status for the board: key and port" 'python3 -c "import json,sys; s=json.load(open(sys.argv[1])); assert s[\"port\"]==51820 and len(s[\"publicKey\"])==44 and len(s[\"otherKeys\"])==1" "$STATUS"'
check "a QR code was shown" 'grep -q "█\|▀\|▄" "$OUT"'
check "the QR code was not left in a file: no temporary key left" '! new_tmp_keys'
check "the phone private key is not in the server settings" '[ "$(grep -c "^PrivateKey" "$DIR/server.conf")" = 1 ] && ! grep -q PrivateKey "$DEVICES"'
if command -v ufw >/dev/null && ufw status | grep -q '^Status: active'; then
  check "ufw lets 51820/udp in" 'ufw status | grep -q "51820/udp"'
fi
check "the last line tells what to add to Caddy" 'tail -1 "$OUT" | grep -q "10.99.0.2"'

echo "== A second run"
run "$IP"
check "refused while the settings exist, nothing changed" '[ "$RESULT" = 1 ] && grep -q "already exists" "$OUT" && [ "$(devices)" = 1 ]'
check "the refusal points to --add" 'grep -q -- "--add" "$OUT"'

echo "== Adding devices with --add"
IFINDEX=$(cat /sys/class/net/aiws0/ifindex)
SERVER_PUB=$("$BIN" server-check "$DIR" | sed -n 's/^publicKey=//p')
run --add "bad name" "$IP"
check "a name with a space: refused" '[ "$RESULT" = 1 ] && [ "$(devices)" = 1 ]'
run --add phone2 "$IP" --qr
check "an unknown option: refused" '[ "$RESULT" = 1 ] && grep -q "Unknown option" "$OUT"'
run --add phone2 203.0.113.10
check "--add with an IP not on this machine: refused" '[ "$RESULT" = 1 ] && grep -q "not on this machine" "$OUT"'

find /tmp -maxdepth 1 -type d -name 'tmp.*' | sort > "$TMP_BEFORE"
run --add phone2 "$IP"
check "a second phone: ends well" '[ "$RESULT" = 0 ] && grep -q "^DONE" "$OUT"'
check "it got the next free address, 10.99.0.3, on the running tunnel" '"$BIN" server-check "$DIR" | grep -q "^device=10.99.0.3 .* phone2$" && [ "$(status_count devices)" = 2 ]'
check "a QR code was shown for it" 'grep -q "█\|▀\|▄" "$OUT"'
check "no temporary key left after it" '! new_tmp_keys'
check "the last line tells to add 10.99.0.3 to Caddy" 'tail -1 "$OUT" | grep -q "add 10.99.0.3 to the .not remote_ip. line of @outside"'
run --add phone2 "$IP"
check "the same name again: refused, nothing changed" '[ "$RESULT" = 1 ] && grep -q "already in" "$OUT" && [ "$(devices)" = 2 ]'

PHONE_PRIV=$(genkey)
PHONE_KEY=$(printf '%s' "$PHONE_PRIV" | pubkey)
run_key "" --add mac-an "$IP" --key
check "no key pasted: refused" '[ "$RESULT" = 1 ] && grep -q "not a public key" "$OUT"'
run_key "${PHONE_KEY}=" --add mac-an "$IP" --key
check "a key with an extra =: refused" '[ "$RESULT" = 1 ] && grep -q "not a public key" "$OUT"'
run_key "${PHONE_KEY:1}" --add mac-an "$IP" --key
check "a key one character short: refused" '[ "$RESULT" = 1 ] && grep -q "not a public key" "$OUT"'
run_key "$SERVER_PUB" --add mac-an "$IP" --key
check "the server's own key: refused" '[ "$RESULT" = 1 ] && grep -q "server.s own key" "$OUT"'
check "nothing changed by these refusals" '[ "$(devices)" = 2 ] && ! grep -q "mac-an" "$DEVICES"'
run_key "  ${PHONE_KEY}  " --add mac-an "$IP" --key
check "a pasted key (with spaces around): ends well" '[ "$RESULT" = 0 ] && grep -q "^DONE" "$OUT"'
check "it is 10.99.0.4 with that key" '"$BIN" server-check "$DIR" | grep -qxF "device=10.99.0.4 $PHONE_KEY mac-an"'
check "the text gives its Address" 'grep -qx "Address = 10.99.0.4/32" "$OUT"'
check "the text gives the server key, endpoint and the one IP" 'grep -qx "PublicKey = $SERVER_PUB" "$OUT" && grep -qx "Endpoint = $IP:51820" "$OUT" && grep -qx "AllowedIPs = $IP/32" "$OUT"'
check "no private key in the text" '! grep -q "PrivateKey =" "$OUT"'
run_key "$PHONE_KEY" --add mac-an2 "$IP" --key
check "a key that is already in: refused" '[ "$RESULT" = 1 ] && grep -q "already in the tunnel" "$OUT" && [ "$(devices)" = 3 ]'
# a device written into the file by hand: its address is not given again
# một thiết bị ghi tay vào file: không cấp lại địa chỉ của nó
printf '\n[Peer]\n# by-hand\nPublicKey = %s\nAllowedIPs = 10.99.0.5/32\n' "$(genkey | pubkey)" >> "$DEVICES"
run_key "$(genkey | pubkey)" --add laptop "$IP" --key
check "an address written by hand is skipped: the next device is 10.99.0.6" '[ "$RESULT" = 0 ] && grep -qx "Address = 10.99.0.6/32" "$OUT"'
check "the tunnel card was never made again" '[ "$(cat /sys/class/net/aiws0/ifindex)" = "$IFINDEX" ] && [ "$(systemctl show -p MainPID --value $SERVICE)" = "$PID" ]'
check "the settings are still for root and the service only" '[ "$(stat -c "%a %U %G" "$DEVICES")" = "640 root ai-worker-tunnel-server" ]'

echo "== Real devices through the tunnel"
phone_up "$PHONE_PRIV" 10.99.0.4 "$SERVER_PUB" 51820
check "the phone (the kernel's tunnel, the printed lines) reaches the server through it" 'until_true 10 phone_in'
check "the server shows the phone's handshake" 'until_true 15 "\"\$BIN\" server-show \"\$DIR\" | grep mac-an | grep -q \"s ago\""'
mac_up "$CLIENT_BIN"
MAC_KEY=$(mac_pub)
board_list "10.99.0.130 $MAC_KEY
"
check "a computer on the board's list is let in within seconds" 'until_true 6 "in_status \"\$MAC_KEY\""'
mac_setup 10.99.0.130 "$SERVER_PUB" 51820
check "the computer (aiw-tunnel) reaches the server through it" 'until_true 10 mac_in'
check "the board sees the computer's handshake, and the phone as another key" 'until_true 25 mac_seen'

# --add while both devices are in: neither drops (a request every 0.2 s, none may fail)
# --add trong lúc cả hai thiết bị đang nối: không bên nào rớt (mỗi 0,2 giây một yêu cầu, không yêu cầu nào được lỗi)
( for _ in $(seq 40); do from_phone 1 | grep -qx 10.99.0.4 || echo phone; from_mac 1 | grep -qx 10.99.0.130 || echo mac; sleep 0.2; done ) > "$CL/drops" &
LOOP=$!
run_key "$(genkey | pubkey)" --add tablet "$IP" --key
wait $LOOP
check "--add of one more device: it is in" '[ "$RESULT" = 0 ] && "$BIN" server-check "$DIR" | grep -q "^device=10.99.0.7 .* tablet$"'
check "--add dropped none of the devices already in" '[ ! -s "$CL/drops" ]'

board_list "10.99.0.130 $MAC_KEY
10.99.0.300 $MAC_KEY
"
sleep 4
check "a bad board list changes nothing: the computer stays in" 'mac_in && in_status "$MAC_KEY"'
check "the bad list is named in the log" 'journalctl -u $SERVICE --since "$START" --no-pager | grep -q "refused /run/ai-worker-tunnel-board/peers"'
board_list "10.99.0.131 $SERVER_PUB
10.99.0.132 $PHONE_KEY
"
check "the server's key and the phone's key on the board list are skipped, the computer leaves" 'until_true 6 "! in_status \"\$MAC_KEY\"" && ! mac_in && phone_in && [ "$(status_count handshakes)" = 0 ]'
board_list ""
check "an empty list: no computer, the phone still in" 'phone_in && [ "$(devices)" = 6 ]'
board_list "10.99.0.130 $MAC_KEY
"
check "the computer let in again reaches the server" 'until_true 30 mac_in'

run --status
check "--status names each device with its last handshake" '[ "$RESULT" = 0 ] && grep -q "mac-an .*last handshake [0-9]*s ago" "$OUT" && grep -q "board computers: 1" "$OUT"'

systemctl restart "$SERVICE"
check "after a restart, the 6 devices in the file are back" 'until_true 10 "[ \"\$(status_count devices)\" = 6 ]"'
check "after a restart, the phone and the computer reach the server again by themselves" 'until_true 40 both_in'

systemctl stop "$SERVICE"
check "stopped: the card and the status are gone" '! ip link show aiws0 >/dev/null 2>&1 && [ ! -e "$STATUS" ]'

echo
if [ "$errors" = 0 ]; then echo "All tunnel-server.sh checks passed."; else echo "$errors check(s) failed."; journalctl -u $SERVICE -n 30 --no-pager; fi
exit "$errors"
