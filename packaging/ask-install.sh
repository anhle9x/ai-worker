#!/bin/bash
# The questions of the AI Worker install in a Terminal (INSTALL-Mac.command and INSTALL-Linux.sh run it from setup/), then the install itself
# through install-steps.sh: the same screens as the Mac installer app, as lines. Answers come from the keyboard; tests pipe them in.
# Các câu hỏi của bộ cài AI Worker trong Terminal (INSTALL-Mac.command và INSTALL-Linux.sh chạy nó từ setup/), rồi tới việc cài
# qua install-steps.sh: cùng các màn của app cài cho Mac, dưới dạng dòng chữ. Câu trả lời lấy từ bàn phím; test đưa vào qua ống.
set -u
cd "$(dirname "$0")" || exit 1
[ -f ./lang.sh ] || { echo "lang.sh is missing next to ask-install.sh: unzip the whole zip file and run again."; exit 1; }
. ./lang.sh

OS=linux
[ "$(uname -s)" = Darwin ] && OS=mac
LOG="$HOME/.local/share/ai-worker/install.log"
YES_HINT=$(say "(Enter = yes, n = no)" "(Enter = có, n = không)") # i18n-allow
NO_HINT=$(say "(y = yes, Enter = no)" "(y = có, Enter = không)") # i18n-allow
# One answer. When the input has ended (a test, or nobody at the keyboard) it fails: then a yes-or-no question counts as no,
# so nothing is downloaded without a person there
# Một câu trả lời. Khi hết đầu vào (test, hay không có ai ở bàn phím) thì báo lỗi: lúc đó câu hỏi có/không tính là không,
# để không có gì được tải về khi không có người
ask() { local reply=""; read -r -p "$1" reply || { echo; return 1; }; printf '%s' "$reply"; }
# On a Linux desktop with zenity (Ubuntu has it), a question opens as a window; the Terminal stays for the progress lines.
# Without a desktop, without zenity, with input from a pipe (tests) or with AI_WORKER_NO_WINDOW=1: the text questions.
# Trên máy Linux có màn hình và zenity (Ubuntu có sẵn), câu hỏi mở thành cửa sổ; Terminal vẫn để hiện tiến trình.
# Không có màn hình, không có zenity, đầu vào đưa qua ống (test) hay AI_WORKER_NO_WINDOW=1: hỏi bằng chữ.
GUI=""
if [ "$OS" = linux ] && [ "${AI_WORKER_NO_WINDOW:-}" != 1 ] && [ -t 0 ] && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; } && command -v zenity >/dev/null 2>&1; then GUI=1; fi
TITLE=$(say "Install AI Worker" "Cài AI Worker") # i18n-allow
YES=$(say "Yes" "Có"); NO=$(say "No" "Không") # i18n-allow
# The window was closed (Cancel) at a question that has no "No": stop, nothing is installed yet
# Cửa sổ bị đóng (Huỷ) ở câu hỏi không có nút "Không": dừng, chưa cài gì
gui_quit() { say "Install cancelled: nothing was installed." "Đã huỷ cài: chưa cài gì."; exit 1; } # i18n-allow
yes_to() {
  if [ -n "$GUI" ]; then zenity --question --no-markup --title "$TITLE" --text "$1" --ok-label "$YES" --cancel-label "$NO" --width 460 2>/dev/null; return; fi
  local r; r=$(ask "$1 $YES_HINT ") || return 1; case "$r" in n* | N* | k* | K*) return 1 ;; *) return 0 ;; esac
}
no_to() {
  if [ -n "$GUI" ]; then zenity --question --no-markup --default-cancel --title "$TITLE" --text "$1" --ok-label "$YES" --cancel-label "$NO" --width 460 2>/dev/null; return; fi
  local r; r=$(ask "$1 $NO_HINT ") || return 1; case "$r" in y* | Y* | c* | C*) return 0 ;; *) return 1 ;; esac
}
# A message with only an OK button
# Thông báo chỉ có nút OK
gui_info() { zenity --info --no-markup --title "$TITLE" --text "$1" --width 460 2>/dev/null || true; }

