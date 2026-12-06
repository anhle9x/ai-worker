#!/bin/sh
# Tell the AI tools on an admin's computer about AI Worker Viewer's MCP server, so each of them can look at the remote sessions the
# admin has open and turned the assistant on for. Runs as the person, never as root. A tool that is not installed is skipped;
# a server of this name already there is kept as it is. Nothing here sends anything anywhere: it only writes local settings.
# Báo cho các công cụ AI trên máy quản trị về máy chủ MCP của AI Worker Viewer, để mỗi công cụ xem được các phiên điều khiển mà
# quản trị đang mở và đã bật trợ lý. Chạy bằng tài khoản người dùng, không bao giờ bằng root. Công cụ chưa cài thì bỏ qua;
# máy chủ cùng tên đã có thì giữ nguyên. Không gửi gì đi đâu: chỉ ghi thiết lập trên máy.
#   register-mcp.sh <path of the Viewer program>
# Claude Code, Claude Desktop, Codex, Cursor, Gemini CLI, Antigravity.
set -u
EXE="${1:?usage: register-mcp.sh <path of the Viewer program>}"
HERE=$(cd "$(dirname "$0")" && pwd)
NAME="ai-worker-viewer"
SERVER=$(printf '{"command":"%s","args":["--mcp"]}' "$(printf '%s' "$EXE" | sed 's/\\/\\\\/g; s/"/\\"/g')")
PATH="$HOME/.local/bin:$HOME/.local/node/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

merge() { # merge <file>: add the server to a JSON file with "mcpServers"
  mkdir -p "$(dirname "$1")"
  if [ "$(uname)" = Darwin ]; then
    /usr/bin/osascript -l JavaScript "$HERE/merge-mcp.js" "$1" "$NAME" "$SERVER"
  elif command -v node >/dev/null 2>&1; then
    node "$HERE/merge-mcp.js" "$1" "$NAME" "$SERVER"
  else
    echo "skipped (needs node)"
  fi
}

# Claude Code: its own command keeps ~/.claude.json consistent
# Claude Code: dùng chính lệnh của nó để ~/.claude.json không bị lệch
if command -v claude >/dev/null 2>&1; then
  if claude mcp get "$NAME" >/dev/null 2>&1; then echo "Claude Code: kept"
  else claude mcp add -s user "$NAME" -- "$EXE" --mcp >/dev/null 2>&1 && echo "Claude Code: added" || echo "Claude Code: could not add"; fi
fi
# Claude Desktop
if [ "$(uname)" = Darwin ]; then DESKTOP="$HOME/Library/Application Support/Claude"; else DESKTOP="$HOME/.config/Claude"; fi
[ -d "$DESKTOP" ] && echo "Claude Desktop: $(merge "$DESKTOP/claude_desktop_config.json" 2>&1)"
# Codex
if command -v codex >/dev/null 2>&1; then
  if codex mcp get "$NAME" >/dev/null 2>&1; then echo "Codex: kept"
  else codex mcp add "$NAME" -- "$EXE" --mcp >/dev/null 2>&1 && echo "Codex: added" || echo "Codex: could not add"; fi
fi
# Cursor, Gemini CLI, Antigravity: a JSON file with "mcpServers"
# Cursor, Gemini CLI, Antigravity: một file JSON có "mcpServers"
[ -d "$HOME/.cursor" ] && echo "Cursor: $(merge "$HOME/.cursor/mcp.json" 2>&1)"
[ -d "$HOME/.gemini" ] && echo "Gemini CLI: $(merge "$HOME/.gemini/settings.json" 2>&1)"
[ -d "$HOME/.gemini/antigravity" ] && echo "Antigravity: $(merge "$HOME/.gemini/antigravity/mcp_config.json" 2>&1)"
exit 0
