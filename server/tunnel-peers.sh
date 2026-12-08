#!/bin/bash
# Tunnel: applies the computers the board let in (board/tunnel.py) to the running tunnel card (wg0), and reports the tunnel's state back.
# Run as root by ai-worker-tunnel-peers.service (install.sh sets it up when the server has the card), each minute and whenever the list
# changes. The web process cannot touch the card; this script is the only thing between its list and the card, and it trusts nothing in it:
#   - only addresses 10.99.0.128 to .254, a /32 each, one line each, at most MAX lines; one bad line and nothing is changed;
#   - only peers it manages are removed (all their addresses in that range); a peer added by tunnel-server.sh is never touched;
#   - a key that is the server's own, or one a tunnel-server.sh peer already has, is skipped;
#   - the card's config file and Caddy are never written: after a restart of the card the next run puts the peers back.
# Tunnel: áp các máy mà bảng cho vào (board/tunnel.py) lên card đường hầm đang chạy (wg0), và báo lại trạng thái đường hầm.
# Chạy bằng root bởi ai-worker-tunnel-peers.service (install.sh dựng khi máy chủ có card), mỗi phút và mỗi khi danh sách đổi.
# Tiến trình web không đụng được card; script này là thứ duy nhất đứng giữa danh sách của nó và card, và không tin gì trong danh sách đó:
#   - chỉ địa chỉ 10.99.0.128 tới .254, mỗi địa chỉ một /32, mỗi dòng một máy, tối đa MAX dòng; sai một dòng là không đổi gì;
#   - chỉ gỡ peer do nó quản (mọi địa chỉ của peer đó nằm trong dải này); peer do tunnel-server.sh thêm không bao giờ bị đụng;
#   - khoá là khoá của chính máy chủ, hay khoá mà một peer của tunnel-server.sh đang dùng, thì bỏ qua;
#   - không bao giờ ghi file cấu hình của card hay Caddy: card khởi động lại thì lần chạy kế tiếp đưa các peer trở lại.
set -uo pipefail
WANT=${TUNNEL_PEERS_FILE:-/opt/ai-worker/data/tunnel/peers}
OUT=${TUNNEL_STATUS_DIR:-/run/ai-worker-tunnel-peers}
WG=${WG:-wg}
IFACE=wg0
MAX=16
LINE='^10\.99\.0\.(12[89]|1[3-9][0-9]|2[0-4][0-9]|25[0-4]) [A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$'
ADDR='^10\.99\.0\.(12[89]|1[3-9][0-9]|2[0-4][0-9]|25[0-4])/32$'

log() { printf '%s\n' "$*" >&2; }

SERVER_PUB=$("$WG" show "$IFACE" public-key 2>/dev/null) || { log "the tunnel card is not running"; exit 0; }
PORT=$("$WG" show "$IFACE" listen-port)

# the wanted list: a regular file, not a link, small; every line well formed, no address or key twice
# danh sách mong muốn: file thường, không phải liên kết, nhỏ; mọi dòng đúng dạng, không địa chỉ hay khoá nào hai lần
WANTED=""
if [ -e "$WANT" ]; then
  if [ -L "$WANT" ] || [ ! -f "$WANT" ] || [ "$(wc -c < "$WANT")" -gt 4096 ]; then
    log "refused $WANT: not a small regular file"; WANTED=SKIP
  else
    WANTED=$(cat "$WANT")
    if [ -n "$WANTED" ]; then
      n=$(printf '%s\n' "$WANTED" | wc -l)
      if [ "$n" -gt "$MAX" ] || printf '%s\n' "$WANTED" | grep -Evq "$LINE" \
         || [ "$(printf '%s\n' "$WANTED" | cut -d' ' -f1 | sort | uniq -d)" ] || [ "$(printf '%s\n' "$WANTED" | cut -d' ' -f2 | sort | uniq -d)" ]; then
        log "refused $WANT: a line is not 'address key' in range, too many lines, or an address or key twice"; WANTED=SKIP
      fi
    fi
  fi
fi

# the peers there now: managed = every address in the range; the others belong to tunnel-server.sh
# các peer đang có: do script quản = mọi địa chỉ nằm trong dải; còn lại là của tunnel-server.sh
declare -A MANAGED OTHER
while IFS=$'\t' read -r key ips; do
  [ -n "$key" ] || continue
  mine=1
  for ip in $ips; do printf '%s' "$ip" | grep -Eq "$ADDR" || mine=0; done
  [ "$ips" = "(none)" ] && mine=0
  if [ "$mine" = 1 ]; then MANAGED[$key]=$ips; else OTHER[$key]=1; fi
done < <("$WG" show "$IFACE" allowed-ips)

if [ "$WANTED" != SKIP ]; then
  declare -A KEEP
  while read -r addr key; do
    [ -n "${key:-}" ] || continue
    if [ "$key" = "$SERVER_PUB" ] || [ -n "${OTHER[$key]:-}" ]; then log "skipped $addr: key in use"; continue; fi
    KEEP[$key]=1
    [ "${MANAGED[$key]:-}" = "$addr/32" ] || "$WG" set "$IFACE" peer "$key" allowed-ips "$addr/32" || log "could not add $addr"
  done <<< "$WANTED"
  for key in "${!MANAGED[@]}"; do
    [ -n "${KEEP[$key]:-}" ] || "$WG" set "$IFACE" peer "$key" remove || log "could not remove a peer"
  done
fi

# the state the board reads: the server's public key and port, the last handshake of each managed peer, the keys of the others
# (so the board refuses them). Public facts only; written whole, readable by the board's own user.
# trạng thái bảng đọc: khoá công khai và cổng của máy chủ, lần bắt tay gần nhất của mỗi peer do script quản, khoá của các peer khác
# (để bảng từ chối chúng). Chỉ thông tin công khai; ghi nguyên file, người dùng của bảng đọc được.
mkdir -p "$OUT"
{
  printf '{"at": %s, "publicKey": "%s", "port": %s, "handshakes": {' "$(date +%s)" "$SERVER_PUB" "${PORT:-0}"
  first=1
  while IFS=$'\t' read -r key at; do
    printf '%s' "$key" | grep -Eq '^[A-Za-z0-9+/]{43}=$' || continue
    if [ -n "${OTHER[$key]:-}" ]; then continue; fi
    [ "$first" = 1 ] || printf ', '
    first=0
    printf '"%s": %s' "$key" "${at:-0}"
  done < <("$WG" show "$IFACE" latest-handshakes)
  printf '}, "otherKeys": ['
  first=1
  for key in "${!OTHER[@]}"; do
    [ "$first" = 1 ] || printf ', '
    first=0
    printf '"%s"' "$key"
  done
  printf ']}\n'
} > "$OUT/status.tmp"
chmod 644 "$OUT/status.tmp"
mv -f "$OUT/status.tmp" "$OUT/status"
