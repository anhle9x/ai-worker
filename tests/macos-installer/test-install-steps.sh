#!/bin/bash
# Tests packaging/install-steps.sh, the steps behind "Install AI Worker.app" and the Terminal installers, with fake claude and codex commands and a throwaway HOME.
# Kiểm packaging/install-steps.sh, các bước phía sau "Install AI Worker.app" và các bộ cài Terminal, bằng lệnh claude và codex giả và một HOME dùng xong bỏ.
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
mkdir -p "$SETUP/.claude-plugin" "$SETUP/ai-worker/web" "$SETUP/ai-worker/skills/qa-test" "$SETUP/ai-worker/skills/make-skill"
echo "---" > "$SETUP/ai-worker/skills/qa-test/SKILL.md"
echo "---" > "$SETUP/ai-worker/skills/make-skill/SKILL.md"
cp -R "$ROOT/connectors" "$SETUP/ai-worker/connectors"
echo '{"name": "ai-worker"}' > "$SETUP/.claude-plugin/marketplace.json"
echo '<html></html>' > "$SETUP/ai-worker/web/index.html"
cp "$ROOT/packaging/lang.sh" "$ROOT/packaging/check-network.sh" "$ROOT/packaging/install-steps.sh" "$SETUP/"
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
# PATH holds only the system folders (and what install-steps.sh adds under HOME), so the real claude or codex of this computer is never found
# PATH chỉ có các thư mục hệ thống (và những gì install-steps.sh thêm dưới HOME), để không bao giờ gặp claude hay codex thật của máy này
steps() { HOME="$H" PATH="${STEPS_PATH:-/usr/bin:/bin}" AI_WORKER_LANG="${AI_WORKER_LANG:-en}" AI_WORKER_SKIP_HELPERS=1 bash "$SETUP/install-steps.sh" "$@" 2>&1; }

new_home
OUT=$(steps probe)
check "probe finds the claude command" '[[ "$OUT" == *"claude=$H/.local/bin/claude"* ]]'
check "probe reads the signed-in account, lower case" '[[ "$OUT" == *"account=staff@example.com"* ]]'
check "probe sees a company package" '[[ "$OUT" == *"askname=1"* ]]'

OUT=$(AI_WORKER_NAME='Nguyen "Test"' AI_WORKER_ACCOUNT=other@example.com steps install)
check "install ends ok" '[[ "$OUT" == *"@@done ok"* ]]'
check "install lists its steps" '[[ "$OUT" == *"@@steps name copy network lead skills"* ]]'
check "the skills of Claude Code are counted" '[[ "$OUT" == *"@@skills 2"* ]]'
check "the name is saved without quotes, with the signed-in account, the language and the Lead" \
  'grep -q "\"name\": \"Nguyen Test\", \"account\": \"staff@example.com\", \"language\": \"en\", \"lead\": \"claude\"" "$H/.local/share/ai-worker/user.json"'
check "the plugin is copied" '[ -f "$H/claude-plugins-ai-worker/ai-worker/web/index.html" ] && [ -f "$H/claude-plugins-ai-worker/.claude-plugin/marketplace.json" ]'
check "the plugin is registered and installed" 'grep -q "plugin marketplace add $H/claude-plugins-ai-worker" "$H/claude-calls.log" && grep -q "plugin install ai-worker@ai-worker" "$H/claude-calls.log"'

OUT=$(AI_WORKER_LANG=vi steps install)
check "a second install keeps the name and changes only the language" 'grep -q "\"name\": \"Nguyen Test\", \"account\": \"staff@example.com\", \"language\": \"vi\", \"lead\": \"claude\"" "$H/.local/share/ai-worker/user.json"'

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
OUT=$(AI_WORKER_NAME=Someone AI_WORKER_ACCOUNT=someone@example.com steps install)
check "no claude command ends with commands to paste" '[[ "$OUT" == *"@@done manual"* ]]'
check "the first command adds the marketplace" '[[ "$OUT" == *"@@manual /plugin marketplace add $H/claude-plugins-ai-worker"* ]]'
check "the second command installs the plugin" '[[ "$OUT" == *"@@manual /plugin install ai-worker@ai-worker"* ]]'
check "the typed email is kept when not signed in" 'grep -q "\"account\": \"someone@example.com\"" "$H/.local/share/ai-worker/user.json"'

