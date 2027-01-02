Tiếng Việt | [English](PERMISSIONS.md)

# Mô hình phân quyền

Ai được xem gì và làm gì trên máy chủ bảng nhóm. Quy tắc nằm ở một chỗ: bảng đường dẫn cuối `server/webhook.py` (`GET_ROUTES`, `POST_ROUTES`) và cổng kiểm `Handler.gate`. Đường dẫn không có trong bảng thì trả 404. Test `test_webhook.py` giữ một bản sao của bảng và báo lỗi nếu hai bên khác nhau.

## 1. Ai đang gọi

| Bên gọi | Chứng minh bằng | Vai trên máy chủ |
|---|---|---|
| Máy nhân viên (plugin, bộ nối) | Khoá riêng của máy (`awd1.…`) trong header `Authorization`, hoặc `INGEST_KEY` khi chưa có | Không có vai: chỉ được gửi số liệu cho chính nó và tải bản cập nhật đã ký |
| Quản trị | Tên tài khoản + mã OTP 6 số, sau đó là cookie phiên (8 giờ) | `admin` |
| Quản lý | Tên tài khoản + OTP, cookie phiên (8 giờ) | `viewer` |
| Quản trị hoặc quản lý đã liên kết Telegram (tuỳ chọn) | Chữ ký của Telegram, kiểm bằng khoá bot (5 phút, một lần), cookie phiên | Vai của chính họ; thao tác quản trị vẫn hỏi OTP |
| Tài khoản màn hình treo tường | Tên tài khoản + OTP, cookie phiên (7 ngày) | `wall` |
| Màn hình TV | Khoá ghép do quản trị duyệt (30 ngày, tự gia hạn khi đang dùng) | `wall` |
| Biểu tượng thanh menu | Khoá ghép, do quản lý tự duyệt bằng tài khoản và OTP của mình, tối đa 2 máy mỗi tài khoản | Luôn là `wall` |
| Tiện ích trình duyệt | Khoá ghép trong header `Authorization`, do quản trị duyệt | Luôn là `wall` |
| Plugin Claude của quản lý (`/ai-worker:board`) | Cùng loại khoá ghép với tiện ích, do quản trị duyệt; ghi là "plugin" trong danh sách và nhật ký | Luôn là `wall`: Claude trên máy đó đọc được tên, trạng thái, chi phí và hạn mức, không bao giờ có email hay IP |
| Công cụ AI nói được MCP (Claude Code, Codex CLI, Cursor, Gemini CLI) | Khoá của riêng nó trong header `Authorization`, xin ở `/mcp/connect` và do quản trị duyệt. Khoá chỉ mở `/mcp`, và không khoá nào khác mở được `/mcp` | Luôn là `wall`, đưa dưới dạng chữ. Quản trị chọn khoá đọc từng người, hay chỉ số gộp của cả đội và từng văn phòng |
| Chat Telegram (chỉ khi `TELEGRAM_ASK=1`, khi đó bộ cài dựng tiến trình bot nói chuyện với Telegram) | Không có gì của riêng nó: tiến trình bot trên máy chủ đưa từng tin nhắn kèm số Telegram của người gửi, và chat được tính khi quản trị đã duyệt mã 8 số của nó. Con số đó không mở được gì khác | Luôn là `wall`, đưa dưới dạng vài dòng chữ. Quản trị chọn chat đọc từng người, hay chỉ số gộp của cả đội và từng văn phòng |
| Dự án hay ứng dụng AI do nhóm tự làm (chỉ khi `AI_PROJECTS=1`) | Khoá riêng (`prj_…`) trong header `Authorization`, quản trị tạo trên trang Quản trị và chỉ hiện một lần. Nó chỉ mở `/projects/ingest`, và không khoá nào khác mở được đường đó; yêu cầu có header `Origin` (trình duyệt) bị từ chối | Không có: chỉ được gửi số nó đã đo |

