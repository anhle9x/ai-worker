// The lines install-steps.sh prints, read into the state of the Installation and Done screens. Foundation only, no window:
// tests/setup-window builds it with a small driver and runs the shared @@ cases through it. The rules are in docs/SETUP-WINDOW.md,
// the same as Read-StepLine in packaging/install-window.ps1 and Model.take in packaging/linux-installer/setup-window.py.
// Các dòng install-steps.sh in ra, đọc thành trạng thái của màn Cài đặt và Xong. Chỉ dùng Foundation, không có cửa sổ:
// tests/setup-window dựng nó cùng một chương trình nhỏ và chạy các ca @@ dùng chung qua nó. Quy tắc ghi trong docs/SETUP-WINDOW.vi.md,
// giống Read-StepLine trong packaging/install-window.ps1 và Model.take trong packaging/linux-installer/setup-window.py.
import Foundation

enum StepState: String { case waiting, running, done, failed }
enum Outcome: String { case ok, manual, failed }

struct Step: Identifiable {
  let id: String
  var state: StepState
}

/// What the install has said so far.
/// Những gì phần cài đã báo tới giờ.
struct StepRun {
  var steps: [Step] = []
  var log = ""
  var notes: [String] = []
  var manual: [String] = []
  var outcome: Outcome?
  var codexCommand = ""
  var geminiCommand = ""
  var officePage = ""
  var locatePath = ""
  var skills = 0
  var boardNames = ""
  /// Google Chrome is not on the computer (the @@chrome line of install-deps.sh)
  /// Máy chưa có Google Chrome (dòng @@chrome của install-deps.sh)
  var chromeMissing = false

  /// One line: an @@ line changes the screen, anything else goes to the log.
  /// Một dòng: dòng @@ đổi màn hình, các dòng khác vào nhật ký.
  mutating func take(_ raw: String) {
    var line = raw.replacingOccurrences(of: "\u{0}", with: "").replacingOccurrences(of: "\u{FEFF}", with: "")
    while line.hasSuffix("\r") { line.removeLast() }
    guard line.hasPrefix("@@") else { log += line + "\n"; return }
    let rest = line.dropFirst(2)
    let key = rest.firstIndex(of: " ").map { String(rest[..<$0]) } ?? String(rest)
    let value = rest.firstIndex(of: " ").map { String(rest[rest.index(after: $0)...]) }?.trimmingCharacters(in: .whitespaces) ?? ""
    switch key {
    case "steps": steps = value.split(whereSeparator: { $0 == " " || $0 == "\t" }).map { Step(id: String($0), state: .waiting) }
    case "step":
      for i in steps.indices where steps[i].state == .running { steps[i].state = .done }
      if let i = steps.firstIndex(where: { $0.id == value }) {
        steps[i].state = .running
      } else {
        // a step the list did not announce: it goes before the steps still waiting, so the order stays the real one
        // bước danh sách chưa báo trước: đặt trước các bước còn chờ, để thứ tự đúng như khi chạy
        steps.insert(Step(id: value, state: .running), at: steps.firstIndex(where: { $0.state == .waiting }) ?? steps.count)
      }
    case "manual": if !value.isEmpty { manual.append(value) }
    case "note": if !value.isEmpty { notes.append(value) }
    case "codex-login": codexCommand = value
    case "gemini-login": geminiCommand = value
    case "page": officePage = value
    case "locate": locatePath = value
    case "skills": skills = value.allSatisfy({ $0.isASCII && $0.isNumber }) ? Int(value) ?? 0 : 0
    case "board": boardNames = value
    case "chrome": chromeMissing = true
    case "done": close(value)
    default: log += line + "\n"
    }
  }

  /// The install has ended: the first ending counts. The step running is done (failed when it failed); the steps that never ran
  /// leave the list, unless it failed.
  /// Phần cài đã xong: lần kết thúc đầu tiên mới tính. Bước đang chạy là xong (lỗi nếu cài lỗi); các bước không chạy tới bị bỏ
  /// khỏi danh sách, trừ khi cài lỗi.
  mutating func close(_ how: String) {
    guard outcome == nil else { return }
    let end: Outcome = how == "ok" ? .ok : how == "manual" ? .manual : .failed
    outcome = end
    for i in steps.indices where steps[i].state == .running { steps[i].state = end == .failed ? .failed : .done }
    if end != .failed { steps.removeAll { $0.state == .waiting } }
  }

  /// install-steps.sh has stopped. Without an @@done line the install did not succeed, whatever its exit code.
  /// install-steps.sh đã dừng. Không có dòng @@done thì việc cài chưa thành, dù mã thoát là gì.
  mutating func end(status: Int32) {
    for i in steps.indices where steps[i].state == .running { steps[i].state = status == 0 ? .done : .waiting }
    if outcome == nil { outcome = .failed }
  }
}
