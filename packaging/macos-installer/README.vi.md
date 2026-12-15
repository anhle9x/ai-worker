# Bộ cài có cửa sổ cho Mac

English: [README.md](README.md).

`Install AI Worker.app` cài plugin AI Worker trên Mac mà không cần cửa sổ Terminal. App làm đúng các bước của `packaging/INSTALL-Mac.command`, theo thứ tự:

1. **Giới thiệu**: sẽ cài những gì; gói cho nhóm còn ghi rõ chỉ số liệu sử dụng được gửi lên bảng nhóm. Màn hình đầu có nút chuyển English / Tiếng Việt.
2. **AI Lead**: chọn Claude Code (Khuyến nghị), Codex hoặc Cursor. Lead còn thiếu thì cài được: Claude (app chính thức của Anthropic, có kiểm chữ ký), Codex (bộ cài chính thức của OpenAI) hoặc Cursor (tải từ cursor.com; chữ ký phải là của Anysphere). Claude chưa đăng nhập: bấm **Mở app Claude**, app tự kiểm lại sau mỗi vài giây; **Để sau** thì đi tiếp.
3. **Tài khoản** (gói cho nhóm, khi `user.json` chưa có tên): email lấy từ tài khoản của Lead nên không phải gõ. **Tên hiển thị** được điền sẵn bằng họ tên đầy đủ của tài khoản máy (không bao giờ là tên máy).
4. **Trợ lý phụ**: danh sách tuỳ Lead. ChatGPT (Codex CLI, đánh dấu sẵn), Gemma (đánh dấu sẵn; chỉ cài trên máy đủ mạnh, cùng quy tắc với `helpers.sh`), Gemini (không đánh dấu). Với Codex hoặc Cursor làm Lead, giao việc cho trợ lý sẽ có ở bản sau.
5. **Cài đặt**: mỗi bước một dòng, có thanh tiến trình và nhật ký **Chi tiết**. Bước cuối thêm công cụ viết code (Node.js, MCP Playwright, MCP Chrome DevTools) vào Lead, trừ khi nhóm đã tắt bằng `"devTools": false`. Gói cho nhóm còn nối Codex và Cursor có trên máy Mac với bảng nhóm.
6. **Vị trí** (chỉ gói cho nhóm có `"sharing": {"locate": true}`): cài app định vị lấy từ `packaging/locate-mac/build/`, rồi một nút mở **System Settings > Privacy & Security > Location Services** (bật nó, và bật Wi-Fi: không cần kết nối), và nút **Cho phép định vị** chạy app một lần (`open -W -n <app> --args <file>`) để macOS hỏi. Màn hình báo đã tìm được tỉnh, bị từ chối, hay chưa tìm được vị trí. Có thể bỏ qua.
7. **Hoàn tất**: dòng tick cuối là dòng skill ("Đã cài skill, ví dụ /make-skill, /qa-test, /draw-flow. Gõ / trong <Lead> để xem hết."); hoặc các lệnh để dán vào tab Code khi máy có app Claude mà không có lệnh `claude`; hoặc báo lỗi kèm nhật ký mở sẵn. Ô **Mở trang Phiên của tôi khi đóng** (bật sẵn) mở trang Phiên của tôi khi cửa sổ đóng. Với Codex hay Cursor đã nối, màn hình nói cách tắt (`bash ~/.local/share/ai-worker/connector/install.sh --uninstall`); Codex vẫn cần tin cậy hook một lần bằng `/hooks`.

Ngôn ngữ ban đầu theo máy Mac (tiếng Việt hoặc tiếng Anh) và nút chuyển ở màn hình đầu đổi được; `AI_WORKER_LANG=en|vi` thắng ngôn ngữ của máy.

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
| `StepLines.swift` | đọc các dòng `@@` của `install-steps.sh` thành trạng thái của màn Cài đặt và Xong; chỉ dùng Foundation, nên `tests/setup-window` chạy được nó khi không có cửa sổ ([../../docs/SETUP-WINDOW.vi.md](../../docs/SETUP-WINDOW.vi.md)) |
| `../install-steps.sh` (trong `packaging/`) | các bước, không hỏi gì: `probe`, `desktop`, `cursor`, `codex`, `claude-code`, `install`; báo cho cửa sổ bằng các dòng `@@`; các bộ cài Terminal dùng chung |
| `../setup-strings.vi.json` (trong `packaging/`) | chữ tiếng Việt của cửa sổ, khoá là chữ tiếng Anh; cửa sổ Windows và Ubuntu dùng chung file này ([../../docs/SETUP-WINDOW.vi.md](../../docs/SETUP-WINDOW.vi.md)) |
| `../setup-ui/`, `../setup-shell-lock.json` | các trang của cửa sổ mới và vỏ đã ghim để hiện chúng: khi đã ghim vỏ, vỏ thành `Installer` còn cửa sổ Swift này thành `Installer-classic` (`AIW_SETUP_WINDOW=classic`) ([../../docs/SETUP-WINDOW.vi.md](../../docs/SETUP-WINDOW.vi.md)) |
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

Bộ kiểm chạy `packaging/install-steps.sh` với `claude`, `codex` và Cursor giả cùng một HOME dùng xong bỏ: Claude, Codex và Cursor làm Lead, cài gói cho nhóm, cài lần hai, thiếu họ tên, cài plugin hỏng, máy không có lệnh `claude`, và app định vị khi công tắc bật và tắt. Còn cửa sổ thì kiểm bằng tay: đóng gói trên Mac, mở app, đi qua từng màn hình.

## Chưa có

- Gỡ cài đặt: như trước, `claude plugin uninstall ai-worker@ai-worker`, `claude plugin marketplace remove ai-worker`, rồi xoá `~/claude-plugins-ai-worker`.