Máy chủ chỉ tin IP ghi trong yêu cầu khi yêu cầu đi qua proxy trên chính máy (`TRUST_PROXY`). Danh sách IP văn phòng được vào do Caddy hoặc nginx đứng trước chặn, không phải webhook.

## 2. Mỗi vai thấy gì

| Dữ liệu | `admin` | `viewer` | `wall` |
|---|---|---|---|
| Bảng (sơ đồ và bản đồ văn phòng), trạng thái, chi phí, việc giao, hạn mức | Có | Có | Có |
| Email | Có | Có | Không: thay bằng mã ngắn làm từ một bí mật giữ trong cơ sở dữ liệu khoá, giữ nguyên sau khi khởi động lại |
| Tên máy là email hoặc IP | Có | Có | Không: hiện "Máy xxxxxx" |
| Mã dòng của mỗi người (`row`, chỉ khi `RECEIVER=1`), nơi luồng số trực tiếp của bộ nhận Go ghép số vào | Có | Có | Có: 12 ký tự làm từ cùng bí mật với nhãn khác, nên không cho ngược lại email hay tên, và không trùng mã ở trên |
| IP nội bộ, tài khoản nhân viên tự gõ | Có | Có | Không |
| Chi phí gói Team | Có | Có | Không |
| Mức dùng theo tuần và theo tháng, theo từng văn phòng và từng người (tổng theo ngày, giữ 13 tháng) | Có | Có | Không |
| Chi phí của cả team trong từng ngày của 7 ngày gần nhất, mỗi ngày một con số (biểu đồ của khung thanh menu) | Có | Có | Có |
| Số lần ai-worker đã chặn trên cả team trong 7 ngày qua, chỉ số đếm (`blocked7d`) | Có | Có | Không |
| Việc giao cho ChatGPT, Gemini hay Gemma: mỗi việc một biên bản, ai, trợ lý nào, độ dài, đã chặn gì, bước kiểm câu trả lời thấy gì, dấu vân tay của đề bài; không bao giờ có chữ | Có | Không | Không |
| Nhóm máy chưa đặt tên | Có | Không | Không |
| Mạng tự vào một văn phòng, và văn phòng được gợi ý cạnh nhóm máy chưa đặt tên | Có | Không | Không |
| Tỉnh một máy Mac đã báo, hiện cạnh nhóm máy chưa đặt tên (`PLACE_HINT=1`); không bao giờ theo người, không bao giờ là toạ độ | Có | Không | Không |
| Bảng chữ `/board` | Có | Có | Không |
| Trang `/admin` và gói cài | Có | Không | Không |

Các trường mỗi vai nhận được cố định trong `server/board/views.py` (`COMMON_FIELDS_BY_ROLE`, `PERSON_FIELDS_BY_ROLE`). Trường không có trong danh sách thì không bao giờ được gửi. `/data?scope=org` và `/data?scope=branch:<mã>` ([RECEIVER.vi.md](RECEIVER.vi.md), mục 3) được cắt từ cùng khung nhìn của cùng vai, cộng tổng theo chi nhánh chỉ có số, nên một phạm vi không bao giờ cho một vai thấy hơn `/data` thường. Mức dùng theo tuần và theo tháng có danh sách riêng trong cùng file (`USAGE_FIELDS_BY_ROLE`, `USAGE_OFFICE_FIELDS_BY_ROLE`, `USAGE_PERSON_FIELDS_BY_ROLE`), để trống cho `wall`: phần này chỉ có trên `/board`, nên màn hình TV, biểu tượng thanh menu, tiện ích trình duyệt, plugin của quản lý và cổng MCP, vốn đều đọc với vai `wall`, không nhận được gì.

## 3. Mỗi vai làm được gì

