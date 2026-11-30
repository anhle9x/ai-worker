// "Install AI Worker": the Mac installer with a window, in place of INSTALL-Mac.command in a Terminal.
// "Install AI Worker": bộ cài có cửa sổ cho Mac, thay cho INSTALL-Mac.command trong Terminal.
// It asks the questions here (Claude sign-in, full name, helper assistants), then runs setup/install-steps.sh inside the app,
// which does the same steps as INSTALL-Mac.command. The plugin sits in the app, because macOS runs a downloaded app from a random folder.
// App hỏi ở đây (đăng nhập Claude, họ tên, nhân viên AI phụ), rồi chạy setup/install-steps.sh trong app,
// file đó làm đúng các bước của INSTALL-Mac.command. Plugin nằm trong app, vì macOS chạy app tải về từ một thư mục ngẫu nhiên.
// Build: build.sh next to this file (swiftc from Apple's Command Line Tools, no Xcode needed).
// Đóng gói: build.sh cạnh file này (swiftc trong Command Line Tools của Apple, không cần Xcode).
import AppKit
import SwiftUI

// MARK: language
// MARK: ngôn ngữ

let bundle = Bundle.main
let setupDir = bundle.resourceURL!.appendingPathComponent("setup")
/// AI_WORKER_LANG wins (en or vi), else the Mac's own language, else English: the same rule as INSTALL-Mac.command.
/// AI_WORKER_LANG thắng (en hoặc vi), không có thì theo ngôn ngữ của máy Mac, không nữa thì tiếng Anh: cùng quy tắc với INSTALL-Mac.command.
let language: String = {
  let env = ProcessInfo.processInfo.environment["AI_WORKER_LANG"] ?? ""
  let pick = env.isEmpty ? (Locale.preferredLanguages.first ?? "") : env
  return pick.hasPrefix("vi") ? "vi" : "en"
}()
let vietnamese: [String: String] = {
  guard language == "vi", let url = bundle.url(forResource: "vi", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [:] }
  return (try? JSONSerialization.jsonObject(with: data)) as? [String: String] ?? [:]
}()
func tx(_ text: String, _ params: [String: String] = [:]) -> String {
  var out = vietnamese[text] ?? text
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

enum Page: Hashable { case welcome, claude, name, helpers, install, locate, done }
enum StepState { case waiting, running, done }
enum Outcome { case ok, manual, failed }

struct Step: Identifiable {
  let id: String
  var state: StepState
  var label: String {
    switch id {
    case "name": return tx("Save your name and language")
    case "copy": return tx("Copy the plugin")
    case "network": return tx("Check the connection to the team server")
    case "register": return tx("Register the plugin with Claude Code")
    case "helpers": return tx("Install the helper AI assistants")
    case "page": return tx("Prepare the office page")
    case "locate": return tx("Install the location app")
    default: return id
    }
  }
}

final class Installer: ObservableObject {
  @Published var page: Page = .welcome
  // what probe found
  // những gì probe tìm thấy
  @Published var probed = false
  @Published var claude = ""
  @Published var hasApp = false
  @Published var account = ""
  @Published var askName = false
  @Published var hasName = false
  @Published var skipHelpers = false
  @Published var wantsLocate = false
  // the answers
  // các câu trả lời
  @Published var name = ""
  @Published var email = ""
  @Published var codex = true
  @Published var gemma = true
  @Published var gemini = false
  // the install
  // việc cài
  @Published var busy = false
  @Published var steps: [Step] = []
  @Published var log = ""
  @Published var notes: [String] = []
  @Published var manual: [String] = []
  @Published var outcome: Outcome?
  @Published var codexCommand = ""
  @Published var codexState = ""
  @Published var officePage = ""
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
    var out: [Page] = [.welcome, .claude]
    if askName && !hasName { out.append(.name) }
    if !skipHelpers { out.append(.helpers) }
    out.append(.install)
    if wantsLocate { out.append(.locate) }
    out.append(.done)
    return out
  }
  var signedIn: Bool { !account.isEmpty }
  var noClaude: Bool { probed && claude.isEmpty && !hasApp }
  var emailOK: Bool {
    let e = email.trimmingCharacters(in: .whitespaces)
    return e.isEmpty || e.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]+$"#, options: .regularExpression) != nil
  }
  var nameOK: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && emailOK }

  func probe() {
    busy = true
    var found: [String: String] = [:]
    runSteps("probe", line: { l in
      if let eq = l.firstIndex(of: "=") { found[String(l[..<eq])] = String(l[l.index(after: eq)...]) }
    }, done: { _ in
      self.claude = found["claude"] ?? ""
      self.hasApp = found["app"] == "1"
      self.account = found["account"] ?? ""
      self.askName = found["askname"] == "1"
      self.hasName = found["hasname"] == "1"
      self.skipHelpers = found["skiphelpers"] == "1"
      self.wantsLocate = found["locate"] == "1"
      self.probed = true
      self.busy = false
    })
  }

  func installDesktop() {
    busy = true
    log = ""
    runSteps("desktop", line: { self.log += $0 + "\n" }, done: { _ in
      self.busy = false
      self.probe()
    })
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
    busy = true
    log = ""
    steps = []
    notes = []
    manual = []
    let yn = { (b: Bool) in b ? "y" : "n" }
    let env = ["AI_WORKER_NAME": name, "AI_WORKER_ACCOUNT": email.trimmingCharacters(in: .whitespaces),
               "AI_WORKER_CODEX": yn(codex), "AI_WORKER_GEMMA": yn(gemma), "AI_WORKER_GEMINI": yn(gemini)]
    runSteps("install", env: env, line: { self.take($0) }, done: { status in
      for i in self.steps.indices where self.steps[i].state == .running { self.steps[i].state = status == 0 ? .done : .waiting }
      if self.outcome == nil { self.outcome = .failed }
      self.busy = false
      self.page = self.outcome != .failed && !self.locatePath.isEmpty ? .locate : .done
      if self.outcome == .ok, !self.officePage.isEmpty { NSWorkspace.shared.open(URL(fileURLWithPath: self.officePage)) }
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
    case "done": outcome = value == "ok" ? .ok : value == "manual" ? .manual : .failed
    default: log += line + "\n"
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
    codexState = tx("Waiting for you to sign in in the browser…")
    let p = Process()
    p.executableURL = URL(fileURLWithPath: codexCommand)
    p.arguments = ["login"]
    p.standardInput = FileHandle.nullDevice
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    p.terminationHandler = { proc in
      DispatchQueue.main.async {
        self.codexState = proc.terminationStatus == 0 ? tx("ChatGPT is signed in.") : tx("Sign-in not finished. You can try again.")
      }
    }
    do { try p.run() } catch { codexState = tx("Sign-in not finished. You can try again.") }
  }
}

// MARK: screens
// MARK: các màn hình

struct Sidebar: View {
  @ObservedObject var m: Installer
  func title(_ p: Page) -> String {
    switch p {
    case .welcome: return tx("Introduction")
    case .claude: return tx("Claude account")
    case .name: return tx("Your name")
    case .helpers: return tx("Helper assistants")
    case .install: return tx("Installation")
    case .locate: return tx("Location")
    case .done: return tx("Summary")
    }
  }
  /// The same left column as the Windows installers (server/menubar/windows-app/draw-installer-images.swift): a dark gradient with a large
  /// faint G running off the left edge, the app's name and a short line, then the steps. It stays dark in light mode too.
  /// Cùng cột trái với bộ cài Windows (server/menubar/windows-app/draw-installer-images.swift): nền tối chuyển màu có chữ G lớn chìm
  /// tràn ra mép trái, tên app và một dòng ngắn, rồi tới các bước. Cột luôn tối, kể cả khi máy dùng giao diện sáng.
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
        Text(tx("FOR CLAUDE CODE")).font(.system(size: 10, weight: .medium)).kerning(1.6).foregroundColor(.white.opacity(0.55))
          .padding(.bottom, 22)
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
    VStack(alignment: .leading, spacing: 14) {
      Text(tx("Welcome to the AI Worker installer")).font(.title2).bold()
      Text(tx("AI Worker is a plugin for Claude Code: it shows your sessions and what AI costs, turns your team's procedures (SOPs) into skills, and keeps AI from leaking your passwords."))
      Text(tx("This installer will:"))
      VStack(alignment: .leading, spacing: 4) {
        Text("• " + tx("check that Claude is installed and signed in"))
        if m.askName && !m.hasName { Text("• " + tx("ask for your full name")) }
        Text("• " + tx("copy the plugin and register it with Claude Code"))
        if !m.skipHelpers { Text("• " + tx("install the helper AI assistants you choose")) }
      }
      if m.askName {
        Text(tx("This package sends usage numbers (sessions, tokens, cost; NOT chat content or file names) to the team board."))
          .foregroundColor(.secondary)
      }
      Spacer()
      Text(tx("Version {v}", ["v": version])).font(.footnote).foregroundColor(.secondary)
    }
  }
}

