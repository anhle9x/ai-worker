#!/bin/bash
# Sets up the ID server and the relay that AI Worker Viewer (remote support of staff computers) needs, on the board's server, with Docker,
# then writes VIEWER_SERVER and VIEWER_KEY into /etc/ai-worker.env so the installers the board hands out set up the Viewer.
# Dựng máy chủ ID và máy chủ chuyển tiếp mà AI Worker Viewer (hỗ trợ từ xa máy nhân viên) cần, trên máy chủ bảng nhóm, bằng Docker,
# rồi ghi VIEWER_SERVER và VIEWER_KEY vào /etc/ai-worker.env để các bộ cài bảng phát ra cài thêm Viewer.
#   sudo bash viewer-server.sh <board name>                 set up, or run again to update (the key and the computers' IDs stay)
#   sudo bash viewer-server.sh <board name> --everywhere    the same, with the ports open to every network instead of the office's
#   sudo bash viewer-server.sh <board name> --nets "203.0.113.10,10.99.0.0/24"   open the ports only to these, not to OFFICE_NETS
#   sudo bash viewer-server.sh <board name> --server-only   run the servers but leave the installers as they are (no VIEWER_* lines)
#   sudo bash viewer-server.sh --remove [--purge]           take it away; --purge also deletes the key
#   sudo bash viewer-server.sh <tên của bảng>               dựng, hoặc chạy lại để cập nhật (giữ khoá và ID các máy)
#   sudo bash viewer-server.sh <tên của bảng> --everywhere  như trên, mở cổng cho mọi mạng thay vì chỉ mạng văn phòng
#   sudo bash viewer-server.sh <tên của bảng> --nets "203.0.113.10,10.99.0.0/24"   chỉ mở cổng cho các mạng này, thay cho OFFICE_NETS
#   sudo bash viewer-server.sh <tên của bảng> --server-only chạy máy chủ nhưng giữ nguyên bộ cài (không ghi dòng VIEWER_*)
#   sudo bash viewer-server.sh --remove [--purge]           gỡ đi; --purge xoá cả khoá
# See docs/INSTALL.md, "Remote support with AI Worker Viewer". Xem docs/INSTALL.vi.md, "Hỗ trợ từ xa bằng AI Worker Viewer".
# The two programs (aiwv-id, the ID server, and aiwv-relay, the relay) are built here into the image ai-worker-viewer-server from
# viewer-server/Dockerfile: the open-source server programs the Viewer works with (THIRD-PARTY.md), pinned by digest, only renamed.
# Hai chương trình (aiwv-id, máy chủ ID, và aiwv-relay, máy chủ chuyển tiếp) được dựng tại đây thành ảnh ai-worker-viewer-server từ
# viewer-server/Dockerfile: các chương trình máy chủ mã nguồn mở mà Viewer làm việc cùng (THIRD-PARTY.md), ghim theo mã băm, chỉ đổi tên.
set -euo pipefail

case "${AI_WORKER_LANG:-${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}}" in
  vi*) AI_WORKER_LANG=vi ;;
  *) AI_WORKER_LANG=en ;;
esac
say() { if [ "$AI_WORKER_LANG" = vi ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }

VERSION=1.1.16
IMG_REPO=ai-worker-viewer-server
IMG="$IMG_REPO:$VERSION"
DOCKERFILE="$(cd "$(dirname "$0")" && pwd)/viewer-server/Dockerfile"
DATA=${VIEWER_DATA:-/var/lib/ai-worker-viewer-server}
ENV=${AI_WORKER_ENV:-/etc/ai-worker.env}
ID_NAME=ai-worker-viewer-id
RELAY_NAME=ai-worker-viewer-relay
TUNNEL_NET=10.99.0.0/24
UFW_TAG=ai-worker-viewer

MODE=setup
BOARD=""
EVERYWHERE=0
PURGE=0
SERVER_ONLY=0
GIVEN_NETS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --remove) MODE=remove ;;
    --purge) PURGE=1 ;;
    --everywhere) EVERYWHERE=1 ;;
    --server-only) SERVER_ONLY=1 ;;
    --nets)
      GIVEN_NETS="${2:-}"
      shift
      ;;
    -*)
      say "Unknown option: $1. Usage: sudo bash $0 <board name> [--everywhere | --nets \"<networks>\"] [--server-only], or sudo bash $0 --remove [--purge]" "Tuỳ chọn lạ: $1. Cách dùng: sudo bash $0 <tên của bảng> [--everywhere | --nets \"<các mạng>\"] [--server-only], hoặc sudo bash $0 --remove [--purge]"
      exit 1
      ;;
    *) BOARD="$1" ;;
  esac
  shift
