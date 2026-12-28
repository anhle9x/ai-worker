[English](README.md) | Tiếng Việt

# Webhook bảng nhóm AI Worker (cho người quản trị)

Một chương trình nhỏ chạy trên máy chủ Linux trong mạng nội bộ. Máy nhân viên gửi số liệu sử dụng Claude lên đây;
máy quản lý đọc về để hiện bảng nhóm, màn **Cả team**. Không cần thư viện ngoài, chỉ cần `python3` (3.8 trở lên) và systemd.

## Thử trước

`python3 demo.py` (trên Windows: `py demo.py`) bật đúng máy chủ này trên `127.0.0.1` với 12 nhân viên giả lập ở 4 văn phòng, rồi in ra địa chỉ, tài khoản `demo` và mã 6 số để đăng nhập. Mọi thứ nằm trong một thư mục tạm, xoá khi bạn bấm Ctrl+C; nó bỏ qua cấu hình của bảng thật, và `install.sh` không chép nó lên máy chủ.

## Cài (một lần, khoảng 5 phút)

Chép thư mục `server/` này lên máy chủ, rồi:

```bash
sudo bash install.sh
```

Script sẽ:
- tạo người dùng hệ thống `ai-worker`, chép chương trình vào `/opt/ai-worker`;
- sinh mã gửi `INGEST_KEY` vào `/etc/ai-worker.env` (chỉ root đọc được);
- tạo dịch vụ `ai-worker-webhook` (tự chạy lại khi máy chủ khởi động hoặc chương trình lỗi), cổng mặc định **8788**;
- lần cài đầu in ra **địa chỉ webhook** và **INGEST_KEY**: gửi hai dòng này cho người đóng gói. Chạy lại để cập nhật thì
  không in mã nữa (mã nằm trong file env);
- nếu file env có `TRUST_PROXY=1` (đứng sau Caddy): giữ `BIND_ADDR=127.0.0.1` (vốn là mặc định) và chỉ cho chính máy này gọi tới dịch vụ (`IPAddressAllow=localhost`)
  (systemd `IPAddressAllow=localhost`), mọi truy cập đi qua HTTPS; danh sách IP được vào nằm trong `aiworker.caddy`.

Đổi cổng: `sudo PORT=9000 bash install.sh` (lần cài đầu). Webhook chỉ nghe trong máy (`BIND_ADDR=127.0.0.1`):
người xem và các máy tới nó qua Caddy hoặc nginx bằng HTTPS, nên không cần mở cổng của nó ở tường lửa. Chỉ khi không dùng proxy, trong mạng
kín, mới đặt `BIND_ADDR` thành địa chỉ nội bộ của máy chủ và mở cổng cho mạng đó, ví dụ `ufw allow from 192.168.0.0/16 to any port 8788`.

Tất cả cài đặt kèm giải thích: [`ai-worker.env.example`](ai-worker.env.example).

## Mã gửi và các chốt chặn

`INGEST_KEY` nằm trong gói cài của mọi nhân viên: chỉ dùng để gửi, không đọc được số liệu của ai (xem bảng phải đăng nhập OTP).
Vì ai có gói cài cũng có mã, webhook còn tự chặn:
- **mỗi máy gắn với một người**: lần gửi đầu ghi `device-... → tài khoản + tên` vào bảng `identities`; máy đó gửi
  dưới tên người khác thì bị từ chối (409, ghi vào nhật ký). Máy đăng nhập email khác hoặc chuyển cho người khác: bấm
  **Đổi email** ở dòng của máy trên trang Quản trị; máy chưa có khoá riêng thì dừng dịch vụ, chạy
  `sudo -u ai-worker env DATA_DIR=/opt/ai-worker/data KEYS_DIR=/opt/ai-worker/keys python3 /opt/ai-worker/webhook.py --forget-device <mã-máy>`, rồi bật lại dịch vụ;
