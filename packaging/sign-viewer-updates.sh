#!/bin/bash
# Sign the AI Worker Viewer updates for staff computers, with the Viewer update key (not the release key): the Tunnel service on each
# staff computer installs only what this key signed (packaging/tunnel/viewerupdate.go). One package per system and chip, from the build
# packaging/viewer-lock.json pins, into server/menubar/viewer-updates/<system-chip>/, which the server hands out (board/packages.py).
# Ký bản cập nhật AI Worker Viewer cho máy nhân viên, bằng khoá cập nhật Viewer (không phải khoá phát hành): dịch vụ Tunnel trên mỗi máy
# nhân viên chỉ cài thứ khoá này đã ký (packaging/tunnel/viewerupdate.go). Mỗi hệ và loại chip một gói, từ bản packaging/viewer-lock.json
# ghim, vào server/menubar/viewer-updates/<hệ-chip>/, nơi máy chủ phát ra (board/packages.py).
#   bash packaging/sign-viewer-updates.sh            (asks for the key's password / hỏi mật khẩu khoá)
# The key, once, on the signing computer only, with a password; the public line goes to the Tunnel builds (packaging/tunnel/viewer-signers.sh)
# and to the Actions variable VIEWER_UPDATE_SIGNERS of the public repository:
# Khoá, một lần, chỉ trên máy ký, có mật khẩu; dòng công khai vào bản dựng Tunnel (packaging/tunnel/viewer-signers.sh) và biến Actions
# VIEWER_UPDATE_SIGNERS của repo public:
#   ssh-keygen -t ed25519 -C ai-worker-viewer-update -f ~/.ai-worker-keys/viewer-update
#   echo "ai-worker-viewer $(cut -d' ' -f1,2 ~/.ai-worker-keys/viewer-update.pub)" > ~/.ai-worker-keys/viewer-update-signers
# Another key: KEY=/path/to/key SIGNERS=/path/to/signers. Only some systems: TARGETS="windows-amd64 linux-amd64".
# Khoá khác: KEY=/đường/khoá SIGNERS=/đường/signers. Chỉ vài hệ: TARGETS="windows-amd64 linux-amd64".
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/server/menubar/viewer-updates"
KEY="${KEY:-$HOME/.ai-worker-keys/viewer-update}"
SIGNERS="${SIGNERS:-$HOME/.ai-worker-keys/viewer-update-signers}"
TARGETS="${TARGETS:-windows-amd64 mac-arm64 mac-x64 linux-amd64}"
COMPANY="${COMPANY:-$ROOT/packaging/company.json}"
[ -f "$KEY" ] || { echo "No Viewer update key at $KEY: make it first (see the top of this file)" >&2; exit 1; }
grep -qE '^[[:space:]]*ai-worker-viewer[[:space:]]+ssh-ed25519 ' "$SIGNERS" 2>/dev/null || { echo "No ai-worker-viewer line in $SIGNERS (see the top of this file)" >&2; exit 1; }
# the key the Tunnel builds compile in must be this one, or no computer will take what is signed here
# khoá mà bản dựng Tunnel biên dịch vào phải là khoá này, không thì không máy nào nhận thứ được ký ở đây
PUB="$(cut -d' ' -f1,2 "$KEY.pub")"
grep -qF "$PUB" "$SIGNERS" || { echo "$KEY.pub is not in $SIGNERS" >&2; exit 1; }

