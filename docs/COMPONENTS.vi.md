Tiếng Việt | [English](COMPONENTS.md)

# Thành phần và phiên bản

Mọi phần của AI Worker: chạy ở đâu, cần gì, phiên bản nào được ghim. Giấy phép của code bên ngoài xem [THIRD-PARTY.md](../THIRD-PARTY.md).

## 1. Phần do dự án viết

| Phần | Chạy trên | Ngôn ngữ | Phiên bản |
|---|---|---|---|
| Plugin (hook, `/me`, skill) | Máy nhân viên, bên trong Claude Code | TypeScript | `version` trong `.claude-plugin/plugin.json` (hiện 0.73.0) |
| Máy chủ bảng nhóm (webhook) | Máy chủ Linux | Python, chỉ thư viện chuẩn; dữ liệu trong SQLite | Theo bản phát hành của plugin |
| Trang bảng (sơ đồ xem kiểu Mặc định, 2.5D hay 3D, và bản đồ văn phòng kiểu 2D, 2.5D hay quả địa cầu 3D) | Trình duyệt | JavaScript, three.js cho sơ đồ 3D và bản đồ 2.5D, 3D | Theo bản phát hành của plugin |
| Biểu tượng thanh menu | macOS, Windows, Ubuntu | Python (SwiftBar trên Mac, Ubuntu), app Swift (`macos-app/`), PowerShell và C# (Windows) | Máy chủ dựng cho mỗi lần tải |
| Tiện ích trình duyệt cho quản lý | Chrome, Edge | JavaScript | `version` trong `extensions/manager/manifest.json` (hiện 0.1.0) |
| Bộ nhận viết bằng Go (`receiver/`, cài bằng `server/install-receiver.sh`), tuỳ chọn, cho hàng chục nghìn máy | Máy chủ Linux, cạnh webhook, là một dịch vụ riêng | Go 1.22 trở lên, chỉ thư viện chuẩn; dựng ở máy đóng gói, nên máy chủ không cần Go | Theo bản phát hành của plugin |
| Bot Telegram (`server/telegram_bot.py`), tuỳ chọn | Máy chủ Linux, là một dịch vụ riêng | Python, chỉ thư viện chuẩn | Theo bản phát hành của plugin |
| Khung bảng bên trong Telegram (`/tg/app`, `server/static/tg-app.js`), tuỳ chọn | Trình duyệt có sẵn của Telegram trên điện thoại hoặc máy tính | JavaScript, dùng chính `mini.js` của khung thanh menu; không có script của Telegram | Theo bản phát hành của plugin |
| Bộ đo cho dự án hay ứng dụng AI (`skills/ai-cost-report/meter/`), tuỳ chọn | Bên trong dự án nhóm tự làm, trên máy chạy dự án | Python 3.8+ (chỉ thư viện chuẩn) và Node 18+ (không cần gói), kèm kiểu TypeScript; mỗi ngôn ngữ C#, Go, Java, Rust, C hay C++ một file; thêm một file cho app dựng bằng LangChain hay LangGraph (Python và Node); ngôn ngữ khác theo định dạng dòng | Theo bản phát hành của plugin; chép tay vào dự án |
| Bảng giá cho các báo cáo đó (`skills/ai-cost-report/prices.json`, chép sang `server/board/prices.json`) | Skill và máy chủ đọc | JSON, giá đọc từ trang giá của từng hãng kèm ngày | Theo bản phát hành của plugin |
| Bộ nối cho Codex, Cursor và Gemini CLI (`connectors/`) | Máy nhân viên, dưới dạng hook trong từng công cụ | sh và PowerShell; bộ cài của nó còn dùng `osascript` hoặc Node để gộp JSON | Nằm trong gói cài; cập nhật bằng cách chạy lại bộ cài của nó |
| File cài | macOS, Windows, Linux | Bash, PowerShell; các bước dùng chung ở `packaging/install-steps.sh`; mỗi hệ điều hành một file cài cho nhân viên: `.dmg` có `Install AI Worker.app` (Swift, `packaging/macos-installer/`), `.msi` (dòng dưới) và `.deb` cho Ubuntu (`packaging/build.sh`, `packaging/build-plugin-deb.py`); và, khi có `"locate": true`, app định vị (`packaging/locate-mac/`, dựng một lần và giữ nguyên như đã dựng) | Nằm trong gói cài |
| Gói cài plugin cho Windows (`AI-Worker-Plugin.msi`, `packaging/windows-msi/`), trang Quản trị phát | Máy nhân viên dùng Windows | WiX 5.0.2 bọc file zip của gói và file cài `.bat` của nó; dựng trên GitHub (job `plugin-msi`) | Theo bản phát hành của plugin; lấy về bằng `packaging/windows-msi/fetch-msi.sh` sau mỗi lần phát hành |