| Thao tác | Đường dẫn | Ai | Kiểm thêm |
|---|---|---|---|
| Gửi số liệu | `POST /ingest` | Máy có khoá riêng, hoặc `INGEST_KEY` khi chưa có và `SHARED_KEY_MODE` cho phép | Khoá chỉ gửi cho đúng máy của nó; máy bị gắn với người của lần gửi đầu; máy bị thu hồi bị từ chối. Từ ngoài `OFFICE_NETS` (hoặc bị Caddy đánh dấu như vậy): chỉ khoá riêng của máy quản trị đã cho gửi từ mọi mạng, nếu không thì 403 |
| Hỏi giờ gửi tới đâu | `GET /ingest/route` | Máy có khoá riêng (khoá chung: 403) | Không ghi gì; danh sách rỗng trừ khi bộ nhận Go nhận các lần gửi của máy này. Từ ngoài văn phòng: như với `/ingest` |
| Trả lời một máy có được dùng Gemma trên máy chủ không | `GET /gemma/auth` | Máy có khoá riêng (khoá chung: 403) | Do Caddy đứng trước Ollama hỏi, chỉ kèm phần đầu của yêu cầu: chữ gửi cho Gemma không bao giờ tới bảng nhóm. Không ghi gì. Máy bị thu hồi bị từ chối. Từ ngoài văn phòng: như với `/ingest` ([INSTALL.vi.md](INSTALL.vi.md), "Gemma trên máy chủ") |
| Tải bản cập nhật | `GET /releases/...` | Máy có khoá riêng hoặc `INGEST_KEY` | Máy kiểm chữ ký trước khi cài. Từ ngoài văn phòng: như với `/ingest` |
| Cắt một máy (Thu hồi), hoặc cho nó ghi danh lại (Cho gửi lại) | `POST /admin/device-revoke`, `POST /admin/device-forget` | `admin` | Nhập lại OTP, hiệu lực 5 phút; ghi vào nhật ký Quản trị |
| Gắn một máy với email hoặc tên mới mà nó đang gửi (Đổi email) | `POST /admin/device-relink` | `admin` | Nhập lại OTP, hiệu lực 5 phút; chỉ sang đúng người mà chính máy đó đã xin bằng khoá riêng; ghi vào nhật ký Quản trị kèm người trước và sau |
| Cho một máy gửi từ mọi mạng, hoặc thôi cho | `POST /admin/device-roam` | `admin` | Nhập lại OTP, hiệu lực 5 phút; chỉ máy đang gửi bằng khoá riêng; ghi vào nhật ký Quản trị |
| Đặt hoặc tắt máy chủ Gemma được báo cho máy nhân viên | `POST /admin/gemma-server` | `admin` | Nhập lại OTP, hiệu lực 5 phút; chỉ `https://`; ghi vào nhật ký Quản trị kèm địa chỉ cũ và mới |
| Đặt bản plugin tối thiểu, việc tự cài bản mới và khi nào máy im lặng rời bảng | `POST /admin/plugin-policy` | `admin` | Nhập lại OTP, hiệu lực 5 phút; ghi vào nhật ký Quản trị kèm giá trị cũ và mới |
| Xoá một máy im lặng khỏi bảng, cùng số liệu của nó | `POST /admin/device-delete` | `admin` | Nhập lại OTP, hiệu lực 5 phút; từ chối máy có gửi trong 12 phút vừa qua; ghi vào nhật ký Quản trị |
| Kiểm một máy chủ Gemma trước khi lưu | `POST /admin/gemma-check` | `admin` | Chỉ đọc: hỏi địa chỉ đó mà không kèm khoá, và hỏi Ollama trên chính máy chủ danh sách mô hình; ghi vào nhật ký Quản trị |
| Đặt tên địa điểm, đánh dấu nhóm bán hàng, nạp CSV gói Team | `POST /locations`, `/team-sale`, `/team-csv` | `admin` | Yêu cầu phải cùng nguồn trang |
| Tạo, xoá, đổi vai tài khoản; kết thúc phiên | `POST /admin/accounts`, `/admin/sessions` | `admin` | Nhập lại OTP, có hiệu lực 5 phút |
| Duyệt, đổi tên, thu hồi màn hình TV, tiện ích, khoá cho công cụ AI và chat Telegram; chọn khoá hay chat đó được đọc gì; cho một chat mở khung bên trong Telegram, chỉ từ mạng văn phòng hay từ **Mọi mạng** | `POST /admin/tv-*` | `admin` | Nhập lại OTP, có hiệu lực 5 phút |
| Tải lại một màn hình TV | `POST /admin/tv-reload` | `admin` | Yêu cầu phải cùng nguồn trang |
| Tự duyệt biểu tượng thanh menu của mình | `POST /mini/pair` | Tài khoản vai `admin` hoặc `viewer` | OTP của chính tài khoản đó |
| Chuyển cửa sổ thanh menu sang trình duyệt, đổi thiết lập của nó, bỏ ghép | `POST /mini/handoff`, `/mini/settings`, `/mini/unpair` | Phiên đăng nhập riêng của thanh menu | Yêu cầu phải cùng nguồn trang (`/mini/handoff` khi có gửi `Origin`) |
| Xin mã ghép và chờ duyệt (TV, tiện ích trình duyệt) | `POST /tv/request-code`, `/tv/poll`, `/ext/request-code`, `/ext/poll` | Bất kỳ ai; các đường của tiện ích chỉ từ nguồn của tiện ích | Mã không làm được gì cho tới khi quản trị duyệt ở `/admin`; giới hạn theo IP |
| Bỏ ghép tiện ích trình duyệt từ phía nó | `POST /ext/unpair` | Khoá của chính tiện ích, từ nguồn của tiện ích | Chỉ chấm dứt khoá đó |
| Liên kết hay bỏ liên kết Telegram của chính mình | `POST /telegram/start`, `/telegram/unlink` | Tài khoản đã đăng nhập, không phải `wall` | Liên kết cần mã 6 số và một bước dùng một lần |
| Nhập lại OTP trước một thay đổi của quản trị | `POST /admin/confirm` | `admin` | Sai 5 mã thì dừng; có hiệu lực 5 phút |
| Đọc 24 giờ gần nhất để tua lại | `GET /history` | Đã đăng nhập (cả `wall`) | Lọc theo vai, như `/data` |
| Xin khoá cho một công cụ AI | `GET /mcp/connect`, `POST /mcp/request-code`, `/mcp/poll` | Bất kỳ ai được danh sách IP cho vào | Yêu cầu phải đi từ trang của chính bảng. Không cấp gì cho tới khi quản trị duyệt mã |
| Đọc bảng từ một công cụ AI | `POST /mcp` | Công cụ AI có khoá cho cổng MCP | Chỉ đọc. Mỗi khoá 120 yêu cầu trong 10 phút; trang web ở nơi khác bị từ chối; mỗi lần gọi công cụ được ghi nhật ký 3 tháng |
| Khung bảng bên trong Telegram: đổi các trường Telegram đã ký lấy một phiên, đọc phần treo tường (chỉ số tổng của cả team với chat chỉ đọc số gộp), đọc và đặt tin báo của chính chat, ngắt chính chat của nó | `POST /tg/session`, `GET /tg/data`, `GET /tg/state`, `POST /tg/settings`, `POST /tg/unpair` | Chat đã được quản trị duyệt và cho mở khung, từ mạng văn phòng trừ khi quản trị đã chọn **Mọi mạng** cho nó; phiên lấy từ `/tg/session` trong header Authorization | Tắt (404) trừ khi `TELEGRAM_APP=1`. Chữ ký của Telegram được kiểm bằng khoá suy ra từ khoá bot, các trường cũ tối đa 5 phút; phiên nằm trong bộ nhớ, sống 1 giờ sau lần dùng cuối, tối đa 12 giờ, 3 phiên mỗi chat; chat được tìm lại ở mỗi lần gọi. 10 phiên mỗi IP mỗi phút, 20 phiên mỗi chat trong 10 phút, 60 lần đọc mỗi phiên trong 10 phút |
| Ghép máy của chính mình với chat Telegram của chính mình, và chỉ thấy những máy đó trong khung | `POST /phone/code` (máy), `POST /tg/phone-pair`, `POST /tg/phone-unpair`, `GET /tg/phone` (khung) | Khoá riêng của máy (`awd1.`), không bao giờ là khoá chung hay trang web; rồi phiên khung của chat được quản trị cho phép | Tắt (404) trừ khi `TELEGRAM_APP=1`. Mã 12 chữ, một lần, 10 phút; 5 mã mỗi máy và 5 lần thử mỗi chat trong 10 phút; tối đa 3 máy mỗi chat. Mỗi bước đều ghi nhật ký |
| Duyệt một hộp xin quyền của chính máy mình từ điện thoại | `POST /approve/away`, `/approve/open`, `/approve/poll` (máy), `POST /tg/approve` (khung) | Khoá riêng của máy; phiên khung của chat đã ghép với máy đó, và mã rời máy máy đã hiện, một lần trong 30 ngày (gõ lại sau khi bỏ ghép hoặc ghép lại). Không bao giờ là quản trị duyệt thay người khác | Tắt (404) trừ khi `TELEGRAM_APP=1`, `PHONE_APPROVE=1` và công tắc của quản trị đều bật, và khi đó chỉ trong chế độ rời máy của người dùng (4 giờ, tối đa 8). Chỉ gửi loại công cụ, và trong hay ngoài thư mục đang làm với file; file có vẻ bí mật, câu hỏi của hook và công cụ gửi hay đổi thứ gì thì không bao giờ; lệnh shell chỉ khi có `PHONE_APPROVE_SHELL=1` và `/ai-worker:phone shell on`, trong hộp niêm phong mà máy chủ không đọc được, trả lời kèm chữ ký của điện thoại do máy tự kiểm; cho phép một lần hoặc từ chối, một lần, trong 2 phút; sai mã 5 lần thì chat bị khoá 10 phút. Yêu cầu và chế độ rời máy chỉ trong bộ nhớ; chat nào đã gõ đúng mã, và lúc nào, nằm trong `board.db`; mỗi bước đều ghi nhật ký |
| Bật hay tắt duyệt từ điện thoại | `POST /admin/phone-approve` | `admin` | Nhập lại OTP, hiệu lực 5 phút; bị từ chối trừ khi `PHONE_APPROVE=1`; mọi chat của quản trị được báo; tắt là hết ngay mọi chế độ rời máy |
| Xác minh điện thoại của chính mình trong 30 ngày, thay cho mã rời máy | `POST /admin/phone-verify` | `admin` | Nhập lại OTP, hiệu lực 5 phút; chỉ chat của Telegram đã liên kết với tài khoản của chính quản trị đó, và chỉ khi chat đã ghép với một máy; bị từ chối khi việc duyệt từ điện thoại đang tắt; ghi nhật ký `approve-verified-admin` |
| Cho quản trị vào máy của chính mình không cần hỏi, trong một thời gian | `GET`/`POST /app/staff/viewer/open` | Tunnel của máy nhân viên, nhận ra qua địa chỉ Tunnel (không phải trang web, không có `Origin`) | Người dùng tự bật trên khay (`viewer-open` trên socket hay pipe cục bộ của Tunnel, chỉ người đang đăng nhập hoặc quản trị máy tới được). Bảng nhóm chỉ rút ngắn hoặc từ chối: 0 giờ hoặc không tới được bảng nhóm thì không mở. Bị từ chối khi đang có phiên Viewer, để quản trị đang ở trong máy không tự mở từ đó; một tác vụ hẹn giờ vẫn có thể làm việc này về sau, vì thế mỗi bước đều ghi nhật ký và mọi chat của quản trị được báo. 60 lần mỗi 10 phút. Mật khẩu dùng riêng cho mỗi lần mở chỉ nằm trong bộ nhớ của bảng nhóm. Trên Mac và Ubuntu, người đang đăng nhập đọc được mật khẩu cửa của chính máy mình |
| Tải bản cập nhật Tunnel cho máy của chính mình, và báo kết quả | `GET /app/staff/tunnel/<target>`, `GET /app/staff/tunnel/<target>/package`, `POST /app/staff/tunnel/state` | Tunnel của máy nhân viên, nhận ra qua địa chỉ Tunnel (không trang web, không `Origin`) | Chỉ bản quản trị đã mở cho mọi máy, hoặc bản cho máy được tích **Thử trước**; máy tự kiểm chữ ký bằng khoá biên dịch sẵn, bảng chỉ phát. Việc tải và kết quả được ghi lại; giới hạn theo địa chỉ |
| Gửi bản cập nhật Tunnel tới một máy trước, hoặc tới mọi máy | `POST /admin/tunnel-update-pilot`, `POST /admin/tunnel-update-release` | `admin` | Mở cho mọi máy phải nhập lại OTP (5 phút) và chỉ nhận số thứ tự đang được đưa ra; không bao giờ hạ xuống. Cả hai được ghi lại |
| Đặt thời gian tối đa nhân viên được cho quản trị vào không cần hỏi | `POST /admin/viewer-open-limit` | `admin` | Nhập lại OTP, hiệu lực 5 phút; 0, 1, 4, 8 hoặc 12 giờ; hạ mức thì cửa đang mở bị rút ngắn ngay, 0 là đóng hết |
| Điều khiển máy nhân viên qua cửa đang mở, hoặc đóng cửa | `POST /admin/viewer-open-control`, `POST /admin/viewer-open-close` | `admin` | Chỉ khi cửa đang mở. Điều khiển đưa mật khẩu cửa cho đúng quản trị đó và ghi nhật ký; phiên Viewer mở ra được ghi nhật ký và báo cho mọi chat của quản trị. Đóng thì phiên bị cắt ngay |
| Đưa một tin nhắn từ chat Telegram và nhận câu trả lời để gửi | `POST /bot/telegram` | Tiến trình bot Telegram trên chính máy chủ, kèm `TELEGRAM_ASK_KEY` | Tắt (404) trừ khi `TELEGRAM_ASK=1`. Chỉ nhận lời gọi thẳng từ cùng máy: yêu cầu đi qua proxy nhận 404, phiên đăng nhập hay khoá khác nhận 401. Chỉ chat riêng; mỗi chat 20 tin trong 10 phút; mỗi câu trả lời có số liệu được ghi nhật ký 3 tháng, không bao giờ ghi chữ đã gõ |
| Bộ nhận Go tuỳ chọn: ghi một lô dòng, chuyển nguyên văn một lần gửi, đọc tài liệu chính sách có số thứ tự, các sổ giờ và bảng người (mã dòng và chi nhánh của mỗi máy, không tên, email hay địa chỉ) | `POST /internal/rows`, `POST /internal/ingest`, `GET /internal/policy`, `GET /internal/devices`, `GET /internal/people` | Bộ nhận trên chính máy chủ, kèm mã nội bộ trong file bí mật của nó | Tắt (404) trừ khi `RECEIVER=1`. Chỉ nhận lời gọi thẳng từ cùng máy có mã nội bộ: mọi thứ khác, kể cả phiên đăng nhập, nhận 404. Lần gửi được chuyển tới thì khoá riêng của nó được kiểm như ở `/ingest` ([RECEIVER.vi.md](RECEIVER.vi.md)) |
| Xin vé vào luồng số trực tiếp của bảng | `POST /sse/ticket` | Mọi tài khoản đã đăng nhập hay màn hình TV | Tắt (404) trừ khi có `RECEIVER=1` và đã đặt `RECEIVER_LIVE_URL`, `RECEIVER_BOARD_ORIGIN`. Yêu cầu phải đến từ chính trang của bảng. Mọi phạm vi của `/data?scope=`; vé sống 5 phút, mang vai, phạm vi và một mã của phiên, không có tên ([RECEIVER.vi.md](RECEIVER.vi.md), "Luồng số trực tiếp") |
| Đọc số trực tiếp của bảng | `GET /live`, `GET /live/snap` ở bộ nhận Go | Một trang thuộc `RECEIVER_BOARD_ORIGIN` có vé còn tốt, cho đúng phạm vi nó xin | Cùng các con số cho mọi vai, và chỉ có số cùng mã dòng: không tên, email hay địa chỉ. Bị cắt trong khoảng 20 giây khi phiên đã đóng |
| Gửi số mà dự án hay ứng dụng AI đã đo | `POST /projects/ingest` | Máy chủ của chính dự án, bằng khoá của nó | Tắt (404) trừ khi `AI_PROJECTS=1`. Từ chối khi gửi từ trình duyệt. Mỗi lượt được làm sạch bằng code của báo cáo (bỏ trường lạ, từ chối lượt sai, từ chối lượt cũ hơn 30 ngày) và chỉ giữ một lần theo khoá và `turnId`. Mỗi khoá 120 lần gửi trong 10 phút, mỗi lần 256 KB và 500 lượt, 100.000 lượt một ngày |
| Xem và tải báo cáo của dự án hay ứng dụng AI | `GET /projects`, `/projects/report.html`, `/projects/report.csv` | `admin`, `viewer` | Tắt (404) trừ khi `AI_PROJECTS=1`. Bản in mở trong tab riêng và không chạy script |
| Tạo khoá cho dự án hay ứng dụng AI; dán giá riêng; xoá số liệu của dự án đã thu hồi khoá | `POST /admin/project-key`, `/admin/project-prices`, `/admin/project-delete` | `admin` | Nhập lại OTP, hiệu lực 5 phút. Đổi tên và thu hồi khoá bằng `/admin/tv-*`. Khoá còn dùng được thì không cho xoá |

