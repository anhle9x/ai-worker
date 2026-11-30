#!/bin/bash
# One admin's phone reaches the dashboard and /admin from any network (home, 4G) through WireGuard, without opening the login to the Internet.
# Một điện thoại của quản trị tới được bảng nhóm và /admin từ mọi mạng (ở nhà, 4G) qua WireGuard, không mở trang đăng nhập ra Internet.
# Run on the dashboard server: sudo bash wg-phone.sh <the server's public IP>. See docs/INSTALL.md, "The Admin page from a phone away from the office".
# Chạy trên máy chủ bảng nhóm: sudo bash wg-phone.sh <IP công khai của máy chủ>. Xem docs/INSTALL.vi.md, "Trang Quản trị từ điện thoại ở ngoài văn phòng".
# One more device later, on the running tunnel: sudo bash wg-phone.sh --add <name> <IP> (a phone, QR code), or with --key at the end
# (a computer whose WireGuard app made its own key: paste its public key, get the lines to add as text).
# Thêm một thiết bị sau đó, trên đường hầm đang chạy: sudo bash wg-phone.sh --add <tên> <IP> (điện thoại, mã QR), hoặc thêm --key ở cuối
# (máy tính mà app WireGuard tự tạo khoá: dán khoá công khai của nó, nhận các dòng cần thêm dưới dạng chữ).
# Only traffic to that one IP goes through the tunnel; Caddy, the webhook and every other service are left as they are.
# Chỉ lưu lượng tới đúng IP đó đi qua đường hầm; Caddy, webhook và mọi dịch vụ khác giữ nguyên.
set -euo pipefail

case "${AI_WORKER_LANG:-${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}}" in
  vi*) AI_WORKER_LANG=vi ;;
  *) AI_WORKER_LANG=en ;;
esac
say() { if [ "$AI_WORKER_LANG" = vi ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }

# the tunnel's own small network: the server is .1, the first phone .2, each device added later the lowest free number
# mạng nhỏ riêng của đường hầm: máy chủ là .1, điện thoại đầu tiên là .2, mỗi thiết bị thêm sau lấy số trống nhỏ nhất
NET=10.99.0
PORT=51820
CONF=/etc/wireguard/wg0.conf
MODE=first
NAME=""
WITH_KEY=0
if [ "${1:-}" = --add ]; then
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
else
  IP="${1:-}"
fi

if [ "$(id -u)" != 0 ]; then
  say "Run it with: sudo bash $0 <the server's public IP>" "Hãy chạy bằng: sudo bash $0 <IP công khai của máy chủ>"
  exit 1
fi
if [ "$MODE" = add ] && ! printf '%s' "$NAME" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._-]{0,31}$'; then
  say "Give the device a short name, letters, digits, dot, dash or underscore (up to 32): sudo bash $0 --add mac-an 203.0.113.10" "Hãy đặt cho thiết bị một tên ngắn, gồm chữ không dấu, số, dấu chấm, gạch ngang hay gạch dưới (tối đa 32): sudo bash $0 --add mac-an 203.0.113.10"
  exit 1
fi
if ! printf '%s' "$IP" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
  say "Give the server's public IPv4 address, the one the board's name points to: sudo bash $0 203.0.113.10" "Hãy ghi IPv4 công khai của máy chủ, địa chỉ mà tên miền của bảng trỏ tới: sudo bash $0 203.0.113.10"
  exit 1
fi
if [ "$MODE" = first ] && [ -e "$CONF" ]; then
  say "$CONF already exists: nothing changed. To add one more device: sudo bash $0 --add <name> $IP" "Đã có $CONF: chưa sửa gì. Muốn thêm một thiết bị: sudo bash $0 --add <tên> $IP"
  exit 1
fi
# the addresses read once into a variable: with pipefail, grep -q stopping early would make `ip ... | grep -q` fail on a machine with many
# network cards (Docker, Tailscale), and the checks below would answer wrong
# đọc địa chỉ một lần vào biến: với pipefail, grep -q dừng sớm làm `ip ... | grep -q` lỗi trên máy nhiều card mạng (Docker, Tailscale),
# và các bước kiểm dưới đây sẽ trả lời sai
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

