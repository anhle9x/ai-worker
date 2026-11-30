# Bộ cài có cửa sổ cho Mac

English: [README.md](README.md).

`Install AI Worker.app` cài plugin AI Worker trên Mac mà không cần cửa sổ Terminal. App làm đúng các bước của `packaging/INSTALL-Mac.command`, theo thứ tự:

1. **Giới thiệu**: sẽ cài những gì; gói cho nhóm còn ghi rõ chỉ số liệu sử dụng được gửi lên bảng nhóm.
2. **Tài khoản Claude**: kiểm lệnh `claude`, app Claude và tài khoản đang đăng nhập. Chưa có Claude Desktop thì đề nghị cài (`install-desktop.sh`, có kiểm chữ ký của Anthropic). Chưa đăng nhập: có nút mở app Claude; đi tiếp rồi đăng nhập sau cũng được.
3. **Họ tên** (chỉ gói cho nhóm, khi `user.json` chưa có tên): họ tên đầy đủ, và email chỉ khi Claude chưa đăng nhập.
4. **Nhân viên phụ**: ChatGPT (Codex CLI, đánh dấu sẵn), Gemma (đánh dấu sẵn; chỉ cài trên máy đủ mạnh, cùng quy tắc với `helpers.sh`), Gemini (không đánh dấu).
5. **Cài đặt**: mỗi bước một dòng, có thanh tiến trình và nhật ký **Chi tiết**.
6. **Vị trí** (chỉ gói cho nhóm có `"sharing": {"locate": true}`): cài app định vị lấy từ `packaging/locate-mac/build/`, rồi một nút mở **System Settings > Privacy & Security > Location Services** (bật nó, và bật Wi-Fi: không cần kết nối), và nút **Cho phép định vị** chạy app một lần (`open -W -n <app> --args <file>`) để macOS hỏi. Màn hình báo đã tìm được tỉnh, bị từ chối, hay chưa tìm được vị trí. Có thể bỏ qua.
7. **Tóm tắt**: xong; hoặc hai lệnh để dán vào tab Code khi máy có app Claude mà không có lệnh `claude`; hoặc báo lỗi kèm nhật ký mở sẵn. Các nút: **Đăng nhập ChatGPT** (chạy `codex login`, lệnh này mở trình duyệt), **Mở trang văn phòng**.

Ngôn ngữ theo máy Mac (tiếng Việt hoặc tiếng Anh); `AI_WORKER_LANG=en|vi` thắng ngôn ngữ của máy.

## Đóng gói

`packaging/build.sh` dựng app khi chạy trên máy Mac có `swiftc` (Command Line Tools của Apple: `xcode-select --install`). Nó đặt:

- `Install AI Worker.app` ở ngoài cùng file zip, cạnh `INSTALL-Mac.command`;
- riêng app đó trong `dist/AI-Worker-<phiên bản>[-company]-Mac.dmg`.

Trên Linux (CI) zip chỉ có `INSTALL-Mac.command`. `AI_WORKER_NO_MAC_APP=1` bỏ qua app cả trên Mac.

Dựng riêng app từ một thư mục `setup/` do `build.sh` tạo:

```bash
bash packaging/macos-installer/build.sh <thư-mục-setup> <thư-mục-ra> [file.dmg]
```

| File | Làm gì |
|---|---|
| `main.swift` | cửa sổ (SwiftUI), cho macOS 13 trở lên, chip Apple và Intel |
| `install-steps.sh` | các bước, không hỏi gì: `probe`, `desktop`, `install`; báo cho cửa sổ bằng các dòng `@@` |
| `vi.json` | chữ tiếng Việt của cửa sổ, khoá là chữ tiếng Anh |
| `build.sh` | biên dịch, đưa plugin vào trong app, ký, tạo file `.dmg` |

Plugin, `company.json` và `ASK-NAME` nằm **trong** app (`Contents/Resources/setup/`) và được đưa vào trước khi ký. App tải về mà không ký bằng Apple Developer ID sẽ bị macOS chạy từ một thư mục ngẫu nhiên chỉ đọc (App Translocation), nên app không dùng được thư mục `setup/` nằm cạnh nó.

`helpers.sh` nhận các ô đánh dấu của cửa sổ qua `AI_WORKER_CODEX`, `AI_WORKER_GEMMA`, `AI_WORKER_GEMINI` và `AI_WORKER_CODEX_LOGIN` (`y` hoặc `n`). Không có các biến này thì nó vẫn hỏi trong Terminal như trước.

## App định vị

`packaging/build.sh` chép app `.app` duy nhất trong `packaging/locate-mac/build/` vào `setup/locate/` khi `company.json` có `"locate": true`, bằng `ditto`, nên chữ ký giữ nguyên: macOS gắn quyền vị trí với chữ ký đó, app ký lại thì máy nào cũng bị hỏi lại. Chưa dựng app thì gói bỏ qua, kèm lời nhắc. Bộ cài chép app, giữ nguyên tên, vào `~/Library/Application Support/AI Worker/` rồi gỡ cờ tải về. `INSTALL-Mac.command` làm y như vậy trong Terminal (Enter để hiện hộp Allow, `n` để làm sau).

## Chữ ký và Gatekeeper

App ký ad-hoc (chữ ký tạm), giống app thanh menu. Lần đầu mở, macOS báo "Apple could not verify…". Người dùng bấm **Done**, mở **System Settings > Privacy & Security**, kéo xuống, bấm **Open Anyway** cạnh dòng "Install AI Worker", rồi xác nhận. Từ macOS 15, chuột phải > Open không còn cho qua.

Có Apple Developer ID thì đặt `SIGN_IDENTITY` trước khi chạy `packaging/build.sh` để ký bằng nó. Chỉ ký thôi thì vẫn bị cảnh báo: app (hoặc file `.dmg`) còn phải được Apple xác thực (notarize: `xcrun notarytool submit … --wait`, rồi `xcrun stapler staple`). Phần này chưa làm.

## Kiểm thử

```bash
bash tests/macos-installer/test-install-steps.sh
```

Bộ kiểm chạy `install-steps.sh` với lệnh `claude` giả và một HOME dùng xong bỏ: cài gói cho nhóm, cài lần hai, thiếu họ tên, cài plugin hỏng, máy không có lệnh `claude`, và app định vị khi công tắc bật và tắt. Còn cửa sổ thì kiểm bằng tay: đóng gói trên Mac, mở app, đi qua từng màn hình.

## Chưa có

- Gỡ cài đặt: như trước, `claude plugin uninstall ai-worker@ai-worker`, `claude plugin marketplace remove ai-worker`, rồi xoá `~/claude-plugins-ai-worker`.
