// "Install AI Worker": the Mac installer with a window, in place of INSTALL-Mac.command in a Terminal.
// "Install AI Worker": bộ cài có cửa sổ cho Mac, thay cho INSTALL-Mac.command trong Terminal.
// It asks the questions here (the AI Lead, the account and display name, the helper assistants), then runs setup/install-steps.sh
// inside the app, the same steps INSTALL-Mac.command runs. The plugin sits in the app, because macOS runs a downloaded app from a random folder.
// App hỏi ở đây (AI Lead, tài khoản và tên hiển thị, trợ lý AI phụ), rồi chạy setup/install-steps.sh trong app,
// đúng các bước INSTALL-Mac.command chạy. Plugin nằm trong app, vì macOS chạy app tải về từ một thư mục ngẫu nhiên.
// Build: build.sh next to this file (swiftc from Apple's Command Line Tools, no Xcode needed).
// Đóng gói: build.sh cạnh file này (swiftc trong Command Line Tools của Apple, không cần Xcode).
import AppKit
import Combine
import SwiftUI

// MARK: language
// MARK: ngôn ngữ

let bundle = Bundle.main
let setupDir = bundle.resourceURL!.appendingPathComponent("setup")
/// AI_WORKER_LANG wins (en or vi), else the Mac's own language, else English: the same rule as INSTALL-Mac.command.
/// The English / Tiếng Việt switch on the first screen changes it; the install writes it into user.json, so the plugin speaks it too.
/// AI_WORKER_LANG thắng (en hoặc vi), không có thì theo ngôn ngữ của máy Mac, không nữa thì tiếng Anh: cùng quy tắc với INSTALL-Mac.command.
/// Công tắc English / Tiếng Việt ở màn đầu đổi được nó; việc cài ghi nó vào user.json, nên plugin cũng nói ngôn ngữ đó.
var language: String = {
  let env = ProcessInfo.processInfo.environment["AI_WORKER_LANG"] ?? ""
  let pick = env.isEmpty ? (Locale.preferredLanguages.first ?? "") : env
  return pick.hasPrefix("vi") ? "vi" : "en"
}()
let vietnamese: [String: String] = {
  guard let url = bundle.url(forResource: "vi", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [:] }
  return (try? JSONSerialization.jsonObject(with: data)) as? [String: String] ?? [:]
}()
func tx(_ text: String, _ params: [String: String] = [:]) -> String {
  var out = language == "vi" ? vietnamese[text] ?? text : text
  for (k, v) in params { out = out.replacingOccurrences(of: "{\(k)}", with: v) }
  return out
}
let version = bundle.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

// MARK: running the steps
// MARK: chạy các bước

/// Runs setup/install-steps.sh with one command; every line of output (both streams) comes back on the main thread.
/// Chạy setup/install-steps.sh với một lệnh; mỗi dòng in ra (cả hai luồng) được trả về trên luồng chính.
@discardableResult
func runSteps(_ command: String, env extra: [String: String] = [:], line: @escaping (String) -> Void, done: @escaping (Int32) -> Void) -> Process {
  let p = Process()
  p.executableURL = URL(fileURLWithPath: "/bin/bash")
  p.arguments = [setupDir.appendingPathComponent("install-steps.sh").path, command]
  p.currentDirectoryURL = setupDir
  var env = ProcessInfo.processInfo.environment
  env["AI_WORKER_LANG"] = language
  for (k, v) in extra { env[k] = v }
  p.environment = env
  let pipe = Pipe()
  p.standardOutput = pipe
  p.standardError = pipe
  p.standardInput = FileHandle.nullDevice
  var pending = Data()
  pipe.fileHandleForReading.readabilityHandler = { h in
    let chunk = h.availableData
    if chunk.isEmpty { return }
    pending.append(chunk)
    while let nl = pending.firstIndex(of: 0x0A) {
      let text = String(decoding: pending[pending.startIndex..<nl], as: UTF8.self)
      pending.removeSubrange(pending.startIndex...nl)
      DispatchQueue.main.async { line(text) }
    }
  }
  p.terminationHandler = { proc in
    pipe.fileHandleForReading.readabilityHandler = nil
    let rest = pipe.fileHandleForReading.readDataToEndOfFile()
    pending.append(rest)
    let tail = String(decoding: pending, as: UTF8.self)
    let status = proc.terminationStatus
    DispatchQueue.main.async {
      for l in tail.split(separator: "\n", omittingEmptySubsequences: false) where !l.isEmpty { line(String(l)) }
      done(status)
    }
  }
  do { try p.run() } catch {
    line(error.localizedDescription)
    done(127)
  }
  return p
}

// MARK: state
// MARK: trạng thái

/// The AI the person talks to and gives work to; it hands side jobs to the helper assistants.
/// AI mà người dùng trò chuyện và giao việc; nó chia việc phụ cho các trợ lý.
enum Lead: String { case claude, codex, cursor
  var name: String {
    switch self {
    case .claude: return "Claude Code"
    case .codex: return "Codex"
    case .cursor: return "Cursor"
    }
  }
  /// The account the Lead signs in with
  /// Tài khoản mà Lead dùng để đăng nhập
  var service: String {
    switch self {
    case .claude: return "Claude"
    case .codex: return "ChatGPT"
    case .cursor: return "Cursor"
    }
  }
}
enum Page: Hashable { case welcome, lead, account, helpers, install, locate, done }
enum StepState { case waiting, running, done }
enum Outcome { case ok, manual, failed }
enum SignIn { case idle, waiting, ok, failed }

struct Step: Identifiable {
  let id: String
  var state: StepState
}

/// A helper assistant: its key for install-steps.sh, its name and what it does
/// Một trợ lý: khoá của nó cho install-steps.sh, tên và việc nó làm
struct Helper: Identifiable {
  let id: String
  var name: String {
    switch id {
    case "codex": return tx("ChatGPT (Codex)")
    case "claude": return "Claude Code"
    case "gemma": return tx("Gemma (runs on this computer)")
    default: return tx("Gemini (Antigravity)")
    }
  }
  var detail: String {
    switch id {
    case "codex": return tx("Reviews code and finds bugs. You sign in to ChatGPT at the last step.")
    case "claude": return tx("Writes and fixes long code, challenges plans.")
    case "gemma": return tx("Handles sensitive data, which never leaves this computer. About 17 GB, downloaded in the background.")
    default: return tx("Web research, with your own Google account.")
    }
  }
}

