Tiếng Việt | [English](TUNNEL-UPDATES.md)

# Cập nhật Tunnel trên máy nhân viên

Từ Tunnel 0.7.0, Tunnel trên máy nhân viên tự thay bằng bản mới hơn mà bảng nhóm đưa ra, có chữ ký, nên mỗi máy chỉ còn phải cài tay một lần nữa. Trang này nói cách nó chạy, cách gửi một bản Tunnel mới, cách nó tự quay về bản cũ, và phải làm gì vào ngày mất khoá.

## Cách chạy

Hai chương trình chia việc, để chương trình bị thay không bao giờ là chương trình đang thay.

1. **Dịch vụ Tunnel** (`aiw-tunnel serve`) hỏi bảng qua Tunnel sau khi chạy 10 tới 40 phút, rồi cứ 5 tới 7 giờ một lần (`GET /app/staff/tunnel/<target>`, target là `windows-amd64`, `windows-arm64`, `mac-arm64`, `mac-x64`, `linux-amd64` hoặc `linux-arm64`). Nó chỉ nhận khi bản kê được ký bằng một khoá biên dịch sẵn trong nó, đúng hệ và chip của nó, có số bản cao hơn bản của nó và số thứ tự cao hơn lần cài trước. Nó tải chương trình về, kiểm kích thước và SHA-256, chạy thử với `version` và kiểm câu trả lời, rồi giao lại và khởi động bộ cập nhật.
2. **Bộ cập nhật** (`aiw-tunnel-update self-update <thiết lập>`) là một bản sao của chương trình, do một dịch vụ riêng chạy (`AIWorkerTunnelUpdate` trên Windows, `com.ai-worker.tunnel-update` trên Mac, `ai-worker-tunnel-update.service` trên Ubuntu). Nó ghi từng bước vào sổ (`tunnel-update.journal`, cạnh thiết lập) trước khi làm: đã kiểm, đã dừng, đã sao lưu, đã thay, đã chạy. Nó dừng Tunnel, giữ chương trình cũ thành `.old`, đặt chương trình mới vào chỗ, chạy Tunnel rồi chờ.
3. **Xác nhận.** Tunnel mới báo bảng kết quả (`POST /app/staff/tunnel/state`). Bảng chỉ trả lời được qua Tunnel, nên câu trả lời là bằng chứng: Tunnel ghi `tunnel-confirmed`, bộ cập nhật giữ chương trình mới, làm mới bản sao của chính nó rồi kết thúc.
4. **Quay về.** Sau 10 phút không có xác nhận (thời gian máy ngủ không tính), hoặc chương trình mới không chạy được: bộ cập nhật đặt lại chương trình `.old` rồi chạy nó. Bản cập nhật đó được thử lại sau một ngày, nhiều nhất ba lần.

Tunnel không bao giờ khởi động lại khi có người đang điều khiển máy, khi "Cho quản trị vào không cần hỏi" đang mở (khởi động lại thì cửa đóng), hay khi Viewer đang được cập nhật: nó chờ và hỏi lại sau 20 tới 40 phút.

**Bị giết hay mất điện giữa chừng.** Dịch vụ của bộ cập nhật khởi động cùng máy. Sau khi bị treo, bị giết hay mất điện, nó đọc sổ rồi làm tiếp hoặc đặt lại chương trình cũ, tuỳ bước đã ghi. Bị ngắt quá ba lần trong cùng một lần cập nhật thì nó thôi và quay về. Sổ không đọc được thì coi là lý do để quay về, không bao giờ để làm tiếp.

## Gửi một bản Tunnel mới

1. Dựng chương trình trên máy ký: `bash packaging/tunnel/build.sh` (Mac và Ubuntu, vào `packaging/tunnel/dist`) và `bash packaging/tunnel/build-windows.sh <thư mục>` (Windows, cả hai loại chip).
2. Ký: `WINDOWS_DIR=<thư mục> bash packaging/sign-tunnel-updates.sh`. Script hỏi mật khẩu khoá cập nhật Viewer. Nó kiểm mọi chương trình trước (hệ, chip, số bản, các khoá biên dịch sẵn) và không ký gì nếu thiếu hay sai một cái. Kết quả nằm trong `server/menubar/tunnel-updates/`, thư mục này không có trong git.
3. Chép `server/` lên máy chủ như mọi lần.
4. Ở trang Quản trị, mục **Máy nhân viên và khoá riêng**, tích **Thử trước** ở cột Tunnel của một hai máy. Chỉ các máy đó nhận bản cập nhật.
5. Khi cột Tunnel của chúng hiện bản mới đang chạy, bấm **Mở cho mọi máy** (hỏi lại mã OTP). Mọi máy nhân viên nhận nó ở lần hỏi kế tiếp, trong vòng 7 giờ.

Máy nào có Tunnel mới phải quay về bản cũ thì cột Tunnel hiện màu đỏ, kèm lý do.

## Khoá

Bản cập nhật Tunnel được ký bằng **khoá cập nhật Viewer** (`~/.ai-worker-keys/viewer-update`, xem [INSTALL.vi.md](INSTALL.vi.md)), dưới một không gian tên riêng (`ai-worker-tunnel-update`): chữ ký làm cho bản cập nhật Viewer bị từ chối khi dùng cho bản cập nhật Tunnel, và ngược lại.

**Khoá dự phòng.** Tunnel dựng kèm khoá dự phòng cũng nhận bản cập nhật ký bằng khoá đó. Tạo một lần, trên máy bạn chọn:

