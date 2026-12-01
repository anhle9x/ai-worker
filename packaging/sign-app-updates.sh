#!/bin/bash
# Sign the menu bar app updates for Windows and Ubuntu with the release key, so installed apps update themselves.
# Ký bản cập nhật app thanh menu cho Windows và Ubuntu bằng khoá phát hành, để app đã cài tự cập nhật.
# Run on the signing computer after fetch-msi.sh brought server/menubar/AI-Worker.msi: bash packaging/sign-app-updates.sh (asks for the key password).
# Chạy trên máy giữ khoá ký sau khi fetch-msi.sh lấy về server/menubar/AI-Worker.msi: bash packaging/sign-app-updates.sh (hỏi mật khẩu khoá).
# Another key: KEY=/path/to/key; its public lines: SIGNERS=/path/to/allowed_signers (the same as packaging/release.sh).
# Khoá khác: KEY=/đường/khoá; dòng khoá công khai: SIGNERS=/đường/allowed_signers (giống packaging/release.sh).
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MENUBAR="$ROOT/server/menubar"
KEY="${KEY:-$HOME/.ai-worker-keys/main}"
SIGNERS="${SIGNERS:-$HOME/.ai-worker-keys/allowed_signers}"
grep -qE '^[[:space:]]*ai-worker[[:space:]]+ssh-' "$SIGNERS" 2>/dev/null || { echo "No public key in $SIGNERS (see docs/INSTALL.md)" >&2; exit 1; }
version() { python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$MENUBAR/app-versions.json" "$1"; }
# the manifest names the app, the version and the exact bytes; apps check it with the public key they carry
# bản kê ghi tên app, số bản và đúng từng byte; app kiểm nó bằng khoá công khai nó mang theo
sign() {
  local file="$1" app="$2" ver="$3"
  printf 'app=%s\nversion=%s\nsize=%s\nsha256=%s\n' "$app" "$ver" "$(wc -c < "$file" | tr -d ' ')" "$(shasum -a 256 "$file" | cut -d' ' -f1)" > "$file.manifest"
  rm -f "$file.manifest.sig"
  ssh-keygen -q -Y sign -f "$KEY" -n ai-worker-app "$file.manifest"
  ssh-keygen -Y verify -f "$SIGNERS" -I ai-worker -n ai-worker-app -s "$file.manifest.sig" < "$file.manifest" > /dev/null
  echo "Signed: $file ($app $ver)"
}
# the Ubuntu .deb is built by the server, so it carries the public key from here (installed under /usr/lib, owned by root)
# gói .deb Ubuntu do máy chủ dựng, nên nó mang khoá công khai từ đây (cài vào /usr/lib, thuộc root)
grep -E '^[[:space:]]*ai-worker[[:space:]]+ssh-' "$SIGNERS" > "$MENUBAR/update-signers"
if [ -f "$MENUBAR/AI-Worker.msi" ]; then
  sign "$MENUBAR/AI-Worker.msi" ai-worker-menubar-windows "$(version windows)"
else
  echo "No server/menubar/AI-Worker.msi: run server/menubar/windows-app/fetch-msi.sh first; Windows skipped" >&2
fi
# Ubuntu: the app's code files only (the server writes each team's address into config.json, which updates never touch)
# Ubuntu: chỉ các file mã của app (máy chủ ghi địa chỉ của từng nhóm vào config.json, bản cập nhật không bao giờ đụng tới)
TAR="$MENUBAR/AI-Worker-linux-app.tar"
(cd "$MENUBAR" && COPYFILE_DISABLE=1 tar --uid 0 --gid 0 --uname root --gname root -cf "$TAR" ai-worker-indicator.py ai-worker.1m.py vi.json)
sign "$TAR" ai-worker-menubar-linux "$(version linux)"