## 4. Các lớp chặn

- **Luôn còn ít nhất một quản trị:** máy chủ từ chối xoá hoặc hạ vai quản trị cuối cùng.
- **Nhập sai OTP:** sai 5 lần từ một địa chỉ trong 15 phút thì khoá địa chỉ đó. Sai 20 lần trên một tài khoản trong 15 phút thì khoá tài khoản đó, nên người lạ không khoá được cả trang.
- **Telegram:** liên kết phải nhập mã 6 số và đi qua một bước dùng một lần gắn với phiên đó, nên lấy được phiên hay bấm đường dẫn người khác gửi cũng không thêm được Telegram. Mỗi tài khoản một Telegram; tài khoản treo tường không dùng được. Cấp lại khoá hoặc chuyển sang treo tường sẽ gỡ liên kết.
- **Dò quét:** một địa chỉ chưa đăng nhập được gửi 60 yêu cầu một phút; quá mức đó, hoặc sau 20 lần trả 401 hay 404 trong 10 phút, địa chỉ bị chặn 15 phút.
- **Giới hạn:** 200 tài khoản, 20 màn hình TV, 50 khoá cho công cụ AI, 20 khoá cho dự án hay ứng dụng AI, 50 chat Telegram (10 đang chờ), 300 máy theo mặc định (`MAX_DEVICES` nâng được).
- **Mọi lần từ chối và mọi thay đổi đều ghi vào nhật ký quản trị** (bảng `audit` trong `board.db`): ai, vai gì, IP nào, đường dẫn nào. Nội dung CSV không chép vào. Mỗi ngày tổng chi phí được niêm phong vào chính nhật ký này khi không còn được đếm lại; chỉ quản trị thấy các dòng niêm phong, trên `/admin`, và chỉ chat Telegram đã liên kết với tài khoản quản trị nhận tin buổi sáng có mã của ngày (ngày, số dòng, mã: không tên, không tiền).
- **Mất hết quản trị:** người có quyền sudo trên máy chủ chạy `sudo bash manage-otp.sh --rescue <tên>` trong thư mục `server/`. Xem [USER-GUIDE.vi.md](USER-GUIDE.vi.md).
