#!/bin/bash
# The steps of the AI Worker install on macOS and Ubuntu, without questions: the one that asks them runs this file afterwards.
# Các bước cài AI Worker trên macOS và Ubuntu, không hỏi gì: phần hỏi chạy file này sau khi đã hỏi xong.
# Asked by "Install AI Worker.app" (the Mac .dmg, in its own window) and by INSTALL-Mac.command and INSTALL-Linux.sh (in a Terminal).
# Phần hỏi là "Install AI Worker.app" (file .dmg cho Mac, trong cửa sổ riêng) và INSTALL-Mac.command, INSTALL-Linux.sh (trong Terminal).
# It sits next to the plugin and the helper files that packaging/build.sh puts in setup/.
# File nằm cạnh plugin và các file phụ mà packaging/build.sh đặt vào setup/.
#
# Usage: install-steps.sh probe | desktop | cursor | codex | claude-code | install
# Cách dùng: install-steps.sh probe | desktop | cursor | codex | claude-code | install
#   probe        prints key=value lines: what is on this computer, who is signed in, what to ask
#   probe        in các dòng khoá=giá trị: máy có gì, ai đang đăng nhập, cần hỏi gì
#   desktop      installs Claude Desktop on a Mac (install-desktop.sh, answered yes: the asking part asked first)
#   desktop      cài Claude Desktop trên Mac (install-desktop.sh, trả lời có sẵn: phần hỏi đã hỏi trước)
#   cursor       installs Cursor on a Mac from cursor.com, after checking its signature (install-cursor.sh)
#   cursor       cài Cursor trên Mac từ cursor.com, sau khi kiểm chữ ký (install-cursor.sh)
#   codex        installs Codex CLI with OpenAI's official installer
#   codex        cài Codex CLI bằng bộ cài chính thức của OpenAI
#   claude-code  installs Claude Code on Ubuntu with Anthropic's official installer
#   claude-code  cài Claude Code trên Ubuntu bằng bộ cài chính thức của Anthropic
#   install      does the install. Takes AI_WORKER_LEAD (claude, codex or cursor), AI_WORKER_NAME, AI_WORKER_ACCOUNT,
#                AI_WORKER_CODEX, AI_WORKER_GEMMA, AI_WORKER_GEMINI (y or n), AI_WORKER_DEVTOOLS (n to leave the coding tools out)
#   install      cài. Nhận AI_WORKER_LEAD (claude, codex hoặc cursor), AI_WORKER_NAME, AI_WORKER_ACCOUNT,
#                AI_WORKER_CODEX, AI_WORKER_GEMMA, AI_WORKER_GEMINI (y hoặc n), AI_WORKER_DEVTOOLS (n để bỏ công cụ lập trình)
# Lines starting with @@ are for the asking part: @@steps, @@step, @@manual, @@note, @@codex-login, @@page, @@locate, @@skills,
# @@board, @@done ok|manual|fail. The other lines go to its log.
# Dòng bắt đầu bằng @@ là cho phần hỏi: @@steps, @@step, @@manual, @@note, @@codex-login, @@page, @@locate, @@skills,
# @@board, @@done ok|manual|fail. Các dòng khác vào nhật ký của nó.
set -u
cd "$(dirname "$0")" || exit 1
[ -f ./lang.sh ] || { echo "lang.sh is missing next to install-steps.sh"; echo "@@done fail"; exit 1; }
. ./lang.sh

