#!/bin/bash
# Install AI Worker on Ubuntu/Linux. Run: bash INSTALL-Linux.sh. The .deb package runs it from its menu entry "Finish AI Worker setup" with --window.
# Cài AI Worker trên Ubuntu/Linux. Chạy: bash INSTALL-Linux.sh. Gói .deb chạy file này từ mục menu "Finish AI Worker setup" kèm --window.
# On a desktop with GTK 3 for Python (Ubuntu has it) it opens the setup window, like the Mac and Windows installers; else it asks in the
# Terminal. --window comes from the menu entry, which has no Terminal: without GTK it opens one, so the questions can still be answered.
# Trên máy có màn hình và GTK 3 cho Python (Ubuntu có sẵn) nó mở cửa sổ cài, như bộ cài Mac và Windows; không thì hỏi trong Terminal.
# --window do mục menu truyền vào, lúc đó không có Terminal: thiếu GTK thì nó tự mở một Terminal, để vẫn trả lời được các câu hỏi.
cd "$(dirname "$0")" || exit 1
SELF="$(pwd)/$(basename "$0")"
WINDOW=""
[ "${1:-}" = --window ] && WINDOW=1
# The helper files and the plugin sit in setup/, so only the installers show at the top of the zip
# File phụ và plugin nằm trong setup/, để ngoài cùng của zip chỉ còn các file cài
[ -d setup ] && cd setup
[ -f ./lang.sh ] && [ -f ./ask-install.sh ] || { echo "Files are missing in the setup folder: unzip the whole zip file and run again. / Thiếu file trong thư mục setup: giải nén cả file zip rồi chạy lại."; exit 1; } # i18n-allow
# The new setup window (setup/ai-worker-setup-linux-<chip> with the pages of setup/ui, docs/SETUP-WINDOW.md), in the .deb only. It needs
# WebKitGTK 4.1 (Ubuntu 24.04 has it; the .deb recommends it). It asks the questions and runs install-steps.sh itself. The GTK window
# below takes over when it is missing, when it cannot start (code 9: no screen), or with AI_WORKER_SETUP_WINDOW=classic.
# Cửa sổ cài mới (setup/ai-worker-setup-linux-<chip> với các trang trong setup/ui, docs/SETUP-WINDOW.vi.md), chỉ có trong gói .deb. Nó cần
# WebKitGTK 4.1 (Ubuntu 24.04 có sẵn; gói .deb đề nghị cài). Nó tự hỏi các câu hỏi và tự chạy install-steps.sh. Cửa sổ GTK bên dưới
# thay vào khi thiếu nó, khi nó không mở được (mã 9: không có màn hình), hoặc khi đặt AI_WORKER_SETUP_WINDOW=classic.
case "$(uname -m)" in x86_64 | amd64) CHIP=amd64 ;; aarch64 | arm64) CHIP=arm64 ;; *) CHIP="" ;; esac
if [ -n "$CHIP" ] && [ -x "./ai-worker-setup-linux-$CHIP" ] && [ -f ./ui/index.html ] && [ "${AI_WORKER_SETUP_WINDOW:-}" != classic ] &&
  [ "${AI_WORKER_NO_WINDOW:-}" != 1 ] && { [ -n "$WINDOW" ] || [ -t 0 ]; } && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; } &&
  { /sbin/ldconfig -p 2>/dev/null || ldconfig -p 2>/dev/null; } | grep -q 'libwebkit2gtk-4\.1\.so\.0'; then
  # WebKitGTK draws a blank page on some virtual machines unless DMA-BUF drawing is off
  # WebKitGTK vẽ trang trắng trên một số máy ảo nếu không tắt cách vẽ DMA-BUF
  WEBKIT_DISABLE_DMABUF_RENDERER="${WEBKIT_DISABLE_DMABUF_RENDERER:-1}" "./ai-worker-setup-linux-$CHIP"
  rc=$?
  # 9: it could not start; 127 or more: a library is missing or it was killed. Then the GTK window below.
  # 9: không mở được; từ 127 trở lên: thiếu thư viện hoặc bị dừng. Khi đó dùng cửa sổ GTK bên dưới.
  [ "$rc" != 9 ] && [ "$rc" -lt 127 ] && exit "$rc"
fi
# The window: not with AI_WORKER_NO_WINDOW=1, not without a screen, and not when answers come through a pipe (tests), as on Windows
# Cửa sổ: không khi có AI_WORKER_NO_WINDOW=1, không khi không có màn hình, và không khi câu trả lời đi qua ống (bài kiểm), như trên Windows
if [ "${AI_WORKER_NO_WINDOW:-}" != 1 ] && { [ -n "$WINDOW" ] || [ -t 0 ]; } && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; } &&
  [ -f ./setup-window.py ] && /usr/bin/python3 -c 'import gi; gi.require_version("Gtk", "3.0"); from gi.repository import Gtk' 2>/dev/null; then
  exec /usr/bin/python3 ./setup-window.py
fi
# From the menu with no GTK: the same questions in a Terminal window
# Mở từ menu mà thiếu GTK: cùng các câu hỏi trong một cửa sổ Terminal
if [ -n "$WINDOW" ] && [ ! -t 0 ]; then
  if command -v gnome-terminal >/dev/null 2>&1; then exec gnome-terminal -- bash "$SELF"; fi
  if command -v x-terminal-emulator >/dev/null 2>&1; then exec x-terminal-emulator -e bash "$SELF"; fi
  exit 1
fi
# Language: AI_WORKER_LANG (en or vi) wins; else the first question, English by default (also when nobody answers)
# Ngôn ngữ: AI_WORKER_LANG (en hoặc vi) thắng; không có thì hỏi ở câu đầu tiên, mặc định tiếng Anh (cả khi không ai trả lời)
if [ -z "${AI_WORKER_LANG:-}" ]; then
  pick=""
  # On a desktop with zenity (Ubuntu has it), the questions open as windows; else they are asked here as text
  # Trên máy có màn hình và zenity (Ubuntu có sẵn), các câu hỏi mở thành cửa sổ; không thì hỏi bằng chữ ở đây
  if [ "$(uname -s)" = Linux ] && [ "${AI_WORKER_NO_WINDOW:-}" != 1 ] && [ -t 0 ] && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; } && command -v zenity >/dev/null 2>&1; then
    LANG_Q="Language / Ngôn ngữ" # i18n-allow
    pick=$(zenity --list --radiolist --title "AI Worker" --text "$LANG_Q" --width 360 --height 320 \
      --column "" --column "" --column "" --hide-column 2 --print-column 2 --hide-header \
      TRUE 1 English FALSE 2 "Tiếng Việt" 2>/dev/null) || { echo "Cancelled."; exit 1; } # i18n-allow
  else
    echo "Language / Ngôn ngữ:  1) English   2) Tiếng Việt" # i18n-allow
    read -r -p "[1]: " pick || true
  fi
  case "$pick" in 2 | v* | V*) export AI_WORKER_LANG=vi ;; *) export AI_WORKER_LANG=en ;; esac
fi
. ./lang.sh
bash ./ask-install.sh
RESULT=$?
# Opened from the menu, the Terminal window closes at the end: wait for Enter, so the last lines can be read
# Mở từ menu thì cửa sổ Terminal đóng khi xong: chờ Enter, để còn đọc được mấy dòng cuối
if [ -t 0 ]; then
  PAUSE_MSG=$(say "Press Enter to close..." "Nhấn Enter để đóng...") # i18n-allow
  read -r -p "$PAUSE_MSG" _ || true
fi
exit "$RESULT"
