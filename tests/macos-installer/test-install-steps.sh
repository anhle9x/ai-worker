#!/bin/bash
# Tests packaging/macos-installer/install-steps.sh, the steps behind "Install AI Worker.app", with a fake claude command and a throwaway HOME.
# Kiểm packaging/macos-installer/install-steps.sh, các bước phía sau "Install AI Worker.app", bằng lệnh claude giả và một HOME dùng xong bỏ.
# Usage: bash tests/macos-installer/test-install-steps.sh (runs on macOS and Linux; installs nothing outside the temporary folder)
# Cách dùng: bash tests/macos-installer/test-install-steps.sh (chạy trên macOS và Linux; không cài gì ra ngoài thư mục tạm)
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
PASS=0
FAIL=0
check() {
  if eval "$2"; then PASS=$((PASS + 1)); echo "ok   $1"; else FAIL=$((FAIL + 1)); echo "FAIL $1"; fi
}

# a setup/ folder like the one packaging/build.sh makes, with only what install-steps.sh needs
# một thư mục setup/ giống thư mục packaging/build.sh tạo, chỉ có những gì install-steps.sh cần
SETUP="$WORK/setup"
mkdir -p "$SETUP/.claude-plugin" "$SETUP/ai-worker/web"
echo '{"name": "ai-worker"}' > "$SETUP/.claude-plugin/marketplace.json"
echo '<html></html>' > "$SETUP/ai-worker/web/index.html"
cp "$ROOT/packaging/lang.sh" "$ROOT/packaging/check-network.sh" "$ROOT/packaging/macos-installer/install-steps.sh" "$SETUP/"
echo "Company package" > "$SETUP/ASK-NAME"

# a new HOME with a fake claude command: it answers auth status, logs plugin commands, and fails the install when FAKE_FAIL is set
# một HOME mới có lệnh claude giả: trả lời auth status, ghi lại lệnh plugin, và cài hỏng khi có FAKE_FAIL
new_home() {
  H=$(mktemp -d "$WORK/home.XXXX")
  mkdir -p "$H/.local/bin"
  cat > "$H/.local/bin/claude" <<'EOF'
#!/bin/bash
echo "$*" >> "$HOME/claude-calls.log"
case "$1 $2" in
  "auth status") echo '{"loggedIn": true, "email": "Staff@Example.com"}' ;;
  "plugin install") [ -z "${FAKE_FAIL:-}" ] ;;
esac
EOF
  chmod +x "$H/.local/bin/claude"
}
steps() { HOME="$H" AI_WORKER_LANG="${AI_WORKER_LANG:-en}" AI_WORKER_SKIP_HELPERS=1 bash "$SETUP/install-steps.sh" "$@" 2>&1; }

new_home
OUT=$(steps probe)
check "probe finds the claude command" '[[ "$OUT" == *"claude=$H/.local/bin/claude"* ]]'
check "probe reads the signed-in account, lower case" '[[ "$OUT" == *"account=staff@example.com"* ]]'
check "probe sees a company package" '[[ "$OUT" == *"askname=1"* ]]'

OUT=$(AI_WORKER_NAME='Nguyen "Test"' AI_WORKER_ACCOUNT=other@example.com steps install)
check "install ends ok" '[[ "$OUT" == *"@@done ok"* ]]'
check "install lists its steps" '[[ "$OUT" == *"@@steps name copy network register"* ]]'
check "the name is saved without quotes, with the signed-in account and the language" \
  'grep -q "\"name\": \"Nguyen Test\", \"account\": \"staff@example.com\", \"language\": \"en\"" "$H/.local/share/ai-worker/user.json"'
check "the plugin is copied" '[ -f "$H/claude-plugins-ai-worker/ai-worker/web/index.html" ] && [ -f "$H/claude-plugins-ai-worker/.claude-plugin/marketplace.json" ]'
check "the plugin is registered and installed" 'grep -q "plugin marketplace add $H/claude-plugins-ai-worker" "$H/claude-calls.log" && grep -q "plugin install ai-worker@ai-worker" "$H/claude-calls.log"'