# What install-steps.sh found on this computer, as variables named P_<key>
# Những gì install-steps.sh tìm thấy trên máy, thành các biến tên P_<khoá>
probe() {
  local key value
  for key in claude app account codex codexin codexaccount cursor cursoraccount fullname login askname hasname board devtools skiphelpers locate; do
    eval "P_$key=''"
  done
  while IFS='=' read -r key value; do
    case "$key" in claude | app | account | codex | codexin | codexaccount | cursor | cursoraccount | fullname | login | askname | hasname | board | devtools | skiphelpers | locate)
      printf -v "P_$key" '%s' "$value" ;;
    esac
  done < <(bash ./install-steps.sh probe)
}
claude_here() { [ -n "$P_claude" ] || [ -n "$P_app" ]; }
lead_name() { case "$1" in codex) echo Codex ;; cursor) echo Cursor ;; *) echo "Claude Code" ;; esac; }
service_of() { case "$1" in codex) echo ChatGPT ;; cursor) echo Cursor ;; *) echo Claude ;; esac; }
lead_account() { case "$1" in codex) [ -n "$P_codexin" ] && echo "$P_codexaccount" ;; cursor) echo "$P_cursoraccount" ;; *) echo "$P_account" ;; esac; }
open_url() { if [ "$OS" = mac ]; then open "$1" 2>/dev/null; else xdg-open "$1" >/dev/null 2>&1; fi; }
# On Linux the My sessions page goes over http://127.0.0.1 (serve.py next to it): Ubuntu's snap Firefox may not read the hidden folder
# Trên Linux trang Phiên của tôi đi qua http://127.0.0.1 (serve.py nằm cạnh nó): Firefox bản snap của Ubuntu không được đọc thư mục ẩn
open_page() {
  if [ "$OS" = linux ] && [ -f "${1%/*}/serve.py" ] && command -v python3 >/dev/null 2>&1; then
    u=$(python3 "${1%/*}/serve.py" 2>/dev/null) || u=""
    case "$u" in http://127.0.0.1:*/index.html) open_url "$u" && return 0 ;; esac
  fi
  open_url "$1"
}

say "== Installing AI Worker ==" "== Cài AI Worker =="
probe

# ---- the AI Lead ----
# ---- AI Lead ----
state_claude() {
  if [ -n "$P_account" ]; then say "signed in $P_account" "đã đăng nhập $P_account" # i18n-allow
  elif claude_here; then say "not signed in" "chưa đăng nhập" # i18n-allow
  else say "not installed" "chưa cài"; fi # i18n-allow
}
state_tool() { if [ -n "$1" ]; then say "installed" "đã cài"; else say "not installed" "chưa cài"; fi; } # i18n-allow

# Claude chosen but not signed in: open the Claude app (or the browser), then look again every few seconds until signed in or Enter
# Đã chọn Claude mà chưa đăng nhập: mở app Claude (hoặc trình duyệt), rồi xem lại vài giây một lần cho tới khi đăng nhập xong hay nhấn Enter
claude_sign_in() {
  if [ -n "$P_app" ] && [ "$OS" = mac ]; then
    open -a Claude 2>/dev/null || true
    say "The Claude app is open: sign in there. The installer notices by itself; press Enter to go on without waiting." "App Claude đã mở: đăng nhập ở đó. Bộ cài tự nhận khi xong; nhấn Enter để đi tiếp không chờ."
  elif [ -n "$P_claude" ]; then
    "$P_claude" auth login --claudeai < /dev/null > /dev/null 2>&1 &
    say "The browser opens Claude's sign-in page: sign in there. The installer notices by itself; press Enter to go on without waiting." "Trình duyệt mở trang đăng nhập Claude: đăng nhập ở đó. Bộ cài tự nhận khi xong; nhấn Enter để đi tiếp không chờ."
  fi
  local i=1
  if [ -n "$GUI" ]; then
    # a moving bar that closes by itself once signed in; Cancel goes on without waiting
    # thanh chạy tự đóng khi đã đăng nhập; Huỷ là đi tiếp không chờ
    for i in $(seq 1 100); do
      echo "# $(say "Waiting for you to sign in…" "Đang chờ bạn đăng nhập…")" || break # i18n-allow
      probe
      [ -n "$P_account" ] && break
      sleep 3
    done | zenity --progress --pulsate --auto-close --title "$TITLE" --width 420 2>/dev/null || true
    i=101
  fi
  for i in $(seq "$i" 100); do
    if read -r -t 3 _; then break; fi
    # no keyboard at all (input ended): do not wait
    # không có bàn phím (hết đầu vào): không chờ
    [ -t 0 ] || break
    probe
    [ -n "$P_account" ] && break
  done
  probe
  if [ -n "$P_account" ]; then say "Claude is signed in: $P_account" "Claude đã đăng nhập: $P_account"; fi # i18n-allow
}

