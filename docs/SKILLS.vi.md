Tiếng Việt | [English](SKILLS.md)

# Skill và quy tắc

**Mọi skill đều đi kèm plugin.** Những skill cho việc hằng ngày: `meeting-notes`, `lesson-generator`, `handoff`, `make-skill`, `wtf`, `write-paper`, `write-patent`. Các skill còn lại dành cho người viết code hoặc vận hành hệ thống: kiểm thử, viết mã, bảo mật, giao diện, `write-spec` để viết đặc tả, `draw-flow` để vẽ sơ đồ Mermaid, `commit-trail` để viết lời commit ghi rõ điều đã chứng minh và đã đo, `prove-it` để chạy một phép kiểm thật trước khi báo xong việc, `ce-noslop` để viết tiếng Anh hay tiếng Việt dễ đọc, không có giọng văn AI, `keep-lesson` để giữ bài học của một vấn đề vừa giải cho lần sửa sau khỏi học lại, `session-retro` để tìm chỗ trong repo cứ làm Claude vấp, `ai-cost-report` để đo chi phí và tốc độ của dự án hay ứng dụng AI do nhóm tự làm. Plugin cũng mang theo trợ lý `planner`, quy tắc cho việc kỹ thuật, và quy tắc hướng dẫn, bảo mật (chỉ bật ở gói cho nhóm). Gõ `/ai-worker:help` trong một phiên để xem danh sách trên máy bạn.

**Công cụ mà một số skill đó cần đi kèm bộ cài, cho người viết code.** Bước cuối của bộ cài cho nhân viên cài Node.js và thêm MCP Playwright, MCP Chrome DevTools vào AI Lead bạn chọn (Claude Code, Codex hoặc Cursor), không hỏi gì. Nhóm có thể tắt bằng `"devTools": false` trong `packaging/company.json`. Windows dùng `winget` để cài thêm Python, Chrome, ffmpeg khi thiếu; Mac cần Homebrew ghi được mới tự cài được mấy thứ đó, không thì bộ cài báo còn thiếu gì ở cuối. `stageshow` và `video-shotcraft` không còn được đề nghị: chỉ cài khi đặt `AI_WORKER_WITH_STAGESHOW=y` hoặc `AI_WORKER_WITH_VIDEO=y` trước khi chạy `setup/install-deps.sh` (Windows: `install-deps.ps1`) trong gói. Không có công cụ thì skill vẫn có; riêng `qa-test`, `qa-site` và `browser-testing-with-devtools` không điều khiển được trình duyệt. Muốn test app điện thoại, `qa-test` còn cần một MCP di động mà bước này không cài: khi không thấy, skill đưa đúng một dòng lệnh để chạy.

`video-shotcraft` dùng Remotion có giấy phép riêng và một số âm thanh chưa rõ nguồn: kiểm tra trước khi làm video cho tổ chức.

Nguồn và giấy phép skill: `skills/SOURCES.md`. Skill do người khác viết được giữ nguyên như tác giả viết.

## Toàn bộ skill

