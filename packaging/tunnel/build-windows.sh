#!/usr/bin/env bash
# Tunnel for staff computers on Windows: aiw-tunnel.exe for amd64 and aiw-tunnel-arm64.exe for ARM, with the wintun.dll of each chip
# that packaging/tunnel/wintun-lock.json pins (wintun.dll, wintun-arm64.dll), all into one folder that packaging/windows-msi/build-msi.ps1
# -Tunnel takes; install-tunnel.ps1 picks the pair of the computer's chip.
# Tunnel cho máy nhân viên Windows: aiw-tunnel.exe cho amd64 và aiw-tunnel-arm64.exe cho ARM, kèm wintun.dll của từng chip mà
# packaging/tunnel/wintun-lock.json ghim (wintun.dll, wintun-arm64.dll), tất cả vào một thư mục mà packaging/windows-msi/build-msi.ps1
# -Tunnel nhận; install-tunnel.ps1 chọn cặp đúng chip của máy.
#   bash packaging/tunnel/build-windows.sh <output folder>
# The zip from wintun.net and the dll inside are each checked by SHA-256; any difference and nothing is left in the folder.
# wintun.dll is not ours: its license (Prebuilt Binaries License) lets it go out unmodified next to a program that uses it only through
# wintun.h, which the Go binding does; the license goes along as wintun-LICENSE.txt.
# Zip của wintun.net và dll bên trong đều kiểm SHA-256; khác một chút là không để lại gì trong thư mục.
# wintun.dll không phải của mình: giấy phép của nó (Prebuilt Binaries License) cho phát lại nguyên bản cạnh chương trình chỉ dùng nó qua
# wintun.h, đúng như thư viện Go; giấy phép đi kèm thành wintun-LICENSE.txt.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${1:?usage: build-windows.sh <output folder>}"
PY="$(command -v python3 || command -v python)"
VERSION="$(tr -d '[:space:]' < "$HERE/VERSION")"
{ read -r URL; read -r ZIPSHA; read -r DLLSHA; read -r ARMSHA; } <<<"$("$PY" - "$HERE/wintun-lock.json" <<'PYEOF' | tr -d '\r'
import json, re, sys
lock = json.load(open(sys.argv[1], encoding="utf-8"))
url, zsha, dsha, asha = lock["url"], lock["sha256"], lock["dll"]["amd64"], lock["dll"]["arm64"]
if not re.fullmatch(r"https://www\.wintun\.net/builds/wintun-[0-9.]+\.zip", url): sys.exit("odd url in wintun-lock.json")
if not all(re.fullmatch(r"[0-9a-f]{64}", h) for h in (zsha, dsha, asha)): sys.exit("wintun-lock.json needs 64-character sha256 values")
print(url); print(zsha); print(dsha); print(asha)
PYEOF
)"
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT"
rm -f "$OUT/aiw-tunnel.exe" "$OUT/aiw-tunnel-arm64.exe" "$OUT/wintun.dll" "$OUT/wintun-arm64.dll" "$OUT/wintun-LICENSE.txt" "$OUT/LICENSES.txt"
curl -fsSL --retry 3 -o "$WORK/wintun.zip" "$URL"
[ "$(sha "$WORK/wintun.zip")" = "$ZIPSHA" ] || { echo "wintun zip: sha256 differs from wintun-lock.json. Not used." >&2; exit 1; }
# read only the three names we need; the zip is never unpacked as a whole
# chỉ đọc đúng ba tên cần; không bao giờ giải nén cả zip
"$PY" - "$WORK/wintun.zip" "$WORK" <<'PYEOF'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
for name, dest in (("wintun/bin/amd64/wintun.dll", "wintun.dll"), ("wintun/bin/arm64/wintun.dll", "wintun-arm64.dll"),
                   ("wintun/LICENSE.txt", "wintun-LICENSE.txt")):
    open(sys.argv[2] + "/" + dest, "wb").write(z.read(name))
PYEOF
[ "$(sha "$WORK/wintun.dll")" = "$DLLSHA" ] || { echo "wintun.dll: sha256 differs from wintun-lock.json. Not used." >&2; exit 1; }
[ "$(sha "$WORK/wintun-arm64.dll")" = "$ARMSHA" ] || { echo "wintun.dll (arm64): sha256 differs from wintun-lock.json. Not used." >&2; exit 1; }
# the keys of AI Worker Viewer updates, compiled in (viewerupdate.go); none: this Tunnel never updates the Viewer
# khoá của bản cập nhật AI Worker Viewer, biên dịch vào (viewerupdate.go); không có: Tunnel này không bao giờ cập nhật Viewer
SIGNERS="$(bash "$HERE/viewer-signers.sh")"
# and the spare key that may also sign Tunnel updates (tunnelupdate.go); none: only the Viewer update key can
# và khoá dự phòng cũng được ký bản cập nhật Tunnel (tunnelupdate.go); không có: chỉ khoá cập nhật Viewer ký được
SPARE="$(bash "$HERE/spare-signers.sh")"
for arch in amd64 arm64; do
  name=aiw-tunnel.exe
  [ "$arch" = arm64 ] && name=aiw-tunnel-arm64.exe
  (cd "$HERE" && GOOS=windows GOARCH=$arch CGO_ENABLED=0 go build -trimpath \
    -ldflags="-s -X main.version=$VERSION -X 'main.viewerSigners=$SIGNERS' -X 'main.spareSigners=$SPARE'" -o "$WORK/$name" .)
done
cp "$WORK/aiw-tunnel.exe" "$WORK/aiw-tunnel-arm64.exe" "$WORK/wintun.dll" "$WORK/wintun-arm64.dll" "$WORK/wintun-LICENSE.txt" "$OUT/"
cp "$HERE/LICENSES.txt" "$OUT/LICENSES.txt"
echo "Tunnel $VERSION for Windows: $OUT"
