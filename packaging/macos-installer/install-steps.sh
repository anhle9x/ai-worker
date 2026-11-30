#!/bin/bash
# The steps of INSTALL-Mac.command without questions in a Terminal: "Install AI Worker.app" asks them in its own window, then runs this file.
# Các bước của INSTALL-Mac.command nhưng không hỏi gì trong Terminal: "Install AI Worker.app" hỏi trong cửa sổ của nó, rồi chạy file này.
# It sits in the app at Contents/Resources/setup/, next to the plugin and the helper files that packaging/build.sh puts in setup/.
# File nằm trong app ở Contents/Resources/setup/, cạnh plugin và các file phụ mà packaging/build.sh đặt vào setup/.
# Usage: install-steps.sh probe | desktop | install
# Cách dùng: install-steps.sh probe | desktop | install
#   probe    prints key=value lines: the claude command, the Claude app, the signed-in account, whether a name is needed
#   probe    in các dòng khoá=giá trị: lệnh claude, app Claude, tài khoản đang đăng nhập, có cần hỏi tên không
#   desktop  installs Claude Desktop (install-desktop.sh, answered yes: the app asked first)
#   desktop  cài Claude Desktop (install-desktop.sh, trả lời có sẵn: app đã hỏi trước)
#   install  does the install. Takes AI_WORKER_NAME, AI_WORKER_ACCOUNT, and AI_WORKER_CODEX, AI_WORKER_GEMMA, AI_WORKER_GEMINI (y or n)
#   install  cài. Nhận AI_WORKER_NAME, AI_WORKER_ACCOUNT, và AI_WORKER_CODEX, AI_WORKER_GEMMA, AI_WORKER_GEMINI (y hoặc n)
# Lines starting with @@ are for the app: @@steps, @@step, @@manual, @@note, @@codex-login, @@page, @@locate, @@done ok|manual|fail. Other lines go to its log.
# Dòng bắt đầu bằng @@ là cho app: @@steps, @@step, @@manual, @@note, @@codex-login, @@page, @@locate, @@done ok|manual|fail. Các dòng khác vào nhật ký của app.
set -u
cd "$(dirname "$0")" || exit 1
[ -f ./lang.sh ] || { echo "lang.sh is missing next to install-steps.sh"; echo "@@done fail"; exit 1; }
. ./lang.sh

INSTALL_DIR="$HOME/claude-plugins-ai-worker"
USER_FILE="$HOME/.local/share/ai-worker/user.json"
WEB_DIR="$HOME/.local/share/ai-worker"
# The location app: only when the company package has "locate": true and build.sh put the app (under its own name) in setup/locate/
# App định vị: chỉ khi gói công ty có "locate": true và build.sh đã đặt app (giữ tên của nó) vào setup/locate/
LOCATE_SRC=$(ls -d locate/*.app 2>/dev/null | head -1)
LOCATE_DEST="$HOME/Library/Application Support/AI Worker/$(basename "${LOCATE_SRC:-none}")"
WANTS_LOCATE=""
if [ -n "$LOCATE_SRC" ] && grep -q '"locate"[[:space:]]*:[[:space:]]*true' ai-worker/web/company.json 2>/dev/null; then WANTS_LOCATE=1; fi
# An app opened from Finder gets a short PATH: add the places claude, codex and Homebrew install to
# App mở từ Finder có PATH ngắn: thêm các chỗ claude, codex và Homebrew cài vào
export PATH="$HOME/.local/bin:$HOME/.claude/local:$HOME/.npm-global/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

# The claude command: installed on its own, or bundled with the Claude Desktop app (same rule as INSTALL-Mac.command)
# Lệnh claude: cài riêng, hoặc bản app Claude Desktop kèm sẵn (cùng quy tắc với INSTALL-Mac.command)
find_claude() {
  if command -v claude >/dev/null 2>&1; then command -v claude; return 0; fi
  ls -td "$HOME/Library/Application Support/Claude/claude-code/"*/*/claude.app/Contents/MacOS/claude 2>/dev/null | head -1
}
CLAUDE=$(find_claude)
HAS_APP=""
if [ -d /Applications/Claude.app ] || [ -d "$HOME/Applications/Claude.app" ]; then HAS_APP=1; fi