| Skill | Cho ai | Làm gì | Tác giả | Giấy phép |
|---|---|---|---|---|
| `meeting-notes` | Mọi người | Biến ghi chép họp thành biên bản: quyết định, việc cần làm có người phụ trách và hạn | Muse (alapha888/agent-skills-en) | MIT |
| `lesson-generator` | Mọi người | Tạo khoá học ngắn nhiều bài, có thẻ ghi nhớ và câu hỏi | Elvis Saravia, DAIR.AI | MIT |
| `handoff` | Mọi người | Viết ghi chú bàn giao để phiên sau làm tiếp | Dự án này | MIT |
| `make-skill` | Mọi người | Biến một tài liệu hay quy trình của phòng thành skill mới: từ chối nguồn có bí mật, tự kiểm bản nháp, giữ bản nháp, chỉ bật sau khi được đồng ý | Dự án này | MIT |
| `wtf` | Mọi người | Giải thích lại câu trả lời vừa rồi, một file, một link hay một đoạn văn bằng lời dễ hiểu; tự chạy khi bạn nói không hiểu, hoặc gõ tên nó | Every (EveryInc/compound-engineering-plugin) | MIT |
| `write-paper` | Mọi người | Viết bài báo tạp chí hoặc bài hội nghị từ ghi chú và kết quả của chính bạn: dàn ý trước, tài liệu tham khảo nào cũng đã tra ra ở kho thư mục, con số nào cũng dò được về hồ sơ kết quả, và vòng phản biện chỉ giữ bản sửa khi nó không tệ hơn, có thêm ChatGPT và Gemini làm ý kiến thứ hai khi máy có cài và bạn đồng ý | Dự án này, theo google-research/paper-orchestra | MIT |
| `write-patent` | Mọi người | Soạn nháp đơn sáng chế hoặc giải pháp hữu ích cho bạn và người đại diện sở hữu công nghiệp: bản bộc lộ sáng chế, tình trạng kỹ thuật đã mở ra xem từng tài liệu, bảng đối chiếu điểm mới, yêu cầu bảo hộ và bản mô tả, cùng một vòng thẩm định thử; không phải tư vấn pháp lý | Dự án này, theo google-research/paper-orchestra | MIT |
| `qa-test` | Viết code, vận hành | Thử một luồng của trang web, hoặc của app iOS, Android trên simulator hay điện thoại, và viết báo cáo lỗi | Dự án này | MIT |
| `qa-site` | Viết code, vận hành | Thử cả dự án web, từng luồng một, gộp thành một báo cáo | Dự án này | MIT |
| `write-spec` | Viết code, vận hành | Viết đặc tả: mục tiêu, phạm vi, vai, yêu cầu có mã | Dự án này | MIT |
| `commit-trail` | Viết code, vận hành | Viết hoặc kiểm lời commit: loại thay đổi, nguyên nhân đã chứng minh của lỗi, lệnh đã chạy và kết quả của nó | Dự án này, theo commit-trail của NextCore | MIT |
| `prove-it` | Viết code, vận hành | Trước khi Claude báo việc đã xong, đã sửa hay đã qua, chạy phép kiểm thật nhỏ nhất có thể chứng minh điều đó sai, đưa ra kết quả, và nói rõ chỗ chưa kiểm | Dead Internet Studios (100x-engineer-skill) | MIT |
| `keep-lesson` | Viết code, vận hành | Giữ bài học của một vấn đề đã giải và đã kiểm ở dạng rẻ nhất ngăn được lặp lại (một test, một dòng trong quy chuẩn viết code, hoặc một ghi chú ngắn trong `docs/lessons/`), và đọc lại các ghi chú đó trước lần sửa sau ở cùng khu vực | Dự án này, theo ce-compound của Every | MIT |
| `session-retro` | Viết code, vận hành | Nhìn lại các phiên Claude Code trong một repo (mặc định là phiên hiện tại) để tìm chỗ trong repo cứ làm Claude tốn công hay làm sai, đề xuất tối đa năm sửa đổi có bằng chứng, và không đổi gì cho tới khi bạn đồng ý; tự chạy khi bạn nhờ nhìn lại, hoặc gõ tên nó | Dự án này, theo ce-retro của Every | MIT |
| `ce-noslop` | Viết code, vận hành | Viết lại, kiểm hoặc soạn văn bản tiếng Anh hay tiếng Việt cho dễ đọc, bỏ giọng văn AI, giữ đủ mọi dữ kiện; tiếng Việt có danh sách dấu hiệu riêng, ngôn ngữ khác chỉ áp các phép thử chung | Every (EveryInc/compound-engineering-plugin); danh sách tiếng Việt do dự án này viết | MIT |
| `draw-flow` | Viết code, vận hành | Vẽ cách hệ thống thật sự chạy bằng sơ đồ Mermaid đã kiểm | Dự án này | MIT |
| `ai-cost-report` | Viết code, vận hành | Gắn bộ đo nhỏ vào dự án hay ứng dụng AI do nhóm tự làm, với bất kỳ hãng LLM nào (một file cho Python, JavaScript, TypeScript, C#, Go, Java (và Kotlin), Rust hay C/C++, định dạng dòng cho ngôn ngữ khác), rồi biến số đo thành báo cáo chi phí và tốc độ, HTML và CSV | Dự án này | MIT |
| `browser-testing-with-devtools` | Viết code, vận hành | Thử trang qua Chrome DevTools: DOM, console, mạng | Addy Osmani | MIT |
| `interview-me` | Viết code, vận hành | Hỏi từng câu một tới khi rõ nhu cầu thật | Addy Osmani | MIT |
| `ui-ux-pro-max` | Viết code, vận hành | Hướng dẫn giao diện và trải nghiệm, có kho kiểu và bảng màu | Next Level Builder | MIT |
| `tdd` | Viết code, vận hành | Phát triển theo test, đỏ - xanh - chỉnh | Matt Pocock | MIT |
| `diagnosing-bugs` | Viết code, vận hành | Vòng tìm nguyên nhân cho lỗi khó và chạy chậm | Matt Pocock | MIT |
| `codebase-design` | Viết code, vận hành | Bộ từ chung để thiết kế mô-đun sâu | Matt Pocock | MIT |
| `domain-modeling` | Viết code, vận hành | Dựng bảng thuật ngữ và ghi chép quyết định của dự án | Matt Pocock | MIT |
| `improve-codebase-architecture` | Viết code, vận hành | Tìm chỗ mã có thể làm sâu hơn và báo cáo | Matt Pocock | MIT |
| `grilling` | Viết code, vận hành | Hỏi vặn kế hoạch hay ý tưởng bằng câu hỏi khó | Matt Pocock | MIT |
| `security-audit` | Viết code, vận hành | Rà soát bảo mật mã, API và dịch vụ | Cloudflare, Inc. | MIT |

`stageshow` và `video-shotcraft` không nằm trong repo này; chỉ tải về khi được yêu cầu bằng biến môi trường (xem trên).
