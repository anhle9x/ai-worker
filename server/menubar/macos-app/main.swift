// Menu bar app for managers on macOS: the logo with the number of people waiting, a fixed panel with a blurred background.
// Biểu tượng thanh menu cho quản lý trên macOS: logo kèm số người đang chờ, khung cố định có nền mờ.
// The panel shows the server's /mini page, so its design lives on the server; this app only pairs, counts and notifies.
// Khung hiện trang /mini của máy chủ, nên giao diện nằm trên máy chủ; app chỉ ghép máy, đếm số và báo tin.
// Build: build.sh next to this file (swiftc from Apple's Command Line Tools, no Xcode needed).
// Đóng gói: build.sh cạnh file này (swiftc trong Command Line Tools của Apple, không cần Xcode).
import AppKit
import CryptoKit
import IOKit
import ServiceManagement
import UserNotifications
import WebKit

// MARK: settings
// MARK: cài đặt

/// config.json inside the app: the board's address and the language, written in when the app is built.
/// config.json trong app: địa chỉ bảng và ngôn ngữ, ghi vào lúc đóng gói app.
struct Config: Decodable {
  let server: String
  let lang: String?
  let name: String?
  let dialect: String?
  let version: String?
}

/// Route, cookie and field names of the server: the public AI Worker server, or a company server that names them in Vietnamese.
/// Tên đường dẫn, cookie và trường của máy chủ: máy chủ AI Worker công khai, hoặc máy chủ công ty đặt tên bằng tiếng Việt.
struct Names {
  let requestCode, poll, state, handoff, mini, pair, board, unpair: String
  let session, pending: String
  let code, status, done, waitingStatus: String
  let waiting, name, since, notify, notifyMinutes: String
  let apps = "apps"
  static let english = Names(requestCode: "/tv/request-code", poll: "/tv/poll", state: "/mini/state", handoff: "/mini/handoff", mini: "/mini",
                             pair: "/mini/pair", board: "/board", unpair: "/mini/unpair", session: "session", pending: "tv-pending", code: "code", status: "status",
                             done: "done", waitingStatus: "pending", waiting: "waiting", name: "name", since: "since", notify: "notify",
                             notifyMinutes: "notifyMinutes")
  static let vietnamese = Names(requestCode: "/tv/xin-ma", poll: "/tv/hoi", state: "/mini/trang-thai", handoff: "/mini/doi-ma", mini: "/mini",
                                pair: "/mini/ghep", board: "/bang", unpair: "/mini/bo-ghep", session: "phien", pending: "tv-cho", code: "ma", status: "trangThai",
                                done: "xong", waitingStatus: "cho", waiting: "dangCho", name: "ten", since: "tu", notify: "baoTin",
                                notifyMinutes: "baoSauPhut")
}

let bundle = Bundle.main
let config: Config? = {
  guard let url = bundle.url(forResource: "config", withExtension: "json"), let data = try? Data(contentsOf: url) else { return nil }
  return try? JSONDecoder().decode(Config.self, from: data)
}()
let server: String = {
  let s = (config?.server ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
  // only HTTPS, or this computer while testing: the host itself must be localhost, 127.0.0.1 or ::1, not a name that starts with it
  // chỉ HTTPS, hoặc chính máy này khi thử: máy chủ phải đúng là localhost, 127.0.0.1 hoặc ::1, không phải tên bắt đầu bằng mấy chữ đó
  guard let parts = URLComponents(string: s), let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil else { return "" }
  if parts.scheme == "https" { return s }
  return parts.scheme == "http" && ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host) ? s : ""
}()
/// Where a link leaving the panel may go: an https page, or this server's own pages when it is this computer over http.
/// Đường dẫn rời khỏi khung được đi đâu: trang https, hoặc trang của chính máy chủ này khi nó là máy này qua http.
func opensInBrowser(_ url: URL) -> Bool {
  url.scheme == "https" || (!server.isEmpty && url.scheme == "http" && url.absoluteString.hasPrefix(server + "/"))
}
let appName = config?.name ?? "AI Worker"
let N = config?.dialect == "vi" ? Names.vietnamese : Names.english
/// The language chosen in Settings wins; then the one fixed when built; otherwise the Mac's own language.
/// Ngôn ngữ chọn trong Cài đặt được ưu tiên; rồi tới ngôn ngữ cố định lúc đóng gói; không thì theo ngôn ngữ của máy Mac.
func loadVietnamese() -> [String: String] {
  let chosen = readFile("lang")
  // a staff Mac starts in English until the person picks a language in the menu
  // máy Mac nhân viên bắt đầu bằng tiếng Anh cho tới khi người dùng chọn ngôn ngữ trong menu
  let lang = chosen.isEmpty ? (staffMode ? "en" : (config?.lang ?? "auto")) : chosen
  let wantsVietnamese = lang == "vi" || (lang == "auto" && (Locale.preferredLanguages.first ?? "").hasPrefix("vi"))
  guard wantsVietnamese, let url = bundle.url(forResource: "vi", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [:] }
  return (try? JSONSerialization.jsonObject(with: data)) as? [String: String] ?? [:]
}
var vietnamese: [String: String] = [:]
func tx(_ text: String, _ params: [String: String] = [:]) -> String {
  var out = vietnamese[text] ?? text
  for (k, v) in params { out = out.replacingOccurrences(of: "{\(k)}", with: v) }
  return out
}

/// The session and the pending pairing key live in a folder only this user can read.
/// Phiên và khoá ghép đang chờ nằm trong thư mục chỉ người dùng này đọc được.
/// The round badge in a notification: the first letter of the person's name on a colour fixed by the name (same rule as the Windows and Ubuntu apps).
/// macOS keeps the app's own logo on the left, so the badge shows as the picture on the right.
/// Ô tròn trong thông báo: chữ cái đầu của tên người trên một màu cố định theo tên (cùng quy tắc với app Windows và Ubuntu).
/// macOS giữ logo của app ở bên trái, nên ô tròn hiện thành ảnh bên phải.
let avatarColors: [UInt32] = [0xe17076, 0xfaa774, 0xa695e7, 0x7bc862, 0x6ec9cb, 0x65aadd, 0xee7aae]
func avatarFile(_ name: String) -> UNNotificationAttachment? {
  let letter = name.first(where: { $0.isLetter || $0.isNumber }).map { String($0).uppercased() } ?? "?"
  let rgb = avatarColors[name.utf8.reduce(0) { $0 + Int($1) } % avatarColors.count]
  let size: CGFloat = 128
  let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
    NSColor(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1).setFill()
    NSBezierPath(ovalIn: rect).fill()
    let text = NSAttributedString(string: letter, attributes: [.font: NSFont.systemFont(ofSize: size * 0.5, weight: .semibold), .foregroundColor: NSColor.white])
    let box = text.size()
    text.draw(at: NSPoint(x: (size - box.width) / 2, y: (size - box.height) / 2))
    return true
  }
  guard let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return nil }
  // the system moves the file away when it takes it, so each notification gets its own copy
  // hệ thống chuyển file đi khi nhận, nên mỗi thông báo một bản riêng
  let file = FileManager.default.temporaryDirectory.appendingPathComponent("avatar-\(UUID().uuidString).png")
  guard (try? png.write(to: file)) != nil else { return nil }
  return try? UNNotificationAttachment(identifier: "avatar", url: file, options: nil)
}

