[English](employee-notice.md) | Tiếng Việt

# Mẫu thông báo cho nhân viên

Điền các phần trong [ngoặc vuông], nhờ bộ phận pháp lý hoặc nhân sự xem lại, rồi gửi cho nhân viên **trước khi** cài AI Worker lên máy của họ. Đây là mẫu tham khảo, không phải tư vấn pháp lý.

---

**Tiêu đề: Bảng nhóm theo dõi sử dụng AI trên máy làm việc**

Từ ngày [ngày], [tổ chức] sẽ cài plugin AI Worker cho Claude Code trên [máy hoặc nhóm nào].

**Mục đích:** để [biết công cụ AI được dùng thế nào và tốn bao nhiêu, lên kế hoạch hạn mức, ...].

**Thông tin được gửi về máy chủ của nhóm:**
- Tên của bạn, email tài khoản Claude, mã máy, địa chỉ IP nội bộ và IP công cộng của máy; máy chủ nhớ các IP nội bộ mỗi máy đã dùng trong 30 ngày
- Email bạn gõ lúc cài plugin, nếu có gõ
- Dấu máy: mã cố định của máy tính đã băm một chiều, không đọc ngược ra mã gốc được. Dấu này chỉ để bảng nhận ra cùng một máy khi cài lại plugin, không hiện trên bảng
- [Chỉ khi tổ chức bật tỉnh] Tỉnh mà máy Mac của bạn đang ở: một app tên AI Worker đọc vị trí macOS cho (macOS hỏi bạn trước, và bạn có thể từ chối) rồi chỉ gửi tên tỉnh, không bao giờ gửi toạ độ. Thông tin này để bảng đặt văn phòng mới lên bản đồ. Đây là dữ liệu cá nhân về nơi bạn đang ở; tổ chức chỉ dùng nó để xác định văn phòng
- [Chỉ khi tổ chức bật dấu router] Dấu router: 6 ký tự lấy từ bản băm một chiều của địa chỉ router mà máy bạn đang kết nối. Rất nhiều router chung một dấu, nên không biết được là router nào hay ở đâu. Dấu này chỉ để bảng nhận ra IP mới của văn phòng bạn, không hiện trên bảng
- Số phiên đang mở, Claude đang làm việc hay đang chờ bạn, và vì sao chờ: xin quyền, câu hỏi, hay cần đăng nhập lại (không bao giờ có nội dung nó hỏi)
- [Chỉ khi có cài bộ nối cho Codex, Cursor và Gemini CLI] Với từng công cụ đó: số phiên đang mở, đang làm hay đang chờ bạn
- Số token đã dùng, chi phí ước tính, số việc giao cho từng trợ lý, phần hạn mức đã dùng
- Mỗi giờ plugin đã chặn bao nhiêu lần khoá hay mật khẩu sắp gửi ra ngoài, hỏi lại bao nhiêu lần trước một commit hay một lệnh rủi ro, cảnh báo bao nhiêu trang web hay bao nhiêu câu trả lời của trợ lý: chỉ số đếm, không bao giờ có nội dung
- Mỗi việc giao cho ChatGPT, Gemini hay Gemma một biên bản: trợ lý nào, yêu cầu và câu trả lời dài bao nhiêu, có bị chặn vì mật khẩu không, bước kiểm câu trả lời thấy gì, và một dấu vân tay của yêu cầu không đọc ngược ra được. Quản trị xem được các biên bản này; không bao giờ có yêu cầu hay câu trả lời
- Mô hình AI và trợ lý đang dùng, Claude đang chạy những loại trợ lý phụ nào và bao nhiêu, phiên bản plugin

**Không bao giờ được gửi:** nội dung trò chuyện, câu lệnh bạn gõ, tên file hay nội dung file.