read -r TAG < <(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["tag"])' "$ROOT/packaging/viewer-lock.json")
SUFFIX=""
[[ "$TAG" =~ -([0-9]{1,4})$ ]] && SUFFIX="-${BASH_REMATCH[1]}"
# the Mac part is the staff package of the Mac installer, with this team's ID server (company.json "viewer")
# phần Mac là gói nhân viên của bộ cài Mac, với máy chủ ID của nhóm này (company.json "viewer")
VIEWER_SETTINGS=$(python3 -c '
import json, re, sys
v = json.load(open(sys.argv[1])).get("viewer") or {}
s, k = str(v.get("server") or ""), str(v.get("key") or "")
if re.fullmatch(r"[A-Za-z0-9.-]{1,253}(:[0-9]{1,5})?", s) and re.fullmatch(r"[A-Za-z0-9+/]{43}=", k): print(s, k)
' "$COMPANY" 2>/dev/null || true)
# one serial for this whole run, always higher than the one before: computers refuse a serial they already have or an older one
# một số thứ tự cho cả lần chạy này, luôn cao hơn lần trước: máy từ chối số thứ tự đã có hay cũ hơn
SERIAL="$(date -u +%Y%m%d%H%M%S)"
WORK="$(mktemp -d)"
trap 'hdiutil detach -quiet "$WORK/mnt" 2>/dev/null || true; rm -rf "$WORK"' EXIT
sha() { python3 -c 'import hashlib, sys; print(hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$1"; }
signed=0
for target in $TARGETS; do
  case "$target" in
    windows-amd64) pin=windows ;; linux-amd64) pin=linux-deb ;; mac-arm64) pin=mac-arm64 ;; mac-x64) pin=mac-x64 ;;
    *) echo "Unknown system: $target" >&2; exit 1 ;;
  esac
  name=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["files"].get(sys.argv[2], {}).get("name", ""))' "$ROOT/packaging/viewer-lock.json" "$pin")
  version=""
  [[ "$name" =~ ^ai-worker-viewer-([0-9]{1,4}(\.[0-9]{1,4}){1,3})- ]] && version="${BASH_REMATCH[1]}$SUFFIX"
  if [ -z "$version" ]; then
    echo "Note: no Viewer for $target pinned in packaging/viewer-lock.json; skipped" >&2
    continue
  fi
  mkdir -p "$WORK/$target"
  pkg="$WORK/$target/package"
  case "$target" in
    mac-*)
      [ -n "$VIEWER_SETTINGS" ] || { echo "Note: no \"viewer\" in $COMPANY; the Mac updates are skipped" >&2; continue; }
      bash "$ROOT/packaging/fetch-viewer.sh" "$pin" "$WORK/$target.dmg"
      mkdir -p "$WORK/mnt"
      hdiutil attach -quiet -nobrowse -readonly -mountpoint "$WORK/mnt" "$WORK/$target.dmg"
      ditto "$WORK/mnt/AIWorkerViewer.app" "$WORK/$target/app/AIWorkerViewer.app"
      hdiutil detach -quiet "$WORK/mnt"
      VIEWER_SERVER="${VIEWER_SETTINGS% *}" VIEWER_KEY="${VIEWER_SETTINGS#* }" \
        bash "$ROOT/packaging/viewer/build-mac-pkg.sh" staff "$WORK/$target/app/AIWorkerViewer.app" "$pkg" >&2
      ;;
    *) bash "$ROOT/packaging/fetch-viewer.sh" "$pin" "$pkg" ;;
  esac
  printf 'app=ai-worker-viewer\ntarget=%s\nversion=%s\nserial=%s\nsize=%s\nsha256=%s\n' \
    "$target" "$version" "$SERIAL" "$(wc -c < "$pkg" | tr -d ' ')" "$(sha "$pkg")" > "$pkg.manifest"
  ssh-keygen -q -Y sign -f "$KEY" -n ai-worker-viewer-update "$pkg.manifest"
  ssh-keygen -Y verify -f "$SIGNERS" -I ai-worker-viewer -n ai-worker-viewer-update -s "$pkg.manifest.sig" < "$pkg.manifest" > /dev/null
  # the three files replace the old ones together, so the server never hands out a manifest without its package
  # ba file thay ba file cũ cùng lúc, để máy chủ không bao giờ phát bản kê thiếu gói
  mkdir -p "$OUT"
  rm -rf "$OUT/.$target.new"
  mv "$WORK/$target" "$OUT/.$target.new"
  rm -rf "$OUT/.$target.new/app"
  rm -rf "$OUT/.$target.old"
  [ -d "$OUT/$target" ] && mv "$OUT/$target" "$OUT/.$target.old"
  mv "$OUT/.$target.new" "$OUT/$target"
  rm -rf "$OUT/.$target.old"
  echo "Signed: $target $version (update $SERIAL)"
  signed=$((signed + 1))
done
[ "$signed" -gt 0 ] || { echo "Nothing signed" >&2; exit 1; }