OS=linux
[ "$(uname -s)" = Darwin ] && OS=mac
INSTALL_DIR="$HOME/claude-plugins-ai-worker"
DATA_DIR="$HOME/.local/share/ai-worker"
USER_FILE="$DATA_DIR/user.json"
WEB_DIR="$DATA_DIR"
COMPANY=ai-worker/web/company.json
# The location app: only when the company package has "locate": true and build.sh put the app (under its own name) in setup/locate/
# App định vị: chỉ khi gói công ty có "locate": true và build.sh đã đặt app (giữ tên của nó) vào setup/locate/
LOCATE_SRC=$(ls -d locate/*.app 2>/dev/null | head -1)
LOCATE_DEST="$HOME/Library/Application Support/AI Worker/$(basename "${LOCATE_SRC:-none}")"
WANTS_LOCATE=""
if [ -n "$LOCATE_SRC" ] && grep -q '"locate"[[:space:]]*:[[:space:]]*true' "$COMPANY" 2>/dev/null; then WANTS_LOCATE=1; fi
# The menu bar app in staff mode (Let IT see my screen): only on a Mac, when build.sh put it in setup/menubar/ ("menuBar": true).
# It goes to ~/Applications, which needs no admin rights, and a file named "staff" in its data folder tells it which mode to start in.
# App thanh menu ở chế độ nhân viên (Cho IT xem màn hình): chỉ trên Mac, khi build.sh đã đặt nó vào setup/menubar/ ("menuBar": true).
# App vào ~/Applications, không cần quyền quản trị, và một file tên "staff" trong thư mục dữ liệu của nó cho app biết chạy ở chế độ nào.
MENUBAR_SRC=$(ls -d menubar/*.app 2>/dev/null | head -1)
WANTS_MENUBAR=""
if [ "$OS" = mac ] && [ -n "$MENUBAR_SRC" ]; then WANTS_MENUBAR=1; fi
# Remote support (AI Worker Viewer): only on a Mac, when build.sh put the part for this kind of Mac in setup/viewer/ ("viewer" in the
# company package). It runs as a service of the Mac, so this one step asks for the Mac's admin password. The Viewer on a staff
# computer can only be controlled, and each session must be accepted with a click.
# Hỗ trợ từ xa (AI Worker Viewer): chỉ trên Mac, khi build.sh đã đặt phần cho loại Mac này vào setup/viewer/ ("viewer" trong gói
# công ty). Nó chạy như một dịch vụ của máy, nên riêng bước này hỏi mật khẩu quản trị máy. Viewer trên máy nhân viên chỉ bị điều
# khiển, và mỗi phiên phải bấm chấp nhận.
VIEWER_PKG="viewer/AI-Worker-Viewer-$(uname -m).pkg"
WANTS_VIEWER=""
if [ "$OS" = mac ] && [ -f "$VIEWER_PKG" ]; then WANTS_VIEWER=1; fi
# An app opened from Finder or a menu has a short PATH: add the places claude, codex, Node and Homebrew install to
# App mở từ Finder hay từ menu có PATH ngắn: thêm các chỗ claude, codex, Node và Homebrew cài vào
export PATH="$HOME/.local/bin:$HOME/.claude/local:$HOME/.local/node/bin:$HOME/.npm-global/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

# ---- what is on this computer ----
# ---- máy này có gì ----

# The claude command: installed on its own, or bundled with the Claude Desktop app (it appears after the Code tab is opened once; take the newest)
# Lệnh claude: cài riêng, hoặc bản app Claude Desktop kèm sẵn (có sau lần đầu mở tab Code; lấy bản mới nhất)
find_claude() {
  if command -v claude >/dev/null 2>&1; then command -v claude; return 0; fi
  ls -td "$HOME/Library/Application Support/Claude/claude-code/"*/*/claude.app/Contents/MacOS/claude 2>/dev/null | head -1
}
find_codex() {
  if command -v codex >/dev/null 2>&1; then command -v codex; return 0; fi
  if [ -x "$HOME/.local/bin/codex" ]; then echo "$HOME/.local/bin/codex"; fi
}
has_claude_app() { [ -d /Applications/Claude.app ] || [ -d "$HOME/Applications/Claude.app" ]; }
has_cursor() {
  command -v cursor >/dev/null 2>&1 || command -v cursor-agent >/dev/null 2>&1 || [ -d /Applications/Cursor.app ] || [ -d "$HOME/Applications/Cursor.app" ] ||
    [ -d /usr/share/cursor ] || [ -d /opt/Cursor ] || [ -d /opt/cursor ]
}
CLAUDE=$(find_claude)
CODEX=$(find_codex)

lower() { tr '[:upper:]' '[:lower:]'; }