- mỗi máy được gửi dồn 20 lần, sau đó mỗi giây một lần; 10 máy mới / ngày cho mỗi IP; tổng tối đa 300 máy (`MAX_DEVICES`);
- **mỗi máy nhận một khoá riêng** (`awd1.…`) ở lần gửi đầu và gửi bằng khoá đó từ đấy: mã chung không còn gửi thay được cho máy đã có khoá riêng. `SHARED_KEY_MODE` trong file env quy định mã chung còn làm được gì: `allow` (ghi nhận máy mới, mặc định), `known-only` (chỉ các máy đã có trên bảng) hoặc `off`. Cắt một máy bằng nút **Thu hồi** ở trang Quản trị hoặc `webhook.py --revoke-device <mã-máy>`; `webhook.py --rotate-device-secret` cấp khoá mới cho mọi máy (các bước ở [docs/RECEIVER.vi.md](../docs/RECEIVER.vi.md), mục 6);
- đăng nhập OTP: sai 5 lần từ một IP khoá IP đó 15 phút; sai 20 lần trên một tài khoản khoá tài khoản đó 15 phút.

Đổi mã chung: sửa `/etc/ai-worker.env`, `sudo systemctl restart ai-worker-webhook`, rồi đóng gói lại. Nếu gói cài bị lộ, `SHARED_KEY_MODE=known-only` chặn máy mới ngay, không cần gói mới.

## Bảng nhóm trên trình duyệt (đăng nhập bằng OTP)

Mở địa chỉ của bảng (`https://<tên miền của bạn>/` qua Caddy hoặc nginx) trên máy tính hoặc điện thoại trong mạng được phép vào, nhập mã 6 số
trong **Google Authenticator** (hoặc Microsoft Authenticator): bảng vận hành kiểu trung tâm giám sát —
danh sách người đang hoạt động, sơ đồ người -> Claude -> Gemini/ChatGPT/Gemma (hạt sáng chạy khi đang làm/giao việc;
bấm vào thẻ để xem số liệu một người), bản đồ nhiệt chi phí 24 giờ, chỉ số, việc giao theo giờ cho từng AI,
luồng sự kiện (đổi trạng thái, giao việc), biểu đồ 24 giờ. Cập nhật mỗi giây. Bảng chữ riêng: `/board`.
Trang cần thư mục `static/` cạnh `webhook.py` (install.sh tự chép); thiếu thì webhook tự quay về bảng chữ. Không cần cài plugin.

Việc hằng ngày làm ở trang `/admin` (chỉ vai quản trị): tài khoản và mã QR, đổi vai, địa điểm, gói Team, phiên đang mở, nhật ký. Tạo, cấp lại, đổi vai, xoá tài khoản cần nhập lại mã OTP, có hiệu lực 5 phút. Không xoá hay hạ được quản trị cuối, không tự xoá được.

Ba vai, máy chủ tự kiểm chứ không chỉ ẩn nút:

| | Quản trị | Chỉ xem | Treo tường |
|---|---|---|---|
| Trang `/admin` | Có | Không | Không |
| Email, IP nội bộ, `/board` | Có | Có | Không |
| Giữ đăng nhập | 8 giờ | 8 giờ | 7 ngày |

Màn hình TV: mở trang bảng trên TV (TV thông minh tự hiện mã, máy tính cắm TV thì bấm "Màn hình treo tường" ở trang đăng nhập), rồi quét mã QR trên TV bằng camera điện thoại đang dùng mạng của tổ chức, hoặc nhập mã trong mục Thiết bị và khoá đã ghép ở `/admin`; kiểm tra thiết bị và IP, đặt tên, duyệt. TV có vai treo tường, không bị văng khi webhook khởi động lại, còn dùng thì tự gia hạn 30 ngày, tối đa một năm rồi ghép lại. Thu hồi ngay trên trang. Sau khi cài bản mới, màn hình đang mở tự tải lại trong khoảng 10 giây; trang Quản trị cho biết màn hình nào đang chạy, bản nào, và có nút tải lại từ xa. Tối đa 20 màn hình. Ghép lại một màn hình cũ thì chọn "Thay cho" để không tạo thêm dòng; màn hình không dùng quá 30 ngày tự mất khỏi danh sách. Phiên chỉ lưu dạng băm trong bảng `screens` của `data/board.db`; thu hồi màn hình ở trang Quản trị.

