Tiếng Việt | [English](USER-GUIDE.md)

# AI Worker: hướng dẫn sử dụng

Hướng dẫn này dành cho người dùng AI Worker hằng ngày, chia theo vai. Tìm vai của bạn trong bảng dưới và chỉ cần đọc phần đó.

Việc cài máy chủ và đóng gói file cài là việc của người quản trị, xem [INSTALL.vi.md](INSTALL.vi.md) và [server/README](../server/README.vi.md).

## Ai dùng phần nào

| Bạn là | Bạn dùng | Đọc phần |
|---|---|---|
| **Nhân viên** làm việc với Claude | Plugin trên máy mình: trang Phiên của tôi, khung bên cạnh, thanh cập nhật | [1. Nhân viên](#1-nhân-viên) |
| **Quản lý** theo dõi đội | Bảng nhóm trên trình duyệt, biểu tượng thanh menu hoặc tiện ích trình duyệt | [2. Quản lý](#2-quản-lý) |
| **Quản trị** bảng nhóm | Trang Quản trị: tài khoản, thiết bị và khoá đã ghép, địa điểm, gói Team | [3. Quản trị](#3-quản-trị) |

Một số từ dùng trong hướng dẫn:

- **Phiên:** một cuộc trò chuyện với Claude trong thẻ Code của app Claude (hoặc lệnh `claude`).
- **Trợ lý phụ:** Gemini, ChatGPT và Gemma. Claude giao việc phụ cho các trợ lý này; có hay không đều được.
- **Bảng nhóm:** trang cộng số liệu của cả nhóm, chạy trên máy chủ của nhóm.
- **Mã OTP:** mã 6 số trong app Google Authenticator hoặc Microsoft Authenticator, 30 giây đổi một lần.

---

## 1. Nhân viên

### 1.1 Cài đặt

Người quản trị gửi bạn một file cài cho hệ điều hành của bạn: `.dmg` (Mac), `.msi` (Windows) hoặc `.deb` (Ubuntu), hoặc một file zip có `GUIDE.vi.txt` bên trong. Tóm tắt:

1. Mở file cài. Trên Mac, mở **Install AI Worker** từ file `.dmg` (hoặc từ file zip đã giải nén): một cửa sổ dẫn bạn đi tiếp. Trên Windows, mở file `.msi`, ở màn hình cuối bấm **Finish** (sau này: menu Start, **Finish AI Worker setup**); một cửa sổ hỏi ngôn ngữ, AI Lead và tên hiển thị, rồi cài và hiện từng bước; khi cần bạn làm gì (như đăng nhập ChatGPT trong trình duyệt) cửa sổ báo ngay, kèm nút bấm. Trên Ubuntu, gõ `sudo apt install ./<tên file>.deb` trong Terminal thì cửa sổ cài mở ngay, giống cửa sổ trên Mac (mở bằng App Center: bấm **Finish AI Worker setup** trong menu ứng dụng); khi Ubuntu hỏi mật khẩu máy, gõ vào hộp của chính Ubuntu. Với file zip, bạn cũng có thể chạy `INSTALL-Mac.command`, `INSTALL-Windows.bat` hoặc `bash INSTALL-Linux.sh` trong terminal.
2. Trên Windows và Ubuntu, chọn ngôn ngữ trước (Mac: nút chuyển ở màn hình đầu).
   - Lần đầu, máy Mac có thể chặn file. Mở **System Settings > Privacy & Security**, kéo xuống dòng báo file bị chặn, bấm **Open Anyway**, rồi bấm đúp file lần nữa. (Từ macOS 15, chuột phải > Open không còn cho qua.) Gói của nhóm có thể hiện thêm màn hình **Vị trí**: cho phép, hoặc bỏ qua nếu bạn muốn.
3. **Chọn AI Lead:** Claude Code (khuyến nghị), Codex hoặc Cursor. Máy chưa có thì bộ cài cài giúp. Nếu Claude chưa đăng nhập, bấm **Mở app Claude**; bạn đăng nhập xong là bộ cài tự nhận ra.
4. **Tài khoản:** email lấy từ tài khoản của Lead nên không phải gõ gì. **Tên hiển thị** được điền sẵn bằng tên của bạn trên máy; sửa thành tên đồng nghiệp vẫn gọi bạn.
5. Bộ cài hỏi có cài các trợ lý phụ không (danh sách tuỳ Lead; với Codex hoặc Cursor làm Lead, giao việc cho trợ lý sẽ có ở bản sau). Đồng ý với trợ lý nhóm đang dùng; bỏ qua hết cũng được. Công cụ viết code (Node.js, Playwright và Chrome DevTools cho Lead của bạn) mặc định được thêm ở bước cuối.
6. Khi cửa sổ báo **Hoàn tất**, hãy đóng nó; trang Phiên của tôi mở ra nếu ô **Mở trang Phiên của tôi khi đóng** còn được tick (trong terminal thì trả lời câu hỏi). Rồi thoát hẳn app Claude và mở lại. Trên Windows, đóng cửa sổ chỉ làm app ẩn đi: bấm chuột phải vào biểu tượng Claude cạnh đồng hồ rồi chọn **Exit**.

**Đúng là:** trong phiên mới, gõ `/me` thì trình duyệt mở một trang có phiên của bạn. Nếu Lead là Codex hay Cursor, màn hình Hoàn tất chỉ cách bắt đầu; Codex hay Cursor có trên máy thì cũng hiện trên bảng nhóm, và màn hình đó nói cách tắt.

Cài xong có thể xoá thư mục vừa giải nén: plugin đã được chép vào thư mục người dùng.

### 1.2 Các lệnh

Gõ trong ô chat của thẻ Code:

| Lệnh | Tác dụng |
|---|---|
| `/me` | Mở trang Phiên của tôi của máy này trên trình duyệt |
| `/me-pane` | Mở Phiên của tôi trong khung bên cạnh ô chat. `/office` và `/office-pane` tạm thời vẫn chạy, là tên cũ |
| `/ai-worker:update` | Kiểm tra bản mới trên máy chủ của nhóm và cài |
| `/ai-worker:help` | Liệt kê những gì plugin có trên máy này: lệnh, skill, trợ lý phụ |
| `/ai-worker:board` | Cho quản lý: ghép máy này với bảng nhóm, để Claude trả lời được câu hỏi về cả đội (xem 2.5) |
| `/ai-worker:voice` | Nói thay vì gõ, có cả tiếng Việt: mở trang cài đặt đọc chính tả của máy này và hiện các bước |

**Nói thay vì gõ.** Bạn không cần tự tìm trang cài đặt: gõ `/ai-worker:voice`, hoặc cứ nói với Claude là bạn muốn nói thay vì gõ. Trên Mac, lệnh mở trang Keyboard của System Settings, ở đó bạn bật Dictation và tick ngôn ngữ của mình một lần; sau đó chỉ cần bấm phím micro một lần trong ô soạn tin (đừng giữ: giữ phím là gọi Siri) rồi nói. Trên Windows, lệnh mở trang Language & region, ở đó bạn thêm ngôn ngữ của mình một lần; sau đó bấm phím Windows + H. Plugin không đổi cài đặt nào và không nghe gì cả: tính năng đọc chính tả là của chính máy bạn. Mac ghi ngay dưới mục Dictation là giọng nói ở lại trên máy hay gửi về Apple; Windows gửi về Microsoft. Khi giọng nói rời khỏi máy thì đừng đọc tên người hay số liệu nội bộ.

**Trước một lệnh phá huỷ công việc.** Khi Claude sắp xoá cả một thư mục, bỏ các thay đổi chưa lưu vào git (`git reset --hard`), ghi đè máy chủ git dùng chung (`git push --force`) hay xoá các file chưa được theo dõi (`git clean`), và cả trước khi chạy ngay một script vừa tải về (`curl … | sh`), tắt bước kiểm app tải về của macOS (Gatekeeper), ghi thẳng ra hay xoá một ổ đĩa, hoặc mở một file cho mọi người dùng (`chmod 777`), hộp xin phép của app mở ra và nói bằng lời thường điều gì sẽ mất. Việc này xảy ra ở mọi chế độ quyền, kể cả các chế độ tự chạy: chỉ bạn trả lời được, và ở nơi không có ai để trả lời thì lệnh không chạy. Các thư mục mà một lần build sẽ tạo lại (`node_modules`, `dist`, `build` và tương tự) và thư mục tạm của hệ thống thì được bỏ qua. Đây là lưới an toàn cho các dạng phổ biến, không phải bảo đảm: lệnh xoá viết kiểu khác, hoặc nằm trong một script, sẽ không được thấy. Muốn tắt thì xem 1.7.

**Plugin còn mang theo gì.** Gõ `/ai-worker:help` để xem danh sách đúng như trên máy bạn. Tóm tắt:

- **Skill,** là các bài hướng dẫn Claude làm theo khi bạn gõ tên hoặc nói bằng lời của mình: cho việc hằng ngày có `/ai-worker:handoff` (ghi bàn giao để phiên sau làm tiếp), `/ai-worker:meeting-notes` (biến ghi chú thô thành biên bản họp), `/ai-worker:lesson-generator` (dựng một khoá học nhỏ), `/ai-worker:wtf` (giải thích lại câu trả lời vừa rồi, một file hay một link bằng lời dễ hiểu), `/ai-worker:write-paper` (viết bài báo tạp chí hay hội nghị từ kết quả của chính bạn, tài liệu tham khảo đã kiểm), `/ai-worker:write-patent` (soạn nháp đơn sáng chế từ sáng chế của bạn, đã đối chiếu với các sáng chế đã có), `/ai-worker:make-skill` (biến một tài liệu hay quy trình của phòng bạn thành skill mới: nó từ chối nguồn có mật khẩu hay khoá, giữ skill ở dạng bản nháp, và chỉ bật khi bạn đồng ý).
- **Trợ lý phụ** (xem 1.4): Claude tự giao việc phụ cho Gemma, ChatGPT hoặc Gemini, nhưng chỉ cho những trợ lý đã cài trên máy bạn. Danh sách cho biết máy bạn có cái nào.
- **Skill cho người viết code hoặc vận hành hệ thống,** như `/ai-worker:tdd`, `/ai-worker:qa-test`, `/ai-worker:security-audit`, `/ai-worker:write-spec`, và trợ lý `planner` cho quyết định lớn. Chúng cũng đi kèm plugin; bạn không làm loại việc đó thì cứ bỏ qua. Một vài skill cần thêm công cụ: xem [SKILLS.vi.md](SKILLS.vi.md).

Plugin tự thêm các công cụ của nó (các trợ lý phụ, và bảng nhóm khi đã ghép): Claude Code liệt kê chúng dưới tên `ai-worker`, và không có máy chủ MCP riêng nào để cài thêm.

### 1.3 Trang Phiên của tôi (`/me`)

Trang chỉ hiện các phiên trên **máy của bạn**:

Trên Linux trang (mở bằng `/me`, mục **Mở bảng** của biểu tượng khay, hay nút **Đóng** của cửa sổ cài) mở ở một địa chỉ dạng `http://127.0.0.1:43123/…/index.html` chứ không mở thẳng file: Firefox có sẵn của Ubuntu không mở được file trong thư mục ẩn. Một chương trình nhỏ của plugin đưa trang cho trình duyệt, chỉ trong máy này, và tự tắt 30 phút sau khi bạn đóng trang; gõ `/me` là nó chạy lại.

- **Sơ đồ:** mỗi phiên đang mở, nối với Claude và các trợ lý phụ. Phiên màu xanh lá là đang làm, màu vàng là đang chờ bạn trả lời.
- **Bấm vào một phiên** để xem kế hoạch, mức đầy của ngữ cảnh và chi phí.
- **Khi cuộc trò chuyện dài,** có dòng nhắc ở mức 60% và 80% ngữ cảnh. Quá 80% thì Claude cũng được báo: nó làm xong việc bạn nhờ, rồi ghi bàn giao và đề nghị một dòng mở phiên mới. Nếu sau đó Claude tự tóm tắt phần cũ để lấy chỗ, plugin dặn bản tóm tắt giữ lại lời dặn của bạn, các quyết định, việc đã hỏng và việc còn bỏ ngỏ, rồi có dòng báo cho bạn biết: cứ làm tiếp trong cùng cuộc trò chuyện, không cần mở phiên mới.
- **Làm tiếp trong phiên mới.** Khi bạn đã ghi bàn giao bằng `/ai-worker:handoff`, mỗi phiên mới được báo tên và ngày của năm ghi chú mới nhất. Bạn nói "làm tiếp báo cáo tháng" thì Claude đọc ghi chú đó trước; chỉ nói "làm tiếp" thì nó hỏi việc nào. Plugin chỉ đưa tên và ngày: ghi chú chỉ được mở khi bạn nhờ làm tiếp việc đó.
- **Chi phí:** hôm nay, 7 ngày qua, và biểu đồ đổi được kiểu (nến, đường, thanh, vùng, cột hay bản đồ nhiệt; theo giờ hoặc theo ngày). Trong menu khung thời gian, mục **Khoảng ngày** chỉ hiện những ngày bạn chọn, từ ngày này tới ngày kia; **7 ngày gần nhất** để quay về.
- **Hoạt động:** những việc đã làm trong các phiên đang mở, có ô lọc.
- **Models & quota:** đã dùng bao nhiêu hạn mức 5 giờ và 7 ngày của tài khoản Claude. Từ 80% thì chuyển đỏ, và một thanh hiện trên ô chat. Với hạn mức 5 giờ và 7 ngày, thanh còn nói bạn đang đi về đâu theo tốc độ trung bình từ lúc cửa sổ mở: `Theo tốc độ này thì khoảng 30 phút nữa là hết, sớm hơn lúc làm mới 2 giờ 30 phút`, hoặc đủ dùng tới lúc làm mới. Đây là đường thẳng kéo từ mức đã dùng, không phải lời hứa: việc sắp tới nặng hơn thì hết sớm hơn. Bấm **Ẩn** để ẩn thanh đó cho tới khi mức dùng tăng tiếp.

Plugin không bao giờ tự đổi mô hình. Muốn tiết kiệm hạn mức, tự gõ `/model sonnet`.

Trang mở từ một file trên máy bạn. Nội dung chat không đi đâu cả.

**Chi phí** tính theo giá API. Với gói thuê bao, đó là con số quy đổi để so sánh, không phải tiền bị trừ.

### 1.4 Trợ lý phụ

Claude giao việc phụ cho các trợ lý theo quy định của nhóm:

| Trợ lý | Giỏi việc gì | Quy tắc dữ liệu |
|---|---|---|
| **Gemma** | Tóm tắt, phân loại | Trợ lý duy nhất được nhận dữ liệu nhạy cảm. Chạy ngay trên máy bạn (`gemma4:26b`, với máy đủ mạnh) thì dữ liệu không rời máy. Với máy quá yếu, Gemma có thể chạy trên máy chủ của nhóm: khi đó chữ gửi đi rời máy bạn tới máy chủ đó, Claude nêu tên máy chủ và hỏi bạn trước mỗi lần gửi. Máy mạnh mà được cho thêm máy chủ thì giữ dữ liệu nhạy cảm trên máy và có thể gửi chữ dài không có dữ liệu nhạy cảm lên máy chủ, vẫn hỏi bạn trước; máy chủ hỏng thì Gemma trên máy bạn trả lời và nói rõ điều đó |
| **ChatGPT** | Xem lại code, tìm lỗi | Không bao giờ nhận tên người, tài liệu nội bộ, số liệu hay mật khẩu |
| **Gemini** | Tra cứu web, tạo ảnh | Như ChatGPT |

Trước khi gửi gì sang ChatGPT hay Gemini, Claude hỏi bạn, trừ khi đã có một quy tắc quyền cho phép sẵn trợ lý đó. Chế độ quyền không hỏi gì thì không được tính là quy tắc như vậy: bạn vẫn được hỏi, vì chữ sẽ rời khỏi máy bạn. Trợ lý nào chưa cài thì bàn của trợ lý đó bị ẩn trong Phiên của tôi. Chữ có thứ trông như khoá, token hay mật khẩu (khoá AWS hay GitHub, khoá riêng, mật khẩu trong chuỗi kết nối hay trong một dòng `.env`, và tương tự) thì hoàn toàn không được gửi, dù có quy tắc hay chế độ nào: Claude được báo đã thấy gì và ở dòng nào, không kèm giá trị, để bỏ nó ra rồi gửi lại.

Trước khi Claude chạy `git commit`, các dòng commit thêm vào cũng được đọc như vậy. Dòng nào có thứ trông như bí mật thì bạn được hỏi trước, kèm file và dòng nhưng không kèm giá trị: bí mật đã vào git thì ở lại trong lịch sử, kể cả khi commit sau bỏ nó đi. Còn khi một trang web hay kết quả tìm kiếm Claude đọc có chữ nhắm vào AI (lệnh bỏ qua hướng dẫn trước, giấu bạn điều gì, hay gửi khoá đi đâu đó), bạn thấy một thông báo ngắn và Claude được báo đó là chữ của trang, không phải yêu cầu của bạn. Câu trả lời từ trợ lý phụ gửi về cũng được đọc như vậy: câu nào có bí mật, chữ nhắm vào AI hay lệnh không hoàn tác được thì Claude được báo và được đếm lại.

Khi bạn mở Claude trong một repo có file tự cấu hình AI, bạn thấy một dòng về những gì mới: ví dụ `.mcp.json khai báo server MCP "helper" chạy lệnh node tools/server.js`, hay `.claude/settings.json cho Claude chạy mọi lệnh mà không hỏi (Bash(*))`. Các file này đến cùng một lần clone hay pull. Nếu không phải bạn thêm, hãy mở ra xem trước khi làm tiếp; Claude cũng được báo như vậy và hỏi bạn trước khi chạy gì vì chúng. Không có gì bị chặn. Mỗi thay đổi chỉ báo một lần: phiên sau trong cùng repo không nói gì cho tới khi một file trong số đó đổi, và repo bạn đã có hơn 14 ngày thì lần đầu cũng không nói gì.

Đăng nhập sau: mở Terminal hoặc PowerShell, gõ `codex login` (ChatGPT) hoặc `agy` (Gemini).

### 1.5 Cập nhật

Khi người quản trị phát hành bản mới, thanh trên ô chat báo có bản mới, kèm nút **Cập nhật** và **Để sau**; gõ `/ai-worker:update` cũng được.

1. Bấm **Cập nhật** và chờ báo đã cài xong.
2. Trong app Claude desktop (Mac, Windows, Linux), một câu hỏi hiện ra đề nghị đóng app rồi mở lại: chọn **Mở lại ngay** (các phiên đang làm dở sẽ dừng), hoặc **Để sau** rồi tự làm. Ở nơi khác thì thoát hẳn app Claude rồi mở lại.

Bản mới chỉ được cài khi có chữ ký đúng của người quản trị. Máy phải ở trong mạng của tổ chức mới tải được, trừ khi quản trị đã cho máy đó gửi từ mọi mạng. Bản trước được giữ trong thư mục `ai-worker.old` cạnh thư mục plugin.

### 1.6 Máy bạn gửi những gì

Chỉ gói cho nhóm mới gửi; gói thường không gửi gì.

- **Gửi lên máy chủ của nhóm:** họ tên, email tài khoản của AI Lead, mã máy, địa chỉ IP, số phiên đang mở, đang làm, đang chờ và vì sao chờ (xin quyền, câu hỏi hay cần đăng nhập lại, mỗi loại một con số), token, chi phí, hạn mức, số việc giao cho từng trợ lý, phiên bản plugin; cùng với bản băm một chiều của mã phần cứng máy, các model Claude và loại trợ lý đang dùng, trợ lý nào đã cài, số lần plugin đã chặn, và một bản ghi cho mỗi việc giao cho trợ lý (độ dài, kết quả và dấu vân tay, không bao giờ có chữ).
- **Bộ nối cho Codex, Cursor và Gemini CLI gửi,** nếu bạn đã cài (xem 1.10): họ tên và email, mã máy, và với mỗi công cụ là số phiên đang mở, đang làm, đang chờ.
- **Không bao giờ gửi:** nội dung chat, câu hỏi, câu trả lời, tên file, nội dung file, tên dự án.

Muốn tắt gửi trên một máy: thêm `"sharing": { "enabled": false }` vào `config.js` (xem 1.7) và báo người quản trị.

### 1.7 Tuỳ chỉnh của bạn

Hai file trong thư mục người dùng, ở `.local/share/ai-worker/` (Windows: `%USERPROFILE%\.local\share\ai-worker\`):

| File | Sửa được gì |
|---|---|
| `user.json` | Họ tên, email, và `language` (`"en"` hoặc `"vi"`) |
| `config.js` | Tên hiển thị, `usdRate` (tỉ giá đô la ra đồng, chỉ dùng khi hiện tiếng Việt), bật tắt từng trợ lý trong `workers`, và `"askBeforeDestructive": false` để tắt câu hỏi trước lệnh phá huỷ công việc, và `"commitTrail": true` để Claude được nhắc, sau mỗi commit nó tạo, sửa lại lời commit thiếu loại thay đổi, nguyên nhân của lỗi hay thứ đã đo (`hooks/committrail.ts`; mặc định tắt, không bao giờ chặn commit) |

Cập nhật không bao giờ ghi đè `config.js`. Các trang trên trình duyệt còn có nút **EN / VI** ở trên cùng.

### 1.8 Gỡ cài đặt

Trên Windows, bấm đúp `UNINSTALL-Windows.bat` trong thư mục đã giải nén và trả lời `y`. Cửa sổ kết thúc bằng "Xong. Nếu Claude Code đang mở: thoát hẳn rồi mở lại." Việc này bỏ đăng ký plugin và xoá thư mục plugin; họ tên và lịch sử của bạn trong `%USERPROFILE%\.local\share\ai-worker` được giữ. Cài từ `AI-Worker-Plugin.msi` thì vào Settings > Apps > **AI Worker plugin** > Uninstall, kết quả như nhau.

Trên Mac hay Linux, hoặc gỡ bằng tay, trong Terminal hoặc PowerShell:

```bash
claude plugin uninstall ai-worker@ai-worker
claude plugin marketplace remove ai-worker
```

Rồi xoá thư mục `claude-plugins-ai-worker` trong thư mục người dùng.

### 1.9 Gặp lỗi

| Hiện tượng | Cách xử lý |
|---|---|
| Ở phiên mới, danh sách không có `/me` hay `/update`, hoặc có dòng `/me isn't a command here` | Trước tin nhắn đầu tiên, app chỉ biết các tên `ai-worker:me`, `ai-worker:me-pane` và `ai-worker:update`: chọn một tên trong danh sách. Gõ `/me` rồi bấm Enter cũng chạy. |
| Gõ `/me` không có gì | Thoát hẳn app Claude rồi mở lại, hoặc gõ `/reload-plugins` |
| Bộ cài báo không tới được máy chủ | Số liệu của bạn chưa lên bảng nhóm. Kiểm tra máy đang ở mạng của tổ chức và gửi ảnh chụp cho người quản trị |
| Thiếu bàn của một trợ lý phụ | Trợ lý đó chưa cài hoặc chưa đăng nhập; xem 1.4 |
| Cập nhật không được | Kiểm tra máy đang ở mạng của tổ chức; nếu vẫn lỗi, xin người quản trị gói cài mới |
| `/ai-worker:update` báo mạng bạn đang dùng chưa được phép vào máy chủ của nhóm | Máy bạn không bị lỗi gì: máy chủ chỉ trả lời những mạng mà quản trị viên đã thêm. Gõ lại `/update` khi ở văn phòng, hoặc nhờ quản trị viên thêm mạng bạn đang dùng |

### 1.10 Codex, Cursor và Gemini CLI

Nếu bạn còn làm việc trong Codex, Cursor hoặc Gemini CLI, các phiên đó cũng hiện được trên bảng nhóm. Việc này không cần Claude Code.

1. **Ở đâu:** file cài người quản trị gửi bạn (xem 1.1). **Làm gì:** chạy như bình thường. Với gói cho nhóm, Codex và Cursor tìm thấy trên máy được nối với bảng tự động, không hỏi gì. **Kết quả đúng:** màn hình Hoàn tất báo điều đó và cách tắt. Chỉ muốn cài bộ nối thì chạy `bash ai-worker/connectors/install.sh` trong thư mục plugin (Windows: `connectors\install.ps1`).
2. **Riêng Codex. Ở đâu:** Terminal. **Làm gì:** gõ `codex`, rồi gõ `/hooks`, và bấm tin cậy bảy hook có lệnh kết thúc bằng `ai-worker-hook.sh` (hook là một chương trình nhỏ mà công cụ tự chạy ở những thời điểm nhất định). **Kết quả đúng:** `/hooks` ghi các hook đó là đã tin cậy. Cursor và Gemini CLI không cần bước này: chỉ cần đóng rồi mở lại.

**Nó gửi gì:** họ tên và email của bạn, mã máy, và với mỗi công cụ là số phiên đang mở, đang làm, đang chờ. Không bao giờ gửi những gì bạn gõ hay công cụ trả lời.

**Muốn gỡ:** trong Terminal gõ `bash ~/.local/share/ai-worker/connector/install.sh --uninstall` (Windows: `powershell -ExecutionPolicy Bypass -File "%USERPROFILE%\.local\share\ai-worker\connector\install.ps1" -Uninstall`). Cửa sổ báo `Xong. Codex, Cursor và Gemini CLI không còn gửi gì lên bảng.`

### 1.11 Chi phí và tốc độ của dự án hay ứng dụng AI do nhóm tự làm

Nếu nhóm bạn làm một dự án hay ứng dụng AI có gọi LLM và cần báo cáo chi phí và hiệu năng, skill `ai-cost-report` đo giúp. Hãng nào cũng được: Claude, GPT, Gemini, Grok, DeepSeek, Mistral, model qua OpenRouter, hay model chạy ngay trên máy của nhóm (Ollama, vLLM). Số liệu do chính dự án đo: mỗi câu trả lời của LLM kèm số token (`usage`, số mẩu chữ mà hãng tính tiền), và một bộ đo nhỏ cộng chúng lại cho từng yêu cầu của người dùng, kèm thời gian. Bộ đo không bao giờ ghi người dùng hỏi gì, model trả lời gì, người dùng là ai, hay thông báo lỗi. Không gửi gì lên bảng nhóm, trừ khi máy chủ của dự án được cấp khoá cho việc đó (xem 2.6 và 3.8). Đủ các bước, cả cách làm tay và ngôn ngữ khác: [AI-PROJECTS.vi.md](AI-PROJECTS.vi.md).

1. **Ở đâu:** Claude Code, mở trong thư mục code của dự án. **Làm gì:** gõ `/ai-worker:ai-cost-report` và nói dự án nào cần đo. **Kết quả đúng:** Claude tìm chỗ dự án gọi LLM và đưa ra vài dòng sẽ thêm: chép một file (`ai_meter.py` cho Python, `ai-meter.cjs` cho Node, và mỗi ngôn ngữ C#, Go, Java hay Kotlin, Rust, C hay C++ một file; ngôn ngữ khác nữa thì tự ghi đúng dòng đó theo `FORMAT.md`). Chưa có gì thay đổi cho tới khi bạn đồng ý.
2. **Ở đâu:** máy chạy dự án. **Làm gì:** chạy như thường, với người dùng thật, trong khoảng thời gian cần báo cáo. Chạy thử thì khởi động với `AI_METER_ENV=test` để tách riêng. **Kết quả đúng:** file `ai-meter.jsonl` cạnh dự án thêm một dòng cho mỗi yêu cầu.
3. **Ở đâu:** Claude Code. **Làm gì:** đưa file cho Claude và nhờ làm báo cáo, tiếng Việt hay tiếng Anh, cho những ngày cần. **Kết quả đúng:** `ai-cost-report.html` (mở bằng trình duyệt; **In** để lưu PDF) và `ai-cost-report.csv` (mở bằng Excel hay Google Sheets): số yêu cầu, số lần gọi LLM và token mỗi yêu cầu, tiền mỗi yêu cầu và mỗi 1.000 yêu cầu, thời gian trung bình, p95 (mức thời gian mà 95 trên 100 yêu cầu không vượt quá) và chậm nhất, theo từng model.

**Điều báo cáo không biết:** yêu cầu nào câu trả lời không kèm số token thì ghi "không đo được", model nào chưa có trong file giá thì ghi "chưa có giá"; cả hai đều không tính là 0. Model chạy trên máy của nhóm ghi "chạy trên máy, không tính tiền API": vẫn có token và thời gian, còn chi phí của chính các máy thì không có. File giá là giá niêm yết đọc từ trang giá của Anthropic, OpenAI, Google và xAI vào ngày ghi trong đó; hãng khác, hay giá nhóm đã thương lượng, thì nhờ Claude ghi vào một file giá riêng của bạn. Mục "nếu cùng số token đó gửi cho model khác" chỉ là ước tính; muốn so thật thì chạy dự án trên model kia với `AI_METER_ENV=test` rồi làm báo cáo cho các yêu cầu đó.

---

## 2. Quản lý

### 2.1 Đăng nhập bảng nhóm

1. Xin người quản trị một tài khoản. Họ gửi bạn một mã QR.
2. Trên điện thoại, mở **Google Authenticator** (hoặc Microsoft Authenticator), bấm **+**, chọn **Quét mã QR** và quét mã đó.
3. Trên máy tính, mở địa chỉ bảng nhóm người quản trị đưa (ví dụ `https://aiworker.example.com`).
4. Gõ tên tài khoản và mã 6 số đang hiện trong app, bấm **AUTHENTICATE ▸**.

**Đúng là:** bảng điều khiển mở ra. Một lần đăng nhập dùng được 8 giờ. Mỗi mã chỉ dùng được một lần; bị từ chối thì chờ mã kế tiếp.

**Bằng Telegram** (khi người quản trị đã bật): đăng nhập một lần bằng tên và mã, mở bảng nhóm (`/board`), bấm **Telegram**, nhập mã 6 số rồi bấm nút Telegram. Từ đó về sau, bấm **Log in with Telegram** ở trang đăng nhập và xác nhận trong Telegram. Thao tác quản trị vẫn hỏi mã 6 số.

Bảng nhóm chỉ mở được từ mạng của tổ chức.

### 2.2 Bảng điều khiển và bảng nhóm

Bảng điều khiển, trang mở ra sau khi đăng nhập, tự cập nhật mỗi giây:

- **Dải trạng thái trên cùng:** bao nhiêu người đang làm, đang chờ, đang rảnh, và các cảnh báo như có người gần hết hạn mức.
- **Sơ đồ:** mỗi người nối với Claude và các trợ lý phụ; hạt sáng chạy nghĩa là đang làm hoặc đang giao việc. **Bấm vào một người** để xem số liệu của người đó.
- **Phiên bản plugin:** cạnh tên mỗi người trong danh sách, trên ô của người đó ở sơ đồ và trong thẻ chi tiết (`PLUGIN 0.50.22 · NEWEST 0.58.1`), và sau tên trong khung thanh menu và khung Telegram. Màu vàng nghĩa là cũ hơn bản mới nhất trong nhóm: người đó nên gõ `/update`. Ai dùng nhiều máy thì hiện bản cũ nhất trong các máy còn gửi số liệu trong một ngày qua; bản cài cũ bỏ lại trên máy đã cài lại không được tính.
- **Bản đồ nhiệt:** ai dùng nhiều nhất, vào giờ nào, trong 24 giờ qua.
- **Chỉ số hôm nay, mức dùng từng trợ lý, nhật ký sự kiện** (mới nhất ở trên) **và biểu đồ 24 giờ.**
- **Chế độ xem** (góc dưới bên trái): Mặc định (phẳng), 2.5D (nghiêng) hoặc 3D (kéo để xoay) cho sơ đồ, hay **Bản đồ** cho các văn phòng, có riêng ba kiểu 2D, 2.5D và quả địa cầu 3D. Trang trên máy của chính bạn chỉ có ba kiểu xem sơ đồ.
- **Tua lại 24 giờ:** xem lại diễn biến trong ngày; **Về hiện tại** để quay về số liệu đang chạy.
- **Giải thích** cho biết mỗi màu, mỗi đường nghĩa là gì.
- **Bảng nhóm** (`/board`, nút **Bảng nhóm** ở trên cùng): cùng số liệu dạng bảng, có cột Plugin cho biết máy nào chưa lên bản mới nhất. Bên dưới bảng, phần **Mức dùng theo tuần và theo tháng** mở đầu bằng biểu đồ: chi phí của cả đội theo tuần trong 12 tuần gần nhất và theo tháng trong tối đa 13 tháng, rồi mỗi văn phòng một hàng cột nhỏ, tất cả cùng một thang đo. Cột sọc là tuần hoặc tháng chưa trọn: tuần, tháng hiện tại, hoặc tuần, tháng bắt đầu có số liệu. Rê chuột vào một cột, hoặc chạm vào nó trên điện thoại, để xem ngày tháng và số tiền chính xác. Dưới biểu đồ là bảng cho thấy chi phí tuần này và tháng này của cả đội, từng văn phòng và từng người, đặt cạnh tuần trước và tháng trước. ▲ và ▼ là so với cùng số ngày trước đó, nên ngày thứ Tư được đem so với thứ Hai tới thứ Tư của tuần trước. Dấu gạch nghĩa là lúc đó máy chủ chưa có số liệu. Màn hình treo tường không có phần này.

Màu: xanh lá là đang làm, vàng là đang chờ trả lời, xanh nhạt là đang rảnh, xám là không kết nối.

Một người thường mở nhiều phiên cùng lúc. Ai đang chờ trả lời ở một phiên trong khi phiên khác vẫn chạy thì hiện màu vàng, nhưng được đếm cả đang chờ lẫn đang làm: có tên ở cả thẻ **Đang chờ** và thẻ **Đang làm** của khung nhỏ, và nằm trong cả hai con số trên bảng, trong Telegram và trong công cụ office_board. Vì vậy số "đang làm" cộng số "đang chờ" có thể lớn hơn số người đang trực tuyến.

Cạnh một người đang chờ, bảng, khung nhỏ và khung trong Telegram ghi lý do bằng vài chữ:
- **Xin quyền:** Claude xin chạy một lệnh hay một công cụ và chờ bạn đồng ý hoặc từ chối.
- **Câu hỏi:** Claude đã hỏi một câu, giữa lượt hay cuối lượt, và chờ bạn trả lời.
- **Cần đăng nhập lại:** tài khoản Claude bị đăng xuất (hoặc đăng nhập của nhà cung cấp đám mây đã hết hạn), nên Claude dừng. Chữ này màu đỏ, vì không câu trả lời nào gỡ được: người đó gõ `/login` trong Claude Code, đăng nhập, rồi gửi lại tin nhắn. Chữ giữ nguyên cho tới khi họ bắt đầu lượt mới.

Người đang chờ ở nhiều phiên thì hiện lý do gấp nhất: cần đăng nhập lại trước, rồi xin quyền, rồi câu hỏi. Người có plugin chưa cập nhật lên bản này, và các công cụ qua bộ nối, chỉ hiện "đang chờ", không có lý do. Thông báo thanh menu khi chờ quá lâu cũng ghi lý do ở tiêu đề.

Người dùng Codex, Cursor hoặc Gemini CLI có thêm một dòng dưới tên, ghi từng công cụ đang mở và nó đang làm gì. Với các công cụ này, đang chờ nghĩa là công cụ xin duyệt hoặc kết thúc lượt bằng một câu hỏi; chi phí, token và hạn mức của chúng không biết được, nên người chỉ dùng các công cụ đó không có số chi phí trên bảng.

Bảng chỉ biết về Claude Code trên các máy đã cài plugin, và về Codex, Cursor, Gemini CLI trên các máy đã cài bộ nối. Chat trên claude.ai bằng trình duyệt, thẻ Chat của app Claude và phiên Claude Code chạy trên đám mây đều không được đếm, nên người làm việc ở đó sẽ hiện là đang rảnh hoặc không kết nối. Đừng đọc bảng là "ai dùng Claude nhiều nhất".

### 2.3 Biểu tượng thanh menu

Một biểu tượng trên thanh menu (Mac), cạnh đồng hồ (Windows) hoặc thanh trên cùng (Ubuntu) cho biết bao nhiêu người đang chờ trả lời, kể cả khi đã đóng trình duyệt. Biểu tượng chuyển xanh dương khi có người chờ quá thời gian bạn đặt.

**Cài:**

1. Vào trang **Quản trị** nếu bạn có quyền, hoặc nhờ người quản trị; các file cài nằm ở mục **Cài đặt**, thẻ **Quản trị và quản lý**.
2. Tải bản cho máy của bạn:
   - **Mac:** **Tải cho macOS** ra file **AI-Worker.pkg** (máy chủ bản cũ thì là **AI-Worker.dmg**: kéo **AI Worker** vào Applications). Mở file, bấm **Tiếp tục** rồi **Cài đặt**, nhập mật khẩu đăng nhập máy Mac một lần; gói cài app kèm Tunnel, tắt cho tới khi quản trị bật, và mở app khi cài xong. Lần mở đầu tiên, vào **System Settings > Privacy & Security** và bấm **Open Anyway**.
   - **Windows:** **Tải cho Windows** (**AI-Worker.msi**). Windows sẽ cảnh báo 2–3 lần vì file chưa có chữ ký của hãng lớn; chọn **Keep**, rồi **More info > Run anyway**. Tích ô đồng ý điều khoản và bấm **Install**. Không cần mật khẩu quản trị máy.
   - **Ubuntu:** **Tải cho Ubuntu (.deb)** rồi chọn file theo chip của máy (đa số máy: Intel hoặc AMD), mở bằng App Center, hoặc gõ `sudo apt install ./ai-worker_amd64.deb`.
3. Chỉ cài file bạn tự tải từ bảng nhóm. Không mở file cài nhận qua email hay chat.

**Ghép (chỉ lần đầu):** bấm biểu tượng, chọn **Ghép bằng tài khoản của tôi**, gõ tên tài khoản và mã 6 số. Mỗi tài khoản ghép được 2 máy. Nếu báo mạng đổi đường, văn phòng bạn có hai đường Internet: bấm lại, hoặc nhờ quản trị gắn cả hai địa chỉ vào cùng một địa điểm ở trang Quản trị.

**Đúng là:** trong vòng 1 phút biểu tượng hiện số người đang chờ; bấm vào thì mở khung nhỏ có năm thẻ: **Đang chờ, Đang làm, Hạn mức, Chi phí, Cài đặt**.

Ở mạng bảng không cho phép (quán cà phê, ở nhà), biểu tượng mờ đi và khung ghi "Mạng này không được phép tới bảng". Máy vẫn giữ ghép, về lại mạng được phép là chạy tiếp.

Trong **Cài đặt** có thể bật tắt thông báo và chọn chờ bao lâu thì báo (5, 10, 15, 30 hoặc 60 phút; mặc định 10), đổi ngôn ngữ, tự chạy khi đăng nhập, bỏ ghép, hoặc gỡ app. Mỗi lần có người chờ lâu chỉ báo một lần, không báo mỗi phút.

**Cập nhật:** khi bảng có bản app mới hơn, một thông báo báo một lần và menu của biểu tượng hiện dòng **Cập nhật lên bản …** ở trên cùng (trên Mac, bấm chuột phải vào biểu tượng). Bấm dòng đó: trình duyệt tải file cài mới từ bảng. Chỉ quản trị tải được; người khác nhờ quản trị gửi file. Rồi cài đè lên bản cũ, máy vẫn giữ ghép:
- **Mac:** mở khung, vào **Cài đặt**, bấm **Thoát app**, rồi mở file .dmg, kéo **AI Worker** vào Applications và chọn **Replace**.
- **Windows:** mở file .msi; nó tự thay app đang cài.
- **Ubuntu:** mở file .deb bằng App Center, hoặc `sudo apt install ./ai-worker-menubar.deb`.

**Tự cập nhật:** khi bảng có bản cập nhật có chữ ký, app tự cập nhật: một thông báo, rồi "Đang tải bản … 40%" và "Đang cài…" trong menu và trong Cài đặt, rồi tự mở lại ở bản mới (Ubuntu hỏi mật khẩu máy). Có trục trặc thì app nói lý do và giữ bản cũ. Tắt **Tự động cài bản mới** trong Cài đặt nếu muốn chỉ cập nhật khi mình chọn.

**Trong Cài đặt,** dòng **Phiên bản app** cho biết số bản của app và lúc nó hỏi bảng gần nhất; **Kiểm tra bản mới** hỏi ngay, **Lịch sử phiên bản** mở danh sách thay đổi. Khi có bản mới, dòng đó báo luôn, kèm nút **Tải về** làm đúng như dòng trong menu.

**Kết quả đúng:** dòng **Cập nhật lên bản …** không còn trong menu. Biểu tượng cài trước khi có tính năng này không bao giờ hiện dòng đó: cập nhật tay một lần theo cách trên.

### 2.4 Tiện ích trình duyệt

Cho quản lý thích dùng trình duyệt: tiện ích Chrome hoặc Edge hiện số người đang chờ trên biểu tượng, bấm vào mở đúng khung nhỏ như trên.

1. Xin người quản trị file `AI-Worker-extension.zip` (nút **Tiện ích Chrome, Edge** ở trang Quản trị). Giải nén vào chỗ cố định, ví dụ Documents: xoá thư mục đi thì tiện ích hỏng.
2. Mở `chrome://extensions` (Edge: `edge://extensions`), bật **Developer mode**, bấm **Load unpacked**, chọn thư mục `AI-Worker-extension`.
3. Bấm biểu tượng tiện ích, gõ địa chỉ dùng để mở bảng nhóm (ví dụ `https://aiworker.example.com`), cho phép truy cập đúng trang đó, rồi đọc mã 8 số cho người quản trị.

**Đúng là:** trong vòng 1 phút sau khi người quản trị duyệt, biểu tượng hiện số người đang chờ.

Tiện ích không giữ mật khẩu, mã OTP hay cookie đăng nhập nào.

### 2.5 Hỏi Claude về bảng

Quản lý có thể hỏi Claude về cả đội bằng lời của mình, gõ hoặc nói, bằng tiếng Việt: "ai đang chờ lâu nhất?", "tuần này văn phòng nào tốn nhất?". Claude đọc số liệu của bảng rồi trả lời.

1. Trong Claude Code trên máy bạn, gõ `/ai-worker:board`. Lệnh hiện một mã 8 số, dùng được trong 10 phút.
2. Đọc mã cho người quản trị của bảng. Người đó mở trang Quản trị, mục **Thiết bị và khoá đã ghép**, nhập mã, bấm **Xem yêu cầu**, xem đúng loại là "plugin Claude của quản lý", rồi bấm **Duyệt**.
3. Gõ lại `/ai-worker:board`.

**Đúng là:** lệnh báo máy đã ghép, và từ tin nhắn kế tiếp Claude trả lời được câu hỏi về cả đội.

- **Claude đọc được gì:** đúng những gì màn hình treo tường hiện: tên từng người, trạng thái, số phút đang chờ, chi phí hôm nay và 7 ngày, hạn mức và mô hình, cùng các văn phòng. Không bao giờ có email hay IP.
- **Số liệu đi đâu:** những con số Claude đọc trở thành một phần cuộc trò chuyện của bạn với Claude, như mọi thứ khác bạn làm cùng nó. Máy chủ bảng không lưu câu hỏi hay câu trả lời nào.
- **Muốn nói thay vì gõ:** gõ `/ai-worker:voice` một lần để cài đọc chính tả của máy (xem 1.2), rồi dùng nó trong ô nhập của Claude: phím micro trên Mac, phím Windows + H trên Windows. Lệnh `/voice` của Claude Code không có đủ mọi ngôn ngữ, trong đó chưa có tiếng Việt.
- **Muốn dừng:** gõ `/ai-worker:board unpair`, hoặc người quản trị bấm **Gỡ ghép** ở trang Quản trị. Ngoài mạng văn phòng thì bảng không trả lời, và lần ghép vẫn được giữ.
- Máy chưa ghép thì không có công cụ này, nên với nhân viên không có gì thay đổi.
- **Từ một công cụ AI khác:** Codex CLI, Cursor, Gemini CLI, hoặc Claude Code không có plugin này, hỏi được các câu tương tự qua cổng MCP của bảng. Mở trang `/mcp/connect` của bảng, đọc mã trang hiện ra cho quản trị, rồi dán khoá trang đưa vào công cụ của bạn. Những gì công cụ đó đọc sẽ được gửi tới hãng làm ra nó. Các bước và giới hạn: [INSTALL.vi.md](INSTALL.vi.md), mục "Hỏi bảng từ một công cụ AI (MCP)".
- **Từ Telegram** (khi quản trị đã bật): mở bot của bảng trong Telegram, bấm **Start** và đọc mã 8 số bot đưa cho quản trị. Được duyệt rồi thì bấm **Ai đang chờ**, **Chi phí**, **Văn phòng**, **Tổng quan** hoặc **Hạn mức**, hoặc gõ một câu ngắn như "ai đang chờ lâu nhất?". Không AI nào đọc câu hỏi: bot đưa một trong vài câu trả lời cố định lấy từ số liệu của bảng. Những gì chat đọc sẽ đi qua Telegram và nằm lại trong chat trên điện thoại của bạn. Gửi `/stop` để gỡ. Bot không bao giờ hỏi mã đăng nhập của bạn. Các bước và giới hạn: [INSTALL.vi.md](INSTALL.vi.md), mục "Hỏi bảng qua Telegram".
- **Bảng ngay trong Telegram** (khi quản trị đã cho phép chat của bạn): bấm **AI Worker** cạnh ô nhập tin để mở khung nhỏ của biểu tượng thanh menu ngay trong Telegram: ai đang chờ, ai đang làm, biểu đồ chi phí 7 ngày, hạn mức và chi phí. Khung mở được ở mạng văn phòng. Các bước: [INSTALL.vi.md](INSTALL.vi.md), mục "Khung của bảng bên trong Telegram".
- **Tin nhắn khi có người chờ quá lâu:** gửi `/baocho 10` cho bot (hoặc 5, 15, 30, 60 phút), hoặc đánh dấu ô trong **Cài đặt** của khung. Bot sẽ nhắn khi có người chờ lâu như vậy, tối đa một tin mỗi 5 phút và không nhắn ban đêm; `/baocho tat` để tắt. Các bước: [INSTALL.vi.md](INSTALL.vi.md), mục "Tin báo khi có người chờ quá lâu".

### 2.6 Dự án và ứng dụng AI

Khi máy chủ đã bật tính năng này, nút **Dự án AI** trên trang chủ, hoặc liên kết **Dự án và ứng dụng AI** ở đầu `/board`, mở `/projects`: số đo của từng dự án nhóm tự làm, nếu dự án đó gửi lên bảng.

1. **Ở đâu:** `/projects`. **Làm gì:** chọn dự án, ngày đầu và ngày cuối (UTC) và **Người dùng thật**, rồi bấm **Xem**. **Kết quả đúng:** số lượt, tiền mỗi lượt và mỗi 1.000 lượt, thời gian trung bình, p95 và chậm nhất, theo model và theo ngày.
2. **Làm gì:** bấm **Mở bản in** (tab mới; bấm Ctrl+P, trên Mac là ⌘P, rồi chọn **Lưu dưới dạng PDF**) hoặc **Tải CSV**.

Mỗi lượt chỉ giữ 30 ngày; với những ngày cũ hơn, bảng ở cuối trang có tổng theo ngày, giữ 13 tháng. Đây là số do dự án tự đo, không phải hoá đơn.

---

## 3. Quản trị

Mọi việc trong phần này làm ở trang **Quản trị** (liên kết **Quản trị** trên cùng bảng nhóm). Chỉ tài khoản có vai quản trị mới mở được.

### 3.1 Các vai

| | Quản trị | Chỉ xem | Treo tường |
|---|---|---|---|
| Trang Quản trị | Có | Không | Không |
| Email, IP nội bộ, bảng nhóm | Có | Có | Không |
| Giữ đăng nhập | 8 giờ | 8 giờ | 7 ngày |

Máy chủ tự kiểm vai; không chỉ dựa vào việc ẩn nút.

### 3.2 Tài khoản

- **Tạo tài khoản:** gõ tên (chữ không dấu, số, `.`, `_`, `-`), chọn vai, nhập lại mã OTP của bạn. Mã QR hiện ra: gửi riêng cho người đó, rồi bấm **Đã quét, ẩn**.
- **Đổi vai:** có hiệu lực ngay, không ai bị đăng xuất.
- **Cấp lại khoá:** nếu nghi bị lộ, kết thúc các phiên của người đó trước, rồi cấp lại khoá và gửi mã QR mới.
- **Xoá tài khoản:** đồng thời bỏ các máy có biểu tượng thanh menu mà tài khoản đó đã ghép.

Tạo, cấp lại, đổi vai và xoá đều hỏi lại mã OTP của bạn, có hiệu lực 5 phút. Không xoá hay hạ vai được người quản trị cuối cùng, và không ai tự xoá mình được.

**Mất hết người quản trị?** Người có quyền sudo trên máy chủ chạy `sudo bash manage-otp.sh --rescue <tên>` trong thư mục `server/`.

### 3.3 Màn hình TV

1. Trên TV, mở địa chỉ bảng nhóm (người quản trị đưa, ví dụ `https://aiworker.example.com`). TV thông minh tự hiện mã 8 số; với máy tính cắm vào TV, bấm **Màn hình treo tường: ghép bằng mã** ở trang đăng nhập.
2. Quét mã QR trên TV bằng điện thoại đang ở mạng của tổ chức, hoặc gõ mã ở mục **Thiết bị và khoá đã ghép** trên trang Quản trị.
3. Kiểm thiết bị và IP, chọn **Thêm màn hình mới** (hoặc thay màn hình cũ để không sinh thêm dòng), đặt tên như "TV phòng họp", bấm **Duyệt**.

**Đúng là:** vài giây sau TV hiện bảng treo tường. Bảng này chỉ hiện tên rút gọn, không có email hay IP.

Trong danh sách có thể **Đổi tên**, **Tải lại** màn hình từ xa, hoặc **Gỡ ghép**. Tối đa 20 màn hình; màn hình không dùng quá 30 ngày tự rời danh sách. Muốn máy cắm TV tự mở bảng khi khởi động: mở `/tv` trên máy đó và tải file ở cuối trang.

Biểu tượng thanh menu và tiện ích trình duyệt ghép bằng mã cũng hiện ở mục **Thiết bị và khoá đã ghép**, trong khối **Máy của quản trị và quản lý**. Tunnel bật và tắt ngay ở dòng của máy dùng app thanh menu (**Bật Tunnel** / **Tắt Tunnel**); gỡ ghép máy đó thì Tunnel của máy cũng tắt theo.

### 3.4 Địa điểm và chi nhánh

Bảng nhóm gom máy theo mạng mà máy gửi số liệu từ đó.

- **Nhóm máy chưa đặt tên:** chọn một nhóm, chọn tỉnh hoặc thành phố, đặt tên (để trống thì lấy tên tỉnh).
- Máy mới ở cùng mạng tự vào đúng chi nhánh.
- **Mạng mới của một văn phòng đã biết tự vào văn phòng đó.** Khi từ hai người trở lên của một văn phòng cùng chuyển sang một IP công cộng mới trong vòng 15 phút (văn phòng có hai đường Internet, hay một đường vừa đổi IP), IP đó vào văn phòng ấy và được đánh dấu **tự vào**. Bấm **Xác nhận** để giữ như gắn tay, hoặc **Gỡ mạng**: IP đã gỡ không bao giờ tự vào lại. IP tự vào mà 30 ngày không ai dùng thì bị quên. Ghép máy thanh menu chỉ tin IP gắn tay. Khi chỉ có một người chuyển, nhóm hiện **Gợi ý: …** và đã chọn sẵn văn phòng đó; bấm **Lưu** để gắn. Cài đặt máy chủ `AUTO_LOCATIONS=0` tắt việc này, còn `AUTO_LOCATION_PEOPLE` đặt cần bao nhiêu người (mặc định 2). Nơi máy chủ xin dấu router (`ROUTER_MARK=1`, `docs/INSTALL.vi.md`, bước 4), router đã học của một văn phòng còn mang IP mới vào kể cả khi không ai cùng chuyển, trong vòng một ngày; IP đó hiện "Các máy sau router của địa điểm này đã gửi từ mạng này" khi trỏ chuột vào.
- **Văn phòng mới tự đặt** (nơi máy chủ có `PLACE_HINT=1` và máy Mac có app định vị AI Worker): khi từ hai người trở lên ở một mạng mới báo cùng một tỉnh, bảng tạo một địa điểm mang tên tỉnh, đánh dấu "tự đặt", và mạng đó vào địa điểm này. Tỉnh của một máy Mac được gợi ý cạnh nhóm chưa đặt tên. Gỡ mạng của nó là gỡ luôn địa điểm.
- **Tin Telegram khi có mạng mới.** Khi một mạng có từ hai người trở lên chưa thuộc địa điểm nào, mỗi chat Telegram đã liên kết với tài khoản quản trị nhận một tin: bao nhiêu người, và văn phòng một người trong đó vừa chuyển sang nếu có; không bao giờ có tên hay IP. Mở trang Quản trị, mục Địa điểm, để gắn tên. Không báo ban đêm; `NEW_PLACE_ALERTS=0` trên máy chủ là tắt.
- Một chi nhánh hiện trên bản đồ của bảng khi đã có máy ở đó gửi số liệu, và còn hiện chừng nào có máy đã gửi trong 30 ngày gần đây. Chi nhánh mới chỉ khai báo, chưa có máy nào, thì có trong trang Quản trị nhưng chưa có trên bản đồ.
- Người chuyển sang văn phòng khác được tính ở đó từ lần kế tiếp máy họ gửi số liệu từ mạng của văn phòng ấy; không ai phải sửa gì.
- Nhân viên ở nhà, dùng 4G hay đi công tác nằm trong mục "Di động / chưa gắn".

### 3.5 Gói Team

Chi phí ngoài plugin (Claude trên điện thoại và web) lấy từ báo cáo của gói Team:

1. Trong phần quản trị gói Claude Team, tải file CSV **Export spend report**.
2. Trên trang Quản trị, ở mục **Gói Team**, bấm **Nạp CSV** và chọn file.
3. Ở mục **Từng người**, tích **Đánh dấu sale** cho đội sale thị trường nếu muốn tính riêng.

Gói cá nhân (Pro, Max) không có trong báo cáo này.

### 3.6 Phiên đang mở và nhật ký

- **Phiên đang mở:** ai đang đăng nhập, từ đâu. Bấm **Kết thúc** một phiên, hoặc **Kết thúc các phiên khác** để đăng xuất mọi người khác.
- **Nhật ký:** đăng nhập, thay đổi và các lần bị từ chối trong tháng đã chọn. Giữ 12 tháng; trang hiện 300 dòng mới nhất. Dòng **Kiểm nhật ký** phía trên cho biết có dòng nào bị sửa hay bị xoá khỏi cơ sở dữ liệu bằng tay không, và hiện dấu vân tay cuối: thỉnh thoảng ghi lại để so về sau. Trang cũng báo nếu chi phí của một ngày cũ hơn một tuần bị sửa bằng tay (**Kiểm sổ chi phí**). Bảng **Các ngày đã niêm phong** bên dưới liệt kê mã của 14 ngày gần nhất không còn được đếm lại; quản trị đã liên kết Telegram nhận mã mới nhất mỗi sáng. Giữ các tin đó, hoặc chép lại mã: về sau mã khác đi nghĩa là nhật ký đã bị viết lại.
- **ai-worker đã chặn:** trên cả team trong 7 ngày qua, bao nhiêu lần khoá hay mật khẩu không được gửi sang ChatGPT hay Gemini, bao nhiêu commit hay lệnh rủi ro được hỏi lại, bao nhiêu trang hay câu trả lời của trợ lý phụ tìm cách lái Claude hoặc chứa bí mật bị cảnh báo. Chỉ số đếm, không bao giờ có nội dung.
- **Khoá cho công cụ AI không dùng 30 ngày** được liệt kê phía trên bảng ở mục **Thiết bị và khoá đã ghép**; bấm **Thu hồi khoá** ở khoá nào không ai cần.
- **Máy nhân viên và khoá riêng** liệt kê mọi máy nhân viên đã có khoá riêng. Khi một máy bị mất, bị lấy, hay người dùng nghỉ việc, bấm **Chặn gửi** ở dòng của máy đó rồi nhập OTP: máy dừng gửi ngay, và khoá trong gói cài cũng không đưa nó quay lại được. **Cho gửi lại** để máy ghi danh lại. Khi một người đăng nhập Claude bằng email khác, bảng từ chối máy đó để không ai ghi đè số liệu của người khác; dòng của máy lúc đó ghi email mới, và **Đổi email** gắn máy với email ấy: 7 ngày gần nhất chuyển sang email mới, các ngày cũ hơn vẫn ghi email cũ. **Mọi mạng** cho máy đó gửi số liệu và nhận bản cập nhật từ ngoài các mạng văn phòng, **Chỉ văn phòng** thì rút lại; xem bảng vẫn cần mạng văn phòng.
- **Việc giao cho nhân viên AI:** một bản ghi cho mỗi việc giao cho ChatGPT, Gemini hay Gemma trong tháng đã chọn (độ dài, kết quả, không bao giờ có chữ); giữ 3 tháng, hiện 50 bản ghi mới nhất.
- **Các lần công cụ AI và chat Telegram đọc bảng:** mỗi lần một khoá cho công cụ AI hay một chat Telegram đọc bảng; giữ 3 tháng, hiện 100 lần mới nhất.
- **Máy chủ Gemma:** địa chỉ mà các máy quá yếu để chạy Gemma sẽ hỏi thay, có nút **Kiểm tra** và **Lưu** (xem phần Gemma trên máy chủ trong INSTALL.vi.md).

### 3.7 File cài biểu tượng thanh menu

Mục **Cài đặt** có hai thẻ. Thẻ **Quản trị và quản lý** có các file cài cho quản lý (xem 2.3): app thanh menu và tiện ích Chrome/Edge. Máy chủ tự điền địa chỉ của mình vào từng file, nên quản lý chỉ việc cài và ghép. Thẻ **Máy nhân viên** có plugin đã thiết lập sẵn cho bảng này, mỗi hệ điều hành một file: `AI-Worker-Plugin.dmg` (Mac), `AI-Worker-Plugin.msi` (Windows), `AI-Worker-Plugin.deb` (Ubuntu); nút nào chỉ hiện khi máy chủ có file đó.

### 3.8 Dự án và ứng dụng AI

Khi máy chủ có `AI_PROJECTS=1` (xem INSTALL), mục **Dự án và ứng dụng AI** tạo khoá cho từng dự án: gõ tên, bấm **Tạo khoá**, nhập OTP. Hai dòng hiện ra một lần đó đặt vào biến môi trường trên máy chủ của chính dự án, không bao giờ vào trang web hay app điện thoại. Các khoá được liệt kê, đổi tên và thu hồi (**Thu hồi khoá**) ở mục **Thiết bị và khoá đã ghép**, khối **Dự án và ứng dụng AI**; thu hồi vẫn giữ số dự án đã gửi, và trang Dự án AI ghi "(khoá đã thu hồi)" cạnh tên dự án. Muốn xoá hẳn số của một lần chạy thử, sau khi thu hồi khoá, bấm **Xoá số liệu** cạnh tên dự án trong cùng mục này. **Giá riêng** nhận file giá theo dạng `skills/ai-cost-report/my-prices.example.json`, cho hãng mà bảng giá chưa có, giá đã thương lượng, hay model chạy trên máy của nhóm.

---

## Câu hỏi thường gặp

- **Quản lý có đọc được nhân viên đã gõ gì cho Claude không?** Không. Nội dung chat không bao giờ được gửi; bảng nhóm chỉ có số liệu.
- **Có người dùng Claude cả ngày mà bảng báo đang rảnh. Vì sao?** Nhiều khả năng họ dùng claude.ai trên trình duyệt hoặc thẻ Chat của app. Chỉ Claude Code (thẻ Code, terminal, trình soạn mã) trên máy đã cài plugin mới được đếm.
- **Ra ngoài văn phòng có dùng được không?** Plugin dùng được ở mọi nơi. Xem bảng nhóm thì cần mạng của tổ chức. Gửi số liệu và cập nhật cũng vậy, trừ khi quản trị đã đặt máy bạn là **Mọi mạng**.
- **Có bắt buộc cài Gemini, ChatGPT hay Gemma không?** Không. Mọi thứ chạy được chỉ với Claude.
- **Chi phí có phải tiền thật không?** Đó là giá theo bảng giá API. Với gói thuê bao, chỉ để so sánh.
- **Báo lỗi ở đâu?** Chụp màn hình gửi người quản trị. Với dự án mã nguồn mở, mở issue trên GitHub; lỗi bảo mật thì theo [SECURITY.vi.md](../SECURITY.vi.md).
