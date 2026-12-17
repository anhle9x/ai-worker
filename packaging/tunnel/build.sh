#!/bin/bash
# Builds aiw-tunnel for Apple silicon and Intel Macs into dist/aiw-tunnel.
# Biên dịch aiw-tunnel cho Mac chip Apple lẫn Intel vào dist/aiw-tunnel.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE"
VERSION="${1:-$(tr -d '[:space:]' < VERSION)}"
# the keys of AI Worker Viewer updates, compiled in (viewerupdate.go); none: this Tunnel never updates the Viewer
# khoá của bản cập nhật AI Worker Viewer, biên dịch vào (viewerupdate.go); không có: Tunnel này không bao giờ cập nhật Viewer
SIGNERS="$(bash "$HERE/viewer-signers.sh")"
# and the spare key that may also sign Tunnel updates (tunnelupdate.go); none: only the Viewer update key can
# và khoá dự phòng cũng được ký bản cập nhật Tunnel (tunnelupdate.go); không có: chỉ khoá cập nhật Viewer ký được
SPARE="$(bash "$HERE/spare-signers.sh")"
mkdir -p dist
for arch in arm64 amd64; do
  GOOS=darwin GOARCH=$arch CGO_ENABLED=0 go build -trimpath -ldflags="-s -X main.version=$VERSION -X 'main.viewerSigners=$SIGNERS' -X 'main.spareSigners=$SPARE'" -o "dist/aiw-tunnel-$arch" .
done
# Ubuntu: one program per architecture, packed by build-deb.py / Ubuntu: mỗi kiến trúc một chương trình, build-deb.py đóng gói
for arch in amd64 arm64; do
  GOOS=linux GOARCH=$arch CGO_ENABLED=0 go build -trimpath -ldflags="-s -X main.version=$VERSION -X 'main.viewerSigners=$SIGNERS' -X 'main.spareSigners=$SPARE'" -o "dist/aiw-tunnel-linux-$arch" .
done
lipo -create dist/aiw-tunnel-arm64 dist/aiw-tunnel-amd64 -output dist/aiw-tunnel
rm dist/aiw-tunnel-arm64 dist/aiw-tunnel-amd64
codesign --force --sign - dist/aiw-tunnel
echo "Done: $HERE/dist/aiw-tunnel"