Toàn màn hình: trình duyệt chỉ cho vào khi có người thao tác trên chính máy đó, nên màn treo tường dùng lần chạm hoặc bấm phím đầu tiên cho việc này. Máy tính cắm TV thì mở Chrome ở chế độ kiosk để khỏi phải chạm; dùng thư mục hồ sơ riêng, nếu không lệnh sẽ bị bỏ qua khi Chrome đang mở. Thay `<domain của bảng>` bằng domain bảng của bạn, ví dụ `https://aiworker.example.com/`:

```bash
# Windows (cmd): đặt lối tắt này vào thư mục shell:startup để bật máy là lên
"C:\Program Files\Google\Chrome\Application\chrome.exe" --kiosk --user-data-dir=C:\ai-worker-tv https://<domain của bảng>/
# macOS
open -na "Google Chrome" --args --kiosk --user-data-dir="$HOME/ai-worker-tv" https://<domain của bảng>/
# Linux
google-chrome --kiosk --user-data-dir="$HOME/ai-worker-tv" https://<domain của bảng>/
```

Cách dễ hơn: trên chính máy đó mở `/tv`, tải file ở cuối trang rồi bấm đúp, chọn 1 để tự mở khi bật máy, chọn 2 để gỡ. Windows có thể hiện SmartScreen; macOS chặn lần đầu: System Settings > Privacy & Security > Open Anyway.

Ra khỏi kiosk: Alt+F4 (macOS: Cmd+Q). Nút Thoát trên màn hình chỉ đăng xuất, không đóng cửa sổ.

Lệnh trên máy chủ chỉ để cứu, trong thư mục `server/`:

```bash
sudo bash manage-otp.sh --rescue phong-it  # mất quản trị: tạo hoặc cấp lại một quản trị, in mã QR
sudo bash manage-otp.sh --delete phong-it  # xoá khẩn cấp khi không vào được trang
sudo bash manage-otp.sh --list            # ai có tài khoản, vai gì
```

Tài khoản và khoá nằm ở `keys/accounts.db`, thư mục chỉ webhook đọc được, tách khỏi `data/board.db`. Bản sao lưu `board.db` không có khoá; muốn khôi phục không phải quét lại thì sao lưu riêng `keys/`, chỉ root đọc được. Lần đầu chạy, webhook tự nhập tài khoản từ `OTP=` trong file env, không phải quét lại; sau đó `install.sh` bỏ các tên đã nhập khỏi dòng đó, vì khoá của chúng đã nằm trong cơ sở dữ liệu, niêm phong bằng `/etc/ai-worker-otp.key`. Muốn lùi về bản cũ, xem docs/OPERATIONS.vi.md mục 5.

Nhật ký thao tác: bảng `audit` trong `data/board.db`, ghi đăng nhập, thay đổi, lần bị từ chối; giữ 12 tháng, không chép khoá hay nội dung CSV. Mỗi ngày tổng chi phí cũ hơn một tuần được niêm phong vào đó (`daily-seal`), và trang Quản trị báo nếu ngày đã niêm phong bị sửa.