# Email of the account signed in to Claude, empty when not signed in
# Email tài khoản đang đăng nhập Claude, rỗng khi chưa đăng nhập
claude_email() {
  local out=""
  if [ -n "$CLAUDE" ]; then
    out=$("$CLAUDE" auth status --json 2>/dev/null) || true
    if printf '%s' "$out" | grep -q '"loggedIn": *true'; then
      printf '%s' "$out" | sed -n 's/.*"email": *"\([^"]*@[^"]*\)".*/\1/p' | head -1 | lower
      return 0
    fi
    # The claude command says clearly it is not signed in: do not trust the old file
    # Lệnh claude nói rõ là chưa đăng nhập: không tin file cũ
    printf '%s' "$out" | grep -q '"loggedIn": *false' && return 0
  fi
  sed -n 's/.*"emailAddress": *"\([^"]*@[^"]*\)".*/\1/p' "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" 2>/dev/null | head -1 | lower
}

# Email of the ChatGPT account Codex is signed in with: codex login status does not print it, the id token in auth.json holds it
# Email tài khoản ChatGPT mà Codex đang đăng nhập: codex login status không in ra, token định danh trong auth.json có nó
codex_email() {
  local token
  token=$(sed -n 's/.*"id_token": *"\([^"]*\)".*/\1/p' "${CODEX_HOME:-$HOME/.codex}/auth.json" 2>/dev/null | head -1 | cut -d. -f2 | tr '_-' '/+')
  [ -n "$token" ] || return 0
  while [ $(( ${#token} % 4 )) -ne 0 ]; do token="$token="; done
  printf '%s' "$token" | { base64 -d 2>/dev/null || base64 -D 2>/dev/null; } | sed -n 's/.*"email": *"\([^"]*@[^"]*\)".*/\1/p' | head -1 | lower
}
codex_signed_in() { [ -n "$CODEX" ] && "$CODEX" login status >/dev/null 2>&1; }

# Email of the Cursor account: Cursor keeps it in its own small database; empty when sqlite3 is missing or nobody signed in
# Email tài khoản Cursor: Cursor giữ nó trong cơ sở dữ liệu nhỏ của mình; rỗng khi thiếu sqlite3 hay chưa ai đăng nhập
cursor_email() {
  local db="$HOME/.config/Cursor/User/globalStorage/state.vscdb"
  [ "$OS" = mac ] && db="$HOME/Library/Application Support/Cursor/User/globalStorage/state.vscdb"
  [ -f "$db" ] && command -v sqlite3 >/dev/null 2>&1 || return 0
  sqlite3 -readonly "$db" "select value from ItemTable where key = 'cursorAuth/cachedEmail'" 2>/dev/null | tr -d '"' | grep '@' | head -1 | lower
}

# The full name of this computer's account: never the computer's name ("MacBook Pro", "DESKTOP-..."), which says nothing about the person
# Tên đầy đủ của tài khoản máy: không bao giờ là tên máy tính ("MacBook Pro", "DESKTOP-..."), vì nó không nói gì về người dùng
full_name() {
  if [ "$OS" = mac ]; then id -F 2>/dev/null; else getent passwd "$(id -un)" 2>/dev/null | cut -d: -f5 | cut -d, -f1; fi
}

company_flag() { grep -q "\"$1\"[[:space:]]*:[[:space:]]*$2" "$COMPANY" 2>/dev/null; }
has_board() { grep -q '"webhook"[[:space:]]*:[[:space:]]*"http' "$COMPANY" 2>/dev/null; }

case "${1:-}" in
  probe)
    echo "os=$OS"
    echo "claude=$CLAUDE"
    if has_claude_app; then echo "app=1"; fi
    echo "account=$(claude_email)"
    echo "codex=$CODEX"
    if codex_signed_in; then echo "codexin=1"; fi
    echo "codexaccount=$(codex_email)"
    if has_cursor; then echo "cursor=1"; fi
    echo "cursoraccount=$(cursor_email)"
    echo "fullname=$(full_name | tr -d '\n')"
    echo "login=$(id -un)"
    if [ -f ASK-NAME ]; then echo "askname=1"; fi
    if grep -q '"name"' "$USER_FILE" 2>/dev/null; then echo "hasname=1"; fi
    if has_board; then echo "board=1"; fi
    if company_flag devTools false; then echo "devtools=0"; fi
    if [ -n "${AI_WORKER_SKIP_HELPERS:-}" ]; then echo "skiphelpers=1"; fi
    if [ -n "$WANTS_LOCATE" ]; then echo "locate=1"; fi
    exit 0
    ;;
  desktop)
    printf 'y\n' | bash ./install-desktop.sh
    exit $?
    ;;
  cursor)
    bash ./install-cursor.sh
    exit $?
    ;;
  codex)
    say "Installing Codex CLI (the official OpenAI installer)..." "Cài Codex CLI (bộ cài chính thức của OpenAI)..."
    curl -fsSL https://chatgpt.com/codex/install.sh | sh
    exit $?
    ;;
  claude-code)
    say "Installing Claude Code (the official Anthropic installer)..." "Cài Claude Code (bộ cài chính thức của Anthropic)..."
    curl -fsSL https://claude.ai/install.sh | bash
    exit $?
    ;;
  install) ;;
  *)
    echo "Usage: install-steps.sh probe | desktop | cursor | codex | claude-code | install" >&2
    exit 2
    ;;