final class Installer: ObservableObject {
  @Published var page: Page = .welcome
  @Published var lang = language { didSet { language = lang; NSApp.windows.first?.title = tx("Install AI Worker") } }
  // what probe found
  // những gì probe tìm thấy
  @Published var probed = false
  @Published var claude = ""
  @Published var hasApp = false
  @Published var account = ""
  @Published var codex = ""
  @Published var codexIn = false
  @Published var codexAccount = ""
  @Published var cursor = false
  @Published var cursorAccount = ""
  @Published var fullName = ""
  @Published var login = ""
  @Published var askName = false
  @Published var hasName = false
  @Published var board = false
  @Published var devTools = true
  @Published var skipHelpers = false
  @Published var wantsLocate = false
  /// The computer cannot run Gemma (probe line gemma=weak: RAM, graphics or free disk, as helpers.sh decides)
  /// Máy không chạy nổi Gemma (dòng gemma=weak của bước dò: RAM, card đồ hoạ hay ổ trống, như helpers.sh quyết định)
  @Published var gemmaWeak = false
  /// Google Chrome is not on the computer (the @@chrome line of install-deps.sh)
  /// Máy chưa có Google Chrome (dòng @@chrome của install-deps.sh)
  @Published var chromeMissing = false
  // the answers
  // các câu trả lời
  @Published var lead: Lead = .claude
  @Published var name = ""
  @Published var help: [String: Bool] = ["codex": true, "claude": true, "gemma": true, "gemini": false]
  // a tool being installed from the AI Lead screen: its log, and why it did not install
  // công cụ đang được cài từ màn AI Lead: nhật ký của nó, và lý do chưa cài được
  @Published var busy = false
  @Published var sideLog = ""
  @Published var sideFailed = ""
  @Published var claudeOpened = false
  // the install
  // việc cài
  @Published var installing = false
  @Published var steps: [Step] = []
  @Published var log = ""
  @Published var notes: [String] = []
  @Published var manual: [String] = []
  @Published var outcome: Outcome?
  @Published var codexCommand = ""
  @Published var codexSignIn: SignIn = .idle
  @Published var officePage = ""
  @Published var openPage = true
  @Published var skills = 0
  @Published var boardNames = ""
  @Published var locatePath = ""
  /// "ok", "denied" or "none" once the location app has answered, empty before
  /// "ok", "denied" hoặc "none" khi app định vị đã trả lời, để trống trước đó
  @Published var locateResult = ""
  @Published var locating = false
  /// The name macOS shows in its Allow box: the app's own CFBundleName.
  /// Tên macOS hiện trong hộp Allow: CFBundleName của chính app.
  var locateName: String {
    Bundle(path: locatePath)?.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "AI Worker"
  }

  var pages: [Page] {
    var out: [Page] = [.welcome, .lead]
    if askName && !hasName { out.append(.account) }
    if !skipHelpers { out.append(.helpers) }
    out.append(.install)
    if wantsLocate { out.append(.locate) }
    out.append(.done)
    return out
  }
  var claudeHere: Bool { !claude.isEmpty || hasApp }
  var claudeSignedIn: Bool { !account.isEmpty }
  /// Whether the chosen Lead is on this computer: without it, the install cannot go on
  /// Lead đã chọn có trên máy chưa: chưa có thì chưa cài tiếp được
  var leadHere: Bool {
    switch lead {
    case .claude: return claudeHere
    case .codex: return !codex.isEmpty
    case .cursor: return cursor
    }
  }
  /// The email of the Lead's account, empty when the Lead is not signed in
  /// Email tài khoản của Lead, rỗng khi Lead chưa đăng nhập
  var leadAccount: String {
    switch lead {
    case .claude: return account
    case .codex: return codexIn ? codexAccount : ""
    case .cursor: return cursorAccount
    }
  }
  /// The helpers offered for this Lead: never the Lead itself
  /// Các trợ lý cho Lead này: không bao giờ có chính Lead
  var helpers: [Helper] {
    switch lead {
    case .claude: return ["codex", "gemma", "gemini"].map(Helper.init)
    case .codex: return ["claude", "gemma", "gemini"].map(Helper.init)
    case .cursor: return ["claude", "codex", "gemma", "gemini"].map(Helper.init)
    }
  }
  var chosenHelpers: String {
    let names = helpers.filter { help[$0.id] == true }.map(\.name)
    return names.isEmpty ? tx("none chosen") : names.joined(separator: ", ")
  }
  /// Codex and Cursor on this computer that are not the Lead, and Claude Code when it is not: shown on the board (the same rule as install-steps.sh)
  /// Codex và Cursor có trên máy mà không phải Lead, và Claude Code khi nó không phải Lead: hiện lên bảng (cùng quy tắc với install-steps.sh)
  var others: String {
    guard board else { return "" }
    var out: [String] = []
    if lead != .claude && !claude.isEmpty { out.append("Claude Code") }
    if lead != .codex && !codex.isEmpty { out.append("Codex") }
    if lead != .cursor && cursor { out.append("Cursor") }
    return out.joined(separator: ", ")
  }
  /// The display name needs a second look: empty, or only the login name of the computer (an.nguyen)
  /// Tên hiển thị cần xem lại: trống, hoặc chỉ là tên đăng nhập của máy (an.nguyen)
  var nameNeedsLook: Bool {
    let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
    return n.isEmpty || n == login || !n.contains(" ")
  }
  var nameOK: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

