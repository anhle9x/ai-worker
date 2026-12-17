Tiếng Việt | [English](INSTALL.md)

# Cài đặt và cấu hình

Dành cho người quản trị triển khai AI Worker: cần chuẩn bị gì, triển khai lần đầu, phát hành bản cập nhật, dữ liệu gửi đi, tuỳ chỉnh và bảo vệ. Cách dùng hằng ngày xem [USER-GUIDE.vi.md](USER-GUIDE.vi.md); vận hành máy chủ xem [OPERATIONS.vi.md](OPERATIONS.vi.md).

## Cần chuẩn bị

Muốn xem bảng trước khi triển khai, chạy `python3 server/demo.py` (trên Windows: `py server\demo.py`) trên máy mình: lệnh này hiện bảng với dữ liệu giả lập và không cần máy chủ (xem [README](../README.vi.md#cài-nhanh)).

- **Máy chủ Linux** có `python3` từ 3.8 và systemd. Webhook không cần thư viện ngoài.
- **Một tên miền con riêng**, ví dụ `aiworker.example.com`, trỏ bản ghi DNS `A` về IP máy chủ.
- **Caddy** (hoặc nginx) trên máy chủ để có HTTPS. Webhook chỉ nghe nội bộ, Caddy nhận kết nối từ ngoài.
- **Danh sách IP được vào:** IP mạng các văn phòng. Máy ngoài danh sách không xem được bảng nhóm, không gửi được số liệu và không tải được bản cập nhật, trừ khi quản trị cho máy đó gửi từ mọi mạng ([Gửi từ ngoài văn phòng](#gửi-từ-ngoài-văn-phòng-máy-được-chọn)).
- **Một máy giữ khoá ký** có `ssh-keygen` để giữ khoá ký bản cập nhật.

Địa chỉ thật, `INGEST_KEY` và khoá không đưa vào git. Trong repo chỉ dùng địa chỉ mẫu như `https://aiworker.example.com`.

## Chọn cách cài theo quy mô

Máy chủ đếm máy, không đếm người: laptop, máy bàn và bộ nối cho Codex là ba máy, nên 300 máy là khoảng 100 tới 150 người.

| Số máy | Cài gì | Đã kiểm tới đâu |
|---|---|---|
| Tới khoảng 300 | Không cần thêm gì: mặc định (`MAX_DEVICES=300`) | Mặc định; đo với 300 máy gửi mỗi 10 giây và 30 bảng mở: một lần gửi p95 5 ms, 10% của một lõi ([BENCHMARK.vi.md](BENCHMARK.vi.md)) |
| Vài trăm tới vài nghìn | Nâng `MAX_DEVICES` trong `/etc/ai-worker.env`, rồi chạy lại `install.sh`. Python một mình vẫn đủ. Trần bộ nhớ của nó mặc định là 1 GB, và nó giữ khoảng 20 tới 35 KB mỗi máy trong bộ nhớ (2 tới 3,5 GB ở 100.000 máy), nên quá khoảng 20.000 máy thì nâng cả `WEBHOOK_MEMORY_MB` | Mới đo trên máy Mac, một tiến trình: tới 10.000 máy một lần gửi tốn 0,8 ms và dựng bảng 154 ms ([BENCHMARK.vi.md, Vượt 10.000 máy](BENCHMARK.vi.md#vượt-10000-máy)). Python một mình chưa được đo trên máy chủ Linux: chạy `tests/load/load_test.py` trên máy chủ của bạn trước |
| Hàng chục nghìn | Bộ nhận Go tuỳ chọn cạnh webhook: `sudo sh install-receiver.sh` ([RECEIVER.vi.md](RECEIVER.vi.md)) | Đã đo trên máy Linux thuê với máy giả: tới khoảng 40.000 tới 50.000 máy trên 4 vCPU và 8 GB. Chạy thật tới nay: một tổ chức, vài máy, một tuần từ cuối tháng 11/2026. Hãy thử với vài máy của bạn trước ([Thử với vài máy](RECEIVER.vi.md#thử-với-vài-máy)) |

Khi chạm giới hạn, máy mới bị từ chối (`507 device limit reached` trong nhật ký, [OPERATIONS.vi.md](OPERATIONS.vi.md)); các máy đã có trên bảng vẫn gửi bình thường.

## Triển khai lần đầu

1. **Cài webhook.** Chép `server/` lên máy chủ rồi chạy `sudo bash install.sh`. Lần đầu script in `INGEST_KEY` và tạo tài khoản quản trị đầu tiên. Chi tiết ở [`server/README.md`](../server/README.md).
2. **Bật HTTPS.** Thêm khối Caddy cho tên miền với danh sách IP được vào (mẫu: `server/aiworker.caddy`, đổi sang tên miền và IP của bạn), rồi thêm `TRUST_PROXY=1` vào `/etc/ai-worker.env` và chạy lại `install.sh`.
3. **Tạo khoá ký**, trên máy giữ khoá ký:
   ```bash
   mkdir -p ~/.ai-worker-keys && chmod 700 ~/.ai-worker-keys
   ssh-keygen -t ed25519 -C ai-worker-main -f ~/.ai-worker-keys/main
   ssh-keygen -t ed25519 -C ai-worker-backup -f ~/.ai-worker-keys/backup
   ```
   Đưa hai khoá công khai vào `~/.ai-worker-keys/allowed_signers`, mỗi dòng dạng `ai-worker ssh-ed25519 AAAA...`. `build.sh` và `release.sh` chép file đó vào gói; `keys/allowed_signers` trong git chỉ có chú thích, nên repo công khai không bao giờ mang khoá của bạn. Khoá riêng không lên máy chủ, không vào git; cất bản dự phòng ở ngoài máy.
4. **Đóng gói.** Chép `packaging/company.example.json` thành `packaging/company.json` (file này không vào git), điền `webhook` và `ingestKey` (phần `viewer` chỉ điền khi dùng [hỗ trợ từ xa](#hỗ-trợ-từ-xa-bằng-ai-worker-viewer-tuỳ-chọn); để nguyên như mẫu thì được bỏ qua), rồi:
   ```bash
   bash packaging/build.sh packaging/company.json
   ```
   Được `dist/AI-Worker-<phiên bản>-company.zip`. Đóng gói trên máy Mac có Command Line Tools của Apple (`xcode-select --install`) thì có thêm bộ cài có cửa sổ cho Mac: `Install AI Worker.app` ở ngoài cùng file zip, và riêng app đó dạng `dist/AI-Worker-<phiên bản>-company-Mac.dmg`. Đóng gói ở máy khác thì zip chỉ có `INSTALL-Mac.command`. Cùng lệnh đó còn làm `dist/AI-Worker-<phiên bản>-company-Ubuntu.deb` (bộ cài nằm ở `/opt/ai-worker`, có mục "Finish AI Worker setup" trong menu ứng dụng). Cách app trên Mac chạy, chữ ký và những gì nhân viên thấy lần đầu: [packaging/macos-installer/README.vi.md](../packaging/macos-installer/README.vi.md).

   Bộ cài cho nhân viên mặc định còn cài công cụ viết code (Node.js, MCP Playwright, MCP Chrome DevTools) vào AI Lead đã chọn, ở bước cuối. Nhóm không muốn thì đặt `"devTools": false` ở cấp ngoài cùng của `packaging/company.json` trước khi đóng gói.

   Muốn bảng nhận ra IP mới của một văn phòng kể cả khi không ai cùng chuyển (đường mạng đổi IP lúc nửa đêm), đặt `ROUTER_MARK=1` trong `ai-worker.env` của máy chủ rồi chạy lại `install.sh`, sau khi đã báo nhân viên (dòng trong ngoặc vuông ở `docs/employee-notice.vi.md`); máy có plugin từ 0.57.0 làm theo ngay từ lần gửi sau, không cần gói mới. `"routerMark": true` trong `"sharing"` làm điều tương tự từ gói, cho máy chủ cũ hơn. Khi đó mỗi máy gửi 6 ký tự lấy từ bản băm một chiều của MAC router; bảng học một router khi từ hai người trở lên đã gửi nó từ mạng đã gắn của một văn phòng trong hai ngày. Mặc định tắt.
   Muốn bảng tự đặt văn phòng mới, thêm `"locate": true` trong `"sharing"` trước khi đóng gói (khi đó bộ cài Mac cài một app nhỏ tên AI Worker, mở Location Services và để macOS hỏi một lần), và đặt `PLACE_HINT=1` trên máy chủ. Máy Mac khi đó chỉ gửi tên tỉnh đang ở, không bao giờ gửi toạ độ; từ hai người trở lên ở cùng một mạng mới trong cùng một tỉnh thì tạo một địa điểm mang tên tỉnh, đánh dấu "tự đặt". Cần bật Wi-Fi (không cần kết nối): máy Mac cắm dây mà tắt Wi-Fi thì không biết mình ở đâu. Dựng app một lần bằng `bash packaging/locate-mac/build-locate.sh` và giữ `packaging/locate-mac/build/`: app dựng lại là app mới với macOS và mọi máy Mac bị hỏi lại. Đây là dữ liệu cá nhân về nơi nhân viên đang ở: hãy báo họ trước.
5. **Nhân viên cài.** Mỗi hệ điều hành một file cài, cũng tải được ở trang Quản trị (**Cài đặt**, thẻ **Máy nhân viên**) khi đã chép lên máy chủ thành `server/menubar/AI-Worker-Plugin.dmg` và `AI-Worker-Plugin.deb`, lần tải nào cũng vào nhật ký: Mac gửi file `.dmg`, nhân viên mở `Install AI Worker` (một cửa sổ); Windows dùng file `.msi` ([bên dưới](#gói-cài-plugin-cho-windows-msi)); Ubuntu dùng file `.deb` (gõ `sudo apt install ./AI-Worker-<phiên bản>-company-Ubuntu.deb` trong Terminal thì cửa sổ cài mở ngay, cùng các màn như cửa sổ trên Mac; mở bằng App Center thì bấm **Finish AI Worker setup** trong menu ứng dụng. Hỗ trợ từ xa và Gemma hỏi mật khẩu máy trong hộp của chính Ubuntu; cách cửa sổ chạy: [packaging/linux-installer/README.vi.md](../packaging/linux-installer/README.vi.md)). Giải nén gói rồi chạy trong Terminal cũng được: `INSTALL-Mac.command`, `INSTALL-Windows.bat`, `bash INSTALL-Linux.sh`. Lựa chọn đầu tiên là **AI Lead**: Claude Code (khuyến nghị), Codex hoặc Cursor; cái nào chưa có thì cài ngay trong bộ cài. Email lấy từ tài khoản của Lead nên không phải gõ gì; tên hiển thị điền sẵn bằng họ tên đầy đủ của tài khoản máy và sửa được. Gói có mã gửi nên chỉ phát trong nhóm.
   `apt remove ai-worker` gỡ bộ cài; plugin trong thư mục người dùng vẫn còn.
6. **Xem bảng.** Mở bảng trên trình duyệt: `https://<domain của bảng>` sau proxy HTTPS (ví dụ `https://aiworker.example.com`). Webhook chỉ nghe trong máy chủ, nên chưa dựng proxy thì chưa có địa chỉ nào để mở. Đăng nhập bằng mã OTP. Trang `/board` có cột Plugin cho biết máy nào chưa lên bản mới nhất.
7. **Cài thêm bộ nhận Go** (tuỳ chọn; chỉ khi có hàng chục nghìn máy, xem [Chọn cách cài theo quy mô](#chọn-cách-cài-theo-quy-mô)). Một văn phòng bỏ qua bước này.
   - **Chuẩn bị:** một IP thứ hai cho máy chủ, hoặc một cổng khác trên cùng IP như 8443; một bản ghi DNS cho tên miền con của bộ nhận (ví dụ `ingest.example.com`) khi nó có tên riêng; một chứng chỉ TLS cho tên đó đặt dưới `/etc`, tài khoản `ai-worker` đọc được; cổng đã mở ở tường lửa. Trên máy giữ repo chạy `sh packaging/build-receiver.sh`, rồi chép lại `server/` lên máy chủ (không có Go thì lấy ba file ở trang Releases của dự án trên GitHub, đặt vào `server/receiver-bin/`).
   - **Ở đâu:** trên máy chủ, trong thư mục `server/`. **Làm gì:**
     ```bash
     sudo sh install-receiver.sh
     ```
     Nó hỏi năm câu, mỗi câu kèm một đáp án đoán từ máy chủ (Enter là nhận), hiện lại tất cả rồi chờ Enter trước khi đổi bất cứ gì.
   - **Kết quả đúng:** năm dòng có dấu ✔, rồi `✔ Bộ nhận trả lời ở https://<tên miền con của bộ nhận>:<cổng>/health`. Dòng có dấu ✘ cho biết thiếu gì và lệnh để sửa; chưa có gì bị đổi, nên sửa xong chạy lại đúng lệnh đó.
   - **Sau đó:** chưa máy nào gửi tới bộ nhận. Việc chọn máy nào gửi, thử với vài máy trước, quay lui và gỡ bỏ nằm ở [RECEIVER.vi.md](RECEIVER.vi.md#bộ-cài). Từ đó mỗi lần `sudo bash install.sh` cũng cập nhật bộ nhận.

## Lệnh trên máy nhân viên

- `/me`: mở bảng điều khiển các phiên trên máy.
- `/me-pane`: mở bản 2D cạnh khung chat. `/office` và `/office-pane` tạm thời vẫn chạy, là tên cũ.
- `/ai-worker:update`: kiểm tra và cài bản mới.
- `/ai-worker:board`: số liệu của cả nhóm lấy từ bảng, ngay trong khung chat.
- `/ai-worker:voice`: mở phần cài đặt đọc chính tả của máy và chỉ các bước.
- `/ai-worker:share-screen`: chỉ khi máy chủ đã bật [Cho IT xem màn hình](#cho-it-xem-màn-hình-tuỳ-chọn): mở một trang trong trình duyệt có mã 4 số để đọc cho IT; chỉ xem, bạn tự chọn thứ cho xem.
- `/ai-worker:help`: plugin làm gì và các lệnh của nó.

## Codex, Cursor và Gemini CLI trên bảng

Người làm việc trong Codex, Cursor hoặc Gemini CLI cũng hiện được trên cùng bảng, dù máy có Claude Code hay không. Việc này do một bộ nối nhỏ (`connectors/`) đảm nhận: một hook mà từng công cụ tự chạy khi mở phiên, khi gửi câu hỏi, khi công cụ xin duyệt, khi kết thúc lượt và khi đóng phiên.

**Cài trên một máy.** Bộ cài cho nhân viên tự làm việc này: Codex và Cursor tìm thấy trên máy được nối với bảng khi dùng gói cho nhóm, không hỏi gì (màn hình Hoàn tất có báo, kèm cách tắt). Chọn Codex hoặc Cursor làm AI Lead thì bộ cài còn chép các skill dùng chung vào `~/.agents/skills`. Chỉ muốn cài bộ nối, chạy từ thư mục plugin: `bash ai-worker/connectors/install.sh` (Windows: `connectors\install.ps1`). Không có bảng nhóm thì `--skills-only` (Windows `-SkillsOnly`) chỉ chép skill.

Nếu dùng bản sao của kho mã này thay cho gói: `bash connectors/install.sh --server https://aiworker.example.com` (Windows: `powershell -ExecutionPolicy Bypass -File connectors\install.ps1 -Server https://aiworker.example.com`); bộ cài sẽ hỏi khoá gửi.

Bộ cài của bộ nối hỏi về từng công cụ nó tìm thấy trên máy (bộ cài cho nhân viên trả lời giúp). Nó thêm hook của mình vào cấu hình của chính công cụ đó (`~/.codex/hooks.json` hoặc `config.toml`, `~/.cursor/hooks.json`, `~/.gemini/settings.json`) và để nguyên mọi thứ khác trong đó; một bản sao của file như lúc trước được giữ ngay bên cạnh, tên kết thúc bằng `.ai-worker-backup`. File cấu hình nào nó không đọc được như JSON thuần thì không bị sửa: bộ cài in ra các hook để bạn tự thêm. Nó dùng đúng tên và email mà plugin đã có trên máy, nên một người vẫn là một dòng trên bảng. Khi được yêu cầu, nó chép thêm các skill dùng chung của plugin vào `~/.agents/skills/`, thư mục mà cả ba công cụ đều đọc; `make-skill`, `improve-codebase-architecture` và `session-retro` dựa vào Claude Code nên không được chép. Skill nào bạn đã sửa sau khi được chép thì là của bạn: lần chạy sau không thay nó và `--uninstall` không gỡ nó, và bộ cài có báo. Muốn lấy lại bản của gói thì xoá thư mục của skill đó rồi chạy lại bộ cài.

**Codex hỏi một lần.** Codex chỉ chạy hook sau khi chủ máy đã xem qua: mở Codex, gõ `/hooks`, rồi bấm tin cậy bảy hook có lệnh kết thúc bằng `ai-worker-hook.sh`. Cursor và Gemini CLI nhận hook ở lần mở kế tiếp.

**Kiểm tra và gỡ.** `bash ~/.local/share/ai-worker/connector/install.sh --status` cho biết đã cài gì và lần gần nhất bảng trả lời gì; cùng lệnh đó với `--uninstall` sẽ gỡ hook, skill và thư mục của bộ nối. Trên Windows: `powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\.local\share\ai-worker\connector\install.ps1" -Status` hoặc `-Uninstall`.

**Bảng hiện gì cho các công cụ này:** số phiên đang mở, đang làm và đang chờ, theo từng công cụ. Đang chờ nghĩa là công cụ xin duyệt, hoặc kết thúc lượt bằng một câu hỏi. Token, chi phí, hạn mức và mô hình của các công cụ này không biết được nên hiện gạch ngang.

**Giới hạn cần biết:**

- Bộ nối chỉ gửi khi có việc xảy ra trong công cụ. Phiên không có sự kiện nào trong 2 giờ thì thôi không tính, và công cụ bị đóng mà không có sự kiện kết thúc (gập máy, tắt ngang cửa sổ lệnh) có thể còn hiện trên bảng tới 2 giờ. Lượt kết thúc bằng lỗi không gửi sự kiện nào: phiên đó hiện là đang làm cho tới sự kiện kế tiếp, nhiều nhất 30 phút.
- Mỗi máy có bộ nối được tính thêm một máy vào các giới hạn ghi trong [ARCHITECTURE.vi.md](ARCHITECTURE.vi.md): tổng cộng 300 máy, mỗi IP mỗi ngày 10 máy mới. Văn phòng dùng chung một IP công cộng mà cài cho nhiều người trong cùng một ngày sẽ thấy một số máy bị từ chối tới hôm sau.
- Bộ nối không tự cập nhật: sau khi có bản AI Worker mới, hãy chạy lại bộ cài.
- Máy chủ phải từ bản này trở lên. Máy chủ bản cũ vẫn nhận báo cáo nhưng hiện người đó là ngoại tuyến sau 12 phút và không ghi tên công cụ.
- **Đã thử tới đâu.** Hook và bộ cài đã qua các bài test với sự kiện mẫu và thư mục nhà tạm trên macOS, Ubuntu và Windows (hai hệ sau chạy trên máy thử của GitHub); trong một phiên Codex CLI 0.164.0 thật trên macOS, các hook mở phiên, gửi câu hỏi, hết lượt và đóng phiên đã chạy, một câu hỏi của Codex đã hiện trên bảng mẫu là đang chờ, và việc bấm Esc cắt ngang một lượt được thấy là gửi `Interrupt` chứ không gửi `Stop`, sau đó phiên hiện là rảnh; còn hook xin duyệt và hook sau từng bước thì chưa thấy chạy trong phiên thật. Cursor và Gemini CLI được viết theo tài liệu của hai công cụ, chưa thử bên trong công cụ thật, và chưa có công cụ thật nào được thử trên Windows hay Linux. Trên Windows mỗi lần hook chạy tốn thời gian khởi động PowerShell, khoảng nửa giây trên máy thử. Nếu bạn thử, hãy cho chúng tôi biết bạn thấy gì.

Quy cách báo cáo, để viết bộ nối cho công cụ khác: [connectors/README.vi.md](../connectors/README.vi.md).

## Hỏi bảng từ một công cụ AI (MCP)

Máy chủ có một cổng MCP ở `/mcp`. MCP (Model Context Protocol) là cách chung để một công cụ AI gọi công cụ trên một máy chủ khác. Có khoá, một công cụ AI như Claude Code, Codex CLI, Cursor hay Gemini CLI trả lời được câu "ai đang chờ lâu nhất?" từ số liệu của bảng, giống `/ai-worker:board` trong Claude Code. Cổng này chỉ đọc, và đưa đúng những gì màn hình treo tường nhận: tên, trạng thái, chi phí và hạn mức, không bao giờ có email, IP hay mã máy.

**Cổng bật sẵn, và không đưa gì ra cho tới khi quản trị duyệt một khoá.** Muốn gỡ cổng và các trang của nó, thêm `MCP=0` vào `/etc/ai-worker.env` rồi khởi động lại dịch vụ.

**Cách lấy khoá.**

1. Người cần khoá mở `https://aiworker.example.com/mcp/connect` bằng trình duyệt trong mạng của tổ chức rồi bấm **Lấy mã**. Trang hiện một mã 8 số. Quản trị và tài khoản chỉ xem vào trang này bằng nút **Nối một công cụ AI** trên `/board`; trang Quản trị cũng hiện link kèm nút **Chép link** ở mục **Thiết bị và khoá đã ghép**.
2. Quản trị mở `/admin`, vào mục **Thiết bị và khoá đã ghép**, gõ mã rồi bấm **Xem yêu cầu**. Thẻ hiện ra ghi rõ đây là khoá cho công cụ AI. Quản trị chọn khoá được đọc gì (chỉ số gộp của cả đội và từng văn phòng, hoặc cả từng người), đặt tên cho khoá rồi bấm **Duyệt**.
3. Trang của người xin sẽ hiện khoá một lần, kèm dòng để dán vào từng công cụ. Chỉ duyệt mã do chính người xin đọc cho bạn: bản thân mã không nói lên ai đang xin.

**Điều cần biết về một khoá.**

- Nó chỉ dùng được ở `/mcp`, và không khoá nào khác dùng được ở đó: khoá của TV, tiện ích, plugin hay mã gửi đều không.
- Máy chủ lưu dạng băm của khoá, không bao giờ lưu khoá. Trang Quản trị hiện vài ký tự đầu, khoá đọc được gì và lần dùng cuối; bấm **Thu hồi khoá** là khoá hết dùng được ngay. Khoá đã mất thì không hiện lại được: thu hồi rồi xin khoá mới.
- Khoá hết hạn sau 30 ngày không dùng, và tối đa sau 1 năm.
- Mỗi khoá được hỏi 120 lần trong 10 phút. Tối đa 50 khoá.
- Mỗi lần đọc được ghi nhật ký 3 tháng và hiện ở trang Quản trị, mục **Các lần công cụ AI và chat Telegram đọc bảng**: khoá nào, công cụ nào, từ IP nào. Bản thân câu hỏi không bao giờ tới máy chủ.
- Những gì công cụ đọc sẽ được gửi tới hãng làm ra công cụ đó, như một phần câu hỏi của người dùng. Khoá chỉ đọc số gộp thì tên người không đi theo.

**Đã thử tới đâu.** Trong công cụ thật, trên macOS: Claude Code 2.1.318 và Codex CLI 0.164.0 đều đọc được bảng và trả lời từ đó. Claude Code nói giao thức bản 2026-07-28 và, khi được bảo, cả kiểu bắt tay cũ mở đầu bằng `initialize`; Codex nói bản 2025-06-18. Khoá chỉ đọc số gộp đã được thử với Claude Code: nó trả lời rằng số liệu của từng người có tồn tại nhưng khoá của nó không được đọc. Hai dòng `claude mcp add` và `codex mcp add` mà trang đưa ra đã được chạy đúng nguyên văn. Cursor và Gemini CLI chưa được thử trong công cụ thật, và chưa công cụ nào được thử trên Windows hay Linux; các dòng đó viết theo tài liệu của từng công cụ. Tab Chat của app Claude trên máy tính cũng đã được thử, qua một kết nối của claude.ai: xem mục kế tiếp.

### claude.ai và tab Chat của Claude Desktop: tắt mặc định

Mẫu Caddy (`server/aiworker.caddy`) chỉ cho các mạng của bạn vào, và điều đó che luôn `/mcp`: công cụ AI chỉ tới được cổng này từ một máy nằm trong các mạng đó. claude.ai, tab Chat của Claude Desktop và app Claude trên điện thoại thì khác. Chúng kết nối từ máy chủ của Anthropic, không phải từ máy của người dùng, và cần địa chỉ trả lời được trên Internet ở cổng 443 ([trang trợ giúp của Anthropic về custom connector](https://support.claude.com/en/articles/11175166-getting-started-with-custom-connectors-using-remote-mcp)). Vì vậy chúng bị từ chối, trừ khi bạn tự mở cửa đó.

Muốn mở riêng cho `/mcp` và không gì khác, thay các dòng `@outside not remote_ip ...`, `header @outside ...` và `respond @outside ...` trong khối Caddy bằng:

```
	# mạng của bạn vào được mọi đường; địa chỉ đi ra của Anthropic chỉ vào được /mcp
	@outside {
		not remote_ip 203.0.113.0/24 198.51.100.0/24
		not {
			remote_ip 160.79.104.0/21 153.61.208.0/20
			path /mcp
		}
	}
	respond @outside "Forbidden" 403
```

Sau đó chạy `caddy validate` với file này rồi `sudo systemctl reload caddy`. Nếu bạn đã mở `/ingest` và `/releases/` cho các máy được chọn ([Gửi từ ngoài văn phòng](#gửi-từ-ngoài-văn-phòng-máy-được-chọn)), giữ cả khối `not { path ... header ... }` đó bên trong `@outside`, cùng các dòng `@away` của nó. Nếu file của bạn đặt tên khối này khác `@outside` thì giữ nguyên tên của bạn. Muốn đóng cửa lại thì đặt lại hai dòng cũ rồi nạp lại.

Hai dải trong khối trên là địa chỉ IPv4 đi ra của Anthropic, công bố ở [platform.claude.com/docs/en/api/ip-addresses](https://platform.claude.com/docs/en/api/ip-addresses), đọc ngày 2026-11-16. Hãy tự đọc trang đó trước khi dùng, và thỉnh thoảng đọc lại: các dải có thể đổi.

Trước khi mở:

- **Khi đó `/mcp` nhận kết nối từ ngoài văn phòng.** Bất kỳ ai trên claude.ai gõ địa chỉ của bạn đều đi tới từ chính các địa chỉ đó của Anthropic, nên khoá là thứ duy nhất đứng giữa họ và số liệu. Mọi đường khác vẫn đóng, kể cả `/mcp/connect`: khoá vẫn phải xin từ bên trong mạng của bạn.
- **Trong claude.ai:** Customize > Connectors > Add custom connector, và địa chỉ `https://aiworker.example.com/mcp`. Lúc đầu Claude đánh dấu "Sign in now" là đã phát hiện, vì bảng trả lời rằng nó cần một khoá: hãy chọn **No sign-in**. Ở mục **Request headers**, thêm header `authorization` với giá trị là chữ `Bearer`, một dấu cách, rồi tới khoá. Để kiểu truyền là **Streamable HTTP**.
- **Claude có thể gọi công cụ mà không hỏi.** Trang của kết nối liệt kê công cụ của bảng là loại chỉ đọc ở mức "Needs approval", và ghi rằng mức này áp dụng ở chế độ Manual. Trong lần thử, Claude gọi công cụ mà không hỏi câu nào. Công cụ đọc được gì là do khoá quyết định, nên hãy duyệt khoá chỉ đọc số gộp, trừ khi bạn chủ ý cho tên người đi ra ngoài.
- **Nhật ký hiện địa chỉ của Anthropic, không phải của người dùng,** và dòng của khoá có thêm một dòng báo khoá được dùng từ IP mới.
- **Đã thử một lần, ngày 2026-11-17, từ tab Chat của app Claude trên máy tính,** với một bảng nằm sau Caddy 2.6.2 dùng khối ở trên và một khoá chỉ đọc số gộp: thêm được kết nối, và Claude trả lời từ số liệu của bảng. Có ba điều thấy được. Lần thêm kết nối đầu tiên báo không tới được địa chỉ, lần thứ hai thì qua; chưa tìm ra lý do. Claude còn hỏi ba đường `/.well-known/oauth-...`, khối này vẫn đóng các đường đó (403), và việc đó không cản trở gì. Mục Request headers có trên tài khoản dùng để thử. claude.ai trên trình duyệt và app trên điện thoại dùng cùng loại kết nối này và chưa được thử.

## Dự án hay ứng dụng AI (tuỳ chọn)

Một dự án hay ứng dụng nhóm tự làm có thể gửi những gì bộ đo `ai-cost-report` của nó đo được (thời gian và token mỗi lượt, không bao giờ có câu hỏi hay câu trả lời) lên bảng, nơi quản trị và người xem đọc và tải báo cáo. Tắt cho tới khi bạn bật.

1. **Ở đâu:** máy chủ, quyền root. **Làm gì:** thêm `AI_PROJECTS=1` vào `/etc/ai-worker.env`, rồi `sudo systemctl restart ai-worker-webhook`. **Kết quả đúng:** trang Quản trị có mục **Dự án và ứng dụng AI**, và `/board` có liên kết tới `/projects`.
2. **Ở đâu:** trang Quản trị. **Làm gì:** gõ tên dự án, bấm **Tạo khoá**, nhập mã OTP. **Kết quả đúng:** hiện hai dòng `AI_METER_URL=…/projects/ingest` và `AI_METER_KEY=prj_…`, chỉ một lần.
3. **Ở đâu:** máy chủ của chính dự án (không bao giờ trong trang web hay app điện thoại). **Làm gì:** đặt hai dòng đó vào biến môi trường, cạnh bộ đo lấy từ `skills/ai-cost-report/meter/`. **Kết quả đúng:** sau vài yêu cầu, dự án hiện trên `/projects`.
4. **Dự án chạy trên cloud:** yêu cầu của nó đến từ ngoài mạng của bạn, nên proxy từ chối. Trong `aiworker.caddy`, dùng khối đang để ở dạng ghi chú cho đúng một IP tới `/projects/ingest`, điền IP của dự án, rồi chạy `sudo systemctl reload caddy`.

Phần người làm dự án tự làm: [AI-PROJECTS.vi.md](AI-PROJECTS.vi.md).

Giá lấy từ `server/board/prices.json`, bản sao bảng giá của skill, đi theo mỗi bản phát hành. Hãng chưa có trong đó, giá đã thương lượng, hay model chạy trên máy của nhóm thì dán file giá riêng ở mục **Giá riêng** trên trang Quản trị.

## Gửi từ ngoài văn phòng (máy được chọn)

Mặc định chỉ các mạng văn phòng tới được máy chủ, nên laptop ở nhà hay dùng 4G không gửi được số liệu và không `/update` được. Bạn có thể cho các máy được chọn làm cả hai việc đó từ mọi mạng, còn mọi máy khác vẫn chỉ ở văn phòng:

- Từ ngoài văn phòng, Caddy chỉ cho qua yêu cầu tới `/ingest` hay `/releases/` có mang khoá riêng của một máy (`awd1.`). Mã gửi chung trong gói cài không gửi được gì từ ngoài.
- Sau đó máy chủ chỉ nhận yêu cầu ấy từ máy mà quản trị viên đã cho gửi từ mọi mạng trên trang Quản trị. Mọi máy khác nhận 403, và vẫn giữ khoá riêng của mình.
- Các trang của bảng, đăng nhập, `/mcp` và phần còn lại vẫn chỉ cho văn phòng, có OTP như trước.

Một máy nhận khoá riêng ở lần gửi đầu từ văn phòng, nên mỗi máy bạn muốn cho phải đã gửi từ văn phòng một lần, với bản plugin mới hơn 0.50.6 để dùng `/update`. Làm theo đúng thứ tự dưới đây: không bước nào máy chủ mở rộng hơn ý bạn.

1. **Sao lưu** các thư mục cơ sở dữ liệu và file Caddy, ví dụ `sudo cp -a /opt/ai-worker/data /opt/ai-worker/data.bak` và `sudo cp /etc/caddy/aiworker.caddy /etc/caddy/aiworker.caddy.bak`. Bản mới hơn có thể nâng cơ sở dữ liệu lên lược đồ mới hơn (phiên bản 8 từ bản 0.50.19), và máy chủ bản cũ từ chối file đã nâng.
2. **Cài bản máy chủ mới** như thường lệ, `OFFICE_NETS` vẫn để trống: chưa có gì thay đổi.
3. **Báo cho máy chủ các mạng văn phòng.** Thêm `OFFICE_NETS=` với đúng các dải của `remote_ip` trong khối Caddy, cách nhau bằng dấu phẩy, vào `/etc/ai-worker.env` (cả dải IPv6, nếu tên miền có bản ghi AAAA), rồi `sudo systemctl restart ai-worker-webhook`. Caddy vẫn đóng, nên mọi yêu cầu vẫn từ văn phòng. Mở trang Quản trị từ văn phòng: trong mục **Máy nhân viên và khoá riêng** không được có cảnh báo địa chỉ của bạn bị tính là ở ngoài. Nếu có, hai danh sách đang lệch nhau: sửa cho khớp rồi mới làm tiếp.
4. **Cho các máy.** Trên trang Quản trị, mục **Máy nhân viên và khoá riêng**, bấm **Mọi mạng** ở dòng của từng máy được chọn rồi nhập lại OTP. Mỗi thay đổi được ghi vào nhật ký Quản trị.
5. **Mở Caddy.** Trong khối Caddy, thay các dòng `@outside not remote_ip ...`, `header @outside ...` và `respond @outside ...` bằng khối chú thích trong `server/aiworker.caddy` bắt đầu bằng `# @outside {` và có dòng `header Authorization "Bearer awd1.*"`, đặt các dải của bạn vào cả hai dòng `remote_ip`. Chạy `caddy validate --config /etc/caddy/Caddyfile`, rồi `sudo systemctl reload caddy`.
6. **Thử từ ngoài**, ví dụ bằng 4G của điện thoại: `curl -s -o /dev/null -w '%{http_code}\n' https://aiworker.example.com/` trả `403`, và `curl -s -o /dev/null -w '%{http_code}\n' -H 'Authorization: Bearer <mã gửi>' https://aiworker.example.com/releases/latest.json` cũng vậy. Trên máy được chọn, ở ngoài văn phòng, `/update` trả lời được và bảng hiện máy đó đang gửi.

Muốn đóng lại: đặt lại hai dòng Caddy cũ rồi `sudo systemctl reload caddy`; chỉ xoá `OFFICE_NETS` sau bước đó. Muốn thôi cho một máy, bấm **Chỉ văn phòng** ở dòng của nó.

Trước khi mở:

- **Máy bị mất hay bị lấy:** bấm **Chặn gửi**, đừng bấm **Cho gửi lại**. Chặn cũng lấy luôn quyền gửi từ ngoài; cho gửi lại làm khoá cũ của máy dùng được trở lại, dù không còn từ ngoài.
- **Địa chỉ ở nhà hiện trên bảng.** Bảng giữ các địa chỉ gần nhất mỗi máy đã gửi từ đó, và quản trị viên nhìn thấy. Báo trước cho người dùng máy trước khi cho.
- **Khoá sống 90 ngày nếu máy không gửi.** Máy tắt lâu hơn, hay mọi máy sau `--rotate-device-secret --drop-old`, phải gửi từ văn phòng thêm một lần.
- **CDN hay proxy khác đứng trước Caddy** (ví dụ Cloudflare) làm mọi yêu cầu như tới từ CDN, nên máy nào cũng bị tính là ở ngoài. Cách này không dành cho trường hợp đó.
- **Có bộ nhận Go** (`RECEIVER=1`, [RECEIVER.vi.md](RECEIVER.vi.md)) thì bộ nhận không tự kiểm danh sách này. Khi đã đặt `OFFICE_NETS` (hoặc `TRUST_PROXY` với Caddy đứng trước), máy để **Chỉ văn phòng** không bao giờ được báo địa chỉ của bộ nhận và vẫn gửi tới webhook, nơi kiểm danh sách; chỉ máy được cho gửi từ **Mọi mạng** mới sang bộ nhận.

## Trang Quản trị từ điện thoại ở ngoài văn phòng (tuỳ chọn)

Khi dùng 4G hay ở nhà, điện thoại của quản trị tới bằng một IP không có trong danh sách của Caddy, nên bảng và `/admin` trả *Forbidden*. Đừng mở `/login` và `/admin` ra Internet vì việc này: đăng nhập chỉ là tên và mã 6 số, không có mật khẩu, và mã được thử tối đa 20 lần cho mỗi tài khoản trong 15 phút. Ai biết tên một tài khoản có thể đoán dần mã của nó từ nhiều địa chỉ qua nhiều tháng, và cũng có thể cố tình khoá tài khoản đó, dù chủ của nó đang ở đâu. Thay vào đó, cho riêng chiếc điện thoại ấy một lối vào riêng: một đường hầm từ điện thoại tới máy chủ (Tunnel), được Caddy cho vào như một văn phòng.

**Thay đổi gì.** Máy chủ có thêm một mạng nhỏ riêng cho đường hầm (`10.99.0.1`, điện thoại là `10.99.0.2`, mỗi thiết bị thêm sau là `10.99.0.3`, `10.99.0.4`, v.v.) và một cổng UDP mở, 51820. Đường hầm không trả lời gói nào không có đúng khoá. Trên điện thoại, chỉ lưu lượng tới IP của máy chủ đi qua đường hầm; mọi thứ khác vẫn đi mạng của điện thoại. Bảng vẫn hỏi tên và mã. Đầu máy chủ của đường hầm là chương trình của chính AI Worker, `aiw-tunnel server` (cùng chương trình với đường hầm của các máy tính), do dịch vụ `ai-worker-tunnel-server` chạy bằng một người dùng riêng chỉ giữ quyền đổi cấu hình mạng (`CAP_NET_ADMIN`) và chỉ đọc `/etc/ai-worker-tunnel-server/` cùng danh sách của bảng. Card của nó là `aiws0`.

**Chương trình.** Nó đi cùng `server/` trong `server/tunnel-bin/`: ở máy chép `server/` lên máy chủ, `sh packaging/build-tunnel-server.sh` dựng nó cho `amd64` và `arm64` kèm `SHA256SUMS` (máy đó cần Go 1.24 trở lên). Không có Go thì lấy `aiw-tunnel-linux-amd64` (hoặc `-arm64`) và `aiw-tunnel-SHA256SUMS` của phiên bản bạn dùng ở trang Releases của dự án trên GitHub rồi đặt vào `server/tunnel-bin/`, file thứ hai đặt tên `SHA256SUMS`, như với bộ nhận Go ([RECEIVER.vi.md](RECEIVER.vi.md), mục 5). Từ đó mỗi lần `sudo bash install.sh` đặt chương trình của bản đó vào chỗ và chỉ khởi động lại đường hầm khi chương trình đổi.

1. **Trên điện thoại,** cài app **WireGuard** (Google Play hay App Store, của WireGuard Development Team).
2. **Trên máy chủ,** trong thư mục `server/`, với IP mà tên miền của bảng trỏ tới (`dig +short aiworker.example.com`):
   ```bash
   sudo bash tunnel-server.sh 203.0.113.10
   ```
   Script dừng mà không sửa gì khi IP đó không nằm trên máy (máy chủ sau NAT, trường hợp nó không xử lý), khi đã có `/etc/ai-worker-tunnel-server/server.conf`, khi dải `10.99.0.0/24` đã có người dùng, khi chưa có chương trình trong `server/tunnel-bin/`, hoặc khi máy chủ còn chạy đường hầm dựng trước 0.71.0 (xem bên dưới). Nếu không, nó cài `qrencode` khi cần, tạo khoá, mở 51820/udp trên ufw khi ufw đang chạy, bật `ai-worker-tunnel-server` rồi hiện một mã QR. Trong app, bấm **+**, **Quét từ mã QR**, quét mã rồi đặt tên đường hầm; sau đó bấm Enter, script huỷ các khoá nó còn giữ. Đừng chụp hay gửi mã QR đó: trong đó có khoá của điện thoại. Nếu nhà cung cấp có tường lửa riêng đứng trước máy chủ, mở UDP 51820 ở đó nữa.
3. **Kiểm đường hầm.** Bật đường hầm trong app, dùng 4G, rồi trên máy chủ chạy `sudo bash tunnel-server.sh --status`. Kết quả đúng: dòng của điện thoại ghi kiểu `last handshake 5s ago`. Ra `never` nghĩa là gói của điện thoại không tới: nhiều khả năng do tường lửa đứng trước máy chủ.
4. **Cho điện thoại qua Caddy.** Sao lưu file (`sudo cp /etc/caddy/aiworker.caddy /etc/caddy/aiworker.caddy.bak-tunnel`), thêm `10.99.0.2` vào cuối dòng `not remote_ip` của `@outside`, chạy `sudo caddy validate --config /etc/caddy/Caddyfile` rồi `sudo systemctl reload caddy`. Đừng thêm vào `@away`: như vậy điện thoại vẫn được tính là ở ngoài văn phòng, trang Quản trị báo như vậy, và khung bảng bên trong Telegram đi theo **Mọi mạng** hay **Chỉ văn phòng** của chính chat đó ([Mở khung từ ngoài văn phòng](#mở-khung-từ-ngoài-văn-phòng)).
5. **Thử trên 4G.** Bật đường hầm: địa chỉ của bảng hiện trang đăng nhập, và `/admin` dùng được với mã của bạn. Tắt đường hầm: *Forbidden*.

**Thêm một thiết bị** (điện thoại của quản trị thứ hai, máy tính xách tay của bạn), khi đường hầm đã chạy. Trên máy chủ, trong thư mục `server/`, với một tên ngắn cho thiết bị và cùng IP đó:

- **Điện thoại:** `sudo bash tunnel-server.sh --add phone-an 203.0.113.10`. Script tạo khoá cho điện thoại và hiện mã QR, như ở bước 2.
- **Máy tính** mà app đường hầm tự tạo khoá (cùng app như trên điện thoại, trên macOS: **+**, **Add Empty Tunnel…**, app hiện dòng **Public key** của đường hầm): `sudo bash tunnel-server.sh --add mac-an 203.0.113.10 --key`, rồi dán khoá công khai đó khi được hỏi và bấm Enter. Chép rồi dán, đừng gõ lại: script từ chối mọi thứ không đủ 44 ký tự kết thúc bằng một dấu `=`, vì đã có lần khoá gõ tay bị `l` thay cho `1` và thừa dấu `=`. Script in ra các dòng cần thêm vào đường hầm trong app: một dòng `Address` dưới `[Interface]`, ngay sau dòng `PrivateKey` app tự tạo, và một khối `[Peer]`. Khoá riêng của máy tính không bao giờ rời khỏi máy.

- **Máy Mac cài gói AI Worker Tunnel** (thay cho app đó; bật tắt từ biểu tượng AI Worker trên thanh menu, tự đi theo khi đổi mạng): trên trang Quản trị, mục **Cài đặt**, thẻ **Quản trị và quản lý** > **Tải cho macOS** > **AI-Worker-tunnel.pkg (Tunnel)**. Dòng này chỉ hiện khi máy chủ có `server/menubar/AI-Worker-tunnel.pkg` (dựng bằng `packaging/tunnel/build-pkg.sh`). Mở gói trên máy Mac, bấm **Install** rồi gõ mật khẩu của máy; gói chưa ký, nên lần đầu macOS chặn thì vào **System Settings > Privacy & Security** bấm **Open Anyway**. Cài xong, giữ phím **Option** rồi bấm chuột phải vào biểu tượng AI Worker (không giữ Option thì menu chỉ có **Nhập mã Tunnel**), chọn **Chép khoá công khai**, rồi trên máy chủ chạy `sudo bash tunnel-server.sh --add mac-an 203.0.113.10 --key` và dán khoá đó. Chép các dòng script in ra (dòng `Address` và khối `[Peer]`), rồi trong menu chọn **Dán cấu hình từ máy chủ**; sau bước Caddy dưới đây, bấm **Tunnel** để bật. Khoá riêng do dịch vụ trên máy Mac tự tạo và không bao giờ rời khỏi máy; chữ dán vào chỉ được nhận dòng `Address` và khối `[Peer]`, và bị từ chối khi có khoá riêng hay `AllowedIPs` không phải một địa chỉ `/32`. Các dòng menu cần app AI Worker bản 1.4 trở lên. Gỡ: `sudo bash "/Library/Application Support/AI Worker Tunnel/uninstall.sh"` (thêm `--purge` để huỷ luôn khoá).

Cả ba cách, thiết bị nhận địa chỉ trống nhỏ nhất từ `10.99.0.3` tới `10.99.0.127`, bỏ qua mọi địa chỉ đã có trong danh sách, kể cả thiết bị ghi tay vào file. Khối của nó được thêm vào `/etc/ai-worker-tunnel-server/devices.conf` kèm một dòng `# tên`; file được kiểm bằng chính bộ đọc của dịch vụ trước khi thay file cũ, và đường hầm đang chạy nhận nó trong vài giây mà không khởi động lại, nên các thiết bị đã vào vẫn giữ đường hầm. Script từ chối, không sửa gì, khi tên đã có trong file, khoá đã có trong đường hầm (của một thiết bị hay một máy của bảng), khoá là khoá của chính máy chủ, hoặc máy chủ Tunnel không chạy. Script không đụng tới Caddy: như bước 4, thêm địa chỉ mới (dòng cuối của script ghi rõ) vào dòng `not remote_ip` của `@outside`, không thêm vào `@away`, rồi validate và nạp lại.

**Tunnel không cần chạy lệnh cho từng máy** (cho quản trị và quản lý: máy Mac với bộ cài thanh menu AI-Worker.pkg, hoặc Ubuntu với gói `ai-worker_<amd64|arm64>.deb`, cả hai mang sẵn đường hầm; đường hầm từ bản 0.2.0, cùng biểu tượng AI Worker có mục Tunnel; Windows chưa có). Máy chủ Tunnel còn đọc danh sách máy của bảng (`/opt/ai-worker/data/tunnel/peers`, do bảng ghi, gắn vào dịch vụ ở chế độ chỉ đọc): nó chỉ nhận `10.99.0.128` tới `.254`, mỗi máy một `/32`, tối đa 64 dòng, và giữ nguyên các máy đang có khi chỉ một dòng sai; khoá là khoá của chính máy chủ hay của một thiết bị quản trị thì bị bỏ qua. Trạng thái nó ghi cho bảng (khoá, cổng, lần bắt tay gần nhất, không bao giờ có khoá riêng) nằm ở `/run/ai-worker-tunnel-server/status`. Một lần duy nhất trong Caddy: thay các địa chỉ `10.99.0.x` lẻ trong dòng `not remote_ip` của `@outside` bằng cả dải `10.99.0.0/24` (vẫn không thêm vào `@away`), validate rồi nạp lại. Chỉ máy có khoá đã được cho vào mới có được địa chỉ trong dải, nên từ đó thu hồi một máy là đủ, không phải sửa Caddy. Thêm máy:

1. Trên máy đó, cài app AI Worker trên thanh menu và ghép bằng tài khoản của quản trị hay quản lý dùng máy đó. Bộ cài có sẵn Tunnel, đang tắt: **AI-Worker.pkg** trên Mac (trang Quản trị, mục **Cài đặt**, thẻ **Quản trị và quản lý** > **Tải cho macOS**; hỏi mật khẩu đăng nhập máy Mac một lần), hoặc **ai-worker_amd64.deb** (hay `_arm64`) trên Ubuntu (**Tải cho Ubuntu**), cài bằng `sudo apt install ./ai-worker_amd64.deb`; gói này thay cho gói `ai-worker-tunnel` riêng nếu máy đã cài và giữ nguyên khoá. Trên Ubuntu, chỉ người trong nhóm `sudo` bật tắt được. Máy nhân viên chỉ có nó qua bộ cài Windows, ở dưới.
2. Ở văn phòng, trên trang Quản trị, mục **Thiết bị và khoá đã ghép**, tìm dòng của máy đó trong khối **Máy của quản trị và quản lý**, bấm **Bật Tunnel** và nhập lại mã 6 số. Máy chủ tạo một mã mời dùng một lần, hết hạn sau 15 phút.
3. Trong vòng một phút, app trên máy đó nhận mã, dịch vụ đường hầm chỉ gửi khoá công khai kèm mã tới `/tunnel/enroll`, nhận lại địa chỉ và bật lên. App báo "Máy này đã vào" và dòng của máy hiện "Tunnel bật, kết nối lần cuối …" cùng nút **Tắt Tunnel**. Nếu không, chọn **Nhập mã Tunnel** trong menu và dán mã mà trang Quản trị hiện ra. Khi máy chủ không trả lời suốt 3 phút (mất mạng, hoặc khoá của máy đã bị gỡ), Tunnel tự tắt và menu báo "Tự tắt lúc …: mất kết nối máy chủ": bật lại khi mạng ổn, vẫn lỗi thì nhờ quản trị bấm lại **Bật Tunnel** ở dòng của máy đó. Máy ghép lại thành dòng mới vẫn giữ khoá Tunnel cũ, và trang Quản trị ghi khoá đó là "vẫn còn trong Tunnel dù đã gỡ ghép" kèm lần kết nối cuối; nếu kết nối trong 10 phút gần đây thì dòng có màu vàng và báo vẫn có máy đang dùng, nên xem đó là máy nào trước khi tắt.

Mỗi lần tạo mã, máy vào và tắt đều được ghi vào nhật ký kiểm toán và báo tới mọi chat Telegram của quản trị, để một tài khoản quản trị bị chiếm mà thêm máy thì các quản trị khác thấy ngay. Mời được mọi máy thanh menu đã ghép, của quản trị hay quản lý, không bao giờ là màn hình TV; quản lý vào bảng nhóm qua đó, còn trang Quản trị vẫn chỉ dành cho quản trị. Tối đa 64 máy tất cả, trong đó tối đa 63 máy nhân viên (`MAX_DEVICES` trong `server/board/tunnel.py`, đúng trần mà máy chủ Tunnel giữ); bấm **Tắt Tunnel** ở dòng của máy (hoặc **Gỡ ghép**, cũng tắt luôn Tunnel, như khi xoá hay hạ quyền tài khoản của máy hoặc kết thúc các phiên của nó) thì máy ra khỏi đường hầm trong vài giây. `/tunnel/enroll` nằm sau cổng văn phòng của Caddy như phần còn lại của bảng, nên mặc định chỉ thêm máy được khi đang ở văn phòng.

**Tunnel trên máy nhân viên (Windows).** Máy nhân viên ở ngoài văn phòng gửi số liệu qua Tunnel, nên không cần mạng văn phòng, và quản trị giúp được trên máy đó bằng Viewer. Trên trang Quản trị, mục **Cài đặt**, **Plugin cho máy nhân viên**, bấm **Tải cho Windows**, gõ máy này cho ai, bấm **Tải** và nhập lại mã 6 số (máy chủ chưa dựng Tunnel thì nút này tải file `.msi` thường). Máy chủ tạo một cặp khoá cho đúng máy đó, chỉ giữ nửa công khai, cấp địa chỉ trống kế tiếp từ `10.99.0.192` tới `.254` (63 máy, tách khỏi dải `.128` tới `.191` của quản trị và quản lý) và ghi khoá riêng, địa chỉ cùng khoá của máy chủ vào đúng file `.msi` đó, nên chỉ gửi file cho đúng người đó. Khi cài, máy hỏi mật khẩu quản trị một lần (cùng lần hỏi với Viewer); dịch vụ `AIWorkerTunnel` (LocalSystem) giữ khoá trong `C:\ProgramData\AIWorkerTunnel`, chỉ SYSTEM và Administrators đọc được, và Tunnel bật ngay. Tunnel luôn bật, để quản trị luôn vào được máy bằng Viewer: biểu tượng AI Worker cạnh đồng hồ hiện **Tunnel**, bên dưới là "Đã kết nối lúc …", và người dùng không tắt được (mục này chỉ bật lại khi nó đang tắt); khi máy chủ không trả lời một lúc, Tunnel được gỡ xuống rồi thử lại mỗi 10 giây. Tắt và dựng lại vẫn chỉ quản trị. Ở mục **Máy nhân viên và khoá riêng**, mỗi máy đó hiện địa chỉ Tunnel, người tạo bộ cài và lần kết nối gần nhất ngay trên dòng của nó (từ lần gửi đầu qua Tunnel; bộ cài chưa dùng là một dòng dưới bảng, kèm nút **Huỷ bộ cài**); bấm **Tắt Tunnel** trên dòng đó, **Chặn gửi** hay xoá máy là máy rời đường hầm trong vài giây. Gỡ AI Worker khỏi máy (Settings > Apps) cũng tự làm việc đó: trước khi gỡ Tunnel, bộ gỡ báo bảng qua Tunnel (`POST /ingest/leave`, chỉ trả lời cho địa chỉ nhân viên và chỉ gỡ chỗ của chính nó), nên bản `.msi` cũ của máy đó hết dùng được; nếu lúc đó Tunnel đang tắt hay không có mạng thì tắt trên trang Quản trị. Trên bảng, địa chỉ nhân viên không bao giờ bị tính là ở ngoài văn phòng, dù Caddy đánh dấu cả đường hầm bằng `@away`. Mỗi lần tải được ghi vào nhật ký kiểm toán và báo tới mọi chat Telegram của quản trị. Cần `server/menubar/AI-Worker-Plugin.msi` dựng kèm Tunnel (`build-msi.ps1 -Tunnel <thư mục từ packaging/tunnel/build-windows.sh>`, như CI làm), và chương trình Tunnel trên máy chủ từ bản 0.4.0 (bản trong `server/tunnel-bin/`), nhận tới 64 máy từ bảng.

**Tunnel trên máy Mac hay Ubuntu của nhân viên.** Cũng như vậy, với **Tải cho macOS** hay **Tải cho Ubuntu (.deb)**: gõ máy cho ai, rồi mã 6 số. File Mac là `AI-Worker-Plugin-Mac.zip` có `Install AI Worker` bên trong: máy chủ ghi các dòng của máy đó vào một file cỡ cố định trong app và cập nhật hai dấu băm của chữ ký tạm (ad hoc) của app phủ lên file đó, nên macOS vẫn thấy app nguyên vẹn (với chữ ký Developer ID thì không làm được, máy chủ trả 404). Bộ cài hỏi mật khẩu quản trị máy Mac một lần, cho cả Tunnel lẫn Viewer, trước khi kiểm kết nối: chương trình, `uninstall.sh` và các dòng vào `/Library/Application Support/AI Worker Tunnel` (các dòng chỉ root đọc được), dịch vụ `com.ai-worker.tunnel` chạy, Tunnel bật, và app thanh menu hiện **Tunnel** và chỉ bật lại được. File Ubuntu là gói `.deb` nhân viên có thêm dịch vụ Tunnel của `ai-worker-tunnel` cho cả hai loại chip và các dòng ở `/var/lib/ai-worker-tunnel` (chỉ root); apt bật nó trước khi cửa sổ thiết lập mở, và biểu tượng hiện nó cùng cách đó. Trên cả hai, socket của dịch vụ cho mọi tài khoản vào, nhưng chỉ với `on` và `status`. Gỡ: trên Ubuntu `sudo apt remove ai-worker` báo bảng trước (`POST /ingest/leave` qua Tunnel), rồi dừng Tunnel và mang khoá đi; trên Mac `sudo bash "/Library/Application Support/AI Worker Tunnel/uninstall.sh" --purge` làm đúng như vậy cho Tunnel. Máy chủ cần `server/menubar/AI-Worker-Plugin-Mac.zip` (`packaging/build.sh` tạo cạnh file `.dmg` với gói công ty, khi máy có Go) và, cho Ubuntu, `AI-Worker-Plugin.deb` cùng `ai-worker-tunnel_amd64.deb` và `ai-worker-tunnel_arm64.deb` (`packaging/tunnel/build-deb.py`, Tunnel 0.4.1 trở lên).

**Cập nhật AI Worker Viewer trên máy nhân viên.** Viewer chạy như dịch vụ hệ thống, nên plugin và app thanh menu không thay được nó; dịch vụ Tunnel trên máy nhân viên thì làm được (nó chạy bằng SYSTEM hay root và luôn bật), nên nó làm việc này: 10 tới 40 phút sau khi chạy, rồi mỗi 5 tới 7 giờ, nó hỏi bảng qua Tunnel (`GET /app/staff/viewer/<windows-amd64|mac-arm64|mac-x64|linux-amd64>`, chỉ trả lời cho địa chỉ một chỗ nhân viên đang giữ), và cài bản Viewer được đưa ra khi bản kê được ký bằng khoá biên dịch sẵn trong Tunnel đó, đúng hệ của máy, và có số thứ tự cao hơn lần cài trước. Nó không bao giờ cài khi có người đang điều khiển máy (cửa sổ kết nối của Viewer đang mở), giữ nguyên file vai trò của Viewer, và để nguyên Viewer của quản trị. Sau mỗi vòng nó báo bảng số bản và kết quả (`POST /app/staff/viewer/state`), và cột **Viewer** của **Máy nhân viên và khoá riêng** hiện điều đó. Khoá này không phải khoá phát hành: tạo một lần trên máy ký, có mật khẩu, `ssh-keygen -t ed25519 -C ai-worker-viewer-update -f ~/.ai-worker-keys/viewer-update`, rồi `echo "ai-worker-viewer $(cut -d' ' -f1,2 ~/.ai-worker-keys/viewer-update.pub)" > ~/.ai-worker-keys/viewer-update-signers`, và đặt đúng dòng đó vào biến Actions `VIEWER_UPDATE_SIGNERS` của repo mà GitHub dựng bộ cài Windows. Các bản dựng Tunnel biên dịch nó vào (`packaging/tunnel/viewer-signers.sh`; thiếu thì in dòng Note và Tunnel đó không bao giờ cập nhật Viewer, và `packaging/check-staff-installers.sh` báo lỗi). Muốn đưa ra bản Viewer mà `packaging/viewer-lock.json` ghim, chạy `bash packaging/sign-viewer-updates.sh` (hỏi mật khẩu khoá) rồi chép `server/` lên máy chủ như thường lệ; `server/menubar/viewer-updates/` không nằm trong git. Tunnel cần địa chỉ bảng cạnh thiết lập của nó (`board`, do bộ cài ghi); máy cài trước tính năng này, hay có Tunnel dựng không kèm khoá, chỉ nhận bản cập nhật sau khi được cài lại.

**Cập nhật Tunnel trên máy nhân viên.** Từ Tunnel 0.7.0, Tunnel trên máy nhân viên cũng tự thay chính nó, bằng chương trình ký bằng cùng khoá cập nhật Viewer (hoặc khoá dự phòng), dưới một không gian tên riêng. Một dịch vụ thứ hai chạy bản sao của chương trình để làm việc thay, ghi từng bước vào sổ để dù bị giết hay mất điện thì cuối cùng vẫn còn chương trình cũ hoặc mới, không bao giờ không có cái nào, và đặt lại bản cũ khi bản mới không tới được bảng trong 10 phút. Bản Tunnel mới tới trước các máy được tích **Thử trước** ở cột Tunnel, rồi tới mọi máy khi quản trị bấm **Mở cho mọi máy**. Dựng, ký bằng `bash packaging/sign-tunnel-updates.sh` rồi chép `server/` như mọi lần; `server/menubar/tunnel-updates/` không có trong git. Tạo khoá dự phòng một lần bằng `bash packaging/make-spare-key.sh <thư mục>`. Phần còn lại, và ngày mất khoá: [TUNNEL-UPDATES.vi.md](TUNNEL-UPDATES.vi.md). Cập nhật Viewer trên Ubuntu giờ chạy apt bên ngoài các giới hạn của dịch vụ Tunnel (`systemd-run`), vì dịch vụ đó không được ghi `/usr`.

Máy nhân viên qua đường hầm chỉ tới được những gì nó cần. Bảng chỉ trả lời nó ở `/health`, `/ingest`, `/ingest/route`, `/gemma/auth`, `/releases/…` và `/app/staff/…`, mọi đường khác trả 403, dù Caddy nói gì, vì Caddy cho cả `10.99.0.0/24` vào. Trên máy chủ, chỉ cho `10.99.0.192/26` tới cổng 443 (bảng), 8443 (bộ nhận Go, khi plugin gửi qua đó) và các cổng Viewer, ngoài ra chặn hết (cả SSH), đặt trên mọi luật ufw khác:

```bash
sudo ufw insert 1 deny from 10.99.0.192/26 comment 'ai-worker-staff-tunnel'
sudo ufw insert 1 allow from 10.99.0.192/26 to any port 21116 proto udp comment 'ai-worker-staff-tunnel'
sudo ufw insert 1 allow from 10.99.0.192/26 to any port 21115:21117 proto tcp comment 'ai-worker-staff-tunnel'
sudo ufw insert 1 allow from 10.99.0.192/26 to any port 8443 proto tcp comment 'ai-worker-staff-tunnel'
sudo ufw insert 1 allow from 10.99.0.192/26 to any port 443 proto tcp comment 'ai-worker-staff-tunnel'
sudo ufw route deny from 10.99.0.192/26 comment 'ai-worker-staff-tunnel'
```

Khi chép `server/` mới, cập nhật chương trình Tunnel trước bảng: `sudo bash tunnel-server.sh --update-service`, rồi `sudo bash install.sh` (install.sh cũng làm bước đầu, nhưng chương trình Tunnel cũ từ chối danh sách của bảng có hơn 16 máy). Đã thử trên máy Windows nhân viên thật; bộ cài Mac và Ubuntu được CI kiểm và kiểm chữ ký trên máy Mac, chưa thử trên máy nhân viên thật.

**Máy chủ dựng trước 0.71.0** chạy đường hầm trên một card kernel do công cụ khác dựng, từ `/etc/wireguard/wg0.conf`, cùng một dịch vụ root `ai-worker-tunnel-peers`. Lần `sudo bash install.sh` kế tiếp có chương trình trong `server/tunnel-bin/` sẽ tự chuyển nó: đọc file đó (khoá, cổng và địa chỉ của máy chủ, từng thiết bị kèm tên, và mọi thiết bị chỉ được thêm tay vào card đang chạy), kiểm bằng chương trình, dừng card cũ và dịch vụ của nó, bật `ai-worker-tunnel-server` với đúng khoá và cổng cũ, rồi trong 10 giây kiểm `aiws0` có `10.99.0.1/24`, cổng đang mở và trạng thái ghi đúng khoá đó. Điện thoại và máy tính không phải làm gì; đường hầm của chúng rớt khoảng 15 giây: máy chủ tự chuyển trong chưa tới một giây, rồi từng thiết bị tự nối lại, việc giao thức làm sau tối đa 15 giây không có trả lời. Việc chuyển chạy tách khỏi phiên SSH của bạn (`systemd-run`), nên vẫn chạy tới cùng kể cả khi chính phiên đó đi qua Tunnel và bị đứng trong lúc chuyển; install.sh báo trước điều này. Nếu chương trình không lên, nó tự quay lại đường hầm cũ, nói lý do, và không tự thử lại. Chưa có chương trình trong `server/tunnel-bin/` thì install.sh giữ cách dựng cũ và chỉ cách lấy. Bằng tay, trong thư mục `server/`:

- `sudo bash tunnel-server.sh --migrate`: đúng việc chuyển đó (ví dụ sau một lần hỏng, khi đã sửa nguyên nhân).
- `sudo bash tunnel-server.sh --rollback`: quay lại đường hầm cũ; các thiết bị thêm từ lúc chuyển được ghi vào file cũ trước. Từ đó install.sh giữ cách dựng cũ cho tới lần `--migrate` kế tiếp.
- `sudo bash tunnel-server.sh --cleanup-legacy`: khi mọi thứ chạy ổn vài ngày, huỷ file cũ và gỡ các dịch vụ của nó. Nó không gỡ bộ công cụ cũ: chỉ in dòng `apt-get remove`, để chạy nếu không còn gì dùng tới. Sau lệnh này, `--rollback` không còn gì để quay lại.

Thứ tự trên máy chủ thật: chép `server/` có sẵn `server/tunnel-bin/`; nếu phiên SSH của bạn đi qua Tunnel, mở trước một lối vào khác (từ văn phòng, hoặc bảng điều khiển của nhà cung cấp); chạy `sudo bash install.sh`; kiểm bằng `sudo bash tunnel-server.sh --status` và từ một điện thoại, một máy tính; vài ngày sau chạy `--cleanup-legacy`.

**Nếu mất điện thoại:** chép lại file Caddy từ `aiworker.caddy.bak-tunnel` rồi nạp lại, chạy `sudo systemctl disable --now ai-worker-tunnel-server` và `sudo ufw delete allow 51820/udp`, rồi cấp mã mới cho quản trị đó (app mã nằm trên cùng điện thoại). Cũng các lệnh đó là đóng hẳn lối vào. Muốn gỡ một thiết bị và giữ các thiết bị khác: xoá khối của nó trong `/etc/ai-worker-tunnel-server/devices.conf` (đường hầm bỏ nó trong vài giây; `sudo bash tunnel-server.sh --status` liệt kê các thiết bị), và bỏ địa chỉ của nó khỏi dòng Caddy. Chạy script lần hai mà không có `--add` sẽ bị từ chối khi đã có `server.conf`.

**Đã thử tới đâu.** Ngày 2026-11-28, trên một máy chủ thật giữ IP công khai trên máy và đang bật ufw, từ một điện thoại Android dùng 5G, với đường hầm dựng trước 0.71.0: có handshake, `/admin` dùng được khi bật đường hầm và trả *Forbidden* khi tắt, và khung bảng bên trong Telegram, với **Mọi mạng**, mở được dù bật hay tắt đường hầm. Ngày 2026-12-01, đường hầm của AI Worker trên một máy Mac (bản `0.1.0`), vào máy chủ đó bằng `--add --key`: trên Wi-Fi phát từ điện thoại, `/admin` trả 200 khi bật và *Forbidden* khi tắt, `/tg/app` trả 200 cả hai lúc; rút hay cắm dây mạng khi đang bật thì đường hầm tự chuyển sang mạng mới trong khoảng một giây; cài gói đè lên bản cũ thì giữ khoá. Ngày 2026-12-08, trên Ubuntu 26.04 (arm64) có systemd: `tests/linux/test-tunnel-server.sh` (63 bước kiểm: các lần từ chối, cả trên máy có 250 địa chỉ; dịch vụ chạy bằng người dùng riêng chỉ có `CAP_NET_ADMIN`; mã QR và không sót khoá; `--add` cho điện thoại và cho khoá dán vào; một điện thoại do đường hầm của chính kernel đóng vai từ các dòng script in ra, và aiw-tunnel khách vào qua danh sách của bảng, cả hai tới được máy chủ qua đường hầm; danh sách bảng sai không đổi gì; `--add` không làm rớt thiết bị nào đang nối; mọi thiết bị trở lại sau khi khởi động lại), `tests/linux/test-tunnel-migrate.sh` (33 bước kiểm: một máy chủ do script bản 0.70 dựng, có điện thoại, thiết bị thêm tay và một máy của bảng, được `install.sh` chuyển: giữ khoá và cổng, cả hai thiết bị nối lại mà không sửa gì trên chúng; `--rollback`; một lần chuyển hỏng tự quay lại; `--cleanup-legacy`; máy chủ chuyển trong 578 ms, điện thoại và máy tính không có trả lời trong 15,7 và 15,4 giây) và `tests/linux/test-tunnel-linux.sh` (máy khách Ubuntu với máy chủ Tunnel, cả khi cài bằng gói `.deb`); quy tắc đọc danh sách của bảng được thử bằng Go (`packaging/tunnel/server_test.go`) và phía bảng trong `server/test_webhook.py` (lớp `RemoteAccess`). Chưa thử: việc chuyển trên máy chủ thật, Mac chip Intel, khởi động lại máy khi đường hầm đang bật, iPhone, máy chủ sau NAT, Ubuntu amd64, menu của biểu tượng trên Ubuntu, và số liệu trực tiếp của bảng qua đường hầm (bộ nhận Go kiểm vé của bảng và `Origin` của trang, không kiểm IP, nên lẽ ra vẫn tới).

## Gemma trên máy chủ (cho máy quá yếu không tự chạy được)

Gemma trên máy nhân viên luôn là `gemma4:26b`. File cài chỉ cài nó trên máy chạy nổi: RAM từ 32 GB, chip Apple hoặc có card đồ hoạ rời (Linux: NVIDIA; Windows: NVIDIA hoặc Radeon), và ổ trống từ 25 GB. Các bản nhỏ (`e4b`, `e2b`) không còn được cài hay dùng. Máy dưới mức đó không có Gemma của riêng mình; nó có thể dùng một Gemma đặt trên máy chủ.

Với người dùng thì khác ở chỗ: Gemma trên máy của họ giữ dữ liệu ngay trên máy và không bao giờ bị hỏi. Gemma trên máy chủ là một máy khác, nên chữ gửi đi rời khỏi máy: plugin nêu tên máy chủ, hỏi trước mỗi lần gửi (trừ khi người dùng đã cho phép công cụ đó bằng quy tắc của riêng họ), và từ chối chữ có khoá hay mật khẩu. Việc dành cho máy này không bao giờ tự chuyển sang máy chủ: nếu Ollama ở đây đang tắt, người dùng được bảo mở Ollama.

**Máy tự chạy được Gemma mà được cho thêm máy chủ** thì có cả hai, và Claude chọn theo từng việc. Mọi thứ có dữ liệu nhạy cảm, việc ngắn, và mọi thứ Claude không chắc đều ở lại trên máy. Chữ dài, việc cần làm kỹ hoặc cả loạt không có dữ liệu nhạy cảm thì có thể đi máy chủ, và người dùng vẫn được hỏi trước mỗi lần gửi. Nếu không tới được máy chủ, máy chủ trả lỗi hoặc đứt giữa chừng, Gemma trên máy trả lời thay và câu trả lời mở đầu bằng một dòng nói rõ điều đó; sau đó máy chủ được để yên năm phút. Muốn bỏ quyền tự chọn thì đặt `"gemmaMode"` trong `config.js` của máy đó: `"here"` không bao giờ dùng máy chủ, `"server"` hỏi máy chủ trước (và vẫn trả lời tại máy khi máy chủ hỏng); không ghi gì thì Claude tự chọn. Chờ trong hàng của máy chủ thì chưa bị tính là hỏng: ngưỡng đó phải đo trên máy chủ thật trước.

Chữ đi từ máy thẳng tới Ollama qua Caddy. Nó không đi qua chương trình của bảng nhóm, và khối Caddy đó không ghi nhật ký truy cập.

**Trên máy chủ.** Các bước dưới đặt Gemma trên chính máy chủ bảng nhóm, ở đường dẫn `/gemma` của địa chỉ bảng nhóm: không phải thêm tên miền, chứng chỉ hay cổng.

1. Cài Ollama bằng bộ cài chính thức cho Linux (ollama.com/download) và tải mô hình: `ollama pull gemma4:31b`, hoặc `gemma4:26b`, nhẹ hơn nhiều trên máy chủ không có card đồ hoạ. Để Ollama nghe ở `127.0.0.1` (mặc định của nó); đừng đặt `OLLAMA_HOST=0.0.0.0`.
2. Giữ phần máy của bảng nhóm. Giới hạn CPU cho Ollama (`CPUQuota=` trong một file ở `/etc/systemd/system/ollama.service.d/`) phải đi kèm số luồng bằng chừng đó: Ollama mở mỗi nhân một luồng, và trong một lần đo, 16 luồng chạy trên phần 8 nhân chậm hơn khoảng bốn lần so với 8 luồng. Tạo một bản sao của mô hình giữ đúng số luồng đó, rồi dùng tên của nó trên trang Quản trị: một file `Modelfile` có hai dòng `FROM gemma4:26b` và `PARAMETER num_thread 8`, rồi chạy `ollama create gemma4-26b-server -f Modelfile`.
3. Chép `server/gemma.caddy` vào cạnh Caddyfile, thay `8788` bằng cổng của bảng nhóm và thay hai dải mẫu bằng các dải văn phòng của bạn (giống trong `aiworker.caddy`), thêm dòng `import gemma.caddy` **bên trong** khối của bảng nhóm, rồi `sudo systemctl reload caddy`. Caddy hỏi bảng nhóm ở `GET /gemma/auth`, chỉ kèm phần đầu của mỗi yêu cầu: máy qua được bằng khoá riêng (`awd1.…`), máy bị chặn ở `/admin` mất Gemma ngay, và từ ngoài văn phòng chỉ máy được cho gửi từ "Mọi mạng" mới qua. Không phải phát thêm khoá nào. Dòng `log_skip` cần Caddy 2.8 trở lên (`caddy version`); Caddy cũ hơn thì ghi `skip_log` vào chỗ đó, là tên của nó trước bản 2.8.

4. Giữ model trong bộ nhớ giữa các câu hỏi. Ollama tháo nó ra sau khoảng năm phút không có câu hỏi nào, và nạp lại mất khoảng 50 giây trên máy chủ không có card đồ hoạ. Thêm dòng `Environment="OLLAMA_KEEP_ALIVE=1h"` dưới `[Service]` trong cùng file ở `/etc/systemd/system/ollama.service.d/`, rồi `sudo systemctl daemon-reload && sudo systemctl restart ollama`. Khi đó model giữ phần bộ nhớ của nó (khoảng 17 GB với `gemma4:26b`) trong một giờ sau mỗi câu hỏi.

**Trên trang Quản trị.** Ở mục **Máy chủ Gemma**, gõ `https://<địa chỉ bảng nhóm>/gemma` và tên mô hình (để trống là `gemma4:31b`; với bản sao ở trên là `gemma4-26b-server`), rồi bấm **Kiểm tra**. Kết quả tốt báo địa chỉ đã từ chối yêu cầu không có khoá (cổng kiểm đang bật) và Ollama trên máy chủ này có mô hình đó; địa chỉ trả lời dù không có khoá thì không an toàn để lưu. Máy chủ thường không tự gọi được địa chỉ công khai của chính nó từ bên trong; khi đó nút kiểm báo rõ điều này và đưa một lệnh `curl` để chạy từ máy khác, kết quả đúng là 401. Bấm **Lưu** và nhập lại mã OTP: thay đổi được ghi vào nhật ký Quản trị. Mỗi máy có khoá riêng nghe được địa chỉ trong câu trả lời cho lần gửi kế tiếp và dùng nó từ phiên Claude kế tiếp; `/ai-worker:help` khi đó ghi "Gemma, chạy trên máy chủ …". Để trống địa chỉ rồi bấm **Lưu** là tắt cho mọi máy.

Địa chỉ ghi ngay trên một máy (`"gemmaServer": {"url": "…", "model": "…"}` trong `config.js` của máy đó, hoặc trong `company.json` của gói cho nhóm, cạnh `"sharing"`) luôn thắng địa chỉ do trang Quản trị báo. Địa chỉ phải là `https://`; `http://` thường chỉ được nhận khi trỏ về chính máy đó, và không bao giờ được nhận từ bảng nhóm. Máy riêng cho Gemma thì file mẫu này chưa hỗ trợ.

**Thử từ một máy.** Nút Kiểm tra hỏi từ chính máy chủ, mà nhiều máy chủ không tự gọi được địa chỉ công khai của chính nó, nên cách chắc nhất là gửi một câu hỏi từ một máy có khoá riêng, ở mạng mà máy chủ tính là văn phòng (hoặc máy được cho gửi từ "Mọi mạng"). Trên macOS hay Linux, trong cửa sổ dòng lệnh; khoá đi qua một file, không bao giờ nằm trên dòng lệnh, và chữ gửi đi chỉ có hai từ:

```bash
H=$(mktemp) && python3 -c "import glob,json,os;print('Authorization: Bearer '+json.load(open(glob.glob(os.path.expanduser('~/.claude/plugins/store/ai-worker_ai-worker-*.json'))[0]))['deviceKey'])" > "$H" && curl -s -m 600 -H @"$H" -w '\nHTTP %{http_code}, %{time_total} s\n' https://aiworker.example.com/gemma/api/chat -d '{"model":"gemma4-26b-server","stream":false,"think":false,"messages":[{"role":"user","content":"Trả lời đúng hai chữ: xin chào"}]}'; rm -f "$H"
```

Kết quả tốt kết thúc bằng `HTTP 200`, bên trên là câu trả lời của Gemma. `401`: bảng nhóm không nhận khoá. `403`: máy bị tính là ở ngoài văn phòng và chưa được cho gửi từ mọi mạng. `502`: Caddy không gọi được Ollama. Câu trả lời đầu tiên có thể mất một phút vì model đang được nạp vào bộ nhớ.

**Một máy chủ phục vụ được bao nhiêu người** thì chưa đo: tuỳ card đồ hoạ của máy chủ. Không có card đồ hoạ thì cùng lắm vài token mỗi giây: bấm giờ một câu trả lời bằng `ollama run <mô hình> --verbose --think=false "…"` trước khi bảo mọi người dựa vào nó. Đo trên một máy ảo 16 nhân ảo không có card đồ hoạ: `gemma4:26b` viết khoảng 3,5 token mỗi giây với 8 luồng và đọc khoảng 16, nên một đoạn 150 chữ mất khoảng hai phút; `gemma4:31b` viết 0,4 token mỗi giây và mất mười phút. Trên máy như vậy Gemma chỉ phục vụ việc ngắn, mỗi lúc một người; muốn hơn thì dùng máy có card đồ hoạ. Ollama trả lời mỗi mô hình một yêu cầu một lúc trừ khi đặt `OLLAMA_NUM_PARALLEL` cao hơn (mỗi yêu cầu song song cần thêm bộ nhớ), và xếp các yêu cầu còn lại vào hàng theo thứ tự, tối đa `OLLAMA_MAX_QUEUE` (mặc định 512). Plugin chờ câu trả lời chín phút, rồi báo máy chủ đang bận. Hãy đo trên máy chủ của bạn trước khi bảo mọi người dựa vào nó: bấm giờ một yêu cầu bằng `curl` tới `/api/chat`, rồi vài yêu cầu cùng lúc.

**Khi không tới được máy chủ** từ một máy không có Gemma của riêng mình, người dùng được báo rõ tên máy chủ, và Claude tự làm việc đó. Không có gì bị gửi sang trợ lý khác thay thế.

**Tắt và gỡ.** Xoá trắng địa chỉ trên trang Quản trị rồi bấm **Lưu**: mọi máy bỏ nó ở lần gửi kế tiếp. Rồi xoá dòng `import gemma.caddy` khỏi khối của bảng nhóm (chỉ dòng đó: bản sao lưu cũ của file có thể thiếu những thay đổi về sau), chạy `caddy validate`, rồi `sudo systemctl reload caddy`. Muốn gỡ Ollama và các model, làm theo mục "Uninstall" trong tài liệu Linux của Ollama, và xoá thư mục `/etc/systemd/system/ollama.service.d/` nếu bạn đã tạo. Xoá model thì không lấy lại được.

## Gói cài plugin cho Windows (.msi)

Thay cho gói zip, máy nhân viên Windows có thể cài từ một file duy nhất, `AI-Worker-Plugin.msi`. File cài cho riêng người dùng, không cần quyền quản trị, và có mục gỡ trong Settings > Apps. Bản thân file giống nhau cho mọi nhóm: GitHub dựng nó với một chuỗi giữ chỗ, còn máy chủ của bạn điền địa chỉ của nó, mã gửi (`INGEST_KEY`) và khoá ký bản cập nhật đúng lúc quản trị tải về. Vì vậy mã gửi không bao giờ lên GitHub, và bạn không phải dựng gì trên máy mình.

1. **Lấy file về**, trên máy có repo và lệnh `gh` đã đăng nhập. Lệnh lấy lượt chạy đạt mới nhất của repo phát hành (việc `plugin-msi`), nơi Actions chạy miễn phí; bản fork truyền repo của mình: `bash packaging/windows-msi/fetch-msi.sh chủ/repo nhánh`.
   ```bash
   bash packaging/windows-msi/fetch-msi.sh
   ```
   Kết quả đúng: `Fetched AI-Worker-Plugin.msi ...`, và file nằm trong `server/menubar/` (không đưa vào git). Chép `server/` lên máy chủ và chạy `install.sh` như thường lệ. File mang plugin của phiên bản lúc dựng: lấy lại sau mỗi lần phát hành.
2. **Phát hành một lần** bằng `packaging/release.sh` trước khi phát file: máy chủ lấy khoá ký bản cập nhật từ bản phát hành mới nhất. Chưa phát hành thì plugin vẫn cài được nhưng không tự cập nhật bằng `/update`.
3. **Tải:** trang Quản trị, mục **Cài đặt**, thẻ **Máy nhân viên**, nút **Tải cho Windows**. Nút này chỉ hiện khi máy chủ có file. Lần tải nào cũng được ghi vào nhật ký Quản trị ("Tải gói cài plugin cho nhân viên"). File có mã gửi, như gói zip cho nhóm: chỉ phát trong nhóm.
4. **Trên máy nhân viên:** mở file và bấm **Install**. Nếu Windows báo "Windows protected your PC" (file chưa được ký), bấm **More info**, rồi **Run anyway**. Để nguyên ô **Finish the setup now** và bấm **Finish**: `AIWorkerSetup.exe` chạy `INSTALL-Windows.bat` không có cửa sổ dòng lệnh, và một cửa sổ tên **Cài AI Worker** hỏi ngôn ngữ (English / Tiếng Việt), AI Lead (kèm việc đăng nhập) và, với gói công ty, tên hiển thị, giống bộ cài Mac. Bấm **Cài đặt** thì chính cửa sổ đó cài và liệt kê các bước (chép, plugin, trợ lý, hỗ trợ từ xa...), kèm dòng đang chạy và nút **Xem nhật ký**; đăng nhập ChatGPT, đăng nhập Gemini, hai lệnh `/plugin` cần dán khi máy chưa có lệnh `claude`, và lỗi kèm nút **Chép nhật ký** đều hiện ở đó, không bao giờ trong cửa sổ dòng lệnh. Máy không mở được cửa sổ (Server Core, dòng lệnh từ xa, câu trả lời từ file) thì hỏi các câu đó trong cửa sổ dòng lệnh như cũ; đặt `AI_WORKER_NO_WINDOW=1` cũng hỏi ở đó. Kết quả đúng: cửa sổ kết thúc ở trang **Đã cài xong AI Worker** có nút **Đóng**, và trang Phiên của tôi mở khi đóng cửa sổ (nếu đã tích). Chạy lại cửa sổ này được từ menu Start, **Finish AI Worker setup**, ví dụ sau khi cài im lặng (`msiexec /i AI-Worker-Plugin.msi /qn`, không có màn hình cuối).
5. **Cập nhật** vẫn bằng `/ai-worker:update`. Cài `.msi` mới hơn đè lên bản cũ thì plugin vẫn giữ nguyên; chạy lại bước cài không bao giờ đưa về plugin cũ hơn bản `/update` đã cài.
6. **Gỡ cài:** Settings > Apps > **AI Worker plugin** > Uninstall. Việc gỡ bỏ đăng ký plugin khỏi Claude Code và xoá thư mục plugin cùng `company.json`; dữ liệu riêng của người dùng trong `%USERPROFILE%\.local\share\ai-worker` được giữ.
7. **Biểu tượng cạnh đồng hồ (Chia sẻ màn hình).** Khi job `plugin-msi` được đưa app thanh menu dựng trong cùng lượt chạy (`build-msi.ps1 -TrayApp`), file mang thêm `AI-Worker.msi`, và ở bản công ty, bước cài cài nó ở chế độ nhân viên sau khi cửa sổ cài đóng: cho riêng người dùng, không cần quyền quản trị, trỏ về bảng. Máy mà quản lý đã ghép app thì giữ nguyên. Không có nó thì `.msi` cài như trước. Menu và cách cập nhật: xem [Cho IT xem màn hình](#cho-it-xem-màn-hình-tuỳ-chọn).

Cần nhớ: file chưa được ký, và để nguyên cách này thì không ký được, vì máy chủ sửa file sau khi dựng. Khi mọi máy đã cài xong, có thể đặt `SHARED_KEY_MODE=known-only` trong `/etc/ai-worker.env` để một bản file bị lộ không thêm được máy mới. Gói zip và file `.bat` vẫn còn, làm đường dự phòng và cho macOS, Linux.

## Biểu tượng thanh menu cho quản lý

Quản lý thấy ngay trên thanh menu có bao nhiêu người đang chờ trả lời, không cần mở bảng: app riêng trên macOS, app cạnh đồng hồ trên Windows (cài từ file .msi, không cần quyền quản trị), biểu tượng trên thanh trên cùng của Ubuntu (gói .deb). Bấm vào là mở khung nhỏ có Đang chờ, Đang làm, Hạn mức, Chi phí hôm nay và Cài đặt. Chi tiết: [docs/menu-bar-spec.vi.md](menu-bar-spec.vi.md).

- **Tải về:** trang Quản trị, mục **Cài đặt**, thẻ **Quản trị và quản lý**: "Tải cho macOS" (AI-Worker.pkg, app kèm Tunnel, khi `dist/AI-Worker.pkg` do `packaging/tunnel/build-pkg.sh` dựng đã được chép vào cạnh `MENUBAR_MAC_APP`; không thì .dmg khi máy chủ có app đã dựng, không nữa thì .zip, kèm AI-Worker-tunnel.pkg khi có Tunnel), "Tải cho Windows" (.msi khi máy chủ có, không thì file cài PowerShell cũ "AI-Worker-windows.zip"), "Tải cho Ubuntu (.deb)" (mỗi kiến trúc máy chủ có gói đường hầm một gói, biểu tượng kèm Tunnel; không có thì chỉ biểu tượng). Các file .zip cũ chỉ hiện khi máy chủ không có .dmg hay .msi. Chưa đặt `MENUBAR_MAC_APP` thì "Tải cho macOS" phát gói cài dựa trên SwiftBar, không phải app.
- **Ubuntu:** mở file .deb bằng App Center, hoặc `sudo apt install ./ai-worker-menubar.deb`; apt tự cài thư viện AppIndicator, biểu tượng tự chạy mỗi lần đăng nhập, `sudo apt remove ai-worker-menubar` là gỡ.
- **Ghép máy:** quản lý bấm biểu tượng rồi nhập tài khoản và mã 6 số của chính mình; mỗi tài khoản ghép tối đa 2 máy. Quản lý chưa có tài khoản thì đọc mã trên biểu tượng cho quản trị nhập ở mục Thiết bị và khoá đã ghép.
- **App macOS được dựng một lần cho mỗi nhóm** trên một máy Mac có Command Line Tools của Apple, rồi máy chủ phát app đó:

```bash
bash server/menubar/macos-app/build.sh https://dia-chi-bang-cua-ban auto "AI Worker"
```

Chép `server/menubar/macos-app/dist/*-menu-bar-mac-app.zip` lên máy chủ và đặt `MENUBAR_MAC_APP` là đường dẫn tới nó trong file env. App dùng chữ ký tạm, nên lần mở đầu phải vào System Settings > Privacy & Security > Open Anyway một lần.

- **Lịch sử phiên bản** trong Cài đặt của khung lấy từ `server/menubar/app-news.json`: mỗi lần app đổi một mục, mới nhất trước, ghi số bản app trên từng hệ và ghi chú ngắn tiếng Anh, tiếng Việt; thêm một mục khi app đổi.
- **Bản mới:** mỗi app có số bản riêng trong `server/menubar/app-versions.json` (`mac`, `windows`, `linux`); nâng số đó khi app đổi (số Windows phải bằng `AppVersion` trong `server/menubar/windows-app/Program.cs`, có bài kiểm). App đã cài so số này với bản máy chủ đang phát và hiện **Cập nhật lên bản …** trong menu, kèm một thông báo. Số bản Mac đọc từ chính file .zip, nên sau khi đổi app Mac phải dựng lại và chép file .zip mới; số Windows chỉ tính khi có `AI-Worker.msi` trên máy chủ, nên lấy lại bằng `fetch-msi.sh`; gói .deb do máy chủ dựng nên luôn khớp. App chỉ chỉ chỗ tải: không có gì tự cài, trừ app Mac dưới đây.
- **App Mac tự cập nhật** khi máy chủ có gói có chữ ký. `build.sh` tạo một khoá ký trên máy Mac dựng app (`~/.ai-worker/mac-app-signing-key`, kèm mật khẩu nó hỏi một lần), đặt nửa công khai vào trong app, và ghi `*.zip.manifest` (số bản, sha256, cỡ) cùng `*.zip.manifest.sig` cạnh file .zip. Chép cả hai cạnh file .zip trên máy chủ. App đã ghép khi đó tải gói bằng vé dùng một lần, kiểm chữ ký bằng khoá nó mang theo, kiểm cỡ, sha256, đúng app này và mới hơn, tự thay rồi mở lại, và trả bản cũ về nếu bản mới không chạy; menu và Cài đặt hiện tiến trình. Khoá không bao giờ lên máy chủ, nên máy chủ bị chiếm cũng không làm app cài thứ khác được. Giữ kỹ khoá: app ký bằng khoá mới phải cài tay một lần.
- **Windows và Ubuntu tự cập nhật** bằng khoá phát hành (`~/.ai-worker-keys/main`, như `packaging/release.sh`). Sau `fetch-msi.sh`, chạy `bash packaging/sign-app-updates.sh`: nó ký `AI-Worker.msi` và `AI-Worker-linux-app.tar` và ghi `server/menubar/update-signers`, rồi chép `server/` lên máy chủ. App Windows mang khoá công khai do GitHub ghi từ biến của repo `APP_UPDATE_SIGNERS` (Settings > Secrets and variables > Actions > Variables; nội dung file `allowed_signers` của bạn); thiếu biến này thì app chỉ báo có bản mới. Ubuntu hỏi mật khẩu máy mỗi lần cập nhật.

## Tiện ích trình duyệt cho quản lý

Tiện ích cho Chrome hoặc Edge hiện trên biểu tượng số người đang chờ trả lời; bấm vào là mở đúng khung nhỏ của các app thanh menu. Tiện ích chỉ đọc một phần những gì màn hình treo tường thấy, không giữ mật khẩu, OTP hay cookie đăng nhập. Chi tiết: [docs/chrome-extension-spec.vi.md](chrome-extension-spec.vi.md).

1. **Đóng gói** trên máy giữ repo: `bash packaging/build-extension.sh` tạo `server/menubar/AI-Worker-extension.zip`; chép `server/` lên máy chủ và chạy `install.sh`, trang Quản trị hiện nút **Tiện ích Chrome, Edge** ở mục **Cài đặt**, thẻ **Quản trị và quản lý**. Sửa tiện ích thì chạy lại lệnh này.
2. **Cài tay** trên máy quản lý: giải nén file đó (hoặc chép thư mục `extensions/manager/`), mở `chrome://extensions` (Edge: `edge://extensions`), bật Developer mode, bấm "Load unpacked" rồi chọn thư mục đó.
3. **Ghép:** bấm biểu tượng, nhập địa chỉ dùng để mở bảng (ví dụ `https://aiworker.example.com`), cho phép truy cập đúng trang đó khi trình duyệt hỏi, rồi đọc mã 8 số cho quản trị.
4. **Quản trị duyệt** ở trang Quản trị, mục Thiết bị và khoá đã ghép, như với màn hình; dòng đó được ghi "Tiện ích trình duyệt". Gỡ ghép ở đó thì trong vòng một phút tiện ích báo "chưa ghép".

Đã ghép thì cửa sổ nhỏ chính là khung nhỏ của các app thanh menu (năm thẻ, Cài đặt có thông báo, ngôn ngữ và bỏ ghép). Cửa sổ chạy bản chép của `server/static/mini.js`, `mini.css` và logo, để trong `extensions/manager/mini/`: sửa các file đó thì chép lại (`cp server/static/mini.js server/static/mini.css extensions/manager/mini/`, và chép `server/menubar/icons/generic-black.png`, `generic-white.png` thành `extensions/manager/mini/logo-black.png`, `logo-white.png`), rồi phát lại thư mục.

Thử: `node tests/extension/check-extension.js` (chạy webhook trên máy với người giả, và báo lỗi khi bản chép khác bản gốc).

## Đăng nhập bằng Telegram (tuỳ chọn)

Ai dùng Telegram hằng ngày có thể đăng nhập bảng nhóm bằng nút của Telegram thay vì gõ tên và mã. Tắt cho tới khi bạn cài; tên và mã 6 số luôn dùng được, và thao tác quản trị vẫn hỏi mã.

1. **Tạo bot** (trong app Telegram, điện thoại hay máy tính đều được):
   1. Tìm **@BotFather** và mở đúng tài khoản có dấu tích xanh.
   2. Gửi `/newbot`. BotFather hỏi tên: gõ tên người dùng sẽ thấy khi xác nhận đăng nhập, ví dụ `AI Worker`.
   3. BotFather hỏi username: gõ một tên kết thúc bằng `bot` và chưa ai dùng, ví dụ `congtyban_aiworker_bot`. Nếu báo đã có người dùng thì thử tên khác.
   4. BotFather trả lời "Done! Congratulations on your new bot", trong đó có dòng **"Use this token to access the HTTP API:"** và ngay sau là **token** (khoá của bot), dạng `1234567890:AAH...`. Giữ tin nhắn này để dùng ở bước 3. Token ký được lần đăng nhập của bất kỳ ai: không dán vào chat, không chụp màn hình.
   5. Tuỳ chọn: gửi `/setuserpic`, chọn bot rồi gửi logo của tổ chức, để người dùng nhận ra bot khi xác nhận.
2. **Gắn bot với địa chỉ bảng nhóm** (vẫn trong @BotFather): gửi `/setdomain`, chọn bot, rồi gửi tên miền bảng nhóm, không có `https://`, ví dụ `aiworker.example.com`. Đúng là: "Success! Domain updated."
3. **Khai token và username cho máy chủ.** Trên máy tính của bạn, chạy lệnh sau; lệnh hỏi token mà không hiện token lên màn hình:
   ```bash
   ssh -t <tài-khoản-ssh>@<IP-hoặc-tên-máy-chủ> 'read -rsp "Bot token: " T; echo; read -rp "Bot username (no @): " N; printf "TELEGRAM_BOT_TOKEN=%s\nTELEGRAM_BOT_NAME=%s\n" "$T" "$N" | sudo tee -a /etc/ai-worker.env >/dev/null && sudo systemctl restart ai-worker-webhook && echo DONE'
   ```
   Ở dòng `Bot token:` dán token ở bước 1.4 rồi Enter (màn hình không hiện gì là đúng). Ở dòng `Bot username (no @):` gõ username ở bước 1.3, ví dụ `congtyban_aiworker_bot`. Đúng là: hiện `DONE`, và trang đăng nhập có nút **Log in with Telegram** dưới chữ "hoặc".
   Hoặc sửa file bằng tay với `sudo nano /etc/ai-worker.env`, thêm hai dòng dưới đây, lưu lại, rồi chạy `sudo systemctl restart ai-worker-webhook`:
   ```
   TELEGRAM_BOT_TOKEN=<token>
   TELEGRAM_BOT_NAME=<username của bot, không có @>
   ```
4. **Mỗi người liên kết một lần:** đăng nhập bằng tên và mã, mở `/telegram` (hoặc nút **Telegram** trên bảng chi tiết), nhập mã 6 số, bấm **Log in with Telegram** và xác nhận trong Telegram. Lần sau chỉ cần bấm nút đó ở trang đăng nhập.

Với việc này máy chủ không bao giờ gọi Telegram: nút đưa trình duyệt sang trang đăng nhập của Telegram rồi quay về, máy chủ chỉ kiểm chữ ký bằng token. Trang đăng nhập không nạp gì từ Telegram. Một lần đăng nhập đã ký chỉ nhận trong 5 phút và một lần. Nếu văn phòng không vào được Telegram thì đăng nhập bằng tên và mã. Quản trị xem ai đã liên kết Telegram ở `/admin` và gỡ được ở đó; cấp lại khoá hoặc chuyển tài khoản sang treo tường cũng gỡ liên kết.

## Hỏi bảng qua Telegram (tuỳ chọn)

Quản lý không viết code có thể hỏi bảng từ một chat Telegram trên điện thoại: bấm **Ai đang chờ** hoặc **Chi phí**, hoặc gõ "ai đang chờ lâu nhất?", và một bot trả lời từ số liệu của bảng. Không mô hình AI nào đọc câu hỏi. Một nút, một lệnh hay một từ khoá chọn một trong năm câu trả lời cố định, nên không tốn tiền, không cần khoá API và không bịa được con số nào. Tắt cho tới khi bạn bật.

**Bật là bạn chấp nhận điều gì.** Với mỗi chat được quản trị duyệt, những gì chat đọc sẽ đi qua máy chủ của Telegram và nằm lại trong chat đó trên điện thoại của người dùng: số gộp của cả đội và từng văn phòng, hoặc tên, trạng thái, chi phí và hạn mức của từng người khi quản trị chọn như vậy. Không bao giờ có email, IP hay mã máy. Telegram là bên thứ ba, và chat với bot không được mã hoá đầu cuối.

**Nó được dựng thế nào.** Một dịch vụ nhỏ thứ hai trên máy chủ, `ai-worker-telegram`, hỏi Telegram xem có tin mới không. Nó chỉ kết nối đi ra, nên không phải mở gì ở Caddy hay tường lửa, và bảng không có địa chỉ công khai vẫn dùng được. Chính webhook vẫn không bao giờ kết nối ra ngoài: tiến trình bot đưa từng tin cho webhook trên cùng máy rồi gửi lại thứ webhook trả lời. Tiến trình bot chạy dưới người dùng riêng, chỉ cầm token của bot chứ không cầm gì của bảng, và chỉ tới được chính máy này, các máy chủ DNS của nó và các mạng của Telegram.

1. **Tạo một bot riêng cho việc này** (trong app Telegram, điện thoại hoặc máy tính): tìm **@BotFather**, gửi `/newbot`, gõ tên hiển thị rồi một tên đăng nhập kết thúc bằng `bot`. BotFather trả lời kèm token, có dạng `1234567890:AAH...`. Sau đó gửi `/setjoingroups`, chọn bot và chọn **Disable**: bot chỉ trả lời trong chat riêng. Hãy tạo bot riêng, đừng dùng lại bot đăng nhập: token của bot đăng nhập ký được lần đăng nhập của bất kỳ ai, không nên để nó nằm cùng một tiến trình nói chuyện với Internet.
2. **Bật.** Trên máy chủ, thêm dòng `TELEGRAM_ASK=1` vào `/etc/ai-worker.env` (`sudo nano /etc/ai-worker.env`), rồi chạy `sudo bash install.sh` trong thư mục `server/`. Kết quả đúng: bộ cài báo chưa có token của bot và nêu tên file `/etc/ai-worker-telegram.env`.
3. **Đưa token cho nó.** Trong thư mục `server/`, chạy lệnh này; nó hỏi token mà không hiện lên màn hình:
   ```bash
   printf "Bot token: "; read -rs T; echo; sudo sed -i "s|^TELEGRAM_ASK_TOKEN=.*|TELEGRAM_ASK_TOKEN=$T|" /etc/ai-worker-telegram.env; unset T; sudo bash install.sh
   ```
   Tại `Bot token:` dán token ở bước 1 rồi bấm Enter (không hiện gì là đúng). Hoặc tự sửa file bằng `sudo nano /etc/ai-worker-telegram.env` rồi chạy lại `sudo bash install.sh`. Kết quả đúng: `✔ Tiến trình bot Telegram đang chạy.`, và ở `/admin`, mục **Thiết bị và khoá đã ghép**, có một dòng cho biết bot đang đọc tin kèm tên của nó.
4. **Mỗi người nối một lần.** Họ mở bot trong Telegram, bấm **Start** và đọc mã 8 số bot đưa cho quản trị. Quản trị mở `/admin`, vào **Thiết bị và khoá đã ghép**, gõ mã và bấm **Xem yêu cầu**. Thẻ hiện tên và số Telegram của người đó, cùng tài khoản bảng mà Telegram ấy đã liên kết, nếu có. Quản trị chọn chat được đọc gì, đặt tên rồi bấm **Duyệt**. Người đó gửi một tin bất kỳ: bot chào và hiện các nút.

**Cần biết.**

- **Lệnh:** `/waiting`, `/cost`, `/offices`, `/team`, `/quota`, `/alerts`, `/help` và `/stop`. Người nói tiếng Việt còn có `/cho`, `/chiphi`, `/vanphong`, `/tongquan`, `/hanmuc` và `/baocho`. Câu gõ tự do chạy được khi có một từ khoá như "chờ", "tốn", "chi phí" hay "văn phòng"; còn lại thì nhận danh sách lệnh. Từ đơn tiếng Việt phải gõ có dấu, cụm hai từ trở lên thì không dấu cũng được. Câu trả lời theo ngôn ngữ của tin nhắn, rồi tới ngôn ngữ app Telegram của người đó.
- **Chat đọc được gì** là do quản trị chọn lúc duyệt: chỉ số gộp của cả đội và từng văn phòng, hay cả từng người. Với số gộp, các văn phòng dưới 3 người dùng chung một dòng.
- **Chat chưa được quản trị duyệt thì không đọc được gì.** Gửi `/stop` trong chat, hoặc bấm **Gỡ ghép** ở trang Quản trị, là chat dừng ngay. Chat hết hạn sau 30 ngày không dùng, và tối đa sau 1 năm. Tối đa 50 chat, mỗi chat 20 tin trong 10 phút.
- **Mỗi câu trả lời có số liệu được ghi nhật ký 3 tháng** và hiện ở trang Quản trị, mục **Các lần công cụ AI và chat Telegram đọc bảng**: chat nào và lệnh nào. Chữ người dùng gõ không bao giờ được lưu hay ghi nhật ký.
- **Trên điện thoại:** dòng đầu không bao giờ có tên người, vì điện thoại hiện dòng đó trên màn hình khoá. Mọi người chụp màn hình và chuyển tiếp được tin của bot. Muốn chặn thì bỏ tích ô **Cho chụp màn hình và chuyển tiếp tin của bot** trong mục **Thiết bị và khoá đã ghép** trên trang Quản trị: khi đó các app Telegram không cho chuyển tiếp, lưu hay chụp màn hình tin của bot (Telegram cho cả ba hoặc không cái nào). Công tắc chỉ có tác dụng với tin gửi sau khi đổi. Trên Android, app Telegram chặn chụp màn hình cả chat khi trong đó còn một tin bị chặn: sau khi cho chụp lại, xoá lịch sử chat trong app (bấm tên bot, **Xoá lịch sử**) rồi gửi lại một lệnh. Đó không phải lời bảo đảm: trên máy tính vẫn chụp được màn hình, và màn hình nào cũng có thể bị chụp lại bằng máy khác.
- **Bot không bao giờ hỏi mã đăng nhập hay mật khẩu.** Hãy dặn mọi người điều đó: ai lấy được token có thể nhắn cho họ dưới tên bot.
- **Nếu trang Quản trị báo máy chủ không tới được Telegram:** thử ngay trên máy chủ bằng `curl -sS -m 10 -o /dev/null -w "%{http_code}\n" https://api.telegram.org`. Ra một con số nghĩa là tới được Telegram, và thứ đang chặn là giới hạn mạng của dịch vụ bot: có thể Telegram đã đổi mạng. Ghi danh sách của riêng bạn vào `TELEGRAM_NETS=` trong `/etc/ai-worker-telegram.env`, các địa chỉ cách nhau bằng dấu phẩy, hoặc `any` để bỏ giới hạn, rồi chạy lại `install.sh`. Danh sách mặc định là của chính Telegram, lấy từ [core.telegram.org/resources/cidr.txt](https://core.telegram.org/resources/cidr.txt), đọc ngày 2026-11-16.
- **Nếu lộ token:** gửi `/revoke` cho @BotFather, rồi ghi token mới như ở bước 3. Người có token đọc được những gì mọi người gửi cho bot từ lúc đó và nhắn cho họ dưới tên bot. Họ không đọc được bảng: máy chủ chỉ trả lời chat đã được quản trị duyệt.
- **Muốn tắt:** đổi dòng đó thành `TELEGRAM_ASK=0` trong `/etc/ai-worker.env` rồi chạy lại `install.sh`. Dịch vụ bị gỡ. Nếu không dùng lại thì xoá luôn `/etc/ai-worker-telegram.env` và gửi `/deletebot` cho @BotFather.

**Thử trên máy của bạn trước.** Với bảng mẫu, trong một cửa sổ lệnh:

```bash
python3 -c "import secrets; print(secrets.token_urlsafe(32))" > /tmp/ai-worker-ask-key && TELEGRAM_ASK=1 TELEGRAM_ASK_KEY="$(cat /tmp/ai-worker-ask-key)" python3 server/demo.py
```

và trong cửa sổ thứ hai, nơi nó hỏi token mà không hiện lên màn hình:

```bash
printf "Bot token: "; read -rs TELEGRAM_ASK_TOKEN; echo; export TELEGRAM_ASK_TOKEN; TELEGRAM_ASK_KEY="$(cat /tmp/ai-worker-ask-key)" PORT=8799 python3 server/telegram_bot.py
```

Khi đó tên của các nhân viên giả lập sẽ đi qua Telegram. Đăng nhập `http://127.0.0.1:8799` bằng tài khoản `demo` với mã hiện ở cửa sổ thứ nhất, rồi duyệt chat của bạn ở `/admin`.

**Đã thử tới đâu.** Với Telegram thật, chạy tay trên macOS như trên: ghép một chat, các nút, menu lệnh, và câu trả lời bằng cả hai ngôn ngữ. Dịch vụ do bộ cài dựng, cùng người dùng riêng và giới hạn mạng của nó, được bài kiểm cài đặt trên Ubuntu (`tests/linux/test-server.sh`) kiểm và đã được cài lên một máy chủ thật, nơi bot tới được Telegram qua giới hạn mạng và một chat chỉ đọc số gộp đã được ghép. Trên điện thoại, app Telegram không cho chuyển tiếp câu trả lời. Chat đọc từng người đã được thử ở đó một lần, ngày 2026-11-17: câu trả lời về chi phí nêu tên người có chi phí cao nhất và cho mỗi văn phòng một dòng riêng. Câu trả lời về người đang chờ và về hạn mức có kèm tên thì chưa thấy, vì lúc đó không ai chờ và chưa ai gần hết hạn mức.

### Khung của bảng bên trong Telegram (tuỳ chọn)

Chat đã được duyệt còn có thể mở khung nhỏ của biểu tượng thanh menu ngay bên trong Telegram: số người đang chờ, biểu đồ chi phí 7 ngày, và các thẻ Đang chờ, Đang làm, Hạn mức, Chi phí. Đây là một Telegram Mini App: Telegram hiện nút menu của bot là **AI Worker**, bấm vào là mở khung. Tắt cho tới khi bạn bật, và khi bật thì chỉ cho những chat quản trị cho phép từng cái một.

**Bật lên thì có gì thay đổi.** Khung là một trang của bảng, mở bằng trình duyệt có sẵn trong Telegram trên điện thoại hay máy tính của người đó. Số liệu đi thẳng từ bảng tới trình duyệt đó qua HTTPS, không qua máy chủ của Telegram; Telegram chỉ biết là khung đã được mở. Vì vậy điện thoại phải tới được bảng: với khối Caddy mẫu, nghĩa là đang ở một mạng có trong danh sách IP được vào (các văn phòng của bạn). Ở ngoài các mạng đó, khung báo không tới được máy chủ, còn các nút của chat vẫn dùng bình thường, trừ khi bạn mở riêng các đường của khung cho mọi mạng ([bên dưới](#mở-khung-từ-ngoài-văn-phòng)).

1. **Bật lên.** Việc hỏi bảng qua Telegram phải đang chạy (mục trên). Thêm hai dòng này vào `/etc/ai-worker.env`, thay `aiworker.example.com` bằng domain bảng của bạn, rồi chạy `sudo bash install.sh` trong thư mục `server/`:
   ```
   TELEGRAM_APP=1
   TELEGRAM_APP_URL=https://aiworker.example.com/tg/app
   ```
   Bộ cài ghi thêm `TELEGRAM_APP_KEY` bên cạnh: một khoá nó suy ra từ khoá bot theo quy tắc của Telegram. Webhook dùng khoá này để kiểm phần Telegram ký cho khung, và không dùng được nó để điều khiển bot; bản thân khoá bot vẫn chỉ ở tiến trình bot. Kết quả đúng: không có dòng nào nói về `TELEGRAM_APP_URL`, và ở `/admin`, mục **Thiết bị và khoá đã ghép**, mỗi chat Telegram có nút **Cho mở khung**.
2. **Cho phép một chat.** Bấm **Cho mở khung** ở dòng của chat đó rồi xác nhận. Kết quả đúng: dòng ghi *mở được khung*, và trong vòng một phút nút menu của chat trong Telegram đổi thành **AI Worker**. Nếu Telegram vẫn hiện menu cũ, đóng chat rồi mở lại.
3. **Mở khung.** Trong chat, bấm **AI Worker** cạnh ô nhập tin. Kết quả đúng: khung hiện cùng các con số như biểu tượng thanh menu.

**Cần biết.**

- **Ai được mở:** chỉ chat đã được quản trị duyệt và cho mở khung. Chat được đọc từng người thấy từng cái tên, như màn hình treo tường; chat chỉ đọc số gộp nhận số đếm và chi phí của cả team, cộng sẵn trên máy chủ, không có tên ai, và mỗi thẻ chỉ hiện một dòng số tổng.
- **Cách kiểm:** Telegram ký vài trường cho khung (ai mở, lúc nào) và đặt chúng sau dấu `#` của địa chỉ, nên chúng không bao giờ vào nhật ký nào. Trang đổi chúng một lần lấy một phiên, sống một giờ sau lần dùng cuối, tối đa 12 giờ, chỉ nằm trong bộ nhớ máy chủ: không có cookie. Các trường cũ hơn 5 phút bị từ chối.
- **Kết thúc:** **Thôi mở khung** hay **Gỡ ghép** ở trang Quản trị, `/stop` trong chat, hoặc **Ngắt chat này** trong phần cài đặt của khung, đều đóng ngay mọi khung đang mở của chat đó. Khởi động lại máy chủ cũng kết thúc các phiên: đóng khung rồi mở lại.
- **Trong nhật ký:** mỗi lần mở, mỗi lần bị từ chối, và mỗi lần quản trị cho phép hay thôi cho một chat, hoặc cho nó mở từ mọi mạng. Chữ ký sai hay cũ được ghi một lần cho mỗi địa chỉ trong 10 phút, và tối đa 30 lần trong 10 phút cho mọi địa chỉ cộng lại; quá mức đó thì một dòng có lý do `many` báo còn nữa bị từ chối, để một lượt quét từ nhiều địa chỉ không vùi lấp nhật ký. Không bao giờ có các trường Telegram đã ký.
- **Tắt đi:** bỏ dòng `TELEGRAM_APP=1` rồi chạy lại `install.sh`. Các đường dưới `/tg/` trả 404, và nút menu trở về menu thường ở lần chạy kế tiếp của tiến trình bot.
- **Nếu khung hiện chữ *Forbidden*:** chữ đó do Caddy trả, không phải do bảng: điện thoại tới máy chủ bằng một IP không có trong danh sách. Văn phòng có nhiều đường Internet có thể đẩy Telegram ra bằng đường danh sách chưa có, dù trình duyệt của điện thoại vào được. Xem IP bị Caddy chặn bằng `sudo grep '/tg/app' /var/log/caddy/aiworker.log | tail -3` (trường `remote_ip`), và chỉ thêm IP đó vào dòng `remote_ip` khi nó là đường Internet của chính bạn; nếu không phải (proxy đặt trong Telegram, VPN), hãy tắt thứ đó.
- **Mở từ ngoài văn phòng:** xem phần kế tiếp.

#### Mở khung từ ngoài văn phòng

Khi dùng 4G hay ở nhà, điện thoại tới bằng một IP không có trong danh sách của Caddy, nên khung hiện *Forbidden*. Bạn có thể cho riêng các đường của khung vào từ mọi nơi, còn mọi thứ khác của bảng vẫn nằm sau danh sách. Đây là quyết định đưa một phần bảng ra Internet: hãy quyết định khi đã biết rõ.

**Mở ra thì lộ gì.** Không có phiên thì các đường này không đưa ra số liệu nào: trang và ba file của nó không chứa số, và phiên chỉ được cấp cho các trường Telegram đã ký cho một chat quản trị đã cho mở khung, cũ nhất 5 phút. Chữ ký sai bị từ chối và bị tính vào IP, IP đó bị chặn một lúc sau nhiều lần bị từ chối; IP máy chủ đếm là IP Caddy thấy, nên bên gửi không tự chọn được. Điều thay đổi là khoá của bot, cùng `TELEGRAM_APP_KEY` suy ra từ nó, trở thành thứ duy nhất đứng giữa Internet và những gì các chat được cho phép đọc, trong khi trước đây còn danh sách IP chắn phía trước. Ai biết bảng tồn tại cũng có thể làm đầy nhật ký bằng các lần bị từ chối từ nhiều IP.

1. **Giữ một bản sao:** `sudo cp /etc/caddy/aiworker.caddy /etc/caddy/aiworker.caddy.bak-tg`.
2. **Thêm ba khối vào trong khối `@outside` của bạn**, cạnh dòng `not remote_ip` và các khối `not { ... }` nó đã có. Khối chú thích có `method GET` trong `server/aiworker.caddy` cho thấy chúng nằm ở đâu:
   ```
   	not {
   		method GET
   		path /tg/app /tg/app.js /tg/mini.js /tg/mini.css /tg/data /tg/state /tg/phone
   	}
   	not {
   		method POST
   		path /tg/session /tg/settings /tg/unpair /tg/phone-pair /tg/phone-unpair /tg/approve
   	}
   	not {
   		method POST
   		path /phone/code /approve/away /approve/open /approve/poll
   		header Authorization "Bearer awd1.*"
   	}
   ```
   Khối thứ ba cho một máy ở ngoài văn phòng ghép với điện thoại (`/ai-worker:phone`) và, khi có `PHONE_APPROVE=1`, hỏi điện thoại trong chế độ rời máy; nó chỉ nhận khoá riêng của một máy.
   Ghi từng đường một, đừng ghi `/tg/*`: như vậy một đường mới thêm dưới `/tg/` sau này vẫn nằm sau danh sách cho tới khi bạn quyết định khác. Nếu `@outside` của bạn vẫn là một dòng như mẫu, đổi nó thành một khối trước, như trong khối chú thích đó.
3. **Kiểm rồi nạp lại:** `sudo caddy validate --config /etc/caddy/Caddyfile` (kết quả đúng: `Valid configuration`), rồi `sudo systemctl reload caddy`.
4. **Cho chat vào từ ngoài:** ở `/admin`, trên dòng của chat, bấm **Mọi mạng** rồi xác nhận bằng mã của bạn. Kết quả đúng: dòng ghi *mở được khung · Mọi mạng*. Chat bạn không cho vẫn chỉ mở được khung từ văn phòng, và ở ngoài thì khung báo như vậy. Bảng biết một yêu cầu tới từ ngoài khi Caddy đánh dấu nó (các dòng `@away` của mẫu, `X-AiWorker-Away`) hoặc khi `OFFICE_NETS` được đặt trong `/etc/ai-worker.env`; không có cái nào thì mọi chat được cho phép đều mở khung từ bất cứ đâu Caddy cho vào, và nút này không thay đổi gì. **Chỉ văn phòng** trên cùng dòng, hoặc **Thôi mở khung**, là lấy lại.
5. **Thử từ điện thoại dùng 4G:** trong chat, bấm **AI Worker**; kết quả đúng: khung hiện số liệu. Trong trình duyệt của điện thoại, mở địa chỉ của bảng; kết quả đúng: vẫn là *Forbidden*.
6. **Giữ phạm vi hẹp:** chỉ cho mở khung với những chat cần, và chỉ bật **Mọi mạng** cho người cần dùng khi ở ngoài văn phòng, và nhờ người dùng các chat đó bật xác minh hai bước của Telegram. Để `/etc/ai-worker.env` chỉ root đọc được. Nếu nghĩ khoá bot đã lộ, gửi `/revoke` cho @BotFather, đặt khoá mới vào rồi chạy lại `install.sh`: bộ cài ghi một `TELEGRAM_APP_KEY` mới.

Muốn đóng lại, chép `aiworker.caddy.bak-tg` về chỗ cũ rồi nạp lại Caddy. Muốn dừng ngay một chat mà không đụng Caddy, bấm **Thôi mở khung** ở trang Quản trị. Telegram bản web, chạy bên trong một trang của web.telegram.org, không mở được khung: bảng từ chối hiện bên trong trang của trang web khác. Các app Telegram trên điện thoại và máy tính thì mở được.

**Đã thử tới đâu.** Phần kiểm chữ ký của Telegram, phiên, giới hạn và nút menu có bài test máy chủ (`server/test_webhook.py`, `TelegramApp`; `server/test_telegram_bot.py`, `MenuButtons`), còn khoá do bộ cài ghi có bài test cài trên Ubuntu. Bản thân khung đã được xem trong trình duyệt ở khổ điện thoại và máy tính, với các trường do bài test ký. Ngày 2026-11-18 đã bật trên một máy chủ thật: sau khi quản trị cho phép một chat, nút menu của bot đổi thành **AI Worker**, và trong Telegram Desktop trên máy Mac ở mạng văn phòng khung mở ra với số liệu của bảng. Trên một điện thoại Android dùng Wi-Fi văn phòng, lúc đầu khung hiện chữ *Forbidden* của proxy: văn phòng có nhiều đường Internet, và Telegram đi ra bằng một đường chưa có trong danh sách của Caddy, trong khi trình duyệt của điện thoại đi bằng đường khác. Thêm IP của đường đó vào danh sách xong thì khung mở được trên điện thoại. Ngày 2026-11-28 hai khối ở trên được thêm vào máy chủ đó: một điện thoại dùng 5G mở được khung với số liệu, và từ một mạng có trong danh sách, một chữ ký làm giả bằng tay bị từ chối. Chưa thử trên iPhone, và sau đó chưa mở trang chính của bảng từ điện thoại ấy để xem nó vẫn bị chặn.

### Tin báo khi có người chờ quá lâu (tuỳ chọn, theo từng chat)

Khi chat đã được kết nối (mục trên), nó có thể nhờ bot tự nhắn trước: một tin khi có người chờ trả lời lâu hơn mức chat đã chọn. Không cần bật gì trên máy chủ; mỗi chat tự bật cho mình, và tắt cho tới lúc đó.

- **Bật:** gửi `/baocho 10` cho bot (hoặc `/alerts 10`; 5, 15, 30, 60 cũng được), hoặc trong khung bảng bên trong Telegram, mở **Cài đặt** và đánh dấu **Nhắn tôi khi có người chờ quá**. `/baocho tat` (`/alerts off`) hoặc bỏ dấu ở ô đó là tắt; chỉ gửi `/baocho` thì bot cho biết đang bật hay tắt.
- **Nhận được gì:** mỗi lần chờ chỉ báo một lần. Nhiều lần chờ gộp trong một tin. Mỗi chat tối đa một tin mỗi 5 phút, 6 tin mỗi giờ, 30 tin mỗi ngày, và không gửi từ 19:00 tới 07:00 theo múi giờ của bảng; lần chờ vượt mức ban đêm không được báo vào sáng hôm sau. Lần chờ quá 4 giờ, hoặc người đã ngoại tuyến, được coi là phiên bỏ mở và không báo.
- **Nội dung:** dòng đầu không nêu tên ai (điện thoại hiện dòng này trên màn hình khoá): có bao nhiêu người chờ quá số phút của chat. Sau đó, với chat đọc từng người, là từng cái tên như màn hình treo tường hiện kèm số phút; chat chỉ đọc số gộp thì chỉ nhận con số. Chat được mở khung có thêm nút **AI Worker** dưới tin để mở khung.
- **Trong nhật ký:** mỗi tin, kèm chat và số người, không bao giờ ghi là ai.
- **Thay đổi gì:** từ nay bot tự nhắn vào chat mà không cần được hỏi. Tên và số phút trong các tin này đi qua máy chủ của Telegram và nằm lại trong chat, như câu trả lời cho các câu hỏi của chính chat đó. Những gì bot đã báo được giữ trong bộ nhớ: sau khi máy chủ khởi động lại, một lần chờ còn đang diễn ra có thể được báo thêm một lần.

**Đã thử tới đâu.** Có bài test máy chủ (`server/test_webhook.py`, `AlertRules` và `TelegramAlerts`; `server/test_telegram_bot.py`, `MenuButtons`) và đã thử trên bảng mẫu; chưa thử trên máy chủ thật.

### Mã niêm phong của ngày cho quản trị (tự động)

Mỗi ngày tổng chi phí được niêm phong vào nhật ký sau một tuần (xem [OPERATIONS.vi.md](OPERATIONS.vi.md)). Khi bot đã chạy, chat có Telegram liên kết với tài khoản **quản trị** trên bảng nhận một tin ngắn vào buổi sáng đầu tiên sau khi một ngày được niêm phong (từ 07:00 theo múi giờ của bảng): `Nhật ký tới hết ngày <ngày>: mã <16 ký tự>, <n> dòng chi phí`. Không tên, không tiền. Không cần bật gì: liên kết Telegram với tài khoản quản trị (đăng nhập bằng Telegram, ở trên) và ghép một chat. Hãy giữ các tin này: nếu về sau trang Quản trị hiện mã khác cho ngày đó, nhật ký đã bị viết lại. Bấm vào mã trong tin là chép được mã. Tin này không bao giờ bị bảo vệ, kể cả khi đã chặn chụp màn hình tin của bot, vì Telegram chỉ chép khi bấm trong tin không bị bảo vệ, và tin này không có tên, không có tiền.

**Đã thử tới đâu.** Có bài test máy chủ (`server/test_daily_seal.py`, `server/test_telegram_bot.py`). Trên chat thật, tin đã tới lúc 07:00 và mã trong tin khớp với trang Quản trị; việc bấm vào mã để chép thì chưa thử trên chat thật. Nếu Telegram từ chối định dạng, bot gửi lại phần chữ dạng thường.

### Mạng chưa thuộc địa điểm nào (tự động)

Khi một mạng có từ hai người trở lên (`AUTO_LOCATION_PEOPLE`) chưa thuộc địa điểm nào, mỗi chat liên kết với tài khoản **quản trị** nhận một tin, ví dụ `📍 AI Worker · Một mạng mới có 3 người chưa thuộc địa điểm nào. Mở trang Quản trị, mục Địa điểm, để gắn tên.` Tin có thể thêm văn phòng một người trong đó vừa đi ra, hoặc tỉnh một máy Mac ở đó báo. Không bao giờ là ai hay IP, vì tin đi qua Telegram. Mỗi mạng báo một lần cho mỗi chat, không gửi ban đêm, và mỗi tin là một dòng nhật ký (`telegram-new-place`). Đặt `NEW_PLACE_ALERTS=0` trong `/etc/ai-worker.env` để tắt.

## Cho IT xem màn hình (tuỳ chọn)

Tắt cho tới khi bạn bật. Một người cho một quản trị xem màn hình của mình ngay trong trình duyệt, để vừa gọi điện vừa xử lý sự cố. Chỉ **xem**: không âm thanh, không điều khiển máy, không ghi lại, và không cài gì thêm. Mỗi lần, trình duyệt hỏi người đó muốn cho xem gì (cả màn hình, một cửa sổ hay một tab) và hiện dấu "đang chia sẻ" của chính nó suốt lúc đó.

**Nó thay đổi gì.** Khi đang bật, máy chủ trả lời một trang `/share`, vài đường dưới `/share` và `/admin/share-*`. Khác đi thì mọi đường đó đều 404 và không gì khác đổi. Hình đi thẳng từ trình duyệt người đó sang trình duyệt quản trị (WebRTC); máy chủ chỉ chuyển hai đoạn mô tả ngắn mà hai trình duyệt trao nhau để tìm ra nhau, giữ trong bộ nhớ và không bao giờ ghi vào nhật ký.

**Bật.** Trên trang Quản trị, ở phần **Xem màn hình**, tích **Chia sẻ màn hình** rồi nhập OTP (chỉ vai trò Quản trị). Mọi chat Telegram của quản trị được báo, và nhật ký ghi `share-screen-on`. `SHARE_SCREEN=1` trong `/etc/ai-worker.env` cho nó bật từ đầu; `SHARE_SCREEN=0` khoá nó ở trạng thái tắt, công tắc không bật lại được. Nên dựng luôn trạm chuyển tiếp TURN ở dưới: thiếu nó thì hình chỉ đi được khi hai trình duyệt nằm đúng cùng một mạng con, mà quản trị cắm dây hay dùng Tunnel còn người kia dùng Wi-Fi là đã hai mạng.

**Người dùng và quản trị dùng thế nào:**

1. **Người dùng** gõ `/ai-worker:share-screen` trong Claude trên máy mình. Plugin xin máy chủ một đường dẫn dùng một lần bằng khoá riêng của máy (`awd1.`, không bao giờ là mã gửi dùng chung, không bao giờ từ một trang web) rồi mở `https://<bảng>/share#t=…` trong trình duyệt. Đường dẫn dùng được một lần, trong 10 phút. Trang hiện một mã 4 số và nói rằng chưa chia sẻ gì.
   Trên máy Mac, người dùng có thể bấm thay vì gõ lệnh: đóng gói nhân viên với `"menuBar": true` trong `"sharing"`, bộ cài Mac sẽ cài thêm app thanh menu vào `~/Applications` ở chế độ nhân viên, menu của nó có **Chia sẻ màn hình**. App đọc cùng khoá trong kho của plugin và mở cùng trang đó. Dựng app trước, cho đúng địa chỉ webhook: `bash server/menubar/macos-app/build.sh https://<bảng>`, rồi `bash packaging/build.sh packaging/company.json`; app dựng cho địa chỉ khác bị bỏ ra kèm một dòng lưu ý. Máy Mac mà quản lý đã ghép app thì giữ nguyên. Menu còn hiện lần gần nhất số liệu của máy này tới được bảng, và app tự cập nhật bằng khoá riêng của máy từ `/app/staff/mac`, kiểm chữ ký bằng khoá phát hành như app của quản lý.
   Trên Ubuntu, cùng gói có `"menuBar": true` mang theo các file Python của biểu tượng thanh menu (không cần dựng app trước): phần cài chép chúng vào `~/.local/share/ai-worker/menubar`, không cần mật khẩu quản trị, ghi dấu nhân viên (`~/.config/ai-worker/menubar-staff`) và cho biểu tượng tự chạy khi đăng nhập từ `~/.config/autostart`. Menu của nó có **Chia sẻ màn hình**, lần gần nhất số liệu của máy này tới được bảng, **Tự chạy khi đăng nhập** và **Thoát**. Nó tự cập nhật bằng khoá riêng của máy từ `/app/staff/linux`, kiểm chữ ký của khoá phát hành như biểu tượng của quản lý, nên lúc đóng gói phải có `server/menubar/update-signers` (do `packaging/sign-app-updates.sh` tạo). Gói cài nhờ apt cài thêm thư viện AppIndicator mà biểu tượng cần. Máy mà quản lý đã ghép biểu tượng, hoặc đã cài gói `ai-worker-menubar` của quản lý, thì giữ nguyên.
   Trên Windows, file `AI-Worker-Plugin.msi` cho nhân viên mang theo `AI-Worker.msi` của quản lý khi GitHub dựng nó kèm app này ([Gói cài plugin cho Windows](#gói-cài-plugin-cho-windows-msi)): cuối bước cài, nó cài app đó cho riêng người dùng (không cần quyền quản trị) kèm địa chỉ của bảng, ghi dấu nhân viên (`%APPDATA%\ai-worker\menubar-staff`) rồi mở app; app cũng tự chạy khi đăng nhập. Menu của nó (bấm chuột trái hay phải vào biểu tượng cạnh đồng hồ) có **Chia sẻ màn hình**, lần gần nhất số liệu của máy này tới được bảng, **Tự chạy khi đăng nhập** và **Thoát**. Nó tự cập nhật bằng khoá riêng của máy từ `/app/staff/windows`, kiểm chữ ký của khoá phát hành như app của quản lý, nên vẫn ký `AI-Worker.msi` bằng `packaging/sign-app-updates.sh` như thường lệ. Máy mà quản lý đã ghép app thì giữ nguyên; gỡ **AI Worker plugin** thì app chế độ nhân viên cũng được gỡ theo.
2. **Người dùng đọc mã cho IT** qua điện thoại. Không ai gõ hộ họ.
3. **Quản trị** mở trang Quản trị, phần **Xem màn hình**, gõ mã và nhập lại OTP, rồi bấm **Xem**. Chỉ vai trò Admin làm được; mã sai bị đếm, và sau 5 mã sai trong 10 phút thì quản trị đó phải chờ.
4. **Trang của người dùng giờ nêu tên quản trị** và hỏi **Cho xem** hay **Từ chối**. Chỉ **Cho xem** mới mở hộp chọn của chính trình duyệt. Quản trị thấy màn hình khi người đó đã chọn xong.
5. **Phiên kết thúc** khi một bên bấm dừng hay đóng trang, tối đa sau 30 phút, hoặc khi một bên im lặng 45 giây (đóng tab, máy ngủ). Mã chưa ai nhận, hay lời xin người đó chưa trả lời, hết hạn sau 10 phút.

**Nếu Claude không chạy được trên máy đó,** quản trị bấm **Tạo đường dẫn cho một người** (hỏi OTP) và gửi đường dẫn cho người đó, họ mở bằng trình duyệt. Đường dẫn cùng loại, dùng một lần trong 10 phút, nhưng chưa có gì chứng minh máy đó của ai, nên trang Quản trị cảnh báo rằng tên chưa được kiểm: hãy chắc đó đúng là người đang nói chuyện điện thoại với bạn.

**Những gì được ghi lại.** Mỗi bước vào nhật ký Quản trị: `share-ticket`, `share-request`, `share-claim`, `share-claim-failed`, `share-allow`, `share-refuse` và `share-end`, kèm ai xem ai, hai địa chỉ IP, thiết bị và số giây. Không bao giờ có hình, cũng không có offer hay answer. Khi người dùng đồng ý, mọi chat Telegram liên kết với tài khoản quản trị nhận tin "{quản trị} đang xem màn hình của {tên}", để một tài khoản quản trị bị chiếm mà đi xem màn hình thì các quản trị khác thấy ngay.

**Trên Mac,** trình duyệt cần được cấp quyền một lần: **Cài đặt hệ thống > Quyền riêng tư & Bảo mật > Ghi màn hình và âm thanh hệ thống**, bật cho trình duyệt rồi mở lại nó. IT làm được việc này khi giao laptop công ty; hồ sơ quản lý thiết bị (MDM) không cấp thay được. Khi Mac từ chối, trang tự nói điều đó. Điện thoại không chia sẻ màn hình được từ trình duyệt; quản trị vẫn xem được từ điện thoại.

### Khác mạng (ở nhà, 4G, quán cà phê, chi nhánh khác)

Không có trạm chuyển tiếp thì hai trình duyệt chỉ tìm ra nhau khi nằm đúng cùng một mạng con: Wi-Fi và mạng dây trong cùng văn phòng, hai tầng, quản trị dùng Tunnel hay một máy ảo là đã khác mạng (thử ngày 2026-12-04: máy ảo Windows trong mạng văn phòng không nối được tới quản trị dùng Tunnel cho tới khi coturn chạy). Từ nhà hay 4G thì thường cũng không được, và hình cần một trạm chuyển tiếp do bạn tự chạy: **coturn**, một máy chủ TURN. Nó chỉ chuyển gói tin, vốn vẫn được mã hoá từ trình duyệt này sang trình duyệt kia, nên không bao giờ thấy hình. Thiếu nó, người ở ngoài văn phòng sẽ thấy "không kết nối được". Hãy tự chạy: bảng tạo cho mỗi phiên một mật khẩu từ bí mật mà chỉ máy chủ và coturn của bạn biết, nên không dùng được trạm công cộng của người khác.

1. **Cài** trên máy chủ (hoặc một máy khác có IP công khai): `sudo apt install coturn`. Nếu trong `/etc/default/coturn` dòng `TURNSERVER_ENABLED=1` đang bị comment, bỏ dấu `#`.
2. **Tạo bí mật** để bảng và coturn dùng chung: `openssl rand -hex 32`.
3. **Chép** `server/coturn.conf.example` thành `/etc/turnserver.conf` và đổi ba giá trị: `external-ip` (IP công khai của máy chủ), `realm` (tên của bảng) và `static-auth-secret` (bí mật ở bước 2). Giữ nguyên `use-auth-secret` và các dòng `denied-peer-ip`: chúng không cho trạm chuyển tiếp tới được các dải địa chỉ riêng của mạng bạn, kể cả dải của Tunnel. Thiếu chúng, một người có thể dùng trạm của bạn để chạm vào bên trong mạng.
4. **Mở cổng,** trong ufw và trong tường lửa của nhà cung cấp nếu có: 3478 cả UDP lẫn TCP, và 49160 đến 49200 UDP.
   ```bash
   sudo ufw allow 3478/udp
   sudo ufw allow 3478/tcp
   sudo ufw allow 49160:49200/udp
   ```
5. **Báo cho bảng.** Trong `/etc/ai-worker.env`, với tên bảng của bạn:
   ```
   SHARE_TURN_URLS=turn:board.example.com:3478?transport=udp,turn:board.example.com:3478?transport=tcp
   SHARE_TURN_SECRET=<bí mật ở bước 2>
   ```
   Các địa chỉ cách nhau bằng dấu phẩy, không có dấu cách: `install.sh` đọc file này như các dòng lệnh shell, có dấu cách là hỏng ở bước 4. Bí mật phải từ 32 ký tự, nếu không dòng này bị bỏ qua (và máy chủ ghi điều đó vào log). `SHARE_STUN_URLS` tuỳ chọn và mặc định để trống: không gì đi ra máy chủ STUN công cộng nếu bạn không điền.
6. **Khởi động lại cả hai:** `sudo systemctl restart coturn ai-worker-webhook`.

### Người ở ngoài văn phòng: khối Caddy

Mặc định chỉ mạng văn phòng tới được máy chủ, nên người ở nhà nhận *Forbidden* trước khi trang kịp tải. `server/aiworker.caddy` có sẵn một khối comment "Cho IT xem màn hình" cho việc này: ba khối `not` chỉ cho vào `GET /share` và `/share.js`, `POST` tới `/share/open`, `/share/poll`, `/share/allow`, `/share/refuse` và `/share/end`, và `POST /share/ticket` kèm khoá riêng của một máy (`awd1.`). Thêm chúng vào trong khối `@outside` của bạn, cạnh các khối nó đã có (nếu bạn đã cho máy được chọn gửi từ ngoài thì đó là cùng một khối). Rồi `caddy validate --config /etc/caddy/Caddyfile` và `sudo systemctl reload caddy`.

Không có gì khác được mở. Trang Quản trị, trang đăng nhập và các đường quản trị vẫn nằm sau danh sách IP, nên quản trị xem từ văn phòng hoặc qua Tunnel. Trang không làm được gì khi không có đường dẫn dùng một lần, và chỉ khoá riêng của một máy hay một quản trị có OTP mới tạo được nó. Chỉ `/share` được xin trình duyệt quay màn hình: mọi trang khác của máy chủ gửi `Permissions-Policy: display-capture=()`.

### Tắt

Bỏ tích **Chia sẻ màn hình** trên trang Quản trị: mọi đường ở trên trả 404 ngay, và các đường dẫn cùng phiên đã tạo bị bỏ. Muốn khoá hẳn để không ai bật lại từ trang được, đặt `SHARE_SCREEN=0` rồi `sudo systemctl restart ai-worker-webhook`. Trình duyệt đang chia sẻ tự dừng sau khoảng 45 giây, khi trang không còn được máy chủ trả lời. Sau đó gỡ khối Caddy, và nếu không cần nữa thì `sudo systemctl disable --now coturn` rồi đóng các cổng của nó.

**Đã thử tới đâu.** Bộ kiểm thử của máy chủ (`class ShareScreen` trong `server/test_webhook.py`), và một lần chạy giữa hai tab của một trình duyệt nền Chromium trên máy chủ demo, với hộp chọn của trình duyệt được thay bằng một hình thử. Ngày 2026-12-04, trên máy chủ công ty có coturn: một máy ảo Windows 11 chia sẻ màn hình qua hộp chọn thật của trình duyệt cho một admin dùng Tunnel, và hình đã tới. Chưa thử: Safari và Firefox, và người ở nhà hay dùng 4G. Hãy thử với một đồng nghiệp, ở mạng văn phòng trước, rồi mới bảo ai dùng từ nhà.

## Hỗ trợ từ xa bằng AI Worker Viewer (tuỳ chọn)

Tắt cho tới khi bạn dựng. Quản trị xem và điều khiển máy nhân viên để xử lý sự cố, và chỉ vào được sau khi người ngồi ở máy đó bấm **Chấp nhận**. Đây là một chương trình riêng, AI Worker Viewer: bản đổi tên của một chương trình điều khiển máy từ xa mã nguồn mở, theo giấy phép AGPL-3.0, mã nguồn nằm ở repo riêng ([THIRD-PARTY.md](../THIRD-PARTY.md)). Bộ cài AI Worker mang đúng bản dựng mà `packaging/viewer-lock.json` ghim và kiểm bằng SHA-256: không phải biên dịch gì.

**Thay đổi những gì.** Hai máy tìm nhau qua một **máy chủ ID**, và khi không nối thẳng được thì hình đi vòng qua một **máy chủ chuyển tiếp**. Cả hai chạy trên máy chủ bảng nhóm của bạn bằng Docker, ở cổng 21115–21117/tcp và 21116/udp, và từ chối mọi máy không có khoá công khai của máy chủ; không đi qua máy chủ công cộng nào. Máy nhân viên chỉ bị điều khiển, không điều khiển được máy khác. Chừng nào chưa có `VIEWER_SERVER` và `VIEWER_KEY`, các bộ cài giữ nguyên.

1. **Cài Docker** trên máy chủ: `sudo apt install docker.io`.
2. **Dựng máy chủ ID và máy chủ chuyển tiếp.** Trên máy chủ, trong thư mục `server/`, với tên của bảng:
   ```bash
   sudo bash viewer-server.sh aiworker.example.com
   ```
   Script dừng, chưa sửa gì, khi chưa có `/etc/ai-worker.env`, hoặc khi file đó chưa có `OFFICE_NETS` mà máy chủ cũng chưa có Tunnel. Nếu không, nó dựng ảnh `ai-worker-viewer-server` ngay trên máy chủ từ `server/viewer-server/Dockerfile` (các chương trình máy chủ mã nguồn mở, ghim theo mã băm và đổi tên thành `aiwv-id`, `aiwv-relay`, để không gì đang chạy trên máy chủ mang tên gốc; tải vài MB và cần tới được Docker Hub), rồi mở cổng trong ufw chỉ cho các mạng trong `OFFICE_NETS` và cho Tunnel (`10.99.0.0/24`) khi máy chủ có (luật ghi chú `ai-worker-viewer`), chạy hai container `ai-worker-viewer-id` và `ai-worker-viewer-relay` (tự chạy lại khi máy chủ khởi động), chờ khoá công khai ở `/var/lib/ai-worker-viewer-server/id_ed25519.pub`, ghi `VIEWER_SERVER` và `VIEWER_KEY` vào `/etc/ai-worker.env` rồi khởi động lại webhook. Kết quả đúng: hai container đều báo `running` và mấy dòng cuối in khoá công khai. Nếu nhà cung cấp có tường lửa riêng trước máy chủ, mở cùng các cổng đó ở đó nữa.
   Nhân viên làm ở nhà hay dùng 4G không tới được các cổng chỉ mở cho văn phòng. Muốn hỗ trợ cả họ, chạy thêm `--everywhere` ở cuối: cổng mở cho mọi mạng, còn khoá của máy chủ và cú bấm **Chấp nhận** vẫn chặn từng phiên.
   `OFFICE_NETS` hay chứa cả dải của nhà mạng (một dải `/16` là 65.536 địa chỉ) để IP văn phòng có đổi vẫn nằm trong đó. Script báo khi thấy dải IPv4 công khai từ `/20` trở lên (IPv6 từ `/40` trở lên). Muốn chỉ mở cổng cho chính văn phòng, ghi rõ các mạng: `--nets "203.0.113.10,10.99.0.0/24"` (dải của Tunnel tự được thêm khi máy chủ có Tunnel).
   Ngay khi `VIEWER_SERVER` và `VIEWER_KEY` được ghi, các bộ cài bảng phát ra sẽ cài Viewer trên máy nhân viên; script báo điều này trước khi chạy. Muốn chạy máy chủ trước và phát Viewer sau, thêm `--server-only`: script giữ nguyên `/etc/ai-worker.env`. Khi sẵn sàng thì chạy lại không có tuỳ chọn này.
3. **Máy nhân viên Windows:** tải lại file `.msi` ở trang Quản trị (**Cài đặt**, thẻ **Máy nhân viên**, **Tải cho Windows**): máy chủ ghi cài đặt Viewer vào đó. Khi cài, bộ cài hỏi quyền quản trị của máy một lần cho Viewer; bấm Không thì chỉ bỏ qua phần Viewer.
4. **Máy nhân viên Mac:** điền phần `viewer` trong `packaging/company.json` của bạn (có sẵn trong `packaging/company.example.json`), rồi dựng lại gói nhân viên và chép file `.dmg` lên máy chủ như ở [Triển khai lần đầu](#triển-khai-lần-đầu):
   ```json
   "viewer": {"server": "aiworker.example.com", "key": "<khoá công khai script đã in>"}
   ```
   Cùng lần dựng đó đưa Viewer vào gói `.deb` Ubuntu của nhân viên (máy x86_64): `packaging/build.sh` lấy gói mà `packaging/viewer-lock.json` ghim (`linux-deb`; `VIEWER_DEB_AMD64=<file>` khi dựng thử) đặt vào `/opt/ai-worker/setup/viewer/`, kèm file vai trò nhân viên và `install-linux.sh`. Một gói `.deb` không cài được gói khác khi apt đang chạy, nên việc này chia hai bước: postinst của gói ghi `/etc/ai-worker-viewer/ai-worker-viewer.json` (staff, ai cũng đọc được, chỉ root ghi; file ghi `admin` thì để nguyên), rồi bước **Hỗ trợ từ xa** của cửa sổ thiết lập cài `ai-worker-viewer` qua `pkexec`, nên Ubuntu hỏi mật khẩu máy một lần (nếu apt còn bận thì nó chờ). Bản đó đã cài rồi thì bỏ qua bước này. Máy không có màn hình, hoặc muốn cài sau: `sudo bash /opt/ai-worker/setup/viewer/install-linux.sh`. File Ubuntu máy chủ tạo kèm Tunnel lấy `VIEWER_SERVER` và `VIEWER_KEY` của chính máy chủ ghi vào file vai trò. Viewer cài dưới tên `aiworkerviewer` (chương trình, dịch vụ, mục menu) trong `/usr/share/aiworkerviewer`; `sudo apt remove ai-worker` để nó lại, `sudo apt purge ai-worker-viewer` gỡ nó. Trên Ubuntu dùng Wayland, mỗi lần kết nối Ubuntu hỏi người ở máy cho chia sẻ màn hình; trên Xorg thì không hỏi. Máy Ubuntu arm64 chưa có Viewer.
5. **Máy Mac của quản trị** (phía điều khiển): dựng `AI-Worker.pkg` với cùng hai giá trị, `VIEWER_SERVER=aiworker.example.com VIEWER_KEY=<khoá> bash packaging/tunnel/build-pkg.sh`, rồi chép lên máy chủ cạnh `MENUBAR_MAC_APP` ([Biểu tượng thanh menu cho quản lý](#biểu-tượng-thanh-menu-cho-quản-lý)). Hiện bản dựng Viewer chỉ chạy trên Mac chip Apple; trên Mac Intel bộ cài bỏ phần Viewer. Cài xong, bấm chuột phải vào biểu tượng AI Worker trên thanh menu sẽ có **Mở AI Worker Viewer**.
6. **Kiểm tra.** Khi máy nhân viên đã cài bộ cài mới, nó gửi mã Viewer của mình cùng lần gửi số liệu kế tiếp. Trên trang Quản trị, mục **Máy nhân viên và khoá riêng**, dòng của máy đó có nút **Điều khiển**. Bấm nút đó trên máy Mac của quản trị: Viewer mở ra, người ở máy kia thấy yêu cầu và bấm **Chấp nhận**, quản trị thấy màn hình.

**Cho quản trị vào không cần hỏi.** Tắt cho tới khi bạn cho phép. Trên trang Quản trị, **Máy nhân viên và khoá riêng**, đặt **Nhân viên được cho quản trị vào không cần hỏi** tới tối đa 1, 4, 8 hoặc 12 giờ (trang hỏi lại OTP). Khi đó nhân viên tự chọn ở biểu tượng AI Worker trên máy mình 1, 4 hay 8 giờ hoặc đến hết hôm nay, không bao giờ lâu hơn mức bạn cho. Máy cần có Tunnel và Viewer từ bản này trở đi. Trong lúc bật, nút **Điều khiển** trên dòng của máy đổi thành **Điều khiển không cần hỏi** và mở phiên bằng một mật khẩu tạo riêng cho lần đó, còn **Đóng cửa** thì kết thúc. Mọi kiểu kết nối của Viewer đều dùng được, cả file và terminal. Hết giờ thì không mở được phiên mới, nhưng phiên đang có chạy tiếp tới khi kết thúc; tắt ở bất kỳ phía nào thì phiên bị cắt ngay. Đặt 0 là đóng mọi cửa. Mỗi bước đều có trong nhật ký kiểm toán và mọi chat Telegram của quản trị được báo. Báo cho nhân viên trước khi cho phép: [employee-notice.vi.md](employee-notice.vi.md) có sẵn một đoạn cho việc này.

**Chạy lại** để cập nhật: khoá và mã các máy giữ nguyên, vì chúng nằm trong `/var/lib/ai-worker-viewer-server`. Trên máy chủ đã dựng bằng bản trước, chạy lại sẽ dựng ảnh mới và thay hai container bằng container chạy `aiwv-id` và `aiwv-relay`; cổng, luật ufw và khoá giữ nguyên. Hãy giữ thư mục này: đổi khoá thì phải phát lại mọi bộ cài. Khi đổi tên của bảng, chạy lại với tên mới và cũng phát lại các bộ cài.

**Tắt đi.** `sudo bash viewer-server.sh --remove` dừng hai container, xoá ảnh, xoá các luật ufw của nó, bỏ `VIEWER_SERVER` và `VIEWER_KEY` khỏi `/etc/ai-worker.env` rồi khởi động lại webhook; khoá vẫn giữ (thêm `--purge` để xoá). Bộ cài phát ra từ lúc đó không cài Viewer nữa; máy đã có Viewer vẫn giữ cho tới khi gỡ ở máy đó.

**Đã thử.** Script với các lệnh `docker`, `ufw` và `systemctl` giả trên máy Mac: dựng, các trường hợp từ chối, `--everywhere`, `--nets`, `--server-only`, lời báo dải lớn, chạy lại, và `--remove`. Ngày 2026-12-07, trên một máy chủ thật đã chạy sẵn máy chủ ID và chuyển tiếp dựng tay: khoá giữ nguyên, các luật ufw cũ được thay bằng luật của script, hai container chạy và webhook khởi động lại. Chưa thử: mạng IPv6 trên máy chủ thật, và máy nhân viên ở nhà nối qua máy chủ chuyển tiếp.

## Phát hành bản cập nhật

1. Đổi `version` trong `.claude-plugin/plugin.json`.
2. Trên máy giữ khoá ký, nhập mật khẩu khoá khi được hỏi:
   ```bash
   bash packaging/release.sh
   ```
   Tạo gói, manifest và chữ ký trong `server/releases/` (ngoài git).
3. Chép `server/` lên máy chủ và chạy `sudo bash install.sh`.

Máy nhân viên hỏi máy chủ tối đa 4 giờ một lần, thất bại thì 30 phút sau hỏi lại. Có bản mới thì thanh trên ô nhập hiện nút `Cập nhật`; bấm xong, app Claude trên máy tính đưa nút **Mở lại ngay**, còn ở nơi khác thì thoát hẳn app rồi mở lại. Việc phát hành chỉ tới máy đã cài từ bản 0.23.0 trở lên.

**An toàn:** máy nhân viên chỉ cài khi đúng chữ ký và mã kiểm tra, nên máy chủ bị chiếm cũng không phát được gói độc. Máy không kiểm được chữ ký (OpenSSH quá cũ) chỉ được báo có bản mới, không tự cài. Thư mục có `.git` không bao giờ tự cập nhật.

**Lùi bản:** phát hành lại bản cũ với chữ ký mới, hoặc trên máy đó đổi tên thư mục `ai-worker.old` cạnh thư mục plugin về tên cũ.

**Đổi khoá:** thêm khoá mới vào `~/.ai-worker-keys/allowed_signers`, phát hành một bản, rồi ký bằng khoá mới từ bản sau. Khoá chính lộ thì ký ngay bằng khoá dự phòng và bỏ khoá cũ ở bản đó.

## Dữ liệu gửi lên máy chủ

Chỉ gói cho nhóm mới gửi; gói thường không gửi gì. Số liệu lên máy chủ của nhóm, không gửi cho bên ngoài.

**Có gửi:** họ tên, email tài khoản của AI Lead (Claude, Codex hoặc Cursor), mã máy ngẫu nhiên, dấu máy (mã phần cứng đã băm một chiều, để nhận ra cùng máy khi cài lại plugin, không hiện trên bảng), IP nội bộ, số phiên mở, đang làm, chờ trả lời, mô hình đang dùng, hạn mức tài khoản Claude, token và chi phí theo giờ, số việc giao cho từng trợ lý, tên loại trợ lý phụ đang chạy, trợ lý có trên máy, phiên bản plugin, mỗi giờ plugin đã chặn hay hỏi lại bao nhiêu lần (chỉ số đếm, không có nội dung), và, chỉ nơi đã bật, dấu router (6 ký tự hex của bản băm có muối từ MAC router; `ROUTER_MARK=1` hoặc `"routerMark": true`) và tỉnh mà máy Mac có app định vị đang ở (`PLACE_HINT=1`, không bao giờ là toạ độ). Máy chủ tự ghi thêm IP công cộng của máy gửi, và nhớ các IP nội bộ mỗi máy đã dùng trong 30 ngày. Máy chủ cộng chi phí, token và số việc thành một con số tổng cho mỗi người mỗi ngày và giữ các tổng đó tối đa 13 tháng.

**Bộ nối cho Codex, Cursor và Gemini CLI gửi:** họ tên và email bộ cài đã lưu, một mã máy ngẫu nhiên, thời điểm, và với mỗi công cụ là số phiên đang mở, đang làm và đang chờ. Máy chủ tự ghi IP công cộng của máy gửi. Ngoài ra không gửi gì khác. Trên máy, `~/.local/share/ai-worker/connector/` chứa khoá gửi (file chỉ tài khoản đó đọc được), mỗi phiên đang mở một dòng kèm mã phiên của chính công cụ, và báo cáo gần nhất. Mỗi công cụ đưa cho hook sự kiện của nó, trong đó có câu hỏi hoặc câu trả lời; hook đọc mã phiên và việc câu cuối có kết thúc bằng dấu hỏi hay không, và không giữ lại câu hỏi lẫn câu trả lời.

**Không gửi:** nội dung chat, câu hỏi, câu trả lời, tiêu đề chat, tên file, nội dung file, tên thư mục dự án, mô tả việc giao trợ lý.

**Ai xem được:** quản trị và chỉ xem thấy tên, email, IP; màn treo tường chỉ thấy tên rút gọn. Người có sudo trên máy chủ đọc được mọi số liệu. Xem `server/README.md`.

Trên máy, lịch sử phiên và số liệu nằm ở `~/.local/share/ai-worker/`. File có dấu hiệu chứa bí mật (.env, key, token…) chỉ ghi tên, không ghi nội dung.

Tắt gửi trên một máy: thêm `"sharing": { "enabled": false }` vào `~/.local/share/ai-worker/config.js`.

## Ngôn ngữ

Sản phẩm có tiếng Anh và tiếng Việt.

- **Các trang** (trang Phiên của tôi trên máy, bảng nhóm, trang quản trị): mỗi trang có nút chuyển EN / VI ở trên cùng, lựa chọn được nhớ trong trình duyệt. Lần đầu, trang theo ngôn ngữ của trình duyệt.
- **Plugin:** file cài ghi trường `language` (`"en"` hoặc `"vi"`) vào `~/.local/share/ai-worker/user.json`, plugin đọc trường này. Có thể sửa tay trường đó. Biến môi trường `AI_WORKER_LANG` (`en` hoặc `vi`) thắng giá trị trong file.
- **File cài:** `AI_WORKER_LANG=en` hoặc `vi` để ép ngôn ngữ. App trên Mac có nút chuyển English / Tiếng Việt ở màn hình đầu, ban đầu theo ngôn ngữ của Mac. Bộ cài Windows có nút chuyển đó ở trang đầu cửa sổ, ban đầu theo ngôn ngữ của Windows; khi không có cửa sổ, nó và bộ cài Ubuntu hỏi "Language / Ngôn ngữ" trước tiên (mặc định tiếng Anh).
- **Máy chủ:** ngôn ngữ của mỗi trang là lựa chọn của người xem trước; `DEFAULT_LANG` (`en` hoặc `vi`) trong `/etc/ai-worker.env` đặt ngôn ngữ cho người chưa chọn, không đặt thì theo ngôn ngữ trình duyệt, rồi tiếng Anh.

## Tuỳ chỉnh và chi phí

`~/.local/share/ai-worker/config.js` được tạo một lần, không bị ghi đè khi cập nhật: đổi tên hiển thị, `usdRate` (mặc định 26000, chỉ dùng khi hiển thị tiếng Việt), và bật tắt từng trợ lý bằng `workers`.

Chi phí là con số Claude Code tính theo bảng giá API. Dùng gói thuê bao thì đây là chi phí quy đổi để so sánh, không phải số tiền bị trừ thật.

Không có Gemini, ChatGPT hay Gemma thì plugin vẫn chạy với mình Claude. File cài hỏi cài trợ lý nào (danh sách tuỳ AI Lead; với Codex hoặc Cursor làm Lead, giao việc cho trợ lý sẽ có ở bản sau). Gemma chỉ được cài trên máy chạy nổi `gemma4:26b` (xem "Gemma trên máy chủ").

Không có máy chủ nhưng có ổ dùng chung: bỏ `webhook`, ghi `folders` là đường dẫn ổ đã gắn. Cách này không có trang quản trị và không tự cập nhật.

## Chống tấn công làm nghẽn (DDoS)

Máy chủ giới hạn phần một máy được dùng: tổng số kết nối và số kết nối mỗi IP, cỡ header, thời gian sống của kết nối, bộ nhớ và số luồng (`MemoryMax`, `TasksMax`, `LimitNOFILE` trong file dịch vụ; bộ nhớ 1 GB, hoặc 45% bộ nhớ của máy khi có bộ nhận Go, `WEBHOOK_MEMORY_MB` để tự đặt). Vì vậy khi bị tấn công, dịch vụ này chậm hoặc dừng, không kéo sập cả máy chủ. Phần mềm trên máy chủ không chặn được đợt tấn công lớn, vì lưu lượng đã làm nghẽn đường mạng trước khi tới nơi.
- **Tốt nhất:** chỉ cho mạng của tổ chức truy cập, như file mẫu `server/aiworker.caddy`.
- **Nếu buộc phải mở ra Internet:** đặt sau dịch vụ bảo vệ như Cloudflare.
- **Dùng nginx thay Caddy:** đặt `proxy_set_header X-Forwarded-For $remote_addr;` và `proxy_set_header X-Forwarded-Proto $scheme;`, nếu không người ngoài có thể giả IP và vượt giới hạn đăng nhập. Webhook tin các header này khi đến từ proxy trên máy; `TRUST_PROXY=0` để tắt.
- **Một giới hạn vẫn còn:** mọi người trong gói cài dùng chung `INGEST_KEY`. Máy đã có khoá riêng thì không ai gửi thay bằng mã này được nữa, nhưng khi `SHARED_KEY_MODE` còn là `allow`, người cầm gói cài vẫn ghi nhận được một máy mới dưới tên giả. Nếu gói bị lộ, đặt `SHARED_KEY_MODE=known-only` (không máy mới nào vào được) và thu hồi ở trang Quản trị những máy không nên có.