LEAD=""
TRIES=0
while [ -z "$LEAD" ]; do
  TRIES=$((TRIES + 1))
  # the chosen Lead could not be set up twice in a row: say how to get it, and stop
  # Lead đã chọn hai lần liền chưa cài được: nói cách lấy nó, rồi dừng
  if [ "$TRIES" -gt 2 ]; then
    say "No AI Lead is ready on this computer. Install Claude Code (https://claude.com/claude-code), Codex or Cursor, sign in, then run this again." \
      "Máy chưa có AI Lead nào sẵn sàng. Cài Claude Code (https://claude.com/claude-code), Codex hoặc Cursor, đăng nhập, rồi chạy lại file này." # i18n-allow
    exit 1
  fi
  echo
  say "Found on this computer: Claude Code ($(state_claude)), Codex ($(state_tool "$P_codex")), Cursor ($(state_tool "$P_cursor"))" \
    "Đã dò trên máy: Claude Code ($(state_claude)), Codex ($(state_tool "$P_codex")), Cursor ($(state_tool "$P_cursor"))" # i18n-allow
  echo
  if [ -n "$GUI" ]; then
    LEAD_Q=$(say "Choose the AI Lead: where you chat and give work. It hands side jobs to the helpers." "Chọn AI Lead: nơi bạn trò chuyện và giao việc. Gặp việc phụ, nó tự chia cho các trợ lý.") # i18n-allow
    CLAUDE_ROW="$(say "recommended" "khuyến nghị"), $(state_claude)" # i18n-allow
    choice=$(zenity --list --radiolist --title "$TITLE" --width 520 --height 400 --text "$LEAD_Q" \
      --column "" --column "" --column "AI Lead" --column "" --hide-column 2 --print-column 2 \
      TRUE 1 "Claude Code" "$CLAUDE_ROW" \
      FALSE 2 "Codex" "$(state_tool "$P_codex")" FALSE 3 "Cursor" "$(state_tool "$P_cursor")" 2>/dev/null) || gui_quit # i18n-allow
  else
  say "Choose the AI Lead (where you chat and give work; it hands side jobs to the helpers):" "Chọn AI Lead (nơi bạn trò chuyện và giao việc; nó chia việc phụ cho các trợ lý):"
  say "  1) Claude Code (recommended)" "  1) Claude Code (khuyến nghị)"
  echo "  2) Codex"
  echo "  3) Cursor"
    choice=$(ask "$(say "Choose [1]: " "Chọn [1]: ")" || true) # i18n-allow
  fi
  case "$choice" in
    2) pick=codex ;;
    3) pick=cursor ;;
    *) pick=claude ;;
  esac
  case "$pick" in
    claude)
      if ! claude_here; then
        if [ "$OS" = mac ]; then
          if yes_to "$(say "Claude is not on this computer. Download Anthropic's official app and check its signature before installing? Installing means you accept Anthropic's terms." "Máy chưa có Claude. Tải bản chính thức của Anthropic và kiểm chữ ký trước khi cài? Cài nghĩa là bạn đồng ý điều khoản của Anthropic.")"; then # i18n-allow
            bash ./install-steps.sh desktop || true
          fi
        elif yes_to "$(say "Claude Code is not on this computer. Install Anthropic's official version?" "Máy chưa có Claude Code. Cài bản chính thức của Anthropic?")"; then # i18n-allow
          bash ./install-steps.sh claude-code || true
        fi
        probe
        claude_here || continue
      fi
      if [ -z "$P_account" ]; then
        if yes_to "$(say "Claude is not signed in. Sign in now?" "Claude chưa đăng nhập. Đăng nhập ngay?")"; then claude_sign_in; fi # i18n-allow
      fi
      LEAD=claude
      ;;
    codex)
      if [ -z "$P_codex" ]; then
        if yes_to "$(say "Codex is not on this computer. Install it with OpenAI's official installer?" "Máy chưa có Codex. Cài bằng bộ cài chính thức của OpenAI?")"; then # i18n-allow
          bash ./install-steps.sh codex || true
          probe
        fi
        [ -n "$P_codex" ] || continue
      fi
      LEAD=codex
      ;;
    cursor)
      if [ -z "$P_cursor" ]; then
        if [ "$OS" = mac ] && yes_to "$(say "Cursor is not on this computer. Download the official app from cursor.com and check its signature before installing?" "Máy chưa có Cursor. Tải bản chính thức từ cursor.com và kiểm chữ ký trước khi cài?")"; then # i18n-allow
          bash ./install-steps.sh cursor || true
          probe
        fi
        if [ -z "$P_cursor" ]; then
          say "Download Cursor at https://cursor.com/download and install it." "Tải Cursor tại https://cursor.com/download rồi cài."
          open_url https://cursor.com/download
          if [ -n "$GUI" ]; then gui_info "$(say "Download Cursor at https://cursor.com/download and install it. When it is installed, click OK to look again." "Tải Cursor tại https://cursor.com/download rồi cài. Cài xong thì bấm OK để kiểm lại.")" # i18n-allow
          else ask "$(say "When it is installed, press Enter to look again: " "Cài xong thì nhấn Enter để kiểm lại: ")" > /dev/null || true; fi # i18n-allow
          probe
        fi
        [ -n "$P_cursor" ] || continue
      fi
      LEAD=cursor
      ;;
  esac
