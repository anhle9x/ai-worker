#!/bin/bash
# Removes the background service and its route: sudo bash "/Library/Application Support/AI Worker Tunnel/uninstall.sh". Add --purge to shred the config with the private key too.
# Gỡ dịch vụ nền và route của nó: sudo bash "/Library/Application Support/AI Worker Tunnel/uninstall.sh". Thêm --purge để huỷ luôn file cấu hình có khoá riêng.
set -euo pipefail
DIR="/Library/Application Support/AI Worker Tunnel"
case "${AI_WORKER_LANG:-${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}}" in
  vi*) AI_WORKER_LANG=vi ;;
  *) AI_WORKER_LANG=en ;;
esac
say() { if [ "$AI_WORKER_LANG" = vi ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }
if [ "$(id -u)" != 0 ]; then
  say "Run it with: sudo bash $0 [--purge]" "Hãy chạy bằng: sudo bash $0 [--purge]"
  exit 1
fi
launchctl bootout system/com.ai-worker.tunnel 2>/dev/null || true   # the service removes its route and card as it stops
rm -f /Library/LaunchDaemons/com.ai-worker.tunnel.plist /var/run/ai-worker-tunnel.sock "$DIR/aiw-tunnel" "$DIR/state" "$DIR/uninstall.sh" "$DIR/com.ai-worker.tunnel.plist"
pkgutil --forget com.ai-worker.tunnel >/dev/null 2>&1 || true
if [ "${1:-}" = --purge ]; then
  [ -f "$DIR/tunnel.conf" ] && rm -P "$DIR/tunnel.conf"
  rmdir "$DIR" 2>/dev/null || true
  say "Removed, and the key shredded. Revoke the computer on the Admin page (or remove its peer on the server) too." "Đã gỡ và huỷ khoá. Nhớ thu hồi máy trên trang Quản trị (hoặc gỡ peer trên máy chủ)."
else
  say "The service is removed. The settings (with the private key) stay in $DIR/tunnel.conf, readable by root only." "Đã gỡ dịch vụ. Cấu hình (có khoá riêng) còn ở $DIR/tunnel.conf, chỉ root đọc được."
fi