  /// Looks at the computer again. Quiet: the screen does not show it is checking (the AI Lead screen does this every few seconds).
  /// Xem lại máy. Quiet: màn hình không hiện đang kiểm (màn AI Lead làm việc này vài giây một lần).
  func probe(quiet: Bool = false) {
    if !quiet { busy = true }
    var found: [String: String] = [:]
    runSteps("probe", line: { l in
      if let eq = l.firstIndex(of: "=") { found[String(l[..<eq])] = String(l[l.index(after: eq)...]) }
    }, done: { _ in
      let first = !self.probed
      self.claude = found["claude"] ?? ""
      self.hasApp = found["app"] == "1"
      self.account = found["account"] ?? ""
      self.codex = found["codex"] ?? ""
      self.codexIn = found["codexin"] == "1"
      self.codexAccount = found["codexaccount"] ?? ""
      self.cursor = found["cursor"] == "1"
      self.cursorAccount = found["cursoraccount"] ?? ""
      self.fullName = found["fullname"] ?? ""
      self.login = found["login"] ?? ""
      self.askName = found["askname"] == "1"
      self.hasName = found["hasname"] == "1"
      self.board = found["board"] == "1"
      self.devTools = found["devtools"] != "0"
      self.skipHelpers = found["skiphelpers"] == "1"
      self.wantsLocate = found["locate"] == "1"
      self.gemmaWeak = found["gemma"] == "weak"
      if self.gemmaWeak { self.help["gemma"] = false }
      if first {
        // the full name of the computer's account, never the computer's name; the person can change it
        // tên đầy đủ của tài khoản máy, không bao giờ là tên máy tính; người dùng sửa được
        self.name = self.fullName.isEmpty ? self.login : self.fullName
        self.help["claude"] = self.claudeHere
      }
      self.probed = true
      if !quiet { self.busy = false }
    })
  }

  /// Installs a missing Lead from the AI Lead screen: "desktop" (Claude), "codex" or "cursor".
  /// Cài một Lead còn thiếu từ màn AI Lead: "desktop" (Claude), "codex" hoặc "cursor".
  func installTool(_ command: String) {
    busy = true
    sideLog = ""
    sideFailed = ""
    runSteps(command, line: { self.sideLog += $0 + "\n" }, done: { status in
      self.busy = false
      if status != 0 { self.sideFailed = command }
      self.probe()
    })
  }

  func openClaude() {
    claudeOpened = true
    if hasApp {
      _ = try? Process.run(URL(fileURLWithPath: "/usr/bin/open"), arguments: ["-a", "Claude"])
    } else if !claude.isEmpty {
      // only the claude command: it signs in through the browser
      // chỉ có lệnh claude: nó đăng nhập qua trình duyệt
      let p = Process()
      p.executableURL = URL(fileURLWithPath: claude)
      p.arguments = ["auth", "login", "--claudeai"]
      p.standardInput = FileHandle.nullDevice
      p.standardOutput = FileHandle.nullDevice
      p.standardError = FileHandle.nullDevice
      try? p.run()
    }
  }

  func next() {
    guard let i = pages.firstIndex(of: page), i + 1 < pages.count else { return }
    page = pages[i + 1]
    if page == .install { install() }
  }
  func back() {
    guard let i = pages.firstIndex(of: page), i > 0 else { return }
    page = pages[i - 1]
  }

  func install() {
    installing = true
    log = ""
    steps = []
    notes = []
    chromeMissing = false
    manual = []
    outcome = nil
    let yn = { (b: Bool?) in b == true ? "y" : "n" }
    let env = ["AI_WORKER_LEAD": lead.rawValue, "AI_WORKER_NAME": name.trimmingCharacters(in: .whitespacesAndNewlines),
               "AI_WORKER_CODEX": lead == .codex ? "n" : yn(help["codex"]), "AI_WORKER_GEMMA": yn(help["gemma"]),
               "AI_WORKER_GEMINI": yn(help["gemini"]), "AI_WORKER_DEVTOOLS": devTools ? "y" : "n"]
    runSteps("install", env: env, line: { self.take($0) }, done: { status in
      for i in self.steps.indices where self.steps[i].state == .running { self.steps[i].state = status == 0 ? .done : .waiting }
      if self.outcome == nil { self.outcome = .failed }
      self.installing = false
    })
  }

  /// One line from install-steps.sh: an @@ line changes the screen, anything else goes to the log.
  /// Một dòng từ install-steps.sh: dòng @@ đổi màn hình, các dòng khác vào nhật ký.
  func take(_ line: String) {
    guard line.hasPrefix("@@") else { log += line + "\n"; return }
    let parts = line.dropFirst(2).split(separator: " ", maxSplits: 1).map(String.init)
    let key = parts.first ?? ""
    let value = parts.count > 1 ? parts[1] : ""
    switch key {
    case "steps": steps = value.split(separator: " ").map { Step(id: String($0), state: .waiting) }
    case "step":
      for i in steps.indices where steps[i].state == .running { steps[i].state = .done }
      if let i = steps.firstIndex(where: { $0.id == value }) { steps[i].state = .running }
    case "manual": manual.append(value)
    case "note": notes.append(value)
    case "codex-login": codexCommand = value
    case "page": officePage = value
    case "locate": locatePath = value
    case "skills": skills = Int(value) ?? 0
    case "board": boardNames = value
    case "chrome": chromeMissing = true
    case "done": outcome = value == "ok" ? .ok : value == "manual" ? .manual : .failed
    default: log += line + "\n"
    }
  }

  /// What a step is called on the Installing screen; nil for the quick ones that are not shown (name, copy, network).
  /// Tên một bước trên màn Đang cài; nil với các bước nhanh không hiện (tên, chép, mạng).
  func label(_ s: Step) -> String? {
    switch s.id {
    case "lead": return tx("AI Worker for {lead}", ["lead": lead.name])
    case "skills": return tx("Skills")
    case "helpers": return tx("Helper assistants: {names}", ["names": chosenHelpers])
    case "board": return tx("Show {tools} on the team board", ["tools": others])
    case "node": return tx("Node.js (for the coding tools)")
    case "playwright": return tx("MCP Playwright (web testing)")
    case "chromedevtools": return tx("MCP Chrome DevTools (console, network)")
    case "locate": return tx("Install the location app")
    case "menubar": return tx("Menu bar app (Share my screen)")
    case "viewer": return tx("Remote support (asks for the admin password)")
    case "tunnel": return tx("Tunnel and remote support (asks for the admin password)")
    default: return nil
    }
  }

