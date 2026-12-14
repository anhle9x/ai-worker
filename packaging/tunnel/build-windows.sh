#!/usr/bin/env bash
# Tunnel for staff computers on Windows: aiw-tunnel.exe for amd64, and the wintun.dll packaging/tunnel/wintun-lock.json pins, both into
# one folder that packaging/windows-msi/build-msi.ps1 -Tunnel takes.
# Tunnel cho máy nhân viên Windows: aiw-tunnel.exe cho amd64, và wintun.dll mà packaging/tunnel/wintun-lock.json ghim, cả hai vào một
# thư mục mà packaging/windows-msi/build-msi.ps1 -Tunnel nhận.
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
{ read -r URL; read -r ZIPSHA; read -r DLLSHA; } <<<"$("$PY" - "$HERE/wintun-lock.json" <<'PYEOF' | tr -d '\r'
import json, re, sys
lock = json.load(open(sys.argv[1], encoding="utf-8"))
url, zsha, dsha = lock["url"], lock["sha256"], lock["dll"]["amd64"]
if not re.fullmatch(r"https://www\.wintun\.net/builds/wintun-[0-9.]+\.zip", url): sys.exit("odd url in wintun-lock.json")
if not all(re.fullmatch(r"[0-9a-f]{64}", h) for h in (zsha, dsha)): sys.exit("wintun-lock.json needs 64-character sha256 values")
print(url); print(zsha); print(dsha)
PYEOF
)"
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT"
rm -f "$OUT/aiw-tunnel.exe" "$OUT/wintun.dll" "$OUT/wintun-LICENSE.txt" "$OUT/LICENSES.txt"
curl -fsSL --retry 3 -o "$WORK/wintun.zip" "$URL"
[ "$(sha "$WORK/wintun.zip")" = "$ZIPSHA" ] || { echo "wintun zip: sha256 differs from wintun-lock.json. Not used." >&2; exit 1; }
# read only the two names we need; the zip is never unpacked as a whole
# chỉ đọc đúng hai tên cần; không bao giờ giải nén cả zip
"$PY" - "$WORK/wintun.zip" "$WORK" <<'PYEOF'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
for name, dest in (("wintun/bin/amd64/wintun.dll", "wintun.dll"), ("wintun/LICENSE.txt", "wintun-LICENSE.txt")):
    open(sys.argv[2] + "/" + dest, "wb").write(z.read(name))
PYEOF
[ "$(sha "$WORK/wintun.dll")" = "$DLLSHA" ] || { echo "wintun.dll: sha256 differs from wintun-lock.json. Not used." >&2; exit 1; }
# the keys of AI Worker Viewer updates, compiled in (viewerupdate.go); none: this Tunnel never updates the Viewer
# khoá của bản cập nhật AI Worker Viewer, biên dịch vào (viewerupdate.go); không có: Tunnel này không bao giờ cập nhật Viewer
SIGNERS="$(bash "$HERE/viewer-signers.sh")"
(cd "$HERE" && GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags="-s -X main.version=$VERSION -X 'main.viewerSigners=$SIGNERS'" -o "$WORK/aiw-tunnel.exe" .)
cp "$WORK/aiw-tunnel.exe" "$WORK/wintun.dll" "$WORK/wintun-LICENSE.txt" "$OUT/"
cp "$HERE/LICENSES.txt" "$OUT/LICENSES.txt"
echo "Tunnel $VERSION for Windows: $OUT"