esac

fail() {
  say "The install did not succeed. Take a screenshot of this window and send it to your admin." "Cài chưa thành công. Chụp màn hình cửa sổ này gửi người quản trị."
  echo "@@done fail"
  exit 1
}
[ -d ai-worker ] && [ -d .claude-plugin ] || {
  say "The plugin is missing inside the installer: build it again with packaging/build.sh." "Thiếu plugin trong bộ cài: đóng gói lại bằng packaging/build.sh."
  fail
}

LEAD="${AI_WORKER_LEAD:-claude}"
case "$LEAD" in claude | codex | cursor) ;; *) LEAD=claude ;; esac
DEVTOOLS="${AI_WORKER_DEVTOOLS:-y}"
company_flag devTools false && DEVTOOLS=n
# Codex and Cursor on this computer that are not the Lead: shown on the team board too, without asking
# Codex và Cursor có trên máy mà không phải Lead: cũng hiện lên bảng nhóm, không hỏi
OTHERS=""
if has_board; then
  if [ "$LEAD" != codex ] && [ -n "$CODEX" ]; then OTHERS="$OTHERS codex"; fi
  if [ "$LEAD" != cursor ] && has_cursor; then OTHERS="$OTHERS cursor"; fi
fi
# Claude Code gets the plugin whenever the claude command is here; when it is not the Lead and there is a board, it is one of the tools
# shown on the board
# Claude Code được cài plugin khi có lệnh claude; khi nó không phải Lead và có bảng, nó là một trong các công cụ hiện lên bảng
CLAUDE_ON_BOARD=""
if [ "$LEAD" != claude ] && [ -n "$CLAUDE" ] && has_board; then CLAUDE_ON_BOARD=1; fi

STEPS="name copy"
if [ -f ASK-NAME ] && [ -f check-network.sh ]; then STEPS="$STEPS network"; fi
STEPS="$STEPS lead skills"
if [ -z "${AI_WORKER_SKIP_HELPERS:-}" ] && [ -f helpers.sh ]; then STEPS="$STEPS helpers"; fi
if [ -n "$OTHERS$CLAUDE_ON_BOARD" ]; then STEPS="$STEPS board"; fi
if [ -n "$WANTS_MENUBAR" ]; then STEPS="$STEPS menubar"; fi
if [ -n "$WANTS_VIEWER" ]; then STEPS="$STEPS viewer"; fi
if [ "$DEVTOOLS" != n ] && [ -f install-deps.sh ]; then STEPS="$STEPS node playwright chromedevtools"; fi
if [ -n "$WANTS_LOCATE" ]; then STEPS="$STEPS locate"; fi
echo "@@steps $STEPS"

echo "@@step name"
# Email: of the Lead's account; the one typed only when the Lead is not signed in; else any other account found. A wrong shape is dropped
# Email: của tài khoản Lead; email gõ vào chỉ dùng khi Lead chưa đăng nhập; không có thì tài khoản khác tìm thấy. Sai dạng thì bỏ
case "$LEAD" in
  codex) account=$(codex_email) ;;
  cursor) account=$(cursor_email) ;;
  *) account=$(claude_email) ;;
