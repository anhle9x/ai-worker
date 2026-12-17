Tiếng Việt | [English](README.md)

# Tài liệu

Toàn bộ tài liệu AI Worker, xếp theo mục đích. Mỗi tài liệu có một file tiếng Anh và một file tiếng Việt (`.vi.md`).

| Phần | Tài liệu | Dành cho |
|---|---|---|
| **I. Đặc tả yêu cầu** | [ARCHITECTURE.vi.md](ARCHITECTURE.vi.md), mục 1: mục tiêu, phạm vi, người dùng, chức năng bắt buộc, giới hạn, dữ liệu lưu | Mọi người |
| | [menu-bar-spec.vi.md](menu-bar-spec.vi.md): biểu tượng thanh menu | Lập trình viên |
| | [chrome-extension-spec.vi.md](chrome-extension-spec.vi.md): tiện ích trình duyệt | Lập trình viên |
| **II. Thiết kế hệ thống** | [ARCHITECTURE.vi.md](ARCHITECTURE.vi.md), mục 2 tới 6: các thành phần, luồng xử lý chính, lựa chọn thiết kế, giới hạn đã biết | Lập trình viên, quản trị |
| | [DATA-MODEL.vi.md](DATA-MODEL.vi.md): thiết kế dữ liệu, lưu gì, ở đâu, bao lâu | Lập trình viên, quản trị |
| | [PERMISSIONS.vi.md](PERMISSIONS.vi.md): mô hình phân quyền, ai xem và làm được gì | Lập trình viên, quản trị |
| **III. Cài đặt** | [INSTALL.vi.md](INSTALL.vi.md): cần chuẩn bị gì, triển khai lần đầu, đóng gói, cập nhật, tuỳ chỉnh | Quản trị |
| | [server/README.vi.md](../server/README.vi.md): cài máy chủ bảng nhóm | Quản trị |
| | [TUNNEL-UPDATES.vi.md](TUNNEL-UPDATES.vi.md): Tunnel trên máy nhân viên tự cập nhật ra sao, thử trước, khoá dự phòng | Quản trị |
| | [COMPONENTS.vi.md](COMPONENTS.vi.md): thành phần, yêu cầu, phiên bản | Quản trị, lập trình viên |
| | [THIRD-PARTY.md](../THIRD-PARTY.md): code bên ngoài và giấy phép (tiếng Anh) | Quản trị, pháp chế |
| **IV. Hướng dẫn sử dụng** | [USER-GUIDE.vi.md](USER-GUIDE.vi.md): nhân viên, quản lý, quản trị | Mọi người |
| | [SKILLS.vi.md](SKILLS.vi.md): skill và quy tắc trên mọi máy | Nhân viên, quản trị |
| | [AI-PROJECTS.vi.md](AI-PROJECTS.vi.md): đo chi phí và tốc độ của dự án hay ứng dụng AI do nhóm tự làm | Người làm các dự án đó |
| | [employee-notice.vi.md](employee-notice.vi.md): thông báo cho nhân viên về dữ liệu được thu | Nhân sự, quản lý |
| | [chat-preferences.vi.md](chat-preferences.vi.md): gợi ý thiết lập chat Claude | Nhân viên |
| **V. Kiểm thử** | [TEST-PLAN.vi.md](TEST-PLAN.vi.md): test tự động, kiểm tay, danh sách kiểm trước khi phát hành | Lập trình viên, quản trị |
| | [BENCHMARK.vi.md](BENCHMARK.vi.md): một máy chủ gánh được bao nhiêu máy, có số đo, và vượt mức đó thì làm gì | Quản trị, lập trình viên |
| | [RECEIVER.vi.md](RECEIVER.vi.md): bộ nhận tuỳ chọn bằng Go cho tổ chức lớn, cách nó trao lần gửi cho máy chủ, cách dựng lên | Quản trị, lập trình viên |
| **VI. Vận hành khai thác** | [OPERATIONS.vi.md](OPERATIONS.vi.md): kiểm tra hằng ngày, sự cố, sao lưu, nâng cấp và quay về bản cũ, chính sách nhật ký, hồ sơ triển khai | Quản trị |
| | [SECURITY.vi.md](../SECURITY.vi.md): những gì được bảo vệ, báo lỗi bảo mật | Mọi người |
| **Dự án** | [CHANGELOG.md](../CHANGELOG.md), [CONTRIBUTING.vi.md](../CONTRIBUTING.vi.md), [CODE_OF_CONDUCT.vi.md](../CODE_OF_CONDUCT.vi.md), [SUPPORT.vi.md](../SUPPORT.vi.md) | Người đóng góp |

Hồ sơ của từng lần cài (máy chủ, tên miền, dải IP, ai giữ khoá) là tài liệu nội bộ, không để trong repo này. Biểu mẫu nằm ở [OPERATIONS.vi.md](OPERATIONS.vi.md), mục 7.