  /// Runs the location app once, as the plugin does (open -W -n <app> --args <file>), so macOS shows its Allow box; then reads its answer.
  /// Chạy app định vị một lần, như plugin chạy (open -W -n <app> --args <file>), để macOS hiện hộp Allow; rồi đọc câu trả lời của nó.
  func locate() {
    guard !locatePath.isEmpty, !locating else { return }
    locating = true
    locateResult = ""
    let file = NSTemporaryDirectory() + "ai-worker-locate-\(UUID().uuidString).txt"
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    p.arguments = ["-W", "-n", locatePath, "--args", file]
    // open -W sometimes returns at once ("Unable to block on application"), before the app has written its answer: like the plugin,
    // read the file again every second, for up to 35 seconds (the app stops by itself after 30)
    // open -W có lúc trả về ngay ("Unable to block on application"), trước khi app ghi xong câu trả lời: như plugin,
    // đọc lại file mỗi giây, tối đa 35 giây (app tự dừng sau 30 giây)
    p.terminationHandler = { _ in
      var answer = ""
      for _ in 0..<35 {
        answer = (try? String(contentsOfFile: file, encoding: .utf8)) ?? ""
        if !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { break }
        Thread.sleep(forTimeInterval: 1)
      }
      try? FileManager.default.removeItem(atPath: file)
      DispatchQueue.main.async {
        self.locating = false
        self.locateResult = answer.contains("province=") ? "ok" : answer.contains("denied") ? "denied" : "none"
      }
    }
    do { try p.run() } catch {
      locating = false
      locateResult = "none"
    }
  }

  /// ChatGPT sign-in after the install: codex login opens the browser and waits there, so it runs on its own.
  /// Đăng nhập ChatGPT sau khi cài: codex login mở trình duyệt rồi chờ ở đó, nên chạy riêng.
  func codexLogin() {
    guard !codexCommand.isEmpty else { return }
    codexSignIn = .waiting
    let p = Process()
    p.executableURL = URL(fileURLWithPath: codexCommand)
    p.arguments = ["login"]
    p.standardInput = FileHandle.nullDevice
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    p.terminationHandler = { proc in
      DispatchQueue.main.async { self.codexSignIn = proc.terminationStatus == 0 ? .ok : .failed }
    }
    do { try p.run() } catch { codexSignIn = .failed }
  }

  /// Closing from the last screen: the My sessions page opens now, when its box is ticked, instead of in the middle of the install.
  /// Đóng từ màn hình cuối: trang Phiên của tôi mở lúc này, khi ô của nó được tích, thay vì mở giữa lúc cài.
  func finish() {
    if page == .done && outcome == .ok && openPage && !officePage.isEmpty {
      NSWorkspace.shared.open(URL(fileURLWithPath: officePage))
    }
  }
}

// MARK: small pieces
// MARK: các mảnh nhỏ

/// A small rounded label next to a name: "Recommended", "signed in", "not installed".
/// Nhãn bo tròn nhỏ cạnh một cái tên: "Khuyến nghị", "đã đăng nhập", "chưa cài".
struct Tag: View {
  let text: String
  var color: Color = .secondary
  var body: some View {
    Text(text).font(.system(size: 11)).padding(.horizontal, 7).padding(.vertical, 1)
      .foregroundColor(color).background(Capsule().fill(color.opacity(0.13)))
  }
}

/// One choice drawn as a card: a radio button or a tick box, the name with its tags, one line under it.
/// Một lựa chọn vẽ thành thẻ: nút tròn hoặc ô tích, tên kèm nhãn, một dòng bên dưới.
struct Choice: View {
  let selected: Bool
  var radio = true
  let title: String
  var tags: [Tag] = []
  let detail: String
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      HStack(alignment: .top, spacing: 10) {
        Image(systemName: radio ? (selected ? "largecircle.fill.circle" : "circle") : (selected ? "checkmark.square.fill" : "square"))
          .foregroundColor(selected ? .accentColor : .secondary).font(.system(size: 15)).padding(.top, 1)
        VStack(alignment: .leading, spacing: 2) {
          HStack(spacing: 6) {
            Text(title).fontWeight(.medium)
            ForEach(Array(tags.enumerated()), id: \.offset) { _, t in t }
          }
          Text(detail).foregroundColor(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
      }
      .padding(10)
      .contentShape(Rectangle())
      .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Color.accentColor.opacity(0.07) : Color.clear))
      .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? Color.accentColor : Color.secondary.opacity(0.3)))
    }
    .buttonStyle(.plain)
  }
}

/// A yellow box with what is missing and the buttons that fix it.
/// Hộp vàng nói thứ còn thiếu và các nút để xử lý.
struct Note<Buttons: View>: View {
  let text: String
  @ViewBuilder let buttons: Buttons
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(text).fixedSize(horizontal: false, vertical: true)
      HStack { buttons }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.12)))
    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.4)))
  }
}

/// One line of the Installing and Done screens: a tick, a spinner, an empty circle or a warning, then the text.
/// Một dòng của màn Đang cài và Hoàn tất: dấu tích, vòng quay, vòng trống hoặc dấu cảnh báo, rồi tới chữ.
struct Row: View {
  enum Mark { case done, running, waiting, warn }
  let mark: Mark
  let text: String
  var body: some View {
    HStack(alignment: .top, spacing: 8) {
      Group {
        switch mark {
        case .done: Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
        case .running: ProgressView().controlSize(.small)
        case .waiting: Image(systemName: "circle").foregroundColor(.secondary)
        case .warn: Image(systemName: "exclamationmark.circle.fill").foregroundColor(.orange)
        }
      }
      .frame(width: 18)
      Text(text).foregroundColor(mark == .waiting ? .secondary : .primary).fixedSize(horizontal: false, vertical: true)
    }
  }
}

// MARK: screens
// MARK: các màn hình

