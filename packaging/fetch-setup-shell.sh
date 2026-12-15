#!/usr/bin/env bash
# Fetch the setup window shell that packaging/setup-shell-lock.json pins (github.com/anhle9x/ai-worker-setup-shell), and check its
# SHA-256 before anything uses it. The pages it shows are packaging/setup-ui, here; the shell is only the window around them.
# Tải vỏ cửa sổ cài mà packaging/setup-shell-lock.json ghim (github.com/anhle9x/ai-worker-setup-shell), và kiểm SHA-256 trước khi
# dùng. Các trang nó hiện là packaging/setup-ui, ở repo này; vỏ chỉ là cửa sổ bao quanh.
#   bash packaging/fetch-setup-shell.sh <macos-universal|windows-x64|linux-amd64|linux-arm64> <output file>
# Exit 0: the file is there and matches. Exit 3: no shell is pinned for that system (the installer then keeps its old window).
# Thoát 0: file đã có và khớp. Thoát 3: chưa ghim vỏ cho hệ đó (bộ cài khi ấy giữ cửa sổ cũ).
# Any other exit: the download or the check failed; nothing is left at the output path.
# Mã thoát khác: tải hoặc kiểm hỏng; không để lại gì ở đường dẫn đích.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
LOCK="${SETUP_SHELL_LOCK:-$HERE/setup-shell-lock.json}"
SYSTEM="${1:?usage: fetch-setup-shell.sh <macos-universal|windows-x64|linux-amd64|linux-arm64> <output file>}"
OUT="${2:?usage: fetch-setup-shell.sh <macos-universal|windows-x64|linux-amd64|linux-arm64> <output file>}"
PY="$(command -v python3 || command -v python)"

# repo, tag, name and sha256, each checked against a strict pattern, one per line
# repo, tag, tên file và sha256, mỗi thứ kiểm theo mẫu chặt, mỗi dòng một giá trị
FIELDS="$("$PY" - "$LOCK" "$SYSTEM" <<'PYEOF'
import json, re, sys
lock = json.load(open(sys.argv[1], encoding="utf-8"))
entry = (lock.get("files") or {}).get(sys.argv[2])
if entry is None:
    sys.exit("unknown system: " + sys.argv[2])
repo, tag, name, sha = lock.get("repo", ""), lock.get("tag", ""), entry.get("name", ""), entry.get("sha256", "")
if not tag or not name:
    sys.exit(3)
if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo): sys.exit("odd repo in the lock file")
if not re.fullmatch(r"[A-Za-z0-9_.-]+", tag): sys.exit("odd tag in the lock file")
if not re.fullmatch(r"[A-Za-z0-9_.-]+", name): sys.exit("odd file name in the lock file")
if not re.fullmatch(r"[0-9a-f]{64}", sha): sys.exit("the lock file needs a 64-character sha256 for " + name)
print(repo); print(tag); print(name); print(sha)
PYEOF
)" || { code=$?; [ "$code" -eq 3 ] && echo "No setup window shell is pinned for $SYSTEM." >&2; exit "$code"; }
# Python on Windows ends its lines with CR LF: drop the CR, or it ends up inside the address
# Python trên Windows kết dòng bằng CR LF: bỏ CR, không thì nó lọt vào địa chỉ tải
{ read -r REPO; read -r TAG; read -r NAME; read -r SHA; } <<<"${FIELDS//$'\r'/}"

mkdir -p "$(dirname "$OUT")"
TMP="$OUT.part"
rm -f "$TMP" "$OUT"
trap 'rm -f "$TMP"' EXIT
# a failed download is always exit 1: curl's own exit 3 must not read as "nothing pinned"
# tải hỏng thì luôn thoát 1: mã thoát 3 của curl không được hiểu thành "chưa ghim"
curl -fsSL --retry 3 -o "$TMP" "https://github.com/$REPO/releases/download/$TAG/$NAME" || { echo "Setup window shell $NAME ($TAG): the download failed." >&2; exit 1; }
if command -v sha256sum >/dev/null 2>&1; then GOT="$(sha256sum "$TMP" | cut -d' ' -f1)"; else GOT="$(shasum -a 256 "$TMP" | cut -d' ' -f1)"; fi
if [ "$GOT" != "$SHA" ]; then
  echo "Setup window shell $NAME ($TAG): sha256 is $GOT, the lock file says $SHA. Not used." >&2
  exit 1
fi
mv "$TMP" "$OUT"
trap - EXIT
chmod +x "$OUT"
echo "Setup window shell $TAG: $OUT"