done

if [ "$(id -u)" != 0 ]; then
  say "Run it with: sudo bash $0 <board name>" "Hãy chạy bằng: sudo bash $0 <tên của bảng>"
  exit 1
fi

# the ufw rules this script added, newest first so the numbers of the others do not move while deleting
# các luật ufw script này đã thêm, số lớn trước để số của các luật còn lại không đổi khi xoá
remove_ufw_rules() {
  command -v ufw >/dev/null 2>&1 || return 0
  local n
  for n in $(ufw status numbered 2>/dev/null | grep "# $UFW_TAG" | sed -n 's/^\[ *\([0-9]*\)\].*/\1/p' | sort -rn); do
    ufw --force delete "$n" >/dev/null
  done
}
# drops the two lines from the settings file, keeping its owner and mode
# bỏ hai dòng khỏi file cài đặt, giữ nguyên chủ sở hữu và quyền của file
remove_env_lines() {
  [ -f "$ENV" ] || return 0
  sed -i.bak -e '/^VIEWER_SERVER=/d' -e '/^VIEWER_KEY=/d' "$ENV"
  rm -f "$ENV.bak"
}
restart_webhook() {
  if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet ai-worker-webhook 2>/dev/null; then
    systemctl restart ai-worker-webhook
    say "  restarted ai-worker-webhook" "  đã khởi động lại ai-worker-webhook"
  fi
}

if [ "$MODE" = remove ]; then
  say "== Taking AI Worker Viewer's server away" "== Gỡ máy chủ của AI Worker Viewer"
  if command -v docker >/dev/null 2>&1; then
    docker rm -f "$ID_NAME" "$RELAY_NAME" >/dev/null 2>&1 || true
    docker image ls -q "$IMG_REPO" | sort -u | xargs -r docker image rm -f >/dev/null 2>&1 || true
  fi
  remove_ufw_rules
  remove_env_lines
  restart_webhook
  if [ "$PURGE" = 1 ]; then
    rm -rf "$DATA"
    say "  deleted $DATA: a new setup makes a new key, and every installer must be handed out again" "  đã xoá $DATA: lần dựng sau tạo khoá mới, và mọi bộ cài phải phát lại"
  else
    say "  kept the key in $DATA (add --purge to delete it)" "  giữ khoá trong $DATA (thêm --purge để xoá)"
  fi
  say "Done. The installers the board hands out no longer set up the Viewer; computers that have it keep it until it is uninstalled there." "Xong. Bộ cài bảng phát ra không còn cài Viewer; máy đã có Viewer vẫn giữ cho tới khi gỡ ở máy đó."
  exit 0
fi

if ! printf '%s' "$BOARD" | grep -Eq '^[A-Za-z0-9]([A-Za-z0-9-]{0,62}\.)+[A-Za-z]{2,63}$'; then
  say "Give the board's name, the one in the browser's address bar, without https://: sudo bash $0 board.example.com" "Hãy ghi tên của bảng, phần trên thanh địa chỉ trình duyệt, không có https://: sudo bash $0 board.example.com"
  exit 1
fi
if [ ! -f "$ENV" ]; then
  say "$ENV does not exist: install the board first (sudo bash install.sh). Nothing changed." "Chưa có $ENV: hãy cài bảng trước (sudo bash install.sh). Chưa sửa gì."
  exit 1