done
LEAD_NAME=$(lead_name "$LEAD")

# ---- the account and the display name (team package, no name yet) ----
# ---- tài khoản và tên hiển thị (gói của nhóm, chưa có tên) ----
NAME=""
if [ -n "$P_askname" ] && [ -z "$P_hasname" ]; then
  echo
  SERVICE=$(service_of "$LEAD")
  ACCOUNT=$(lead_account "$LEAD")
  if [ -n "$ACCOUNT" ]; then
    say "$SERVICE account: $ACCOUNT ✓" "Tài khoản $SERVICE: $ACCOUNT ✓"
  else
    say "$SERVICE account: picked up by itself when you sign in to $SERVICE" "Tài khoản $SERVICE: tự lấy khi bạn đăng nhập $SERVICE"
  fi
  # the full name of the computer's account, never the computer's name; Enter keeps it
  # tên đầy đủ của tài khoản máy, không bao giờ là tên máy tính; Enter là giữ
  DEFAULT="${P_fullname:-$P_login}"
  if [ -n "$GUI" ]; then
    while [ -z "${NAME//[[:space:]]/}" ]; do
      NAME=$(zenity --entry --title "$TITLE" --width 420 --entry-text "$DEFAULT" \
        --text "$(say "Display name: your full name, as your team knows you. Only numbers (sessions, tokens, cost) go to the team board." "Tên hiển thị: họ tên đầy đủ, như cả nhóm vẫn gọi bạn. Chỉ gửi số liệu (số phiên, token, chi phí) lên bảng nhóm.")" 2>/dev/null) || gui_quit # i18n-allow
    done
  fi
  while [ -z "${NAME//[[:space:]]/}" ]; do
    if [ -n "$DEFAULT" ]; then
      NAME=$(ask "$(say "Display name [$DEFAULT]: " "Tên hiển thị [$DEFAULT]: ")" || true) # i18n-allow
      [ -n "$NAME" ] || NAME="$DEFAULT"
    else
      # the input has ended with no name: the install cannot go on without one
      # hết đầu vào mà chưa có tên: không có tên thì không cài tiếp được
      NAME=$(ask "$(say "Display name: " "Tên hiển thị: ")") || break # i18n-allow
    fi
  done
fi

