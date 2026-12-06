#!/usr/bin/env bash
# Fetch the AI Worker Viewer build that packaging/viewer-lock.json pins, and check its SHA-256 before anything uses it.
# Tải bản AI Worker Viewer mà packaging/viewer-lock.json ghim, và kiểm SHA-256 trước khi dùng.
# The Viewer (remote support of staff computers) is built in its own repository; the installers here carry that exact build.
# Viewer (hỗ trợ từ xa máy nhân viên) được dựng ở repo riêng; các bộ cài ở đây mang đúng bản dựng đó.
#   bash packaging/fetch-viewer.sh <windows|mac-arm64|mac-x64|linux-deb> <output file>
# Exit 0: the file is there and matches. Exit 3: no build is pinned for that system (the installer is then built without the Viewer).
# Thoát 0: file đã có và khớp. Thoát 3: chưa ghim bản nào cho hệ đó (bộ cài khi ấy dựng không kèm Viewer).
# Any other exit: the download or the check failed; nothing is left at the output path.
# Mã thoát khác: tải hoặc kiểm hỏng; không để lại gì ở đường dẫn đích.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
LOCK="${VIEWER_LOCK:-$HERE/viewer-lock.json}"
SYSTEM="${1:?usage: fetch-viewer.sh <windows|mac-arm64|mac-x64|linux-deb> <output file>}"
OUT="${2:?usage: fetch-viewer.sh <windows|mac-arm64|mac-x64|linux-deb> <output file>}"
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
)" || { code=$?; [ "$code" -eq 3 ] && echo "No AI Worker Viewer build is pinned for $SYSTEM." >&2; exit "$code"; }
# Python on Windows ends its lines with CR LF: drop the CR, or it ends up inside the address
# Python trên Windows kết dòng bằng CR LF: bỏ CR, không thì nó lọt vào địa chỉ tải
{ read -r REPO; read -r TAG; read -r NAME; read -r SHA; } <<<"${FIELDS//$'\r'/}"

mkdir -p "$(dirname "$OUT")"
TMP="$OUT.part"
rm -f "$TMP" "$OUT"
trap 'rm -f "$TMP"' EXIT
# a failed download is always exit 1: curl's own exit 3 must not read as "nothing pinned"
# tải hỏng thì luôn thoát 1: mã thoát 3 của curl không được hiểu thành "chưa ghim"
curl -fsSL --retry 3 -o "$TMP" "https://github.com/$REPO/releases/download/$TAG/$NAME" || { echo "AI Worker Viewer $NAME ($TAG): the download failed." >&2; exit 1; }
if command -v sha256sum >/dev/null 2>&1; then GOT="$(sha256sum "$TMP" | cut -d' ' -f1)"; else GOT="$(shasum -a 256 "$TMP" | cut -d' ' -f1)"; fi
if [ "$GOT" != "$SHA" ]; then
  echo "AI Worker Viewer $NAME ($TAG): sha256 is $GOT, the lock file says $SHA. Not used." >&2
  exit 1
fi
mv "$TMP" "$OUT"
trap - EXIT
echo "AI Worker Viewer $TAG: $OUT"