struct Sidebar: View {
  @ObservedObject var m: Installer
  func title(_ p: Page) -> String {
    switch p {
    case .welcome: return tx("Introduction")
    case .lead: return tx("AI Lead")
    case .account: return tx("Account")
    case .helpers: return tx("Helper assistants")
    case .install: return tx("Installation")
    case .locate: return tx("Location")
    case .done: return tx("Done")
    }
  }
  /// The same left column as the Windows installers (server/menubar/windows-app/draw-installer-images.swift): a dark gradient with a large
  /// faint G running off the left edge, the app's name, then the steps. It stays dark in light mode too.
  /// Cùng cột trái với bộ cài Windows (server/menubar/windows-app/draw-installer-images.swift): nền tối chuyển màu có chữ G lớn chìm
  /// tràn ra mép trái, tên app, rồi tới các bước. Cột luôn tối, kể cả khi máy dùng giao diện sáng.
  var body: some View {
    let pages = m.pages
    let current = pages.firstIndex(of: m.page) ?? 0
    ZStack(alignment: .topLeading) {
      // the G is an overlay, so its size never moves the column's text
      // chữ G là lớp phủ, nên kích thước của nó không đẩy chữ trong cột
      LinearGradient(colors: [Color(red: 0.18, green: 0.18, blue: 0.20), Color(red: 0.086, green: 0.086, blue: 0.11)],
                     startPoint: .top, endPoint: .bottom)
        .overlay(alignment: .topLeading) {
          Text("G").font(.system(size: 330, weight: .heavy)).foregroundColor(.white.opacity(0.07))
            .fixedSize().offset(x: -95, y: 60)
        }
      VStack(alignment: .leading, spacing: 10) {
        Text("AI Worker").font(.system(size: 20, weight: .bold)).foregroundColor(.white)
          .padding(.bottom, 26)
        ForEach(Array(pages.enumerated()), id: \.offset) { i, p in
          HStack(spacing: 8) {
            Circle().fill(i == current ? Color.accentColor : .white.opacity(i < current ? 0.55 : 0.2))
              .frame(width: 8, height: 8)
            Text(title(p)).fontWeight(i == current ? .semibold : .regular)
              .foregroundColor(.white.opacity(i == current ? 1 : i < current ? 0.75 : 0.45))
          }
        }
        Spacer()
      }
      .padding(.horizontal, 22)
      .padding(.top, 26)
      .frame(width: 190, alignment: .leading)
    }
    .frame(width: 190)
    .frame(maxHeight: .infinity)
    .clipped()
    .environment(\.colorScheme, .dark)
  }
}

struct Welcome: View {
  @ObservedObject var m: Installer
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top) {
        Text(tx("Install AI Worker")).font(.title2).bold()
        Spacer()
        Picker("", selection: $m.lang) {
          Text("English").tag("en")
          Text("Tiếng Việt").tag("vi") // i18n-allow
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize()
      }
      Text(tx("AI Worker helps the whole team use AI with less mess: see who is doing what and what it costs, hand side jobs to other AI assistants, and keep AI from leaking passwords or secret keys."))
        .fixedSize(horizontal: false, vertical: true)
      Text(tx("It takes about 5 minutes. You only confirm a few things; the installer does the rest."))
      if m.board {
        Text(tx("Only numbers (sessions, tokens, cost) go to the team board. No chat content, no file names."))
          .foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      Spacer()
      Text(tx("Version {v}", ["v": version])).font(.footnote).foregroundColor(.secondary)
    }
  }
}

struct LeadPage: View {
  @ObservedObject var m: Installer
  // while Claude is chosen but not signed in, look again every few seconds: no Check again button
  // khi chọn Claude mà chưa đăng nhập, xem lại vài giây một lần: không có nút Kiểm tra lại
  let timer = Timer.publish(every: 3, on: .main, in: .common).autoconnect()
  func claudeTag() -> Tag {
    if m.claudeSignedIn { return Tag(text: tx("signed in"), color: .green) }
    return m.claudeHere ? Tag(text: tx("not signed in"), color: .orange) : Tag(text: tx("not installed"))
  }
  func installedTag(_ here: Bool) -> Tag { here ? Tag(text: tx("installed"), color: .green) : Tag(text: tx("not installed")) }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(tx("Choose the AI Lead")).font(.title2).bold()
      Text(tx("The AI Lead is where you chat and give work. It hands side jobs to the helper assistants you choose at the next step. The installer has already looked for these tools on this computer."))
        .foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
      if !m.probed {
        HStack { ProgressView().controlSize(.small); Text(tx("Looking for AI tools on this computer…")) }
      } else {
        Choice(selected: m.lead == .claude, title: "Claude Code", tags: [Tag(text: tx("Recommended"), color: .green), claudeTag()],
               detail: tx("An AI coding assistant, uses your Claude account.")) { m.lead = .claude; m.sideFailed = "" }
        Choice(selected: m.lead == .codex, title: "Codex", tags: [installedTag(!m.codex.isEmpty)],
               detail: tx("Uses your ChatGPT account.")) { m.lead = .codex; m.sideFailed = "" }
        Choice(selected: m.lead == .cursor, title: "Cursor", tags: [m.busy && m.lead == .cursor ? Tag(text: tx("installing…"), color: .orange) : installedTag(m.cursor)],
               detail: tx("A code editor with AI, uses your Cursor account.")) { m.lead = .cursor; m.sideFailed = "" }
        missing
        if !m.sideLog.isEmpty && (m.busy || !m.sideFailed.isEmpty) { LogView(text: m.sideLog) }
      }
      Spacer(minLength: 0)
    }
    .onReceive(timer) { _ in
      if m.page == .lead && m.lead == .claude && m.claudeHere && !m.claudeSignedIn && !m.busy { m.probe(quiet: true) }
    }
  }
  /// What the chosen Lead still needs, with the buttons that do it
  /// Lead đã chọn còn thiếu gì, kèm các nút để làm
  @ViewBuilder var missing: some View {
    switch m.lead {
    case .claude:
      if !m.claudeHere {
        Note(text: tx("Claude is not on this computer. The installer downloads Anthropic's official app and checks its signature before installing it.")) {
          if m.busy { ProgressView().controlSize(.small); Text(tx("Downloading and installing Claude…")) }
          else { Button(tx("Install Claude")) { m.installTool("desktop") } }
        }
      } else if !m.claudeSignedIn {
        Note(text: m.hasApp ? tx("Claude is on this computer but not signed in. Open the Claude app and sign in; the installer notices by itself.")
                            : tx("Claude Code is on this computer but not signed in. Sign in in the browser; the installer notices by itself.")) {
          Button(m.hasApp ? tx("Open the Claude app") : tx("Sign in to Claude")) { m.openClaude() }
          Button(tx("Later")) { m.next() }
          if m.claudeOpened { ProgressView().controlSize(.small); Text(tx("Waiting for you to sign in…")).foregroundColor(.secondary) }
        }
      }
    case .codex:
      if m.codex.isEmpty {
        Note(text: tx("Codex is not on this computer. The installer uses OpenAI's official installer.")) {
          if m.busy { ProgressView().controlSize(.small); Text(tx("Installing Codex…")) }
          else { Button(tx("Install Codex")) { m.installTool("codex") } }
        }
      }
    case .cursor:
      if !m.cursor {
        Note(text: m.sideFailed == "cursor" ? tx("Cursor could not be installed from here. Download it from cursor.com, install it, then come back: the installer notices it.")
                                            : tx("Cursor is not on this computer. The installer downloads the official app from cursor.com and checks its signature before installing it.")) {
          if m.busy { ProgressView().controlSize(.small); Text(tx("Downloading and installing Cursor…")) }
          else {
            if m.sideFailed != "cursor" { Button(tx("Install Cursor")) { m.installTool("cursor") } }
            Button(tx("Cursor download page")) { NSWorkspace.shared.open(URL(string: "https://cursor.com/download")!) }
            if m.sideFailed == "cursor" { Button(tx("Look again")) { m.probe() } }
          }
        }
      }
    }
  }
}

