#!/bin/bash
# One admin's phone reaches the dashboard and /admin from any network (home, 4G) through the Tunnel, without opening the login to the Internet.
# Một điện thoại của quản trị tới được bảng nhóm và /admin từ mọi mạng (ở nhà, 4G) qua Tunnel, không mở trang đăng nhập ra Internet.
# The server's end of the tunnel is AI Worker's own program (aiw-tunnel server, built by packaging/build-tunnel-server.sh into tunnel-bin/),
# run by the service ai-worker-tunnel-server as a user of its own that keeps only the right to change the network.
# Đầu máy chủ của đường hầm là chương trình của chính AI Worker (aiw-tunnel server, dựng bằng packaging/build-tunnel-server.sh vào tunnel-bin/),
# do dịch vụ ai-worker-tunnel-server chạy bằng một người dùng riêng chỉ giữ quyền đổi cấu hình mạng.
#   sudo bash tunnel-server.sh <the server's public IP>        set it up, with the first phone (QR code)
#   sudo bash tunnel-server.sh --add <name> <IP> [--key]       one more phone (QR code), or with --key a computer whose app made its own key
#   sudo bash tunnel-server.sh --status                        each device with its last handshake
#   sudo bash tunnel-server.sh --migrate                       move a server set up before 0.71.0 to this program: same key, same port
#   sudo bash tunnel-server.sh --rollback                      go back to that older setup
#   sudo bash tunnel-server.sh --cleanup-legacy                once it runs well: remove the older setup for good
#   sudo bash tunnel-server.sh --update-service                install.sh's part: put the program of this copy of server/ in place
#   sudo bash tunnel-server.sh <IP công khai của máy chủ>     dựng, kèm điện thoại đầu tiên (mã QR)
#   sudo bash tunnel-server.sh --add <tên> <IP> [--key]        thêm một điện thoại (mã QR), hoặc với --key một máy tính mà app tự tạo khoá
#   sudo bash tunnel-server.sh --status                        mỗi thiết bị kèm lần bắt tay gần nhất
#   sudo bash tunnel-server.sh --migrate                       chuyển máy chủ dựng trước 0.71.0 sang chương trình này: giữ khoá, giữ cổng
#   sudo bash tunnel-server.sh --rollback                      quay lại cách dựng cũ đó
#   sudo bash tunnel-server.sh --cleanup-legacy                khi đã chạy ổn: gỡ hẳn cách dựng cũ
#   sudo bash tunnel-server.sh --update-service                phần của install.sh: đặt chương trình của bản server/ này vào chỗ
# See docs/INSTALL.md, "The Admin page from a phone away from the office". Only traffic to the server's own IP goes through the tunnel;
# Caddy, the webhook and every other service are left as they are.
# Xem docs/INSTALL.vi.md, "Trang Quản trị từ điện thoại ở ngoài văn phòng". Chỉ lưu lượng tới đúng IP của máy chủ đi qua đường hầm;
# Caddy, webhook và mọi dịch vụ khác giữ nguyên.
set -euo pipefail

case "${AI_WORKER_LANG:-${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}}" in
  vi*) AI_WORKER_LANG=vi ;;
  *) AI_WORKER_LANG=en ;;
esac
say() { if [ "$AI_WORKER_LANG" = vi ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }
# install.sh runs --migrate apart from the SSH session (systemd-run) and reads what it said from this file afterwards
# install.sh chạy --migrate tách khỏi phiên SSH (systemd-run) và đọc lại những gì nó nói từ file này sau đó
if [ -n "${AIW_TUNNEL_LOG:-}" ]; then exec >> "$AIW_TUNNEL_LOG" 2>&1; fi

# the tunnel's own small network: the server is .1, the first phone .2, each device added here the lowest free number up to .127;
# the board gives .128 to .254 to the computers it lets in (board/tunnel.py)
# mạng nhỏ riêng của đường hầm: máy chủ là .1, điện thoại đầu tiên là .2, mỗi thiết bị thêm ở đây lấy số trống nhỏ nhất tới .127;
# bảng cấp .128 tới .254 cho các máy nó cho vào (board/tunnel.py)
NET=10.99.0
PORT=51820
DIR=/etc/ai-worker-tunnel-server
SERVER_CONF=$DIR/server.conf
DEVICES=$DIR/devices.conf
SERVICE=ai-worker-tunnel-server
SVC_USER=ai-worker-tunnel-server
UNIT=/etc/systemd/system/$SERVICE.service
LIB=/usr/local/lib/ai-worker
BIN=$LIB/aiw-tunnel
STATE=/var/lib/ai-worker-tunnel-server
# an automatic switch that failed, or a --rollback: install.sh does not switch again by itself while this file is there
# một lần tự chuyển bị hỏng, hoặc một lần --rollback: install.sh không tự chuyển lại khi còn file này
HELD=$STATE/held
STATUS=/run/ai-worker-tunnel-server/status
BOARD_LIST=/opt/ai-worker/data/tunnel/peers
# The setup from before 0.71.0, read only to move from it (--migrate), go back to it (--rollback) or remove it (--cleanup-legacy):
# a kernel card set up from LEGACY_CONF by the LEGACY_UNIT service, and the root service LEGACY_PEERS that applied the board's list to it.
# Cách dựng trước 0.71.0, chỉ đọc để chuyển khỏi nó (--migrate), quay lại nó (--rollback) hay gỡ nó (--cleanup-legacy):
# một card kernel dựng từ LEGACY_CONF bởi dịch vụ LEGACY_UNIT, và dịch vụ root LEGACY_PEERS áp danh sách của bảng lên card đó.
LEGACY_CONF=/etc/wireguard/wg0.conf
LEGACY_UNIT=wg-quick@wg0
LEGACY_CARD=wg0
LEGACY_PEERS=ai-worker-tunnel-peers
HERE=$(cd "$(dirname "$0")" && pwd)

usage() {
  say "Usage: sudo bash $0 <the server's public IP> | --add <name> <IP> [--key] | --status | --migrate | --rollback | --cleanup-legacy" "Cách dùng: sudo bash $0 <IP công khai của máy chủ> | --add <tên> <IP> [--key] | --status | --migrate | --rollback | --cleanup-legacy"
}
MODE=first
NAME=""
IP=""
WITH_KEY=0
case "${1:-}" in
  --add)
    MODE=add
    NAME="${2:-}"
    IP="${3:-}"
    case "${4:-}" in
      "") ;;
      --key) WITH_KEY=1 ;;
      *)
        say "Unknown option: $4. Usage: sudo bash $0 --add <name> <the server's public IP> [--key]" "Tuỳ chọn lạ: $4. Cách dùng: sudo bash $0 --add <tên> <IP công khai của máy chủ> [--key]"
        exit 1
        ;;
    esac
    ;;
  --status|--migrate|--rollback|--cleanup-legacy|--update-service)
    MODE=${1#--}
    if [ $# != 1 ]; then usage; exit 1; fi
    ;;
  -*) usage; exit 1 ;;
  *) IP="${1:-}" ;;