fi
if ! command -v docker >/dev/null 2>&1; then
  say "Docker is not installed: sudo apt install docker.io, then run this again. Nothing changed." "Chưa cài Docker: sudo apt install docker.io, rồi chạy lại. Chưa sửa gì."
  exit 1
fi

# who may reach the ports: the networks given with --nets, else the office networks the board already knows (OFFICE_NETS),
# and Tunnel when the server has it
# ai được tới các cổng: các mạng ghi sau --nets, không có thì các mạng văn phòng bảng đã biết (OFFICE_NETS), và Tunnel khi máy chủ có
# one network per line, only the characters of an IP address or range
# mỗi dòng một mạng, chỉ gồm các ký tự của địa chỉ hay dải IP
nets_of() {
  tr -d "\"'" | tr ', ' '\n\n' | grep -E '^[0-9A-Fa-f.:]+(/[0-9]{1,3})?$' || true
}
# a public range bigger than an office usually has: an IPv4 range of /20 or wider, an IPv6 range of /40 or wider; private ranges
# (10.x, 172.16-31.x, 192.168.x, fc00::/7) do not count, since nobody outside reaches them
# một dải công khai lớn hơn văn phòng thường có: dải IPv4 từ /20 trở lên, dải IPv6 từ /40 trở lên; dải riêng (10.x, 172.16-31.x,
# 192.168.x, fc00::/7) không tính, vì từ ngoài không ai tới được
is_wide() {
  local net="$1" bits
  case "$net" in */*) bits=${net##*/} ;; *) return 1 ;; esac
  case "$net" in
    10.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*|[Ff][CcDd]*) return 1 ;;
    *:*) [ "$bits" -le 40 ] ;;
    *) [ "$bits" -le 20 ] ;;
  esac
}
NETS=""
if [ "$EVERYWHERE" = 0 ]; then
  if [ -n "$GIVEN_NETS" ]; then
    NETS=$(printf '%s' "$GIVEN_NETS" | nets_of)
  else
    NETS=$(sed -n 's/^OFFICE_NETS=//p' "$ENV" | tail -1 | nets_of)
  fi
  # Tunnel: the older WireGuard setup, or the Tunnel server
  # Tunnel: kiểu WireGuard cũ, hoặc máy chủ Tunnel
  if [ -f /etc/wireguard/wg0.conf ] || [ -f /etc/ai-worker-tunnel-server/server.conf ]; then
    NETS=$(printf '%s\n%s\n' "$NETS" "$TUNNEL_NET")
  fi
  NETS=$(printf '%s\n' "$NETS" | sed '/^$/d' | sort -u)
  if [ -z "$NETS" ]; then
    say "$ENV has no OFFICE_NETS and the server has no Tunnel, so there is no network to open the ports to. Add OFFICE_NETS (docs/INSTALL.md, \"Sending from outside the office\"), or run with --everywhere. Nothing changed." "$ENV chưa có OFFICE_NETS và máy chủ chưa có Tunnel, nên không có mạng nào để mở cổng. Hãy thêm OFFICE_NETS (docs/INSTALL.vi.md, \"Gửi từ ngoài văn phòng\"), hoặc chạy với --everywhere. Chưa sửa gì."
    exit 1
  fi
fi

WIDE=""
for net in $NETS; do
  if is_wide "$net"; then WIDE="$WIDE $net"; fi
done
if [ -n "$WIDE" ]; then
  say "Note: these are whole provider ranges, far more addresses than an office:$WIDE. The server's key and the Accept click still guard each session; to open the ports only to the office, run again with --nets \"<office IP>\"." "Lưu ý: đây là cả dải của nhà mạng, nhiều địa chỉ hơn văn phòng rất nhiều:$WIDE. Khoá của máy chủ và cú bấm Chấp nhận vẫn chặn từng phiên; muốn chỉ mở cổng cho văn phòng, chạy lại với --nets \"<IP văn phòng>\"."
