#!/bin/bash
# The tunnel core (internal/core): the protocol and cryptography of aiw-tunnel, copied from its open-source library (LICENSES.txt)
# with only the import paths changed, so the program carries AI Worker's names. Nobody edits internal/core by hand: this script makes
# it again from the version pinned in core-lock.json, the same way every time.
#   bash update-core.sh             make internal/core from the pinned version (after a fresh clone, or to undo a hand edit)
#   bash update-core.sh --check     make it in a temporary folder and compare: exits 1 when internal/core differs (CI runs this)
#   bash update-core.sh --to <rev>  move the pin to a newer commit or version of the library, then make internal/core from it;
#                                   read the library's changes first, then run the Tunnel tests (docs/TEST-PLAN.md) before committing
# Each download goes through `go mod download`, so Go checks it against the public checksum database (sum.golang.org); this script also
# checks it against the hash in core-lock.json, so a pinned version that changed upstream is refused.
# Lõi đường hầm (internal/core): giao thức và mã hoá của aiw-tunnel, chép từ thư viện mã nguồn mở của nó (LICENSES.txt), chỉ đổi đường
# dẫn import, để chương trình mang tên của AI Worker. Không ai sửa tay internal/core: script này dựng lại nó từ bản ghim trong
# core-lock.json, lần nào cũng y như nhau.
#   bash update-core.sh             dựng internal/core từ bản đã ghim (sau khi clone, hoặc để bỏ một chỗ sửa tay)
#   bash update-core.sh --check     dựng vào thư mục tạm rồi so: thoát 1 khi internal/core khác (CI chạy lệnh này)
#   bash update-core.sh --to <rev>  dời bản ghim sang commit hay phiên bản mới hơn của thư viện, rồi dựng internal/core từ đó;
#                                   đọc thay đổi của thư viện trước, rồi chạy các bài kiểm Tunnel (docs/TEST-PLAN.vi.md) trước khi commit
# Mỗi lần tải đi qua `go mod download`, nên Go đối chiếu với sổ mã băm công khai (sum.golang.org); script còn đối chiếu với mã băm trong
# core-lock.json, nên một bản đã ghim mà bị đổi ở nguồn sẽ bị từ chối.
set -euo pipefail
cd "$(dirname "$0")"

case "${AI_WORKER_LANG:-${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}}" in
  vi*) AI_WORKER_LANG=vi ;;
  *) AI_WORKER_LANG=en ;;
esac
say() { if [ "$AI_WORKER_LANG" = vi ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }

LOCK=core-lock.json
DEST=internal/core
NEW_PATH=aiworker/tunnel/internal/core
# the packages aiw-tunnel uses on Mac, Linux and Windows, and those they pull in (go list -deps, for each system)
# các gói aiw-tunnel dùng trên Mac, Linux và Windows, cùng các gói chúng kéo theo (go list -deps, cho từng hệ)
PKGS="conn conn/winrio device ipc ipc/namedpipe ratelimiter replay rwcancel tai64n tun"

lock_field() { python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$LOCK" "$1"; }
MODULE=$(lock_field module)
MODE=make
REV=""
case "${1:-}" in
  "") ;;
  --check) MODE=check ;;
  --to) MODE=to; REV="${2:-}" ;;
  *)
    say "Usage: bash $0 [--check | --to <commit or version>]" "Cách dùng: bash $0 [--check | --to <commit hay phiên bản>]"
    exit 1 ;;
esac

# downloaded from an empty folder, so go.mod and go.sum here stay as they are
# tải từ một thư mục trống, để go.mod và go.sum ở đây giữ nguyên
WANT=$(lock_field version)
if [ "$MODE" = to ]; then
  if [ -z "$REV" ]; then
    say "Give the commit or version: bash $0 --to <rev>" "Hãy ghi commit hay phiên bản: bash $0 --to <rev>"
    exit 1
  fi
  WANT=$REV
fi
EMPTY=$(mktemp -d)
INFO=$(cd "$EMPTY" && GOFLAGS= go mod download -json "$MODULE@$WANT")
rmdir "$EMPTY"
read -r SRC VERSION SUM < <(printf '%s' "$INFO" | python3 -c 'import json, sys; d = json.load(sys.stdin); print(d["Dir"], d["Version"], d["Sum"])')
if [ "$MODE" != to ] && [ "$SUM" != "$(lock_field sum)" ]; then
  say "The pinned version's hash is not the one in $LOCK ($SUM): nothing changed." "Mã băm của bản đã ghim không khớp $LOCK ($SUM): chưa sửa gì."
  exit 1
fi

# copy each package's own Go files (not its tests) and the licence; change only the import path, nothing else
# chép file Go của từng gói (không lấy bài kiểm) và giấy phép; chỉ đổi đường dẫn import, không đổi gì khác
make_core() {
  local out=$1 p f
  rm -rf "$out"
  for p in $PKGS; do
    mkdir -p "$out/$p"
    for f in "$SRC/$p"/*.go; do
      case "$f" in *_test.go) continue ;; esac
      sed "s#\"$MODULE/#\"$NEW_PATH/#g" "$f" > "$out/$p/$(basename "$f")"
    done
  done
  cp "$SRC/LICENSE" "$out/LICENSE"
  printf '%s\n' "Made by packaging/tunnel/update-core.sh from $VERSION ($SUM): do not edit by hand." > "$out/ORIGIN"
  chmod -R u+w,go-w "$out"
}

if [ "$MODE" = check ]; then
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  make_core "$T/core"
  if diff -r "$T/core" "$DEST" > "$T/diff" 2>&1; then
    say "internal/core is the pinned version, unchanged." "internal/core đúng bản đã ghim, không bị sửa."
    exit 0
  fi
  head -40 "$T/diff"
  say "internal/core differs from the pinned version: run bash $0 and commit, or undo the hand edit." "internal/core khác bản đã ghim: chạy bash $0 rồi commit, hoặc bỏ chỗ sửa tay."
  exit 1
fi

make_core "$DEST"
if [ "$MODE" = to ]; then
  python3 - "$LOCK" "$VERSION" "$SUM" <<'PY'
import json, sys
p, version, s = sys.argv[1:]
d = json.load(open(p)); d["version"] = version; d["sum"] = s
open(p, "w").write(json.dumps(d, indent=2) + "\n")
PY
  say "Pinned $VERSION. Now: go mod tidy, go vet ./..., go test ./..., and the Tunnel tests in docs/TEST-PLAN.md." "Đã ghim $VERSION. Tiếp theo: go mod tidy, go vet ./..., go test ./..., và các bài kiểm Tunnel trong docs/TEST-PLAN.vi.md."
else
  say "internal/core made from $VERSION." "Đã dựng internal/core từ $VERSION."
fi