**[Chỉ khi tổ chức bật "Chia sẻ màn hình"] Cho admin xem màn hình của bạn:** việc này không nằm trong những gì được gửi ở trên, và không có gì xảy ra nếu bạn không tự bắt đầu, ví dụ khi admin nhờ bạn qua điện thoại. Bạn gõ `/ai-worker:share-screen` trong Claude (hoặc mở đường dẫn admin gửi cho bạn), đọc mã 4 số trên trang cho admin, và trang sẽ nói đó là ai. Chỉ khi bạn bấm **Cho xem** thì trình duyệt mới hỏi cho xem gì: cả màn hình, một cửa sổ hay một tab, và bạn tự chọn. Hãy đóng trước những gì bạn không muốn họ thấy. Chỉ xem thôi: admin không điều khiển được máy, không nghe được bạn và không lấy được file, và AI Worker không ghi hay lưu hình nào, trên máy chủ lẫn máy của admin; nó không ngăn được người xem tự chụp màn hình của chính họ, nên việc đó do quy định của tổ chức cấm. Bạn dừng lúc nào cũng được, bằng cách đóng trang hoặc bấm dừng trong trình duyệt, và nó tự kết thúc sau 30 phút. Thứ được ghi lại là sự việc, không phải hình: ai xem màn hình của ai, lúc nào, từ những địa chỉ nào và trong bao nhiêu giây, giữ trong nhật ký kiểm toán 12 tháng, và các chat Telegram của admin được báo là việc đó đang diễn ra. [Nếu tổ chức cho dùng khi ở ngoài văn phòng: nó cũng chạy từ nhà hay mạng di động, qua một trạm chuyển tiếp do tổ chức chạy, chỉ chuyển các gói đã mã hoá và không thấy được màn hình.]

**[Chỉ khi tổ chức dựng AI Worker Viewer] Admin điều khiển máy của bạn:** admin có thể xem và điều khiển máy của bạn để sửa lỗi, sau khi bạn bấm **Chấp nhận** trên hộp hiện ra. [Chỉ khi admin cho phép] Bạn cũng có thể cho admin vào không cần hỏi, trong thời gian bạn tự chọn ở biểu tượng AI Worker (1, 4 hay 8 giờ hoặc đến hết hôm nay, không bao giờ lâu hơn mức admin cho), ví dụ khi bạn rời bàn và admin nhắn nhờ bạn. Trong lúc bật, admin vào được với mọi thứ Viewer cho phép: xem và điều khiển màn hình, chuyển file và chạy lệnh. Hết giờ thì không ai vào mới được, nhưng admin đang ở trong máy được ở lại tới khi tự ra. Bấm Tắt ở biểu tượng thì phiên bị cắt ngay. Biểu tượng báo trước 10 phút khi sắp hết giờ và hiện khi có admin đang ở trong máy. Mỗi lần đều ghi vào nhật ký kiểm toán (ai, máy nào, lúc nào, bao lâu; không bao giờ ghi nội dung màn hình), và mọi chat Telegram của admin được báo.