fi
if [ "$SERVER_ONLY" = 0 ]; then
  say "From now on the installers the board hands out also set up AI Worker Viewer on staff computers (add --server-only to leave them as they are)." "Từ giờ các bộ cài bảng phát ra sẽ cài thêm AI Worker Viewer trên máy nhân viên (thêm --server-only để giữ nguyên bộ cài)."
fi

say "== 1/4 The server image" "== 1/4 Ảnh máy chủ"
# built here, not downloaded ready-made, so nothing on the server carries the original program's name; built again only when
# the Dockerfile changed (its SHA-256 is a label of the image), and the images it started from are taken away afterwards
# dựng tại chỗ chứ không tải ảnh dựng sẵn, để trên máy chủ không còn gì mang tên chương trình gốc; chỉ dựng lại khi Dockerfile đổi
# (mã SHA-256 của nó là một nhãn của ảnh), và các ảnh dùng để dựng được gỡ đi sau đó
if [ ! -f "$DOCKERFILE" ]; then
  say "$DOCKERFILE is missing: copy the whole server folder of AI Worker, not only this script. Nothing changed." "Thiếu $DOCKERFILE: hãy chép cả thư mục server của AI Worker, không chỉ script này. Chưa sửa gì."
  exit 1
fi
RECIPE=$(sha256sum "$DOCKERFILE" | cut -d' ' -f1)
OLD_ID=$(docker image inspect -f '{{.Id}}' "$IMG" 2>/dev/null || true)
if [ "$(docker image inspect -f '{{index .Config.Labels "ai-worker-viewer.recipe"}}' "$IMG" 2>/dev/null || true)" != "$RECIPE" ]; then
  say "  building $IMG (it downloads a few MB)" "  đang dựng $IMG (tải vài MB)"
  BUILD_LOG=$(mktemp)
  if ! docker build --pull --label "ai-worker-viewer.recipe=$RECIPE" -t "$IMG" - < "$DOCKERFILE" > "$BUILD_LOG" 2>&1; then
    cat "$BUILD_LOG"
    rm -f "$BUILD_LOG"
    say "Could not build $IMG (the lines above say why). Nothing else changed." "Không dựng được $IMG (các dòng trên nói vì sao). Chưa sửa gì khác."
    exit 1
  fi
  rm -f "$BUILD_LOG"
  # the classic builder keeps the steps of the renaming stage as untagged images; BuildKit keeps them only in its build cache
  # trình dựng cũ giữ các bước của bước đổi tên thành ảnh không tên; BuildKit chỉ giữ trong bộ nhớ đệm dựng của nó
  docker image prune -f --filter label=ai-worker-viewer.stage=rename >/dev/null 2>&1 || true
  for base in $(sed -n 's/^FROM \([^ ]*@sha256:[0-9a-f]*\).*/\1/p' "$DOCKERFILE"); do
    docker image rm "$base" >/dev/null 2>&1 || true
  done
fi
say "  $IMG" "  $IMG"

say "== 2/4 Ports 21115-21117/tcp and 21116/udp" "== 2/4 Cổng 21115-21117/tcp và 21116/udp"
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
  remove_ufw_rules
  if [ "$EVERYWHERE" = 1 ]; then
    ufw allow 21115:21117/tcp comment "$UFW_TAG" >/dev/null
    ufw allow 21116/udp comment "$UFW_TAG" >/dev/null
    say "  open to every network" "  mở cho mọi mạng"
  else
    for net in $NETS; do
      ufw allow from "$net" to any port 21115:21117 proto tcp comment "$UFW_TAG" >/dev/null
      ufw allow from "$net" to any port 21116 proto udp comment "$UFW_TAG" >/dev/null
      say "  open to $net" "  mở cho $net"
    done
  fi
else
  say "  ufw is not on: open these ports in your firewall yourself, only to the networks of your staff and admins." "  ufw không bật: tự mở các cổng này ở tường lửa của bạn, chỉ cho mạng của nhân viên và quản trị."