struct ClaudeCheck: View {
  @ObservedObject var m: Installer
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(tx("Claude account")).font(.title2).bold()
      if !m.probed || m.busy {
        HStack { ProgressView().controlSize(.small); Text(tx("Checking Claude on this computer…")) }
        if !m.log.isEmpty { LogView(text: m.log) }
      } else if m.noClaude {
        Label(tx("Claude Desktop is not on this computer. It is needed to use this plugin."), systemImage: "exclamationmark.triangle.fill")
          .foregroundColor(.orange)
        Text(tx("Install it from Anthropic: the installer downloads the official app and checks it is signed by Anthropic. Installing means you accept Anthropic's terms."))
        HStack {
          Button(tx("Install Claude Desktop")) { m.installDesktop() }.keyboardShortcut(.defaultAction)
          Button(tx("Download page")) { NSWorkspace.shared.open(URL(string: "https://claude.com/download")!) }
        }
        if !m.log.isEmpty { LogView(text: m.log) }
      } else if m.signedIn {
        Label(tx("Claude is signed in: {email}", ["email": m.account]), systemImage: "checkmark.circle.fill").foregroundColor(.green)
      } else {
        Label(tx("Claude does not look signed in on this computer."), systemImage: "person.crop.circle.badge.questionmark")
        if m.hasApp {
          Text(tx("In the Claude app: sign in with the account your team gave you, then click the Code tab once (so the app downloads Claude Code to this computer)."))
          HStack {
            Button(tx("Open the Claude app")) { _ = try? Process.run(URL(fileURLWithPath: "/usr/bin/open"), arguments: ["-a", "Claude"]) }
            Button(tx("Check again")) { m.probe() }
          }
        } else {
          Text(tx("Later, open Terminal and type: claude auth login"))
          Button(tx("Check again")) { m.probe() }
        }
        Text(tx("You can also go on now and sign in later: the office picks up the account by itself.")).foregroundColor(.secondary)
      }
      Spacer()
    }
  }
}

