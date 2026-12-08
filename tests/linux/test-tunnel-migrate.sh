#!/bin/bash
# Tries moving a board server set up before 0.71.0 to the Tunnel server program, the way a real server is updated (sudo bash install.sh):
#   1. the older setup: the kernel's tunnel card from /etc/wireguard/wg0.conf, made by the tunnel-server.sh of that time (OLD_SCRIPT, or
#      `git show a5e459d:server/tunnel-server.sh`; without either, the same file written here line for line), a phone added with --key,
#      install.sh run without the program (the older root service), and a computer let in through the board's list;
#   2. install.sh with the program: the switch on its own, the same key and port, the phone and the computer back with nothing changed on
#      them, the board's status right, how long the tunnel dropped; install.sh again changes nothing;
#   3. --rollback by hand: the older tunnel back, install.sh does not switch again by itself;
#   4. a switch that fails (a program that does not come up): back on the older tunnel by itself, still working;
#   5. --migrate by hand, then --cleanup-legacy.
# The devices are those of tests/linux/tunnel-clients.sh. Run with sudo from the repository root, after install.sh has set the board up
# (tests/linux/test-server.sh), with server/tunnel-bin/ built (sh packaging/build-tunnel-server.sh). It removes the tunnel it made.
# Thử chuyển một máy chủ bảng dựng trước 0.71.0 sang chương trình máy chủ Tunnel, đúng cách một máy chủ thật được cập nhật (sudo bash install.sh):
#   1. cách dựng cũ: card đường hầm của kernel từ /etc/wireguard/wg0.conf, do tunnel-server.sh thời đó dựng (OLD_SCRIPT, hoặc
#      `git show a5e459d:server/tunnel-server.sh`; không có cả hai thì viết đúng file đó ở đây, từng dòng), một điện thoại thêm bằng --key,
#      install.sh chạy khi chưa có chương trình (dịch vụ root cũ), và một máy tính vào qua danh sách của bảng;
#   2. install.sh có chương trình: tự chuyển, giữ khoá và cổng, điện thoại và máy tính nối lại mà không sửa gì trên chúng, trạng thái của
#      bảng đúng, đường hầm rớt bao lâu; chạy lại install.sh không đổi gì;
#   3. --rollback bằng tay: đường hầm cũ trở lại, install.sh không tự chuyển lại;
#   4. một lần chuyển hỏng (chương trình không lên): tự quay về đường hầm cũ, vẫn chạy được;
#   5. --migrate bằng tay, rồi --cleanup-legacy.
# Các thiết bị là của tests/linux/tunnel-clients.sh. Chạy bằng sudo ở thư mục gốc repo, sau khi install.sh đã dựng bảng
# (tests/linux/test-server.sh), với server/tunnel-bin/ đã dựng (sh packaging/build-tunnel-server.sh). Nó gỡ đường hầm nó tạo.
set -u
errors=0
IP=198.51.100.77
NEW_DIR=/etc/ai-worker-tunnel-server
SERVICE=ai-worker-tunnel-server
NEW_STATUS=/run/ai-worker-tunnel-server/status
OLD_CONF=/etc/wireguard/wg0.conf
HELD=/var/lib/ai-worker-tunnel-server/held
BOARD_LIST=/opt/ai-worker/data/tunnel/peers
BIN=/usr/local/lib/ai-worker/aiw-tunnel
ARCH=$(dpkg --print-architecture 2>/dev/null || echo amd64)
PROGRAM=$PWD/server/tunnel-bin/aiw-tunnel-linux-$ARCH
T=$(mktemp -d /tmp/aiwmigrate.XXXXXX)
OUT=$T/out
. tests/linux/tunnel-clients.sh

