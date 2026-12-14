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
check "probe says nothing of Gemma without helpers.sh" '[[ "$OUT" != *"gemma="* ]]'
# a helpers.sh that answers --gemma-weak with a reason: the window must grey Gemma out
# một helpers.sh trả lời --gemma-weak bằng một lý do: cửa sổ phải làm mờ Gemma
printf '%s\n' '[ "$1" = --gemma-weak ] && echo "too little RAM"' > "$SETUP/helpers.sh"
OUT=$(steps probe)
check "probe reports a computer too weak for Gemma" '[[ "$OUT" == *"gemma=weak"* ]]'
printf '%s\n' '[ "$1" = --gemma-weak ] && echo ""' > "$SETUP/helpers.sh"
OUT=$(steps probe)
check "probe stays quiet when Gemma can run" '[[ "$OUT" != *"gemma="* ]]'
mv "$SETUP/helpers.sh" "$WORK/helpers-fake.sh"

OUT=$(AI_WORKER_NAME='Nguyen "Test"' AI_WORKER_ACCOUNT=other@example.com steps install)
check "install ends ok" '[[ "$OUT" == *"@@done ok"* ]]'
check "install lists its steps" '[[ "$OUT" == *"@@steps name copy network lead skills"* ]]'
check "the skills of Claude Code are counted" '[[ "$OUT" == *"@@skills 2"* ]]'
check "the name is saved without quotes, with the signed-in account, the language and the Lead" \
  'grep -q "\"name\": \"Nguyen Test\", \"account\": \"staff@example.com\", \"language\": \"en\", \"lead\": \"claude\"" "$H/.local/share/ai-worker/user.json"'
check "the plugin is copied" '[ -f "$H/claude-plugins-ai-worker/ai-worker/web/index.html" ] && [ -f "$H/claude-plugins-ai-worker/.claude-plugin/marketplace.json" ]'
check "the plugin is registered and installed" 'grep -q "plugin marketplace add $H/claude-plugins-ai-worker" "$H/claude-calls.log" && grep -q "plugin install ai-worker@ai-worker" "$H/claude-calls.log"'
check "the plugin is updated after install, so a reinstall records the new version" 'grep -A1 "plugin install ai-worker@ai-worker" "$H/claude-calls.log" | grep -q "plugin update ai-worker@ai-worker"'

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

  # Tunnel for a staff Mac: only when the server wrote this computer's lines into setup/tunnel.conf and the program is in setup/tunnel/.
  # It comes before the network check, and with the Viewer it installs that too, under one password box (AI_WORKER_TUNNEL_INSTALL here).
  # Tunnel cho máy Mac nhân viên: chỉ khi máy chủ đã ghi các dòng của máy này vào setup/tunnel.conf và chương trình nằm trong setup/tunnel/.
  # Nó chạy trước bước kiểm mạng, và có Viewer thì cài luôn, chung một hộp mật khẩu (ở đây là AI_WORKER_TUNNEL_INSTALL).
  mkdir -p "$SETUP/tunnel"
  printf '#!/bin/sh\n' > "$SETUP/tunnel/aiw-tunnel" && chmod +x "$SETUP/tunnel/aiw-tunnel"
  echo "# stand-in" > "$SETUP/tunnel/install-staff.sh"
  printf 'AIWORKER-TUNNEL-000' > "$SETUP/tunnel.conf"
  printf '#!/bin/sh\nprintf "%%s|%%s|%%s|%%s\\n" "$1" "$2" "$3" "$4" >> "$HOME/tunnel-calls.log"\n[ -n "${FAKE_TUNNEL_SAY:-}" ] && echo "$FAKE_TUNNEL_SAY" >&2\nexit ${FAKE_TUNNEL_EXIT:-0}\n' > "$WORK/fake-tunnel-install"
  chmod +x "$WORK/fake-tunnel-install"
  new_home
  OUT=$(AI_WORKER_NAME=Someone AI_WORKER_TUNNEL_INSTALL="$WORK/fake-tunnel-install" steps install)
  check "no tunnel step while the installer holds only the placeholder" '[[ "$OUT" != *"@@step tunnel"* ]] && [ ! -e "$H/tunnel-calls.log" ]'
  printf '[Interface]\nPrivateKey = x\n' > "$SETUP/tunnel.conf"
  new_home
  OUT=$(AI_WORKER_NAME=Someone AI_WORKER_TUNNEL_INSTALL="$WORK/fake-tunnel-install" steps install)
  check "the tunnel step comes right after the copy, before the network check, and ends ok" '[[ "$OUT" == *"@@steps name copy tunnel network lead"* ]] && [[ "$OUT" == *"@@step tunnel"* ]] && [[ "$OUT" == *"Tunnel is set up and on"* ]] && [[ "$OUT" == *"@@done ok"* ]]'
  check "it hands over the lines, the program's folder and the board's address" 'grep -qx "$SETUP/tunnel.conf|$SETUP/tunnel|$(sed -n "s|.*\"webhook\": \"\([^\"]*\)\".*|\1|p" "$SETUP/ai-worker/web/company.json")|" "$H/tunnel-calls.log"'
  mkdir -p "$SETUP/viewer"
  echo "package stand-in" > "$SETUP/viewer/AI-Worker-Viewer-$(uname -m).pkg"
  new_home
  OUT=$(AI_WORKER_NAME=Someone AI_WORKER_TUNNEL_INSTALL="$WORK/fake-tunnel-install" AI_WORKER_VIEWER_INSTALL="$WORK/fake-viewer-install" steps install)
  check "with the Viewer: one step, one password box, no separate viewer step" '[[ "$OUT" != *"@@step viewer"* ]] && [ ! -e "$H/viewer-calls.log" ] && grep -q "|$SETUP/viewer/AI-Worker-Viewer-$(uname -m).pkg\$" "$H/tunnel-calls.log" && [[ "$OUT" == *"@@note "*"Screen Recording"* ]]'
  new_home
  OUT=$(AI_WORKER_NAME=Someone AI_WORKER_TUNNEL_INSTALL="$WORK/fake-tunnel-install" FAKE_TUNNEL_EXIT=1 FAKE_TUNNEL_SAY="execution error: User canceled. (-128)" steps install)
  check "no password given: Tunnel is skipped with a note and the install still ends ok" '[[ "$OUT" == *"@@note "*"Tunnel was skipped"* ]] && [[ "$OUT" == *"@@done ok"* ]]'
  new_home
  OUT=$(AI_WORKER_NAME=Someone AI_WORKER_TUNNEL_INSTALL="$WORK/fake-tunnel-install" FAKE_TUNNEL_EXIT=1 FAKE_TUNNEL_SAY="the Tunnel key in this installer is not valid" steps install)
  check "a failure says why, as a note" '[[ "$OUT" == *"@@note "*"Could not set up Tunnel: the Tunnel key in this installer is not valid"* ]] && [[ "$OUT" == *"@@done ok"* ]]'
  rm -rf "$SETUP/viewer" "$SETUP/tunnel" "$SETUP/tunnel.conf"