esac
if [ -z "$account" ]; then
  account=$(printf '%s' "${AI_WORKER_ACCOUNT:-}" | tr -d '[:space:]"\\' | lower)
  [[ "$account" =~ ^[^@]+@[^@]+\.[^@]+$ ]] || account=""
fi
[ -n "$account" ] || account=$(claude_email)
[ -n "$account" ] || account=$(codex_email)
mkdir -p "$DATA_DIR"
if [ -f ASK-NAME ] && ! grep -q '"name"' "$USER_FILE" 2>/dev/null; then
  name=$(printf '%s' "${AI_WORKER_NAME:-}" | tr '[:cntrl:]' ' ' | tr -d '"\\' | sed 's/^ *//; s/ *$//')
  if [ -z "$name" ]; then
    say "No display name was given." "Chưa có tên hiển thị."
    fail
  fi
  printf '{"name": "%s", "account": "%s"}\n' "$name" "$account" > "$USER_FILE"
  say "Saved. You can edit it later at: $USER_FILE" "Đã lưu. Sửa sau ở: $USER_FILE"
fi
# The language and the Lead go into user.json (the plugin reads them); other fields stay as they are
# Ngôn ngữ và Lead ghi vào user.json (plugin đọc các trường này); các trường khác giữ nguyên
set_field() {
  if [ -s "$USER_FILE" ]; then
    K="$1" V="$2" perl -0pi -e 's/,\s*"$ENV{K}"\s*:\s*"[^"]*"//; s/"$ENV{K}"\s*:\s*"[^"]*"\s*,?\s*//; if (/^\s*\{\s*\}\s*$/) { $_ = "{\"$ENV{K}\": \"$ENV{V}\"}\n" } else { s/\s*\}\s*$/, "$ENV{K}": "$ENV{V}"}\n/ }' "$USER_FILE" || true
  else
    printf '{"%s": "%s"}\n' "$1" "$2" > "$USER_FILE"
  fi
}
set_field language "$AI_WORKER_LANG"
set_field lead "$LEAD"

echo "@@step copy"
say "Copying the plugin to $INSTALL_DIR ..." "Chép plugin vào $INSTALL_DIR ..."
rm -rf "$INSTALL_DIR" && mkdir -p "$INSTALL_DIR" && cp -R .claude-plugin ai-worker "$INSTALL_DIR/" || fail
chmod +x "$INSTALL_DIR/ai-worker/connectors/install.sh" "$INSTALL_DIR/ai-worker/connectors/ai-worker-hook.sh" 2>/dev/null

case " $STEPS " in
  *" network "*)
    echo "@@step network"
    # check-network.sh starts with an empty line only when something is wrong: then each line becomes a note on the last screen
    # check-network.sh chỉ mở đầu bằng một dòng trống khi có vấn đề: lúc đó mỗi dòng thành một lưu ý ở màn hình cuối
    NET=$(bash check-network.sh 2>&1 || true)
    printf '%s\n' "$NET"
    if [ -n "$NET" ] && [ -z "$(printf '%s\n' "$NET" | head -1)" ]; then
      printf '%s\n' "$NET" | sed '/^$/d; s/^/@@note /'
    fi
    ;;
esac

RESULT=ok
PLUGIN_IN=""
# The plugin in Claude Code. Claude Code as the Lead without the claude command (the Claude app has not downloaded it yet):
# two commands to paste in the Code tab instead
# Plugin trong Claude Code. Claude Code làm Lead mà chưa có lệnh claude (app Claude chưa tải nó về): thay bằng hai lệnh dán vào tab Code
register_plugin() {
  if [ -z "$CLAUDE" ]; then
    if [ "$LEAD" = claude ]; then
      CMD="/plugin marketplace add $INSTALL_DIR"
      case "$INSTALL_DIR" in *" "*) CMD="/plugin marketplace add \"$INSTALL_DIR\"" ;; esac
      echo "@@manual $CMD"
      echo "@@manual /plugin install ai-worker@ai-worker"
      RESULT=manual
    fi
    return 0
  fi
  say "Registering and installing the plugin ..." "Đăng ký và cài plugin ..."
  "$CLAUDE" plugin marketplace add "$INSTALL_DIR" < /dev/null || "$CLAUDE" plugin marketplace update ai-worker < /dev/null
  "$CLAUDE" plugin install ai-worker@ai-worker < /dev/null || return 1
  PLUGIN_IN=1
}