struct AccountPage: View {
  @ObservedObject var m: Installer
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(tx("Account")).font(.title2).bold()
      Text(tx("Your {service} account on this computer, and the name shown on the team board.", ["service": m.lead.service])).foregroundColor(.secondary)
      HStack(alignment: .top, spacing: 10) {
        if m.leadAccount.isEmpty {
          Image(systemName: "exclamationmark.circle.fill").foregroundColor(.orange)
          VStack(alignment: .leading, spacing: 2) {
            Text(tx("{service} account", ["service": m.lead.service])).foregroundColor(.secondary).font(.callout)
            Text(tx("Picked up by itself when you sign in to {service}; nothing to type.", ["service": m.lead.service]))
          }
        } else {
          Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
          VStack(alignment: .leading, spacing: 2) {
            Text(tx("{service} account", ["service": m.lead.service])).foregroundColor(.secondary).font(.callout)
            Text(m.leadAccount).fontWeight(.medium)
          }
        }
        Spacer(minLength: 0)
      }
      .padding(10)
      .frame(maxWidth: 380, alignment: .leading)
      .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.1)))
      VStack(alignment: .leading, spacing: 4) {
        Text(tx("Display name")).font(.callout).foregroundColor(.secondary)
        TextField("", text: $m.name).textFieldStyle(.roundedBorder).frame(maxWidth: 380)
          .overlay(RoundedRectangle(cornerRadius: 6).stroke(m.nameNeedsLook ? Color.orange : Color.clear, lineWidth: 2))
        if m.nameNeedsLook {
          Text(tx("Check this name: write your full name, as your team knows you.")).font(.footnote).foregroundColor(.orange)
        }
      }
      Spacer()
    }
  }
}

struct HelpersPage: View {
  @ObservedObject var m: Installer
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(tx("Helpers for Lead {lead}", ["lead": m.lead.name])).font(.title2).bold()
      Text(tx("{lead} is the Lead: it keeps the main work and hands side jobs to the helpers you tick.", ["lead": m.lead.name])).foregroundColor(.secondary)
      ForEach(m.helpers) { h in
        if h.id == "gemma" && m.gemmaWeak {
          // a computer that cannot run Gemma: not ticked and not tickable, with what it would need
          // máy không chạy nổi Gemma: không tích và không tích được, kèm máy cần gì
          Choice(selected: false, radio: false, title: h.name, tags: [Tag(text: tx("not for this computer"))],
                 detail: tx("Needs at least 32 GB RAM, an Apple chip and 25 GB free disk space; this computer falls short.")) {}
            .opacity(0.6)
        } else {
          Choice(selected: m.help[h.id] == true, radio: false, title: h.name,
                 tags: h.id == "claude" ? [m.claudeSignedIn ? Tag(text: tx("ready"), color: .green) : Tag(text: tx("needs sign-in"), color: .orange)] : [],
                 detail: h.detail) { m.help[h.id] = !(m.help[h.id] ?? false) }
        }
      }
      if m.lead != .claude {
        Text(tx("Handing jobs from {lead} to these helpers comes in a later version; the installer sets them up now.", ["lead": m.lead.name]))
          .font(.footnote).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
    }
  }
}

struct InstallProgress: View {
  @ObservedObject var m: Installer
  @State private var showLog = false
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(m.installing ? tx("Installing") : tx("Installed")).font(.title2).bold()
      let shown = m.steps.filter { m.label($0) != nil }
      ProgressView(value: Double(shown.filter { $0.state == .done }.count), total: Double(max(shown.count, 1)))
      ForEach(shown) { s in
        Row(mark: s.state == .done ? .done : s.state == .running ? .running : .waiting, text: m.label(s) ?? "")
      }
      if m.steps.contains(where: { $0.id == "node" }) {
        Text(tx("The coding tools run last: on a slow network everything above is done first.")).font(.footnote).foregroundColor(.secondary)
      }
      Details(text: m.log, open: $showLog)
      Spacer(minLength: 0)
    }
  }
}