fi
say "  If your provider has a firewall in front of the server, open the same ports there too." "  Nếu nhà cung cấp có tường lửa riêng trước máy chủ, mở cùng các cổng đó ở đó nữa."

say "== 3/4 The ID server and the relay" "== 3/4 Máy chủ ID và máy chủ chuyển tiếp"
mkdir -p "$DATA"
chmod 700 "$DATA"
docker rm -f "$ID_NAME" "$RELAY_NAME" >/dev/null 2>&1 || true
# -k _ makes both refuse a computer that does not hold the server's public key
# -k _ khiến cả hai từ chối máy không có khoá công khai của máy chủ
docker run -d --name "$RELAY_NAME" --network host --restart unless-stopped -v "$DATA:/root" "$IMG" aiwv-relay -k _ >/dev/null
docker run -d --name "$ID_NAME" --network host --restart unless-stopped -v "$DATA:/root" "$IMG" aiwv-id -r "$BOARD:21117" -k _ >/dev/null
# the image the containers ran on before, when it was built again (or was the earlier, downloaded one)
# ảnh mà container chạy trước đó, khi ảnh vừa được dựng lại (hoặc là ảnh tải về của bản trước)
NEW_ID=$(docker image inspect -f '{{.Id}}' "$IMG")
if [ -n "$OLD_ID" ] && [ "$OLD_ID" != "$NEW_ID" ]; then
  docker image rm "$OLD_ID" >/dev/null 2>&1 || true
fi

say "== 4/4 Checking" "== 4/4 Kiểm tra"
KEY=""
for _ in $(seq 1 20); do
  KEY=$(cat "$DATA/id_ed25519.pub" 2>/dev/null || true)
  printf '%s' "$KEY" | grep -Eq '^[A-Za-z0-9+/]{43}=$' && break
  KEY=""
  sleep 1
done
for name in "$ID_NAME" "$RELAY_NAME"; do
  state=$(docker inspect -f '{{.State.Status}}' "$name" 2>/dev/null || true)
  if [ -n "$state" ]; then
    say "  $name: $state" "  $name: $state"
  else
    say "  $name: missing" "  $name: không thấy"
  fi
done
if [ -z "$KEY" ]; then
  say "No public key in $DATA/id_ed25519.pub after 20 seconds: see docker logs $ID_NAME. $ENV is unchanged." "Sau 20 giây vẫn chưa có khoá công khai trong $DATA/id_ed25519.pub: xem docker logs $ID_NAME. $ENV giữ nguyên."
  exit 1
fi

if [ "$SERVER_ONLY" = 1 ]; then
  say "  --server-only: $ENV left as it is, the installers do not set up the Viewer" "  --server-only: giữ nguyên $ENV, bộ cài không cài Viewer"
  say "Done. Public key (not a secret, the installers carry it): $KEY" "Xong. Khoá công khai (không phải bí mật, các bộ cài mang theo nó): $KEY"
  exit 0
fi
remove_env_lines
printf 'VIEWER_SERVER=%s\nVIEWER_KEY=%s\n' "$BOARD" "$KEY" >> "$ENV"
say "  wrote VIEWER_SERVER=$BOARD and VIEWER_KEY to $ENV: the installers now set up the Viewer" "  đã ghi VIEWER_SERVER=$BOARD và VIEWER_KEY vào $ENV: bộ cài giờ cài thêm Viewer"
restart_webhook
say "Done. Public key (not a secret, the installers carry it): $KEY" "Xong. Khoá công khai (không phải bí mật, các bộ cài mang theo nó): $KEY"
say "Next: hand out the installers again from the Admin page (docs/INSTALL.md, \"Remote support with AI Worker Viewer\")." "Tiếp theo: phát lại các bộ cài từ trang Quản trị (docs/INSTALL.vi.md, \"Hỗ trợ từ xa bằng AI Worker Viewer\")."