# The connector for Codex and Cursor: hooks that show their sessions on the board, plus the skills for the Lead.
# Without a board (a personal package) only the skills are copied.
# Bộ nối cho Codex và Cursor: hook cho các phiên của chúng hiện lên bảng, kèm các skill cho Lead.
# Không có bảng (gói cá nhân) thì chỉ chép skill.
CONNECTOR="$INSTALL_DIR/ai-worker/connectors/install.sh"
connect() {
  local tools="$1" skills="$2" name
  if ! has_board; then
    if [ "$skills" = --skills ]; then bash "$CONNECTOR" --skills-only < /dev/null; fi
    return $?
  fi
  name=$(sed -n 's/.*"name": *"\([^"]*\)".*/\1/p' "$USER_FILE" 2>/dev/null | head -1)
  bash "$CONNECTOR" --tools "$(printf '%s' "$tools" | sed 's/^ *//; s/ /,/g')" --name "${name:-$(id -un)}" --account "$account" "$skills" < /dev/null
}

echo "@@step lead"
case "$LEAD" in
  claude)
    register_plugin || fail
    ;;
  *)
    # every connected tool in one run: the connector takes the hooks out of a tool left out of the list
    # mọi công cụ nối lên bảng trong một lần chạy: bộ nối gỡ hook khỏi công cụ không có trong danh sách
    if ! connect "$LEAD$OTHERS" --skills; then
      echo "@@note $(say "AI Worker for the Lead was not fully set up; see Details." "AI Worker cho Lead chưa cài trọn; xem phần Chi tiết.")" # i18n-allow
    fi
    ;;
esac

echo "@@step skills"
# The number of skills the Lead now has, counted here so no screen writes a fixed number
# Số skill Lead đang có, đếm ở đây để không màn hình nào ghi số cố định
if [ "$LEAD" = claude ]; then
  echo "@@skills $(ls -d "$INSTALL_DIR"/ai-worker/skills/*/SKILL.md 2>/dev/null | wc -l | tr -d ' ')"
else
  echo "@@skills $(awk 'NF' "$DATA_DIR/connector/skills-installed" 2>/dev/null | wc -l | tr -d ' ')"
fi

case " $STEPS " in
  *" helpers "*)
    echo "@@step helpers"
    # Sign-in to ChatGPT is left to a button on the last screen, so a browser left open never holds up the install. Codex as the Lead
    # is installed already, so here it is no helper.
    # Đăng nhập ChatGPT để cho một nút ở màn hình cuối, để trình duyệt bỏ dở không giữ chân việc cài. Codex làm Lead thì đã cài rồi,
    # nên ở đây nó không phải trợ lý.
    HELP_CODEX="${AI_WORKER_CODEX:-y}"
    [ "$LEAD" = codex ] && HELP_CODEX=n
    AI_WORKER_CODEX="$HELP_CODEX" AI_WORKER_GEMMA="${AI_WORKER_GEMMA:-y}" AI_WORKER_GEMINI="${AI_WORKER_GEMINI:-n}" AI_WORKER_CODEX_LOGIN=n \
      bash helpers.sh < /dev/null || true
    CODEX=$(find_codex)
    ;;
esac
if { [ "$LEAD" = codex ] || [ "${AI_WORKER_CODEX:-y}" != n ]; } && [ -n "$CODEX" ] && ! codex_signed_in; then echo "@@codex-login $CODEX"; fi

case " $STEPS " in
  *" board "*)
    echo "@@step board"
    BOARD=""
    if [ -n "$CLAUDE_ON_BOARD" ] && register_plugin && [ -n "$PLUGIN_IN" ]; then BOARD="Claude Code"; fi
    if [ "$LEAD" = claude ] && [ -n "$OTHERS" ]; then connect "$OTHERS" --no-skills || true; fi
    for tool in $OTHERS; do
      case "$tool" in codex) BOARD="${BOARD:+$BOARD, }Codex" ;; cursor) BOARD="${BOARD:+$BOARD, }Cursor" ;; esac
    done
    if [ -n "$BOARD" ]; then echo "@@board $BOARD"; fi
    ;;