OUT=$(AI_WORKER_LANG=vi steps install)
check "a second install keeps the name and changes only the language" 'grep -q "\"name\": \"Nguyen Test\", \"account\": \"staff@example.com\", \"language\": \"vi\"" "$H/.local/share/ai-worker/user.json"'

new_home
OUT=$(steps install)
check "no name in a company package fails" '[[ "$OUT" == *"@@done fail"* ]] && [ ! -d "$H/claude-plugins-ai-worker" ]'

new_home
OUT=$(FAKE_FAIL=1 AI_WORKER_NAME=Someone steps install)
check "a failed plugin install fails" '[[ "$OUT" == *"@@done fail"* ]]'

# without any claude command (only the Claude app): two commands to paste, the same as INSTALL-Mac.command
# không có lệnh claude nào (chỉ có app Claude): hai lệnh để dán, giống INSTALL-Mac.command
new_home
rm "$H/.local/bin/claude"
OUT=$(PATH=/usr/bin:/bin AI_WORKER_NAME=Someone AI_WORKER_ACCOUNT=someone@example.com steps install)
check "no claude command ends with commands to paste" '[[ "$OUT" == *"@@done manual"* ]]'
check "the first command adds the marketplace" '[[ "$OUT" == *"@@manual /plugin marketplace add $H/claude-plugins-ai-worker"* ]]'
check "the second command installs the plugin" '[[ "$OUT" == *"@@manual /plugin install ai-worker@ai-worker"* ]]'
check "the typed email is kept when not signed in" 'grep -q "\"account\": \"someone@example.com\"" "$H/.local/share/ai-worker/user.json"'

new_home
rm "$H/.local/bin/claude"
OUT=$(PATH=/usr/bin:/bin AI_WORKER_NAME=Someone AI_WORKER_ACCOUNT=not-an-email steps install)
check "a typed email of the wrong shape is dropped" 'grep -q "\"account\": \"\"" "$H/.local/share/ai-worker/user.json"'

# The location app: installed only when company.json has "locate": true and the package carries the app
# App định vị: chỉ cài khi company.json có "locate": true và gói có mang app
new_home
OUT=$(AI_WORKER_NAME=Someone steps probe; AI_WORKER_NAME=Someone steps install)
check "no locate step without the app and the switch" '[[ "$OUT" != *"locate"* ]] && [ ! -d "$H/Library/Application Support/AI Worker" ]'
mkdir -p "$SETUP/locate/AI Worker.app/Contents/MacOS"
echo "signed binary stand-in" > "$SETUP/locate/AI Worker.app/Contents/MacOS/locate"
OUT=$(AI_WORKER_NAME=Someone steps install)
check "the app alone, with the switch off, is not installed" '[[ "$OUT" != *"@@locate"* ]]'
echo '{"sharing": {"webhook": "https://board.example.com", "locate": true}}' > "$SETUP/ai-worker/web/company.json"
new_home
OUT=$(steps probe)
check "probe tells the window to show the location screen" '[[ "$OUT" == *"locate=1"* ]]'
OUT=$(AI_WORKER_NAME=Someone steps install)
DEST="$H/Library/Application Support/AI Worker/AI Worker.app"
check "the locate step runs last, before done" '[[ "$OUT" == *"@@steps name copy network register locate"* ]] && [[ "$OUT" == *"@@locate $DEST"* ]] && [[ "$OUT" == *"@@done ok"* ]]'
check "the app is copied unchanged" 'cmp -s "$SETUP/locate/AI Worker.app/Contents/MacOS/locate" "$DEST/Contents/MacOS/locate"'
rm -rf "$SETUP/locate" "$SETUP/ai-worker/web/company.json"

echo "$PASS of $((PASS + FAIL)) passed"
[ "$FAIL" = 0 ]