## 2. Mỗi máy cần gì

| Máy | Cần | Ai cài |
|---|---|---|
| Máy chủ | Linux có systemd, Python 3.8 trở lên kèm module `sqlite3` có sẵn, Caddy hoặc nginx cho HTTPS | Người quản trị cài tay; sau đó chạy `server/install.sh` |
| Máy nhân viên | Một AI Lead: Claude Code (app máy tính hoặc CLI, với tài khoản Claude), Codex hoặc Cursor; bộ cài cài giúp cái còn thiếu | Nhân viên, hoặc bộ cài |
| Máy nhân viên, trợ lý phụ tuỳ chọn | Ollama với một model Gemma, Codex CLI (ChatGPT), Antigravity CLI `agy` (Gemini) | File cài hỏi trước khi cài |
| Công cụ cho các skill viết code, kiểm thử | Node.js 20.19 trở lên, MCP Playwright, MCP Chrome DevTools; Python, Chrome, ffmpeg khi thiếu | Bước cuối của bộ cài cho nhân viên (`setup/install-deps.sh`, `install-deps.ps1`; `winget` trên Windows, Homebrew trên Mac); tắt bằng `"devTools": false` |
| Thanh menu Ubuntu | `python3`, `python3-gi`, `python3-gi-cairo`, GTK 3, AyatanaAppIndicator3 (hoặc AppIndicator3), WebKit2 4.1 (hoặc 4.0) | `apt`, theo phần phụ thuộc của gói `.deb` |
| Thanh menu macOS khi chưa có app dựng sẵn | SwiftBar | `install-mac.command`, từ Homebrew hoặc bản phát hành trên GitHub |
| Thanh menu Windows | WebView2 runtime (có sẵn trong Windows 10 và 11) | Windows |
| Quản lý dùng bot Telegram | Telegram trên điện thoại hoặc máy tính; với khung, cần ở mạng mà máy chủ cho vào | Quản lý |

## 3. Code bên ngoài được ghim phiên bản

| Thành phần | Phiên bản | Nằm ở |
|---|---|---|
| three.js | r186 | `web/three.js`, `server/static/three.js` |
| qrcode-generator | 2.0.4 | `server/static/qrcode.js` |
| Microsoft WebView2 SDK | 1.0.4314.35 | `server/menubar/webview2/` |
| Ranh giới Natural Earth | | `server/static/land.json` |
| `stageshow`, `video-shotcraft` (tải tuỳ chọn) | Ghim theo commit | `install-deps`, chỉ khi đặt `AI_WORKER_WITH_STAGESHOW=y` hoặc `AI_WORKER_WITH_VIDEO=y` |

## 4. Công cụ kiểm code

| Công cụ | Phiên bản | Dùng ở |
|---|---|---|
| Claude Code CLI (`plugin test`) | 2.1.319 | GitHub Actions, `code-check` |
| ruff | 0.17.4, quy tắc trong `ruff.toml` | GitHub Actions, `code-check` |
| Go (`go vet`, `go test` của bộ nhận; dựng nó ở job `ubuntu`) | bản ghi trong `receiver/go.mod` (1.22) trở lên | GitHub Actions, `code-check` và `ubuntu` |
| WiX (`wix build` hai file `.msi`) | 5.0.2 | GitHub Actions, `windows-app` và `plugin-msi` |
| TypeScript (`tsc`) | chỉ chạy trên máy | Máy lập trình viên |
| Máy chạy GitHub | `ubuntu-latest`, `windows-latest` | `.github/workflows/test-install.yml` |

## 5. Khi nào cập nhật

- **Python trên máy chủ:** theo bản cập nhật hệ điều hành; webhook không dùng gói ngoài nào.
- **Code bên ngoài đã ghim:** mỗi lần phát hành, xem nguồn có bản vá bảo mật không; cập nhật phiên bản ở đây và trong THIRD-PARTY.md cùng lúc.
- **Claude Code CLI trong CI:** nâng phiên bản ghim khi Claude Code mới đổi định dạng plugin.
