# Sourced by tests/linux/test-tunnel-server.sh and test-tunnel-migrate.sh: the devices that use the board server's tunnel, each in a
# network namespace of its own behind a bridge that holds the server's "public" IP ($IP, on this machine):
#   - a phone: the kernel's own tunnel card set up by wg-quick, from exactly the lines tunnel-server.sh prints (what the phone app takes
#     from the QR code), to show that the official app on a phone keeps working with the server;
#   - a computer: the real aiw-tunnel client service, given its lines as /tunnel/enroll would.
# A small web server on $IP:8099 answers with the address it sees each request from: 10.99.0.x means it came through the tunnel.
# The kernel's tunnel tools are used here only, to play the phone. Needs root, ip netns, wg-quick and curl.
# Được tests/linux/test-tunnel-server.sh và test-tunnel-migrate.sh nạp vào: các thiết bị dùng đường hầm của máy chủ bảng, mỗi thiết bị
# một vùng mạng riêng sau một cầu nối mang IP "công khai" của máy chủ ($IP, nằm trên máy này):
#   - một điện thoại: card đường hầm của chính kernel do wg-quick dựng, từ đúng các dòng tunnel-server.sh in ra (thứ app điện thoại nhận
#     từ mã QR), để chứng minh app chính thức trên điện thoại vẫn dùng được với máy chủ;
#   - một máy tính: dịch vụ aiw-tunnel khách thật, nhận các dòng của nó như /tunnel/enroll sẽ đưa.
# Một web server nhỏ ở $IP:8099 trả lời bằng địa chỉ nó thấy yêu cầu đến từ đâu: 10.99.0.x nghĩa là đi qua đường hầm.
# Bộ công cụ đường hầm của kernel chỉ dùng ở đây, để đóng vai điện thoại. Cần root, ip netns, wg-quick và curl.

IP=${IP:-198.51.100.77}
PHONE_NS=aiwtphone
MAC_NS=aiwtmac
PHONE_CONF=/etc/wireguard/aiwtp.conf

clients_up() {
  CL=$(mktemp -d /tmp/aiwclients.XXXXXX)
  clients_gone
  ip link add aiwtbr type bridge
  ip addr add "$IP/24" dev aiwtbr
  ip link set aiwtbr up
  local n=20 ns
  for ns in $PHONE_NS $MAC_NS; do
    n=$((n + 1))
    ip netns add $ns
    ip link add "${ns}0" type veth peer name "${ns}1"
    ip link set "${ns}0" master aiwtbr
    ip link set "${ns}0" up
    ip link set "${ns}1" netns $ns
    ip -n $ns addr add "198.51.100.$n/24" dev "${ns}1"
    ip -n $ns link set "${ns}1" up
    ip -n $ns link set lo up
  done
  cat > "$CL/web.py" <<'EOF'
import http.server, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.end_headers(); self.wfile.write(self.client_address[0].encode())
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer((sys.argv[1], 8099), H).serve_forever()
EOF
  python3 "$CL/web.py" "$IP" & WEB=$!
  sleep 0.5
}