# Email of the signed-in account, empty when not signed in (same rule as INSTALL-Mac.command)
# Email tài khoản đang đăng nhập, rỗng khi chưa đăng nhập (cùng quy tắc với INSTALL-Mac.command)
signed_in_email() {
  local out=""
  if [ -n "$CLAUDE" ]; then
    out=$("$CLAUDE" auth status --json 2>/dev/null) || true
    if printf '%s' "$out" | grep -q '"loggedIn": *true'; then
      printf '%s' "$out" | sed -n 's/.*"email": *"\([^"]*@[^"]*\)".*/\1/p' | head -1 | tr '[:upper:]' '[:lower:]'
      return 0
    fi
    printf '%s' "$out" | grep -q '"loggedIn": *false' && return 0
  fi
  sed -n 's/.*"emailAddress": *"\([^"]*@[^"]*\)".*/\1/p' "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" 2>/dev/null | head -1 | tr '[:upper:]' '[:lower:]'
}

case "${1:-}" in
  probe)
    echo "claude=$CLAUDE"
    echo "app=$HAS_APP"
    echo "account=$(signed_in_email)"
    if [ -f ASK-NAME ]; then echo "askname=1"; fi
    if grep -q '"name"' "$USER_FILE" 2>/dev/null; then echo "hasname=1"; fi
    if [ -n "${AI_WORKER_SKIP_HELPERS:-}" ]; then echo "skiphelpers=1"; fi
    if [ -n "$WANTS_LOCATE" ]; then echo "locate=1"; fi
    exit 0
    ;;
  desktop)
    printf 'y\n' | bash ./install-desktop.sh
    exit $?
    ;;
  install) ;;
  *)
    echo "Usage: install-steps.sh probe | desktop | install" >&2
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

STEPS="name copy"
if [ -f ASK-NAME ] && [ -f check-network.sh ]; then STEPS="$STEPS network"; fi
STEPS="$STEPS register"
if [ -z "${AI_WORKER_SKIP_HELPERS:-}" ] && [ -f helpers.sh ]; then STEPS="$STEPS helpers"; fi
if [ -n "$CLAUDE" ] && [ -z "${AI_WORKER_SKIP_HELPERS:-}" ]; then STEPS="$STEPS page"; fi
if [ -n "$WANTS_LOCATE" ]; then STEPS="$STEPS locate"; fi
echo "@@steps $STEPS"

echo "@@step name"
if [ -f ASK-NAME ] && ! grep -q '"name"' "$USER_FILE" 2>/dev/null; then
  name=$(printf '%s' "${AI_WORKER_NAME:-}" | tr '[:cntrl:]' ' ' | tr -d '"\\')
  if [ -z "${name//[[:space:]]/}" ]; then
    say "No full name was given." "Chưa có họ tên."
    fail
  fi
  # Email: of the signed-in account; the one typed in the app only when not signed in. A wrong shape is dropped, the office picks it up later
  # Email: của tài khoản đang đăng nhập; email gõ trong app chỉ dùng khi chưa đăng nhập. Sai dạng thì bỏ, văn phòng tự nhận sau
  account=$(signed_in_email)
  if [ -z "$account" ]; then
    account=$(printf '%s' "${AI_WORKER_ACCOUNT:-}" | tr -d '[:space:]"\\' | tr '[:upper:]' '[:lower:]')
    [[ "$account" =~ ^[^@]+@[^@]+\.[^@]+$ ]] || account=""
  fi
  mkdir -p "$(dirname "$USER_FILE")"
  printf '{"name": "%s", "account": "%s"}\n' "$name" "$account" > "$USER_FILE"
  say "Saved. You can edit it later at: $USER_FILE" "Đã lưu. Sửa sau ở: $USER_FILE"
