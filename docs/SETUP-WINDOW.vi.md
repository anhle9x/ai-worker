# Cửa sổ cài cho nhân viên

Tiếng Anh: [SETUP-WINDOW.md](SETUP-WINDOW.md).

AI Worker có một cửa sổ cài cho nhân viên, được viết ba lần:

| Hệ điều hành | File | Bộ giao diện | Chạy gì |
|---|---|---|---|
| macOS | `packaging/macos-installer/main.swift`, cùng `StepLines.swift` | SwiftUI | `install-steps.sh` bên trong `Install AI Worker.app` |
| Windows | `packaging/install-window.ps1` | Windows Forms (PowerShell) | chạy lại `INSTALL-Windows.bat`, ẩn, với `AI_WORKER_STEPS=1` |
| Ubuntu | `packaging/linux-installer/setup-window.py` | Python 3 + GTK 3 | `install-steps.sh` cạnh nó |

Ba cửa sổ hỏi cùng các câu, hiện cùng các trang theo cùng thứ tự, và đọc cùng các dòng `@@` mà các bước in ra. Trang này ghi những gì cả ba phải thống nhất. Sửa một cửa sổ thì sửa trang này trước, rồi tới hai cửa sổ kia.

## Một cửa sổ cho cả ba: vỏ cài

