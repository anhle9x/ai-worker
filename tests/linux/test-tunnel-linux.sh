#!/bin/bash
# Tries the Linux side of packaging/tunnel for real: a WireGuard server in its own network namespace (the "board server" at 192.0.2.2),
# the tunnel service on this machine, and a small web server in the namespace that answers with the address it sees the request from.
# Tunnel on: the request arrives from 10.99.0.130 through the tunnel, while the encrypted packets themselves go out by the normal
# card (the mark and the rule). Tunnel off: the request arrives from the normal address, and the rule, the table and aiw0 are gone.
# Needs root, ip netns, wg (wireguard-tools) and the kernel's wireguard module. Run from the repository root:
#   sudo bash tests/linux/test-tunnel-linux.sh <path to a Linux aiw-tunnel>
# or, to try the .deb as installed (its systemd service, a person in the sudo group, apt remove and purge):
#   sudo bash tests/linux/test-tunnel-linux.sh <path to ai-worker-tunnel_*.deb>
# It removes what it made.
# Thử thật phần Linux của packaging/tunnel: một máy chủ WireGuard trong vùng mạng riêng ("máy chủ bảng" ở 192.0.2.2), dịch vụ đường
# hầm trên máy này, và một web server nhỏ trong vùng mạng đó trả lời bằng địa chỉ nó thấy yêu cầu đến từ đâu.
# Bật đường hầm: yêu cầu tới từ 10.99.0.130 qua đường hầm, còn chính gói đã mã hoá vẫn đi card thường (dấu và luật).
# Tắt: yêu cầu tới từ địa chỉ thường, và luật, bảng cùng aiw0 đều đã gỡ.
# Cần root, ip netns, wg (wireguard-tools) và module wireguard của kernel. Chạy ở thư mục gốc repo:
#   sudo bash tests/linux/test-tunnel-linux.sh <đường dẫn tới aiw-tunnel bản Linux>
# hoặc, để thử gói .deb như khi đã cài (dịch vụ systemd, một người trong nhóm sudo, apt remove và purge):
#   sudo bash tests/linux/test-tunnel-linux.sh <đường dẫn tới ai-worker-tunnel_*.deb>
# Nó gỡ những gì nó tạo.
set -u
BIN=$(realpath "${1:?give the Linux aiw-tunnel or the .deb}")
errors=0
umask 077
D=$(mktemp -d /tmp/aiwtest.XXXXXX)
NS=aiwtest
check() { if eval "$2"; then echo "  PASS  $1"; else echo "  FAIL  $1"; errors=$((errors + 1)); fi; }
cleanup() {
  [ -n "${SERVE:-}" ] && kill "$SERVE" 2>/dev/null
  [ -n "${WEB:-}" ] && kill "$WEB" 2>/dev/null
  ip netns del $NS 2>/dev/null
  ip link del aiwveth0 2>/dev/null
  [ -n "${DEB:-}" ] && dpkg -P ai-worker-tunnel >/dev/null 2>&1 && userdel aiwtestadmin 2>/dev/null
  rm -rf "$D" /run/ai-worker-tunnel.sock "${KEY:-/nonexistent}"
}
trap cleanup EXIT

# the board server: a namespace joined by a veth pair, WireGuard on 51820, a web server on 192.0.2.2:8080
# máy chủ bảng: một vùng mạng nối bằng cặp veth, WireGuard ở 51820, web server ở 192.0.2.2:8080
ip netns add $NS
ip link add aiwveth0 type veth peer name aiwveth1
ip link set aiwveth1 netns $NS
ip addr add 192.0.2.1/24 dev aiwveth0 && ip link set aiwveth0 up
ip -n $NS addr add 192.0.2.2/24 dev aiwveth1 && ip -n $NS link set aiwveth1 up && ip -n $NS link set lo up
# Ubuntu's AppArmor profile lets wg read keys only under /etc/wireguard
# hồ sơ AppArmor của Ubuntu chỉ cho wg đọc khoá trong /etc/wireguard
mkdir -p /etc/wireguard
KEY=/etc/wireguard/aiwtest-server.key
wg genkey > "$KEY"
ip -n $NS link add wg0 type wireguard
ip -n $NS addr add 10.99.0.1/24 dev wg0
ip netns exec $NS wg set wg0 listen-port 51820 private-key "$KEY"
ip -n $NS link set wg0 up
cat > "$D/web.py" <<'EOF'
import http.server
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.end_headers(); self.wfile.write(self.client_address[0].encode())
    def log_message(self, *a): pass
http.server.HTTPServer(("192.0.2.2", 8080), H).serve_forever()
EOF
ip netns exec $NS python3 "$D/web.py" & WEB=$!

# the computer: its key made by the service itself, given to the server like /tunnel/enroll would, then the server's lines given back
# máy khách: khoá do chính dịch vụ tạo, đưa cho máy chủ như /tunnel/enroll sẽ làm, rồi các dòng của máy chủ được đưa lại
DEB=""
case "$BIN" in
  *.deb)
    DEB=$BIN
    dpkg -i "$DEB" > "$D/serve.log" 2>&1
    check "the .deb installs and its service runs" '[ "$(systemctl is-active ai-worker-tunnel)" = active ]'
    for _ in $(seq 20); do [ -S /run/ai-worker-tunnel.sock ] && break; sleep 0.2; done
    # from here on the commands run as a person in the sudo group, as the AI Worker icon would
    # từ đây các lệnh chạy bằng một người trong nhóm sudo, như biểu tượng AI Worker
    # a person made for the test, in the sudo group, with no password
    # một người dùng tạo cho bài thử, trong nhóm sudo, không có mật khẩu
    useradd --no-create-home --shell /usr/sbin/nologin --groups sudo aiwtestadmin
    BIN="sudo -u aiwtestadmin /usr/bin/aiw-tunnel"
    check "a person outside the sudo group is refused" '! sudo -u nobody /usr/bin/aiw-tunnel status 2>/dev/null | grep -q "\"on\""'
    ;;
  *) AIW_TUNNEL_NO_HANDSHAKE_SECONDS=15 "$BIN" serve "$D/tunnel.conf" 2> "$D/serve.log" & SERVE=$!
     for _ in $(seq 20); do [ -S /run/ai-worker-tunnel.sock ] && break; sleep 0.2; done ;;