struct NameForm: View {
  @ObservedObject var m: Installer
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(tx("Your name")).font(.title2).bold()
      Text(tx("The team board shows your sessions under this name."))
      TextField(tx("Full name"), text: $m.name).textFieldStyle(.roundedBorder).frame(maxWidth: 340)
      if !m.signedIn {
        Text(tx("Could not get the email of your Claude account. Signing in later is fine: the office will pick it up."))
          .foregroundColor(.secondary)
        TextField(tx("Claude account email (optional)"), text: $m.email).textFieldStyle(.roundedBorder).frame(maxWidth: 340)
        if !m.emailOK {
          Text(tx("That email does not look right (e.g. name@example.com).")).foregroundColor(.red).font(.footnote)
        }
      }
      Text(tx("You can edit it later at: {path}", ["path": "~/.local/share/ai-worker/user.json"])).font(.footnote).foregroundColor(.secondary)
      Spacer()
    }
  }
}

struct Helpers: View {
  @ObservedObject var m: Installer
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(tx("Helper AI assistants")).font(.title2).bold()
      Text(tx("Claude can hand side jobs to these assistants. Each one is installed with its official installer."))
      Toggle(isOn: $m.codex) {
        VStack(alignment: .leading) {
          Text(tx("ChatGPT (Codex CLI)")).bold()
          Text(tx("Reviews code and finds bugs. Needs your team's ChatGPT account: you sign in at the end.")).foregroundColor(.secondary)
        }
      }
      Toggle(isOn: $m.gemma) {
        VStack(alignment: .leading) {
          Text(tx("Gemma (runs on this computer)")).bold()
          Text(tx("Handles sensitive data without it leaving this computer. Only on a Mac with an Apple chip, 32 GB RAM and 25 GB free; about 17 GB downloaded in the background."))
            .foregroundColor(.secondary)
        }
      }
      Toggle(isOn: $m.gemini) {
        VStack(alignment: .leading) {
          Text(tx("Gemini (Antigravity CLI)")).bold()
          Text(tx("Free, signed in with your own Google account, used only for web research.")).foregroundColor(.secondary)
        }
      }
      Spacer()
    }
    .toggleStyle(.checkbox)
  }
}