fi

# The menu bar icon in staff mode on Ubuntu: only when build.sh put its files in setup/menubar-linux/; pkill and setsid are stand-ins
# under HOME, and without a display the icon is not started
# Biểu tượng thanh menu ở chế độ nhân viên trên Ubuntu: chỉ khi build.sh đã đặt file của nó vào setup/menubar-linux/; pkill và setsid
# là bản giả dưới HOME, và không có màn hình thì biểu tượng không được mở
if [ "$(uname -s)" = Linux ]; then
  fake_pkill() {
    printf '#!/bin/bash\necho "$*" >> "$HOME/pkill-calls.log"\nexit 1\n' > "$H/.local/bin/pkill"
    chmod +x "$H/.local/bin/pkill"
  }
  linux_steps() { DISPLAY="" WAYLAND_DISPLAY="" AI_WORKER_MANAGER_MENUBAR="$WORK/none" steps "$@"; }
  new_home; fake_pkill
  OUT=$(AI_WORKER_NAME=Someone linux_steps install)
  check "Ubuntu: no menubar step without the files" '[[ "$OUT" != *"menubar"* ]] && [ ! -e "$H/.local/share/ai-worker/menubar" ]'
  mkdir -p "$SETUP/menubar-linux/icons"
  cp "$ROOT/server/menubar/ai-worker-indicator.py" "$ROOT/server/menubar/ai-worker.1m.py" "$ROOT/server/menubar/vi.json" "$SETUP/menubar-linux/"
  cp "$ROOT/server/menubar/update-helper.py" "$SETUP/menubar-linux/update-helper"
  printf '#!/bin/sh\nexit 0\n' > "$SETUP/menubar-linux/ai-worker-menubar"
  echo "png stand-in" > "$SETUP/menubar-linux/app-icon.png"
  echo '{"server": "https://board.example.com", "lang": "auto", "name": "AI Worker", "version": "2.13"}' > "$SETUP/menubar-linux/config.json"
  new_home; fake_pkill
  OUT=$(AI_WORKER_NAME=Someone AI_WORKER_LANG=vi linux_steps install)
  MB="$H/.local/share/ai-worker/menubar"
  check "Ubuntu: the menubar step is listed and ends ok" '[[ "$OUT" == *"@@steps name copy network lead skills menubar"* ]] && [[ "$OUT" == *"@@step menubar"* ]] && [[ "$OUT" == *"@@done ok"* ]]'
  check "Ubuntu: the app goes to the person's own folder unchanged" 'cmp -s "$SETUP/menubar-linux/ai-worker-indicator.py" "$MB/ai-worker-indicator.py" && [ -x "$MB/ai-worker-menubar" ] && [ -x "$MB/update-helper" ]'
  check "Ubuntu: the installer's language goes into its config" 'grep -q "\"lang\": \"vi\"" "$MB/config.json" && grep -q "board.example.com" "$MB/config.json"'
  check "Ubuntu: the staff mark is written in its data folder" '[ -f "$H/.config/ai-worker/menubar-staff" ]'
  check "Ubuntu: it starts at login from the person's own entry" 'grep -q "^Exec=\"$MB/ai-worker-menubar\"" "$H/.config/autostart/ai-worker-menubar.desktop" && ! grep -q Hidden "$H/.config/autostart/ai-worker-menubar.desktop"'
  check "Ubuntu: it is in the app list too" '[ -f "$H/.local/share/applications/ai-worker-menubar.desktop" ] && [ -f "$H/.local/share/icons/ai-worker-menubar.png" ]'
  check "Ubuntu: an earlier copy is stopped first" 'grep -q "$MB/ai-worker-indicator.py" "$H/pkill-calls.log"'
  # turned off by the person: installing again keeps it off
  # người dùng đã tắt: cài lại vẫn giữ tắt
  printf '[Desktop Entry]\nHidden=true\n' > "$H/.config/autostart/ai-worker-menubar.desktop"
  OUT=$(AI_WORKER_NAME=Someone linux_steps install)
  check "Ubuntu: start at login turned off stays off" 'grep -q "^Hidden=true" "$H/.config/autostart/ai-worker-menubar.desktop" && [[ "$OUT" == *"@@done ok"* ]]'
  # in a desktop session the icon is started and keeps running, yet the installer's output closes at once: ask-install.sh reads
  # it to the end, and a launch that held it open left the Terminal installer hanging after its last step (needs the icon's libraries)
  # trong phiên màn hình biểu tượng được mở và chạy mãi, vậy mà đầu ra của bộ cài đóng ngay: ask-install.sh đọc nó tới hết, và một
  # cách mở giữ nó lại từng làm bộ cài Terminal treo sau bước cuối (cần thư viện của biểu tượng)
  if /usr/bin/python3 -c 'import gi; gi.require_version("Gtk", "3.0")
