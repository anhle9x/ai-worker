// The AI Worker icon next to the clock for managers on Windows: how many people wait, a notification when someone waits long, the small /mini window.
// Replaces the old PowerShell icon (ai-worker-tray.ps1): one .exe, no black window, no ExecutionPolicy Bypass, no C# compiled at run time.
// Settings stay in %APPDATA%\ai-worker like before, so a paired computer stays paired; the session file is encrypted with DPAPI (only this Windows account opens it).
// Arguments: --open (open the window in the running copy; notifications use it), --round (one round, prints the state, for tests), --test-notify (notify-once test).
// Staff mode: a file named menubar-staff in the settings folder (the staff installer, packaging/windows-msi/install-tray.ps1, writes it) turns the icon into
// a short menu (Open board, Tunnel when this computer has it, when usage was last sent, Start at login, Language, Quit): no window, no pairing, no count,
// updates with this computer's own key.
// Biểu tượng AI Worker cạnh đồng hồ cho quản lý trên Windows: số người đang chờ, thông báo khi có người chờ lâu, khung nhỏ /mini.
// Thay bản PowerShell cũ (ai-worker-tray.ps1): một file .exe, không cửa sổ đen, không ExecutionPolicy Bypass, không dịch C# lúc chạy.
// Cài đặt vẫn ở %APPDATA%\ai-worker như trước, nên máy đã ghép giữ nguyên ghép; file phiên được mã hoá bằng DPAPI (chỉ tài khoản Windows này mở được).
// Tham số: --open (mở khung ở bản đang chạy, do thông báo gọi), --round (một lượt, in trạng thái, cho bài thử), --test-notify (bài thử báo một lần).
// Chế độ nhân viên: một file tên menubar-staff trong thư mục cài đặt (bộ cài nhân viên, packaging/windows-msi/install-tray.ps1, ghi nó) biến biểu tượng thành
// một menu ngắn (Mở bảng, Tunnel khi máy có nó, lần gửi số liệu gần nhất, Tự chạy khi đăng nhập, Ngôn ngữ, Thoát): không khung, không ghép, không số,
// tự cập nhật bằng khoá riêng của máy.
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Management;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Security;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Win32;

// The file version Windows Installer compares when it upgrades (AIWorker.csproj): the app's own version, so a newer app replaces the old file
// Số bản file mà Windows Installer so khi nâng cấp (AIWorker.csproj): chính số bản app, để app mới hơn thay được file cũ
[assembly: System.Reflection.AssemblyFileVersion(AIWorker.Core.AppVersion)]

namespace AIWorker
{
    // The result of one round with the server
    // Kết quả một lượt hỏi máy chủ
    class Round
    {
        public string State = "off"; // ok | long | off | pair | setup
        public int Count;
        public string Text = "";
        public string Url = "";
        public string Code = "";
        public List<Waiter> Waiting = new List<Waiter>();
        public bool Notify = true;
        public int NotifyMinutes = 10;
        // a newer app the server hands out: its version and download path, "" when there is none
        // bản app mới hơn máy chủ đang phát: số bản và đường tải, "" khi không có
        public string UpdateVersion = "";
        public string UpdatePath = "";
        // the server has a signed .msi this app may install by itself
        // máy chủ có file .msi có chữ ký mà app này tự cài được
        public bool UpdateAuto;
    }

    // Why: "permission", "question" or "auth" when the board says, "" from an older board
    // Why: "permission", "question" hay "auth" khi bảng có nói, "" với bảng cũ
    class Waiter { public string Name = ""; public long Since; public string Why = ""; }

    // The part without a window: settings, words, pairing, asking the server, who was notified. Kept apart so tests run it without the tray.
    // Phần không có giao diện: cài đặt, chữ, ghép máy, hỏi máy chủ, đã báo ai. Tách riêng để bài thử chạy được không cần khay.
    class Core
    {
        // this app's own version: kept equal to "windows" in ../app-versions.json (a test checks it), raised when the app changes
        // số bản của app này: giữ bằng "windows" trong ../app-versions.json (có bài kiểm), nâng khi app đổi
        public const string AppVersion = "2.10";
        public static readonly JavaScriptSerializer Json = new JavaScriptSerializer();
        public readonly string ConfigDir;
        public readonly string Server;
        public string Lang;
        readonly Dictionary<string, string> vi = new Dictionary<string, string>();
        readonly HttpClient client;
        public string LastError = "";

        public string ConfigFile => Path.Combine(ConfigDir, "menubar.json");
        public string SessionFile => Path.Combine(ConfigDir, "menubar-session");
        public string PendingFile => Path.Combine(ConfigDir, "menubar-pending.json");
        public string NotifiedFile => Path.Combine(ConfigDir, "menubar-notified.json");
        public static string InstallDir => AppDomain.CurrentDomain.BaseDirectory;
        // Staff mode, read once at start: the mark lives in the settings folder, never next to the app, so an update that replaces the app keeps it
        // Chế độ nhân viên, đọc một lần lúc mở: dấu nằm trong thư mục cài đặt, không bao giờ cạnh app, nên bản cập nhật thay app vẫn giữ nó
        public string StaffFile => Path.Combine(ConfigDir, "menubar-staff");
        public readonly bool Staff;

        public Core()
        {
            var env = Environment.GetEnvironmentVariable("AI_WORKER_MENUBAR_DIR");
            ConfigDir = string.IsNullOrEmpty(env) ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "ai-worker") : env;
            var cfg = ReadConfig();
            Server = ReadServer(cfg).TrimEnd('/');
            try { Staff = File.Exists(StaffFile); } catch { Staff = false; }
            // a staff computer starts in English until the person picks a language in the menu; a manager's follows Windows
            // máy nhân viên bắt đầu bằng tiếng Anh cho tới khi người dùng chọn ngôn ngữ trong menu; máy quản lý theo ngôn ngữ của Windows
            Lang = cfg.TryGetValue("lang", out var l) ? Convert.ToString(l) : (!Staff && CultureInfo.CurrentUICulture.Name.StartsWith("vi") ? "vi" : "en");
            // the language goes into the window's address, so only the two known codes are kept
            // ngôn ngữ đi vào địa chỉ của khung, nên chỉ giữ hai mã đã biết
            if (Lang != "en" && Lang != "vi") Lang = "en";
            // Vietnamese words: menubar-vi.json in the settings folder, else vi.json next to the app
            // Chữ tiếng Việt: menubar-vi.json trong thư mục cài đặt, không thì vi.json cạnh app
            foreach (var p in new[] { Path.Combine(ConfigDir, "menubar-vi.json"), Path.Combine(InstallDir, "vi.json") })
            {
                try
                {
                    if (!File.Exists(p)) continue;
                    if (Json.DeserializeObject(File.ReadAllText(p, Encoding.UTF8)) is Dictionary<string, object> d)
                        foreach (var kv in d) vi[kv.Key] = Convert.ToString(kv.Value);
                    break;
                }
                catch { }
            }
            var handler = new HttpClientHandler { UseCookies = false, AllowAutoRedirect = false };
            client = new HttpClient(handler) { Timeout = TimeSpan.FromSeconds(8) };
            client.DefaultRequestHeaders.UserAgent.ParseAdd("AIWorkerMenuBar/" + AppVersion + " (Windows)");
        }

        public string T(string text) => Lang == "vi" && vi.TryGetValue(text, out var v) ? v : text;

        Dictionary<string, object> ReadConfig()
        {
            try
            {
                if (File.Exists(ConfigFile) && Json.DeserializeObject(File.ReadAllText(ConfigFile, Encoding.UTF8)) is Dictionary<string, object> d) return d;
            }
            catch { }
            return new Dictionary<string, object>();
        }

        // The server address: the .msi writes it into the user's key (padded with spaces); the old installer and the tests use menubar.json
        // Địa chỉ máy chủ: file .msi ghi vào khoá của người dùng (có dấu cách đệm cuối); file cài cũ và bài thử dùng menubar.json
        string ReadServer(Dictionary<string, object> cfg)
        {
            if (string.IsNullOrEmpty(Environment.GetEnvironmentVariable("AI_WORKER_MENUBAR_DIR")))
            {
                try
                {
                    using (var k = Registry.CurrentUser.OpenSubKey(@"Software\AI Worker"))
                    {
                        var v = (k?.GetValue("Server") as string ?? "").Trim();
                        if (v.Length > 0 && !v.StartsWith("AIWORKER-SERVER")) return v;
                    }
                }
                catch { }
            }
            return cfg.TryGetValue("server", out var s) ? (Convert.ToString(s) ?? "").Trim() : "";
        }

        // Saves the chosen language next to the server address; the page is where the person chooses it
        // Lưu ngôn ngữ đã chọn cạnh địa chỉ máy chủ; người dùng chọn trong trang
        public void SaveLang(string code)
        {
            Lang = code;
            SavePrivate(ConfigFile, Json.Serialize(new Dictionary<string, string> { { "server", Server }, { "lang", code } }));
        }

        public void SavePrivate(string path, string text)
        {
            Directory.CreateDirectory(ConfigDir);
            File.WriteAllText(path, text, new UTF8Encoding(false));
        }

        // The pairing session is encrypted with DPAPI for this Windows account; an old plain file is read and written back encrypted
        // Phiên ghép được mã hoá bằng DPAPI theo tài khoản Windows này; file chữ thường cũ được đọc rồi ghi lại dạng mã hoá
        public string ReadSession()
        {
            try
            {
                if (!File.Exists(SessionFile)) return "";
                var text = File.ReadAllText(SessionFile).Trim();
                if (text.StartsWith("dpapi:"))
                    return Encoding.UTF8.GetString(ProtectedData.Unprotect(Convert.FromBase64String(text.Substring(6)), null, DataProtectionScope.CurrentUser));
                if (text.Length > 0) SaveSession(text);
                return text;
            }
            catch { return ""; }
        }

        public void SaveSession(string token)
        {
            var sealedBytes = ProtectedData.Protect(Encoding.UTF8.GetBytes(token), null, DataProtectionScope.CurrentUser);
            SavePrivate(SessionFile, "dpapi:" + Convert.ToBase64String(sealedBytes));
        }

        // https, or http only to this very computer (the host exactly localhost, 127.0.0.1 or ::1): the session never crosses the network in clear
        // https, hoặc http chỉ tới chính máy này (đúng localhost, 127.0.0.1, ::1): phiên không bao giờ đi qua mạng dưới dạng chữ thường
        public static bool ValidServer(string s)
        {
            if (string.IsNullOrEmpty(s) || !Regex.IsMatch(s, @"^[A-Za-z0-9._:/\[\]-]+$")) return false;
            if (!Uri.TryCreate(s, UriKind.Absolute, out var u)) return false;
            if (u.Scheme == "https") return u.Host.Length > 0;
            return u.Scheme == "http" && (u.Host == "localhost" || u.Host == "127.0.0.1" || u.Host == "[::1]");
        }