esac

if [ "$(id -u)" != 0 ]; then
  say "Run it with: sudo bash $0 <the server's public IP>" "Hãy chạy bằng: sudo bash $0 <IP công khai của máy chủ>"
  exit 1
fi

# ---- the program and its service
# ---- chương trình và dịch vụ của nó

# the program built for this machine's processor in tunnel-bin/ (packaging/build-tunnel-server.sh), checked against SHA256SUMS;
# SRC_BIN stays empty when this copy of server/ has none
# chương trình dựng cho bộ xử lý của máy này trong tunnel-bin/ (packaging/build-tunnel-server.sh), đối chiếu với SHA256SUMS;
# SRC_BIN để trống khi bản server/ này không có
SRC_BIN=""
pick_binary() {
  local arch
  case "$(uname -m)" in
    x86_64|amd64) arch=amd64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) return 0 ;;
  esac
  [ -f "$HERE/tunnel-bin/aiw-tunnel-linux-$arch" ] || return 0
  if [ -f "$HERE/tunnel-bin/SHA256SUMS" ] && ! (cd "$HERE/tunnel-bin" && grep " aiw-tunnel-linux-$arch\$" SHA256SUMS | sha256sum -c - >/dev/null 2>&1); then
    say "✘ tunnel-bin/aiw-tunnel-linux-$arch does not match tunnel-bin/SHA256SUMS: build it again and copy server/ again. Nothing changed." "✘ tunnel-bin/aiw-tunnel-linux-$arch không khớp tunnel-bin/SHA256SUMS: dựng lại rồi chép lại server/. Chưa sửa gì."
    exit 1
  fi
  SRC_BIN=$HERE/tunnel-bin/aiw-tunnel-linux-$arch
}
no_program() {
  say "The Tunnel server program is not here ($HERE/tunnel-bin/). On the computer that copies server/ to this machine run: sh packaging/build-tunnel-server.sh, then copy server/ again. Without Go there, take aiw-tunnel-linux-amd64 (or -arm64) and SHA256SUMS of your version from the project's Releases page on GitHub and put them in server/tunnel-bin/. Nothing changed." "Chưa có chương trình máy chủ Tunnel ($HERE/tunnel-bin/). Ở máy chép server/ lên máy này chạy: sh packaging/build-tunnel-server.sh, rồi chép lại server/. Máy đó không có Go thì lấy aiw-tunnel-linux-amd64 (hoặc -arm64) và SHA256SUMS của phiên bản bạn dùng ở trang Releases của dự án trên GitHub rồi đặt vào server/tunnel-bin/. Chưa sửa gì."
}

# Puts the program, the service's user and its unit in place. BIN_CHANGED / UNIT_CHANGED say what is new. The program it replaces is kept
# as .prev. The unit: a user of its own, only CAP_NET_ADMIN, only /dev/net/tun, the system read-only; the group of the board (ai-worker)
# to read the board's list (DATA_DIR/tunnel, mode 750, the list 640).
# Đặt chương trình, người dùng của dịch vụ và unit của nó vào chỗ. BIN_CHANGED / UNIT_CHANGED cho biết cái gì mới. Chương trình bị thay
# được giữ thành .prev. Unit: người dùng riêng, chỉ CAP_NET_ADMIN, chỉ /dev/net/tun, hệ thống chỉ đọc; nhóm của bảng (ai-worker) để đọc
# danh sách của bảng (DATA_DIR/tunnel, quyền 750, danh sách 640).
BIN_CHANGED=0
UNIT_CHANGED=0
put_service() {
  install -d -m 0755 "$LIB"
  if [ -n "$SRC_BIN" ] && ! cmp -s "$SRC_BIN" "$BIN"; then
    if [ -f "$BIN" ]; then cp -p "$BIN" "$BIN.prev"; fi
    install -m 0755 -o root -g root "$SRC_BIN" "$BIN.new"
    mv -f "$BIN.new" "$BIN"
    BIN_CHANGED=1
  fi
  id "$SVC_USER" >/dev/null 2>&1 || useradd --system --user-group --no-create-home --home-dir /nonexistent --shell /usr/sbin/nologin "$SVC_USER"
  install -d -m 0750 -o root -g "$SVC_USER" "$DIR"
  install -d -m 0700 "$STATE"
  if id ai-worker >/dev/null 2>&1; then install -d -m 0750 -o ai-worker -g ai-worker "$(dirname "$BOARD_LIST")"; fi
  local supp=""
  if getent group ai-worker >/dev/null; then supp="SupplementaryGroups=ai-worker"; fi
  local new
  new=$(mktemp)
  # the board's folder, alone and read-only, at a place of its own: the service needs no way through the rest of the board's data
  # thư mục của bảng, riêng nó và chỉ đọc, ở một chỗ riêng: dịch vụ không cần đường đi qua phần dữ liệu còn lại của bảng
  cat > "$new" <<UNIT
[Unit]
Description=AI Worker Tunnel server: the board server's end of the tunnel
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=$SVC_USER
Group=$SVC_USER
$supp
BindReadOnlyPaths=-$(dirname "$BOARD_LIST"):/run/ai-worker-tunnel-board
Environment=TUNNEL_PEERS_FILE=/run/ai-worker-tunnel-board/$(basename "$BOARD_LIST")
ExecStart=$BIN server $DIR
ExecReload=/bin/kill -HUP \$MAINPID
Restart=always
RestartSec=2
RuntimeDirectory=ai-worker-tunnel-server
RuntimeDirectoryMode=0755
AmbientCapabilities=CAP_NET_ADMIN
CapabilityBoundingSet=CAP_NET_ADMIN
NoNewPrivileges=true
DevicePolicy=closed
DeviceAllow=/dev/net/tun rw
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectKernelLogs=true
ProtectControlGroups=true
ProtectClock=true
ProtectHostname=true
RestrictSUIDSGID=true
RestrictNamespaces=true
RestrictRealtime=true
LockPersonality=true
MemoryDenyWriteExecute=true
SystemCallArchitectures=native
RestrictAddressFamilies=AF_INET AF_INET6 AF_NETLINK AF_UNIX
UMask=0022

[Install]
WantedBy=multi-user.target
UNIT
  if cmp -s "$new" "$UNIT"; then
    rm -f "$new"
  else
    install -m 0644 "$new" "$UNIT"
    rm -f "$new"
    systemctl daemon-reload
    UNIT_CHANGED=1
  fi
}