# ---- the helpers ----
# ---- trợ lý ----
H_CODEX=y H_GEMMA=y H_GEMINI=n
if [ -z "$P_skiphelpers" ] && [ -n "$GUI" ]; then
  # one window with a tick per helper; Claude Code as a helper is not asked: it is added whenever it is on this computer
  # một cửa sổ, mỗi trợ lý một ô tích; Claude Code làm trợ lý không cần hỏi: có trên máy là được thêm
  rows=()
  [ "$LEAD" != codex ] && rows+=(TRUE codex "ChatGPT (Codex)" "$(say "Reviews code and finds bugs" "Review code, tìm lỗi")") # i18n-allow
  rows+=(TRUE gemma "$(say "Gemma (runs on this computer)" "Gemma (chạy ngay trên máy)")" "$(say "Sensitive data stays here; about 17 GB" "Dữ liệu nhạy cảm không ra khỏi máy; khoảng 17 GB")") # i18n-allow
  rows+=(FALSE gemini "Gemini (Antigravity)" "$(say "Web research, your own Google account" "Tra cứu web, tài khoản Google cá nhân")") # i18n-allow
  HELP_Q=$(say "Helpers for Lead $LEAD_NAME: it keeps the main work and hands side jobs to the helpers you tick." "Trợ lý cho Lead $LEAD_NAME: nó giữ phần việc chính và giao việc phụ cho các trợ lý bạn tích.") # i18n-allow
  HELP_COL=$(say "Helper" "Trợ lý") # i18n-allow
  picked=$(zenity --list --checklist --title "$TITLE" --width 600 --height 400 --separator " " --text "$HELP_Q" \
    --column "" --column "" --column "$HELP_COL" --column "" --hide-column 2 --print-column 2 "${rows[@]}" 2>/dev/null) || gui_quit
  case " $picked " in *" codex "*) ;; *) [ "$LEAD" != codex ] && H_CODEX=n ;; esac
  case " $picked " in *" gemma "*) ;; *) H_GEMMA=n ;; esac
  case " $picked " in *" gemini "*) H_GEMINI=y ;; esac
elif [ -z "$P_skiphelpers" ]; then
  echo
  if [ "$LEAD" != codex ]; then
    yes_to "$(say "ChatGPT (Codex) as a helper for Lead $LEAD_NAME?" "ChatGPT (Codex) làm trợ lý cho Lead $LEAD_NAME?")" || H_CODEX=n # i18n-allow
  fi
  if [ "$LEAD" != claude ]; then
    yes_to "$(say "Claude Code as a helper for Lead $LEAD_NAME?" "Claude Code làm trợ lý cho Lead $LEAD_NAME?")" || true # i18n-allow
  fi
  yes_to "$(say "Gemma (runs on this computer, about 17 GB) as a helper for Lead $LEAD_NAME?" "Gemma (chạy trên máy, khoảng 17 GB) làm trợ lý cho Lead $LEAD_NAME?")" || H_GEMMA=n # i18n-allow
  no_to "$(say "Gemini (Antigravity, web research) as a helper for Lead $LEAD_NAME?" "Gemini (Antigravity, tra cứu web) làm trợ lý cho Lead $LEAD_NAME?")" && H_GEMINI=y # i18n-allow
fi

# ---- the install ----
# ---- cài ----
label() {
  case "$1" in
    lead) say "AI Worker for $LEAD_NAME" "AI Worker cho $LEAD_NAME" ;;
    skills) say "Skills" "Bộ skill" ;; # i18n-allow
    helpers) say "Helper assistants" "Trợ lý phụ" ;; # i18n-allow
    board) say "Show the other AI tools on the team board" "Cho các công cụ AI khác hiện lên bảng nhóm" ;; # i18n-allow
    node) echo "Node.js" ;;
    playwright) say "MCP Playwright (web testing)" "MCP Playwright (test web)" ;;
    chromedevtools) say "MCP Chrome DevTools (console, network)" "MCP Chrome DevTools (xem console, mạng)" ;; # i18n-allow
    locate) say "Location app" "App định vị" ;; # i18n-allow
    menubar) say "Menu bar app (Share my screen)" "App thanh menu (Chia sẻ màn hình)" ;; # i18n-allow
    viewer) say "Remote support (asks for the admin password)" "Hỗ trợ từ xa (hỏi mật khẩu quản trị)" ;; # i18n-allow
  esac
}
echo
say "== Installing ==" "== Đang cài =="
mkdir -p "$(dirname "$LOG")"
: > "$LOG"
NOTES=() MANUAL=() PAGE="" CODEX_LOGIN="" LOCATE="" SKILLS=0 BOARD="" RESULT=fail STEPS="" CURRENT=""
finish_step() { if [ -n "$CURRENT" ] && [ -n "$(label "$CURRENT")" ]; then printf '  ✓ %s\n' "$(label "$CURRENT")"; fi; CURRENT=""; }
while IFS= read -r line; do
  case "$line" in
    "@@steps "*) STEPS="${line#@@steps }" ;;
    "@@step "*)
      finish_step
      CURRENT="${line#@@step }"
      # the step running now, on a line the tick then writes over (only in a real Terminal)
      # bước đang chạy, trên một dòng mà dấu tích sau đó ghi đè (chỉ trong Terminal thật)
      if [ -t 1 ] && [ -n "$(label "$CURRENT")" ]; then printf '  … %s\r' "$(label "$CURRENT")"; fi
      ;;
    "@@note "*) NOTES+=("${line#@@note }") ;;
    "@@manual "*) MANUAL+=("${line#@@manual }") ;;
    "@@page "*) PAGE="${line#@@page }" ;;
    "@@codex-login "*) CODEX_LOGIN="${line#@@codex-login }" ;;
    "@@locate "*) LOCATE="${line#@@locate }" ;;
    "@@skills "*) SKILLS="${line#@@skills }" ;;
    "@@board "*) BOARD="${line#@@board }" ;;
    "@@done "*) RESULT="${line#@@done }" ;;
    *) printf '%s\n' "$line" >> "$LOG" ;;
  esac
