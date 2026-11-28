#!/bin/bash
# One admin's phone reaches the dashboard and /admin from any network (home, 4G) through WireGuard, without opening the login to the Internet.
# Một điện thoại của quản trị tới được bảng tổng và /admin từ mọi mạng (ở nhà, 4G) qua WireGuard, không mở trang đăng nhập ra Internet.
# Run on the dashboard server: sudo bash wg-phone.sh <the server's public IP>. See docs/INSTALL.md, "The Admin page from a phone away from the office".
# Chạy trên máy chủ bảng tổng: sudo bash wg-phone.sh <IP công khai của máy chủ>. Xem docs/INSTALL.vi.md, "Trang Quản trị từ điện thoại ở ngoài văn phòng".
# Only traffic to that one IP goes through the tunnel; Caddy, the webhook and every other service are left as they are.
# Chỉ lưu lượng tới đúng IP đó đi qua đường hầm; Caddy, webhook và mọi dịch vụ khác giữ nguyên.
set -euo pipefail

case "${AI_WORKER_LANG:-${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}}" in
  vi*) AI_WORKER_LANG=vi ;;
  *) AI_WORKER_LANG=en ;;
esac
say() { if [ "$AI_WORKER_LANG" = vi ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }

# the tunnel's own small network: the server is .1, the phone .2
# mạng nhỏ riêng của đường hầm: máy chủ là .1, điện thoại là .2
NET=10.99.0
PORT=51820
IP="${1:-}"

if [ "$(id -u)" != 0 ]; then
  say "Run it with: sudo bash $0 <the server's public IP>" "Hãy chạy bằng: sudo bash $0 <IP công khai của máy chủ>"
  exit 1
fi
if ! printf '%s' "$IP" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
  say "Give the server's public IPv4 address, the one the board's name points to: sudo bash $0 203.0.113.10" "Hãy ghi IPv4 công khai của máy chủ, địa chỉ mà tên miền của bảng trỏ tới: sudo bash $0 203.0.113.10"
  exit 1
fi
if [ -e /etc/wireguard/wg0.conf ]; then
  say "/etc/wireguard/wg0.conf already exists: nothing changed." "Đã có /etc/wireguard/wg0.conf: chưa sửa gì."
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

cat > /etc/wireguard/wg0.conf <<EOF
[Interface]
Address = $NET.1/24
ListenPort = $PORT
PrivateKey = $(cat "$D/s.key")

[Peer]
# the admin's phone
PublicKey = $(cat "$D/p.pub")
AllowedIPs = $NET.2/32
EOF

# on the phone, only the server's own IP goes through the tunnel: everything else stays on the phone's network
# trên điện thoại, chỉ IP của máy chủ đi qua đường hầm: mọi thứ khác vẫn đi mạng của điện thoại
cat > "$D/phone.conf" <<EOF
[Interface]
PrivateKey = $(cat "$D/p.key")
Address = $NET.2/32

[Peer]
PublicKey = $(cat "$D/s.pub")
Endpoint = $IP:$PORT
AllowedIPs = $IP/32
PersistentKeepalive = 25
EOF

if command -v ufw >/dev/null && case "$(ufw status 2>/dev/null)" in "Status: active"*) true ;; *) false ;; esac; then
  ufw allow "$PORT/udp" comment 'wireguard admin phone'
fi
systemctl enable --now wg-quick@wg0
wg show wg0 | grep -E 'interface|listening|peer|allowed'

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

echo
say "DONE: WireGuard runs. Last step, in Caddy: add $NET.2 to the 'not remote_ip' line of @outside (not to @away), then caddy validate and reload." "XONG: WireGuard đang chạy. Bước cuối, trong Caddy: thêm $NET.2 vào dòng 'not remote_ip' của @outside (không thêm vào @away), rồi caddy validate và reload."