new_home
rm "$H/.local/bin/claude"
OUT=$(AI_WORKER_NAME=Someone AI_WORKER_ACCOUNT=not-an-email steps install)
check "a typed email of the wrong shape is dropped" 'grep -q "\"account\": \"\"" "$H/.local/share/ai-worker/user.json"'

# a fake codex command: it is signed in, and its auth.json holds the ChatGPT account the way Codex writes it
# lệnh codex giả: đã đăng nhập, và auth.json của nó giữ tài khoản ChatGPT đúng như Codex ghi
add_codex() {
  cat > "$H/.local/bin/codex" <<'EOF'
#!/bin/bash
echo "$*" >> "$HOME/codex-calls.log"
case "$1 $2" in "login status") exit 0 ;; esac
EOF
  chmod +x "$H/.local/bin/codex"
  mkdir -p "$H/.codex"
  payload=$(printf '{"email":"Lead@Example.com","name":"x"}' | base64 | tr -d '\n=' | tr '/+' '_-')
  printf '{"tokens": {"id_token": "e30.%s.sig"}}\n' "$payload" > "$H/.codex/auth.json"
}

# Codex as the Lead with no team board: the skills go to ~/.agents/skills, nothing is sent, the plugin still goes into Claude Code
# Codex làm Lead, không có bảng nhóm: skill vào ~/.agents/skills, không gửi gì, plugin vẫn vào Claude Code
new_home
add_codex
OUT=$(steps probe)
check "probe reads the Codex account from its token" '[[ "$OUT" == *"codexaccount=lead@example.com"* ]] && [[ "$OUT" == *"codexin=1"* ]]'
OUT=$(AI_WORKER_LEAD=codex AI_WORKER_NAME=Someone steps install)
check "Codex as the Lead ends ok" '[[ "$OUT" == *"@@done ok"* ]]'
check "the account comes from the Lead, Codex" 'grep -q "\"account\": \"lead@example.com\"" "$H/.local/share/ai-worker/user.json" && grep -q "\"lead\": \"codex\"" "$H/.local/share/ai-worker/user.json"'
check "the portable skills are copied for Codex" '[ -f "$H/.agents/skills/qa-test/SKILL.md" ] && [ ! -e "$H/.agents/skills/make-skill" ] && [[ "$OUT" == *"@@skills 1"* ]]'
check "no hooks without a board" '[ ! -f "$H/.codex/hooks.json" ]'
check "the plugin still goes into Claude Code" 'grep -q "plugin install ai-worker@ai-worker" "$H/claude-calls.log"'

# With a board: Codex is the Lead, Claude Code shows on the board too, without asking
# Có bảng nhóm: Codex làm Lead, Claude Code cũng hiện lên bảng, không hỏi
echo '{"sharing": {"enabled": true, "webhook": "http://127.0.0.1:9", "ingestKey": "test-key"}}' > "$SETUP/ai-worker/web/company.json"
new_home
add_codex
OUT=$(AI_WORKER_LEAD=codex AI_WORKER_NAME=Someone steps install)
check "with a board the steps include the board" '[[ "$OUT" == *"@@steps name copy network lead skills board"* ]]'
check "Codex gets the hooks" 'grep -q ai-worker-hook "$H/.codex/hooks.json"'
check "Claude Code is named as shown on the board" '[[ "$OUT" == *"@@board Claude Code"* ]]'
check "the Codex hooks need trusting: a note says so" '[[ "$OUT" == *"@@note Codex: open it, type /hooks"* ]]'

# Claude Code as the Lead with Codex on the computer: Codex shows on the board, without the skills
# Claude Code làm Lead, máy có Codex: Codex hiện lên bảng, không chép skill
new_home
add_codex
OUT=$(AI_WORKER_NAME=Someone steps install)
check "Codex on the computer is connected to the board" '[[ "$OUT" == *"@@board Codex"* ]] && grep -q ai-worker-hook "$H/.codex/hooks.json"'
check "no skills for a tool that is not the Lead" '[ ! -e "$H/.agents/skills" ]'
rm -f "$SETUP/ai-worker/web/company.json"