- Ai có quyền sudo trên máy chủ cũng tự cấp được khoá (và đọc được mọi số liệu): giữ ít người có sudo. Mỗi lần cấp/thu hồi được ghi lại, xem: `journalctl -t ai-worker-otp`.
- Mỗi người một khoá riêng, thu hồi riêng.
- Khởi động lại webhook thì mọi người đăng nhập bằng mã bị đăng xuất, kể cả tài khoản treo tường; màn hình TV đã ghép ở `/admin` vẫn đăng nhập. Mỗi mã chỉ dùng được một lần.
- Nhập sai 5 lần trong 15 phút thì IP đó bị chặn 15 phút. Nhật ký ghi ai đăng nhập, từ IP nào: `journalctl -u ai-worker-webhook`.
- Giờ "hôm nay" theo `TZ_OFFSET` (mặc định 7, giờ Việt Nam); tỷ giá theo `USD_RATE` (mặc định 26000), chỉ dùng cho trang tiếng Việt (trang tiếng Anh hiện đô la Mỹ, không quy đổi).
- Ngôn ngữ của trang: ưu tiên lựa chọn của người xem (nút EN / VI, ghi trong cookie `lang`), rồi `DEFAULT_LANG` trong `/etc/ai-worker.env` (`en` hoặc `vi`; để trống thì theo trình duyệt), rồi tiếng Anh. Đổi `DEFAULT_LANG` xong chạy `sudo systemctl restart ai-worker-webhook`. Thông báo máy chủ ghi vào nhật ký, các lời từ chối gửi cho `/ingest` và file cài cho TV luôn bằng tiếng Anh.
- Đăng nhập bằng Telegram (tuỳ chọn): ghi `TELEGRAM_BOT_TOKEN` và `TELEGRAM_BOT_NAME` vào `/etc/ai-worker.env`, rồi khởi động lại dịch vụ. Các bước ở [docs/INSTALL.vi.md](../docs/INSTALL.vi.md), mục "Đăng nhập bằng Telegram".
- Hỏi bảng từ một công cụ AI (MCP): đường `/mcp` bật sẵn, và không đưa gì ra cho tới khi quản trị duyệt một khoá xin ở trang `/mcp/connect`. Ghi `MCP=0` vào `/etc/ai-worker.env` rồi khởi động lại dịch vụ là gỡ. Các bước ở [docs/INSTALL.vi.md](../docs/INSTALL.vi.md), mục "Hỏi bảng từ một công cụ AI (MCP)".
- Bộ nhận Go (tuỳ chọn, cho tổ chức hàng chục nghìn máy): `sudo sh install-receiver.sh` cài nó cạnh webhook bằng một lệnh và kiểm IP, cổng, DNS, chứng chỉ, tường lửa; sau đó mỗi lần `install.sh` cũng cập nhật nó. Xem [docs/RECEIVER.vi.md](../docs/RECEIVER.vi.md#bộ-cài). Một văn phòng không cần.
- Hỏi bảng qua Telegram (tuỳ chọn): thêm `TELEGRAM_ASK=1` vào `/etc/ai-worker.env` rồi chạy `install.sh`, ghi token của một bot tạo riêng cho việc này vào `/etc/ai-worker-telegram.env`, chạy `install.sh` lần nữa. Khi đó một dịch vụ thứ hai, `ai-worker-telegram`, nói chuyện với Telegram; chính webhook không bao giờ kết nối ra ngoài. Các bước và ý nghĩa với dữ liệu của mọi người có trong [docs/INSTALL.vi.md](../docs/INSTALL.vi.md), mục "Hỏi bảng qua Telegram".
- Khung bảng bên trong Telegram (tuỳ chọn, cần việc hỏi qua Telegram): thêm `TELEGRAM_APP=1` và `TELEGRAM_APP_URL=https://<domain của bảng>/tg/app` (domain bạn dùng để mở bảng, ví dụ `https://aiworker.example.com/tg/app`) vào `/etc/ai-worker.env` rồi chạy `install.sh`; nó ghi `TELEGRAM_APP_KEY` từ khoá của bot. Sau đó cho phép từng chat ở `/admin`. Mỗi chat còn tự bật được tin báo khi có người chờ quá lâu (`/baocho`), không cần đặt gì trên máy chủ. Các bước trong [docs/INSTALL.vi.md](../docs/INSTALL.vi.md).
- Mặc định webhook chỉ nghe ở 127.0.0.1 và được truy cập qua Caddy hoặc nginx bằng HTTPS; nếu bạn cho nó nghe trên mạng (`BIND_ADDR`) thì kết nối HTTP thuần đó không mã hoá, nên chỉ để trong mạng của tổ chức.

## Vận hành

```bash
systemctl status ai-worker-webhook          # đang chạy không
journalctl -u ai-worker-webhook -n 50       # nhật ký (chỉ ghi lỗi, không ghi từng lần gửi)
curl http://127.0.0.1:8788/health       # {"ok": true}
```

Dữ liệu: `/opt/ai-worker/data/board.db` (SQLite): mỗi máy có một dòng trạng thái và mỗi giờ chi phí một dòng, một lần gửi chỉ ghi các giờ đã đổi. Các bảng và cách sao lưu: [docs/DATA-MODEL.vi.md](../docs/DATA-MODEL.vi.md).
Máy im lặng quá 30 ngày thì dòng tự bị xoá. Mỗi người mỗi ngày một con số tổng (chi phí, token, số việc giao, văn phòng) được giữ tối đa 13 tháng, để `/board` so được các tuần và các tháng. Tải rất nhẹ: mỗi máy gửi một hai giây sau khi số liệu đổi, nhiều nhất 2 giây một lần,
ít nhất một lần mỗi 5 phút khi đang mở Claude.

Cập nhật chương trình: chép bản mới đè lên rồi chạy lại `sudo bash install.sh` (giữ nguyên mã và dữ liệu).
Gỡ: `sudo systemctl disable --now ai-worker-webhook`, xoá `/opt/ai-worker`, `/etc/ai-worker.env`, `/etc/ai-worker-otp.key`,
`/etc/systemd/system/ai-worker-webhook.service` và thư mục `/etc/systemd/system/ai-worker-webhook.service.d`. Có hỏi bảng qua Telegram: trước hết đặt `TELEGRAM_ASK=0` rồi chạy `install.sh` (nó gỡ dịch vụ của bot), rồi xoá `/etc/ai-worker-telegram.env`. Có bộ nhận Go: trước hết `sudo sh install-receiver.sh --remove`, rồi xoá `/etc/ai-worker-receiver.env`.

## Lưu những gì

Tên, email tài khoản Claude, mã máy ngẫu nhiên, **IP máy gửi** (máy chủ tự ghi từ kết nối, máy nhân viên không tự khai được), IP nội bộ máy tự khai (máy chủ nhớ các IP đã dùng trong 30 ngày, tối đa 10), dấu máy (mã phần cứng đã băm một chiều; máy cùng dấu được tính là một máy, dấu không hiện trên trang), số phiên mở / đang làm / chờ trả lời, token và tiền theo từng giờ
(8 ngày gần nhất), số việc giao cho Gemini/ChatGPT/Gemma theo giờ, số lần mỗi giờ plugin đã chặn hay hỏi lại (chỉ số đếm), chỉ khi có `ROUTER_MARK=1` thì dấu router (6 ký tự hex của bản băm có muối từ MAC router, học theo từng văn phòng trong `locations.routerMarks`), chỉ khi có `PLACE_HINT=1` thì tỉnh mà máy Mac có app định vị đang ở (giữ trong bộ nhớ một ngày, không bao giờ là toạ độ), và một con số tổng về chi phí, token và số việc cho mỗi người mỗi ngày (tối đa 13 tháng, kèm tên, email và văn phòng). **Không có** nội dung chat, câu hỏi, tên file,
tên dự án. Khi có `AI_PROJECTS=1`, dự án hay ứng dụng AI do nhóm tự làm có thể gửi thêm số nó đã đo (thời gian và số token mỗi lượt, không bao giờ có câu hỏi hay câu trả lời) bằng khoá do quản trị tạo; lượt giữ 30 ngày, tổng theo ngày giữ 13 tháng, xem [docs/AI-PROJECTS.vi.md](../docs/AI-PROJECTS.vi.md). Mặc định webhook chỉ nghe ở 127.0.0.1: đặt nó sau nginx/Caddy sẵn có để có HTTPS và dùng
địa chỉ `https://...` khi đóng gói; khi đó IP máy nhân viên được ghi đúng, không phải IP của proxy (`TRUST_PROXY` mặc định bật khi webhook chỉ nghe ở 127.0.0.1).