# the service is up when the card has the server's address, the UDP port is open and the status names the key: within $1 seconds
# dịch vụ đã lên khi card có địa chỉ của máy chủ, cổng UDP đang mở và trạng thái ghi đúng khoá: trong vòng $1 giây
wait_up() {
  local want_key=$2 port=$3 i card ports
  for i in $(seq 1 $(( $1 * 5 ))); do
    if systemctl is-active --quiet "$SERVICE"; then
      card=$(ip -4 -o addr show dev aiws0 2>/dev/null || true)
      ports=$(ss -H -lun 2>/dev/null || true)
      case "$card" in *" $NET.1/24 "*)
        case "$ports" in *":$port "*)
          if [ -f "$STATUS" ] && grep -qF "\"publicKey\":\"$want_key\"" "$STATUS"; then return 0; fi ;;
        esac ;;
      esac
    fi
    sleep 0.2
  done
  return 1
}

# what the running server says about itself, from the same reader the service uses
# những gì máy chủ đang chạy nói về chính nó, từ cùng bộ đọc mà dịch vụ dùng
SERVER_PUB=""
read_server() {
  local info
  info=$("$BIN" server-check "$DIR" "$@") || return 1
  SERVER_PUB=$(printf '%s\n' "$info" | sed -n 's/^publicKey=//p')
  PORT=$(printf '%s\n' "$info" | sed -n 's/^port=//p')
  DEVICE_LINES=$(printf '%s\n' "$info" | sed -n 's/^device=//p')
}

# a private file of the folder: root writes, the service's group reads
# một file riêng của thư mục: root ghi, nhóm của dịch vụ đọc
own() { chown root:"$SVC_USER" "$@"; chmod 640 "$@"; }

# the IP checks of a first run and of --add
# các bước kiểm IP của lần dựng đầu và của --add
check_ip() {
  if ! printf '%s' "$IP" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
    say "Give the server's public IPv4 address, the one the board's name points to: sudo bash $0 203.0.113.10" "Hãy ghi IPv4 công khai của máy chủ, địa chỉ mà tên miền của bảng trỏ tới: sudo bash $0 203.0.113.10"
    exit 1
  fi
  # the addresses read once into a variable: with pipefail, grep -q stopping early would make `ip ... | grep -q` fail on a machine with many
  # network cards (Docker, Tailscale), and the checks would answer wrong
  # đọc địa chỉ một lần vào biến: với pipefail, grep -q dừng sớm làm `ip ... | grep -q` lỗi trên máy nhiều card mạng (Docker, Tailscale),
  # và các bước kiểm sẽ trả lời sai
  ADDRS=$(ip -4 -o addr)
  # behind NAT the phone's packets for the public IP would not be delivered on this machine: not handled here
  # sau NAT, gói của điện thoại gửi tới IP công khai sẽ không được giao trên máy này: script không xử lý trường hợp đó
  case "$ADDRS" in
    *" $IP/"*) ;;
    *)
      say "$IP is not on this machine (behind NAT?). This script only handles a server that holds its public IP: nothing changed." "$IP không nằm trên máy này (máy sau NAT?). Script chỉ dùng cho máy chủ giữ IP công khai của chính nó: chưa sửa gì."
      exit 1
      ;;
  esac
}