done < <(AI_WORKER_LEAD="$LEAD" AI_WORKER_NAME="$NAME" AI_WORKER_CODEX="$H_CODEX" AI_WORKER_GEMMA="$H_GEMMA" AI_WORKER_GEMINI="$H_GEMINI" \
  bash ./install-steps.sh install < /dev/null 2>&1)
[ "$RESULT" = fail ] || finish_step

if [ "$RESULT" = fail ]; then
  echo
  tail -n 15 "$LOG"
  say "The install did not succeed. Take a screenshot of this window and send it to your admin. Full log: $LOG" "Cài chưa thành công. Chụp màn hình cửa sổ này gửi người quản trị. Nhật ký đầy đủ: $LOG"
  exit 1
fi

# The location app (Mac, team package with "locate": true): run it once so macOS shows its Allow box
# App định vị (Mac, gói nhóm có "locate": true): chạy một lần để macOS hiện hộp Allow
if [ -n "$LOCATE" ] && [ "$OS" = mac ]; then
  APP_NAME=$(defaults read "$LOCATE/Contents/Info" CFBundleName 2>/dev/null || basename "$LOCATE" .app)
  echo
  say "== Location for the team map ==" "== Vị trí cho bản đồ của nhóm =="
  say "Your team asks which province this computer is in. $APP_NAME works out only the nearest province, never the exact position." "Nhóm của bạn muốn biết máy này đang ở tỉnh nào. $APP_NAME chỉ tìm tỉnh gần nhất, không bao giờ lấy vị trí chính xác."
  say "Opening Location Services: turn it on, and turn on Wi-Fi (it does not need to connect)." "Đang mở Location Services: bật nó lên, và bật Wi-Fi (không cần kết nối)."
  open "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices" 2>/dev/null || true
  if yes_to "$(say "When done: macOS asks once, in a box named $APP_NAME, click Allow there. Ask now?" "Xong thì macOS sẽ hỏi một lần, trong hộp có tên $APP_NAME: bấm Allow ở hộp đó. Hỏi ngay?")"; then # i18n-allow
    file=$(mktemp)
    open -W -n "$LOCATE" --args "$file" 2>/dev/null || true
    for _ in $(seq 1 35); do [ -s "$file" ] && break; sleep 1; done
    if grep -q "province=" "$file"; then say "Location is on: $APP_NAME found the province." "Đã bật vị trí: $APP_NAME đã tìm được tỉnh." # i18n-allow
    elif grep -q "denied" "$file"; then say "Not allowed. Later: System Settings > Privacy & Security > Location Services, turn on $APP_NAME." "Chưa được cho phép. Để sau: System Settings > Privacy & Security > Location Services, bật $APP_NAME." # i18n-allow
    else say "Could not find the place. Check that Location Services and Wi-Fi are on." "Chưa tìm được vị trí. Kiểm tra Location Services và Wi-Fi đã bật."; fi # i18n-allow
    rm -f "$file"
  else
    say "Later: System Settings > Privacy & Security > Location Services, turn on $APP_NAME." "Để sau: System Settings > Privacy & Security > Location Services, bật $APP_NAME."
  fi
fi

