#!/bin/sh
# Builds the Tunnel program for the board server, so the server needs no Go: sh packaging/build-tunnel-server.sh (needs Go 1.24 or later here).
# The programs land in server/tunnel-bin/ with their SHA256SUMS and BUILD, so the rsync of server/ carries them, and tunnel-server.sh
# (run by install.sh) puts the one for the server's processor in /usr/local/lib/ai-worker/aiw-tunnel.
# Dựng chương trình Tunnel cho máy chủ bảng, để máy chủ không cần Go: sh packaging/build-tunnel-server.sh (cần Go 1.24 trở lên ở máy này).
# Các file chạy nằm trong server/tunnel-bin/ cùng SHA256SUMS và BUILD, nên lần rsync server/ mang chúng theo, và tunnel-server.sh
# (install.sh chạy) đặt bản hợp với bộ xử lý của máy chủ vào /usr/local/lib/ai-worker/aiw-tunnel.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$ROOT/packaging/lang.sh" ] || { echo "packaging/lang.sh is missing. / Thiếu packaging/lang.sh." >&2; exit 1; } # i18n-allow
. "$ROOT/packaging/lang.sh"
if ! command -v go >/dev/null 2>&1; then
  say "Go 1.24 or later is needed on this computer: https://go.dev/dl/" "Máy này cần Go 1.24 trở lên: https://go.dev/dl/" >&2
  exit 1
fi
OUT="${OUT_DIR:-$ROOT/server/tunnel-bin}"
VERSION=$(tr -d '[:space:]' < "$ROOT/packaging/tunnel/VERSION")
mkdir -p "$OUT"
rm -f "$OUT"/aiw-tunnel-linux-* "$OUT/SHA256SUMS" "$OUT/BUILD"
# the same program as the computers' Linux tunnel; the server runs it as `aiw-tunnel server`
# cùng chương trình với đường hầm Linux của các máy khách; máy chủ chạy nó bằng `aiw-tunnel server`
for arch in amd64 arm64; do
  (cd "$ROOT/packaging/tunnel" && CGO_ENABLED=0 GOOS=linux GOARCH=$arch go build -trimpath -buildvcs=false -ldflags="-s -w -X main.version=$VERSION" -o "$OUT/aiw-tunnel-linux-$arch" .)
done
COMMIT=$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)
printf 'version=%s\ncommit=%s\ngo=%s\n' "$VERSION" "$COMMIT" "$(go env GOVERSION)" > "$OUT/BUILD"
(cd "$OUT" && { if command -v sha256sum >/dev/null 2>&1; then sha256sum aiw-tunnel-linux-*; else shasum -a 256 aiw-tunnel-linux-*; fi; } > SHA256SUMS)
echo "$OUT"