check() {
  if eval "$2"; then
    echo "  PASS  $1"
  else
    echo "  FAIL  $1"
    errors=$((errors + 1))
    echo "---- output ----"; tail -40 "$OUT"
  fi
}
install_sh() { (cd server && AI_WORKER_LANG=en timeout 300 bash install.sh > "$OUT" 2>&1 < /dev/null); RESULT=$?; }
script() { AI_WORKER_LANG=en timeout 120 bash server/tunnel-server.sh "$@" > "$OUT" 2>&1 < /dev/null; RESULT=$?; }
board_list() {
  printf '%s' "$1" > "$BOARD_LIST.tmp"; chown ai-worker:ai-worker "$BOARD_LIST.tmp"; chmod 640 "$BOARD_LIST.tmp"; mv -f "$BOARD_LIST.tmp" "$BOARD_LIST"
}
phone_in() { [ "$(from_phone 2)" = 10.99.0.3 ]; }
mac_in() { [ "$(from_mac 2)" = 10.99.0.130 ]; }
both_in() { phone_in && mac_in; }
older_runs() { systemctl is-active --quiet wg-quick@wg0 && ip link show wg0 >/dev/null 2>&1 && ! systemctl is-active --quiet $SERVICE; }
newer_runs() { systemctl is-active --quiet $SERVICE && ! systemctl is-active --quiet wg-quick@wg0 && ! ip link show wg0 >/dev/null 2>&1; }
# the board's own reading of the status (board/tunnel.py), as its user, on a database of its own
# chính bảng đọc trạng thái (board/tunnel.py), bằng người dùng của nó, trên một cơ sở dữ liệu riêng
board_sees() {
  local d; d=$(mktemp -d); chown ai-worker "$d"
  sudo -u ai-worker env DATA_DIR="$d" TUNNEL_STATUS="$(sed -n 's/^TUNNEL_STATUS=//p' /etc/ai-worker.env)" python3 -c '
import sys, time; sys.path.insert(0, "/opt/ai-worker")
from board import tunnel
s = tunnel.server_status(time.time())
print(s.get("publicKey", ""), s.get("port", ""), int((s.get("handshakes") or {}).get(sys.argv[1], 0)) > 0)' "$1" 2>&1
  rm -rf "$d"
}
# the longest gap between two answers of a ping run with -D (its time stamps), in milliseconds
# khoảng trống dài nhất giữa hai lần trả lời của một ping chạy với -D (dấu thời gian của nó), tính bằng mili giây
longest_gap() { grep -o '^\[[0-9.]*\] [0-9]* bytes from' "$1" | tr -d '[]' | awk '{ if (p) { g = ($1 - p) * 1000; if (g > m) m = g }; p = $1 } END { printf "%d", m }'; }
cleanup() {
  [ -n "${PING_PHONE:-}" ] && kill "$PING_PHONE" 2>/dev/null
  [ -n "${PING_MAC:-}" ] && kill "$PING_MAC" 2>/dev/null
  clients_down
  systemctl disable --now $SERVICE wg-quick@wg0 ai-worker-tunnel-peers.path ai-worker-tunnel-peers.timer >/dev/null 2>&1
  rm -f /etc/systemd/system/$SERVICE.service /etc/systemd/system/ai-worker-tunnel-peers.* "$BIN" "$BIN.prev" /usr/local/lib/ai-worker/tunnel-peers.sh
  systemctl daemon-reload
  rm -rf "$NEW_DIR" /var/lib/ai-worker-tunnel-server /run/ai-worker-tunnel-peers; rmdir /run/ai-worker-tunnel-board 2>/dev/null
  [ -f "$OLD_CONF" ] && shred -u "$OLD_CONF"
  [ -n "${WG_DIR_MADE:-}" ] && rmdir /etc/wireguard 2>/dev/null
  userdel ai-worker-tunnel-server 2>/dev/null
  if command -v ufw >/dev/null; then ufw delete allow 51820/udp >/dev/null 2>&1; fi
  if [ -n "${BOARD_SAVED:-}" ]; then mv -f "$BOARD_SAVED" "$BOARD_LIST"; else rm -f "$BOARD_LIST"; fi
  if [ -d server/tunnel-bin.real ]; then rm -rf server/tunnel-bin; mv server/tunnel-bin.real server/tunnel-bin; fi
  rm -rf "$T"
}