# ---- done ----
# ---- hoàn tất ----
echo
say "== Done ==" "== Hoàn tất =="
if [ "$RESULT" = manual ]; then
  say "This computer has the Claude app but the 'claude' command was not found. Open the Claude app > Code tab, then paste these commands one at a time:" \
    "Máy có app Claude nhưng chưa tìm thấy lệnh 'claude'. Mở app Claude > tab Code, rồi dán lần lượt từng lệnh:" # i18n-allow
  for i in "${!MANUAL[@]}"; do printf '  %s. %s\n' "$((i + 1))" "${MANUAL[$i]}"; done
  say "Then type /reload-plugins, then /me." "Sau đó gõ /reload-plugins, rồi /me."
else
  say "  ✓ AI Worker for $LEAD_NAME" "  ✓ AI Worker cho $LEAD_NAME"
fi
case " $STEPS " in *" helpers "*) say "  ✓ Helper assistants installed" "  ✓ Trợ lý phụ đã cài" ;; esac # i18n-allow
case " $STEPS " in *" node "*) say "  ✓ Coding tools: Node.js, MCP Playwright, MCP Chrome DevTools" "  ✓ Công cụ lập trình: Node.js, MCP Playwright, MCP Chrome DevTools" ;; esac # i18n-allow
if [ -n "$BOARD" ]; then
  say "  ✓ $BOARD now show on the team board (session counts only)" "  ✓ $BOARD đã hiện lên bảng nhóm (chỉ gửi số phiên)"
  case "$BOARD" in *Codex* | *Cursor*) say "    To stop it: bash ~/.local/share/ai-worker/connector/install.sh --uninstall" "    Muốn tắt: bash ~/.local/share/ai-worker/connector/install.sh --uninstall" ;; esac # i18n-allow
fi
if [ "$SKILLS" -gt 0 ] 2>/dev/null; then
  if [ "$LEAD" = claude ]; then
    say "  ✓ Skills installed, such as /make-skill, /qa-test, /draw-flow. Type / in $LEAD_NAME to see them all." "  ✓ Bộ skill đã cài, như /make-skill, /qa-test, /draw-flow. Gõ / trong $LEAD_NAME để xem hết."
  else
    say "  ✓ Skills installed, such as /qa-test, /draw-flow. Type / in $LEAD_NAME to see them all." "  ✓ Bộ skill đã cài, như /qa-test, /draw-flow. Gõ / trong $LEAD_NAME để xem hết."
  fi
fi
for n in ${NOTES[@]+"${NOTES[@]}"}; do printf '  • %s\n' "$n"; done
probe
if [ -z "$P_account" ] && [ "$LEAD" = claude ]; then say "  • Sign in to Claude when you have a moment; AI Worker picks it up by itself" "  • Đăng nhập Claude khi rảnh, AI Worker tự nhận"; fi # i18n-allow
if [ "$LEAD" = cursor ] && [ -z "$P_cursoraccount" ]; then say "  • Sign in to Cursor when you open it the first time" "  • Đăng nhập Cursor khi mở lần đầu"; fi # i18n-allow
if [ -n "$CODEX_LOGIN" ]; then
  if yes_to "$(say "  ChatGPT (Codex) is not signed in. Sign in now in the browser?" "  ChatGPT (Codex) chưa đăng nhập. Đăng nhập ngay trong trình duyệt?")"; then # i18n-allow
    "$CODEX_LOGIN" login || say "  Sign-in not finished. Later: open Terminal and type codex login" "  Đăng nhập chưa xong. Để sau: mở Terminal gõ codex login" # i18n-allow
  else
    say "  Later: open Terminal and type codex login" "  Để sau: mở Terminal gõ codex login"
  fi
fi
echo
if [ "$LEAD" = claude ]; then
  say "Open Claude Code and type /me to see your sessions. If it is already open, type /reload-plugins first." "Mở Claude Code, gõ /me để xem các phiên của bạn. Nếu đang mở sẵn thì gõ /reload-plugins trước."
else
  say "Open $LEAD_NAME as usual." "Mở $LEAD_NAME như bình thường."
fi
if [ -n "$PAGE" ] && yes_to "$(say "Open My sessions in the browser?" "Mở trang Phiên của tôi trong trình duyệt?")"; then # i18n-allow
  open_page "$PAGE" || true
fi
if [ "$OS" = linux ] && ! command -v xdg-open >/dev/null 2>&1; then
  say "Note: xdg-open is missing, so /me cannot open the browser by itself. Install it with: sudo apt install xdg-utils" "Lưu ý: chưa có xdg-open nên /me không tự mở trình duyệt được. Cài bằng: sudo apt install xdg-utils"
fi
exit 0
