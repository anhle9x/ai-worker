#!/usr/bin/env bash
# Prints the public half of the spare key, "ssh-ed25519 AAAA…" separated by ";", for the Tunnel builds to compile in
# (-X main.spareSigners, packaging/tunnel/tunnelupdate.go): a Tunnel update signed with it is taken as one signed with the Viewer update key,
# for the day that key is lost (docs/TUNNEL-UPDATES.md). From TUNNEL_SPARE_SIGNERS (CI: the Actions variable of the same name), else from
# ~/.ai-worker-keys/tunnel-spare-signers, whose lines are "ai-worker-tunnel-spare ssh-ed25519 AAAA…" (packaging/make-spare-key.sh).
# Nothing to print: a Note on stderr, and only the Viewer update key signs Tunnel updates. A key that does not read stops the build.
# In ra nửa công khai của khoá dự phòng, "ssh-ed25519 AAAA…" cách nhau bằng ";", để bản dựng Tunnel biên dịch vào
# (-X main.spareSigners, packaging/tunnel/tunnelupdate.go): bản cập nhật Tunnel ký bằng nó được nhận như ký bằng khoá cập nhật Viewer,
# cho ngày mất khoá đó (docs/TUNNEL-UPDATES.vi.md). Lấy từ TUNNEL_SPARE_SIGNERS (CI: biến Actions cùng tên), không có thì từ
# ~/.ai-worker-keys/tunnel-spare-signers, mỗi dòng dạng "ai-worker-tunnel-spare ssh-ed25519 AAAA…" (packaging/make-spare-key.sh).
# Không có gì để in: một dòng Note ra stderr, và chỉ khoá cập nhật Viewer ký được bản cập nhật Tunnel. Khoá không đọc được thì dừng bản dựng.
set -euo pipefail
TEXT="${TUNNEL_SPARE_SIGNERS:-}"
if [ -z "$TEXT" ] && [ -f "$HOME/.ai-worker-keys/tunnel-spare-signers" ]; then
  TEXT="$(cat "$HOME/.ai-worker-keys/tunnel-spare-signers")"
fi
OUT=""
while IFS= read -r line; do
  line="${line%%#*}"
  set -- $line
  [ $# -eq 0 ] && continue
  [ "$1" = ai-worker-tunnel-spare ] && shift
  if [ "${1:-}" != ssh-ed25519 ] || ! [[ "${2:-}" =~ ^AAAAC3NzaC1lZDI1NTE5[A-Za-z0-9+/]{48}$ ]]; then
    echo "spare-signers.sh: not an ed25519 public key: ${line:0:60}" >&2
    exit 1
  fi
  OUT="${OUT:+$OUT;}$1 $2"
done < <(printf '%s\n' "$TEXT" | tr ';' '\n')
if [ -z "$OUT" ]; then
  echo "Note: no spare key (TUNNEL_SPARE_SIGNERS or ~/.ai-worker-keys/tunnel-spare-signers): only the Viewer update key signs Tunnel updates" >&2
fi
printf '%s' "$OUT"