# a phone gets its keys made here and leaves with a QR code; its private key is then shredded
# điện thoại được tạo khoá tại đây và nhận cấu hình qua mã QR; khoá riêng của nó sau đó bị huỷ
show_qr() {
  echo
  say "=== On the phone: open the WireGuard app, tap +, choose 'Scan from QR code' and scan this code. Do not photograph or send it: it holds the phone's key. ===" "=== Trên điện thoại: mở app WireGuard, bấm +, chọn 'Quét từ mã QR' rồi quét mã này. Đừng chụp hay gửi mã: trong đó có khoá của điện thoại. ==="
  qrencode -t ansiutf8 < "$D/phone.conf"
  # with nobody at a terminal (a test, a pipe), nothing to wait for: the keys are shredded at once
  # không có ai ở terminal (bài thử, đường ống) thì không có gì để chờ: khoá bị huỷ ngay
  if (: < /dev/tty) 2>/dev/null; then
    say "Once scanned and named, press Enter to shred the temporary keys on the server..." "Quét xong, đặt tên rồi bấm Enter để huỷ khoá tạm trên máy chủ..."
    read -r _ < /dev/tty
  fi
  shred -u "$D"/*
  rmdir "$D"
}
# on the device, only the server's own IP goes through the tunnel: everything else stays on the device's network
# trên thiết bị, chỉ IP của máy chủ đi qua đường hầm: mọi thứ khác vẫn đi mạng của thiết bị
peer_block() {
  cat <<EOF
[Peer]
PublicKey = $1
Endpoint = $IP:$PORT
AllowedIPs = $IP/32
PersistentKeepalive = 25
EOF
}
new_phone_keys() {
  umask 077
  D=$(mktemp -d)
  "$BIN" genkey > "$D/p.key"
  "$BIN" pubkey - < "$D/p.key" > "$D/p.pub"
}

# ---- going back to the older setup
# ---- quay lại cách dựng cũ

# Stops this program's service and starts the older setup again. The devices added since the switch go into the older file first, so
# they keep working; the new folder is then shredded and HELD written, so install.sh does not switch again by itself.
# Dừng dịch vụ của chương trình này và bật lại cách dựng cũ. Các thiết bị thêm từ lúc chuyển được ghi vào file cũ trước, để vẫn dùng
# được; thư mục mới sau đó bị huỷ và HELD được ghi, để install.sh không tự chuyển lại.
back_to_legacy() {
  local why=$1 line addr key name
  if [ -f "$SERVER_CONF" ] && [ -x "$BIN" ] && read_server 2>/dev/null; then
    while read -r addr key name; do
      [ -n "${key:-}" ] || continue
      if ! grep -qF -- "$key" "$LEGACY_CONF"; then
        printf '\n[Peer]\n# %s\nPublicKey = %s\nAllowedIPs = %s/32\n' "${name:-device-$addr}" "$key" "$addr" >> "$LEGACY_CONF"
        say "  $addr (${name:-}) was added after the switch: written into the older settings too." "  $addr (${name:-}) được thêm sau lúc chuyển: đã ghi cả vào cấu hình cũ."
      fi
    done <<< "$DEVICE_LINES"
  fi
  systemctl disable --now "$SERVICE" >/dev/null 2>&1 || true
  systemctl enable "$LEGACY_UNIT" >/dev/null 2>&1 || true
  systemctl restart "$LEGACY_UNIT" || true
  if [ -f "/etc/systemd/system/$LEGACY_PEERS.service" ]; then
    systemctl enable --now "$LEGACY_PEERS.path" "$LEGACY_PEERS.timer" >/dev/null 2>&1 || true
    systemctl start "$LEGACY_PEERS.service" >/dev/null 2>&1 || true
  fi
  if [ -f "$SERVER_CONF" ]; then shred -u "$SERVER_CONF"; fi
  rm -f "$DEVICES" "$DIR"/.devices.*
  rmdir "$DIR" 2>/dev/null || true
  install -d -m 0700 "$STATE"
  printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$why" > "$HELD"
  if systemctl is-active --quiet "$LEGACY_UNIT" && ip link show "$LEGACY_CARD" >/dev/null 2>&1; then
    say "  The older tunnel runs again, with its key, port and devices." "  Đường hầm cũ đã chạy lại, giữ khoá, cổng và thiết bị của nó."
    return 0
  fi
  say "✘ The older tunnel did not start either: see 'journalctl -u $LEGACY_UNIT'." "✘ Đường hầm cũ cũng không lên: xem 'journalctl -u $LEGACY_UNIT'."
  return 1
}

if [ "$MODE" = rollback ]; then
  if [ ! -f "$LEGACY_CONF" ]; then
    say "There is no older setup to go back to ($LEGACY_CONF is gone, removed by --cleanup-legacy or never there). Nothing changed." "Không có cách dựng cũ để quay lại (không còn $LEGACY_CONF, đã gỡ bằng --cleanup-legacy hoặc chưa từng có). Chưa sửa gì."
    exit 1
  fi
  say "--- Going back to the older tunnel..." "--- Quay lại đường hầm cũ..."
  back_to_legacy "rollback by hand"
  say "DONE. install.sh will not switch again by itself; to switch again: sudo bash $0 --migrate" "XONG. install.sh sẽ không tự chuyển lại; muốn chuyển lại: sudo bash $0 --migrate"
  exit 0
fi

# ---- moving from the older setup
# ---- chuyển từ cách dựng cũ

if [ "$MODE" = migrate ]; then
  if [ -f "$SERVER_CONF" ]; then
    say "$SERVER_CONF already exists: this server already runs the Tunnel server program. Nothing changed." "Đã có $SERVER_CONF: máy chủ này đã chạy chương trình máy chủ Tunnel. Chưa sửa gì."
    exit 1
  fi
  if [ ! -f "$LEGACY_CONF" ]; then
    say "No older tunnel here ($LEGACY_CONF): set the tunnel up with sudo bash $0 <the server's public IP>. Nothing changed." "Ở đây không có đường hầm cũ ($LEGACY_CONF): hãy dựng đường hầm bằng sudo bash $0 <IP công khai của máy chủ>. Chưa sửa gì."
    exit 1
  fi
  pick_binary
  if [ -z "$SRC_BIN" ] && [ ! -x "$BIN" ]; then no_program; exit 1; fi
  say "--- Reading the older settings..." "--- Đọc cấu hình cũ..."
  # The older file, line by line: [Interface] with Address, ListenPort, PrivateKey; each [Peer] with a "# name", PublicKey and AllowedIPs.
  # Endpoint and PersistentKeepalive of a peer are dropped (the server never dials out); anything else stops the move with nothing changed.
  # File cũ, từng dòng: [Interface] có Address, ListenPort, PrivateKey; mỗi [Peer] có "# tên", PublicKey và AllowedIPs.
  # Endpoint và PersistentKeepalive của một peer bị bỏ (máy chủ không bao giờ gọi đi); có gì khác thì dừng chuyển, không sửa gì.
  # the private key passes through here: nobody else may read it, whatever umask this runs under (systemd-run gives 022)
  # khoá riêng đi qua đây: không ai khác được đọc, dù chạy dưới umask nào (systemd-run cho 022)
  umask 077
  NEW=$(mktemp -d /tmp/aiw-tunnel-migrate.XXXXXX)
  chmod 0750 "$NEW"
  trap 'shred -u "$NEW/server.conf" 2>/dev/null; rm -rf "$NEW"' EXIT
  if ! awk -v out="$NEW" '
    function flush() { if (inpeer) { printf "[Peer]\n# %s\nPublicKey = %s\nAllowedIPs = %s\n\n", (name == "" ? "device" : name), key, ips > (out "/devices.conf") }; inpeer = 0; name = ""; key = ""; ips = "" }
    { sub(/\r$/, ""); line = $0; gsub(/^[ \t]+|[ \t]+$/, "", line) }
    line == "" { next }
    line ~ /^#/ { if (inpeer && name == "") { name = line; sub(/^#[ \t]*/, "", name) }; next }
    line == "[Interface]" { flush(); sect = "i"; next }
    line == "[Peer]" { flush(); sect = "p"; inpeer = 1; next }
    {
      k = line; sub(/[ \t]*=.*/, "", k); v = line; sub(/^[^=]*=[ \t]*/, "", v); lk = tolower(k)
      if (sect == "i" && lk == "privatekey") { priv = v; next }
      if (sect == "i" && lk == "listenport") { port = v; next }
      if (sect == "i" && lk == "address") { addr = v; next }
      if (sect == "p" && lk == "publickey") { key = v; next }
      if (sect == "p" && lk == "allowedips") { ips = v; next }
      if (sect == "p" && (lk == "endpoint" || lk == "persistentkeepalive")) { next }
      print "unsupported line: " k > "/dev/stderr"; bad = 1; exit 1
    }
    END {
      if (bad) exit 1
      flush()
      if (port == "") port = 51820
      printf "[Interface]\nPrivateKey = %s\nListenPort = %s\nAddress = %s\n", priv, port, addr > (out "/server.conf")
    }' "$LEGACY_CONF"; then
    say "✘ $LEGACY_CONF holds a setting this program does not take (see above): nothing changed, the older tunnel keeps running." "✘ $LEGACY_CONF có một thiết lập chương trình này không nhận (xem phía trên): chưa sửa gì, đường hầm cũ vẫn chạy."
    exit 1
  fi
  touch "$NEW/devices.conf"
  # peers added by hand on the running card only (never written to the file): kept too, under a name that says so
  # các peer chỉ thêm tay vào card đang chạy (chưa từng ghi vào file): cũng được giữ, với tên nói rõ điều đó
  LIVE_KEY=""
  if command -v wg >/dev/null && LIVE_KEY=$(wg show "$LEGACY_CARD" public-key 2>/dev/null); then
    LIVE=$(wg show "$LEGACY_CARD" allowed-ips 2>/dev/null || true)
    while IFS=$'\t' read -r key ips; do
      [ -n "${key:-}" ] || continue
      grep -qF -- "$key" "$LEGACY_CONF" && continue
      case "$ips" in
        "$NET".*/32)
          n=${ips#"$NET".}; n=${n%/32}
          if [ "$n" -ge 2 ] 2>/dev/null && [ "$n" -le 127 ]; then
            printf '[Peer]\n# added-by-hand-%s\nPublicKey = %s\nAllowedIPs = %s\n\n' "$n" "$key" "$ips" >> "$NEW/devices.conf"
            say "  $ips was added by hand on the running tunnel only: kept." "  $ips chỉ được thêm tay vào đường hầm đang chạy: vẫn giữ."
          fi
          ;;
      esac
    done <<< "$LIVE"
  fi
  # checked by the same reader the service uses, before anything is stopped
  # kiểm bằng chính bộ đọc mà dịch vụ dùng, trước khi dừng bất cứ gì
  CHECK_BIN=${SRC_BIN:-$BIN}
  if ! INFO=$("$CHECK_BIN" server-check "$NEW" 2>&1); then
    say "✘ The older settings cannot be taken as they are: $INFO. Nothing changed, the older tunnel keeps running." "✘ Không nhận được cấu hình cũ như hiện có: $INFO. Chưa sửa gì, đường hầm cũ vẫn chạy."
    exit 1
  fi
  NEW_PUB=$(printf '%s\n' "$INFO" | sed -n 's/^publicKey=//p')
  NEW_PORT=$(printf '%s\n' "$INFO" | sed -n 's/^port=//p')
  if [ -n "$LIVE_KEY" ] && [ "$LIVE_KEY" != "$NEW_PUB" ]; then
    say "✘ The running tunnel's key is not the one in $LEGACY_CONF: nothing changed, the older tunnel keeps running." "✘ Khoá của đường hầm đang chạy không phải khoá trong $LEGACY_CONF: chưa sửa gì, đường hầm cũ vẫn chạy."
    exit 1
  fi
  say "  Key $NEW_PUB, port $NEW_PORT, $(printf '%s\n' "$INFO" | grep -c '^device=' || true) device(s): the same as before." "  Khoá $NEW_PUB, cổng $NEW_PORT, $(printf '%s\n' "$INFO" | grep -c '^device=' || true) thiết bị: giữ như cũ."

  put_service
  install -m 0640 -o root -g "$SVC_USER" "$NEW/server.conf" "$SERVER_CONF"
  install -m 0640 -o root -g "$SVC_USER" "$NEW/devices.conf" "$DEVICES"
  shred -u "$NEW/server.conf"
  rm -rf "$NEW"
  trap - EXIT
  rm -f "$HELD"

  say "--- Switching: the tunnel drops for about 15 seconds, while each device connects again..." "--- Đang chuyển: đường hầm rớt khoảng 15 giây, trong lúc từng thiết bị nối lại..."
  T0=$(date +%s%N)
  if [ -f "/etc/systemd/system/$LEGACY_PEERS.service" ]; then
    systemctl disable --now "$LEGACY_PEERS.path" "$LEGACY_PEERS.timer" >/dev/null 2>&1 || true
    systemctl stop "$LEGACY_PEERS.service" >/dev/null 2>&1 || true
  fi
  systemctl stop "$LEGACY_UNIT" || true
  systemctl enable "$SERVICE" >/dev/null 2>&1 || true
  systemctl restart "$SERVICE" || true
  # AIW_TUNNEL_SWITCH_WAIT: shorter for the test of a failed switch only
  # AIW_TUNNEL_SWITCH_WAIT: rút ngắn chỉ cho bài thử lần chuyển hỏng
  if wait_up "${AIW_TUNNEL_SWITCH_WAIT:-10}" "$NEW_PUB" "$NEW_PORT"; then
    T1=$(date +%s%N)
    systemctl disable "$LEGACY_UNIT" >/dev/null 2>&1 || true
    say "✔ Switched in $(( (T1 - T0) / 1000000 )) ms: the Tunnel server program runs with the same key and port; phones and computers connect again by themselves (a device in the middle of a session may take up to 15 seconds)." "✔ Đã chuyển trong $(( (T1 - T0) / 1000000 )) ms: chương trình máy chủ Tunnel chạy với đúng khoá và cổng cũ; điện thoại và máy tính tự nối lại (thiết bị đang giữa phiên có thể mất tới 15 giây)."
    say "  The older setup is stopped but kept: to go back, sudo bash $0 --rollback. Once all runs well for a few days: sudo bash $0 --cleanup-legacy" "  Cách dựng cũ đã dừng nhưng còn giữ: muốn quay lại, sudo bash $0 --rollback. Khi mọi thứ chạy ổn vài ngày: sudo bash $0 --cleanup-legacy"
    exit 0
  fi
  say "✘ The Tunnel server program did not come up within ${AIW_TUNNEL_SWITCH_WAIT:-10} seconds. Its last lines:" "✘ Chương trình máy chủ Tunnel không lên trong ${AIW_TUNNEL_SWITCH_WAIT:-10} giây. Các dòng cuối của nó:"
  journalctl -u "$SERVICE" -n 8 --no-pager -o cat 2>/dev/null || true
  say "--- Going back to the older tunnel..." "--- Quay lại đường hầm cũ..."
  back_to_legacy "the automatic switch failed" || true
  say "Nothing is lost; install.sh will not try again by itself. Once the cause is fixed: sudo bash $0 --migrate" "Không mất gì; install.sh sẽ không tự thử lại. Sửa xong nguyên nhân thì chạy: sudo bash $0 --migrate"
  exit 1
fi

if [ "$MODE" = cleanup-legacy ]; then
  if [ ! -f "$SERVER_CONF" ] || ! systemctl is-active --quiet "$SERVICE"; then
    say "The Tunnel server program is not running here: nothing to clean up after. Nothing changed." "Chương trình máy chủ Tunnel không chạy ở đây: không có gì để dọn. Chưa sửa gì."
    exit 1
  fi
  if systemctl is-active --quiet "$LEGACY_UNIT"; then
    say "The older tunnel still runs: nothing changed." "Đường hầm cũ vẫn đang chạy: chưa sửa gì."
    exit 1
  fi
  systemctl disable "$LEGACY_UNIT" >/dev/null 2>&1 || true
  if [ -f "/etc/systemd/system/$LEGACY_PEERS.service" ]; then
    systemctl disable --now "$LEGACY_PEERS.path" "$LEGACY_PEERS.timer" >/dev/null 2>&1 || true
    rm -f "/etc/systemd/system/$LEGACY_PEERS.service" "/etc/systemd/system/$LEGACY_PEERS.path" "/etc/systemd/system/$LEGACY_PEERS.timer"
    systemctl daemon-reload
  fi
  rm -f "$LIB/tunnel-peers.sh"
  rm -rf "/run/$LEGACY_PEERS"
  if [ -f "$LEGACY_CONF" ]; then shred -u "$LEGACY_CONF"; fi
  rmdir "$(dirname "$LEGACY_CONF")" 2>/dev/null || true
  rm -f "$HELD"
  say "DONE: the older settings are shredded and their services removed; the Tunnel server program keeps running." "XONG: cấu hình cũ đã bị huỷ và các dịch vụ của nó đã gỡ; chương trình máy chủ Tunnel vẫn chạy."
  if dpkg -s wireguard-tools >/dev/null 2>&1; then
    say "  The older tools are still installed. If nothing else on this server uses them, remove them with: sudo apt-get remove wireguard-tools" "  Bộ công cụ cũ vẫn còn cài. Nếu không còn gì trên máy chủ dùng tới, gỡ bằng: sudo apt-get remove wireguard-tools"
  fi
  exit 0
fi

if [ "$MODE" = update-service ]; then
  if [ ! -f "$SERVER_CONF" ]; then
    say "No $SERVER_CONF: nothing to update." "Không có $SERVER_CONF: không có gì để cập nhật."
    exit 1
  fi
  pick_binary
  if [ -z "$SRC_BIN" ]; then
    if [ ! -x "$BIN" ]; then no_program; exit 1; fi
    say "  The Tunnel server keeps its program: there is no tunnel-bin/ for this server in this copy of server/ (sh packaging/build-tunnel-server.sh)." "  Máy chủ Tunnel giữ chương trình cũ: bản server/ này không có tunnel-bin/ cho máy chủ này (sh packaging/build-tunnel-server.sh)."
  fi
  put_service
  if ! read_server; then
    say "✘ The settings in $DIR were refused (see above): the Tunnel server was not restarted." "✘ Cấu hình trong $DIR bị từ chối (xem phía trên): máy chủ Tunnel chưa được khởi động lại."
    exit 1
  fi
  if [ "$BIN_CHANGED" = 1 ] || [ "$UNIT_CHANGED" = 1 ] || ! systemctl is-active --quiet "$SERVICE"; then
    systemctl enable "$SERVICE" >/dev/null 2>&1 || true
    systemctl restart "$SERVICE" || true
    if ! wait_up 10 "$SERVER_PUB" "$PORT"; then
      say "✘ The Tunnel server did not come up: see 'journalctl -u $SERVICE'" "✘ Máy chủ Tunnel không lên: xem 'journalctl -u $SERVICE'"
      exit 1
    fi
    if [ "$BIN_CHANGED" = 1 ] && [ -f "$HERE/tunnel-bin/BUILD" ]; then
      say "  Tunnel server program: $(tr '\n' ' ' < "$HERE/tunnel-bin/BUILD")" "  Chương trình máy chủ Tunnel: $(tr '\n' ' ' < "$HERE/tunnel-bin/BUILD")"
    fi
  fi
  exit 0
fi

if [ "$MODE" = status ]; then
  if [ ! -f "$SERVER_CONF" ]; then
    say "No Tunnel server here ($SERVER_CONF)." "Ở đây chưa có máy chủ Tunnel ($SERVER_CONF)."
    exit 1
  fi
  exec "$BIN" server-show "$DIR"
fi

# ---- a first run and --add
# ---- lần dựng đầu và --add

if [ "$MODE" = add ] && ! printf '%s' "$NAME" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._-]{0,31}$'; then
  say "Give the device a short name, letters, digits, dot, dash or underscore (up to 32): sudo bash $0 --add mac-an 203.0.113.10" "Hãy đặt cho thiết bị một tên ngắn, gồm chữ không dấu, số, dấu chấm, gạch ngang hay gạch dưới (tối đa 32): sudo bash $0 --add mac-an 203.0.113.10"
  exit 1
