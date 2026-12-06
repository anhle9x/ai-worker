#!/bin/sh
# Runs as root after AI Worker Viewer is copied to /Applications (packaging/viewer/build-mac-pkg.sh puts it in the package as "postinstall").
# Chạy dưới quyền root sau khi AI Worker Viewer được chép vào /Applications (packaging/viewer/build-mac-pkg.sh đặt nó vào gói với tên "postinstall").
# It writes the role file where only an administrator can write, then:
# Nó ghi file vai trò vào chỗ chỉ quản trị máy ghi được, rồi:
#   staff  starts the Viewer's background service, so an admin of the team can help on this Mac once the person accepts;
#          nhân viên: bật dịch vụ nền của Viewer, để quản trị của nhóm hỗ trợ được trên máy này khi người dùng chấp nhận;
#   admin  removes any such service (an admin's copy only controls other computers) and tells the AI tools on this Mac about its MCP server.
#          quản trị: gỡ dịch vụ đó nếu có (bản của quản trị chỉ điều khiển máy khác) và báo cho các công cụ AI trên máy về máy chủ MCP của nó.
# The Viewer is part of AI Worker: it is hidden in the Applications folder and opened from AI Worker. Never fails the install.
# Viewer là một phần của AI Worker: nó được ẩn trong thư mục Applications và mở từ AI Worker. Không bao giờ làm hỏng việc cài.
HERE=$(cd "$(dirname "$0")" && pwd)
APP="/Applications/AIWorkerViewer.app"
DIR="/Library/Application Support/AIWorkerViewer"
DAEMON="io.github.anhle9x.AIWorkerViewer_service"
AGENT="io.github.anhle9x.AIWorkerViewer_server"
[ -d "$APP" ] && [ -f "$HERE/role.json" ] || exit 0

mkdir -p "$DIR" && chown root:wheel "$DIR" && chmod 755 "$DIR"
install -m 644 -o root -g wheel "$HERE/role.json" "$DIR/ai-worker-viewer.json"
chown -R root:wheel "$APP" 2>/dev/null
xattr -dr com.apple.quarantine "$APP" 2>/dev/null
chflags hidden "$APP" 2>/dev/null
# so links like aiworkerviewer://... open this copy
# để các link dạng aiworkerviewer://... mở đúng bản này
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" 2>/dev/null

ROLE=$(sed -n 's/.*"role"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\1/p' "$HERE/role.json" | head -1)
USER_NAME=$(stat -f %Su /dev/console 2>/dev/null)
case "$USER_NAME" in ""|root|loginwindow) USER_NAME="" ;; esac
USER_ID=""
[ -n "$USER_NAME" ] && USER_ID=$(id -u "$USER_NAME" 2>/dev/null)

stop_service() {
  launchctl bootout "system/$DAEMON" 2>/dev/null
  [ -n "$USER_ID" ] && launchctl bootout "gui/$USER_ID/$AGENT" 2>/dev/null
  pkill -f "$APP/Contents/MacOS/" 2>/dev/null
}

if [ "$ROLE" = admin ]; then
  stop_service
  rm -f "/Library/LaunchDaemons/$DAEMON.plist" "/Library/LaunchAgents/$AGENT.plist"
  if [ -n "$USER_NAME" ] && [ -f "$HERE/register-mcp.sh" ]; then
    sudo -H -u "$USER_NAME" /bin/sh "$HERE/register-mcp.sh" "$APP/Contents/MacOS/AIWorkerViewer" 2>&1 | sed 's/^/[viewer mcp] /'
  fi
else
  stop_service
  # the Viewer writes its own two service files (the same ones its "install service" button would)
  # Viewer tự ghi hai file dịch vụ của nó (đúng hai file mà nút "cài dịch vụ" của nó sẽ ghi)
  if "$APP/Contents/MacOS/service" --write-plists; then
    launchctl bootstrap system "/Library/LaunchDaemons/$DAEMON.plist" 2>/dev/null || launchctl load -w "/Library/LaunchDaemons/$DAEMON.plist" 2>/dev/null
    [ -n "$USER_ID" ] && launchctl bootstrap "gui/$USER_ID" "/Library/LaunchAgents/$AGENT.plist" 2>/dev/null
  fi
fi
exit 0
