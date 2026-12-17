#!/bin/bash
# Sign the Tunnel updates for staff computers, with the Viewer update key (or the spare key): the Tunnel on each staff computer replaces
# itself only with what one of the keys compiled into it signed (packaging/tunnel/tunnelupdate.go). One program per system and chip,
# from the builds in packaging/tunnel/dist (build.sh) and the folder build-windows.sh wrote, into server/menubar/tunnel-updates/<target>/,
# which the server hands out first to the computers ticked "Try first" on the Admin page (board/packages.py, board/tunnel.py).
# Ký bản cập nhật Tunnel cho máy nhân viên, bằng khoá cập nhật Viewer (hoặc khoá dự phòng): Tunnel trên mỗi máy nhân viên chỉ tự thay
# bằng thứ một trong các khoá biên dịch sẵn trong nó đã ký (packaging/tunnel/tunnelupdate.go). Mỗi hệ và chip một chương trình, từ bản
# dựng trong packaging/tunnel/dist (build.sh) và thư mục build-windows.sh ghi ra, vào server/menubar/tunnel-updates/<target>/, nơi máy
# chủ phát trước cho các máy được tích "Thử trước" ở trang Quản trị (board/packages.py, board/tunnel.py).
#   bash packaging/tunnel/build.sh && bash packaging/tunnel/build-windows.sh <win-folder>
#   WINDOWS_DIR=<win-folder> bash packaging/sign-tunnel-updates.sh        (asks for the key's password / hỏi mật khẩu khoá)
# With the spare key: KEY=/path/to/tunnel-spare. Only some systems: TARGETS="windows-amd64 linux-amd64". Every target asked for must be
# there and right (system, chip, version, keys inside), or nothing is signed.
# Với khoá dự phòng: KEY=/đường/tunnel-spare. Chỉ vài hệ: TARGETS="windows-amd64 linux-amd64". Mọi target được yêu cầu phải có và đúng
# (hệ, chip, số bản, khoá bên trong), không thì không ký gì cả.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HERE="$ROOT/packaging/tunnel"
OUT="$ROOT/server/menubar/tunnel-updates"
KEY="${KEY:-$HOME/.ai-worker-keys/viewer-update}"
TARGETS="${TARGETS:-windows-amd64 windows-arm64 mac-arm64 mac-x64 linux-amd64 linux-arm64}"
DIST="${DIST:-$HERE/dist}"
WINDOWS_DIR="${WINDOWS_DIR:-}"
VERSION="${VERSION:-$(tr -d '[:space:]' < "$HERE/VERSION")}"
[[ "$VERSION" =~ ^[0-9]{1,4}(\.[0-9]{1,4}){1,3}$ ]] || { echo "Not a version: $VERSION" >&2; exit 1; }
[ -f "$KEY" ] && [ -f "$KEY.pub" ] || { echo "No key at $KEY (the Viewer update key, or the spare key from packaging/make-spare-key.sh)" >&2; exit 1; }
PUB="$(cut -d' ' -f1,2 "$KEY.pub")"
# the keys the new program carries: the Viewer update keys and the spare keys of this build computer; each program checked below must
# hold all of them, or the computers that take it could not take the next one
# các khoá chương trình mới mang theo: khoá cập nhật Viewer và khoá dự phòng của máy dựng này; mỗi chương trình kiểm dưới đây phải chứa
# đủ, không thì các máy nhận nó sẽ không nhận được bản kế tiếp
CARRIED="$(bash "$HERE/viewer-signers.sh");$(bash "$HERE/spare-signers.sh")"
case ";$CARRIED;" in *";$PUB;"*) ;; *) echo "$KEY.pub is neither a Viewer update key nor a spare key of the Tunnel builds" >&2; exit 1 ;; esac
SIGNERS_FILE="$(mktemp)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK" "$SIGNERS_FILE"' EXIT
echo "ai-worker-tunnel $PUB" > "$SIGNERS_FILE"