struct InstallProgress: View {
  @ObservedObject var m: Installer
  @State private var showLog = false
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(tx("Installing AI Worker")).font(.title2).bold()
      let finished = m.steps.filter { $0.state == .done }.count
      ProgressView(value: Double(finished), total: Double(max(m.steps.count, 1)))
      ForEach(m.steps) { s in
        HStack(spacing: 8) {
          switch s.state {
          case .done: Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
          case .running: ProgressView().controlSize(.small)
          case .waiting: Image(systemName: "circle").foregroundColor(.secondary)
          }
          Text(s.label).foregroundColor(s.state == .waiting ? .secondary : .primary)
        }
      }
      if m.steps.contains(where: { $0.id == "helpers" && $0.state == .running }) {
        Text(tx("The helper assistants may take a few minutes to download.")).font(.footnote).foregroundColor(.secondary)
      }
      Details(text: m.log, open: $showLog)
      Spacer()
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
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      switch m.outcome {
      case .ok:
        Label(tx("AI Worker is installed"), systemImage: "checkmark.seal.fill").font(.title2.bold()).foregroundColor(.green)
        Text(tx("Open (or reopen) Claude Code (the Code tab in the Claude app), then type /office to see the office."))
        Text(tx("If it is already open: type /reload-plugins.")).foregroundColor(.secondary)
      case .manual:
        Label(tx("One more step in the Claude app"), systemImage: "hand.point.right.fill").font(.title2.bold())
        Text(tx("This computer has the Claude app but the 'claude' command was not found. Open the Claude app > Code tab (start a new session if needed), then paste these commands into the chat box one at a time, pressing Enter after each:"))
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
        Text(tx("Then type /reload-plugins, then /office.")).foregroundColor(.secondary)
      default:
        Label(tx("The install did not succeed"), systemImage: "xmark.octagon.fill").font(.title2.bold()).foregroundColor(.red)
        Text(tx("Take a screenshot of this window, with the details open, and send it to your admin."))
      }
      ForEach(m.notes, id: \.self) { n in
        Label(n, systemImage: "exclamationmark.triangle").foregroundColor(.orange)
      }
      if !m.codexCommand.isEmpty {
        HStack {
          Button(tx("Sign in to ChatGPT")) { m.codexLogin() }
          Text(m.codexState.isEmpty ? tx("Use your team's ChatGPT account (ask your admin if you do not have one).") : m.codexState)
            .foregroundColor(.secondary)
        }
      }
      if !m.officePage.isEmpty {
        Button(tx("Open the office page")) { NSWorkspace.shared.open(URL(fileURLWithPath: m.officePage)) }
      }
      Details(text: m.log, open: $showLog)
      Spacer()
    }
    .onAppear { showLog = m.outcome == .failed }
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
      .frame(height: 140)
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
    case .claude: return m.probed && !m.busy && !m.noClaude
    case .name: return m.nameOK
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
          case .claude: ClaudeCheck(m: m)
          case .name: NameForm(m: m)
          case .helpers: Helpers(m: m)
          case .install: InstallProgress(m: m)
          case .locate: Locate(m: m)
          case .done: Summary(m: m)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(24)
        Divider()
        HStack {
          Spacer()
          if m.page == .done {
            Button(tx("Close")) { NSApp.terminate(nil) }.keyboardShortcut(.defaultAction)
          } else if m.page == .locate {
            Button(tx("Continue")) { m.page = .done }.keyboardShortcut(.defaultAction).disabled(!canContinue)
          } else if m.page != .install {
            if m.page != .welcome { Button(tx("Go Back")) { m.back() }.disabled(m.busy) }
            let last = m.pages.firstIndex(of: m.page).map { m.pages[$0 + 1] == .install } ?? false
            Button(last ? tx("Install") : tx("Continue")) { m.next() }
              .keyboardShortcut(.defaultAction).disabled(!canContinue)
          }
        }
        .padding(14)
      }
    }
    .frame(width: 720, height: 500)
    .onAppear { m.probe() }
  }
}

// MARK: the app
// MARK: ứng dụng

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let model = Installer()
  var window: NSWindow!
  func applicationDidFinishLaunching(_ notification: Notification) {
    window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 500), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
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
  /// Closing the window in the middle of the install would leave a half-copied plugin: ask first.
  /// Đóng cửa sổ giữa lúc cài sẽ để lại plugin chép dở: hỏi trước.
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    guard model.page == .install && model.busy else { return true }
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