fi
check_ip
if [ "$MODE" = first ] && [ -e "$SERVER_CONF" ]; then
  say "$SERVER_CONF already exists: nothing changed. To add one more device: sudo bash $0 --add <name> $IP" "Đã có $SERVER_CONF: chưa sửa gì. Muốn thêm một thiết bị: sudo bash $0 --add <tên> $IP"
  exit 1
fi
if [ ! -e "$SERVER_CONF" ] && [ -f "$LEGACY_CONF" ]; then
  say "This server runs the tunnel set up before 0.71.0: move it first with sudo bash $0 --migrate (same key and port, the devices need nothing). Nothing changed." "Máy chủ này đang chạy đường hầm dựng trước 0.71.0: hãy chuyển trước bằng sudo bash $0 --migrate (giữ khoá và cổng, thiết bị không phải làm gì). Chưa sửa gì."
  exit 1
fi

if [ "$MODE" = add ]; then
  if [ ! -e "$SERVER_CONF" ]; then
    say "No $SERVER_CONF yet: set the tunnel up first with sudo bash $0 $IP. Nothing changed." "Chưa có $SERVER_CONF: hãy dựng đường hầm trước bằng sudo bash $0 $IP. Chưa sửa gì."
    exit 1
  fi
  if ! systemctl is-active --quiet "$SERVICE" || ! read_server; then
    say "The Tunnel server is not running: start it with sudo systemctl start $SERVICE, then run this again. Nothing changed." "Máy chủ Tunnel đang không chạy: hãy bật bằng sudo systemctl start $SERVICE rồi chạy lại. Chưa sửa gì."
    exit 1
  fi
  if [ -f "$DEVICES" ] && grep -qxF "# $NAME" "$DEVICES"; then
    say "A device named $NAME is already in $DEVICES: pick another name. Nothing changed." "Đã có thiết bị tên $NAME trong $DEVICES: hãy chọn tên khác. Chưa sửa gì."
    exit 1
  fi
  # the lowest number from .2 to .127 that no device has
  # số nhỏ nhất từ .2 tới .127 mà chưa thiết bị nào có
  USED=" $(printf '%s\n' "$DEVICE_LINES" | cut -d' ' -f1 | tr '\n' ' ') "
  N=""
  for i in $(seq 2 127); do
    case "$USED" in *" $NET.$i "*) ;; *) N=$i; break ;; esac
  done
  if [ -z "$N" ]; then
    say "No free address left from $NET.2 to $NET.127: nothing changed." "Không còn địa chỉ trống từ $NET.2 tới $NET.127: chưa sửa gì."
    exit 1
  fi
  ADDR=$NET.$N

  umask 077
  D=""
  if [ "$WITH_KEY" = 1 ]; then
    if [ -t 0 ]; then
      say "Paste the device's public key (in its app: the tunnel's 'Public key'), then press Enter:" "Dán khoá công khai của thiết bị (trong app của nó: dòng 'Public key' của đường hầm) rồi bấm Enter:"
    fi
    KEY=""
    read -r KEY || true
    KEY=$(printf '%s' "$KEY" | tr -d ' \t\r')
    # pasted, not typed: on 2026-11-29 a key typed by hand had an l for a 1 and an extra =
    # dán chứ không gõ: ngày 2026-11-29 một khoá gõ tay bị l thay cho 1 và thừa dấu =
    if ! printf '%s' "$KEY" | grep -Eq '^[A-Za-z0-9+/]{43}=$'; then
      say "That is not a public key (44 characters ending in one =). Copy it from the app and paste it, do not type it. Nothing changed." "Đó không phải khoá công khai (44 ký tự, kết thúc bằng một dấu =). Hãy chép từ app rồi dán, đừng gõ lại. Chưa sửa gì."
      exit 1
    fi
    if [ "$KEY" = "$SERVER_PUB" ]; then
      say "That is the server's own key, not the device's: in the app, copy the tunnel's 'Public key'. Nothing changed." "Đó là khoá của chính máy chủ, không phải của thiết bị: trong app, chép dòng 'Public key' của đường hầm. Chưa sửa gì."
      exit 1
    fi
  else
    if ! command -v qrencode >/dev/null; then
      say "No qrencode: install it (apt-get install qrencode), or add a computer with --key. Nothing changed." "Không có qrencode: hãy cài (apt-get install qrencode), hoặc thêm máy tính bằng --key. Chưa sửa gì."
      exit 1
    fi
    new_phone_keys
    KEY=$(cat "$D/p.pub")
  fi
  drop_keys() { if [ -n "$D" ]; then shred -u "$D"/*; rmdir "$D"; fi; }
  # a key already in the tunnel, as an admin device or as a computer of the board
  # khoá đã có trong đường hầm, là thiết bị quản trị hay máy của bảng
  BOARD=""
  if [ -f "$BOARD_LIST" ]; then BOARD=$(cat "$BOARD_LIST"); fi
  if printf '%s\n' "$DEVICE_LINES" | grep -qF -- " $KEY" || printf '%s\n' "$BOARD" | grep -qF -- " $KEY"; then
    say "That key is already in the tunnel: nothing changed." "Khoá này đã có trong đường hầm: chưa sửa gì."
    drop_keys
    exit 1
  fi

  # a new file next to the old one, checked by the service's own reader, then put in its place whole; the service reads it within
  # seconds, and the devices already in keep their tunnel
  # một file mới cạnh file cũ, kiểm bằng chính bộ đọc của dịch vụ, rồi thay nguyên file; dịch vụ đọc nó trong vài giây, và các thiết bị
  # đang có vẫn giữ đường hầm
  NEWDEV=$(mktemp "$DIR/.devices.XXXXXX")
  { if [ -f "$DEVICES" ]; then cat "$DEVICES"; fi; printf '\n[Peer]\n# %s\nPublicKey = %s\nAllowedIPs = %s/32\n' "$NAME" "$KEY" "$ADDR"; } > "$NEWDEV"
  own "$NEWDEV"
  if ! CHECKED=$("$BIN" server-check "$DIR" "$NEWDEV" 2>&1); then
    rm -f "$NEWDEV"
    say "The new device list was refused ($CHECKED): nothing changed." "Danh sách thiết bị mới bị từ chối ($CHECKED): chưa sửa gì."
    drop_keys
    exit 1
  fi
  mv -f "$NEWDEV" "$DEVICES"
  systemctl reload "$SERVICE" || true
  for _ in $(seq 1 25); do
    if [ -f "$STATUS" ] && grep -qF "\"$KEY\"" "$STATUS"; then break; fi
    sleep 0.2
  done
  if ! grep -qF "\"$KEY\"" "$STATUS" 2>/dev/null; then
    say "  The device is written in $DEVICES; the running tunnel has not shown it yet: see sudo bash $0 --status in a minute." "  Thiết bị đã ghi vào $DEVICES; đường hầm đang chạy chưa hiện nó: xem sudo bash $0 --status sau một phút."
  fi

  if [ "$WITH_KEY" = 1 ]; then
    echo
    say "=== On the computer: in its tunnel app, edit the tunnel that made this key. Keep its PrivateKey line, add the Address line under [Interface], and the [Peer] block after it, then save: ===" "=== Trên máy tính: trong app đường hầm của nó, sửa đường hầm đã tạo khoá này. Giữ dòng PrivateKey của nó, thêm dòng Address dưới [Interface], và khối [Peer] ở sau, rồi lưu: ==="
    echo "Address = $ADDR/32"
    echo
    peer_block "$SERVER_PUB"
  else
    { printf '[Interface]\nPrivateKey = %s\nAddress = %s/32\n\n' "$(cat "$D/p.key")" "$ADDR"; peer_block "$SERVER_PUB"; } > "$D/phone.conf"
    show_qr
  fi

  echo
  say "DONE: $NAME is $ADDR on the tunnel, which kept running. Last step, in Caddy (this script does not touch it): add $ADDR to the 'not remote_ip' line of @outside (not to @away), then caddy validate and reload." "XONG: $NAME là $ADDR trên đường hầm, đường hầm vẫn chạy liên tục. Bước cuối, trong Caddy (script không sửa Caddy): thêm $ADDR vào dòng 'not remote_ip' của @outside (không thêm vào @away), rồi caddy validate và reload."
  exit 0
fi

case "$ADDRS" in
  *" $NET."*)
    say "The range $NET.0/24 is already used by a network card: nothing changed." "Dải $NET.0/24 đã có card mạng dùng: chưa sửa gì."
    exit 1
    ;;
esac
pick_binary
if [ -z "$SRC_BIN" ] && [ ! -x "$BIN" ]; then no_program; exit 1; fi
if ! command -v qrencode >/dev/null; then
  if ! command -v apt-get >/dev/null; then
    say "No apt-get: install qrencode yourself, then run this again. Nothing changed." "Không có apt-get: hãy tự cài qrencode rồi chạy lại. Chưa sửa gì."
    exit 1
  fi
  say "--- Installing qrencode..." "--- Cài qrencode..."
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq qrencode >/dev/null
fi

put_service
# the keys are made here; the phone's private key leaves only as the QR code and is then shredded
# khoá được tạo tại đây; khoá riêng của điện thoại chỉ ra ngoài dưới dạng mã QR rồi bị huỷ
new_phone_keys
"$BIN" genkey > "$D/s.key"
"$BIN" pubkey - < "$D/s.key" > "$D/s.pub"
SERVER_PUB=$(cat "$D/s.pub")
printf '[Interface]\nPrivateKey = %s\nListenPort = %s\nAddress = %s.1/24\n' "$(cat "$D/s.key")" "$PORT" "$NET" > "$SERVER_CONF"
printf '[Peer]\n# admin-phone\nPublicKey = %s\nAllowedIPs = %s.2/32\n' "$(cat "$D/p.pub")" "$NET" > "$DEVICES"
own "$SERVER_CONF" "$DEVICES"
shred -u "$D/s.key"
{ printf '[Interface]\nPrivateKey = %s\nAddress = %s.2/32\n\n' "$(cat "$D/p.key")" "$NET"; peer_block "$SERVER_PUB"; } > "$D/phone.conf"

if command -v ufw >/dev/null && case "$(ufw status 2>/dev/null)" in "Status: active"*) true ;; *) false ;; esac; then
  ufw allow "$PORT/udp" comment 'ai-worker tunnel'
fi
systemctl enable "$SERVICE" >/dev/null 2>&1 || true
systemctl restart "$SERVICE" || true
if ! wait_up 10 "$SERVER_PUB" "$PORT"; then
  shred -u "$D"/*; rmdir "$D"
  say "✘ The Tunnel server did not come up: see 'journalctl -u $SERVICE'. Its settings stay in $DIR." "✘ Máy chủ Tunnel không lên: xem 'journalctl -u $SERVICE'. Cấu hình của nó vẫn ở $DIR."
  exit 1
fi
say "  Tunnel server on aiws0 $NET.1/24, UDP $PORT, one device ($NET.2)." "  Máy chủ Tunnel trên aiws0 $NET.1/24, UDP $PORT, một thiết bị ($NET.2)."

show_qr

echo
say "DONE: Tunnel runs. Last step, in Caddy: add $NET.2 to the 'not remote_ip' line of @outside (not to @away), then caddy validate and reload. One more device later: sudo bash $0 --add <name> $IP" "XONG: Tunnel đang chạy. Bước cuối, trong Caddy: thêm $NET.2 vào dòng 'not remote_ip' của @outside (không thêm vào @away), rồi caddy validate và reload. Thêm thiết bị sau này: sudo bash $0 --add <tên> $IP"