esac
# Codex runs a new hook only after the person has trusted it in Codex itself
# Codex chỉ chạy hook mới sau khi người dùng đã tin cậy nó ngay trong Codex
case " $LEAD$OTHERS " in
  *" codex "* | " codex"*)
    if has_board; then echo "@@note $(say "Codex: open it, type /hooks and trust the AI Worker hooks, so its sessions show on the board." "Codex: mở Codex, gõ /hooks và bấm tin cậy các hook của AI Worker, để phiên Codex hiện lên bảng.")"; fi # i18n-allow
    ;;
esac
# Without a board the plugin still goes into Claude Code when it is here: the My sessions page and the skills work without one
# Không có bảng thì plugin vẫn vào Claude Code khi máy có: trang Phiên của tôi và các skill chạy được không cần bảng
if [ "$LEAD" != claude ] && [ -n "$CLAUDE" ] && [ -z "$PLUGIN_IN" ]; then register_plugin || true; fi

# The plugin copies the My sessions page only at its first session, so put the same files there now; the page opens when the installer closes
# Plugin chỉ chép trang Phiên của tôi ở phiên đầu tiên, nên chép sẵn đúng các file đó ngay; trang mở khi đóng bộ cài
if [ -n "$PLUGIN_IN" ] && [ -z "${AI_WORKER_SKIP_HELPERS:-}" ] && mkdir -p "$WEB_DIR" 2>/dev/null; then
  for f in index.html i18n.js index.vi.js ops.vi.js ops.js ops.css ops3d.js three.js three.LICENSE; do
    cp "$INSTALL_DIR/ai-worker/web/$f" "$WEB_DIR/" 2>/dev/null || true
  done
  [ -f "$WEB_DIR/config.js" ] || cp "$INSTALL_DIR/ai-worker/web/config.js" "$WEB_DIR/" 2>/dev/null || true
  if [ -f "$WEB_DIR/index.html" ]; then echo "@@page $WEB_DIR/index.html"; fi
fi

case " $STEPS " in
  *" menubar "*)
    echo "@@step menubar"
    # The app's name is in its config.json, and its data folder is "<name> Menu Bar" (server/menubar/macos-app/main.swift).
    # A Mac where a manager already paired this app keeps the manager's mode: no staff mark there, and its app is not replaced.
    # Tên app nằm trong config.json của nó, và thư mục dữ liệu là "<tên> Menu Bar" (server/menubar/macos-app/main.swift).
    # Máy Mac mà quản lý đã ghép app này thì giữ chế độ quản lý: không đánh dấu nhân viên, và không thay app của họ.
    MB_NAME=$(plutil -extract name raw -o - "$MENUBAR_SRC/Contents/Resources/config.json" 2>/dev/null || basename "$MENUBAR_SRC" .app)
    MB_DATA="$HOME/Library/Application Support/$MB_NAME Menu Bar"
    MB_DEST="$HOME/Applications/$(basename "$MENUBAR_SRC")"
    if [ -s "$MB_DATA/session" ]; then
      say "The menu bar app on this Mac is paired with a manager's account; it stays as it is." "App thanh menu trên máy này đang ghép với tài khoản quản lý; giữ nguyên."
    else
      say "Installing the menu bar app to $MB_DEST ..." "Cài app thanh menu vào $MB_DEST ..."
      pkill -f "$MB_DEST/Contents/MacOS/MenuBar" 2>/dev/null || true
      mkdir -p "$HOME/Applications" "$MB_DATA" && chmod 700 "$MB_DATA" && rm -rf "$MB_DEST" && ditto "$MENUBAR_SRC" "$MB_DEST"
      if [ -d "$MB_DEST" ]; then
        xattr -dr com.apple.quarantine "$MB_DEST" 2>/dev/null || true
        echo 1 > "$MB_DATA/staff"
        open "$MB_DEST" || true
      else
        say "Could not install the menu bar app; the rest of AI Worker works without it." "Chưa cài được app thanh menu; phần còn lại của AI Worker vẫn chạy bình thường."
      fi
    fi
    ;;
