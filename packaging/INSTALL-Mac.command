#!/bin/bash
# Install AI Worker on macOS in a Terminal. Double-click this file to run it. The window installer is the .dmg; this file asks the same questions as lines.
# Cài AI Worker trên macOS trong Terminal. Bấm đúp file này để chạy. Bộ cài có cửa sổ là file .dmg; file này hỏi đúng các câu đó dưới dạng dòng chữ.
cd "$(dirname "$0")" || exit 1
# The helper files and the plugin sit in setup/, so only the installers show at the top of the zip
# File phụ và plugin nằm trong setup/, để ngoài cùng của zip chỉ còn các file cài
[ -d setup ] && cd setup
[ -f ./lang.sh ] && [ -f ./ask-install.sh ] || { echo "Files are missing in the setup folder: unzip the whole zip file and run again. / Thiếu file trong thư mục setup: giải nén cả file zip rồi chạy lại."; read -r -p "Press Enter / Nhấn Enter..." _; exit 1; } # i18n-allow
# Language: AI_WORKER_LANG (en or vi) wins, else the macOS language, else English. LANG may not show the macOS language, so ask macOS first.
# Ngôn ngữ: AI_WORKER_LANG (en hoặc vi) thắng, không có thì lấy ngôn ngữ macOS, không có nữa thì tiếng Anh. LANG có thể không phản ánh ngôn ngữ macOS nên hỏi macOS trước.
if [ -z "${AI_WORKER_LANG:-}" ]; then
  MAC_LANG=$(defaults read -g AppleLanguages 2>/dev/null | sed -n 2p | tr -d ' ",' || true)
  [ -z "$MAC_LANG" ] || export AI_WORKER_LANG="$MAC_LANG"
fi
. ./lang.sh
bash ./ask-install.sh
RESULT=$?
PAUSE_MSG=$(say "Press Enter to close..." "Nhấn Enter để đóng...") # i18n-allow
read -r -p "$PAUSE_MSG" _ || true
exit "$RESULT"