# The coding tools follow the Lead: codex mcp add for Codex, a merge into ~/.cursor/mcp.json for Cursor (Node is already here: nothing is downloaded)
# Công cụ lập trình theo Lead: codex mcp add cho Codex, gộp vào ~/.cursor/mcp.json cho Cursor (Node đã có: không tải gì)
if command -v npx >/dev/null 2>&1 && node -e 'process.exit(+process.versions.node.split(".")[0] >= 21 ? 0 : 1)' 2>/dev/null; then
  cp "$ROOT/packaging/install-deps.sh" "$ROOT/packaging/merge-mcp.js" "$SETUP/"
  NODE_PATH_DIR="$(dirname "$(command -v npx)")"
  new_home
  add_codex
  OUT=$(STEPS_PATH="$NODE_PATH_DIR:/usr/bin:/bin" AI_WORKER_LEAD=codex AI_WORKER_NAME=Someone steps install)
  check "the coding tools are the last steps" '[[ "$OUT" == *"lead skills node playwright chromedevtools"* ]]'
  check "the two MCP servers go to Codex, not Claude Code" 'grep -q "mcp add playwright" "$H/codex-calls.log" && grep -q "mcp add chrome-devtools" "$H/codex-calls.log" && ! grep -q "mcp add" "$H/claude-calls.log"'
  new_home
  OUT=$(STEPS_PATH="$NODE_PATH_DIR:/usr/bin:/bin" AI_WORKER_LEAD=cursor AI_WORKER_NAME=Someone steps install)
  check "for Cursor they are merged into ~/.cursor/mcp.json" 'grep -q "@playwright/mcp@" "$H/.cursor/mcp.json" && grep -q "chrome-devtools-mcp@" "$H/.cursor/mcp.json"'
  echo '{"devTools": false}' > "$SETUP/ai-worker/web/company.json"
  new_home
  OUT=$(AI_WORKER_NAME=Someone steps install)
  check "company.json can leave the coding tools out" '[[ "$OUT" != *"@@step node"* ]]'
  rm -f "$SETUP/install-deps.sh" "$SETUP/merge-mcp.js" "$SETUP/ai-worker/web/company.json"
else
  echo "skip the coding tools: Node 21 or newer is not on this computer"
fi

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
check "the locate step runs last, before done" '[[ "$OUT" == *"@@steps name copy network lead skills locate"* ]] && [[ "$OUT" == *"@@locate $DEST"* ]] && [[ "$OUT" == *"@@done ok"* ]]'
check "the app is copied unchanged" 'cmp -s "$SETUP/locate/AI Worker.app/Contents/MacOS/locate" "$DEST/Contents/MacOS/locate"'
rm -rf "$SETUP/locate" "$SETUP/ai-worker/web/company.json"