let dataDir: URL = {
  let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(appName + " Menu Bar", isDirectory: true)
  try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  return base
}()
func readFile(_ name: String) -> String {
  (try? String(contentsOf: dataDir.appendingPathComponent(name), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
}
func writePrivate(_ name: String, _ text: String) {
  let url = dataDir.appendingPathComponent(name)
  FileManager.default.createFile(atPath: url.path, contents: Data(text.utf8), attributes: [.posixPermissions: 0o600])
}
func removeFile(_ name: String) { try? FileManager.default.removeItem(at: dataDir.appendingPathComponent(name)) }

/// Staff mode: the staff installer (packaging/install-steps.sh) writes a file named "staff" in the data folder, never in the app, so an
/// update that replaces the whole app keeps it. The icon then opens a short menu (Let IT see my screen); no panel, no pairing, no count.
/// Chế độ nhân viên: bộ cài nhân viên (packaging/install-steps.sh) ghi một file tên "staff" trong thư mục dữ liệu, không bao giờ trong app,
/// nên bản cập nhật thay cả app vẫn giữ nó. Biểu tượng khi đó mở một menu ngắn (Cho IT xem màn hình); không khung, không ghép, không số.
let staffMode = FileManager.default.fileExists(atPath: dataDir.appendingPathComponent("staff").path)

/// This computer's own key from the team server (deviceKey, "awd1.…"), as the AI Worker plugin keeps it in Claude Code's plugin store.
/// Several stores (the plugin installed more than once): the newest file with a key of the right shape. Empty when there is none.
/// Khoá riêng của máy này từ máy chủ nhóm (deviceKey, "awd1.…"), như plugin AI Worker giữ trong kho plugin của Claude Code.
/// Nhiều kho (plugin cài hơn một lần): file mới nhất có khoá đúng dạng. Rỗng khi không có.
func deviceKey() -> String {
  let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/plugins/store", isDirectory: true)
  let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
  let changed = { (u: URL) in (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
  for file in files.filter({ $0.lastPathComponent.hasPrefix("ai-worker_") && $0.pathExtension == "json" }).sorted(by: { changed($0) > changed($1) }) {
    // the key goes into a header, so only the shape the server issues is taken
    // khoá đi vào một header, nên chỉ nhận đúng dạng máy chủ cấp
    guard let data = try? Data(contentsOf: file), data.count < 5_000_000,
          let store = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let key = store["deviceKey"] as? String,
          key.range(of: "^awd1\\.[A-Za-z0-9._-]{16,2048}$", options: .regularExpression) != nil else { continue }
    return key
  }
  return ""
}

/// Whether version a is newer than version b, number by number ("1.10" is newer than "1.9"); an empty or odd version is never newer.
/// Bản a có mới hơn bản b không, so từng số ("1.10" mới hơn "1.9"); số bản rỗng hay sai dạng không bao giờ mới hơn.
func isNewer(_ a: String, than b: String) -> Bool {
  let pattern = "^[0-9]{1,6}(\\.[0-9]{1,6}){0,3}$"
  guard a.range(of: pattern, options: .regularExpression) != nil, b.range(of: pattern, options: .regularExpression) != nil else { return false }
  let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
  for i in 0..<max(x.count, y.count) {
    let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
    if p != q { return p > q }
  }
  return false
}

// MARK: talking to the server
// MARK: nói chuyện với máy chủ

/// No redirects are followed and no cookies are kept by URLSession: the session goes only in the header this app writes.
/// Không đi theo chuyển hướng và URLSession không giữ cookie: phiên chỉ đi trong header do app tự ghi.
final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
let http: URLSession = {
  let c = URLSessionConfiguration.ephemeral
  c.httpCookieStorage = nil
  c.httpShouldSetCookies = false
  c.timeoutIntervalForRequest = 8
  return URLSession(configuration: c, delegate: NoRedirect(), delegateQueue: nil)
}()
struct Reply { let status: Int; let json: [String: Any]; let cookies: [String: String] }
/// For actions that require an Origin header (unpairing): the server's own address.
/// Cho thao tác bắt buộc có header Origin (bỏ ghép): chính địa chỉ máy chủ.
func callWithOrigin(_ method: String, _ path: String, cookie: String) async -> Reply? {
  await call(method, path, cookie: cookie, origin: server)
}
/// What this Mac sends when it asks for a pairing code: a hash of its hardware ID and the server's address, so the server knows it again
/// when it pairs again (after losing its session, or a reinstall) and replaces its old row instead of keeping two. The ID itself never leaves.
/// Điều máy Mac này gửi khi xin mã ghép: bản băm của mã phần cứng và địa chỉ máy chủ, để máy chủ nhận ra nó khi nó ghép lại (sau khi mất
/// phiên, hay cài lại) và thay dòng cũ thay vì giữ hai dòng. Bản thân mã phần cứng không bao giờ rời máy.
func machineHash() -> String {
  let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
  defer { IOObjectRelease(service) }
  guard service != 0, let id = IORegistryEntryCreateCFProperty(service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String,
        !id.isEmpty else { return "" }
  return SHA256.hash(data: Data("ai-worker-menubar\n\(server)\n\(id)".utf8)).map { String(format: "%02x", $0) }.joined()
}
func call(_ method: String, _ path: String, cookie: String = "", origin: String = "", headers: [String: String] = [:]) async -> Reply? {
  guard let url = URL(string: server + path) else { return nil }
  var req = URLRequest(url: url)
  req.httpMethod = method
  for (k, v) in headers where !v.isEmpty { req.setValue(v, forHTTPHeaderField: k) }
  // the server recognises the menu bar by these words: "menu bar" (English server) or "thanh menu" (Vietnamese server)
  // máy chủ nhận ra thanh menu qua mấy chữ này: "menu bar" (máy chủ tiếng Anh) hoặc "thanh menu" (máy chủ tiếng Việt)
  req.setValue(config?.dialect == "vi" ? "\(appName) thanh menu app (macOS)" : "\(appName) menu bar app (macOS)", forHTTPHeaderField: "User-Agent")
  if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
  if !origin.isEmpty { req.setValue(origin, forHTTPHeaderField: "Origin") }
  if method == "POST" { req.httpBody = Data() }
  guard let (data, resp) = try? await http.data(for: req), let h = resp as? HTTPURLResponse else { return nil }
  var cookies: [String: String] = [:]
  for (k, v) in h.allHeaderFields where (k as? String)?.lowercased() == "set-cookie" {
    for part in String(describing: v).components(separatedBy: ",") {
      let first = part.components(separatedBy: ";")[0].trimmingCharacters(in: .whitespaces)
      if let eq = first.firstIndex(of: "=") { cookies[String(first[..<eq])] = String(first[first.index(after: eq)...]) }
    }
  }
  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
  return Reply(status: h.statusCode, json: json, cookies: cookies)
}

// MARK: the app
// MARK: ứng dụng

enum State { case ok, long, off, blocked, pair, setup }

/// The admin tunnel's background service (packaging/tunnel): one word in, one JSON line out. Nil when it is not there or does not answer.
/// Dịch vụ nền của đường hầm quản trị (packaging/tunnel): gửi một chữ, nhận một dòng JSON. Nil khi chưa cài hay không trả lời.
let tunnelSocket = "/var/run/ai-worker-tunnel.sock"
/// AI Worker Viewer's bundle identifier (its Info.plist, packaging/viewer): the menu offers it only when macOS knows an app by it.
/// Mã gói của AI Worker Viewer (Info.plist của nó, packaging/viewer): menu chỉ đưa ra khi macOS biết một app mang mã này.
let viewerBundleID = "io.github.anhle9x.aiworkerviewer"
/// The command line a process of this user was started with (argv[0] first), from the kernel; empty when it cannot be read.
/// Dòng lệnh mà một tiến trình của người dùng này được mở (argv[0] đứng đầu), lấy từ nhân; rỗng khi không đọc được.
func processArgs(_ pid: pid_t) -> [String] {
  var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
  var size = 0
  guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
  var buf = [UInt8](repeating: 0, count: size)
  guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0, size > 4 else { return [] }
  // argc, then the executable path, NUL padding, then argc NUL-terminated arguments
  // argc, rồi đường dẫn tệp chạy, các byte NUL đệm, rồi argc đối số kết thúc bằng NUL
  let argc = buf.withUnsafeBytes { Int($0.load(as: Int32.self)) }
  var i = 4
  while i < size && buf[i] != 0 { i += 1 }
  while i < size && buf[i] == 0 { i += 1 }
  var args: [String] = []
  while args.count < argc && i < size {
    let start = i
    while i < size && buf[i] != 0 { i += 1 }
    args.append(String(decoding: buf[start..<i], as: UTF8.self))
    i += 1
  }
  return args
}
func tunnelAsk(_ cmd: String, body: String? = nil) -> [String: Any]? {
  let fd = socket(AF_UNIX, SOCK_STREAM, 0)
  guard fd >= 0 else { return nil }
  defer { close(fd) }
  var tv = timeval(tv_sec: 20, tv_usec: 0)
  setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
  var addr = sockaddr_un()
  addr.sun_family = sa_family_t(AF_UNIX)
  let path = Array(tunnelSocket.utf8CString)
  guard path.count <= MemoryLayout.size(ofValue: addr.sun_path) else { return nil }
  withUnsafeMutableBytes(of: &addr.sun_path) { dst in path.withUnsafeBytes { dst.copyMemory(from: $0) } }
  let ok = withUnsafePointer(to: &addr) {
    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
  }
  guard ok == 0 else { return nil }
  let line = Array((cmd + "\n").utf8)
  guard write(fd, line, line.count) == line.count else { return nil }
  if let body {
    // the pasted lines, then the end of what this side sends
    // các dòng dán vào, rồi báo hết phần gửi của phía này
    let bytes = Array(body.utf8)
    guard bytes.count < 16_000, write(fd, bytes, bytes.count) == bytes.count else { return nil }
    shutdown(fd, SHUT_WR)
  }
  var data = Data()
  var buf = [UInt8](repeating: 0, count: 2048)
  while true {
    let n = read(fd, &buf, buf.count)
    if n <= 0 { break }
    data.append(contentsOf: buf[0..<n])
    if buf[n - 1] == 10 { break }
  }
  return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

final class App: NSObject, NSApplicationDelegate, NSPopoverDelegate, WKNavigationDelegate, WKScriptMessageHandler, WKUIDelegate {
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let popover = NSPopover()
  var web: WKWebView
  /// Whether this opening of the panel already moved to a fresh web data store after a 403 page from the proxy.
  /// Lần mở khung này đã chuyển sang kho dữ liệu web mới sau một trang 403 của proxy hay chưa.
  var freshTried = false
  /// Whether the panel shows one of its own short messages: then it is just wide enough for its first line and hugs the text, instead of the pages'
  /// 360 points and 220-point minimum height.
  /// Khung có đang hiện một câu báo ngắn của chính nó không: khi đó khung vừa đủ rộng cho dòng đầu và ôm sát chữ, thay vì 360 điểm và chiều
  /// cao tối thiểu 220 điểm của các trang.
  var showingMessage = false
  var messageWidth: CGFloat = 280
  /// Shown over the panel from the click until the page has loaded: a spinner and "Connecting…", so the panel is never blank.
  /// Hiện trên khung từ lúc bấm tới khi trang tải xong: vòng quay và "Đang kết nối…", để khung không bao giờ trống.
  let loading = NSVisualEffectView()
  /// Times the panel tried again after its page failed to load (a network that is just coming back, the tunnel reconnecting).
  /// Số lần khung thử lại sau khi trang tải lỗi (mạng vừa có lại, tunnel đang nối lại).
  var retries = 0
  var state: State = .setup
  var count = 0
  var pairCode = ""
  var notified = Set<String>()
  /// A newer app on the server: its version and the download path on the board.
  /// Bản app mới hơn trên máy chủ: số bản và đường tải trên bảng.
  var update: (version: String, path: String, signed: Bool)?
  /// When the server last answered, in seconds since 1970; 0 before the first answer.
  /// Lúc máy chủ trả lời gần nhất, tính bằng giây từ 1970; 0 trước lần trả lời đầu tiên.
  var lastChecked: Double = 0
  var timer: Timer?

  override init() {
    web = App.makeWeb(.default())
    super.init()
    web.configuration.userContentController.add(self, name: "size")
    web.configuration.userContentController.add(self, name: "app")
  }

  /// The panel's web view. carry: the page's saved settings (localStorage, as JSON) to put back into a fresh store before the page runs.
  /// Khung web của bảng. carry: các thiết lập trang đã lưu (localStorage, dạng JSON) để đặt lại vào kho mới trước khi trang chạy.
  static func makeWeb(_ store: WKWebsiteDataStore, carry: String = "") -> WKWebView {
    let conf = WKWebViewConfiguration()
    conf.websiteDataStore = store
    conf.applicationNameForUserAgent = "AIWorkerApp/1"
    if carry.hasPrefix("{") {
      let put = "(function(){try{var d=\(carry);for(var k in d){if(localStorage.getItem(k)===null)localStorage.setItem(k,d[k])}}catch(e){}})()"
      conf.userContentController.addUserScript(WKUserScript(source: put, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }
    // the page reports its height whenever it changes (the lists fill in after the page loads), and the panel follows
    // trang báo chiều cao mỗi khi đổi (danh sách được điền sau khi trang tải xong), và khung co giãn theo
    let measure = "(function(){var last=0;function send(){var m=document.querySelector('main');var h=Math.ceil((m?m.getBoundingClientRect().bottom:document.body.scrollHeight)+14);" +
      "if(h!==last){last=h;window.webkit.messageHandlers.size.postMessage(h)}}new ResizeObserver(send).observe(document.documentElement);send()})()"
    conf.userContentController.addUserScript(WKUserScript(source: measure, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
    return WKWebView(frame: NSRect(x: 0, y: 0, width: 360, height: 480), configuration: conf)
  }

  /// A web data store keeps its connections to the server: one opened outside the tunnel (while it was off or reconnecting) stays on
  /// the outside network after the tunnel is back, so the proxy keeps answering 403, and a reload, a new web view on the same store
  /// or removing its data does not change that (tried on macOS 26 with the tunnel turned off and on). Only a new store opens new
  /// connections, so the panel moves to one, keeping the page's saved settings.
  /// Kho dữ liệu web giữ các kết nối tới máy chủ: kết nối mở ngoài đường hầm (lúc nó tắt hay đang nối lại) vẫn đi mạng ngoài sau khi
  /// đường hầm có lại, nên proxy cứ trả 403, và tải lại, khung web mới cùng kho hay xoá dữ liệu kho đều không đổi được (đã thử trên
  /// macOS 26, tắt rồi bật đường hầm). Chỉ kho mới mở kết nối mới, nên khung chuyển sang kho mới, giữ các thiết lập trang đã lưu.
  func moveToFreshStore(carry: String) {
    let old = web
    let fresh = App.makeWeb(.nonPersistent(), carry: carry)
    fresh.configuration.userContentController.add(self, name: "size")
    fresh.configuration.userContentController.add(self, name: "app")
    fresh.setValue(false, forKey: "drawsBackground")
    fresh.navigationDelegate = self
    fresh.uiDelegate = self
    fresh.autoresizingMask = [.width, .height]
    fresh.frame = old.frame
    if let parent = old.superview { parent.addSubview(fresh, positioned: .below, relativeTo: loading.superview === parent ? loading : old) }
    old.removeFromSuperview()
    old.configuration.userContentController.removeAllScriptMessageHandlers()
    old.navigationDelegate = nil
    old.uiDelegate = nil
    web = fresh
  }

  /// A 403 page from the proxy in front of the board (not the board's own JSON): once per opening, move to a fresh store and load
  /// again; if that is refused too, this network may really not reach the board, and the panel says so instead of "Forbidden".
  /// Trang 403 của proxy đứng trước bảng (không phải lỗi JSON của chính bảng): mỗi lần mở một lần, chuyển sang kho mới rồi tải lại;
  /// nếu vẫn bị từ chối thì có lẽ mạng này thật sự không được tới bảng, và khung nói vậy thay cho "Forbidden".
  func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
    guard response.isForMainFrame, let h = response.response as? HTTPURLResponse, h.statusCode == 403, !(h.mimeType ?? "").contains("json") else {
      return decisionHandler(.allow)
    }
    decisionHandler(.cancel)
    if freshTried {
      // once the cancel above has run, so the message is not a load inside the one being cancelled
      // sau khi lệnh huỷ ở trên đã chạy xong, để câu báo không phải là một lần tải nằm trong lần đang bị huỷ
      DispatchQueue.main.async {
        self.showMessage(self.blockedMessage)
      }
      return
    }
    freshTried = true
    web.evaluateJavaScript("JSON.stringify(Object.assign({},localStorage))") { value, _ in
      self.moveToFreshStore(carry: value as? String ?? "")
      Task { await self.openPanel(retry: true) }
    }
  }

  func applicationDidFinishLaunching(_ note: Notification) {
    vietnamese = loadVietnamese()
    if staffMode { return startStaff() }
    // a blurred see-through background behind a transparent page
    // nền mờ nhìn xuyên phía sau một trang trong suốt
    let blur = NSVisualEffectView(frame: web.frame)
    blur.material = .popover
    blur.blendingMode = .behindWindow
    blur.state = .active
    web.setValue(false, forKey: "drawsBackground")
    web.navigationDelegate = self
    web.uiDelegate = self
    web.autoresizingMask = [.width, .height]
    blur.addSubview(web)
    loading.frame = web.frame
    loading.material = .popover
    loading.blendingMode = .behindWindow
    loading.state = .active
    loading.autoresizingMask = [.width, .height]
    let spinner = NSProgressIndicator()
    spinner.style = .spinning
    spinner.controlSize = .regular
    spinner.translatesAutoresizingMaskIntoConstraints = false
    spinner.startAnimation(nil)
    let label = NSTextField(labelWithString: tx("Connecting…"))
    label.textColor = .secondaryLabelColor
    label.translatesAutoresizingMaskIntoConstraints = false
    loading.addSubview(spinner)
    loading.addSubview(label)
    NSLayoutConstraint.activate([
      spinner.centerXAnchor.constraint(equalTo: loading.centerXAnchor),
      spinner.centerYAnchor.constraint(equalTo: loading.centerYAnchor, constant: -12),
      label.centerXAnchor.constraint(equalTo: loading.centerXAnchor),
      label.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 10),
    ])
    loading.isHidden = true
    blur.addSubview(loading)
    let holder = NSViewController()
    holder.view = blur
    popover.contentViewController = holder
    popover.contentSize = NSSize(width: 360, height: 480)
    popover.behavior = .transient
    popover.animates = true
    popover.delegate = self
    item.button?.target = self
    item.button?.action = #selector(clicked)
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    // the first launch turns on start-at-login once; after that the person's choice in Settings stays
    // lần mở đầu tiên bật tự chạy khi đăng nhập một lần; sau đó giữ lựa chọn của người dùng trong Cài đặt
    if readFile("login-set").isEmpty {
      try? SMAppService.mainApp.register()
      writePrivate("login-set", "1")
    }
    afterUpdate()
    draw()
    Task { await refresh() }
    timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in Task { await self?.refresh() } }
  }

  /// The panel never comes loose: it stays under the icon.
  /// Khung không bao giờ tách ra: luôn nằm dưới biểu tượng.
  func popoverShouldDetach(_ popover: NSPopover) -> Bool { false }

  /// The panel takes the height the page reports, between 220 and 640 points, so there is no empty space and nothing is cut off.
  /// Khung lấy chiều cao trang báo về, từ 220 tới 640 điểm, để không thừa khoảng trống và không bị cắt.
  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
    if message.name == "app", let body = message.body as? [String: Any], let action = body["action"] as? String {
      // only the panel's own page, in the main frame, may ask the app for anything (removing the app, start at login)
      // chỉ chính trang của khung, ở khung chính, mới được nhờ app làm gì (gỡ app, tự chạy khi đăng nhập)
      let from = message.frameInfo.request.url?.absoluteString ?? ""
      NSLog("AI Worker panel asks: %@ (main frame %d)", action, message.frameInfo.isMainFrame ? 1 : 0)
      guard !server.isEmpty, message.frameInfo.isMainFrame, from.hasPrefix(server + N.mini) else { return }
      return appAction(action, body)
    }
    guard message.name == "size", let h = message.body as? Double ?? (message.body as? Int).map(Double.init) else { return }
    // grows or shrinks smoothly, like the Windows and Ubuntu windows (about 0.24 s, slowing at the end)
    // co giãn từ từ, như khung Windows và Ubuntu (khoảng 0,24 giây, chậm dần về cuối)
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = 0.24
      ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
      ctx.allowsImplicitAnimation = true
      popover.contentSize = NSSize(width: showingMessage ? messageWidth : 360, height: min(max(h, showingMessage ? 40 : 220), 640))
    }
  }

  /// One short message from the panel itself, inside <main> so the page reports its own small height and the panel shrinks to it.
  /// Một câu báo ngắn của chính khung, nằm trong <main> để trang báo chiều cao nhỏ của nó và khung co lại theo.
  func showMessage(_ text: String) {
    showingMessage = true
    // the first sentence says what happened, a little brighter; the rest says what to do
    // câu đầu nói chuyện gì xảy ra, sáng hơn một chút; phần còn lại nói cần làm gì
    // the app's name never breaks across two lines ("AI" / "Worker")
    // tên app không bao giờ bị ngắt sang hai dòng ("AI" / "Worker")
    let full = tx(text, ["name": appName.replacingOccurrences(of: " ", with: "\u{00A0}")])
    let cut = full.range(of: ". ")
    let head = cut.map { String(full[..<$0.lowerBound]) + "." } ?? full
    let rest = cut.map { String(full[$0.upperBound...]) } ?? ""
    // the bold line stays on one line: the panel is as wide as it needs, measured with the same font, between 280 and 420 points
    // dòng đậm nằm trên một dòng: khung rộng đúng mức nó cần, đo bằng cùng phông chữ, từ 280 tới 420 điểm
    let headWidth = (head as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 14, weight: .medium)]).width
    messageWidth = min(max(ceil(headWidth) + 36 + 4, 280), 420)
    let p = "margin:0;text-wrap:balance"
    web.loadHTMLString("<body style='margin:0;font:14px -apple-system;color:#888;background:transparent'><main style='padding:14px 18px 2px;line-height:1.45'>" +
      "<p style='margin:0;white-space:nowrap;color:#ccc;font-weight:500'>\(head)</p>" + (rest.isEmpty ? "" : "<p style='\(p);margin-top:4px'>\(rest)</p>") + "</main></body>", baseURL: nil)
  }
  /// What to do when this network may not reach the board: turn on Tunnel where this Mac has it, otherwise go to the office network.
  /// Cần làm gì khi mạng này không được tới bảng: bật Tunnel nếu máy có, không thì vào mạng văn phòng.
  var blockedMessage: String {
    FileManager.default.fileExists(atPath: tunnelSocket)
      ? "{name} can't open on this network. Turn on Tunnel (right-click the menu bar icon), then try again."
      : "{name} can't open on this network. Connect to the office network, then try again."
  }

  /// Links that leave the panel (Open board) go to the normal browser; the panel only shows this server's pages.
  /// Đường dẫn rời khỏi khung (Mở bảng) mở bằng trình duyệt thường; khung chỉ hiện trang của máy chủ này.
  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    guard let url = action.request.url else { return decisionHandler(.cancel) }
    // the panel's own short messages (loadHTMLString: "Cannot reach the server"…) load as about:blank in the main frame
    // các câu báo ngắn của chính khung (loadHTMLString: "Không tới được máy chủ"…) được nạp dưới dạng about:blank ở khung chính
    if url.absoluteString == "about:blank", action.targetFrame?.isMainFrame == true { return decisionHandler(.allow) }
    let mine = url.absoluteString.hasPrefix(server + N.mini)
    if action.targetFrame == nil || !mine {
      if opensInBrowser(url) { NSWorkspace.shared.open(url) }
      return decisionHandler(.cancel)
    }
    decisionHandler(.allow)
  }
  func webView(_ webView: WKWebView, createWebViewWith c: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
    // a new window from the page opens in the browser only for a web address, never another scheme (file:, a custom app link)
    // cửa sổ mới từ trang chỉ mở bằng trình duyệt khi là địa chỉ web, không bao giờ là kiểu khác (file:, đường dẫn gọi app)
    if let url = action.request.url, opensInBrowser(url) { NSWorkspace.shared.open(url) }
    return nil
  }

  /// What the Settings tab asks of the app: its start-at-login state, switching it, and removing the app.
  /// Những gì thẻ Cài đặt nhờ app: trạng thái tự chạy khi đăng nhập, bật tắt nó, và gỡ app.
  func appAction(_ action: String, _ body: [String: Any]) {
    switch action {
    case "hello":
      sendState()
    case "login":
      if body["on"] as? Bool == true { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
      sendState()
    case "lang":
      if let code = body["value"] as? String, code == "vi" || code == "en" {
        writePrivate("lang", code)
        vietnamese = loadVietnamese()
        draw()
      }
    case "uninstall":
      Task { await uninstall() }
    case "quit":
      NSApp.terminate(nil)
    case "paired":
      // the pairing page took the account and code: ask the server now instead of at the next minute, so the panel turns into the board
      // trang ghép đã nhận tài khoản và mã: hỏi máy chủ ngay thay vì đợi phút sau, để khung chuyển sang bảng
      if state == .pair { Task { await pairing() } }
    case "unpaired":
      // the board says this computer's session is gone (unpaired from Telegram or /admin): ask the server now, and the panel turns
      // into the sign-in form instead of a page that only says so
      // bảng báo phiên của máy này đã mất (bỏ ghép từ Telegram hay /admin): hỏi máy chủ ngay, và khung chuyển sang màn đăng nhập
      // thay vì một trang chỉ báo như vậy
      // the app may have noticed by itself a moment before (its minute check): the form is shown either way
      // app có thể đã tự biết trước đó một chút (lượt hỏi mỗi phút): đằng nào cũng hiện màn đăng nhập
      Task {
        if state != .pair { await refresh() }
        NSLog("AI Worker unpaired: signed out now %d, panel open %d", state == .pair ? 1 : 0, popover.isShown ? 1 : 0)
        if state == .pair && popover.isShown { await openPanel(retry: true) }
      }
    case "checkUpdate":
      Task { await refresh(); sendState() }
    case "getUpdate":
      openUpdate()
    case "autoUpdate":
      writePrivate("auto-update", body["on"] as? Bool == false ? "off" : "on")
      sendState()
    default:
      break
    }
  }
  /// The page's Settings tab gets start at login, this app's version, when the server was last asked, and a newer version if there is one.
  /// The versions are only digits and dots (checked by isNewer's pattern), so they go into the script as they are.
  /// Thẻ Cài đặt của trang nhận: tự chạy khi đăng nhập, số bản của app, lúc hỏi máy chủ gần nhất, và bản mới hơn nếu có.
  /// Số bản chỉ có chữ số và dấu chấm (đúng mẫu của isNewer), nên đưa thẳng vào đoạn mã.
  func sendState() {
    let pattern = "^[0-9]{1,6}(\\.[0-9]{1,6}){0,3}$"
    let mine = config?.version ?? ""
    let version = mine.range(of: pattern, options: .regularExpression) != nil ? "\"\(mine)\"" : "null"
    let newer = update.map { "\"\($0.version)\"" } ?? "\"\""
    // the progress line goes in as a JSON string, so its words cannot break out of it
    // dòng tiến trình đi vào dạng chuỗi JSON, nên chữ trong đó không thoát ra ngoài được
    // only an app that can update itself shows the switch: it carries the key and sits in a folder it may write
    // chỉ app tự cập nhật được mới hiện công tắc: có khoá và nằm trong thư mục ghi được
    let autoJSON = bundle.url(forResource: "update-signers", withExtension: nil) == nil ? "null" : (readFile("auto-update") == "off" ? "false" : "true")
    let statusJSON = (try? JSONSerialization.data(withJSONObject: [updating ?? ""], options: [])).flatMap { String(data: $0, encoding: .utf8) }.map { String($0.dropFirst().dropLast()) } ?? "\"\""
    web.evaluateJavaScript("window.appState && window.appState({login: \(SMAppService.mainApp.status == .enabled), version: \(version), checked: \(Int(lastChecked * 1000)), update: \(newer), status: \(statusJSON), auto: \(autoJSON)})", completionHandler: nil)
  }

  /// Unpair on the server, forget the session, stop starting at login, move the app to the Trash (it can be put back), quit.
  /// Bỏ ghép trên máy chủ, quên phiên, thôi tự chạy khi đăng nhập, đưa app vào Thùng rác (khôi phục được), thoát.
  @MainActor func uninstall() async {
    let token = readFile("session")
    if !token.isEmpty { _ = await callWithOrigin("POST", N.unpair, cookie: N.session + "=" + token) }
    try? await SMAppService.mainApp.unregister()
    try? FileManager.default.removeItem(at: dataDir)
    try? FileManager.default.trashItem(at: bundle.bundleURL, resultingItemURL: nil)
    NSApp.terminate(nil)
  }

  /// window.confirm in the panel, shown as a normal macOS question.
  /// window.confirm trong khung, hiện thành hộp hỏi bình thường của macOS.
  func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
    let alert = NSAlert()
    alert.messageText = message
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: tx("Cancel"))
    NSApp.activate(ignoringOtherApps: true)
    completionHandler(alert.runModal() == .alertFirstButtonReturn)
  }

  @objc func clicked() {
    if staffMode { return showStaffMenu() }
    if NSApp.currentEvent?.type == .rightMouseUp { return showMenu() }
    if popover.isShown { return popover.performClose(nil) }
    Task { await openPanel() }
  }

  func showMenu() {
    let menu = NSMenu()
    if let text = updating {
      menu.addItem(withTitle: text, action: nil, keyEquivalent: "").isEnabled = false
      menu.addItem(.separator())
    } else if let u = update {
      menu.addItem(withTitle: tx("Update to version {v}", ["v": u.version]), action: #selector(openUpdate), keyEquivalent: "").target = self
      menu.addItem(.separator())
    }
    if !server.isEmpty { menu.addItem(withTitle: tx("Open board"), action: #selector(openBoard), keyEquivalent: "").target = self }
    // AI Worker Viewer, only where it is installed (AI-Worker.pkg built with the Viewer): the admin controls staff computers from it
    // AI Worker Viewer, chỉ khi đã cài (AI-Worker.pkg dựng kèm Viewer): quản trị điều khiển máy nhân viên từ đó
    if let viewer = NSWorkspace.shared.urlForApplication(withBundleIdentifier: viewerBundleID) {
      let open = menu.addItem(withTitle: tx("Open AI Worker Viewer"), action: #selector(openViewer(_:)), keyEquivalent: "")
      open.target = self
      open.representedObject = viewer
    }
    addTunnelItems(menu)
    let login = menu.addItem(withTitle: tx("Start at login"), action: #selector(toggleLogin), keyEquivalent: "")
    login.target = self
    login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    menu.addItem(.separator())
    menu.addItem(withTitle: tx("Quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    item.menu = menu
    item.button?.performClick(nil)
    item.menu = nil
  }
  /// A Viewer built before its `--mcp` bridge was kept out of LaunchServices shows up as a running copy, one per Claude
  /// session, with no window; a plain open activates one of those and macOS says "is not open anymore". So: bring the
  /// Viewer the admin has open to the front, and when only bridges run, start a new copy.
  /// Viewer dựng trước khi cầu `--mcp` được tách khỏi LaunchServices hiện như một bản app đang chạy, mỗi phiên Claude một
  /// bản, không có cửa sổ; mở kiểu thường sẽ kích hoạt một bản đó và macOS báo "is not open anymore". Nên: đưa Viewer quản
  /// trị đang mở lên trước, và khi chỉ có các cầu đang chạy thì mở một bản mới.
  @objc func openViewer(_ sender: NSMenuItem) {
    guard let url = sender.representedObject as? URL else { return }
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: viewerBundleID)
    if let open = running.first(where: { processArgs($0.processIdentifier).dropFirst().first != "--mcp" }) {
      open.activate(options: [.activateAllWindows])
      return
    }
    let config = NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance = !running.isEmpty
    NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
  }
  /// Tunnel (the tunnel to the board server), only on a Mac where its background service is installed: a switch, and one line saying how it is.
  /// Tunnel (đường hầm tới máy chủ bảng), chỉ trên máy Mac đã cài dịch vụ nền của nó: một công tắc, và một dòng cho biết tình trạng.
  func addTunnelItems(_ menu: NSMenu) {
    guard FileManager.default.fileExists(atPath: tunnelSocket) else { return }
    let st = tunnelAsk("status")
    // not joined to the server yet: give the public key out, take the server's lines in
    // chưa nối với máy chủ: đưa khoá công khai ra, nhận các dòng của máy chủ vào
    if let st, st["configured"] as? Bool == false {
      menu.addItem(withTitle: tx("Tunnel: not set up"), action: nil, keyEquivalent: "").isEnabled = false
      menu.addItem(withTitle: tx("Enter Tunnel code"), action: #selector(enterTunnelCode), keyEquivalent: "").target = self
      // joining by hand (a server where tunnel-server.sh adds each computer, docs/INSTALL.md) only with Option held: the invite is the usual way
      // nối bằng tay (máy chủ mà tunnel-server.sh thêm từng máy, docs/INSTALL.vi.md) chỉ khi giữ Option: mã mời là cách thường dùng
      if NSEvent.modifierFlags.contains(.option) {
        menu.addItem(withTitle: tx("Copy public key"), action: #selector(copyTunnelKey), keyEquivalent: "").target = self
        menu.addItem(withTitle: tx("Paste server settings"), action: #selector(pasteTunnelSettings), keyEquivalent: "").target = self
      }
      menu.addItem(.separator())
      return
    }
    let on = st?["on"] as? Bool ?? false
    let toggle = menu.addItem(withTitle: tx("Tunnel"), action: #selector(toggleTunnel), keyEquivalent: "")
    toggle.target = self
    toggle.state = on ? .on : .off
    if st == nil { toggle.isEnabled = false }
    let line = tunnelLine(st)
    if !line.isEmpty { menu.addItem(withTitle: line, action: nil, keyEquivalent: "").isEnabled = false }
    menu.addItem(.separator())
  }
  /// The line under Tunnel: how it is, when it last reached the server, or why it is off.
  /// Dòng dưới Tunnel: tình trạng, lần gần nhất tới được máy chủ, hay vì sao nó tắt.
  func tunnelLine(_ st: [String: Any]?) -> String {
    let on = st?["on"] as? Bool ?? false
    if st == nil {
      return tx("The tunnel service on this Mac is not responding. Install AI-Worker-tunnel.pkg again if it keeps happening.")
    } else if let err = st?["error"] as? String, !err.isEmpty {
      // the service speaks English (it runs as root, with no person's language); its fixed sentences are in vi.json
      // dịch vụ nói tiếng Anh (chạy bằng root, không có ngôn ngữ của ai); các câu cố định của nó nằm trong vi.json
      return tx(err)
    } else if !on, let why = tunnelStoppedLine(st) {
      return why
    } else if on {
      let hs = st?["handshake"] as? Double ?? 0
      return Date().timeIntervalSince1970 - hs < 180
        ? tx("Connected at {t}", ["t": DateFormatter.localizedString(from: Date(timeIntervalSince1970: hs), dateStyle: .none, timeStyle: .short)])
        : tx("Connecting…")
    }
    return ""
  }
  /// The service turned the tunnel off by itself because the server stopped answering (packaging/tunnel/serve.go): say so, and when.
  /// Dịch vụ tự tắt đường hầm vì máy chủ không trả lời nữa (packaging/tunnel/serve.go): nói rõ điều đó, và lúc nào.
  func tunnelStoppedLine(_ st: [String: Any]?) -> String? {
    guard st?["stopped"] as? String == "no-handshake", let at = st?["stoppedAt"] as? Double else { return nil }
    return tx("Turned off by itself at {t}: lost the connection to the server",
              ["t": DateFormatter.localizedString(from: Date(timeIntervalSince1970: at), dateStyle: .none, timeStyle: .short)])
  }
  /// Asked at each round: one notification for each time the service turned the tunnel off by itself.
  /// Hỏi ở mỗi lượt: một thông báo cho mỗi lần dịch vụ tự tắt đường hầm.
  func checkTunnelStopped() {
    guard FileManager.default.fileExists(atPath: tunnelSocket) else { return }
    DispatchQueue.global().async {
      let st = tunnelAsk("status")
      guard let line = self.tunnelStoppedLine(st), let at = st?["stoppedAt"] as? Double else { return }
      DispatchQueue.main.async {
        if readFile("tunnel-stopped-notified") == String(Int(at)) { return }
        writePrivate("tunnel-stopped-notified", String(Int(at)))
        self.notify(tx("Tunnel turned off"), line, id: "tunnel")
      }
    }
  }
  @objc func toggleTunnel() {
    let want = tunnelAsk("status")?["on"] as? Bool == true ? "off" : "on"
    DispatchQueue.global().async {
      let st = tunnelAsk(want)
      if want == "on", let err = st?["error"] as? String, !err.isEmpty {
        DispatchQueue.main.async { self.notify(tx("Tunnel"), tx(err), id: "tunnel") }
      }
    }
  }
  /// Staff only: turns Tunnel back on; never off (packaging/tunnel/serve.go staffMay).
  /// Chỉ cho nhân viên: bật lại Tunnel; không bao giờ tắt (packaging/tunnel/serve.go staffMay).
  @objc func turnTunnelOn() {
    DispatchQueue.global().async {
      let st = tunnelAsk("on")
      if let err = st?["error"] as? String, !err.isEmpty {
        DispatchQueue.main.async { self.notify(tx("Tunnel"), tx(err), id: "tunnel") }
      }
    }
  }
  /// Joins Tunnel with an invite: aiw-tunnel enroll sends only the public key with it and takes the server's answer.
  /// The code goes on the program's input, never on its command line.
  /// Vào Tunnel bằng mã mời: aiw-tunnel enroll chỉ gửi khoá công khai kèm mã và nhận câu trả lời của máy chủ.
  /// Mã đi vào đầu vào của chương trình, không bao giờ nằm trên dòng lệnh.
  func joinTunnel(_ code: String) {
    let tool = "/Library/Application Support/AI Worker Tunnel/aiw-tunnel"
    guard !server.isEmpty, FileManager.default.isExecutableFile(atPath: tool),
          code.range(of: "^[A-Za-z0-9_-]{16,64}$", options: .regularExpression) != nil else {
      return notify(tx("Tunnel"), tx("Install AI-Worker-tunnel.pkg on this Mac (Admin page), then make a new invite."), id: "tunnel")
    }
    let board = server
    DispatchQueue.global().async {
      let p = Process(), input = Pipe(), errors = Pipe()
      p.executableURL = URL(fileURLWithPath: tool)
      p.arguments = ["enroll", board]
      p.standardInput = input
      p.standardOutput = FileHandle.nullDevice
      p.standardError = errors
      var ok = false, why = ""
      if (try? p.run()) != nil {
        input.fileHandleForWriting.write(Data(code.utf8))
        try? input.fileHandleForWriting.close()
        p.waitUntilExit()
        ok = p.terminationStatus == 0
        why = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if why.hasPrefix("Error: ") { why = tx(String(why.dropFirst(7))) }
      }
      DispatchQueue.main.async {
        self.notify(tx("Tunnel"), ok ? tx("Tunnel is on for this computer: the Admin page opens from outside the office.") : why.isEmpty ? tx("The tunnel service on this Mac is not responding. Install AI-Worker-tunnel.pkg again if it keeps happening.") : why, id: "tunnel")
      }
    }
  }
  @objc func enterTunnelCode() {
    let alert = NSAlert()
    alert.messageText = tx("Enter Tunnel code")
    alert.informativeText = tx("Paste the code from Tunnel on the Admin page.")
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
    field.stringValue = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    alert.accessoryView = field
    alert.addButton(withTitle: tx("Connect"))
    alert.addButton(withTitle: tx("Cancel"))
    NSApp.activate(ignoringOtherApps: true)
    if alert.runModal() == .alertFirstButtonReturn { joinTunnel(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) }
  }
  @objc func copyTunnelKey() {
    guard let key = tunnelAsk("pubkey")?["publicKey"] as? String, key.count == 44 else {
      return notify(tx("Tunnel"), tx("The tunnel service on this Mac is not responding. Install AI-Worker-tunnel.pkg again if it keeps happening."), id: "tunnel")
    }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(key, forType: .string)
    notify(tx("Public key copied"), tx("On the server, paste it into tunnel-server.sh --add <name> <IP> --key, then copy the Address line and the [Peer] block it prints"), id: "tunnel")
  }
  @objc func pasteTunnelSettings() {
    let text = NSPasteboard.general.string(forType: .string) ?? ""
    guard let st = tunnelAsk("setup", body: text) else { return notify(tx("Tunnel"), tx("The tunnel service on this Mac is not responding. Install AI-Worker-tunnel.pkg again if it keeps happening."), id: "tunnel") }
    if let err = st["error"] as? String, !err.isEmpty { return notify(tx("Tunnel"), tx(err), id: "tunnel") }
    notify(tx("Tunnel"), tx("Set up. Turn it on from this menu."), id: "tunnel")
  }
  @objc func openBoard() { if let u = URL(string: server + N.board) { NSWorkspace.shared.open(u) } }
  @objc func toggleLogin() {
    if SMAppService.mainApp.status == .enabled { try? SMAppService.mainApp.unregister() } else { try? SMAppService.mainApp.register() }
  }

  /// Opens the panel at once with "Connecting…", then loads its page. retry: a new try after the page failed, only while the panel is open.
  /// Mở khung ngay với "Đang kết nối…", rồi tải trang. retry: thử lại sau khi trang lỗi, chỉ khi khung còn mở.
  @MainActor func openPanel(retry: Bool = false) async {
    guard let button = item.button else { return }
    if retry { guard popover.isShown else { return } } else { retries = 0; freshTried = false }
    loading.isHidden = false
    if !popover.isShown {
      popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
      popover.contentViewController?.view.window?.makeKey()
    }
    // paired a moment ago from this form: ask the server first, or the panel would show the empty form again until the next minute
    // vừa ghép từ chính khung này: hỏi máy chủ trước, không thì khung lại hiện ô trống cho tới phút sau
    if state == .pair && !retry && !readFile("pending").isEmpty {
      await pairing()
      if state != .pair { return }
    }
    var target = ""
    if state == .pair, pairCode.range(of: "^[0-9]{8}$", options: .regularExpression) != nil {
      target = "\(server)\(N.pair)#c=\(pairCode)"
    } else if state == .ok || state == .long {
      let token = readFile("session")
      // a one-time code lets the panel take this computer's session; the code dies once used
      // mã dùng một lần để khung nhận phiên của máy này; dùng xong là hết
      // the code goes into the address only when it looks like one the server issues
      // mã chỉ vào địa chỉ khi đúng dạng máy chủ cấp
      let r = await call("POST", N.handoff, cookie: N.session + "=" + token)
      // the board says the session is gone (unpaired from Telegram or /admin): check now and show the sign-in form, not the board
      // bảng báo phiên đã mất (bỏ ghép từ Telegram hay /admin): hỏi lại ngay và hiện màn đăng nhập, không mở bảng
      if let r = r, (r.status == 401 || r.status == 403) && r.json["error"] != nil {
        await refresh()
        if state == .pair { return await openPanel(retry: true) }
      }
      if let r = r, let code = r.json[N.code] as? String ?? r.json["code"] as? String,
         code.range(of: "^[A-Za-z0-9_-]{8,128}$", options: .regularExpression) != nil {
        target = "\(server)\(N.mini)?h=\(code)"
      } else {
        target = server + N.mini
      }
    }
    if target.isEmpty || server.isEmpty {
      let text = server.isEmpty ? "Not set up: run the installer again" : state == .blocked ? blockedMessage : "Cannot reach the server"
      showMessage(text)
    } else if let u = URL(string: target) {
      // closed while the server was asked for the code: nothing to load
      // khung đã đóng trong lúc hỏi mã máy chủ: không tải gì
      guard popover.isShown else { return }
      showingMessage = false
      web.load(URLRequest(url: u))
    }
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    loading.isHidden = true
  }
  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { pageFailed(error) }
  func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { pageFailed(error) }
  /// The page process stopped (memory, a crash): the page is loaded again if the panel is open, else at the next click.
  /// Tiến trình vẽ trang dừng (thiếu bộ nhớ, lỗi): tải lại trang nếu khung đang mở, không thì ở lần bấm sau.
  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    if popover.isShown { Task { await openPanel(retry: true) } }
  }

  /// A page that did not load keeps "Connecting…" and is tried again every 2 seconds, 4 times, each time with a new one-time
  /// code; after that the panel says the server cannot be reached. A load the panel itself cancelled (a link sent to the browser)
  /// is not a failure.
  /// Trang không tải được thì giữ "Đang kết nối…" và thử lại mỗi 2 giây, 4 lần, mỗi lần một mã dùng một lần mới; sau đó khung báo
  /// không tới được máy chủ. Lần tải do chính khung huỷ (đường dẫn mở bằng trình duyệt) không tính là lỗi.
  func pageFailed(_ error: Error) {
    let e = error as NSError
    if (e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled) || (e.domain == "WebKitErrorDomain" && e.code == 102) { return }
    guard popover.isShown else { return }
    if retries < 4 {
      retries += 1
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Task { await self.openPanel(retry: true) } }
      return
    }
    showMessage("Cannot reach the server")
  }

  // MARK: one round every minute
  // MARK: mỗi phút một lượt

  @MainActor func refresh() async {
    guard !server.isEmpty else { state = .setup; return draw() }
    let token = readFile("session")
    if token.isEmpty { return await pairing() }
    guard let r = await call("GET", N.state, cookie: N.session + "=" + token) else { state = .off; return draw() }
    // only the board itself, which answers with an error in JSON, can say the session is gone; a 403 page from the proxy in front of it
    // means this network may not reach the board, and the session is kept for when the computer is back on one that may
    // chỉ chính bảng, trả lời bằng một lỗi dạng JSON, mới nói được phiên đã mất; trang 403 của proxy đứng trước nó nghĩa là mạng này
    // không được tới bảng, và phiên được giữ cho lúc máy về lại mạng được phép
    if (r.status == 401 || r.status == 403) && r.json["error"] != nil {
      removeFile("session")
      return await pairing()
    }
    if r.status == 403 { state = .blocked; return draw() }
    guard r.status == 200 else { state = .off; return draw() }
    // an invite an admin made for this computer on /admin: the tunnel service joins with it by itself
    // mã mời quản trị tạo cho máy này trên /admin: dịch vụ đường hầm tự dùng nó để vào
    if let invite = r.json["tunnelInvite"] as? String { joinTunnel(invite) }
    checkTunnelStopped()
    let waiting = r.json[N.waiting] as? [[String: Any]] ?? []
    let notify = r.json[N.notify] as? Bool ?? true
    let minutes = r.json[N.notifyMinutes] as? Int ?? 10
    let now = Date().timeIntervalSince1970 * 1000
    var long = false
    var current = Set<String>()
    for p in waiting {
      guard let since = p[N.since] as? Double else { continue }
      let name = p[N.name] as? String ?? "?"
      let key = "\(name)|\(Int(since))"
      current.insert(key)
      let waited = Int((now - since) / 60000)
      if waited >= minutes {
        long = true
        if notify && !notified.contains(key) {
          notified.insert(key)
          // the window is open: the person already sees the list, so no notification on top of it
          // khung đang mở: người dùng đã thấy danh sách, khỏi bật thông báo đè lên
          if popover.isShown { continue }
          let content = UNMutableNotificationContent()
          content.title = tx("Waiting for an answer")
          content.body = tx("{name} has waited {n} minutes", ["name": name, "n": String(waited)])
          if let badge = avatarFile(name) { content.attachments = [badge] }
          try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: key, content: content, trigger: nil))
        }
      }
    }
    notified.formIntersection(current)
    checkUpdate(r.json[N.apps] as? [String: Any] ?? [:])
    lastChecked = Date().timeIntervalSince1970
    count = waiting.count
    state = long ? .long : .ok
    draw()
  }

  /// Ask for a pairing code, or check whether the code asked for before has been approved.
  /// Xin mã ghép, hoặc hỏi mã đã xin trước đó được duyệt chưa.
  @MainActor func pairing() async {
    let pending = readFile("pending")
    if !pending.isEmpty, let data = pending.data(using: .utf8), let p = try? JSONSerialization.jsonObject(with: data) as? [String: String],
       let key = p["key"], let code = p["code"] {
      if let r = await call("POST", N.poll, cookie: N.pending + "=" + key), r.status == 200 {
        if r.json[N.status] as? String == N.done, let token = r.cookies[N.session], !token.isEmpty {
          writePrivate("session", token)
          removeFile("pending")
          let open = popover.isShown
          await refresh()
          if open && (state == .ok || state == .long) { await openPanel() }
          return
        }
        if r.json[N.status] as? String == N.waitingStatus { pairCode = code; state = .pair; return draw() }
      }
      removeFile("pending")
    }
    guard let r = await call("POST", N.requestCode, headers: ["X-Machine": machineHash()]), r.status == 200, let code = r.json[N.code] as? String, let key = r.cookies[N.pending] else {
      state = .off
      return draw()
    }
    if let data = try? JSONSerialization.data(withJSONObject: ["key": key, "code": code]), let text = String(data: data, encoding: .utf8) { writePrivate("pending", text) }
    pairCode = code
    state = .pair
    draw()
  }

  /// The server says which Mac app it hands out; a newer one shows in the menu, and one notification says so once per version.
  /// The path must be one of this server's own download paths, so a reply cannot send the person anywhere else.
  /// Máy chủ cho biết app Mac nó đang phát; bản mới hơn hiện trong menu, và một thông báo nói điều đó một lần cho mỗi bản.
  /// Đường tải phải là đường tải của chính máy chủ này, nên câu trả lời không đưa người dùng đi nơi khác được.
  @MainActor func checkUpdate(_ apps: [String: Any]) {
    guard let mac = apps["mac"] as? [String: Any], let version = mac["version"] as? String, let path = mac["path"] as? String,
          path.range(of: "^/menubar/install-mac\\.(dmg|zip)$", options: .regularExpression) != nil,
          isNewer(version, than: config?.version ?? "") else { update = nil; return }
    update = (version, path, mac["auto"] as? Bool == true)
    // the server has a signed package, this app can replace itself and the person left the switch on: update now, quietly,
    // showing only the progress. The switch only decides this; Update in the menu still installs in place when it is off
    // máy chủ có gói có chữ ký, app này tự thay được và người dùng để công tắc bật: cập nhật ngay, lặng lẽ, chỉ hiện tiến trình.
    // Công tắc chỉ quyết việc này; công tắc tắt thì Update trong menu vẫn cài tại chỗ
    let auto = mac["auto"] as? Bool == true && canUpdateItself() && readFile("auto-update") != "off"
    if auto && updating == nil && readFile("update-failed") != version {
      notify(tx("A new version of {name} is ready", ["name": appName]), tx("Updating to version {v}…", ["v": version]), id: "update-" + version)
      Task { await updateItself(to: version) }
      return
    }
    if readFile("update-notified") == version { return }
    writePrivate("update-notified", version)
    notify(tx("A new version of {name} is ready", ["name": appName]), tx("Open the icon's menu and choose Update to version {v}", ["v": version]), id: "update-" + version)
  }
  func notify(_ title: String, _ body: String, id: String) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    Task { try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil)) }
  }
  /// The menu line: update in place when the server has a signed package and the app can replace itself, whatever the
  /// automatic-update switch says (the person asked for it); else open the board's download (an admin's browser).
  /// Dòng trong menu: cài tại chỗ khi máy chủ có gói có chữ ký và app tự thay được, dù công tắc tự cập nhật đang thế nào
  /// (chính người dùng đã bấm); không thì mở chỗ tải trên bảng (trình duyệt của quản trị).
  @objc func openUpdate() {
    guard let u = update else { return }
    if u.signed && canUpdateItself() && updating == nil {
      removeFile("update-failed")
      Task { await updateItself(to: u.version) }
    } else if !staffMode, let url = URL(string: server + u.path) {
      NSWorkspace.shared.open(url)
    }
  }

  // MARK: updating itself
  // MARK: tự cập nhật

  /// What the update is doing, for the menu and the Settings tab: "Downloading version 1.3… 40%", "Installing…"; nil when idle.
  /// Việc cập nhật đang làm, cho menu và thẻ Cài đặt: "Đang tải bản 1.3… 40%", "Đang cài…"; nil khi rảnh.
  var updating: String?

  /// The app replaces itself only from a folder it may write, not from a copy macOS runs from a hidden place (App Translocation),
  /// and only when it carries the public key the manifest must be signed with. Whether it may, not whether it should: the
  /// automatic-update switch is read where the app would update on its own (checkUpdate), never here.
  /// App chỉ tự thay khi nằm trong thư mục ghi được, không phải bản macOS chạy từ chỗ ẩn (App Translocation),
  /// và chỉ khi có khoá công khai mà bản kê phải được ký bằng. Đây là làm được hay không, không phải có nên làm: công tắc tự
  /// cập nhật được đọc ở chỗ app tự cập nhật (checkUpdate), không bao giờ ở đây.
  func canUpdateItself() -> Bool {
    let path = bundle.bundleURL.path
    return !path.contains("/AppTranslocation/") && bundle.url(forResource: "update-signers", withExtension: nil) != nil
      && FileManager.default.isWritableFile(atPath: bundle.bundleURL.deletingLastPathComponent().path)
  }

  @MainActor func setUpdating(_ text: String?) {
    updating = text
    sendState()
  }

  /// Fetch the signed manifest, check its signature with the key inside this app, fetch the package with a one-time ticket,
  /// check its size and sha256, unpack it next to this app, check it is the same app (bundle id, server, signature intact) and newer,
  /// then hand over to a small script that swaps the two once this app has quit, opens the new one, and puts the old one back
  /// if the new one does not start within 30 seconds.
  /// Lấy bản kê có chữ ký, kiểm chữ ký bằng khoá trong app này, lấy gói bằng vé dùng một lần, kiểm cỡ và sha256, giải nén cạnh app này,
  /// kiểm đúng là app này (bundle id, máy chủ, chữ ký còn nguyên) và mới hơn, rồi giao cho một script nhỏ đổi chỗ hai bản khi app này đã thoát,
  /// mở bản mới, và trả bản cũ về nếu bản mới không chạy được trong 30 giây.
  @MainActor func updateItself(to version: String) async {
    let failed = { (why: String) in
      self.writePrivateFailed(version)
      self.setUpdating(nil)
      self.notify(tx("Could not update to version {v}", ["v": version]), tx("Still on version {v}: {why}", ["v": config?.version ?? "?", "why": why]), id: "update-failed-" + version)
    }
    setUpdating(tx("Checking version {v}…", ["v": version]))
    let token = readFile("session")
    let cookie = N.session + "=" + token
    // a staff Mac has no manager's sign-in: it asks with this computer's own key instead, and needs no ticket
    // máy Mac nhân viên không có phiên đăng nhập của quản lý: hỏi bằng khoá riêng của máy này, và không cần vé
    let staffKey = staffMode ? deviceKey() : ""
    if staffMode && staffKey.isEmpty { return failed(tx("This computer has no key of its own from the team server yet.")) }
    let asked = staffMode ? await call("GET", "/app/staff/mac", headers: ["Authorization": "Bearer " + staffKey]) : await call("GET", "/mini/app/mac", cookie: cookie)
    guard let m = asked, m.status == 200,
          let manifestText = m.json["manifest"] as? String, let signature = m.json["signature"] as? String else { return failed(tx("Cannot reach the server")) }
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("aiw-update-" + UUID().uuidString, isDirectory: true)
    try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: tmp) }
    let manifestFile = tmp.appendingPathComponent("manifest"), sigFile = tmp.appendingPathComponent("manifest.sig")
    guard (try? Data(manifestText.utf8).write(to: manifestFile)) != nil, (try? Data(signature.utf8).write(to: sigFile)) != nil,
          let signers = bundle.url(forResource: "update-signers", withExtension: nil),
          run("/usr/bin/ssh-keygen", ["-Y", "verify", "-f", signers.path, "-I", "ai-worker-mac", "-n", "ai-worker-app", "-s", sigFile.path], input: manifestFile) == 0
    else { return failed(tx("the update is not signed with this app's key")) }
    var fields: [String: String] = [:]
    for line in manifestText.split(separator: "\n") {
      let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
      if parts.count == 2 { fields[parts[0]] = parts[1] }
    }
    let mine = config?.version ?? ""
    guard fields["app"] == "ai-worker-menubar-mac", let v = fields["version"], v == version, isNewer(v, than: mine),
          fields["bundle"] == bundle.bundleIdentifier, let size = Int(fields["size"] ?? ""), size > 0, size < 50_000_000,
          let sha = fields["sha256"], sha.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil
    else { return failed(tx("the update is for another app or is not newer")) }
    var ticket = ""
    if !staffMode {
      guard let t = await call("POST", "/mini/app/ticket", cookie: cookie, origin: server), t.status == 200, let issued = t.json["ticket"] as? String
      else { return failed(tx("Cannot reach the server")) }
      ticket = issued
    }
    // the package, read in pieces so the menu can show how far it is
    // gói, đọc từng phần để menu hiện đã tới đâu
    guard let url = URL(string: server + (staffMode ? "/app/staff/mac/package" : "/mini/app/mac/package")) else { return failed("url") }
    var req = URLRequest(url: url)
    if staffMode {
      req.setValue("Bearer " + staffKey, forHTTPHeaderField: "Authorization")
    } else {
      req.setValue(cookie, forHTTPHeaderField: "Cookie")
      req.setValue(ticket, forHTTPHeaderField: "X-Ticket")
    }
    req.timeoutInterval = 60
    var data = Data()
    do {
      let (bytes, resp) = try await http.bytes(for: req)
      guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return failed(tx("Cannot reach the server")) }
      var last = -1
      for try await byte in bytes {
        data.append(byte)
        if data.count > size { break }
        let pct = data.count * 100 / size
        if pct / 5 != last { last = pct / 5; setUpdating(tx("Downloading version {v}… {p}%", ["v": version, "p": String(pct)])) }
      }
    } catch { return failed(tx("Cannot reach the server")) }
    let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    guard data.count == size, digest == sha else { return failed(tx("the download is damaged")) }
    setUpdating(tx("Installing version {v}…", ["v": version]))
    // unpacked next to this app, so the swap is a rename on the same disk
    // giải nén cạnh app này, để đổi chỗ chỉ là đổi tên trên cùng ổ đĩa
    let zip = tmp.appendingPathComponent("app.zip")
    let parent = bundle.bundleURL.deletingLastPathComponent()
    let staging = parent.appendingPathComponent("." + bundle.bundleURL.lastPathComponent + ".update", isDirectory: true)
    try? FileManager.default.removeItem(at: staging)
    guard (try? data.write(to: zip)) != nil, run("/usr/bin/ditto", ["-x", "-k", zip.path, staging.path]) == 0,
          let found = try? FileManager.default.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil).first(where: { $0.pathExtension == "app" }),
          let newBundle = Bundle(url: found), newBundle.bundleIdentifier == bundle.bundleIdentifier,
          let cfgURL = newBundle.url(forResource: "config", withExtension: "json"), let cfgData = try? Data(contentsOf: cfgURL),
          let cfg = try? JSONDecoder().decode(Config.self, from: cfgData), cfg.server == config?.server, cfg.version == version,
          run("/usr/bin/codesign", ["--verify", "--strict", found.path]) == 0
    else { try? FileManager.default.removeItem(at: staging); return failed(tx("the update is for another app or is not newer")) }
    _ = run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", found.path])
    // the script outlives this app: it waits for it to quit, swaps, opens the new one, and puts the old one back if it does not start
    // script sống lâu hơn app này: chờ app thoát, đổi chỗ, mở bản mới, và trả bản cũ về nếu bản mới không chạy
    let script = tmp.deletingLastPathComponent().appendingPathComponent("aiw-swap-" + UUID().uuidString + ".sh")
    // a backup left by an earlier update can be owned by root (the app came from the .pkg) and cannot be removed: the script never
    // reuses its name, or mv would move the app inside it and every update would fail
    // bản dự phòng của lần cập nhật trước có thể thuộc root (app cài từ .pkg) và không xoá được: script không dùng lại tên đó, kẻo mv
    // chuyển app vào bên trong nó và lần cập nhật nào cũng hỏng
    let body = """
    #!/bin/sh
    PID="$1"; OLD="$2"; NEW="$3"; DATA="$4"; VER="$5"; STAGE="$6"
    while kill -0 "$PID" 2>/dev/null; do sleep 0.2; done
    rm -rf "$OLD.update-old" 2>/dev/null
    BAK="$OLD.update-old"
    [ -e "$BAK" ] && BAK="$OLD.update-old-$$"
    mv "$OLD" "$BAK" || { rm -rf "$STAGE"; echo "$VER" > "$DATA/update-failed"; open "$OLD"; exit 1; }
    if ! mv "$NEW" "$OLD"; then mv "$BAK" "$OLD"; rm -rf "$STAGE"; echo "$VER" > "$DATA/update-failed"; open "$OLD"; exit 1; fi
    rm -rf "$STAGE"
    rm -f "$DATA/update-ok"
    open "$OLD"
    i=0
    while [ $i -lt 60 ]; do
      if [ "$(cat "$DATA/update-ok" 2>/dev/null)" = "$VER" ]; then rm -rf "$BAK"; rm -f "$0"; exit 0; fi
      sleep 0.5; i=$((i+1))
    done
    pkill -f "$OLD/Contents/MacOS/MenuBar"
    sleep 1
    rm -rf "$OLD"; mv "$BAK" "$OLD"; echo "$VER" > "$DATA/update-failed"; open "$OLD"; rm -f "$0"
    """
    guard (try? Data(body.utf8).write(to: script)) != nil else { return failed("script") }
    writePrivate("update-from", mine)
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = [script.path, String(ProcessInfo.processInfo.processIdentifier), bundle.bundleURL.path, found.path, dataDir.path, version, staging.path]
    guard (try? p.run()) != nil else { return failed("script") }
    NSApp.terminate(nil)
  }
  func writePrivateFailed(_ version: String) { writePrivate("update-failed", version) }

  /// Runs a system tool and returns its exit code (-1 when it could not start), with a file as its input when given.
  /// Chạy một công cụ hệ thống và trả mã thoát (-1 khi không chạy được), lấy một file làm đầu vào khi có.
  func run(_ tool: String, _ args: [String], input: URL? = nil) -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: tool)
    p.arguments = args
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    if let input, let h = try? FileHandle(forReadingFrom: input) { p.standardInput = h }
    guard (try? p.run()) != nil else { return -1 }
    p.waitUntilExit()
    return p.terminationStatus
  }

  /// After an update: the new app says it started (the swap script waits for this), and tells the person; after a failed one, says so.
  /// Sau khi cập nhật: app mới báo đã chạy (script đổi chỗ chờ điều này), và báo người dùng; sau lần hỏng thì nói ra.
  func afterUpdate() {
    let mine = config?.version ?? ""
    writePrivate("update-ok", mine)
    let from = readFile("update-from")
    if !from.isEmpty && from != mine {
      removeFile("update-from")
      removeFile("update-failed")
      notify(tx("{name} is now version {v}", ["name": appName, "v": mine]), tx("Updated from version {old}", ["old": from]), id: "updated-" + mine)
    } else if !from.isEmpty {
      removeFile("update-from")
      let v = readFile("update-failed")
      if !v.isEmpty { notify(tx("Could not update to version {v}", ["v": v]), tx("Still on version {v}: {why}", ["v": mine, "why": tx("the new version did not start")]), id: "update-failed-" + v) }
    }
  }

  // MARK: staff mode
  // MARK: chế độ nhân viên

  /// Staff mode starts with only the icon: it asks the server nothing, except for a new app.
  /// It updates itself with this computer's own key (/app/staff/mac), as a staff computer has no manager's sign-in for /mini/app/mac.
  /// Chế độ nhân viên chỉ khởi động biểu tượng: không hỏi máy chủ gì, trừ việc hỏi app mới.
  /// Nó tự cập nhật bằng khoá riêng của máy này (/app/staff/mac), vì máy nhân viên không có phiên đăng nhập của quản lý cho /mini/app/mac.
  func startStaff() {
    item.button?.target = self
    item.button?.action = #selector(clicked)
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    if readFile("login-set").isEmpty {
      try? SMAppService.mainApp.register()
      writePrivate("login-set", "1")
    }
    // confirms a swap the update script is waiting for, else it puts the old app back
    // xác nhận lần đổi bản mà script cập nhật đang chờ, nếu không nó trả bản cũ về
    afterUpdate()
    draw()
    // a new app from the team server: a minute after start, then every six hours
    // app mới từ máy chủ nhóm: một phút sau khi mở, rồi sáu giờ một lần
    DispatchQueue.main.asyncAfter(deadline: .now() + 60) { Task { await self.checkStaffUpdate() } }
    timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in Task { await self?.checkStaffUpdate() } }
    if FileManager.default.fileExists(atPath: tunnelSocket) {
      doorTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.watchDoor() }
    }
  }

  /// Asks the team server with this computer's own key which app it hands out; a newer one installs by itself (the signature is
  /// checked in updateItself), and stays in the menu if that fails. Says nothing when the server cannot be reached.
  /// Hỏi máy chủ nhóm bằng khoá riêng của máy này xem nó đang phát app nào; bản mới hơn tự cài (chữ ký được kiểm trong updateItself),
  /// và nằm lại trong menu nếu cài hỏng. Không báo gì khi không tới được máy chủ.
  @MainActor func checkStaffUpdate() async {
    let key = deviceKey()
    guard !server.isEmpty, !key.isEmpty, updating == nil,
          let r = await call("GET", "/app/staff/mac", headers: ["Authorization": "Bearer " + key]), r.status == 200,
          let manifest = r.json["manifest"] as? String else { return }
    var version = ""
    for line in manifest.split(separator: "\n") where line.hasPrefix("version=") { version = String(line.dropFirst(8)) }
    guard isNewer(version, than: config?.version ?? "") else { update = nil; return }
    update = (version, "", true)
    if canUpdateItself() && readFile("update-failed") != version { await updateItself(to: version) }
  }

  /// The last time this computer's usage reached the team board, as the AI Worker plugin keeps it (hooks/send.ts, sharedLast and
  /// shareRefused), newest store first. A line for the menu; empty when the plugin has never kept one.
  /// Lần gần nhất số liệu của máy này tới được bảng nhóm, như plugin AI Worker giữ (hooks/send.ts, sharedLast và shareRefused),
  /// kho mới nhất trước. Một dòng cho menu; rỗng khi plugin chưa từng ghi.
  func lastSentLine() -> String {
    let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/plugins/store", isDirectory: true)
    let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
    var at = 0.0, refusedUntil = 0.0
    for file in files where file.lastPathComponent.hasPrefix("ai-worker_") && file.pathExtension == "json" {
      guard let data = try? Data(contentsOf: file), data.count < 5_000_000,
            let store = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
      at = max(at, ((store["sharedLast"] as? [String: Any])?["at"] as? NSNumber)?.doubleValue ?? 0)
      refusedUntil = max(refusedUntil, ((store["shareRefused"] as? [String: Any])?["until"] as? NSNumber)?.doubleValue ?? 0)
    }
    let now = Date().timeIntervalSince1970 * 1000
    if refusedUntil > now { return tx("The team board is not taking this computer's usage") }
    if at <= 0 { return tx("No usage sent yet") }
    let when = Date(timeIntervalSince1970: at / 1000)
    let f = DateFormatter()
    f.dateFormat = Calendar.current.isDateInToday(when) ? "HH:mm" : "dd/MM HH:mm"
    return tx("Usage sent at {t}", ["t": f.string(from: when)])
  }

  func showStaffMenu() {
    let menu = NSMenu()
    if let text = updating {
      menu.addItem(withTitle: text, action: nil, keyEquivalent: "").isEnabled = false
      menu.addItem(.separator())
    } else if let u = update {
      menu.addItem(withTitle: tx("Update to version {v}", ["v": u.version]), action: #selector(openUpdate), keyEquivalent: "").target = self
      menu.addItem(.separator())
    }
    menu.addItem(withTitle: tx("Open board"), action: #selector(openStaffBoard), keyEquivalent: "").target = self
    // Tunnel, when this Mac has it and it is set up: staff keep it on (packaging/tunnel/serve.go staffMay), so the item only turns it
    // back on when it is off, like the Windows tray; with a tick and no action while it is on
    // Tunnel, khi máy Mac này có nó và đã thiết lập: nhân viên giữ nó bật (packaging/tunnel/serve.go staffMay), nên mục này chỉ bật lại
    // khi nó đang tắt, như khay Windows; đang bật thì có dấu tích và không bấm được
    if FileManager.default.fileExists(atPath: tunnelSocket), let st = tunnelAsk("status"), st["configured"] as? Bool != false {
      let on = st["on"] as? Bool == true
      let toggle = menu.addItem(withTitle: tx("Tunnel"), action: on ? nil : #selector(turnTunnelOn), keyEquivalent: "")
      toggle.target = self
      toggle.state = on ? .on : .off
      let line = tunnelLine(st)
      if !line.isEmpty { menu.addItem(withTitle: line, action: nil, keyEquivalent: "").isEnabled = false }
      addDoorMenu(menu, st)
    }
    let sent = lastSentLine()
    if !sent.isEmpty { menu.addItem(withTitle: sent, action: nil, keyEquivalent: "").isEnabled = false }
    menu.addItem(.separator())
    let login = menu.addItem(withTitle: tx("Start at login"), action: #selector(toggleLogin), keyEquivalent: "")
    login.target = self
    login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    let language = menu.addItem(withTitle: tx("Language"), action: nil, keyEquivalent: "")
    let languages = NSMenu()
    let current = readFile("lang").isEmpty ? "en" : readFile("lang")
    for (code, name) in [("en", "English"), ("vi", "Tiếng Việt")] { // i18n-allow
      let choice = languages.addItem(withTitle: name, action: #selector(pickLanguage(_:)), keyEquivalent: "")
      choice.target = self
      choice.representedObject = code
      choice.state = current == code ? .on : .off
    }
    language.submenu = languages
    menu.addItem(.separator())
    menu.addItem(withTitle: tx("Quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    item.menu = menu
    item.button?.performClick(nil)
    item.menu = nil
  }

  // ---- letting admins in without asking (packaging/tunnel/viewopen.go): the Tunnel service holds the door, this app only asks it ----
  // ---- cho quản trị vào không cần hỏi (packaging/tunnel/viewopen.go): dịch vụ Tunnel giữ cửa, app này chỉ hỏi nó ----
  // the door's last known end (Unix seconds, 0 closed), whether a session was on, whether the 10-minute notice was given
  // giờ đóng cửa biết gần nhất (giây Unix, 0 là đóng), có phiên không, đã báo trước 10 phút chưa
  var doorUntil = 0.0
  var doorSession = false
  var doorWarned = false
  var doorBusy = false
  var doorTimer: Timer?

  func clockText(_ unix: Double) -> String {
    DateFormatter.localizedString(from: Date(timeIntervalSince1970: unix), dateStyle: .none, timeStyle: .short)
  }

  /// "Let admins in without asking", with its lengths: a length longer than the board allows is greyed out; 0 from the board turns the
  /// whole item off. Only when this Mac's Tunnel holds a door.
  /// "Cho quản trị vào không cần hỏi", với các thời lượng: thời lượng dài hơn mức bảng cho phép thì mờ đi; bảng trả 0 thì cả mục tắt.
  /// Chỉ khi Tunnel của máy Mac này có giữ cửa.
  func addDoorMenu(_ menu: NSMenu, _ st: [String: Any]) {
    guard let door = st["viewerOpen"] as? [String: Any] else { return }
    let until = door["until"] as? Double ?? 0, max = door["max"] as? Double ?? -1
    let item = menu.addItem(withTitle: tx("Let admins in without asking"), action: nil, keyEquivalent: "")
    item.state = until > 0 ? .on : .off
    item.isEnabled = !doorBusy
    let sub = NSMenu()
    sub.autoenablesItems = false
    if max == 0 && until == 0 {
      sub.addItem(withTitle: tx("Turned off by the admins"), action: nil, keyEquivalent: "").isEnabled = false
    } else {
      let midnight = Calendar.current.startOfDay(for: Date().addingTimeInterval(86400)).timeIntervalSince1970 - Date().timeIntervalSince1970
      for (label, arg, seconds) in [(tx("1 hour"), "3600", 3600.0), (tx("4 hours"), "14400", 14400.0), (tx("8 hours"), "28800", 28800.0),
                                    (tx("Until the end of today"), "today", midnight)] {
        let choice = sub.addItem(withTitle: label, action: #selector(pickDoor(_:)), keyEquivalent: "")
        choice.target = self
        choice.representedObject = arg
        choice.isEnabled = max < 0 || seconds <= max || arg == "today"
        // the length picked is ticked, so nobody picks it again thinking it is off (Tunnel 0.6.2 and later say which)
        // thời lượng đã chọn được tích, để không ai chọn lại vì tưởng chưa bật (Tunnel 0.6.2 trở lên báo đó là mục nào)
        choice.state = until > 0 && door["choice"] as? String == arg ? .on : .off
      }
      let off = sub.addItem(withTitle: tx("Off"), action: #selector(pickDoor(_:)), keyEquivalent: "")
      off.target = self
      off.representedObject = "off"
      off.state = until == 0 ? .on : .off
      off.isEnabled = until > 0
    }
    item.submenu = sub
    if until > 0 {
      menu.addItem(withTitle: tx("Admins can come in without asking until {t}", ["t": clockText(until)]), action: nil, keyEquivalent: "").isEnabled = false
    }
  }

  /// Asks the service in the background: it asks the board, which may take a few seconds.
  /// Hỏi dịch vụ ở nền: dịch vụ hỏi bảng, có thể mất vài giây.
  @objc func pickDoor(_ sender: NSMenuItem) {
    guard let arg = sender.representedObject as? String, !doorBusy else { return }
    doorBusy = true
    DispatchQueue.global().async {
      let st = tunnelAsk("viewer-open " + arg)
      DispatchQueue.main.async {
        self.doorBusy = false
        guard let st else {
          return self.staffAlert(tx("Tunnel is not responding"), tx("Restart the computer, then try again. If it keeps happening, ask IT."))
        }
        if let err = st["error"] as? String, !err.isEmpty { return self.staffAlert(tx("Let admins in without asking"), tx(err)) }
        let until = (st["viewerOpen"] as? [String: Any])?["until"] as? Double ?? 0
        self.doorUntil = until
        self.doorWarned = false
        if until > 0 {
          self.notify(tx("Admins can come in without asking"), tx("Admins can come in without asking until {t}", ["t": self.clockText(until)]), id: "door")
        }
      }
    }
  }

  /// Every 30 seconds: a notice 10 minutes before the end, at the end, and when a session starts while the door is open.
  /// Mỗi 30 giây: báo trước 10 phút, báo lúc hết, và báo khi một phiên bắt đầu trong lúc cửa đang mở.
  func watchDoor() {
    guard !doorBusy else { return }
    DispatchQueue.global().async {
      guard let door = tunnelAsk("status")?["viewerOpen"] as? [String: Any] else { return }
      DispatchQueue.main.async {
        let until = door["until"] as? Double ?? 0, now = Date().timeIntervalSince1970
        let session = door["session"] as? Bool ?? false
        if self.doorUntil > 0 && until == 0 {
          self.notify(tx("Admins can no longer come in without asking"), session ? tx("A session already in goes on until it ends.") : "", id: "door")
        } else if until > 0 && !self.doorWarned && until - now <= 600 {
          self.doorWarned = true
          self.notify(tx("Admins can come in without asking"), tx("In 10 minutes admins can no longer come in without asking. A session already in goes on."), id: "door")
        }
        if until > 0 && session && !self.doorSession {
          self.notify(tx("An admin is controlling this computer"), tx("Let in without asking. To end it, turn this off in the AI Worker menu."), id: "door-session")
        }
        if until != self.doorUntil { self.doorWarned = until > 0 && until - now <= 600 }
        self.doorUntil = until
        self.doorSession = session
      }
    }
  }

  @objc func pickLanguage(_ sender: NSMenuItem) {
    guard let code = sender.representedObject as? String, code == "en" || code == "vi" else { return }
    writePrivate("lang", code)
    vietnamese = loadVietnamese()
  }

  /// The page of this computer's sessions, the one /me opens in Claude: the plugin copies it next to the session files (hooks/register.tsx, WEB_DIR).
  /// Trang các phiên của máy này, trang mà /me mở trong Claude: plugin chép nó vào cạnh các file phiên (hooks/register.tsx, WEB_DIR).
  @objc func openStaffBoard() {
    let page = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/share/ai-worker/index.html")
    guard FileManager.default.fileExists(atPath: page.path) else { return staffAlert(tx("Open Claude once, then try again."), "") }
    if !NSWorkspace.shared.open(page) { staffAlert(tx("Could not open the browser."), "") }
  }

  func staffAlert(_ title: String, _ detail: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = detail
    alert.addButton(withTitle: "OK")
    NSApp.activate(ignoringOtherApps: true)
    alert.runModal()
  }

  // MARK: the icon
  // MARK: biểu tượng

  func draw() {
    guard let button = item.button else { return }
    let logo = bundle.image(forResource: "icon-black")
    logo?.size = NSSize(width: 18, height: 18)
    if staffMode {
      logo?.isTemplate = true
      button.image = logo
      button.alphaValue = 1
      button.title = ""
      button.toolTip = appName
      return
    }
    switch state {
    case .ok:
      logo?.isTemplate = true
      button.image = logo
      button.alphaValue = 1
    case .long:
      // the wait alert is painted into the logo in the board's blue
      // báo chờ lâu được tô thẳng vào logo bằng màu xanh lam của bảng
      button.image = logo.map { tint($0, NSColor(srgbRed: 26 / 255, green: 86 / 255, blue: 200 / 255, alpha: 1)) }
      button.alphaValue = 1
    case .off, .blocked, .setup:
      logo?.isTemplate = true
      button.image = logo
      button.alphaValue = 0.4
    case .pair:
      button.image = NSImage(systemSymbolName: "person.badge.key", accessibilityDescription: tx("Pairing code"))
      button.alphaValue = 1
    }
    button.title = (state == .ok || state == .long) && count > 0 ? " \(count)" : ""
    button.imagePosition = .imageLeft
    button.toolTip = state == .off ? tx("Cannot reach the server") : state == .blocked ? tx("This network may not reach the board") : state == .pair ? tx("Pair with my account") : appName
  }

  func tint(_ image: NSImage, _ color: NSColor) -> NSImage {
    let out = NSImage(size: image.size)
    out.lockFocus()
    image.draw(in: NSRect(origin: .zero, size: image.size))
    color.set()
    NSRect(origin: .zero, size: image.size).fill(using: .sourceAtop)
    out.unlockFocus()
    out.isTemplate = false
    return out
  }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