```bash
bash packaging/make-spare-key.sh <thư mục>
```

Script hỏi bạn một mật khẩu, ghi nửa riêng vào thư mục đó và dòng công khai vào `~/.ai-worker-keys/tunnel-spare-signers`, nơi mọi lần dựng Tunnel sau đó biên dịch vào. Đưa đúng dòng đó vào biến Actions `TUNNEL_SPARE_SIGNERS` của repo public. Sau đó mang nửa riêng ra khỏi máy và cất tách khỏi khoá cập nhật Viewer. Không có khoá dự phòng thì bản dựng in một dòng Note, và chỉ khoá cập nhật Viewer ký được bản cập nhật Tunnel.

**Ngày khoá cập nhật Viewer bị mất hay lộ.**

1. Tạo khoá cập nhật Viewer mới (xem [INSTALL.vi.md](INSTALL.vi.md)), đưa dòng của nó vào `~/.ai-worker-keys/viewer-update-signers` và `VIEWER_UPDATE_SIGNERS`, thay dòng cũ.
2. Dựng Tunnel với số bản cao hơn: nó mang khoá mới và khoá dự phòng.
3. Ký bằng khoá dự phòng: `KEY=<thư mục>/tunnel-spare WINDOWS_DIR=<thư mục> bash packaging/sign-tunnel-updates.sh`.
4. Gửi như trên. Khi mọi máy đã chạy bản này, khoá cũ không mở được gì nữa: từ đó bản cập nhật Viewer và Tunnel ký bằng khoá mới.

Không có khoá dự phòng thì mất khoá cập nhật Viewer nghĩa là phải cài tay lại mọi máy.

## Các file trên máy nhân viên

Cạnh thiết lập Tunnel, trong thư mục chỉ quản trị máy ghi được:

| File | Chứa gì |
|---|---|
| `tunnel-serial` | Số thứ tự của bản cập nhật cài gần nhất |
| `tunnel-update.journal` | Bước bộ cập nhật đã tới; mất khi nó xong |
| `tunnel-confirmed` | Tunnel mới ghi khi bảng đã trả lời |
| `tunnel-update.result` | Lần cập nhật gần nhất kết thúc ra sao, báo bảng ở lần chạy sau |
| `tunnel-failed` | Số thứ tự, số lần thử và thời điểm của bản cập nhật đã quay về |
| `tunnel.log`, `tunnel-update.log` | Chỉ trên Windows: dịch vụ và bộ cập nhật đã làm gì, giữ thêm một file `.old` cũ hơn |
| `update/` | Chương trình đã tải và bản kê của nó, tới khi bộ cập nhật lấy đi |

Cài Tunnel bằng tay sẽ dừng bộ cập nhật trước và xoá các file này, để một lần cập nhật dở dang không bao giờ đè lên bản vừa cài.

## Kịch bản thử trên máy ảo Windows

Trước lần phát hành đầu, trên một máy ảo Windows đã cài Tunnel, với một bản Tunnel mới hơn đã ký và được tích **Thử trước**. Mỗi ca kết thúc với Tunnel đang chạy, tới được bảng, và cột Tunnel nói đúng sự thật.

| Ca | Cách làm | Kết quả đúng |
|---|---|---|
| Cập nhật bình thường | Chờ lần hỏi, hoặc khởi động lại dịch vụ Tunnel | Bản mới sau vài phút; chỉ ở các máy **Thử trước** |
| Không tích | Bỏ tích **Thử trước**, ký một bản mới hơn | Không cập nhật tới khi bấm **Mở cho mọi máy** |
| Giết ở từng bước | `taskkill /f /im aiw-tunnel-update.exe` ngay sau khi mỗi bước hiện trong sổ (checked, stopped, backed-up, swapped, started) | Dịch vụ chạy lại bộ cập nhật; nó làm tiếp hoặc quay về; cuối cùng Tunnel chạy |
| Tắt nguồn lúc đang thay | Tắt cứng máy ảo khi sổ ghi `backed-up` hoặc `swapped` | Sau khi khởi động, Tunnel cũ hoặc mới chạy, không bao giờ không có cái nào |
| Bản hỏng | Ký một chương trình thoát ngay, hoặc một chương trình không tới được bảng (biên dịch sai địa chỉ bảng) | Về bản cũ trong 10 phút; cột Tunnel màu đỏ; thử lại sau một ngày, nhiều nhất ba lần |
| Chữ ký sai | Sửa một byte của bản kê trên máy chủ | Bị từ chối, không tải hay dừng gì; "từ chối bản cập nhật: sai chữ ký" |
| Cắt mạng lúc chờ | Ngắt mạng máy ảo sau bước `started` | Về bản cũ sau 10 phút |
| Ngủ lúc chờ | Cho máy ảo ngủ sau bước `started`, đánh thức sau 30 phút | Thời gian ngủ không tính; bản cập nhật xong |
| Cửa đang mở | Mở "Cho quản trị vào không cần hỏi" từ khay | Bản cập nhật chờ tới khi cửa đóng |
| Có người điều khiển | Nối vào bằng AI Worker Viewer | Bản cập nhật chờ tới khi phiên kết thúc |
| Cài tay lúc đang chờ | Chạy MSI khi sổ ghi `started` | Bản cài tay thắng; không còn sổ; bộ cập nhật không đặt lại gì |
| Bản cũ hơn | Ký một bản cũ hơn với số thứ tự mới hơn | Không nhận |