Ba cửa sổ đang được thay dần, từng hệ một, bằng một cửa sổ chung: một lớp vỏ [Tauri](https://tauri.app) mỏng dựng ở repo công khai riêng, [ai-worker-setup-shell](https://github.com/anhle9x/ai-worker-setup-shell), bao quanh các trang nằm ngay ở đây trong `packaging/setup-ui/` (`index.html`, `style.css`, `logic.js`, `app.js`). Đổi chữ hay đổi trang không cần dựng lại vỏ.

| Phần | Ở đâu | Làm gì |
|---|---|---|
| Vỏ | ai-worker-setup-shell, ghim bằng `packaging/setup-shell-lock.json`, tải bằng `packaging/fetch-setup-shell.sh` có kiểm SHA-256 | là cửa sổ; chạy `install-steps.sh` (`install`, `probe`, `desktop`, `codex`, `cursor`) và các lệnh đăng nhập, đọc các dòng `@@` bằng crate `aiw-steps` của nó (cùng các ca bên dưới), không bao giờ hỏi mật khẩu |
| Trang | `packaging/setup-ui/` | các trang của bảng bên dưới; `logic.js` giữ quy tắc (trang nào hiện, tên bước, nút chính), `app.js` vẽ chúng |
| Chữ | `packaging/setup-strings.vi.json`, chép cạnh các trang | như bên dưới |

Dùng ở đâu: macOS, khi đã ghim vỏ. Khi đó `macos-installer/build.sh` đặt vỏ vào app dưới tên `Installer` và các trang vào `Contents/Resources/ui/`, và giữ cửa sổ Swift dưới tên `Installer-classic`: `AIW_SETUP_WINDOW=classic` mở nó (`open --env AIW_SETUP_WINDOW=classic "Install AI Worker.app"`). Chưa ghim vỏ, hoặc `AIW_SETUP_SHELL=none`, thì app chỉ có cửa sổ Swift như trước. 

Windows, khi đã ghim vỏ: `packaging/build.sh` đặt vỏ vào `setup\ai-worker-setup.exe`, các trang vào `setup\ui\` và phiên bản vào `setup\version`. `INSTALL-Windows.bat` (bấm đúp từ file zip, hoặc gói `.msi` chạy qua `setup.cmd`) mở vỏ: khi bấm đúp thì cửa sổ dòng lệnh của nó đóng ngay; từ gói `.msi` thì chờ, vì `setup.cmd` dọn dẹp sau đó. Vỏ chạy `setup\install-steps.ps1` cho `probe`, `desktop` (winget), `claude-app` và `install`; `install` ghi `user.json` rồi chạy lại `INSTALL-Windows.bat` với `AI_WORKER_STEPS=1`, file đó in các dòng `@@`. Trên Windows, thiếu Codex không chặn trang AI Lead (bước trợ lý sẽ cài), Cursor chỉ có trang tải, và không có trang định vị. Cửa sổ cũ (`install-window.ps1`) mở thay khi thiếu vỏ hoặc WebView2, khi vỏ thoát với mã 9 (không mở được), khi đặt `AIW_SETUP_WINDOW=classic`, và trong các bài thử điều khiển cửa sổ cũ (`AI_WORKER_WINDOW_AUTO`, `AI_WORKER_ANSWERS_FILE`).

Ubuntu, khi đã ghim vỏ: `packaging/build.sh` tải vỏ cho cả hai loại chip và chỉ đặt chúng vào gói `.deb` (để ngoài file zip, như Viewer Ubuntu), dưới tên `setup/ai-worker-setup-linux-amd64` và `-arm64`, cùng thư mục `setup/ui/`; gói `.deb` đề nghị cài `libwebkit2gtk-4.1-0` (Ubuntu 24.04 có sẵn, 22.04 tải thêm khoảng 27 MB từ apt). `INSTALL-Linux.sh` (mục menu "Finish AI Worker setup", hoặc chạy trong Terminal trên máy có màn hình) mở vỏ đúng loại chip, kèm `WEBKIT_DISABLE_DMABUF_RENDERER=1` để máy ảo không hiện trang trắng; vỏ chạy `setup/install-steps.sh` như trên Mac. Cửa sổ GTK (`setup-window.py`) mở thay khi thiếu vỏ, thiếu các trang hoặc thiếu WebKitGTK 4.1, khi vỏ thoát với mã 9 (không mở được) hoặc từ 127 trở lên (thiếu thư viện), và khi đặt `AI_WORKER_SETUP_WINDOW=classic`. `tests/linux-installer/test-setup-shell.sh` tự bấm qua cửa sổ này dưới Xvfb trên CI.

Cửa sổ cũ bỏ khi hai bản phát hành liên tiếp không ai phải lùi về.

## Chữ

Cả ba cửa sổ lấy chữ tiếng Việt từ một file, `packaging/setup-strings.vi.json`: khoá là chữ tiếng Anh, `{tên}` đánh dấu một giá trị điền lúc chạy (`"AI Worker for {lead}": "AI Worker cho {lead}"`). Chữ chưa có trong file thì hiện tiếng Anh.

- Mac: `tx("…")`; `macos-installer/build.sh` chép file vào `Contents/Resources/`.
- Ubuntu: `tx("…")`; `packaging/build.sh` chép nó vào `setup/`, gói `.deb` mang thư mục đó tới `/opt/ai-worker/setup/`.
- Windows: `T '…' @{ tên = … }`, và chữ tiếng Anh đưa cho `New-Label` / `New-Button`; file nằm cạnh `install-window.ps1` trong `setup/`, nên `.zip` và `.msi` đều mang nó. File được đọc khi script được nạp.

`tests/check-i18n.py` kiểm: mọi chữ ba cửa sổ hiện đều có trong file, mục nào cũng được ít nhất một cửa sổ hiện, và mỗi mục giữ đúng các `{tên}` của khoá. `packaging/check-staff-installers.sh` (`.app` cho Mac, `.deb` cho Ubuntu) và `tests/windows/test-msi.ps1` kiểm file có thật trong từng bộ cài.

Tên thương hiệu và sản phẩm giữ nguyên ở cả hai ngôn ngữ: Claude Code, Codex, Cursor, ChatGPT, Gemini, Gemma, AI Worker, Tunnel.

## Các trang

| # | Trang | Hiện khi | Mac | Windows | Ubuntu |
|---|---|---|---|---|---|
| 1 | Giới thiệu ("Cài AI Worker"), công tắc English / Tiếng Việt, số phiên bản | luôn luôn | có | có | có |
| 2 | AI Lead ("Chọn AI Lead"): Claude Code (Khuyến nghị), Codex, Cursor, mỗi cái kèm nhãn (đã đăng nhập, chưa đăng nhập, đã cài, chưa cài) và một khung ghi chú có nút cho thứ còn thiếu | luôn luôn | có | có | có |
| 3 | Tài khoản: tài khoản của Lead, tên hiển thị | gói công ty (`ASK-NAME`) và chưa lưu tên | có | có | có |
| 4 | Trợ lý ("Trợ lý cho Lead {lead}"): không bao giờ có chính Lead; Gemma bị làm mờ trên máy không chạy nổi | trừ khi có `AI_WORKER_SKIP_HELPERS` | có | có (thêm ô "Mở trang Phiên của tôi khi cài xong") | có |
| 5 | Cài đặt: mỗi bước một dòng, thanh tiến trình, Chi tiết (nhật ký) | sau khi bấm Cài đặt | có | có | có |
| 6 | Vị trí: bật Location Services, cho phép app định vị | các bước gửi `@@locate` và việc cài không lỗi | có | không (không có app định vị) | không (không có app định vị) |
| 7 | Xong: những gì đã cài, các ghi chú, các nút đăng nhập, máy thiếu Google Chrome | sau khi cài | trang riêng | trang Cài đặt đổi thành trang này | trang riêng |

Cột trái liệt kê các trang sẽ hiện, trang đang xem in đậm. Thanh dưới: Quay lại (không có ở trang 1, không có từ trang Cài đặt trở đi), rồi Bắt đầu ở trang 1, Cài đặt ở trang cuối trước trang Cài đặt, Tiếp tục ở các trang khác, Đóng ở trang Xong.

Trang AI Lead chỉ cho đi tiếp khi Lead đã chọn có trên máy. Chọn Claude mà chưa đăng nhập: một nút mở app Claude (hoặc `claude auth login` trong trình duyệt), Để sau thì đi tiếp, và cửa sổ tự xem lại máy 3 giây một lần.

Những gì mỗi cửa sổ hỏi máy trước trang 2:

- Mac và Ubuntu: `install-steps.sh probe` in các dòng `khoá=giá trị`: `os`, `claude`, `app`, `account`, `codex`, `codexin`, `codexaccount`, `cursor`, `cursoraccount`, `fullname`, `login`, `askname`, `hasname`, `board`, `devtools`, `skiphelpers`, `locate`, `gemma=weak`.
- Windows: các hàm của `ask-name.ps1` (`Find-Claude`, `Signed-In-Email`, `Find-Codex`, `Codex-Email`, `Has-Cursor`, `Full-Name`) và phép kiểm Gemma của riêng nó.

Câu trả lời đi tới các bước qua `AI_WORKER_LEAD`, `AI_WORKER_NAME`, `AI_WORKER_CODEX`, `AI_WORKER_GEMMA`, `AI_WORKER_GEMINI`, `AI_WORKER_DEVTOOLS` (trên Windows thêm `AI_WORKER_STEPS=1`).

## Các dòng `@@`

Các bước in dòng thường cho nhật ký và dòng `@@` cho cửa sổ. Một dòng được đọc như sau, theo thứ tự:

1. Bỏ ký tự NUL, dấu thứ tự byte (BOM) và `\r` ở cuối dòng.
2. Dòng không bắt đầu bằng `@@` vào nhật ký, giữ nguyên.
3. Còn lại: chữ sau `@@`, tới dấu cách đầu tiên, là khoá (phân biệt hoa thường); phần còn lại, bỏ dấu cách hai đầu, là giá trị.
4. Khoá không cửa sổ nào biết: cả dòng vào nhật ký.

| Dòng | Ai gửi | Cửa sổ giữ gì |
|---|---|---|
| `@@steps a b c` | `install-steps.sh`, `INSTALL-Windows.bat` | danh sách bước, tất cả đang chờ; thay danh sách cũ |
| `@@step a` | mọi script bước | bước đang chạy thành xong; `a` chạy. Bước không có trong danh sách được đặt trước bước chờ đầu tiên (cuối danh sách khi không còn bước chờ) |
| `@@manual <lệnh>` | `install-steps.sh`, `INSTALL-Windows.bat` (có app Claude mà không có lệnh `claude`) | thêm một lệnh để dán; lệnh rỗng bị bỏ |
| `@@note <chữ>` | mọi script bước | thêm một ghi chú cho trang Xong; ghi chú rỗng bị bỏ |
| `@@codex-login <đường dẫn>` | `install-steps.sh`, `helpers.ps1` | lệnh Codex cho nút đăng nhập ChatGPT (Windows bắt đầu đăng nhập ngay) |
| `@@gemini-login <đường dẫn>` | `helpers.ps1` (hiện chỉ Windows) | lệnh agy cho nút đăng nhập Gemini |
| `@@page <file>` | `install-steps.sh`, `after-install.ps1` | trang Phiên của tôi, mở khi đóng cửa sổ |
| `@@locate <app>` | `install-steps.sh` (Mac, gói công ty có `"locate": true`) | app định vị, cho trang Vị trí |
| `@@skills <n>` | `install-steps.sh` | số skill đã cài; không phải toàn chữ số thì là 0 |
| `@@board <tên>` | `install-steps.sh` | các công cụ vừa hiện lên bảng nhóm |
| `@@chrome` | `install-deps.sh`, `install-deps.ps1` | máy thiếu Google Chrome: trang Xong đưa nút tải |
| `@@done ok\|manual\|fail` | tất cả | việc cài kết thúc ra sao; chữ khác đều là `fail` |

`@@done` khép danh sách bước. Chỉ `@@done` đầu tiên được tính; các dòng sau nó vẫn được đọc. Với `ok` hay `manual`, bước đang chạy thành xong và các bước còn chờ (không chạy tới) bị bỏ khỏi danh sách. Với `fail`, bước đang chạy thành lỗi và các bước chờ ở lại.

Cửa sổ nào cũng đọc mọi dòng trong bảng, nên một script bước có thể bắt đầu gửi một dòng trên hệ khác mà không phải sửa cửa sổ. Hiện có dòng được đọc mà chưa hiện: Windows giữ `@@locate`, `@@skills` và `@@board`, chưa bước Windows nào gửi; Mac và Ubuntu giữ `@@gemini-login`, `helpers.sh` chưa gửi; Ubuntu giữ `@@locate` và không có trang Vị trí.

Khi các bước dừng mà không có dòng `@@done`:

- Mac và Ubuntu: việc cài chưa thành, dù mã thoát là gì. Bước đang chạy thành xong nếu mã thoát là 0, ngược lại thành đang chờ.
- Windows: mã thoát 0 là `ok`, mã khác là `fail`, rồi xử lý như `@@done`.

### Tên các bước trên trang Cài đặt

Bước không có tên ở đây là bước nhanh, không hiện.

| Bước | Mac và Ubuntu | Windows |
|---|---|---|
| `lead` | AI Worker cho {lead} | AI Worker cho {lead} |
| `skills` | Bộ skill | không gửi |
| `helpers` | Trợ lý phụ: {names} | Trợ lý AI phụ |
| `board` | Cho {tools} hiện lên bảng nhóm | Đưa các công cụ AI khác lên bảng nhóm |
| `node`, `playwright`, `chromedevtools` | mỗi cái một dòng | không gửi |
| `devtools` | không gửi | Công cụ lập trình: Node.js, MCP Playwright, MCP Chrome DevTools |
| `copy`, `plugin`, `network` | không hiện (`name`, `copy`, `network`) | có hiện |
| `locate` | Cài app định vị (Mac) | không gửi |
| `menubar` | App thanh menu (Chia sẻ màn hình) | không gửi |
| `viewer` | Hỗ trợ từ xa (hỏi mật khẩu quản trị) | Hỗ trợ từ xa (Windows sẽ hỏi quyền quản trị) |
| `tunnel` | Tunnel và hỗ trợ từ xa (hỏi mật khẩu quản trị) | không gửi |

Chữ đúng của từng tên nằm trong `setup-strings.vi.json`; bảng này chỉ để dễ đọc.

## Bài kiểm

```bash
python3 tests/setup-window/run_cases.py
```

Các ca trong `tests/setup-window/cases/*.json` là các dòng và trạng thái chúng phải để lại: các bước, ghi chú, lệnh, giá trị và nhật ký. Script chạy chúng qua ba bộ đọc, không cần màn hình: `Model.take` (Ubuntu), `StepLines.swift` dựng bằng `swiftc` (Mac), và `Read-StepLine` bằng `pwsh` (Windows; trên Windows chạy thêm bằng Windows PowerShell 5, nơi cửa sổ thật sự chạy). Bộ đọc nào thiếu công cụ trên máy thì bị bỏ qua và báo rõ; CI chạy đủ cả ba với `--strict`. Dòng `@@` hay quy tắc mới thì thêm ca ở đây trước.

Script còn chạy `tests/setup-window/check-ui.js` bằng Node: các quy tắc của `packaging/setup-ui/logic.js`. Repo của vỏ chạy cùng các ca `@@` qua `aiw-steps` (`cargo test`); thư mục `cases/` bên đó là bản chép của thư mục ở đây và phải giữ giống nhau.

Bản thân các cửa sổ được xem bằng mắt: Mac trên máy Mac, Ubuntu trên Ubuntu có màn hình (hoặc GTK Broadway, xem `packaging/linux-installer/README.vi.md`), Windows qua các ảnh `tests/windows/test-install.ps1` giữ lại trong CI.