# check one program: its system and chip from its header, the version and every carried key among its bytes
# kiểm một chương trình: hệ và chip từ phần đầu của nó, số bản và mọi khoá mang theo nằm trong các byte của nó
check() {
  python3 -I - "$1" "$2" "$VERSION" "$CARRIED" <<'PY'
import struct, sys
path, target, version, carried = sys.argv[1:5]
data = open(path, "rb").read()
def fail(why):
    sys.exit("%s (%s): %s" % (path, target, why))
system, chip = target.split("-")
if system == "windows":
    if data[:2] != b"MZ":
        fail("not a Windows program")
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    machine = struct.unpack_from("<H", data, pe + 4)[0] if data[pe:pe + 4] == b"PE\0\0" else 0
    if machine != {"amd64": 0x8664, "arm64": 0xAA64}[chip]:
        fail("not built for %s" % chip)
elif system == "linux":
    if data[:4] != b"\x7fELF":
        fail("not a Linux program")
    if struct.unpack_from("<H", data, 18)[0] != {"amd64": 62, "arm64": 183}[chip]:
        fail("not built for %s" % chip)
else:
    # a universal Mac program: both chips inside (fat header, big-endian)
    # chương trình Mac phổ dụng: có cả hai chip bên trong (phần đầu fat, big-endian)
    if data[:4] != b"\xca\xfe\xba\xbe":
        fail("not a universal Mac program")
    count = struct.unpack_from(">I", data, 4)[0]
    cpus = {struct.unpack_from(">I", data, 8 + 20 * i)[0] for i in range(count)}
    if {"arm64": 0x0100000C, "x64": 0x01000007}[chip] not in cpus:
        fail("has no %s part" % chip)
if version.encode() not in data:
    fail("is not version %s" % version)
for key in filter(None, carried.split(";")):
    if key.split()[1].encode() not in data:
        fail("does not carry the key %s..." % key.split()[1][-12:])
PY
}

# find every program first, so a missing one stops the run before anything is signed
# tìm đủ mọi chương trình trước, để thiếu một cái thì dừng trước khi ký gì
declare -a PICKED=()
for target in $TARGETS; do
  case "$target" in
    mac-arm64|mac-x64) src="$DIST/aiw-tunnel" ;;
    linux-amd64|linux-arm64) src="$DIST/aiw-tunnel-$target" ;;
    windows-amd64) src="${WINDOWS_DIR:?set WINDOWS_DIR to the folder build-windows.sh wrote}/aiw-tunnel.exe" ;;
    windows-arm64) src="${WINDOWS_DIR:?set WINDOWS_DIR to the folder build-windows.sh wrote}/aiw-tunnel-arm64.exe" ;;
    *) echo "Unknown target: $target" >&2; exit 1 ;;
  esac
  [ -f "$src" ] || { echo "Missing for $target: $src" >&2; exit 1; }
  check "$src" "$target"
  PICKED+=("$target=$src")
done
# the Mac program can run here: it must say its version
# chương trình Mac chạy được ở đây: nó phải nói đúng số bản của nó
if [[ " $TARGETS " == *" mac-"* ]] && [ "$(uname -s)" = Darwin ]; then
  said="$("$DIST/aiw-tunnel" version)"
  [ "$said" = "$VERSION" ] || { echo "$DIST/aiw-tunnel says $said, not $VERSION" >&2; exit 1; }
fi

# one serial for this whole run, always higher than the one before: computers refuse a serial they already have or an older one
# một số thứ tự cho cả lần chạy này, luôn cao hơn lần trước: máy từ chối số thứ tự đã có hay cũ hơn
SERIAL="$(date -u +%Y%m%d%H%M%S)"
sha() { python3 -I -c 'import hashlib, sys; print(hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$1"; }
for pick in "${PICKED[@]}"; do
  target="${pick%%=*}"
  src="${pick#*=}"
  mkdir -p "$WORK/$target"
  pkg="$WORK/$target/package"
  cp "$src" "$pkg"
  printf 'app=ai-worker-tunnel\ntarget=%s\nversion=%s\nserial=%s\nsize=%s\nsha256=%s\n' \
    "$target" "$VERSION" "$SERIAL" "$(wc -c < "$pkg" | tr -d ' ')" "$(sha "$pkg")" > "$pkg.manifest"
  ssh-keygen -q -Y sign -f "$KEY" -n ai-worker-tunnel-update "$pkg.manifest"
  ssh-keygen -Y verify -f "$SIGNERS_FILE" -I ai-worker-tunnel -n ai-worker-tunnel-update -s "$pkg.manifest.sig" < "$pkg.manifest" > /dev/null
done
# all signed: now the folders replace the old ones, each with its three files together, so the server never hands out a manifest
# without its program
# ký xong cả: giờ các thư mục mới thay thư mục cũ, mỗi thư mục cùng ba file, để máy chủ không bao giờ phát bản kê thiếu chương trình
mkdir -p "$OUT"
for pick in "${PICKED[@]}"; do
  target="${pick%%=*}"
  rm -rf "$OUT/.$target.new" "$OUT/.$target.old"
  mv "$WORK/$target" "$OUT/.$target.new"
  [ -d "$OUT/$target" ] && mv "$OUT/$target" "$OUT/.$target.old"
  mv "$OUT/.$target.new" "$OUT/$target"
  rm -rf "$OUT/.$target.old"
  echo "Signed: $target $VERSION (update $SERIAL)"
done
echo "On the Admin page, tick \"Try first\" on one or two computers; open it to all once their Tunnel column shows $VERSION running."