try:
    gi.require_version("AyatanaAppIndicator3", "0.1")
except ValueError:
    gi.require_version("AppIndicator3", "0.1")' 2>/dev/null; then
    printf '#!/bin/sh\necho started > "$HOME/icon-started"\nsleep 20\n' > "$SETUP/menubar-linux/ai-worker-menubar"
    new_home; fake_pkill
    T0=$(date +%s)
    OUT=$(AI_WORKER_NAME=Someone DISPLAY=:99 WAYLAND_DISPLAY="" AI_WORKER_MANAGER_MENUBAR="$WORK/none" steps install)
    T1=$(date +%s)
    sleep 1
    check "Ubuntu: the icon starts and the installer's output ends without waiting for it" '[ $((T1 - T0)) -lt 15 ] && [ -f "$H/icon-started" ] && [[ "$OUT" == *"@@done ok"* ]]'
    pkill -f "$H/.local/share/ai-worker/menubar/ai-worker-menubar" 2>/dev/null || true
    printf '#!/bin/sh\nexit 0\n' > "$SETUP/menubar-linux/ai-worker-menubar"
  else
    echo "skip Ubuntu: the icon's libraries are missing here, so it is not started"
  fi
  new_home; fake_pkill
  mkdir -p "$H/.config/ai-worker" && echo token > "$H/.config/ai-worker/menubar-session"
  OUT=$(AI_WORKER_NAME=Someone linux_steps install)
  check "Ubuntu: an icon a manager paired is left as it is" '[ ! -e "$H/.config/ai-worker/menubar-staff" ] && [ ! -e "$H/.local/share/ai-worker/menubar" ] && [[ "$OUT" == *"@@done ok"* ]]'
  new_home; fake_pkill
  echo "managers' app" > "$WORK/managers-indicator.py"
  OUT=$(AI_WORKER_NAME=Someone DISPLAY="" WAYLAND_DISPLAY="" AI_WORKER_MANAGER_MENUBAR="$WORK/managers-indicator.py" steps install)
  check "Ubuntu: with the managers' .deb installed nothing is added" '[ ! -e "$H/.config/ai-worker/menubar-staff" ] && [ ! -e "$H/.local/share/ai-worker/menubar" ] && [[ "$OUT" == *"@@done ok"* ]]'
  rm -rf "$SETUP/menubar-linux"
fi

echo "$PASS of $((PASS + FAIL)) passed"
[ "$FAIL" = 0 ]