struct Locate: View {
  @ObservedObject var m: Installer
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(tx("Turn on location")).font(.title2).bold()
      Text(tx("Your team asks which province this computer is in, to place it on the office map. {app} works out only the nearest province, never the exact position, and sends nothing by itself.", ["app": m.locateName]))
      VStack(alignment: .leading, spacing: 6) {
        Text(tx("1. Turn on Location Services and Wi-Fi")).bold()
        Text(tx("Wi-Fi only needs to be on, not connected: macOS finds the place from the Wi-Fi networks nearby.")).foregroundColor(.secondary)
        Button(tx("Open Location Services")) {
          NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices")!)
        }
      }
      VStack(alignment: .leading, spacing: 6) {
        Text(tx("2. Allow {app}", ["app": m.locateName])).bold()
        Text(tx("macOS asks once, in a box named {app}: click Allow there.", ["app": m.locateName])).foregroundColor(.secondary)
        HStack {
          Button(tx("Allow location")) { m.locate() }.disabled(m.locating || m.locateResult == "ok")
          if m.locating {
            ProgressView().controlSize(.small)
            Text(tx("Waiting for macOS…")).foregroundColor(.secondary)
          }
        }
        switch m.locateResult {
        case "ok":
          Label(tx("Location is on: {app} found the province.", ["app": m.locateName]), systemImage: "checkmark.circle.fill").foregroundColor(.green)
        case "denied":
          Label(tx("Not allowed. In Location Services, turn on {app}, then try again.", ["app": m.locateName]), systemImage: "exclamationmark.triangle.fill").foregroundColor(.orange)
        case "none":
          Label(tx("Could not find the place. Check that Location Services and Wi-Fi are on, then try again."), systemImage: "exclamationmark.triangle.fill").foregroundColor(.orange)
        default: EmptyView()
        }
      }
      Text(tx("You can also do this later: System Settings > Privacy & Security > Location Services, turn on {app}.", ["app": m.locateName])).font(.footnote).foregroundColor(.secondary)
      Spacer()
    }
  }
}

struct Summary: View {
  @ObservedObject var m: Installer
  @State private var showLog = false
  var skillLine: String {
    m.lead == .claude
      ? tx("Skills installed, such as /make-skill (make a skill from your SOP), /qa-test (web testing), /draw-flow (diagrams). Type / in {lead} to see them all.", ["lead": m.lead.name])
      : tx("Skills installed, such as /qa-test (web testing), /draw-flow (diagrams). Type / in {lead} to see them all.", ["lead": m.lead.name])
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 9) {
        switch m.outcome {
        case .manual:
          Text(tx("One more step in the Claude app")).font(.title2).bold()
          Text(tx("This computer has the Claude app but the 'claude' command was not found. Open the Claude app > Code tab (start a new session if needed), then paste these commands into the chat box one at a time, pressing Enter after each:"))
            .fixedSize(horizontal: false, vertical: true)
          ForEach(Array(m.manual.enumerated()), id: \.offset) { i, cmd in
            HStack {
              Text("\(i + 1).")
              Text(cmd).font(.system(.body, design: .monospaced)).textSelection(.enabled)
              Spacer()
              Button(tx("Copy")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(cmd, forType: .string)
              }
            }
          }
          Text(tx("Then type /reload-plugins, then /me.")).foregroundColor(.secondary)
        case .ok:
          Text(tx("Done")).font(.title2).bold()
          Row(mark: .done, text: tx("AI Worker for {lead}", ["lead": m.lead.name]))
          if !m.skipHelpers { Row(mark: .done, text: tx("Helper assistants: {names}", ["names": m.chosenHelpers])) }
          if m.devTools && m.steps.contains(where: { $0.id == "node" }) {
            Row(mark: .done, text: tx("Coding tools: Node.js, MCP Playwright, MCP Chrome DevTools"))
          }
          if !m.boardNames.isEmpty {
            Row(mark: .done, text: tx("{tools} now show on the team board (session counts only)", ["tools": m.boardNames]))
            if m.boardNames.contains("Codex") || m.boardNames.contains("Cursor") {
              Text(tx("To stop it: bash ~/.local/share/ai-worker/connector/install.sh --uninstall")).font(.footnote).foregroundColor(.secondary)
                .textSelection(.enabled).padding(.leading, 26)
            }
          }
          if m.skills > 0 { Row(mark: .done, text: skillLine) }
          if m.lead == .cursor && m.cursorAccount.isEmpty { Row(mark: .warn, text: tx("Sign in to Cursor when you open it the first time")) }
          if !m.claudeSignedIn && (m.lead == .claude || m.help["claude"] == true) {
            Row(mark: .warn, text: tx("Sign in to Claude when you have a moment; AI Worker picks it up by itself"))
          }
          Group {
            if m.lead == .claude {
              Text(tx("Open Claude Code (the Code tab in the Claude app) and type /me to see your sessions. If it is already open, type /reload-plugins first."))
            } else {
              Text(m.board ? tx("Open {lead} as usual; your sessions show on the team board by themselves.", ["lead": m.lead.name])
                           : tx("Open {lead} as usual.", ["lead": m.lead.name]))
            }
          }
          .padding(.top, 6).fixedSize(horizontal: false, vertical: true)
        default:
          Label(tx("The install did not succeed"), systemImage: "xmark.octagon.fill").font(.title2.bold()).foregroundColor(.red)
          Text(tx("Take a screenshot of this window, with the details open, and send it to your admin."))
        }
        ForEach(m.notes, id: \.self) { n in Row(mark: .warn, text: n) }
        if m.chromeMissing && m.outcome != .failed {
          Note(text: tx("Google Chrome is not on this computer: the web testing skill needs it.")) {
            Button(tx("Download Chrome")) { NSWorkspace.shared.open(URL(string: "https://www.google.com/chrome/")!) }
          }
          .padding(.top, 4)
        }
        if !m.codexCommand.isEmpty { chatGPT.padding(.top, 4) }
        Details(text: m.log, open: $showLog)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .onAppear { showLog = m.outcome == .failed }
  }
  @ViewBuilder var chatGPT: some View {
    switch m.codexSignIn {
    case .ok:
      Row(mark: .done, text: tx("ChatGPT is signed in."))
    case .waiting:
      HStack(alignment: .top, spacing: 8) {
        ProgressView().controlSize(.small)
        VStack(alignment: .leading, spacing: 2) {
          Text(tx("Waiting for you to sign in in the browser…"))
          Text(tx("The browser has opened OpenAI's sign-in page. Sign in to ChatGPT there, then come back here.")).font(.footnote).foregroundColor(.secondary)
        }
      }
    default:
      VStack(alignment: .leading, spacing: 4) {
        Button(tx("Sign in to ChatGPT")) { m.codexLogin() }
        if m.codexSignIn == .failed {
          Text(tx("Sign-in not finished. You can try again, or later: open Terminal and type codex login.")).font(.footnote).foregroundColor(.secondary)
        }
      }
    }
  }
}

