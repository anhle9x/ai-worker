# Bộ cài Ubuntu có cửa sổ

Tiếng Anh: [README.md](README.md).

`setup-window.py` là cửa sổ cài của bộ cài Ubuntu cho nhân viên. Nó có cùng các màn, cùng lời và cùng thứ tự với `Install AI Worker.app` trên Mac ([../macos-installer/README.vi.md](../macos-installer/README.vi.md)) và cửa sổ trên Windows (`packaging/install-window.ps1`):

1. **Giới thiệu**, có nút chuyển English / Tiếng Việt.
2. **AI Lead**: Claude Code (Khuyến nghị), Codex hoặc Cursor, mỗi cái kèm tình trạng (đã đăng nhập, chưa cài...). Thiếu Claude Code hay Codex thì cài ngay tại đây bằng bộ cài chính thức; Cursor thì mở trang cursor.com/download, cài xong bấm **Xem lại**. Claude chưa đăng nhập: **Đăng nhập Claude** mở trình duyệt, cửa sổ tự xem lại mỗi 3 giây; **Để sau** là đi tiếp.
3. **Tài khoản** (gói của nhóm, chưa có tên): email của Lead, và tên hiển thị điền sẵn bằng họ tên đầy đủ của tài khoản máy.
4. **Trợ lý AI phụ**: ChatGPT (Codex), Gemma, Gemini, như trên Mac.
5. **Cài đặt**: mỗi bước một dòng, thanh tiến độ và **Chi tiết** chứa nhật ký.
6. **Hoàn tất**: những gì đã cài, các ghi chú, **Đăng nhập ChatGPT**, **Mở trang Phiên của tôi khi đóng**.

Cột trái luôn tối; nửa phải theo giao diện sáng hay tối của Ubuntu, như cửa sổ trên Mac.

## Cần gì

Chỉ những gì Ubuntu 22.04 và 24.04 bản desktop có sẵn: Python 3 và GTK 3 cho Python (`python3-gi`, `gir1.2-gtk-3.0`). Gói `.deb` ghi cần cả hai, nên thiếu thì apt tự mang về. Phần vẽ chỉ dùng widget GTK và CSS: bản 24.04 cài sẵn không có `python3-gi-cairo`.

## Cách chạy

- Gói `.deb` (dựng bằng `packaging/build-plugin-deb.py`) đặt nó vào `/opt/ai-worker/setup/` cùng `setup-strings.vi.json`, từ điển của cả ba cửa sổ cài (Mac, Windows, Ubuntu; [../../docs/SETUP-WINDOW.vi.md](../../docs/SETUP-WINDOW.vi.md)). Chữ mà Mac không bao giờ hiện (cài Claude Code bằng lệnh, tự tải Cursor) cũng nằm trong file đó.
- Mục menu **Finish AI Worker setup** chạy `INSTALL-Linux.sh --window`, không mở Terminal. `INSTALL-Linux.sh` mở cửa sổ khi có màn hình và GTK 3 chạy được; có `--window` mà thiếu GTK thì nó mở một Terminal với các câu hỏi cũ. Tự chạy trong Terminal trên máy có màn hình thì cũng mở cửa sổ. Có `AI_WORKER_NO_WINDOW=1`, không có màn hình, hoặc câu trả lời đưa qua ống (bài kiểm): hỏi bằng chữ như trước (`ask-install.sh`).
- Sau `sudo apt install ./file.deb`, postinst mở cửa sổ cho đúng người đã gõ lệnh. sudo bỏ biến `WAYLAND_DISPLAY`, nên postinst tìm lại nó trong `/run/user/<uid>/`.
- Cửa sổ chạy `install-steps.sh` cạnh nó, đúng như app Mac: `probe` để xem máy có gì, `claude-code` hay `codex` để cài Lead còn thiếu, rồi `install` với câu trả lời trong các biến `AI_WORKER_*`. Dòng bắt đầu bằng `@@` đổi màn hình; các dòng khác vào **Chi tiết**.
- Mật khẩu đi qua hộp của chính Ubuntu (pkexec): hỗ trợ từ xa (`viewer/install-linux.sh`) và Ollama cho Gemma (`helpers.sh` chạy script chính thức qua pkexec khi không có cửa sổ dòng lệnh).

## Bài kiểm

```bash
python3 tests/linux-installer/test_setup_window.py
```

Bài kiểm xét phần logic khi không có màn hình: các trang, các dòng `@@`, câu trả lời đưa cho `install-steps.sh`, mọi chữ tiếng Anh đều có bản tiếng Việt trong `setup-strings.vi.json`, và gói `.deb` mang cửa sổ theo và mở nó mà không cần Terminal.

Bản thân cửa sổ được kiểm bằng tay trên Ubuntu có màn hình: mở **Finish AI Worker setup**, đi qua mọi màn, bằng tiếng Anh và tiếng Việt, giao diện sáng và tối. Muốn xem mà không đụng tới màn hình máy, phần Broadway của GTK vẽ cửa sổ vào trình duyệt:

```bash
broadwayd --address 127.0.0.1 :5 &
GDK_BACKEND=broadway BROADWAY_DISPLAY=:5 python3 /opt/ai-worker/setup/setup-window.py
```

Rồi mở `http://127.0.0.1:8085/`.