[ "$(id -u)" = 0 ] || { echo "Run with sudo"; exit 1; }
[ -x "$PROGRAM" ] || { echo "No $PROGRAM: run sh packaging/build-tunnel-server.sh first"; exit 1; }
[ -f /etc/ai-worker.env ] && id ai-worker >/dev/null 2>&1 || { echo "Set the board up first (sudo bash tests/linux/test-server.sh)"; exit 1; }
[ ! -e "$OLD_CONF" ] && [ ! -e "$NEW_DIR" ] || { echo "This machine already has a tunnel: not touching it"; exit 1; }
for tool in wg-quick qrencode curl; do
  command -v $tool >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y -qq wireguard-tools qrencode curl >/dev/null
done
if [ -f "$BOARD_LIST" ]; then BOARD_SAVED=$(mktemp); cp -p "$BOARD_LIST" "$BOARD_SAVED"; fi
trap cleanup EXIT
clients_up

echo "== 1. The older setup"
# the older script writes into this folder (the package that made it may have been installed before and the folder since removed)
# script cũ ghi vào thư mục này (gói tạo ra nó có thể đã cài từ trước và thư mục đã bị xoá sau đó)
[ -d /etc/wireguard ] || { mkdir -p -m 700 /etc/wireguard; WG_DIR_MADE=1; }
if [ -z "${OLD_SCRIPT:-}" ] && git cat-file -e a5e459d:server/tunnel-server.sh 2>/dev/null; then
  OLD_SCRIPT=$T/old-tunnel-server.sh
  git show a5e459d:server/tunnel-server.sh > "$OLD_SCRIPT"
fi
PHONE_PRIV=$(wg genkey)
PHONE_KEY=$(printf '%s' "$PHONE_PRIV" | wg pubkey)
if [ -n "${OLD_SCRIPT:-}" ]; then
  AI_WORKER_LANG=en bash "$OLD_SCRIPT" "$IP" > "$OUT" 2>&1 < /dev/null
  check "the older script sets the tunnel up" 'grep -q "^DONE" "$OUT" && systemctl is-active --quiet wg-quick@wg0'
  printf '%s\n' "$PHONE_KEY" | AI_WORKER_LANG=en bash "$OLD_SCRIPT" --add phone-an "$IP" --key > "$OUT" 2>&1
  check "the older script adds a phone with --key at 10.99.0.3" 'grep -qx "Address = 10.99.0.3/32" "$OUT"'
else
  echo "  (no older script: its file written here)"
  ( umask 077; printf '[Interface]\nAddress = 10.99.0.1/24\nListenPort = 51820\nPrivateKey = %s\n\n[Peer]\n# the admin'"'"'s phone\nPublicKey = %s\nAllowedIPs = 10.99.0.2/32\n\n[Peer]\n# phone-an\nPublicKey = %s\nAllowedIPs = 10.99.0.3/32\n' \
      "$(wg genkey)" "$(wg genkey | wg pubkey)" "$PHONE_KEY" > "$OLD_CONF" )
  systemctl enable --now wg-quick@wg0 >/dev/null 2>&1
fi
OLD_PUB=$(wg show wg0 public-key)
# a peer added by hand on the running card only, as on 2026-11-29: it must come along
# một peer chỉ thêm tay vào card đang chạy, như ngày 2026-11-29: phải được mang theo
HAND_KEY=$(wg genkey | wg pubkey)
wg set wg0 peer "$HAND_KEY" allowed-ips 10.99.0.9/32
phone_up "$PHONE_PRIV" 10.99.0.3 "$OLD_PUB" 51820
check "the phone reaches the server through the older tunnel" 'until_true 10 phone_in'

