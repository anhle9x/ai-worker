#!/bin/sh
# Remove AI Worker Viewer from this Mac: its service, the app and its role file. Run as root (the AI Worker uninstall does).
# Gỡ AI Worker Viewer khỏi máy Mac này: dịch vụ, app và file vai trò. Chạy dưới quyền root (bước gỡ AI Worker gọi).
# The lines the AI tools hold for its MCP server stay: each tool shows the server as not found, and its own settings remove it.
# Các dòng mà công cụ AI giữ cho máy chủ MCP của nó thì để lại: công cụ báo không tìm thấy máy chủ, và gỡ trong thiết lập của chính nó.
APP="/Applications/AIWorkerViewer.app"
DAEMON="io.github.anhle9x.AIWorkerViewer_service"
AGENT="io.github.anhle9x.AIWorkerViewer_server"
USER_NAME=$(stat -f %Su /dev/console 2>/dev/null)
case "$USER_NAME" in ""|root|loginwindow) ;; *) launchctl bootout "gui/$(id -u "$USER_NAME")/$AGENT" 2>/dev/null ;; esac
launchctl bootout "system/$DAEMON" 2>/dev/null
pkill -f "$APP/Contents/MacOS/" 2>/dev/null
rm -f "/Library/LaunchDaemons/$DAEMON.plist" "/Library/LaunchAgents/$AGENT.plist"
rm -rf "$APP" "/Library/Application Support/AIWorkerViewer"
pkgutil --forget com.ai-worker.viewer >/dev/null 2>&1
exit 0