# phone_up <private key> <address> <server public key> <port>: the lines of the QR code, set up by the kernel's tools in the phone's namespace.
# The endpoint is also the one address routed into the tunnel: a phone's system keeps the app's own encrypted packets out of the tunnel,
# and here the three lines of Table, FwMark and the rule do the same (the way those tools route everything), the QR lines unchanged.
# phone_up <khoá riêng> <địa chỉ> <khoá công khai máy chủ> <cổng>: các dòng của mã QR, dựng bằng công cụ kernel trong vùng mạng của điện thoại.
# Điểm đến cũng chính là địa chỉ duy nhất được route vào đường hầm: hệ điều hành điện thoại giữ gói đã mã hoá của chính app ngoài đường hầm,
# còn ở đây ba dòng Table, FwMark và luật làm đúng việc đó (cách các công cụ đó route mọi thứ), các dòng của mã QR giữ nguyên.
phone_up() {
  [ -d /etc/wireguard ] || { mkdir -p -m 700 /etc/wireguard; WG_DIR_MADE=1; }
  ( umask 077; printf '[Interface]\nPrivateKey = %s\nAddress = %s/32\nTable = 51820\nFwMark = 51820\nPostUp = ip -4 rule add not fwmark 51820 table 51820\nPostDown = ip -4 rule del not fwmark 51820 table 51820\n\n[Peer]\nPublicKey = %s\nEndpoint = %s:%s\nAllowedIPs = %s/32\nPersistentKeepalive = 25\n' \
      "$1" "$2" "$3" "$IP" "$4" "$IP" > "$PHONE_CONF" )
  ip netns exec $PHONE_NS wg-quick up aiwtp > "$CL/phone.log" 2>&1
}
phone_down() { ip netns exec $PHONE_NS wg-quick down aiwtp > /dev/null 2>&1; }
from_phone() { ip netns exec $PHONE_NS curl -s --max-time "${1:-3}" "http://$IP:8099/"; }
phone_handshake() { ip netns exec $PHONE_NS wg show aiwtp latest-handshakes | cut -f2; }

# the computer: the aiw-tunnel client service in its namespace; mac_pub prints the key the service made
# máy tính: dịch vụ aiw-tunnel khách trong vùng mạng của nó; mac_pub in khoá dịch vụ đã tạo
mac_up() {
  CLIENT=$1
  ip netns exec $MAC_NS "$CLIENT" serve "$CL/tunnel.conf" > "$CL/mac.log" 2>&1 & MAC_SERVE=$!
  for _ in $(seq 25); do [ -S /run/ai-worker-tunnel.sock ] && break; sleep 0.2; done
}
mac_pub() { "$CLIENT" pubkey | python3 -c 'import json,sys; print(json.load(sys.stdin)["publicKey"])'; }
# mac_setup <address> <server public key> <port>, then on
# mac_setup <địa chỉ> <khoá công khai máy chủ> <cổng>, rồi bật
mac_setup() {
  printf 'Address = %s/32\n[Peer]\nPublicKey = %s\nEndpoint = %s:%s\nAllowedIPs = %s/32\nPersistentKeepalive = 25\n' "$1" "$2" "$IP" "$3" "$IP" | "$CLIENT" setup > /dev/null
  "$CLIENT" on > /dev/null
}
from_mac() { ip netns exec $MAC_NS curl -s --max-time "${1:-3}" "http://$IP:8099/"; }

# until <seconds> <command>: true as soon as the command is, false after the seconds
# until <giây> <lệnh>: đúng ngay khi lệnh đúng, sai sau số giây đó
until_true() {
  local end=$((SECONDS + $1)); shift
  while [ $SECONDS -lt $end ]; do eval "$1" && return 0; sleep 0.5; done
  return 1
}

# the kernel's tunnel card holds its namespace alive: it is deleted by name first, then the namespaces and the links on this side
# card đường hầm của kernel giữ vùng mạng của nó sống: xoá card theo tên trước, rồi các vùng mạng và các liên kết ở phía này
clients_gone() {
  ip -n $PHONE_NS link del aiwtp 2>/dev/null
  ip netns del $PHONE_NS 2>/dev/null
  ip netns del $MAC_NS 2>/dev/null
  ip link del "${PHONE_NS}0" 2>/dev/null
  ip link del "${MAC_NS}0" 2>/dev/null
  ip link del aiwtbr 2>/dev/null
  true
}
clients_down() {
  if [ -n "${MAC_SERVE:-}" ]; then kill "$MAC_SERVE" 2>/dev/null; wait "$MAC_SERVE" 2>/dev/null; fi
  MAC_SERVE=""
  phone_down
  if [ -n "${WEB:-}" ]; then kill "$WEB" 2>/dev/null; fi
  clients_gone
  rm -f "$PHONE_CONF" /run/ai-worker-tunnel.sock
  [ -n "${WG_DIR_MADE:-}" ] && rmdir /etc/wireguard 2>/dev/null
  rm -rf "${CL:-/nonexistent}"
}