# The menu bar app in staff mode: only on a Mac and only when build.sh put it in setup/menubar/; open and pkill are stand-ins under HOME
# App thanh menu ở chế độ nhân viên: chỉ trên Mac và chỉ khi build.sh đã đặt nó vào setup/menubar/; open và pkill là bản giả dưới HOME
if [ "$(uname -s)" = Darwin ]; then
  fake_open() {
    printf '#!/bin/bash\necho "$*" >> "$HOME/open-calls.log"\n' > "$H/.local/bin/open"
    printf '#!/bin/bash\nexit 1\n' > "$H/.local/bin/pkill"
    chmod +x "$H/.local/bin/open" "$H/.local/bin/pkill"
  }
  new_home; fake_open
  OUT=$(AI_WORKER_NAME=Someone steps install)
  check "no menubar step without the app" '[[ "$OUT" != *"menubar"* ]] && [ ! -e "$H/Applications" ]'
  mkdir -p "$SETUP/menubar/Team Board.app/Contents/MacOS" "$SETUP/menubar/Team Board.app/Contents/Resources"
  echo "signed binary stand-in" > "$SETUP/menubar/Team Board.app/Contents/MacOS/MenuBar"
  echo '{"server": "https://board.example.com", "name": "Team Board"}' > "$SETUP/menubar/Team Board.app/Contents/Resources/config.json"
  new_home; fake_open
  OUT=$(AI_WORKER_NAME=Someone steps install)
  MB="$H/Library/Application Support/Team Board Menu Bar"
  check "the menubar step is listed and ends ok" '[[ "$OUT" == *"@@steps name copy network lead skills menubar"* ]] && [[ "$OUT" == *"@@step menubar"* ]] && [[ "$OUT" == *"@@done ok"* ]]'
  check "the app goes to ~/Applications unchanged" 'cmp -s "$SETUP/menubar/Team Board.app/Contents/MacOS/MenuBar" "$H/Applications/Team Board.app/Contents/MacOS/MenuBar"'
  check "the staff mark is written in the app's data folder" '[ -f "$MB/staff" ]'
  check "the app is opened" 'grep -q "$H/Applications/Team Board.app" "$H/open-calls.log"'
  new_home; fake_open
  MB="$H/Library/Application Support/Team Board Menu Bar"
  mkdir -p "$MB" && echo token > "$MB/session"
  OUT=$(AI_WORKER_NAME=Someone steps install)
  check "a Mac where a manager paired the app is left as it is" '[ ! -e "$MB/staff" ] && [ ! -e "$H/Applications/Team Board.app" ] && [[ "$OUT" == *"@@done ok"* ]]'
  rm -rf "$SETUP/menubar"

  # Remote support (AI Worker Viewer): only when build.sh put the part for this kind of Mac in setup/viewer/. The step that needs the
  # admin password is a stand-in here (AI_WORKER_VIEWER_INSTALL), so nothing is installed on this computer.
  # Hỗ trợ từ xa (AI Worker Viewer): chỉ khi build.sh đã đặt phần cho loại Mac này vào setup/viewer/. Bước cần mật khẩu quản trị
  # ở đây là bản thế chỗ (AI_WORKER_VIEWER_INSTALL), nên không cài gì lên máy này.
  new_home
  OUT=$(AI_WORKER_NAME=Someone steps install)
  check "no viewer step without the part" '[[ "$OUT" != *"viewer"* ]]'
  mkdir -p "$SETUP/viewer"
  echo "package stand-in" > "$SETUP/viewer/AI-Worker-Viewer-$(uname -m).pkg"
  printf '#!/bin/sh\necho "$1" >> "$HOME/viewer-calls.log"\nexit ${FAKE_VIEWER_EXIT:-0}\n' > "$WORK/fake-viewer-install"
  chmod +x "$WORK/fake-viewer-install"
  new_home
  OUT=$(AI_WORKER_NAME=Someone AI_WORKER_VIEWER_INSTALL="$WORK/fake-viewer-install" steps install)
  check "the viewer step is listed, after the plugin, and ends ok" '[[ "$OUT" == *"@@steps name copy network lead skills viewer"* ]] && [[ "$OUT" == *"@@step viewer"* ]] && [[ "$OUT" == *"@@done ok"* ]]'
  check "it installs the part for this kind of Mac, by its full path" 'grep -qx "$SETUP/viewer/AI-Worker-Viewer-$(uname -m).pkg" "$H/viewer-calls.log"'
  check "it says what macOS will ask at the first connection" '[[ "$OUT" == *"@@note "*"Screen Recording"* ]]'
  new_home
  OUT=$(AI_WORKER_NAME=Someone AI_WORKER_VIEWER_INSTALL="$WORK/fake-viewer-install" FAKE_VIEWER_EXIT=1 steps install)
  check "no password given: the step is skipped and the install still ends ok" '[[ "$OUT" == *"Remote support was skipped"* ]] && [[ "$OUT" == *"@@done ok"* ]] && [[ "$OUT" != *"@@note "*"Screen Recording"* ]]'
  mv "$SETUP/viewer/AI-Worker-Viewer-$(uname -m).pkg" "$SETUP/viewer/AI-Worker-Viewer-other.pkg"
  new_home
  OUT=$(AI_WORKER_NAME=Someone AI_WORKER_VIEWER_INSTALL="$WORK/fake-viewer-install" steps install)
  check "a part for another kind of Mac is not used" '[[ "$OUT" != *"@@step viewer"* ]]'
  rm -rf "$SETUP/viewer"
fi

echo "$PASS of $((PASS + FAIL)) passed"
[ "$FAIL" = 0 ]