        class Reply { public int Status; public Dictionary<string, object> Json; public List<string> Cookies = new List<string>(); }

        // One request; never follows a redirect, so a session cannot leak to another host
        // Một yêu cầu; không đi theo chuyển hướng, để phiên không lọt sang máy khác
        // What this PC sends when it asks for a pairing code: a hash of its MachineGuid and the server's address, so the server knows it
        // again when it pairs again (after losing its session, or a reinstall) and replaces its old row. The ID itself never leaves.
        // Điều máy này gửi khi xin mã ghép: bản băm của MachineGuid và địa chỉ máy chủ, để máy chủ nhận ra nó khi ghép lại (sau khi mất
        // phiên, hay cài lại) và thay dòng cũ. Bản thân mã máy không bao giờ rời máy.
        string MachineHash()
        {
            try
            {
                using (var hklm = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64))
                using (var k = hklm.OpenSubKey(@"SOFTWARE\Microsoft\Cryptography"))
                {
                    var id = k == null ? "" : Convert.ToString(k.GetValue("MachineGuid") ?? "");
                    if (id.Length == 0) return "";
                    using (var sha = SHA256.Create())
                        return string.Concat(sha.ComputeHash(Encoding.UTF8.GetBytes("ai-worker-menubar\n" + Server + "\n" + id)).Select(b => b.ToString("x2")));
                }
            }
            catch { return ""; }
        }

        // bearer: this computer's own key (staff mode); never an Origin header, which the server refuses on those paths
        // bearer: khoá riêng của máy này (chế độ nhân viên); không bao giờ gửi header Origin, máy chủ từ chối nó ở các đường đó
        Reply Call(string method, string path, string cookie = "", string machine = "", string bearer = "")
        {
            var req = new HttpRequestMessage(new HttpMethod(method), new Uri(Server + path));
            if (cookie.Length > 0) req.Headers.Add("Cookie", cookie);
            if (machine.Length > 0) req.Headers.Add("X-Machine", machine);
            if (bearer.Length > 0) req.Headers.TryAddWithoutValidation("Authorization", "Bearer " + bearer);
            if (method == "POST") req.Content = new ByteArrayContent(new byte[0]);
            var res = client.SendAsync(req).GetAwaiter().GetResult();
            var body = res.Content.ReadAsStringAsync().GetAwaiter().GetResult();
            var r = new Reply { Status = (int)res.StatusCode };
            if (res.Headers.TryGetValues("Set-Cookie", out var vals)) r.Cookies.AddRange(vals);
            try { r.Json = Json.DeserializeObject(body) as Dictionary<string, object>; } catch { }
            r.Json = r.Json ?? new Dictionary<string, object>();
            return r;
        }

        static string CookieValue(List<string> cookies, string name)
        {
            foreach (var c in cookies)
            {
                var first = c.Split(';')[0];
                var i = first.IndexOf('=');
                if (i > 0 && first.Substring(0, i).Trim() == name && i + 1 < first.Length) return first.Substring(i + 1);
            }
            return "";
        }

        internal static string Str(Dictionary<string, object> d, string k) => d != null && d.TryGetValue(k, out var v) && v != null ? Convert.ToString(v) : "";
        static long Num(object v) { try { return v == null ? 0 : Convert.ToInt64(v); } catch { return 0; } }

        // Whether version a is newer than version b, number by number ("2.10" is newer than "2.9"); an empty or odd version is never newer
        // Bản a có mới hơn bản b không, so từng số ("2.10" mới hơn "2.9"); số bản rỗng hay sai dạng không bao giờ mới hơn
        public static bool IsNewer(string a, string b)
        {
            const string pattern = @"^\d{1,6}(\.\d{1,6}){0,3}$";
            if (!Regex.IsMatch(a ?? "", pattern) || !Regex.IsMatch(b ?? "", pattern)) return false;
            var x = a.Split('.').Select(int.Parse).ToArray();
            var y = b.Split('.').Select(int.Parse).ToArray();
            for (var i = 0; i < Math.Max(x.Length, y.Length); i++)
            {
                var p = i < x.Length ? x[i] : 0;
                var q = i < y.Length ? y[i] : 0;
                if (p != q) return p > q;
            }
            return false;
        }

        // The Windows app the server hands out, when it is newer than this one; the path must be this server's own .msi download
        // App Windows máy chủ đang phát, khi mới hơn app này; đường tải phải đúng là đường tải .msi của chính máy chủ này
        static void ReadUpdate(Dictionary<string, object> state, Round round)
        {
            if (!(state.TryGetValue("apps", out var a) && a is Dictionary<string, object> apps && apps.TryGetValue("windows", out var w) && w is Dictionary<string, object> win)) return;
            var version = Str(win, "version");
            var path = Str(win, "path");
            if (path == "/menubar/install-windows.msi" && IsNewer(version, AppVersion)) { round.UpdateVersion = version; round.UpdatePath = path; round.UpdateAuto = win.TryGetValue("auto", out var au) && au is bool ab && ab; }
        }

        // ---- updating itself: the server only hands out files; the signature in the manifest decides ----
        // ---- tự cập nhật: máy chủ chỉ phát file; chữ ký trong bản kê quyết định ----
        public static string SignersFile => Path.Combine(InstallDir, "update-signers");
        public string UpdateFromFile => Path.Combine(ConfigDir, "menubar-update-from");
        public string UpdateFailedFile => Path.Combine(ConfigDir, "menubar-update-failed");
        public string AutoUpdateFile => Path.Combine(ConfigDir, "menubar-auto-update");

        // Installed with the release key's public half (GitHub puts it in at build time): an empty key file means this copy was
        // built without one (a fork), so it only says a new version is ready. Whether it may, not whether it should: Update in the
        // menu installs in place even with the automatic-update switch off, since the person asked for it (AutoUpdateOn)
        // Được cài kèm nửa công khai của khoá phát hành (GitHub đưa vào lúc dựng): file khoá rỗng nghĩa là bản này dựng không có
        // khoá (bản fork), nên chỉ báo có bản mới. Đây là làm được hay không, không phải có nên làm: Update trong menu vẫn cài tại
        // chỗ khi công tắc tự cập nhật tắt, vì chính người dùng đã bấm (AutoUpdateOn)
        public bool CanUpdateItself()
        {
            try { return File.Exists(SignersFile) && new FileInfo(SignersFile).Length > 20; }
            catch { return false; }
        }

        // The person's switch: off means the app never installs a new version on its own, only when Update is clicked
        // Công tắc của người dùng: tắt nghĩa là app không bao giờ tự cài bản mới, chỉ cài khi bấm Update
        public bool AutoUpdateOn()
        {
            try { return File.ReadAllText(AutoUpdateFile).Trim() != "off"; }
            catch { return true; }
        }

        static string SshKeygen()
        {
            var system = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "OpenSSH", "ssh-keygen.exe");
            return File.Exists(system) ? system : "ssh-keygen.exe";
        }

        // Fetches the signed manifest, checks it with the key installed beside this app, fetches the .msi with a one-time ticket,
        // checks size and sha256, and leaves it in a private temporary folder. Returns its path, or throws with the reason.
        // Lấy bản kê có chữ ký, kiểm bằng khoá cài cạnh app, lấy file .msi bằng vé dùng một lần, kiểm cỡ và sha256,
        // để nó trong thư mục tạm riêng. Trả đường dẫn, hoặc ném lỗi kèm lý do.
        public string FetchUpdate(string version, Action<int> progress)
        {
            // a staff computer has no manager's sign-in: it asks with this computer's own key instead, and needs no ticket
            // máy nhân viên không có phiên đăng nhập của quản lý: hỏi bằng khoá riêng của máy này, và không cần vé
            var key = Staff ? DeviceKey() : "";
            if (Staff && key.Length == 0) throw new Exception(T("This computer has no key of its own from the team server yet."));
            var cookie = Staff ? "" : "session=" + ReadSession();
            var m = Staff ? Call("GET", "/app/staff/windows", bearer: key) : Call("GET", "/mini/app/windows", cookie);
            var manifest = Str(m.Json, "manifest");
            var signature = Str(m.Json, "signature");
            if (m.Status != 200 || manifest.Length == 0) throw new Exception(T("Cannot reach the server"));
            var dir = Path.Combine(Path.GetTempPath(), "AIWorkerUpdate");
            Directory.CreateDirectory(dir);
            var manifestFile = Path.Combine(dir, "manifest");
            var sigFile = manifestFile + ".sig";
            File.WriteAllText(manifestFile, manifest, new UTF8Encoding(false));
            File.WriteAllText(sigFile, signature, new UTF8Encoding(false));
            var psi = new ProcessStartInfo(SshKeygen(), "-Y verify -f \"" + SignersFile + "\" -I ai-worker -n ai-worker-app -s \"" + sigFile + "\"")
            { UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true };
            int code;
            try
            {
                using (var p = Process.Start(psi))
                {
                    p.StandardInput.Write(manifest);
                    p.StandardInput.Close();
                    p.StandardOutput.ReadToEnd();
                    p.WaitForExit(30000);
                    code = p.HasExited ? p.ExitCode : -1;
                }
            }
            catch { code = -1; }
            if (code != 0) throw new Exception(T("the update is not signed with this app's key"));
            var fields = new Dictionary<string, string>();
            foreach (var line in manifest.Split('\n'))
            {
                var i = line.IndexOf('=');
                if (i > 0) fields[line.Substring(0, i)] = line.Substring(i + 1).Trim();
            }
            if (!fields.TryGetValue("app", out var app) || app != "ai-worker-menubar-windows" || !fields.TryGetValue("version", out var v) || v != version || !IsNewer(v, AppVersion)
                || !fields.TryGetValue("size", out var sizeText) || !long.TryParse(sizeText, out var size) || size <= 0 || size > 100000000
                || !fields.TryGetValue("sha256", out var sha) || !Regex.IsMatch(sha, "^[0-9a-f]{64}$"))
                throw new Exception(T("the update is for another app or is not newer"));
            HttpRequestMessage req;
            if (Staff)
            {
                req = new HttpRequestMessage(HttpMethod.Get, new Uri(Server + "/app/staff/windows/package"));
                req.Headers.TryAddWithoutValidation("Authorization", "Bearer " + key);
            }
            else
            {
                var t = Call("POST", "/mini/app/ticket", cookie);
                var ticket = Str(t.Json, "ticket");
                if (t.Status != 200 || ticket.Length == 0) throw new Exception(T("Cannot reach the server"));
                req = new HttpRequestMessage(HttpMethod.Get, new Uri(Server + "/mini/app/windows/package"));
                req.Headers.Add("Cookie", cookie);
                req.Headers.Add("X-Ticket", ticket);
            }
            var target = Path.Combine(dir, "AI-Worker-" + v + ".msi");
            using (var res = client.SendAsync(req, HttpCompletionOption.ResponseHeadersRead).GetAwaiter().GetResult())
            {
                if ((int)res.StatusCode != 200) throw new Exception(T("Cannot reach the server"));
                using (var input = res.Content.ReadAsStreamAsync().GetAwaiter().GetResult())
                using (var output = File.Create(target))
                using (var hash = SHA256.Create())
                {
                    var buffer = new byte[65536];
                    long total = 0;
                    int read, last = -1;
                    while ((read = input.Read(buffer, 0, buffer.Length)) > 0)
                    {
                        total += read;
                        if (total > size) throw new Exception(T("the download is damaged"));
                        output.Write(buffer, 0, read);
                        hash.TransformBlock(buffer, 0, read, null, 0);
                        var pct = (int)(total * 100 / size);
                        if (pct / 5 != last) { last = pct / 5; progress(pct); }
                    }
                    hash.TransformFinalBlock(new byte[0], 0, 0);
                    var digest = BitConverter.ToString(hash.Hash).Replace("-", "").ToLowerInvariant();
                    if (total != size || digest != sha) throw new Exception(T("the download is damaged"));
                }
            }
            return target;
        }

        // ---- staff mode: what the AI Worker plugin keeps in Claude Code's plugin store ----
        // ---- chế độ nhân viên: những gì plugin AI Worker giữ trong kho plugin của Claude Code ----

        // The plugin's store files (%USERPROFILE%\.claude\plugins\store\ai-worker_*.json, one per install), newest first; a file too big or not JSON is skipped
        // Các file kho của plugin (%USERPROFILE%\.claude\plugins\store\ai-worker_*.json, mỗi lần cài một file), mới nhất trước; file quá lớn hay không phải JSON bị bỏ qua
        static List<Dictionary<string, object>> PluginStores()
        {
            var stores = new List<Dictionary<string, object>>();
            try
            {
                var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".claude", "plugins", "store");
                if (!Directory.Exists(dir)) return stores;
                var reader = new JavaScriptSerializer { MaxJsonLength = 5000000 };
                var files = new DirectoryInfo(dir).GetFiles()
                    .Where(f => f.Name.StartsWith("ai-worker_", StringComparison.Ordinal) && f.Name.EndsWith(".json", StringComparison.Ordinal))
                    .OrderByDescending(f => f.LastWriteTimeUtc);
                foreach (var f in files)
                {
                    try
                    {
                        if (f.Length >= 5000000) continue;
                        if (reader.DeserializeObject(File.ReadAllText(f.FullName, Encoding.UTF8)) is Dictionary<string, object> d) stores.Add(d);
                    }
                    catch { }
                }
            }
            catch { }
            return stores;
        }

        static double Number(Dictionary<string, object> d, string outer, string inner)
        {
            try { return d.TryGetValue(outer, out var o) && o is Dictionary<string, object> x && x.TryGetValue(inner, out var v) && v != null ? Convert.ToDouble(v, CultureInfo.InvariantCulture) : 0; }
            catch { return 0; }
        }

        // This computer's own key from the team server (deviceKey, "awd1.…"): the newest store with a key of the right shape, "" when there is none.
        // The key goes into a header, so only the shape the server issues is taken.
        // Khoá riêng của máy này từ máy chủ nhóm (deviceKey, "awd1.…"): kho mới nhất có khoá đúng dạng, "" khi không có.
        // Khoá đi vào một header, nên chỉ nhận đúng dạng máy chủ cấp.
        public static string DeviceKey()
        {
            foreach (var store in PluginStores())
            {
                var key = Str(store, "deviceKey");
                if (Regex.IsMatch(key, @"\Aawd1\.[A-Za-z0-9._-]{16,2048}\z")) return key;
            }
            return "";
        }

        // The last time this computer's usage reached the team board (hooks/send.ts keeps sharedLast.at and shareRefused.until, in ms), for the menu
        // Lần gần nhất số liệu của máy này tới được bảng nhóm (hooks/send.ts giữ sharedLast.at và shareRefused.until, tính bằng ms), cho menu
        public string LastSentLine()
        {
            double at = 0, refusedUntil = 0;
            foreach (var store in PluginStores())
            {
                at = Math.Max(at, Number(store, "sharedLast", "at"));
                refusedUntil = Math.Max(refusedUntil, Number(store, "shareRefused", "until"));
            }
            if (refusedUntil > DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()) return T("The team board is not taking this computer's usage");
            if (at <= 0 || at > 253402300799000) return T("No usage sent yet");
            var when = DateTimeOffset.FromUnixTimeMilliseconds((long)at).LocalDateTime;
            return T("Usage sent at {t}").Replace("{t}", when.ToString(when.Date == DateTime.Now.Date ? "HH:mm" : "dd/MM HH:mm", CultureInfo.InvariantCulture));
        }

        // The app the team server hands out to staff computers, asked with this computer's own key: its version when newer than this one,
        // "" when not newer, null when the server could not be asked (nothing changes then)
        // App máy chủ nhóm phát cho máy nhân viên, hỏi bằng khoá riêng của máy này: số bản khi mới hơn app này,
        // "" khi không mới hơn, null khi không hỏi được máy chủ (khi đó không đổi gì)
        public string StaffUpdateVersion()
        {
            var key = DeviceKey();
            if (!ValidServer(Server) || key.Length == 0) return null;
            try
            {
                var r = Call("GET", "/app/staff/windows", bearer: key);
                if (r.Status != 200) return null;
                var version = "";
                foreach (var line in Str(r.Json, "manifest").Split('\n'))
                    if (line.StartsWith("version=", StringComparison.Ordinal)) version = line.Substring(8).Trim();
                return IsNewer(version, AppVersion) ? version : "";
            }
            catch { return null; }
        }

        // Tunnel on a staff computer (packaging/windows-msi/install-tunnel.ps1): a service holds the key and the tunnel; this app only asks it
        // through its named pipe, which a person signed in may use for on, off and status there (the file users-may-switch)
        // Tunnel trên máy nhân viên (packaging/windows-msi/install-tunnel.ps1): một dịch vụ giữ khoá và đường hầm; app này chỉ hỏi nó
        // qua named pipe, mà người đăng nhập được dùng để bật, tắt và xem trạng thái ở máy đó (file users-may-switch)
        public static bool HasTunnel
        {
            get
            {
                try { return File.Exists(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "AIWorkerTunnel", "aiw-tunnel.exe")); }
                catch { return false; }
            }
        }

        // One command (on, off or status) and the service's answer; null when the service does not answer
        // Một lệnh (on, off hay status) và câu trả lời của dịch vụ; null khi dịch vụ không trả lời
        public static Dictionary<string, object> TunnelAsk(string cmd, int waitMs)
        {
            try
            {
                using (var pipe = new System.IO.Pipes.NamedPipeClientStream(".", "ai-worker-tunnel", System.IO.Pipes.PipeDirection.InOut))
                {
                    pipe.Connect(waitMs);
                    var line = Encoding.ASCII.GetBytes(cmd + "\n");
                    pipe.Write(line, 0, line.Length);
                    pipe.Flush();
                    using (var reader = new StreamReader(pipe, Encoding.UTF8))
                    {
                        var answer = reader.ReadLine() ?? "";
                        return Json.DeserializeObject(answer) as Dictionary<string, object>;
                    }
                }
            }
            catch { return null; }
        }

        // The line under Tunnel: when it last reached the server, or why it is off
        // Dòng dưới Tunnel: lần gần nhất tới được máy chủ, hay vì sao nó tắt
        public string TunnelLine(Dictionary<string, object> st)
        {
            if (st == null) return T("Tunnel is not responding");
            var on = st.TryGetValue("on", out var o) && o is bool b && b;
            double handshake = 0, stoppedAt = 0;
            try { handshake = Convert.ToDouble(st.TryGetValue("handshake", out var h) ? h : 0, CultureInfo.InvariantCulture); } catch { }
            try { stoppedAt = Convert.ToDouble(st.TryGetValue("stoppedAt", out var t) ? t : 0, CultureInfo.InvariantCulture); } catch { }
            if (!on && Str(st, "stopped") == "no-handshake" && stoppedAt > 0)
                return T("Turned off by itself at {t}: lost the connection to the server").Replace("{t}", Clock(stoppedAt));
            if (!on) return "";
            if (handshake <= 0) return T("Connecting…");
            return T("Connected at {t}").Replace("{t}", Clock(handshake));
        }

        public static string Clock(double unixSeconds)
        {
            var when = DateTimeOffset.FromUnixTimeSeconds((long)Math.Min(unixSeconds, 253402300799)).LocalDateTime;
            return when.ToString(when.Date == DateTime.Now.Date ? "HH:mm" : "dd/MM HH:mm", CultureInfo.InvariantCulture);
        }

        // The page /me opens: the plugin copies it next to the session files (hooks/register.tsx, WEB_DIR); "" before Claude has run once
        // Trang mà /me mở: plugin chép nó vào cạnh các file phiên (hooks/register.tsx, WEB_DIR); "" khi Claude chưa chạy lần nào
        public static string BoardPage()
        {
            try
            {
                var page = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".local", "share", "ai-worker", "index.html");
                return File.Exists(page) ? page : "";
            }
            catch { return ""; }
        }

        string PairText(string code) => T("Pairing code") + ": " + code.Substring(0, 4) + "-" + code.Substring(4);

        public Round OneRound(bool retried = false)
        {
            if (!ValidServer(Server)) return new Round { State = "setup", Text = T("Not set up: run the installer again") };
            try
            {
                var token = ReadSession();
                if (token.Length == 0)
                {
                    Dictionary<string, object> pending = null;
                    try { if (File.Exists(PendingFile)) pending = Json.DeserializeObject(File.ReadAllText(PendingFile)) as Dictionary<string, object>; } catch { }
                    if (Str(pending, "key").Length > 0)
                    {
                        var r = Call("POST", "/tv/poll", "tv-pending=" + Str(pending, "key"));
                        var st = Str(r.Json, "status");
                        if (r.Status == 200 && st == "done")
                        {
                            token = CookieValue(r.Cookies, "session");
                            if (token.Length > 0) { SaveSession(token); File.Delete(PendingFile); }
                        }
                        else if (r.Status == 200 && st == "pending")
                        {
                            var code = Str(pending, "code");
                            return new Round { State = "pair", Code = code, Text = PairText(code) };
                        }
                        else File.Delete(PendingFile);
                    }
                    if (token.Length == 0)
                    {
                        var r = Call("POST", "/tv/request-code", "", MachineHash());
                        var key = CookieValue(r.Cookies, "tv-pending");
                        var code = Str(r.Json, "code");
                        if (r.Status != 200 || key.Length == 0 || !Regex.IsMatch(code, @"^\d{8}$")) return new Round { State = "off", Text = T("The server refused the pairing, try again later") };
                        SavePrivate(PendingFile, Json.Serialize(new Dictionary<string, string> { { "key", key }, { "code", code } }));
                        return new Round { State = "pair", Code = code, Text = PairText(code) };
                    }
                }
                var s = Call("GET", "/mini/state", "session=" + token);
                // only the board itself, which answers with an error in JSON, can say the session is gone; a 403 page from the proxy in front of it
                // means this network may not reach the board, and the session is kept for when the computer is back on one that may
                // chỉ chính bảng, trả lời bằng một lỗi dạng JSON, mới nói được phiên đã mất; trang 403 của proxy đứng trước nó nghĩa là mạng này
                // không được tới bảng, và phiên được giữ cho lúc máy về lại mạng được phép
                if ((s.Status == 401 || s.Status == 403) && s.Json.ContainsKey("error") && !retried) { File.Delete(SessionFile); return OneRound(true); }
                if (s.Status == 403) return new Round { State = "off", Text = T("This network may not reach the board") };
                if (s.Status != 200) throw new Exception("status " + s.Status);
                var h = Call("POST", "/mini/handoff", "session=" + token);
                var round = new Round { Notify = !s.Json.TryGetValue("notify", out var n) || n is bool b && b, NotifyMinutes = (int)Num(s.Json.TryGetValue("notifyMinutes", out var nm) ? nm : 10) };
                ReadUpdate(s.Json, round);
                if (s.Json.TryGetValue("waiting", out var w) && w is IEnumerable list)
                    foreach (var o in list)
                        if (o is Dictionary<string, object> p) round.Waiting.Add(new Waiter { Name = Str(p, "name"), Since = Num(p.TryGetValue("since", out var since) ? since : null), Why = Str(p, "why") });
                var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                var longWait = round.Waiting.Any(p => p.Since > 0 && now - p.Since >= round.NotifyMinutes * 60000L);
                round.Count = round.Waiting.Count;
                round.State = longWait ? "long" : "ok";
                round.Text = round.Count > 0 ? T("{n} waiting").Replace("{n}", round.Count.ToString()) : T("Nobody is waiting");
                // the one-time window code from the server: anything else (a hostile server, a tampered reply) never goes into the address; the board opens instead
                // mã mở khung dùng một lần từ máy chủ: thứ khác (máy chủ xấu, câu trả lời bị sửa) không bao giờ vào địa chỉ; mở bảng thay vào đó
                var handoff = Str(h.Json, "code");
                round.Url = Regex.IsMatch(handoff, "^[A-Za-z0-9_-]{8,128}$") ? Server + "/mini?h=" + handoff + "&lang=" + Lang : Server + "/board";
                return round;
            }
            catch (Exception e)
            {
                LastError = e.Message;
                return new Round { State = "off", Text = T("Cannot reach the server") };
            }
        }

        // One notification per wait that passed the limit; waits that ended are forgotten. Returns who to notify now.
        // Mỗi lần chờ quá hạn chỉ báo một lần; quên những lần chờ đã xong. Trả về những người cần báo lần này.
        public List<(Waiter who, int minutes)> ToNotify(Round r)
        {
            var done = new HashSet<string>();
            try
            {
                if (File.Exists(NotifiedFile) && Json.DeserializeObject(File.ReadAllText(NotifiedFile, Encoding.UTF8)) is IEnumerable list)
                    foreach (var o in list) if (o != null) done.Add(Convert.ToString(o));
            }
            catch { }
            var current = new List<string>();
            var result = new List<(Waiter, int)>();
            var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
            foreach (var p in r.Waiting)
            {
                if (p.Since <= 0) continue;
                var key = p.Name + "|" + p.Since;
                current.Add(key);
                var minutes = (int)((now - p.Since) / 60000);
                if (r.Notify && minutes >= r.NotifyMinutes && !done.Contains(key)) { result.Add((p, minutes)); done.Add(key); }
            }
            SavePrivate(NotifiedFile, Json.Serialize(done.Where(current.Contains).ToArray()));
            return result;
        }
    }

    static class Program
    {
        [DllImport("kernel32.dll")] static extern bool AttachConsole(int pid);

        [STAThread]
        static int Main(string[] args)
        {
            if (args.Contains("--round") || args.Contains("--test-notify"))
            {
                // the result goes to the file after --out (a windowed app may have no console to print to)
                // kết quả ghi vào file sau --out (app có giao diện nên không chắc có cửa sổ dòng lệnh để in ra)
                var i = Array.IndexOf(args, "--out");
                var outFile = i >= 0 && i + 1 < args.Length ? args[i + 1] : null;
                var core = new Core();
                string line;
                if (args.Contains("--test-notify"))
                {
                    // test: three rounds with two long waits (one name with Vietnamese letters) must give exactly two notifications
                    // bài thử: ba lượt với hai người chờ lâu (một tên có dấu) phải ra đúng hai thông báo
                    var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
                    var r = new Round { Notify = true, NotifyMinutes = 10 };
                    r.Waiting.Add(new Waiter { Name = "An", Since = now - 900000 });
                    r.Waiting.Add(new Waiter { Name = Environment.GetEnvironmentVariable("TEST_NAME") ?? "Ann", Since = now - 720000 });
                    var names = new List<string>();
                    for (var n = 0; n < 3; n++) names.AddRange(core.ToNotify(r).Select(x => x.who.Name));
                    line = names.Count + "|" + string.Join(",", names);
                }
                else
                {
                    var r = core.OneRound();
                    line = r.State + "|" + r.Count + "|" + r.Text + "|" + (r.Url.Length > 0 ? "url" : "") + (core.LastError.Length > 0 ? "|" + core.LastError : "");
                }
                if (outFile != null) File.WriteAllText(outFile, line, new UTF8Encoding(false));
                else { AttachConsole(-1); Console.WriteLine(line); }
                return 0;
            }
            // one copy only; a second one (a notification click, or opening the app again) asks the running copy to open the window and quits
            // một bản duy nhất; bản thứ hai (bấm thông báo hay mở lại app) nhờ bản đang chạy mở khung rồi thoát
            using (var mutex = new Mutex(true, @"Local\AIWorker.MenuBar", out var first))
            using (var openSignal = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\AIWorker.MenuBar.Open"))
            {
                if (!first) { openSignal.Set(); return 0; }
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                var app = new Tray(new Core(), openSignal, args.Contains("--open"));
                Application.Run();
                GC.KeepAlive(app);
            }
            return 0;
        }
    }

    // A hidden window for close messages: the .msi sends one when installing over the app or removing it, Windows at logoff. The app quits cleanly and takes
    // its icon off the tray, so no file stays in use and Windows does not ask for a reboot.
    // Cửa sổ ẩn nhận lệnh đóng: bộ cài .msi gửi lệnh đóng khi cài đè hay gỡ, Windows gửi khi đăng xuất. App thoát gọn và gỡ biểu tượng khỏi khay,
    // nên file không còn bị giữ và Windows không đòi khởi động lại máy.
    class HiddenWindow : Form
    {
        readonly Action quit;
        bool quitting;
        public HiddenWindow(Action quit) { this.quit = quit; ShowInTaskbar = false; Text = ""; FormBorderStyle = FormBorderStyle.None; }
        protected override void SetVisibleCore(bool value) { base.SetVisibleCore(false); }
        protected override void WndProc(ref Message m)
        {
            const int WM_CLOSE = 0x10, WM_ENDSESSION = 0x16;
            // quit once, after this message is handled: Application.Exit closes this very window, and that second close goes the normal way
            // thoát một lần, sau khi xử lý xong lệnh này: Application.Exit lại đóng chính cửa sổ này, lệnh đóng thứ hai đi theo đường thường
            if (!quitting && (m.Msg == WM_CLOSE || (m.Msg == WM_ENDSESSION && m.WParam != IntPtr.Zero))) { quitting = true; BeginInvoke(quit); return; }
            base.WndProc(ref m);
        }
    }

    // The part with a window: the tray icon, its menu, notifications, the small window
    // Phần có giao diện: biểu tượng khay, menu, thông báo, khung nhỏ
    // The tray menu drawn like Windows 11's own menus: plain light or dark background, rounded highlight, roomy lines, a thin check mark.
    // The stock WinForms look (grey icon column, blue box around the hovered line) looked dated next to the Mac menu bar app.
    // Menu khay vẽ giống menu của chính Windows 11: nền sáng hoặc tối trơn, ô chọn bo góc, dòng thoáng, dấu tích mảnh.
    // Kiểu mặc định của WinForms (cột biểu tượng xám, khung xanh quanh dòng đang trỏ) trông cũ so với app thanh menu trên Mac.
    static class MenuLook
    {
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);

        static bool Dark()
        {
            try { return Convert.ToInt32(Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1)) == 0; }
            catch { return false; }
        }

        public static void Apply(ToolStripDropDownMenu menu)
        {
            var dark = Dark();
            menu.Renderer = new Look(dark);
            menu.Font = new Font("Segoe UI", 9.5f);
            menu.ShowImageMargin = false;
            menu.ShowCheckMargin = true;
            menu.Padding = new Padding(4, 6, 4, 6);
            menu.DropShadowEnabled = true;
            menu.ItemAdded += (a, e) => Fit(e.Item);
            foreach (ToolStripItem item in menu.Items) Fit(item);
            // Windows 11 rounds the menu's corners when asked; older Windows ignores the call
            // Windows 11 bo góc menu khi được nhờ; Windows cũ hơn bỏ qua lệnh này
            menu.Opened += (a, e) => { try { var round = 2; DwmSetWindowAttribute(menu.Handle, 33, ref round, 4); } catch { } };
        }

        static void Fit(ToolStripItem item)
        {
            if (item is ToolStripSeparator) { item.Margin = new Padding(0, 3, 0, 3); return; }
            item.Padding = new Padding(2, 5, 18, 5);
        }

        class Look : ToolStripProfessionalRenderer
        {
            readonly bool dark;
            readonly Color back, hover, line, text, faint;

            public Look(bool dark) : base(new Colors(dark))
            {
                this.dark = dark;
                RoundedEdges = false;
                back = dark ? Color.FromArgb(44, 44, 44) : Color.FromArgb(249, 249, 249);
                hover = dark ? Color.FromArgb(61, 61, 61) : Color.FromArgb(234, 234, 234);
                line = dark ? Color.FromArgb(70, 70, 70) : Color.FromArgb(222, 222, 222);
                text = dark ? Color.White : Color.FromArgb(26, 26, 26);
                faint = dark ? Color.FromArgb(150, 150, 150) : Color.FromArgb(120, 120, 120);
            }

            protected override void OnRenderToolStripBackground(ToolStripRenderEventArgs e)
            {
                using (var b = new SolidBrush(back)) e.Graphics.FillRectangle(b, e.AffectedBounds);
            }

            protected override void OnRenderToolStripBorder(ToolStripRenderEventArgs e)
            {
                using (var p = new Pen(line)) e.Graphics.DrawRectangle(p, 0, 0, e.ToolStrip.Width - 1, e.ToolStrip.Height - 1);
            }

            protected override void OnRenderImageMargin(ToolStripRenderEventArgs e) { }

            protected override void OnRenderMenuItemBackground(ToolStripItemRenderEventArgs e)
            {
                if (!e.Item.Selected || !e.Item.Enabled) return;
                var r = new Rectangle(2, 0, e.Item.Width - 4, e.Item.Height);
                e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
                using (var path = Rounded(r, 4))
                using (var b = new SolidBrush(hover)) e.Graphics.FillPath(b, path);
            }

            protected override void OnRenderSeparator(ToolStripSeparatorRenderEventArgs e)
            {
                var y = e.Item.Height / 2;
                using (var p = new Pen(line)) e.Graphics.DrawLine(p, 8, y, e.Item.Width - 8, y);
            }

            protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e)
            {
                e.TextColor = e.Item.Enabled ? text : faint;
                base.OnRenderItemText(e);
            }

            protected override void OnRenderItemCheck(ToolStripItemImageRenderEventArgs e)
            {
                var r = e.ImageRectangle;
                var x = r.Left + r.Width / 2f;
                var y = r.Top + r.Height / 2f;
                e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
                using (var p = new Pen(text, 1.6f) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round })
                    e.Graphics.DrawLines(p, new[] { new PointF(x - 5, y), new PointF(x - 1.5f, y + 3.5f), new PointF(x + 5, y - 4) });
            }

            static GraphicsPath Rounded(Rectangle r, int radius)
            {
                var d = radius * 2;
                var path = new GraphicsPath();
                path.AddArc(r.Left, r.Top, d, d, 180, 90);
                path.AddArc(r.Right - d, r.Top, d, d, 270, 90);
                path.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
                path.AddArc(r.Left, r.Bottom - d, d, d, 90, 90);
                path.CloseFigure();
                return path;
            }
        }

        // the colours the base renderer still asks for (the check box behind the mark): kept the same as the background
        // các màu lớp gốc vẫn hỏi (ô nền sau dấu tích): để trùng màu nền
        class Colors : ProfessionalColorTable
        {
            readonly Color back;
            public Colors(bool dark) { back = dark ? Color.FromArgb(44, 44, 44) : Color.FromArgb(249, 249, 249); UseSystemColors = false; }
            public override Color CheckBackground => back;
            public override Color CheckSelectedBackground => back;
            public override Color CheckPressedBackground => back;
            public override Color ButtonSelectedBorder => back;
        }
    }

    class Tray
    {
        const string AppId = "AIWorker.MenuBar";
        const string UpgradeCode = "{CD80F6D2-E13A-423F-A6E7-0D2FC58C8EAE}"; // same as UpgradeCode in AIWorker.wxs
        const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        static readonly string[] AvatarColors = { "#e17076", "#faa774", "#a695e7", "#7bc862", "#6ec9cb", "#65aadd", "#ee7aae" };

        readonly Core core;
        readonly NotifyIcon tray = new NotifyIcon();
        readonly ToolStripItem itemUpdate, itemText, itemBoard, itemQuit;
        readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer { Interval = 60000 };
        readonly System.Windows.Forms.Timer openTimer = new System.Windows.Forms.Timer { Interval = 300 };
        readonly EventWaitHandle openSignal;
        readonly Image logo;
        MenuBarPopup popup;
        readonly HiddenWindow hiddenWindow;
        bool popupFailed, opening, hasToasts;
        Round last = new Round();

        string ExePath => Process.GetCurrentProcess().MainModule.FileName;

        public Tray(Core core, EventWaitHandle openSignal, bool openNow)
        {
            this.core = core;
            this.openSignal = openSignal;
            CleanUpOldVersion();
            hiddenWindow = new HiddenWindow(Quit);
            var _ = hiddenWindow.Handle;
            logo = LoadLogo();
            if (core.Staff) { StartStaff(); return; }
            var menu = new ContextMenuStrip();
            MenuLook.Apply(menu);
            // shown only when the server hands out a newer app; the .msi upgrades the installed one in place
            // chỉ hiện khi máy chủ phát bản app mới hơn; file .msi nâng cấp ngay bản đang cài
            itemUpdate = menu.Items.Add("", null, (a, b) =>
            {
                if (last.UpdateVersion.Length == 0) return;
                if (last.UpdateAuto && core.CanUpdateItself()) { try { File.Delete(core.UpdateFailedFile); } catch { } StartSelfUpdate(last.UpdateVersion); }
                else OpenInBrowser(core.Server + last.UpdatePath);
            });
            itemUpdate.Visible = false;
            itemText = menu.Items.Add("");
            itemText.Enabled = false;
            itemBoard = menu.Items.Add(core.T("Open board"), null, (a, b) => { if (core.Server.Length > 0) OpenInBrowser(core.Server + "/board"); });
            itemQuit = menu.Items.Add(core.T("Quit"), null, (a, b) => Quit());
            tray.ContextMenuStrip = menu;
            tray.Visible = true;
            tray.MouseClick += (a, e) => { if (e.Button == MouseButtons.Left) OpenFromTray(); };
            tray.BalloonTipClicked += (a, b) => OpenFromTray();
            hasToasts = RegisterAppName();
            AfterUpdate();
            // first run: start at login (afterwards the person turns it on or off in the window)
            // lần chạy đầu: tự chạy khi đăng nhập (sau đó người dùng bật tắt trong khung)
            var marker = Path.Combine(core.ConfigDir, "start-at-login-set");
            if (!File.Exists(marker)) { SetStartAtLogin(true); try { core.SavePrivate(marker, "1"); } catch { } }
            timer.Tick += (a, b) => Refresh();
            timer.Start();
            openTimer.Tick += (a, b) => { if (openSignal.WaitOne(0)) OpenFromTray(); };
            openTimer.Start();
            Refresh();
            if (openNow) OpenFromTray();
        }

        // The old PowerShell icon: stop it, remove its Startup shortcut and script files; keep the pairing, the settings and the window's data
        // Bản PowerShell cũ: tắt tiến trình, xoá lối tắt Startup và các file script; giữ phiên ghép, cài đặt và dữ liệu khung
        void CleanUpOldVersion()
        {
            try
            {
                using (var search = new ManagementObjectSearcher("SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name = 'powershell.exe'"))
                    foreach (ManagementObject p in search.Get())
                        if ((p["CommandLine"] as string ?? "").IndexOf("ai-worker-tray.ps1", StringComparison.OrdinalIgnoreCase) >= 0)
                            try { Process.GetProcessById(Convert.ToInt32(p["ProcessId"])).Kill(); } catch { }
            }
            catch { }
            try { File.Delete(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Startup), "AI Worker menu bar.lnk")); } catch { }
            foreach (var f in new[] { "ai-worker-tray.ps1", "menubar-popup.cs", "open-window.vbs", "notification-logo.png", "popup-error.txt" })
                try { File.Delete(Path.Combine(core.ConfigDir, f)); } catch { }
            try { var wv = Path.Combine(core.ConfigDir, "webview2"); if (Directory.Exists(wv)) Directory.Delete(wv, true); } catch { }
        }

        // The logo matching the taskbar: white on a dark taskbar, black on a light one. A company logo (icon-white.png, icon-black.png in the settings folder) wins.
        // Logo hợp với thanh tác vụ: trắng trên thanh tối, đen trên thanh sáng. Logo riêng của công ty (icon-white.png, icon-black.png trong thư mục cài đặt) được dùng trước.
        Image LoadLogo()
        {
            var light = 0;
            try { light = Convert.ToInt32(Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "SystemUsesLightTheme", 0)); } catch { }
            var color = light == 1 ? "black" : "white";
            foreach (var f in new[] { Path.Combine(core.ConfigDir, "icon-" + color + ".png"), Path.Combine(Core.InstallDir, "generic-" + color + ".png") })
                try { if (File.Exists(f) && new FileInfo(f).Length <= 20000) return Image.FromFile(f); } catch { }
            return null;
        }

        // The logo, the count on a round badge; the badge turns deep blue when someone waited past the limit; the logo fades without a connection or pairing
        // Logo, số đếm trong chấm tròn; chấm xanh lam đậm khi có người chờ quá hạn; logo mờ khi mất kết nối hay chưa ghép
        Icon MakeIcon(string state, int count)
        {
            using (var bmp = new Bitmap(32, 32))
            {
                using (var g = Graphics.FromImage(bmp))
                {
                    g.SmoothingMode = SmoothingMode.AntiAlias;
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    if (logo != null)
                    {
                        var attrs = new ImageAttributes();
                        if (state == "off" || state == "pair") attrs.SetColorMatrix(new ColorMatrix { Matrix33 = 0.4f });
                        g.DrawImage(logo, new Rectangle(0, 0, 32, 32), 0, 0, logo.Width, logo.Height, GraphicsUnit.Pixel, attrs);
                    }
                    else g.FillEllipse(Brushes.Gray, 4, 4, 24, 24);
                    if (count > 0)
                    {
                        var badge = state == "long" ? Color.FromArgb(26, 86, 200) : Color.FromArgb(200, 40, 40);
                        using (var brush = new SolidBrush(badge)) g.FillEllipse(brush, 14, 14, 18, 18);
                        using (var font = new Font("Segoe UI", count > 9 ? 8 : 10, FontStyle.Bold))
                        using (var fmt = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
                            g.DrawString(count > 99 ? "99" : count.ToString(), font, Brushes.White, new RectangleF(14, 14, 18, 18), fmt);
                    }
                }
                return Icon.FromHandle(bmp.GetHicon());
            }
        }

        // what the page's Settings tab shows: start at login, this app's version, when the server last answered, a newer version
        // những gì thẻ Cài đặt của trang hiện: tự chạy khi đăng nhập, số bản của app, lúc máy chủ trả lời gần nhất, bản mới hơn
        void TellState() => popup?.TellState(StartsAtLogin(), Core.AppVersion, lastChecked, last.UpdateVersion, updating ?? "",
            core.CanUpdateItself() ? (bool?)core.AutoUpdateOn() : null);
        long lastChecked;
        // what the update is doing ("Downloading version 2.3… 40%"), shown in the menu and the window; null when idle
        // việc cập nhật đang làm ("Đang tải bản 2.3… 40%"), hiện trong menu và khung; null khi rảnh
        string updating;

        void SetUpdating(string text)
        {
            updating = text;
            // staff mode has no fixed menu lines: its menu is drawn anew each time it opens
            // chế độ nhân viên không có dòng menu cố định: menu được vẽ lại mỗi lần mở
            if (itemUpdate == null) return;
            itemUpdate.Visible = text != null || last.UpdateVersion.Length > 0;
            itemUpdate.Enabled = text == null;
            itemUpdate.Text = text ?? core.T("Update to version {v}").Replace("{v}", last.UpdateVersion);
            TellState();
        }

        // Download and check on a background thread, then hand over to a small script that waits for this app to quit, runs the .msi
        // quietly with this server's address (Windows puts the old version back if it fails) and opens the app again
        // Tải và kiểm ở luồng nền, rồi giao cho một script nhỏ chờ app này thoát, chạy file .msi lặng lẽ kèm địa chỉ máy chủ này
        // (Windows tự trả bản cũ về nếu hỏng) rồi mở lại app
        void StartSelfUpdate(string version)
        {
            if (updating != null) return;
            SetUpdating(core.T("Checking version {v}…").Replace("{v}", version));
            var ui = SynchronizationContext.Current;
            new Thread(() =>
            {
                try
                {
                    var msi = core.FetchUpdate(version, pct => ui.Post(_ => SetUpdating(core.T("Downloading version {v}… {p}%").Replace("{v}", version).Replace("{p}", pct.ToString())), null));
                    ui.Post(_ => InstallUpdate(msi, version), null);
                }
                catch (Exception e)
                {
                    ui.Post(_ =>
                    {
                        try { core.SavePrivate(core.UpdateFailedFile, version); } catch { }
                        SetUpdating(null);
                        Notify(core.T("Could not update to version {v}").Replace("{v}", version), core.T("Still on version {v}: {why}").Replace("{v}", Core.AppVersion).Replace("{why}", e.Message), "");
                    }, null);
                }
            }) { IsBackground = true }.Start();
        }

        void InstallUpdate(string msi, string version)
        {
            SetUpdating(core.T("Installing version {v}…").Replace("{v}", version));
            try { core.SavePrivate(core.UpdateFromFile, Core.AppVersion); } catch { }
            var script = Path.Combine(Path.GetDirectoryName(msi), "install.cmd");
            // a staff computer lists only "AI Worker plugin" in Installed apps: removing it removes this app too (install-tray.ps1 -Remove)
            // máy nhân viên chỉ hiện "AI Worker plugin" trong Installed apps: gỡ nó là gỡ luôn app này (install-tray.ps1 -Remove)
            var hidden = core.Staff ? " ARPSYSTEMCOMPONENT=1" : "";
            // %1 this app's process id, %2 the .msi, %3 the server, %4 the version, %5 the failure marker, %6 the app to open again
            // %1 mã tiến trình của app này, %2 file .msi, %3 máy chủ, %4 số bản, %5 file đánh dấu hỏng, %6 app để mở lại
            File.WriteAllText(script, "@echo off\r\n" +
                ":wait\r\n" +
                "tasklist /FI \"PID eq %~1\" 2>nul | find \"%~1\" >nul && (timeout /t 1 /nobreak >nul & goto wait)\r\n" +
                "msiexec /i \"%~2\" /qn /norestart SERVER=\"%~3\"" + hidden + "\r\n" +
                "if errorlevel 1 (echo %~4> \"%~5\")\r\n" +
                "start \"\" \"%~6\"\r\n" +
                "del \"%~2\"\r\n", Encoding.ASCII);
            var args = "/c \"\"" + script + "\" " + Process.GetCurrentProcess().Id + " \"" + msi + "\" \"" + core.Server + "\" " + version + " \"" + core.UpdateFailedFile + "\" \"" + ExePath + "\"\"";
            try
            {
                Process.Start(new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "cmd.exe"), args) { UseShellExecute = false, CreateNoWindow = true });
            }
            catch (Exception e)
            {
                SetUpdating(null);
                Notify(core.T("Could not update to version {v}").Replace("{v}", version), core.T("Still on version {v}: {why}").Replace("{v}", Core.AppVersion).Replace("{why}", e.Message), "");
                return;
            }
            Quit();
        }

        // After an update: tell the person it worked, or that Windows kept the old version
        // Sau khi cập nhật: báo người dùng đã xong, hoặc Windows đã giữ bản cũ
        void AfterUpdate()
        {
            string from = "", failed = "";
            try { from = File.Exists(core.UpdateFromFile) ? File.ReadAllText(core.UpdateFromFile).Trim() : ""; } catch { }
            if (from.Length == 0) return;
            try { File.Delete(core.UpdateFromFile); } catch { }
            if (from != Core.AppVersion)
            {
                try { File.Delete(core.UpdateFailedFile); } catch { }
                Notify(core.T("{name} is now version {v}").Replace("{name}", "AI Worker").Replace("{v}", Core.AppVersion), core.T("Updated from version {old}").Replace("{old}", from), "");
                return;
            }
            try { failed = File.Exists(core.UpdateFailedFile) ? File.ReadAllText(core.UpdateFailedFile).Trim() : ""; } catch { }
            if (failed.Length > 0) Notify(core.T("Could not update to version {v}").Replace("{v}", failed), core.T("Still on version {v}: {why}").Replace("{v}", Core.AppVersion).Replace("{why}", core.T("the new version did not start")), "");
        }

        void Refresh()
        {
            var r = core.OneRound();
            last = r;
            if (r.State == "ok" || r.State == "long") lastChecked = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
            var old = tray.Icon;
            tray.Icon = MakeIcon(r.State, r.Count);
            old?.Dispose();
            var tip = "AI Worker: " + r.Text;
            tray.Text = tip.Length > 63 ? tip.Substring(0, 63) : tip;
            itemText.Text = r.Text;
            if (updating == null)
            {
                itemUpdate.Visible = r.UpdateVersion.Length > 0;
                itemUpdate.Text = core.T("Update to version {v}").Replace("{v}", r.UpdateVersion);
            }
            // a signed .msi and nothing against it: update now, quietly, showing only the progress
            // có file .msi có chữ ký và không có gì cản: cập nhật ngay, lặng lẽ, chỉ hiện tiến trình
            var failedBefore = "";
            try { failedBefore = File.Exists(core.UpdateFailedFile) ? File.ReadAllText(core.UpdateFailedFile).Trim() : ""; } catch { }
            if (r.UpdateVersion.Length > 0 && r.UpdateAuto && updating == null && failedBefore != r.UpdateVersion && core.CanUpdateItself() && core.AutoUpdateOn())
            {
                Notify(core.T("A new version of {name} is ready").Replace("{name}", "AI Worker"), core.T("Updating to version {v}…").Replace("{v}", r.UpdateVersion), "");
                StartSelfUpdate(r.UpdateVersion);
            }
            // one notification per new version, remembered across restarts
            // mỗi bản mới chỉ báo một lần, nhớ cả khi app mở lại
            var seen = Path.Combine(core.ConfigDir, "menubar-update-notified");
            if (r.UpdateVersion.Length > 0 && updating == null && (File.Exists(seen) ? File.ReadAllText(seen).Trim() : "") != r.UpdateVersion)
            {
                try { core.SavePrivate(seen, r.UpdateVersion); } catch { }
                Notify(core.T("A new version of {name} is ready").Replace("{name}", "AI Worker"), core.T("Open the icon's menu and choose Update to version {v}").Replace("{v}", r.UpdateVersion), "");
            }
            if (r.Waiting.Count > 0)
                foreach (var (who, minutes) in core.ToNotify(r))
                    Notify(core.T(who.Why == "permission" ? "Waiting for permission" : who.Why == "auth" ? "Sign in to Claude again" : "Waiting for an answer"), core.T("{name} has waited {n} minutes").Replace("{name}", who.Name).Replace("{n}", minutes.ToString()), who.Name);
        }

        // A click on the icon or on a notification: refresh without a notification, then open the window (or the pairing page)
        // Bấm biểu tượng hay bấm thông báo: làm mới không bật thông báo, rồi mở khung (hoặc trang ghép)
        void OpenFromTray()
        {
            opening = true;
            try { Refresh(); } finally { opening = false; }
            if (last.Url.StartsWith(core.Server + "/mini?")) OpenWindow(last.Url);
            else if (last.Url.Length > 0) OpenInBrowser(last.Url);
            else if (last.State == "pair" && Regex.IsMatch(last.Code, @"^\d{8}$")) OpenWindow(core.Server + "/mini/pair#c=" + last.Code);
        }

        // Only this server's own pages, in the default browser
        // Chỉ mở trang của máy chủ này, bằng trình duyệt mặc định
        void OpenInBrowser(string url)
        {
            if (url.StartsWith(core.Server + "/")) try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); } catch { }
        }

        MenuBarPopup NewPopup()
        {
            if (popupFailed) return null;
            try
            {
                var arch = RuntimeInformation.ProcessArchitecture == Architecture.Arm64 ? "arm64" : RuntimeInformation.ProcessArchitecture == Architecture.X86 ? "x86" : "x64";
                var p = new MenuBarPopup(Path.Combine(core.ConfigDir, "popup-data"), Path.Combine(Core.InstallDir, "webview2", arch));
                // the language chosen in the window's Settings also drives the tray menu and the notifications
                // ngôn ngữ chọn trong Cài đặt của khung cũng đổi menu ở khay và thông báo
                p.LanguageChanged += code =>
                {
                    if ((code != "en" && code != "vi") || code == core.Lang) return;
                    core.SaveLang(code);
                    itemBoard.Text = core.T("Open board");
                    itemQuit.Text = core.T("Quit");
                    Refresh();
                };
                p.Hello += TellState;
                p.CheckRequested += () => { Refresh(); TellState(); };
                p.UpdateRequested += () => itemUpdate.PerformClick();
                p.AutoChanged += on => { try { core.SavePrivate(core.AutoUpdateFile, on ? "on" : "off"); } catch { } TellState(); };
                p.UninstallRequested += RemoveApp;
                p.QuitRequested += Quit;
                p.LoginChanged += on => { SetStartAtLogin(on); TellState(); };
                return p;
            }
            catch (Exception e)
            {
                popupFailed = true;
                try { core.SavePrivate(Path.Combine(core.ConfigDir, "popup-error.txt"), e.Message); } catch { }
                return null;
            }
        }

        void OpenWindow(string url)
        {
            // clear the notifications still showing, so nothing sits on top of the window
            // xoá các thông báo còn đang hiện, để không gì đè lên khung
            if (hasToasts) try { Windows.UI.Notifications.ToastNotificationManager.History.Clear(AppId); } catch { }
            if (popup == null) popup = NewPopup();
            if (popup != null)
            {
                try { popup.Open(url, core.Server); return; }
                catch (Exception e) { try { core.SavePrivate(Path.Combine(core.ConfigDir, "popup-error.txt"), e.Message); } catch { } }
            }
            // fallback: a compact Edge window with no address bar, next to the notification area, on a profile of its own
            // dự phòng: cửa sổ Edge gọn, không thanh địa chỉ, sát khay đồng hồ, hồ sơ riêng
            var area = Screen.PrimaryScreen.WorkingArea;
            var edge = new[] { Environment.GetEnvironmentVariable("ProgramFiles(x86)"), Environment.GetEnvironmentVariable("ProgramFiles") }
                .Where(p => p != null).Select(p => Path.Combine(p, @"Microsoft\Edge\Application\msedge.exe")).FirstOrDefault(File.Exists);
            if (edge == null) { OpenInBrowser(url); return; }
            try
            {
                Process.Start(edge, "--app=\"" + url + "\" --window-size=380,480 --window-position=" + (area.Right - 380) + "," + (area.Bottom - 480) +
                    " --user-data-dir=\"" + Path.Combine(core.ConfigDir, "edge-window") + "\" --no-first-run --no-default-browser-check");
            }
            catch { }
        }

        // Start at login: a value in the user's Run key (no admin rights)
        // Tự chạy khi đăng nhập: một giá trị trong khoá Run của người dùng (không cần quyền quản trị)
        bool StartsAtLogin()
        {
            try { using (var k = Registry.CurrentUser.OpenSubKey(RunKey)) return k?.GetValue("AI Worker") != null; } catch { return false; }
        }

        void SetStartAtLogin(bool on)
        {
            try
            {
                using (var k = Registry.CurrentUser.CreateSubKey(RunKey))
                    if (on) k.SetValue("AI Worker", "\"" + ExePath + "\""); else k.DeleteValue("AI Worker", false);
            }
            catch { }
        }

        // Notifications named AI Worker with the G logo: the app name is registered in the user's key; a click on one runs the exe again with --open
        // Thông báo mang tên AI Worker và logo G: tên app đăng ký trong khoá của người dùng; bấm thông báo chạy lại exe với --open
        bool RegisterAppName()
        {
            try
            {
                using (var k = Registry.CurrentUser.CreateSubKey(@"Software\Classes\AppUserModelId\" + AppId))
                {
                    k.SetValue("DisplayName", "AI Worker");
                    var logoFile = Path.Combine(Core.InstallDir, "app-icon.png");
                    if (File.Exists(logoFile)) k.SetValue("IconUri", logoFile);
                }
                using (var k = Registry.CurrentUser.CreateSubKey(@"Software\Classes\ai-worker-open"))
                {
                    k.SetValue("", "URL:AI Worker");
                    k.SetValue("URL Protocol", "");
                }
                using (var k = Registry.CurrentUser.CreateSubKey(@"Software\Classes\ai-worker-open\shell\open\command"))
                    k.SetValue("", "\"" + ExePath + "\" --open");
                return true;
            }
            catch { return false; }
        }

        // The round badge in a notification: the first letter of the person's name on a colour fixed by the name (same rule as the Mac and Ubuntu apps)
        // Ô tròn trong thông báo: chữ cái đầu của tên trên một màu cố định theo tên (cùng quy tắc với app Mac và Ubuntu)
        string Avatar(string name)
        {
            try
            {
                var letter = "?";
                foreach (var c in name) if (char.IsLetterOrDigit(c)) { letter = c.ToString().ToUpper(); break; }
                var sum = Encoding.UTF8.GetBytes(name).Sum(b => (int)b);
                var color = AvatarColors[sum % AvatarColors.Length];
                var dir = Path.Combine(core.ConfigDir, "avatars");
                var path = Path.Combine(dir, ((int)letter[0]).ToString("x") + "-" + color.Substring(1) + ".png");
                if (File.Exists(path)) return path;
                Directory.CreateDirectory(dir);
                const int size = 128;
                using (var bmp = new Bitmap(size, size))
                {
                    using (var g = Graphics.FromImage(bmp))
                    {
                        g.SmoothingMode = SmoothingMode.AntiAlias;
                        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
                        using (var fill = new SolidBrush(ColorTranslator.FromHtml(color))) g.FillEllipse(fill, 0, 0, size, size);
                        using (var font = new Font("Segoe UI", size * 0.5f, FontStyle.Bold, GraphicsUnit.Pixel))
                        using (var fmt = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
                            g.DrawString(letter, font, Brushes.White, new RectangleF(0, 0, size, size), fmt);
                    }
                    bmp.Save(path, ImageFormat.Png);
                }
                return path;
            }
            catch { return null; }
        }

        void Notify(string title, string body, string who)
        {
            // the window is open: the person already sees the list, so no notification on top of it
            // khung đang mở: người dùng đã thấy danh sách, khỏi bật thông báo đè lên
            if (opening || (popup != null && popup.IsOpen)) return;
            if (hasToasts)
            {
                try
                {
                    // the text goes into the XML escaped, so a name never becomes a tag
                    // chữ đưa vào XML đã được thoát ký tự, nên tên người không thành thẻ XML
                    var img = "";
                    var a = string.IsNullOrEmpty(who) ? null : Avatar(who);
                    if (a != null) img = "<image placement=\"appLogoOverride\" hint-crop=\"circle\" src=\"" + SecurityElement.Escape(new Uri(a).AbsoluteUri) + "\"/>";
                    var xml = "<toast launch=\"ai-worker-open:window\" activationType=\"protocol\"><visual><binding template=\"ToastGeneric\"><text>" +
                        SecurityElement.Escape(title) + "</text><text>" + SecurityElement.Escape(body) + "</text>" + img + "</binding></visual></toast>";
                    var doc = new Windows.Data.Xml.Dom.XmlDocument();
                    doc.LoadXml(xml);
                    Windows.UI.Notifications.ToastNotificationManager.CreateToastNotifier(AppId).Show(new Windows.UI.Notifications.ToastNotification(doc));
                    return;
                }
                catch { hasToasts = false; }
            }
            tray.ShowBalloonTip(8000, title, body, ToolTipIcon.None);
        }

        // ---- staff mode: Open board, Tunnel, when usage was last sent, Start at login, Language, Quit; updates with this computer's own key ----
        // ---- chế độ nhân viên: Mở bảng, Tunnel, lần gửi số liệu gần nhất, Tự chạy khi đăng nhập, Ngôn ngữ, Thoát; tự cập nhật bằng khoá riêng của máy ----

        // while Tunnel is being switched, or the server asked about a new app: a second click does not ask again
        // trong lúc đang bật tắt Tunnel, hay đang hỏi máy chủ app mới: bấm lần nữa không hỏi lại
        bool switchingTunnel, checkingStaff;

        void StartStaff()
        {
            var menu = new ContextMenuStrip();
            MenuLook.Apply(menu);
            // drawn anew each time it opens, so the update line and the last-sent time are current
            // vẽ lại mỗi lần mở, để dòng cập nhật và giờ gửi gần nhất luôn mới
            menu.Opening += (a, e) => { FillStaffMenu(menu); e.Cancel = false; };
            FillStaffMenu(menu);
            tray.ContextMenuStrip = menu;
            tray.Icon = MakeIcon("ok", 0);
            tray.Text = "AI Worker";
            tray.Visible = true;
            tray.MouseClick += (a, e) => { if (e.Button == MouseButtons.Left) ShowStaffMenu(); };
            hasToasts = RegisterAppName();
            AfterUpdate();
            var marker = Path.Combine(core.ConfigDir, "start-at-login-set");
            if (!File.Exists(marker)) { SetStartAtLogin(true); try { core.SavePrivate(marker, "1"); } catch { } }
            timer.Interval = 60000;
            timer.Tick += (a, b) => { timer.Interval = 6 * 3600 * 1000; CheckStaffUpdate(); };
            timer.Start();
            // opening the app again (or clicking a notification) shows the menu in the running copy
            // mở app lần nữa (hay bấm thông báo) thì bản đang chạy hiện menu
            openTimer.Tick += (a, b) => { if (openSignal.WaitOne(0)) ShowStaffMenu(); };
            openTimer.Start();
            if (Core.HasTunnel)
            {
                doorTimer.Tick += (a, b) => WatchDoor();
                doorTimer.Start();
            }
        }

        // The menu at the icon on a left click too: NotifyIcon shows it only on a right click by itself
        // Menu ở biểu tượng cả khi bấm chuột trái: NotifyIcon tự nó chỉ hiện menu khi bấm chuột phải
        void ShowStaffMenu()
        {
            try { typeof(NotifyIcon).GetMethod("ShowContextMenu", System.Reflection.BindingFlags.Instance | System.Reflection.BindingFlags.NonPublic)?.Invoke(tray, null); }
            catch { }
        }

        void FillStaffMenu(ContextMenuStrip menu)
        {
            menu.Items.Clear();
            if (updating != null)
            {
                menu.Items.Add(updating).Enabled = false;
                menu.Items.Add(new ToolStripSeparator());
            }
            else if (last.UpdateVersion.Length > 0 && core.CanUpdateItself())
            {
                var version = last.UpdateVersion;
                menu.Items.Add(core.T("Update to version {v}").Replace("{v}", version), null, (a, b) => { try { File.Delete(core.UpdateFailedFile); } catch { } StartSelfUpdate(version); });
                menu.Items.Add(new ToolStripSeparator());
            }
            menu.Items.Add(core.T("Open board"), null, (a, b) => OpenBoard());
            if (Core.HasTunnel)
            {
                // asked each time the menu opens: the service answers at once, it is on this computer
                // hỏi mỗi lần mở menu: dịch vụ trả lời ngay, nó ở trên máy này
                var st = switchingTunnel ? null : Core.TunnelAsk("status", 700);
                var on = st != null && st.TryGetValue("on", out var o) && o is bool b0 && b0;
                // staff keep Tunnel on (packaging/tunnel/serve.go staffMay): the item only turns it back on when it is off
                // nhân viên giữ Tunnel bật (packaging/tunnel/serve.go staffMay): mục này chỉ bật lại khi nó đang tắt
                var tunnel = new ToolStripMenuItem(core.T("Tunnel")) { Checked = on, Enabled = !switchingTunnel && !on };
                tunnel.Click += (a, b) => SwitchTunnel();
                menu.Items.Add(tunnel);
                var line = switchingTunnel ? core.T("Connecting…") : core.TunnelLine(st);
                if (line.Length > 0) menu.Items.Add(line).Enabled = false;
                AddDoorMenu(menu, st);
            }
            var sent = core.LastSentLine();
            if (sent.Length > 0) menu.Items.Add(sent).Enabled = false;
            menu.Items.Add(new ToolStripSeparator());
            var login = new ToolStripMenuItem(core.T("Start at login")) { Checked = StartsAtLogin() };
            login.Click += (a, b) => SetStartAtLogin(!StartsAtLogin());
            menu.Items.Add(login);
            var language = new ToolStripMenuItem(core.T("Language"));
            foreach (var (code, name) in new[] { ("en", "English"), ("vi", "Tiếng Việt") }) // i18n-allow
            {
                var item = new ToolStripMenuItem(name) { Checked = core.Lang == code };
                item.Click += (a, b) => { if (core.Lang != code) core.SaveLang(code); };
                language.DropDownItems.Add(item);
            }
            MenuLook.Apply((ToolStripDropDownMenu)language.DropDown);
            menu.Items.Add(language);
            menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(core.T("Quit"), null, (a, b) => Quit());
        }

        // ---- letting admins in without asking (packaging/tunnel/viewopen.go): the Tunnel service holds the door, this app only asks it ----
        // ---- cho quản trị vào không cần hỏi (packaging/tunnel/viewopen.go): dịch vụ Tunnel giữ cửa, app này chỉ hỏi nó ----

        // the door's last known end (Unix seconds, 0 closed), whether a session was on, whether the 10-minute notice was given
        // giờ đóng cửa biết gần nhất (giây Unix, 0 là đóng), có phiên không, đã báo trước 10 phút chưa
        long doorUntil;
        bool doorSession, doorWarned, doorBusy;
        readonly System.Windows.Forms.Timer doorTimer = new System.Windows.Forms.Timer { Interval = 30000 };

        static Dictionary<string, object> Door(Dictionary<string, object> st) =>
            st != null && st.TryGetValue("viewerOpen", out var v) ? v as Dictionary<string, object> : null;

        static long Num(Dictionary<string, object> d, string key)
        {
            try { return d != null && d.TryGetValue(key, out var v) ? Convert.ToInt64(v, CultureInfo.InvariantCulture) : 0; }
            catch { return 0; }
        }

        // "Let admins in without asking", with its lengths: a length longer than the board allows is greyed out; 0 from the board turns
        // the whole item off. Only on a computer whose Tunnel holds a door.
        // "Cho quản trị vào không cần hỏi", với các thời lượng: thời lượng dài hơn mức bảng cho phép thì mờ đi; bảng trả 0 thì cả mục tắt.
        // Chỉ trên máy mà Tunnel có giữ cửa.
        void AddDoorMenu(ContextMenuStrip menu, Dictionary<string, object> st)
        {
            var door = Door(st);
            if (door == null) return;
            long until = Num(door, "until"), max = door.ContainsKey("max") ? Num(door, "max") : -1;
            var item = new ToolStripMenuItem(core.T("Let admins in without asking")) { Checked = until > 0, Enabled = !doorBusy };
            if (max == 0 && until == 0)
            {
                item.DropDownItems.Add(core.T("Turned off by the admins")).Enabled = false;
            }
            else
            {
                var now = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
                var midnight = new DateTimeOffset(DateTime.Today.AddDays(1)).ToUnixTimeSeconds() - now;
                foreach (var (label, arg, seconds) in new[] { (core.T("1 hour"), "3600", 3600L), (core.T("4 hours"), "14400", 14400L), (core.T("8 hours"), "28800", 28800L), (core.T("Until the end of today"), "today", midnight) })
                {
                    // the length picked is ticked, so nobody picks it again thinking it is off (Tunnel 0.6.2 and later say which)
                    // thời lượng đã chọn được tích, để không ai chọn lại vì tưởng chưa bật (Tunnel 0.6.2 trở lên báo đó là mục nào)
                    var choice = new ToolStripMenuItem(label) { Enabled = max < 0 || seconds <= max || arg == "today", Checked = until > 0 && Core.Str(door, "choice") == arg };
                    choice.Click += (a, b) => AskDoor(arg);
                    item.DropDownItems.Add(choice);
                }
                var off = new ToolStripMenuItem(core.T("Off")) { Checked = until == 0, Enabled = until > 0 };
                off.Click += (a, b) => AskDoor("off");
                item.DropDownItems.Add(off);
            }
            MenuLook.Apply((ToolStripDropDownMenu)item.DropDown);
            menu.Items.Add(item);
            if (until > 0) menu.Items.Add(core.T("Admins can come in without asking until {t}").Replace("{t}", Core.Clock(until))).Enabled = false;
        }

        // Asks the service on a background thread: it asks the board, which may take a few seconds
        // Hỏi dịch vụ ở luồng nền: dịch vụ hỏi bảng, có thể mất vài giây
        void AskDoor(string arg)
        {
            if (doorBusy) return;
            doorBusy = true;
            var ui = SynchronizationContext.Current;
            new Thread(() =>
            {
                var st = Core.TunnelAsk("viewer-open " + arg, 25000);
                ui.Post(_ =>
                {
                    doorBusy = false;
                    if (st == null) { StaffAlert(core.T("Tunnel is not responding"), core.T("Restart the computer, then try again. If it keeps happening, ask IT.")); return; }
                    if (Core.Str(st, "error").Length > 0) { StaffAlert(core.T("Let admins in without asking"), core.T(Core.Str(st, "error"))); return; }
                    var until = Num(Door(st), "until");
                    doorUntil = until;
                    doorWarned = false;
                    if (until > 0) Notify(core.T("Admins can come in without asking"), core.T("Admins can come in without asking until {t}").Replace("{t}", Core.Clock(until)), "");
                }, null);
            }) { IsBackground = true }.Start();
        }

        // Every 30 seconds: a notice 10 minutes before the end, at the end, and when a session starts while the door is open
        // Mỗi 30 giây: báo trước 10 phút, báo lúc hết, và báo khi một phiên bắt đầu trong lúc cửa đang mở
        void WatchDoor()
        {
            if (doorBusy) return;
            var ui = SynchronizationContext.Current;
            new Thread(() =>
            {
                var door = Door(Core.TunnelAsk("status", 3000));
                ui.Post(_ =>
                {
                    if (door == null) return;
                    long until = Num(door, "until"), now = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
                    var session = door.TryGetValue("session", out var v) && v is bool b && b;
                    if (doorUntil > 0 && until == 0)
                        Notify(core.T("Admins can no longer come in without asking"), session ? core.T("A session already in goes on until it ends.") : "", "");
                    else if (until > 0 && !doorWarned && until - now <= 600)
                    {
                        doorWarned = true;
                        Notify(core.T("Admins can come in without asking"), core.T("In 10 minutes admins can no longer come in without asking. A session already in goes on."), "");
                    }
                    if (until > 0 && session && !doorSession)
                        Notify(core.T("An admin is controlling this computer"), core.T("Let in without asking. To end it, turn this off in the AI Worker menu."), "");
                    if (until != doorUntil) doorWarned = until > 0 && until - now <= 600;
                    doorUntil = until;
                    doorSession = session;
                }, null);
            }) { IsBackground = true }.Start();
        }

        // The page of this computer's sessions, the one /me opens in Claude
        // Trang các phiên của máy này, trang mà /me mở trong Claude
        void OpenBoard()
        {
            var page = Core.BoardPage();
            if (page.Length == 0) { StaffAlert(core.T("Open Claude once, then try again."), ""); return; }
            try { Process.Start(new ProcessStartInfo(page) { UseShellExecute = true }); }
            catch { StaffAlert(core.T("Could not open the browser."), ""); }
        }

        // Turning Tunnel on brings the card up and waits for the server, which may take a few seconds: done on a background thread
        // Bật Tunnel là dựng card mạng và chờ máy chủ, có thể mất vài giây: làm ở luồng nền
        void SwitchTunnel()
        {
            if (switchingTunnel) return;
            switchingTunnel = true;
            var ui = SynchronizationContext.Current;
            new Thread(() =>
            {
                var st = Core.TunnelAsk("on", 3000);
                ui.Post(_ =>
                {
                    switchingTunnel = false;
                    if (st == null) StaffAlert(core.T("Tunnel is not responding"), core.T("Restart the computer, then try again. If it keeps happening, ask IT."));
                    else if (Core.Str(st, "error").Length > 0) StaffAlert(core.T("Tunnel"), Core.Str(st, "error"));
                }, null);
            }) { IsBackground = true }.Start();
        }

        // Asks the team server on a background thread which app it hands out to staff computers; a newer one installs by itself (the signature
        // is checked in FetchUpdate), and stays in the menu if that fails. Says nothing when the server cannot be reached.
        // Hỏi máy chủ nhóm ở luồng nền xem nó đang phát app nào cho máy nhân viên; bản mới hơn tự cài (chữ ký được kiểm trong FetchUpdate),
        // và nằm lại trong menu nếu cài hỏng. Không báo gì khi không tới được máy chủ.
        void CheckStaffUpdate()
        {
            if (updating != null || checkingStaff) return;
            checkingStaff = true;
            var ui = SynchronizationContext.Current;
            new Thread(() =>
            {
                var version = core.StaffUpdateVersion();
                ui.Post(_ =>
                {
                    checkingStaff = false;
                    if (version == null) return;
                    last.UpdateVersion = version;
                    if (version.Length == 0 || updating != null || !core.CanUpdateItself()) return;
                    var failedBefore = "";
                    try { failedBefore = File.Exists(core.UpdateFailedFile) ? File.ReadAllText(core.UpdateFailedFile).Trim() : ""; } catch { }
                    if (failedBefore != version) StartSelfUpdate(version);
                }, null);
            }) { IsBackground = true }.Start();
        }

        // A message box in front of other windows: a tray app has no window of its own to put it on
        // Hộp thông báo nằm trên các cửa sổ khác: app khay không có cửa sổ riêng để đặt nó lên
        void StaffAlert(string title, string detail)
        {
            using (var owner = new Form { TopMost = true, ShowInTaskbar = false, FormBorderStyle = FormBorderStyle.None, Size = new Size(1, 1), StartPosition = FormStartPosition.Manual, Location = new Point(-2000, -2000) })
            {
                owner.Show();
                MessageBox.Show(owner, detail.Length > 0 ? title + "\n\n" + detail : title, "AI Worker", MessageBoxButtons.OK, MessageBoxIcon.Information);
            }
        }

        void Quit()
        {
            tray.Visible = false;
            Application.Exit();
        }

        [DllImport("msi.dll", CharSet = CharSet.Unicode)] static extern uint MsiEnumRelatedProducts(string upgradeCode, uint reserved, uint index, StringBuilder productCode);

        // Remove the app (the server has already unpaired it): stop starting at login, drop the registrations, then a hidden command deletes the settings and uninstalls the .msi after the app quits
        // Gỡ app (máy chủ đã bỏ ghép): thôi tự chạy, bỏ đăng ký, rồi một lệnh chạy ẩn xoá cài đặt và gỡ gói .msi sau khi app thoát
        void RemoveApp()
        {
            SetStartAtLogin(false);
            foreach (var k in new[] { @"Software\Classes\AppUserModelId\" + AppId, @"Software\Classes\ai-worker-open", @"Software\AI Worker" })
                try { Registry.CurrentUser.DeleteSubKeyTree(k, false); } catch { }
            var steps = new List<string> { "timeout /t 3 /nobreak >nul" };
            // the whole folder goes only when it is the app's own (named ai-worker); otherwise only the app's own files go
            // cả thư mục chỉ khi đúng là thư mục riêng của app (tên ai-worker); thư mục khác thì chỉ xoá các file của app
            if (Path.GetFileName(core.ConfigDir.TrimEnd('\\', '/')) == "ai-worker") steps.Add("rmdir /s /q \"" + core.ConfigDir + "\"");
            else foreach (var f in new[] { "menubar-session", "menubar-pending.json", "menubar-notified.json", "start-at-login-set" }) steps.Add("del /f /q \"" + Path.Combine(core.ConfigDir, f) + "\"");
            var code = new StringBuilder(39);
            if (MsiEnumRelatedProducts(UpgradeCode, 0, 0, code) == 0) steps.Add("msiexec /x " + code + " /qn");
            try
            {
                Process.Start(new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "cmd.exe"),
                    "/c " + string.Join(" & ", steps) + " 2>nul") { CreateNoWindow = true, WindowStyle = ProcessWindowStyle.Hidden, UseShellExecute = false });
            }
            catch { }
            Quit();
        }
    }
}
