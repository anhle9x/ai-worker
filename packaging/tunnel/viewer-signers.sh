#!/usr/bin/env bash
# Prints the public keys of AI Worker Viewer updates, "ssh-ed25519 AAAA…" separated by ";", for the Tunnel builds to compile in
# (-X main.viewerSigners, packaging/tunnel/viewerupdate.go). From VIEWER_UPDATE_SIGNERS (CI: the Actions variable of the same name), else
# from ~/.ai-worker-keys/viewer-update-signers, whose lines are "ai-worker-viewer ssh-ed25519 AAAA…" (packaging/sign-viewer-updates.sh).
# Nothing to print: a Note on stderr, and the Tunnel built never updates the Viewer. A key that does not read stops the build.
# In ra các khoá công khai của bản cập nhật AI Worker Viewer, "ssh-ed25519 AAAA…" cách nhau bằng ";", để bản dựng Tunnel biên dịch vào
# (-X main.viewerSigners, packaging/tunnel/viewerupdate.go). Lấy từ VIEWER_UPDATE_SIGNERS (CI: biến Actions cùng tên), không có thì từ
# ~/.ai-worker-keys/viewer-update-signers, mỗi dòng dạng "ai-worker-viewer ssh-ed25519 AAAA…" (packaging/sign-viewer-updates.sh).
# Không có gì để in: một dòng Note ra stderr, và Tunnel được dựng không bao giờ cập nhật Viewer. Khoá không đọc được thì dừng bản dựng.
set -euo pipefail
TEXT="${VIEWER_UPDATE_SIGNERS:-}"
if [ -z "$TEXT" ] && [ -f "$HOME/.ai-worker-keys/viewer-update-signers" ]; then
  TEXT="$(cat "$HOME/.ai-worker-keys/viewer-update-signers")"
fi
OUT=""
while IFS= read -r line; do
  line="${line%%#*}"
  # "ai-worker-viewer ssh-ed25519 KEY [comment]" or "ssh-ed25519 KEY [comment]"; several may share one line, split by ";"
  # "ai-worker-viewer ssh-ed25519 KHOÁ [ghi chú]" hoặc "ssh-ed25519 KHOÁ [ghi chú]"; nhiều khoá chung một dòng thì cách bằng ";"
  set -- $line
  [ $# -eq 0 ] && continue
  [ "$1" = ai-worker-viewer ] && shift
  if [ "${1:-}" != ssh-ed25519 ] || ! [[ "${2:-}" =~ ^AAAAC3NzaC1lZDI1NTE5[A-Za-z0-9+/]{48}$ ]]; then
    echo "viewer-signers.sh: not an ed25519 public key: ${line:0:60}" >&2
    exit 1
  fi
  OUT="${OUT:+$OUT;}$1 $2"
done < <(printf '%s\n' "$TEXT" | tr ';' '\n')
if [ -z "$OUT" ]; then
  echo "Note: no Viewer update key (VIEWER_UPDATE_SIGNERS or ~/.ai-worker-keys/viewer-update-signers): this Tunnel never updates AI Worker Viewer" >&2
fi
printf '%s' "$OUT"
