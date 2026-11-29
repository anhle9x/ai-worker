#!/bin/bash
# Tries server/wg-phone.sh on a machine with systemd: the refusals that change nothing, then a real run (WireGuard up, one peer, the
# QR code shown, the temporary keys gone), then a second run refused, then devices added with --add (a phone, a computer's pasted key,
# the refusals, the next free address, wg0 never restarted, the file still good after a restart).
# Run with sudo from the repository root; it removes what it made.
# The device's side (scanning the code, the handshake) needs a real device and is not tried here.
# Thử server/wg-phone.sh trên máy có systemd: các lần từ chối không sửa gì, rồi một lần chạy thật (WireGuard lên, một peer, mã QR
# hiện ra, khoá tạm đã mất), rồi lần chạy thứ hai bị từ chối, rồi thêm thiết bị bằng --add (điện thoại, khoá dán từ máy tính,
# các lần từ chối, địa chỉ trống kế tiếp, wg0 không bị khởi động lại, file vẫn dùng được sau khi khởi động lại).
# Chạy bằng sudo ở thư mục gốc của repo; nó gỡ những gì nó tạo.
# Phía thiết bị (quét mã, handshake) cần thiết bị thật nên không thử ở đây.
set -u
errors=0
# an address kept for documentation (RFC 5737), put on the loopback card for the test only, as the server's public IP
# một địa chỉ dành cho tài liệu (RFC 5737), chỉ gắn vào card loopback trong lúc thử, làm IP công khai của máy chủ
IP=198.51.100.77
CONF=/etc/wireguard/wg0.conf
OUT=$(mktemp)
TMP_BEFORE=$(mktemp)
TAB=$(printf '\t')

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
run() { AI_WORKER_LANG=en timeout 300 bash server/wg-phone.sh "$@" > "$OUT" 2>&1 < /dev/null; RESULT=$?; }
# a key pasted on the script's input, as from the WireGuard app on a computer
# một khoá dán vào đầu vào của script, như chép từ app WireGuard trên máy tính
run_key() { local key=$1; shift; printf '%s\n' "$key" | AI_WORKER_LANG=en timeout 60 bash server/wg-phone.sh "$@" > "$OUT" 2>&1; RESULT=$?; }
new_tmp_keys() { comm -13 "$TMP_BEFORE" <(find /tmp -maxdepth 1 -type d -name "tmp.*" | sort) | while read -r d; do ls "$d"/*.key "$d"/phone.conf 2>/dev/null; done | grep -q .; }
cleanup() {
  systemctl disable --now wg-quick@wg0 >/dev/null 2>&1
  rm -f "$CONF"
  if command -v ufw >/dev/null; then ufw delete allow 51820/udp >/dev/null 2>&1; fi
  ip addr del "$IP/32" dev lo 2>/dev/null
  ip link del wgtestmany 2>/dev/null
  rm -f "$OUT" "$TMP_BEFORE"
}
trap cleanup EXIT

[ "$(id -u)" = 0 ] || { echo "Run with sudo"; exit 1; }
[ ! -e "$CONF" ] || { echo "$CONF already exists on this machine: not touching it"; exit 1; }
ip addr add "$IP/32" dev lo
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
check "nothing written by the refusals" '[ ! -e "$CONF" ]'

echo "== A real run"
find /tmp -maxdepth 1 -type d -name 'tmp.*' | sort > "$TMP_BEFORE"
run "$IP"
check "it ends well without waiting for Enter" '[ "$RESULT" = 0 ] && grep -q "^DONE" "$OUT"'
check "wg0 is up and listens on 51820" 'wg show wg0 listen-port 2>/dev/null | grep -qx 51820'
check "the service starts again at boot" 'systemctl is-enabled wg-quick@wg0 >/dev/null 2>&1'
check "one peer, the phone at 10.99.0.2 only" '[ "$(wg show wg0 allowed-ips | wc -l)" = 1 ] && wg show wg0 allowed-ips | grep -q "10.99.0.2/32"'
check "the server is 10.99.0.1 on wg0" 'ip -4 -o addr show wg0 | grep -q " 10.99.0.1/24"'
check "the settings file is readable by root only" '[ "$(stat -c %a "$CONF")" = 600 ]'
check "a QR code was shown" 'grep -q "█\|▀\|▄" "$OUT"'
check "the QR code was not left in a file: no temporary key left" '! new_tmp_keys'
check "the phone private key is not in the server settings" '[ "$(grep -c "^PrivateKey" "$CONF")" = 1 ]'
if command -v ufw >/dev/null && ufw status | grep -q '^Status: active'; then
  check "ufw lets 51820/udp in" 'ufw status | grep -q "51820/udp"'
fi
check "the last line tells what to add to Caddy" 'tail -1 "$OUT" | grep -q "10.99.0.2"'

echo "== A second run"
run "$IP"
check "refused while wg0.conf exists, nothing changed" '[ "$RESULT" = 1 ] && grep -q "already exists" "$OUT" && [ "$(wg show wg0 allowed-ips | wc -l)" = 1 ]'

check "the refusal points to --add" 'grep -q -- "--add" "$OUT"'

echo "== Adding devices with --add"
IFINDEX=$(cat /sys/class/net/wg0/ifindex)
SERVER_PUB=$(wg show wg0 public-key)
run --add "bad name" "$IP"
check "a name with a space: refused" '[ "$RESULT" = 1 ] && [ "$(wg show wg0 allowed-ips | wc -l)" = 1 ]'
run --add phone2 "$IP" --qr
check "an unknown option: refused" '[ "$RESULT" = 1 ] && grep -q "Unknown option" "$OUT"'
run --add phone2 203.0.113.10
check "--add with an IP not on this machine: refused" '[ "$RESULT" = 1 ] && grep -q "not on this machine" "$OUT"'

find /tmp -maxdepth 1 -type d -name 'tmp.*' | sort > "$TMP_BEFORE"
run --add phone2 "$IP"
check "a second phone: ends well" '[ "$RESULT" = 0 ] && grep -q "^DONE" "$OUT"'
check "it got the next free address, 10.99.0.3" 'wg show wg0 allowed-ips | grep -q "10.99.0.3/32"'
check "its block in the file carries its name" 'grep -A2 "^# phone2$" "$CONF" | grep -q "^AllowedIPs = 10.99.0.3/32$"'
check "a QR code was shown for it" 'grep -q "█\|▀\|▄" "$OUT"'
check "no temporary key left after it" '! new_tmp_keys'
check "the last line tells to add 10.99.0.3 to Caddy" 'tail -1 "$OUT" | grep -q "add 10.99.0.3 to the .not remote_ip. line of @outside"'
run --add phone2 "$IP"
check "the same name again: refused, nothing changed" '[ "$RESULT" = 1 ] && grep -q "already in" "$OUT" && [ "$(wg show wg0 allowed-ips | wc -l)" = 2 ]'

MAC_KEY=$(wg genkey | wg pubkey)
run_key "" --add mac-an "$IP" --key
check "no key pasted: refused" '[ "$RESULT" = 1 ] && grep -q "not a WireGuard public key" "$OUT"'
run_key "${MAC_KEY}=" --add mac-an "$IP" --key
check "a key with an extra =: refused" '[ "$RESULT" = 1 ] && grep -q "not a WireGuard public key" "$OUT"'
run_key "${MAC_KEY:1}" --add mac-an "$IP" --key
check "a key one character short: refused" '[ "$RESULT" = 1 ] && grep -q "not a WireGuard public key" "$OUT"'
run_key "$SERVER_PUB" --add mac-an "$IP" --key
check "the server's own key: refused" '[ "$RESULT" = 1 ] && grep -q "server.s own key" "$OUT"'
check "nothing changed by these refusals" '[ "$(wg show wg0 allowed-ips | wc -l)" = 2 ] && ! grep -q "mac-an" "$CONF"'
run_key "  ${MAC_KEY}  " --add mac-an "$IP" --key
check "a computer's pasted key (with spaces around): ends well" '[ "$RESULT" = 0 ] && grep -q "^DONE" "$OUT"'
check "it is 10.99.0.4 with that key" 'wg show wg0 allowed-ips | grep -qxF "${MAC_KEY}${TAB}10.99.0.4/32"'
check "the text gives its Address" 'grep -qx "Address = 10.99.0.4/32" "$OUT"'
check "the text gives the server key, endpoint and the one IP" 'grep -qx "PublicKey = $SERVER_PUB" "$OUT" && grep -qx "Endpoint = $IP:51820" "$OUT" && grep -qx "AllowedIPs = $IP/32" "$OUT"'
check "no private key in the text" '! grep -q "PrivateKey =" "$OUT"'
run_key "$MAC_KEY" --add mac-an2 "$IP" --key
check "a key that is already a peer: refused" '[ "$RESULT" = 1 ] && grep -q "already a peer" "$OUT" && [ "$(wg show wg0 allowed-ips | wc -l)" = 3 ]'

# a peer added by hand on the running wg0 only, as on 2026-11-29: its address must not be given again
# một peer chỉ thêm tay vào wg0 đang chạy, như ngày 2026-11-29: không được cấp lại địa chỉ của nó
wg set wg0 peer "$(wg genkey | wg pubkey)" allowed-ips 10.99.0.5/32
run_key "$(wg genkey | wg pubkey)" --add laptop "$IP" --key
check "an address taken by hand is skipped: the next device is 10.99.0.6" '[ "$RESULT" = 0 ] && grep -qx "Address = 10.99.0.6/32" "$OUT"'
check "wg0 was never restarted" '[ "$(cat /sys/class/net/wg0/ifindex)" = "$IFINDEX" ]'
check "the settings file is still readable by root only" '[ "$(stat -c %a "$CONF")" = 600 ]'
systemctl restart wg-quick@wg0
check "after a restart, the 4 peers in the file come back" '[ "$(wg show wg0 allowed-ips | wc -l)" = 4 ] && wg show wg0 allowed-ips | grep -q "10.99.0.6/32"'

echo
if [ "$errors" = 0 ]; then echo "All wg-phone.sh checks passed."; else echo "$errors check(s) failed."; fi
exit "$errors"