fi
# The language goes into user.json (the plugin reads it); other fields stay as they are
# Ngôn ngữ ghi vào user.json (plugin đọc trường này); các trường khác giữ nguyên
mkdir -p "$(dirname "$USER_FILE")"
if [ -s "$USER_FILE" ]; then
  L="$AI_WORKER_LANG" perl -0pi -e 's/,\s*"language"\s*:\s*"[^"]*"//; s/"language"\s*:\s*"[^"]*"\s*,?\s*//; if (/^\s*\{\s*\}\s*$/) { $_ = "{\"language\": \"$ENV{L}\"}\n" } else { s/\s*\}\s*$/, "language": "$ENV{L}"}\n/ }' "$USER_FILE" || true
else
  printf '{"language": "%s"}\n' "$AI_WORKER_LANG" > "$USER_FILE"
fi

echo "@@step copy"
say "Copying the plugin to $INSTALL_DIR ..." "Chép plugin vào $INSTALL_DIR ..."
rm -rf "$INSTALL_DIR" && mkdir -p "$INSTALL_DIR" && cp -R .claude-plugin ai-worker "$INSTALL_DIR/" || fail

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

echo "@@step register"
RESULT=ok
if [ -z "$CLAUDE" ]; then
  # The Claude app without the claude command: the app shows two commands to paste in the Code tab, as INSTALL-Mac.command does
  # Có app Claude nhưng chưa có lệnh claude: app hiện hai lệnh để dán vào tab Code, như INSTALL-Mac.command
  CMD="/plugin marketplace add $INSTALL_DIR"
  case "$INSTALL_DIR" in *" "*) CMD="/plugin marketplace add \"$INSTALL_DIR\"" ;; esac
  echo "@@manual $CMD"
  echo "@@manual /plugin install ai-worker@ai-worker"
  RESULT=manual
else
  say "Registering and installing the plugin ..." "Đăng ký và cài plugin ..."
  "$CLAUDE" plugin marketplace add "$INSTALL_DIR" < /dev/null || "$CLAUDE" plugin marketplace update ai-worker < /dev/null
  "$CLAUDE" plugin install ai-worker@ai-worker < /dev/null || fail
fi

case " $STEPS " in
  *" helpers "*)
    echo "@@step helpers"
    # Sign-in to ChatGPT is left to a button on the last screen, so a browser left open never holds up the install
    # Đăng nhập ChatGPT để cho một nút ở màn hình cuối, để trình duyệt bỏ dở không giữ chân việc cài
    AI_WORKER_CODEX="${AI_WORKER_CODEX:-y}" AI_WORKER_GEMMA="${AI_WORKER_GEMMA:-y}" AI_WORKER_GEMINI="${AI_WORKER_GEMINI:-n}" AI_WORKER_CODEX_LOGIN=n \
      bash helpers.sh < /dev/null || true
    CODEX=$(command -v codex 2>/dev/null || true)
    [ -z "$CODEX" ] && [ -x "$HOME/.local/bin/codex" ] && CODEX="$HOME/.local/bin/codex"
    if [ "${AI_WORKER_CODEX:-y}" != n ] && [ -n "$CODEX" ] && ! "$CODEX" login status >/dev/null 2>&1; then echo "@@codex-login $CODEX"; fi
    ;;
esac

case " $STEPS " in
  *" page "*)
    echo "@@step page"
    # The plugin copies the office page only at the first session, so put the same files there now (as INSTALL-Mac.command does)
    # Plugin chỉ chép trang văn phòng ở phiên đầu tiên, nên chép sẵn đúng các file đó ngay (như INSTALL-Mac.command)
    if mkdir -p "$WEB_DIR" 2>/dev/null; then
      for f in index.html i18n.js index.vi.js ops.vi.js ops.js ops.css ops3d.js three.js three.LICENSE; do
        cp "$INSTALL_DIR/ai-worker/web/$f" "$WEB_DIR/" 2>/dev/null || true
      done
      [ -f "$WEB_DIR/config.js" ] || cp "$INSTALL_DIR/ai-worker/web/config.js" "$WEB_DIR/" 2>/dev/null || true
      if [ -f "$WEB_DIR/index.html" ]; then echo "@@page $WEB_DIR/index.html"; fi
    fi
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