**[Chỉ khi tổ chức bật khung bên trong Telegram] Máy của chính bạn trên điện thoại:** không có gì xảy ra nếu bạn không tự bắt đầu. Bạn gõ `/ai-worker:phone` trong Claude rồi gõ mã nó hiện vào khung AI Worker trong Telegram của chính bạn. Từ đó khung chỉ hiện các máy của chính bạn và việc Claude ở đó có đang chờ bạn không, và bot nhắn cho bạn khi nó đã chờ từ một phút trở lên. Tin nhắn không nêu tên ai, không có lệnh, file hay dự án; tin đi qua máy chủ của Telegram, một công ty bên ngoài [tổ chức]. Bạn bỏ ghép được trong phần Cài đặt của khung. [Chỉ khi cũng bật duyệt từ điện thoại] Trước khi rời bàn, bạn có thể gõ `/ai-worker:phone away`: trong tối đa 4 giờ, yêu cầu của Claude để sửa hay đọc file, mở trang web hoặc dùng công cụ đã kết nối sẽ chờ bạn trả lời trong khung tối đa 2 phút. Lần đầu, khung hỏi mã rời máy mà máy của bạn đã hiện; sau đó điện thoại của bạn không cần mã trong 30 ngày, cho tới khi bạn bỏ ghép hoặc ghép lại. Máy chủ chỉ giữ việc chat của bạn đã gõ đúng mã, và lúc nào. Chỉ loại yêu cầu rời khỏi máy của bạn, và với file thì thêm việc nó nằm trong hay ngoài thư mục Claude đang làm, không bao giờ có tên file. Lệnh shell, file có vẻ chứa mật khẩu hay khoá, và mọi thứ gửi đi hay thay đổi thứ gì bên ngoài luôn chờ bạn ở máy. Mỗi câu trả lời là "cho phép một lần" hoặc "từ chối", và được ghi vào nhật ký kiểm toán kèm loại, trong hay ngoài, và thời gian, không ghi Claude đang làm gì. Không quản trị nào trả lời thay bạn được. [Chỉ khi cũng bật lệnh shell trên điện thoại, `PHONE_APPROVE_SHELL=1`; khi đó sửa "Lệnh shell, file" ở trên thành "File"] Nếu bạn gõ `/ai-worker:phone shell on` rồi gõ mã của nó trên điện thoại, bạn cho phép được cả lệnh shell của Claude ở đó, gồm lệnh xoá trong dự án. Lệnh rời máy của bạn ở dạng đã mã hoá: chỉ điện thoại của bạn đọc được, không phải máy chủ, quản trị hay Telegram, và nhật ký kiểm toán chỉ ghi rằng có một lệnh shell được hỏi và bạn trả lời gì. Lệnh nguy hiểm nhất vẫn chờ ở máy. `/ai-worker:phone shell off` để tắt.

**Ai xem được:** [tên hoặc vai trò quản trị] xem được toàn bộ. [Vai trò được xem] xem được [những gì]. Màn hình treo tường không hiện email và địa chỉ IP. Tổng theo tuần và theo tháng chỉ hiện cho [quản trị và người xem]. [Chỉ khi bật hỏi bảng qua Telegram] Quản lý có chat Telegram được quản trị duyệt đọc được [số gộp của cả đội và từng văn phòng / tên từng người như màn hình treo tường hiện, trạng thái, số phút chờ, chi phí và hạn mức] trong chat đó; các câu trả lời này đi qua máy chủ của Telegram, một công ty bên ngoài [tổ chức]. [Chỉ khi bật khung bên trong Telegram] Những quản lý đó còn mở được khung nhỏ của bảng ngay trong Telegram, khi ở mạng của tổ chức; số liệu đó đi từ máy chủ của nhóm tới điện thoại hay máy tính của họ, không qua Telegram. [Chỉ khi bật tin báo của bot] Quản lý có chat đã bật tin báo còn nhận tin nhắn khi có người chờ Claude quá vài phút, có nêu tên [nếu chat đọc từng người]; các tin này cũng đi qua Telegram.

**Lưu trong bao lâu:** máy chủ giữ số liệu mới nhất của từng máy, kèm token và chi phí theo giờ của 8 ngày gần nhất, cho tới 30 ngày sau lần gửi cuối của máy đó. Từ đó máy chủ cộng thành một con số tổng cho mỗi người mỗi ngày (chi phí, token, số việc giao cho từng trợ lý, và văn phòng của bạn hôm đó, kèm tên và email tài khoản của bạn) và giữ các tổng theo ngày này tối đa 13 tháng, để so được mức dùng theo tuần, theo tháng và với cùng tháng năm trước. Nhật ký đăng nhập và thao tác quản trị được giữ 12 tháng. Các bản sao lưu do tổ chức tự làm thì theo [thời gian giữ bản sao lưu]. [Những gì tổ chức bạn giữ lâu hơn hoặc ngắn hơn.]

**Lưu ở đâu:** [máy chủ, địa điểm]. Dữ liệu [không] được chia sẻ cho [bên ngoài tổ chức].

**Dùng để làm gì:** [ví dụ: chỉ để lên kế hoạch và tính chi phí, không dùng để đánh giá nhân viên]. Nếu có thay đổi, bạn sẽ được báo trước.

**Thắc mắc, hoặc muốn xem và sửa dữ liệu của mình:** liên hệ [tên, email].

---