esac
PUB=$($BIN pubkey | python3 -c 'import json,sys; print(json.load(sys.stdin)["publicKey"])')
check "the service made a key and gives only the public half" '[ ${#PUB} = 44 ] && ! $BIN status | grep -q -i private'
ip netns exec $NS wg set wg0 peer "$PUB" allowed-ips 10.99.0.130/32
printf 'Address = 10.99.0.130/32\n[Peer]\nPublicKey = %s\nEndpoint = 192.0.2.2:51820\nAllowedIPs = 192.0.2.2/32\nPersistentKeepalive = 25\n' \
  "$(ip netns exec $NS wg show wg0 public-key)" | $BIN setup > "$D/setup.out"
check "the server's lines taken" 'grep -q "\"configured\":true" "$D/setup.out"'
check "before: the request comes from the normal address" '[ "$(curl -s --max-time 5 http://192.0.2.2:8080/)" = 192.0.2.1 ]'

$BIN on > /dev/null
sleep 2
check "on: the request comes through the tunnel" '[ "$(curl -s --max-time 5 http://192.0.2.2:8080/)" = 10.99.0.130 ]'
check "on: a handshake with the server" '[ "$(ip netns exec $NS wg show wg0 latest-handshakes | cut -f2)" -gt 0 ]'
check "on: the rule and the table are there" 'ip -4 rule | grep -q "not from all fwmark 0xca9f lookup 51871" && ip -4 route show table 51871 | grep -q "192.0.2.2 dev aiw0"'
check "on: the encrypted packets leave by the normal card" '[ "$(ip -4 route get 192.0.2.2 mark 51871 | grep -o "dev [a-z0-9]*")" = "dev aiwveth0" ]'
check "status says on, never a key" '$BIN status | grep -q "\"on\":true" && ! $BIN status | grep -qi "privatekey"'

$BIN off > /dev/null
sleep 1
check "off: the request comes from the normal address again" '[ "$(curl -s --max-time 5 http://192.0.2.2:8080/)" = 192.0.2.1 ]'
check "off: no rule, no table, no aiw0" '! ip -4 rule | grep -q 51871 && [ -z "$(ip -4 route show table 51871 2>/dev/null)" ] && ! ip link show aiw0 2>/dev/null'

# the server forgets this computer while its tunnel is on (the peer removed): with no handshake the service turns the tunnel off by itself,
# so the way to the server is not blocked, and says why. Only with the program itself, where the wait is cut to 15 seconds
# máy chủ quên máy này trong lúc đường hầm đang bật (peer bị gỡ): không bắt tay được thì dịch vụ tự tắt đường hầm, để đường tới máy chủ
# không bị chặn, và nói lý do. Chỉ thử với chính chương trình, nơi thời gian chờ được rút còn 15 giây
if [ -z "$DEB" ]; then
  ip netns exec $NS wg set wg0 peer "$PUB" remove
  $BIN on > /dev/null
  sleep 1
  check "peer removed, just on: still on while it waits" '$BIN status | grep -q "\"on\":true"'
  sleep 30
  check "no handshake: the service turned it off and says why" '$BIN status | grep -q "\"on\":false" && $BIN status | grep -q "\"stopped\":\"no-handshake\""'
  check "no handshake: the way to the server is open again" '[ "$(curl -s --max-time 5 http://192.0.2.2:8080/)" = 192.0.2.1 ] && ! ip link show aiw0 2>/dev/null'
  check "no handshake: it stays off" '[ "$(cat "$D/state")" = off ]'
  ip netns exec $NS wg set wg0 peer "$PUB" allowed-ips 10.99.0.130/32
  $BIN on > /dev/null
  sleep 2
  check "on again by hand: through the tunnel, the reason cleared" '[ "$(curl -s --max-time 5 http://192.0.2.2:8080/)" = 10.99.0.130 ] && ! $BIN status | grep -q stopped'
fi

$BIN on > /dev/null
sleep 1
if [ -n "$DEB" ]; then
  dpkg -r ai-worker-tunnel >/dev/null 2>&1
  check "apt remove stops it and removes everything, the key stays" '! ip -4 rule | grep -q 51871 && ! ip link show aiw0 2>/dev/null && [ -f /var/lib/ai-worker-tunnel/tunnel.conf ]'
  dpkg -P ai-worker-tunnel >/dev/null 2>&1
  check "apt purge shreds the key" '[ ! -e /var/lib/ai-worker-tunnel ]'
else
  kill "$SERVE"; wait "$SERVE" 2>/dev/null; SERVE=""
  check "the service stopping removes everything" '! ip -4 rule | grep -q 51871 && ! ip link show aiw0 2>/dev/null'
fi

echo
if [ "$errors" = 0 ]; then echo "ALL PASS"; else echo "$errors FAILED"; cat "$D/serve.log"; exit 1; fi
