#!/bin/bash
# Install AI Worker on Ubuntu/Linux in a Terminal. Run: bash INSTALL-Linux.sh. The .deb package runs this file from its menu entry "Finish AI Worker setup".
# Cài AI Worker trên Ubuntu/Linux trong Terminal. Chạy: bash INSTALL-Linux.sh. Gói .deb chạy file này từ mục menu "Finish AI Worker setup".
cd "$(dirname "$0")" || exit 1
# The helper files and the plugin sit in setup/, so only the installers show at the top of the zip
# File phụ và plugin nằm trong setup/, để ngoài cùng của zip chỉ còn các file cài
[ -d setup ] && cd setup
[ -f ./lang.sh ] && [ -f ./ask-install.sh ] || { echo "Files are missing in the setup folder: unzip the whole zip file and run again. / Thiếu file trong thư mục setup: giải nén cả file zip rồi chạy lại."; exit 1; } # i18n-allow
# Language: AI_WORKER_LANG (en or vi) wins; else the first question, English by default (also when nobody answers)
# Ngôn ngữ: AI_WORKER_LANG (en hoặc vi) thắng; không có thì hỏi ở câu đầu tiên, mặc định tiếng Anh (cả khi không ai trả lời)
if [ -z "${AI_WORKER_LANG:-}" ]; then
  pick=""
  # On a desktop with zenity (Ubuntu has it), the questions open as windows; else they are asked here as text
  # Trên máy có màn hình và zenity (Ubuntu có sẵn), các câu hỏi mở thành cửa sổ; không thì hỏi bằng chữ ở đây
  if [ "$(uname -s)" = Linux ] && [ "${AI_WORKER_NO_WINDOW:-}" != 1 ] && [ -t 0 ] && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; } && command -v zenity >/dev/null 2>&1; then
    LANG_Q="Language / Ngôn ngữ" # i18n-allow
    pick=$(zenity --list --radiolist --title "AI Worker" --text "$LANG_Q" --width 360 --height 220 \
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