mv server/tunnel-bin server/tunnel-bin.real
install_sh
check "install.sh without the program: the older root service, and how to get the program" '[ "$RESULT" = 0 ] && grep -q "Tunnel is ready (older setup)" "$OUT" && grep -q "server/tunnel-bin/" "$OUT" && older_runs'
mv server/tunnel-bin.real server/tunnel-bin
mac_up "$PROGRAM"
MAC_KEY=$(mac_pub)
board_list "10.99.0.130 $MAC_KEY
"
mac_setup 10.99.0.130 "$OLD_PUB" 51820
check "the computer let in by the board reaches the server through the older tunnel" 'until_true 90 mac_in'
check "the board sees the older status" 'until_true 70 "board_sees \"\$MAC_KEY\" | grep -qx \"\$OLD_PUB 51820 True\""'

echo "== 2. install.sh with the program: the switch"
ip netns exec $PHONE_NS ping -D -i 0.1 -W 1 "$IP" > "$T/ping-phone" 2>&1 & PING_PHONE=$!
ip netns exec $MAC_NS ping -D -i 0.1 -W 1 "$IP" > "$T/ping-mac" 2>&1 & PING_MAC=$!
sleep 2
install_sh
check "install.sh ends well and says it switched, with the same key and port" '[ "$RESULT" = 0 ] && grep -q "Switched in" "$OUT" && grep -q "Key $OLD_PUB, port 51820" "$OUT"'
check "it warned first about an SSH session through Tunnel" 'grep -q "if this SSH session goes through Tunnel" "$OUT"'
check "the new program runs, the older card and its service are stopped and off at boot" 'newer_runs && ! systemctl is-enabled --quiet wg-quick@wg0 && ! systemctl is-active --quiet ai-worker-tunnel-peers.timer'
check "same key, same port" '"$BIN" server-check "$NEW_DIR" | grep -qx "publicKey=$OLD_PUB" && "$BIN" server-check "$NEW_DIR" | grep -qx "port=51820"'
check "the devices of the older file came along with their names, and the one added by hand" '"$BIN" server-check "$NEW_DIR" | grep -q "^device=10.99.0.2 .* the admin.s phone$" && "$BIN" server-check "$NEW_DIR" | grep -qx "device=10.99.0.3 $PHONE_KEY phone-an" && "$BIN" server-check "$NEW_DIR" | grep -qx "device=10.99.0.9 $HAND_KEY added-by-hand-9"'
check "the phone, unchanged, reaches the server again" 'until_true 40 phone_in'
check "the computer, unchanged, reaches the server again" 'until_true 40 mac_in'
check "the board takes the new status, with the computer's handshake" 'until_true 20 "board_sees \"\$MAC_KEY\" | grep -qx \"\$OLD_PUB 51820 True\"" && grep -qx "TUNNEL_STATUS=$NEW_STATUS" /etc/ai-worker.env'
sleep 1
kill "$PING_PHONE" "$PING_MAC" 2>/dev/null; PING_PHONE=""; PING_MAC=""
GAP_PHONE=$(longest_gap "$T/ping-phone"); GAP_MAC=$(longest_gap "$T/ping-mac")
echo "  INFO  longest drop during the switch: phone ${GAP_PHONE} ms, computer ${GAP_MAC} ms; $(grep -o 'Switched in [0-9]* ms' "$OUT")"
check "the drop stayed under 20 seconds" '[ "$GAP_PHONE" -lt 20000 ] && [ "$GAP_MAC" -lt 20000 ]'
PID=$(systemctl show -p MainPID --value $SERVICE)
install_sh
check "install.sh again: ready, the service not restarted" '[ "$RESULT" = 0 ] && grep -q "Tunnel is ready: add computers" "$OUT" && [ "$(systemctl show -p MainPID --value $SERVICE)" = "$PID" ]'
printf '%s\n' "$(wg genkey | wg pubkey)" | AI_WORKER_LANG=en bash server/tunnel-server.sh --add tablet "$IP" --key > "$OUT" 2>&1
check "--add on the new program after the switch: the next free address" 'grep -qx "Address = 10.99.0.4/32" "$OUT"'