/// "Details" with the log under it: the whole line opens it, not only the small arrow of a DisclosureGroup.
/// "Chi tiết" kèm nhật ký bên dưới: bấm cả dòng là mở, không chỉ mũi tên nhỏ của DisclosureGroup.
struct Details: View {
  let text: String
  @Binding var open: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Button { open.toggle() } label: {
        HStack(spacing: 4) {
          Image(systemName: open ? "chevron.down" : "chevron.right").font(.caption)
          Text(tx("Details"))
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      if open { LogView(text: text) }
    }
  }
}

struct LogView: View {
  let text: String
  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        Text(text).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading).padding(6)
        Color.clear.frame(height: 1).id("end")
      }
      .frame(height: 120)
      .background(Color(nsColor: .textBackgroundColor))
      .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.secondary.opacity(0.3)))
      .onChange(of: text) { _ in proxy.scrollTo("end") }
    }
  }
}

struct Root: View {
  @ObservedObject var m: Installer
  var canContinue: Bool {
    switch m.page {
    case .lead: return m.probed && !m.busy && m.leadHere
    case .account: return m.nameOK
    case .install: return !m.installing
    case .locate: return !m.locating
    default: return !m.busy
    }
  }
  var body: some View {
    HStack(spacing: 0) {
      Sidebar(m: m)
      Divider()
      VStack(spacing: 0) {
        Group {
          switch m.page {
          case .welcome: Welcome(m: m)
          case .lead: LeadPage(m: m)
          case .account: AccountPage(m: m)
          case .helpers: HelpersPage(m: m)
          case .install: InstallProgress(m: m)
          case .locate: Locate(m: m)
          case .done: Summary(m: m)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(24)
        Divider()
        HStack {
          if m.page == .done {
            if m.outcome == .ok && !m.officePage.isEmpty {
              Toggle(tx("Open My sessions when closing"), isOn: $m.openPage).toggleStyle(.checkbox)
            }
            Spacer()
            Button(tx("Close")) { m.finish(); NSApp.terminate(nil) }.keyboardShortcut(.defaultAction)
          } else if m.page == .install {
            Spacer()
            Button(tx("Continue")) { m.page = m.outcome != .failed && !m.locatePath.isEmpty ? .locate : .done }
              .keyboardShortcut(.defaultAction).disabled(!canContinue)
          } else if m.page == .locate {
            Spacer()
            Button(tx("Continue")) { m.page = .done }.keyboardShortcut(.defaultAction).disabled(!canContinue)
          } else {
            Spacer()
            if m.page != .welcome { Button(tx("Go Back")) { m.back() }.disabled(m.busy) }
            let last = m.pages.firstIndex(of: m.page).map { m.pages[$0 + 1] == .install } ?? false
            Button(m.page == .welcome ? tx("Start") : last ? tx("Install") : tx("Continue")) { m.next() }
              .keyboardShortcut(.defaultAction).disabled(!canContinue)
          }
        }
        .padding(14)
        // switching the language changes the buttons' width: draw the bar again, so the default button's ring follows the new size
        // đổi ngôn ngữ làm đổi độ rộng các nút: vẽ lại cả thanh, để viền sáng của nút mặc định theo đúng kích cỡ mới
        .id(m.lang)
      }
    }
    .frame(width: 760, height: 560)
    .onAppear { m.probe() }
  }
}

// MARK: the app
// MARK: ứng dụng

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let model = Installer()
  var window: NSWindow!
  func applicationDidFinishLaunching(_ notification: Notification) {
    window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 560), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    window.title = tx("Install AI Worker")
    // the app's icon next to the title, like a document window: the window points at the app itself, with the app's icon on that button
    // biểu tượng của app cạnh tiêu đề, như cửa sổ tài liệu: cửa sổ trỏ tới chính app, nút đó mang biểu tượng của app
    window.representedURL = Bundle.main.bundleURL
    window.standardWindowButton(.documentIconButton)?.image = NSApp.applicationIconImage
    window.contentView = NSHostingView(rootView: Root(m: model))
    window.center()
    window.delegate = self
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  /// Closing the window in the middle of the install would leave a half-copied plugin: ask first. From the last screen it closes like Close.
  /// Đóng cửa sổ giữa lúc cài sẽ để lại plugin chép dở: hỏi trước. Từ màn hình cuối thì đóng như nút Đóng.
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    if model.page == .done { model.finish(); return true }
    guard model.page == .install && model.installing else { return true }
    let alert = NSAlert()
    alert.messageText = tx("The install is still running. Quit anyway?")
    alert.addButton(withTitle: tx("Keep installing"))
    alert.addButton(withTitle: tx("Quit"))
    return alert.runModal() == .alertSecondButtonReturn
  }
}

// a small menu, so Cmd+Q, Cmd+C and Cmd+V work in the text fields
// một menu nhỏ, để Cmd+Q, Cmd+C và Cmd+V dùng được trong các ô chữ
let app = NSApplication.shared
let mainMenu = NSMenu()
let appItem = NSMenuItem()
appItem.submenu = NSMenu()
appItem.submenu!.addItem(withTitle: tx("Quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
mainMenu.addItem(appItem)
let editItem = NSMenuItem()
editItem.submenu = NSMenu(title: "Edit")
for (title, sel, key) in [("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
                          ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")] {
  editItem.submenu!.addItem(withTitle: tx(title), action: sel, keyEquivalent: key)
}
mainMenu.addItem(editItem)
app.mainMenu = mainMenu
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
