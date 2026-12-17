#!/bin/bash
# Makes the spare key for Tunnel updates, once, on a computer of your choice: a Tunnel built after this takes an update signed with it
# as one signed with the Viewer update key, for the day that key is lost or must change (docs/TUNNEL-UPDATES.md). The private half goes
# into the folder you name, protected by a password you type; take it off this computer afterwards (a USB key in a safe, a password
# manager). The public line goes into ~/.ai-worker-keys/tunnel-spare-signers, which packaging/tunnel/spare-signers.sh reads at each build.
# Tạo khoá dự phòng cho bản cập nhật Tunnel, một lần, trên máy bạn chọn: Tunnel dựng sau đó nhận bản cập nhật ký bằng khoá này như ký
# bằng khoá cập nhật Viewer, cho ngày khoá đó bị mất hay phải đổi (docs/TUNNEL-UPDATES.vi.md). Nửa riêng vào thư mục bạn chỉ, có mật
# khẩu do bạn gõ; sau đó mang nó ra khỏi máy này (USB cất trong két, trình quản lý mật khẩu). Dòng công khai vào
# ~/.ai-worker-keys/tunnel-spare-signers, nơi packaging/tunnel/spare-signers.sh đọc ở mỗi lần dựng.
#   bash packaging/make-spare-key.sh <folder>
# Then put the same public line into the Actions variable TUNNEL_SPARE_SIGNERS of the public repository, so the builds there carry it too.
# Sau đó đưa đúng dòng công khai đó vào biến Actions TUNNEL_SPARE_SIGNERS của repo public, để bản dựng ở đó cũng mang nó.
set -euo pipefail
DIR="${1:?usage: make-spare-key.sh <folder for the private key>}"
KEY="$DIR/tunnel-spare"
LIST="$HOME/.ai-worker-keys/tunnel-spare-signers"
[ -e "$KEY" ] && { echo "$KEY already exists: a second spare key is never made over the first" >&2; exit 1; }
mkdir -p "$DIR" "$HOME/.ai-worker-keys"
chmod 700 "$DIR" "$HOME/.ai-worker-keys"
# ssh-keygen asks for the password itself, twice; it is never on the command line or in a file
# ssh-keygen tự hỏi mật khẩu, hai lần; mật khẩu không bao giờ nằm trên dòng lệnh hay trong file
ssh-keygen -t ed25519 -a 100 -C ai-worker-tunnel-spare -f "$KEY"
LINE="ai-worker-tunnel-spare $(cut -d' ' -f1,2 "$KEY.pub")"
if grep -qF "$(cut -d' ' -f2 "$KEY.pub")" "$LIST" 2>/dev/null; then :; else echo "$LINE" >> "$LIST"; fi
TUNNEL_SPARE_SIGNERS="$LINE" bash "$(dirname "$0")/tunnel/spare-signers.sh" > /dev/null
echo
echo "Spare key made: $KEY (private, with your password) and $KEY.pub"
echo "Public line, added to $LIST:"
echo "  $LINE"
echo "Next: put that line into the Actions variable TUNNEL_SPARE_SIGNERS of the public repository,"
echo "then move $KEY off this computer and keep it apart from the Viewer update key."