esac

case " $STEPS " in
  *" viewer "*)
    echo "@@step viewer"
    say "Remote support: macOS now asks for this Mac's admin password once." "Hỗ trợ từ xa: macOS sẽ hỏi mật khẩu quản trị của máy này một lần."
    VIEWER_ABS="$(pwd)/$VIEWER_PKG"
    # AI_WORKER_VIEWER_INSTALL: the tests name a stand-in for the step that needs the password
    # AI_WORKER_VIEWER_INSTALL: bài thử đặt một chương trình thế chỗ cho bước cần mật khẩu
    if [ -n "${AI_WORKER_VIEWER_INSTALL:-}" ]; then
      "$AI_WORKER_VIEWER_INSTALL" "$VIEWER_ABS"
    else
      VIEWER_PKG_PATH="$VIEWER_ABS" /usr/bin/osascript -e 'do shell script "/usr/sbin/installer -pkg " & quoted form of (system attribute "VIEWER_PKG_PATH") & " -target /" with prompt "AI Worker: remote support" with administrator privileges' >/dev/null
    fi
    if [ $? -eq 0 ] && [ -d /Applications/AIWorkerViewer.app -o -n "${AI_WORKER_VIEWER_INSTALL:-}" ]; then
      say "Remote support is set up." "Đã cài xong phần hỗ trợ từ xa."
      echo "@@note $(say "The first time your admin connects, macOS asks to allow Screen Recording and Accessibility for AI Worker Viewer: allow both." "Lần đầu quản trị kết nối, macOS hỏi cho phép AI Worker Viewer Ghi màn hình (Screen Recording) và Trợ năng (Accessibility): cho phép cả hai.")" # i18n-allow
    else
      say "Remote support was skipped (no admin password given); the rest of AI Worker works without it. Run the installer again to set it up." "Đã bỏ qua phần hỗ trợ từ xa (chưa nhập mật khẩu quản trị); phần còn lại của AI Worker vẫn chạy bình thường. Chạy lại bộ cài để cài phần này."
    fi
    ;;
esac

# The coding tools come last: on a slow network everything above is already done
# Công cụ lập trình chạy sau cùng: mạng chậm thì mọi phần ở trên đã xong trước
case " $STEPS " in
  *" node "*)
    AI_WORKER_LEAD="$LEAD" CLAUDE="$CLAUDE" CODEX="$CODEX" bash install-deps.sh < /dev/null || true
    ;;
esac

case " $STEPS " in
  *" locate "*)
    echo "@@step locate"
    # Copied as built, never signed again: macOS ties the location permission to the app's signature. The copy loses the download flag,
    # so macOS does not block it the first time the plugin opens it. The window then shows the Allow box (open -W -n ... --args <file>).
    # Chép nguyên như đã dựng, không ký lại: macOS gắn quyền vị trí với chữ ký của app. Bản chép được gỡ cờ tải về, để macOS không chặn
    # lần đầu plugin mở nó. Sau đó cửa sổ cài hiện hộp Allow (open -W -n ... --args <file>).
    say "Installing the location app to $LOCATE_DEST ..." "Cài app định vị vào $LOCATE_DEST ..."
    mkdir -p "$(dirname "$LOCATE_DEST")" && rm -rf "$LOCATE_DEST"
    if command -v ditto >/dev/null 2>&1; then ditto "$LOCATE_SRC" "$LOCATE_DEST"; else cp -R "$LOCATE_SRC" "$LOCATE_DEST"; fi
    if [ -d "$LOCATE_DEST" ]; then
      if command -v xattr >/dev/null 2>&1; then xattr -dr com.apple.quarantine "$LOCATE_DEST" 2>/dev/null || true; fi
      echo "@@locate $LOCATE_DEST"
    else
      say "Could not install the location app; the rest of AI Worker works without it." "Chưa cài được app định vị; phần còn lại của AI Worker vẫn chạy bình thường."
    fi
    ;;
esac

echo "@@done $RESULT"