echo "== 3. --rollback by hand"
script --rollback
check "--rollback ends well, the older tunnel runs" '[ "$RESULT" = 0 ] && older_runs && [ "$(wg show wg0 public-key)" = "$OLD_PUB" ]'
check "the device added after the switch went into the older file" 'grep -q "^# tablet$" "$OLD_CONF" && wg show wg0 allowed-ips | grep -q "10.99.0.4/32"'
check "the new settings are shredded, the switch held" '[ ! -e "$NEW_DIR" ] && [ -f "$HELD" ]'
check "the phone and the computer reach the server again" 'until_true 90 both_in'
install_sh
check "install.sh does not switch again by itself, and says how" '[ "$RESULT" = 0 ] && grep -q "was undone" "$OUT" && grep -q -- "--migrate" "$OUT" && older_runs'

echo "== 4. A switch that fails"
rm -f "$HELD"
mv server/tunnel-bin server/tunnel-bin.real
mkdir server/tunnel-bin
cp server/tunnel-bin.real/aiw-tunnel-linux-$ARCH "$T/real-aiw-tunnel"
# a program that reads the settings well but does not come up as the server
# một chương trình đọc cấu hình tốt nhưng không lên được làm máy chủ
printf '#!/bin/sh\nif [ "$1" = server ]; then echo "simulated crash" >&2; exit 1; fi\nexec %s "$@"\n' "$T/real-aiw-tunnel" > server/tunnel-bin/aiw-tunnel-linux-$ARCH
chmod 755 server/tunnel-bin/aiw-tunnel-linux-$ARCH
(cd server/tunnel-bin && sha256sum aiw-tunnel-linux-$ARCH > SHA256SUMS)
(cd server && AI_WORKER_LANG=en AIW_TUNNEL_SWITCH_WAIT=4 timeout 300 bash install.sh > "$OUT" 2>&1 < /dev/null); RESULT=$?
check "install.sh says the switch failed and the tunnel went back" '[ "$RESULT" = 0 ] && grep -q "did not come up" "$OUT" && grep -q "simulated crash" "$OUT" && grep -q "The older tunnel runs again" "$OUT"'
check "the older tunnel runs, the new service is off" 'older_runs && ! systemctl is-enabled --quiet $SERVICE && [ ! -e "$NEW_DIR" ] && [ -f "$HELD" ]'
check "the phone and the computer still reach the server" 'until_true 90 both_in'
rm -rf server/tunnel-bin
mv server/tunnel-bin.real server/tunnel-bin

echo "== 5. --migrate by hand, then --cleanup-legacy"
script --cleanup-legacy
check "--cleanup-legacy before the switch: refused, nothing removed" '[ "$RESULT" = 1 ] && [ -f "$OLD_CONF" ]'
script --migrate
check "--migrate by hand ends well" '[ "$RESULT" = 0 ] && grep -q "Switched in" "$OUT" && newer_runs && [ ! -f "$HELD" ]'
check "the phone and the computer reach the server again" 'until_true 40 both_in'
script --migrate
check "--migrate a second time: refused" '[ "$RESULT" = 1 ] && grep -q "already runs" "$OUT"'
script --cleanup-legacy
check "--cleanup-legacy: the older settings and services gone, the tools named for removal" '[ "$RESULT" = 0 ] && [ ! -e "$OLD_CONF" ] && [ ! -e /etc/systemd/system/ai-worker-tunnel-peers.service ] && [ ! -e /usr/local/lib/ai-worker/tunnel-peers.sh ] && ! systemctl is-enabled --quiet wg-quick@wg0 && grep -q "apt-get remove" "$OUT"'
check "the tunnel keeps running for both" 'both_in'
script --rollback
check "--rollback after the clean-up: refused" '[ "$RESULT" = 1 ] && newer_runs'
install_sh
check "install.sh afterwards: ready on the new program" '[ "$RESULT" = 0 ] && grep -q "Tunnel is ready: add computers" "$OUT" && newer_runs'

echo
if [ "$errors" = 0 ]; then echo "All tunnel switch checks passed."; else echo "$errors check(s) failed."; journalctl -u $SERVICE -n 20 --no-pager; fi
exit "$errors"
