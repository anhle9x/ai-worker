#!/bin/bash
# Tries the Linux side of packaging/tunnel for real: the Tunnel server (the same program, `aiw-tunnel server`) in its own network namespace
# (the "board server" at 192.0.2.2), the tunnel service on this machine, and a small web server in the namespace that answers with the
# address it sees the request from. The computer is let in and taken out through the board's list, as on a real server.
# Tunnel on: the request arrives from 10.99.0.130 through the tunnel, while the encrypted packets themselves go out by the normal
# card (the mark and the rule). Tunnel off: the request arrives from the normal address, and the rule, the table and aiw0 are gone.
# Needs root and ip netns. Run from the repository root:
#   sudo bash tests/linux/test-tunnel-linux.sh <path to a Linux aiw-tunnel>
# or, to try the .deb as installed (its systemd service, a person in the sudo group, apt remove and purge):
#   sudo bash tests/linux/test-tunnel-linux.sh <path to ai-worker-tunnel_*.deb>
# It removes what it made.
# Thử thật phần Linux của packaging/tunnel: máy chủ Tunnel (cùng chương trình, `aiw-tunnel server`) trong vùng mạng riêng ("máy chủ bảng"
# ở 192.0.2.2), dịch vụ đường hầm trên máy này, và một web server nhỏ trong vùng mạng đó trả lời bằng địa chỉ nó thấy yêu cầu đến từ đâu.
# Máy khách được cho vào và gỡ ra qua danh sách của bảng, như trên máy chủ thật.
# Bật đường hầm: yêu cầu tới từ 10.99.0.130 qua đường hầm, còn chính gói đã mã hoá vẫn đi card thường (dấu và luật).
# Tắt: yêu cầu tới từ địa chỉ thường, và luật, bảng cùng aiw0 đều đã gỡ.
# Cần root và ip netns. Chạy ở thư mục gốc repo:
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
  [ -n "${SERVER:-}" ] && kill "$SERVER" 2>/dev/null
  [ -n "${SERVE:-}" ] && kill "$SERVE" 2>/dev/null
  [ -n "${WEB:-}" ] && kill "$WEB" 2>/dev/null
  ip netns del $NS 2>/dev/null
  ip link del aiwveth0 2>/dev/null
  [ -n "${DEB:-}" ] && dpkg -P ai-worker-tunnel >/dev/null 2>&1 && userdel aiwtestadmin 2>/dev/null
  rm -rf "$D" /run/ai-worker-tunnel.sock
}
trap cleanup EXIT

# the board server: a namespace joined by a veth pair, the Tunnel server on 51820 (its settings as tunnel-server.sh writes them), a web
# server on 192.0.2.2:8080
# máy chủ bảng: một vùng mạng nối bằng cặp veth, máy chủ Tunnel ở 51820 (cấu hình như tunnel-server.sh ghi), web server ở 192.0.2.2:8080
ip netns add $NS
ip link add aiwveth0 type veth peer name aiwveth1
ip link set aiwveth1 netns $NS
ip addr add 192.0.2.1/24 dev aiwveth0 && ip link set aiwveth0 up
ip -n $NS addr add 192.0.2.2/24 dev aiwveth1 && ip -n $NS link set aiwveth1 up && ip -n $NS link set lo up
mkdir -m 750 "$D/server"
: > "$D/peers"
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
# the server, from the same program as the computer's (from the .deb as installed)
# máy chủ, từ cùng chương trình với máy khách (từ gói .deb như khi đã cài)
SERVER_BIN=$BIN
if [ -n "$DEB" ]; then SERVER_BIN=/usr/bin/aiw-tunnel; fi
printf '[Interface]\nPrivateKey = %s\nListenPort = 51820\nAddress = 10.99.0.1/24\n' "$($SERVER_BIN genkey)" > "$D/server/server.conf"
chmod 640 "$D/server/server.conf"
SERVER_PUB=$($SERVER_BIN server-check "$D/server" | sed -n 's/^publicKey=//p')
TUNNEL_PEERS_FILE="$D/peers" RUNTIME_DIRECTORY="$D/run" ip netns exec $NS "$SERVER_BIN" server "$D/server" > "$D/server.log" 2>&1 & SERVER=$!
for _ in $(seq 25); do [ -s "$D/run/status" ] && break; sleep 0.2; done
check "the Tunnel server runs in the namespace" '[ -s "$D/run/status" ] && ip -n $NS -4 -o addr show dev aiws0 | grep -q " 10.99.0.1/24 "'
# the board's list: one line lets the computer in, an empty list takes it out; the server reads it within seconds
# danh sách của bảng: một dòng cho máy vào, danh sách rỗng gỡ máy ra; máy chủ đọc nó trong vài giây
let_in() { printf '10.99.0.130 %s\n' "$PUB" > "$D/peers.tmp" && mv -f "$D/peers.tmp" "$D/peers"; for _ in $(seq 25); do grep -qF "\"$PUB\":" "$D/run/status" && break; sleep 0.2; done; }
take_out() { : > "$D/peers.tmp" && mv -f "$D/peers.tmp" "$D/peers"; for _ in $(seq 25); do grep -qF "\"$PUB\":" "$D/run/status" || break; sleep 0.2; done; }
handshake() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["handshakes"].get(sys.argv[2], 0))' "$D/run/status" "$PUB"; }
PUB=$($BIN pubkey | python3 -c 'import json,sys; print(json.load(sys.stdin)["publicKey"])')
check "the service made a key and gives only the public half" '[ ${#PUB} = 44 ] && ! $BIN status | grep -q -i private'
let_in
printf 'Address = 10.99.0.130/32\n[Peer]\nPublicKey = %s\nEndpoint = 192.0.2.2:51820\nAllowedIPs = 192.0.2.2/32\nPersistentKeepalive = 25\n' \
  "$SERVER_PUB" | $BIN setup > "$D/setup.out"
check "the server's lines taken" 'grep -q "\"configured\":true" "$D/setup.out"'
check "before: the request comes from the normal address" '[ "$(curl -s --max-time 5 http://192.0.2.2:8080/)" = 192.0.2.1 ]'

$BIN on > /dev/null
sleep 2
check "on: the request comes through the tunnel" '[ "$(curl -s --max-time 5 http://192.0.2.2:8080/)" = 10.99.0.130 ]'
check "on: a handshake with the server" 'for _ in $(seq 60); do [ "$(handshake)" -gt 0 ] && break; sleep 0.25; done; [ "$(handshake)" -gt 0 ]'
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
  take_out
  $BIN on > /dev/null
  sleep 1
  check "peer removed, just on: still on while it waits" '$BIN status | grep -q "\"on\":true"'
  sleep 30
  check "no handshake: the service turned it off and says why" '$BIN status | grep -q "\"on\":false" && $BIN status | grep -q "\"stopped\":\"no-handshake\""'
  check "no handshake: the way to the server is open again" '[ "$(curl -s --max-time 5 http://192.0.2.2:8080/)" = 192.0.2.1 ] && ! ip link show aiw0 2>/dev/null'
  check "no handshake: it stays off" '[ "$(cat "$D/state")" = off ]'
  let_in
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
if [ "$errors" = 0 ]; then echo "ALL PASS"; else echo "$errors FAILED"; cat "$D/serve.log" "$D/server.log"; exit 1; fi