if [ "$MODE" = add ]; then
  if [ ! -e "$CONF" ]; then
    say "No $CONF yet: set the tunnel up first with sudo bash $0 $IP. Nothing changed." "Chưa có $CONF: hãy dựng đường hầm trước bằng sudo bash $0 $IP. Chưa sửa gì."
    exit 1
  fi
  if ! command -v wg >/dev/null || ! SERVER_PUB=$(wg show wg0 public-key 2>/dev/null); then
    say "wg0 is not running: start it with sudo systemctl start wg-quick@wg0, then run this again. Nothing changed." "wg0 đang không chạy: hãy bật bằng sudo systemctl start wg-quick@wg0 rồi chạy lại. Chưa sửa gì."
    exit 1
  fi
  PORT=$(wg show wg0 listen-port)
  if grep -qxF "# $NAME" "$CONF"; then
    say "A device named $NAME is already in $CONF: pick another name. Nothing changed." "Đã có thiết bị tên $NAME trong $CONF: hãy chọn tên khác. Chưa sửa gì."
    exit 1
  fi
  # every address the file or the running wg0 already gives, the peers added by hand included
  # mọi địa chỉ file hay wg0 đang chạy đã cấp, kể cả peer thêm bằng tay
  USED=" $( { cat "$CONF"; wg show wg0 allowed-ips; ip -4 -o addr show wg0; } | grep -Eo "$NET\.[0-9]+" | tr '\n' ' ' || true) "
  N=""
  for i in $(seq 2 254); do
    case "$USED" in *" $NET.$i "*) ;; *) N=$i; break ;; esac
  done
  if [ -z "$N" ]; then
    say "No free address left in $NET.0/24: nothing changed." "Dải $NET.0/24 không còn địa chỉ trống: chưa sửa gì."
    exit 1
  fi
  ADDR=$NET.$N

  umask 077
  if [ "$WITH_KEY" = 1 ]; then
    if [ -t 0 ]; then
      say "Paste the device's public key (in the WireGuard app: the tunnel's 'Public key'), then press Enter:" "Dán khoá công khai của thiết bị (trong app WireGuard: dòng 'Public key' của đường hầm) rồi bấm Enter:"
    fi
    KEY=""
    read -r KEY || true
    KEY=$(printf '%s' "$KEY" | tr -d ' \t\r')
    # pasted, not typed: on 2026-11-29 a key typed by hand had an l for a 1 and an extra =
    # dán chứ không gõ: ngày 2026-11-29 một khoá gõ tay bị l thay cho 1 và thừa dấu =
    if ! printf '%s' "$KEY" | grep -Eq '^[A-Za-z0-9+/]{43}=$'; then
      say "That is not a WireGuard public key (44 characters ending in one =). Copy it from the app and paste it, do not type it. Nothing changed." "Đó không phải khoá công khai WireGuard (44 ký tự, kết thúc bằng một dấu =). Hãy chép từ app rồi dán, đừng gõ lại. Chưa sửa gì."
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
    D=$(mktemp -d)
    wg genkey > "$D/p.key"; wg pubkey < "$D/p.key" > "$D/p.pub"
    KEY=$(cat "$D/p.pub")
  fi
  # read into a variable first: under pipefail, grep -q stopping early could make the pipe fail and a known key look new
  # đọc vào biến trước: với pipefail, grep -q dừng sớm có thể làm đường ống lỗi và một khoá đã có trông như khoá mới
  PEERS=$(wg show wg0 peers)
  if grep -qF -- "$KEY" "$CONF" || printf '%s\n' "$PEERS" | grep -qxF -- "$KEY"; then
    say "That key is already a peer of wg0: nothing changed." "Khoá này đã là một peer của wg0: chưa sửa gì."
    [ -n "${D:-}" ] && shred -u "$D"/* && rmdir "$D"
    exit 1
  fi

  # the running wg0 first, without a restart; the file then, so the peer stays after a reboot
  # trước hết là wg0 đang chạy, không khởi động lại; sau đó là file, để peer còn sau khi khởi động lại máy
  if ! wg set wg0 peer "$KEY" allowed-ips "$ADDR/32"; then
    say "wg refused the key: nothing changed." "wg không nhận khoá: chưa sửa gì."
    [ -n "${D:-}" ] && shred -u "$D"/* && rmdir "$D"
    exit 1
  fi
  if ! printf '\n[Peer]\n# %s\nPublicKey = %s\nAllowedIPs = %s/32\n' "$NAME" "$KEY" "$ADDR" >> "$CONF"; then
    wg set wg0 peer "$KEY" remove
    say "Could not write $CONF: the peer was taken off wg0 again, nothing changed." "Không ghi được $CONF: peer đã được gỡ khỏi wg0, chưa sửa gì."
    exit 1
  fi
  wg show wg0 allowed-ips | grep -F "$ADDR/32"

  if [ "$WITH_KEY" = 1 ]; then
    echo
    say "=== On the computer: in the WireGuard app, edit the tunnel that made this key. Keep its PrivateKey line, add the Address line under [Interface], and the [Peer] block after it, then save: ===" "=== Trên máy tính: trong app WireGuard, sửa đường hầm đã tạo khoá này. Giữ dòng PrivateKey của nó, thêm dòng Address dưới [Interface], và khối [Peer] ở sau, rồi lưu: ==="
    echo "Address = $ADDR/32"
    echo
    peer_block "$SERVER_PUB"
  else
    { printf '[Interface]\nPrivateKey = %s\nAddress = %s/32\n\n' "$(cat "$D/p.key")" "$ADDR"; peer_block "$SERVER_PUB"; } > "$D/phone.conf"
    show_qr
  fi

  echo
  say "DONE: $NAME is $ADDR on wg0, which kept running. Last step, in Caddy (this script does not touch it): add $ADDR to the 'not remote_ip' line of @outside (not to @away), then caddy validate and reload." "XONG: $NAME là $ADDR trên wg0, wg0 vẫn chạy liên tục. Bước cuối, trong Caddy (script không sửa Caddy): thêm $ADDR vào dòng 'not remote_ip' của @outside (không thêm vào @away), rồi caddy validate và reload."
  exit 0
fi

case "$ADDRS" in
  *" $NET."*)
    say "The range $NET.0/24 is already used by a network card: nothing changed." "Dải $NET.0/24 đã có card mạng dùng: chưa sửa gì."
    exit 1
    ;;
esac
if ! command -v apt-get >/dev/null; then
  say "No apt-get: install wireguard-tools and qrencode yourself, then run this again." "Không có apt-get: hãy tự cài wireguard-tools và qrencode rồi chạy lại."
  exit 1
fi

say "--- Installing wireguard-tools and qrencode..." "--- Cài wireguard-tools và qrencode..."
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq wireguard-tools qrencode >/dev/null

# the keys are made here; the phone's private key leaves only as the QR code and is then shredded
# khoá được tạo tại đây; khoá riêng của điện thoại chỉ ra ngoài dưới dạng mã QR rồi bị huỷ
umask 077
D=$(mktemp -d)
wg genkey > "$D/s.key"; wg pubkey < "$D/s.key" > "$D/s.pub"
wg genkey > "$D/p.key"; wg pubkey < "$D/p.key" > "$D/p.pub"

cat > "$CONF" <<EOF
[Interface]
Address = $NET.1/24
ListenPort = $PORT
PrivateKey = $(cat "$D/s.key")

[Peer]
# the admin's phone
PublicKey = $(cat "$D/p.pub")
AllowedIPs = $NET.2/32
EOF

{ printf '[Interface]\nPrivateKey = %s\nAddress = %s.2/32\n\n' "$(cat "$D/p.key")" "$NET"; peer_block "$(cat "$D/s.pub")"; } > "$D/phone.conf"

if command -v ufw >/dev/null && case "$(ufw status 2>/dev/null)" in "Status: active"*) true ;; *) false ;; esac; then
  ufw allow "$PORT/udp" comment 'wireguard admin phone'
fi
systemctl enable --now wg-quick@wg0
wg show wg0 | grep -E 'interface|listening|peer|allowed'

show_qr

echo
say "DONE: WireGuard runs. Last step, in Caddy: add $NET.2 to the 'not remote_ip' line of @outside (not to @away), then caddy validate and reload. One more device later: sudo bash $0 --add <name> $IP" "XONG: WireGuard đang chạy. Bước cuối, trong Caddy: thêm $NET.2 vào dòng 'not remote_ip' của @outside (không thêm vào @away), rồi caddy validate và reload. Thêm thiết bị sau này: sudo bash $0 --add <tên> $IP"
