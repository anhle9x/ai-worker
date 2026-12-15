#!/bin/bash
# The new Ubuntu setup window (the Tauri shell with the pages of setup/ui) on a screen with nobody at it: INSTALL-Linux.sh --window opens
# it, AIW_SETUP_AUTO=1 clicks through, and the log says what it saw. Needs Xvfb and WebKitGTK 4.1 (CI installs them).
# Usage: test-setup-shell.sh <package folder> <shell for this computer's chip>
# Cửa sổ cài Ubuntu mới (vỏ Tauri với các trang trong setup/ui) trên một màn hình không ai ngồi: INSTALL-Linux.sh --window mở nó,
# AIW_SETUP_AUTO=1 tự bấm qua, và nhật ký ghi những gì nó thấy. Cần Xvfb và WebKitGTK 4.1 (CI cài chúng).
# Cách dùng: test-setup-shell.sh <thư mục gói> <vỏ cho loại chip của máy này>
set -u
ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT
cp -R "$1" "$ROOT/package"
case "$(uname -m)" in aarch64 | arm64) CHIP=arm64 ;; *) CHIP=amd64 ;; esac
cp "$2" "$ROOT/package/setup/ai-worker-setup-linux-$CHIP"
chmod +x "$ROOT/package/setup/ai-worker-setup-linux-$CHIP"
errors=0

# Fake claude command: signed in, every command logged to $HOME/commands.log
# Lệnh claude giả: đã đăng nhập, mọi lệnh ghi vào $HOME/commands.log
mkdir -p "$ROOT/fake"
cat > "$ROOT/fake/claude" <<'FAKE'
#!/bin/bash
echo "$*" >> "$HOME/commands.log"
[ "$1 $2" = "auth status" ] && echo '{"loggedIn": true, "email": "lan@example.com"}'
exit 0
FAKE
chmod +x "$ROOT/fake/claude"

HOME_DIR="$ROOT/home"
mkdir -p "$HOME_DIR"
LOG="$ROOT/shell.txt"
# --window, as the menu entry runs it, so with no Terminal; at most three minutes
# --window, như mục menu chạy, nên không có Terminal; tối đa ba phút
OUT=$(env -i HOME="$HOME_DIR" PATH="$ROOT/fake:/usr/bin:/bin" AI_WORKER_LANG=vi AI_WORKER_SKIP_HELPERS=1 AI_WORKER_DEVTOOLS=n \
  AIW_SETUP_AUTO=1 AIW_SETUP_LOG="$LOG" timeout 180 xvfb-run -a bash "$ROOT/package/INSTALL-Linux.sh" --window </dev/null 2>&1)
RESULT=$?
SEEN="$(cat "$LOG" 2>/dev/null)"
USER_JSON="$HOME_DIR/.local/share/ai-worker/user.json"

check() {
  if eval "$2"; then
    echo "  PASS  $1"
  else
    echo "  FAIL  $1"
    errors=$((errors + 1))
  fi
}

echo '== S1 the new window, signed in, Vietnamese: it clicks through and installs'
check 'exit 0' '[ "$RESULT" = 0 ]'
check 'goes through its pages, in Vietnamese' 'echo "$SEEN" | grep -q "page=welcome button=Bắt đầu" && echo "$SEEN" | grep -q "page=lead " && echo "$SEEN" | grep -q "page=install " && echo "$SEEN" | grep -q "^done"' # i18n-allow
# the step ids of install-steps.sh (Mac and Ubuntu): copy is the plugin, lead the AI Lead
# tên bước của install-steps.sh (Mac và Ubuntu): copy là plugin, lead là AI Lead
check 'the install ends well, the plugin and Lead steps done' 'echo "$SEEN" | grep -q "outcome=ok" && echo "$SEEN" | grep -q "copy:done" && echo "$SEEN" | grep -q "lead:done"'
check 'saves vi and the Lead' 'grep -q "\"language\": *\"vi\"" "$USER_JSON" && grep -q "\"lead\": *\"claude\"" "$USER_JSON"'
check 'calls plugin install' 'grep -q "plugin install ai-worker@ai-worker" "$HOME_DIR/commands.log"'
check 'copies the plugin' '[ -d "$HOME_DIR/claude-plugins-ai-worker/ai-worker/hooks" ]'

if [ "$errors" != 0 ]; then
  echo "---- installer output (exit $RESULT) ----"; echo "$OUT"
  echo "---- what the window saw ----"; echo "$SEEN"
  echo "$errors checks FAILED"; exit 1
fi
echo 'All passed.'
