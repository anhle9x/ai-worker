// AIWorkerSetup.exe: what the finish screen of AI Worker plugin.msi and its Start menu entry open. It is a window program
// (no console of its own) that runs setup.cmd with no console window either, so the only thing on screen is the installer
// window of install-window.ps1. build-msi.ps1 compiles it with the C# compiler of the .NET Framework that every Windows has.
// AIWorkerSetup.exe: thứ mà màn hình cuối của AI Worker plugin.msi và mục của nó trong menu Start mở. Đây là chương trình cửa sổ
// (không có cửa sổ dòng lệnh riêng) chạy setup.cmd cũng không có cửa sổ dòng lệnh, nên trên màn hình chỉ có cửa sổ cài của
// install-window.ps1. build-msi.ps1 dịch nó bằng trình dịch C# của .NET Framework có sẵn trên mọi máy Windows.
// setup.cmd exits with 8 when the installer window cannot open (no desktop to show it on): then it runs again in a console
// window, where the setup asks its questions in text.
// setup.cmd thoát với mã 8 khi cửa sổ cài không mở được (không có màn hình để hiện): khi đó nó chạy lại trong cửa sổ dòng lệnh,
// nơi bước cài hỏi bằng chữ.
using System;
using System.Diagnostics;
using System.IO;

static class AIWorkerSetup {
  static int Run(string dir, string script, bool hidden) {
    string shell = Environment.GetEnvironmentVariable("ComSpec");
    if (string.IsNullOrEmpty(shell)) shell = "cmd.exe";
    ProcessStartInfo psi = new ProcessStartInfo(shell, "/d /c \"\"" + script + "\"\"");
    psi.UseShellExecute = false;
    psi.WorkingDirectory = dir;
    // hidden: a console with no window; else a program with no console of its own gets a new console window
    // ẩn: một console không có cửa sổ; không thì chương trình không có console riêng sẽ được một cửa sổ dòng lệnh mới
    psi.CreateNoWindow = hidden;
    if (hidden) psi.EnvironmentVariables["AI_WORKER_HIDDEN"] = "1";
    else psi.EnvironmentVariables.Remove("AI_WORKER_HIDDEN");
    using (Process p = Process.Start(psi)) {
      p.WaitForExit();
      return p.ExitCode;
    }
  }

  [STAThread]
  static int Main() {
    string dir = AppDomain.CurrentDomain.BaseDirectory;
    string script = Path.Combine(dir, "setup.cmd");
    int code = Run(dir, script, true);
    if (code == 8) code = Run(dir, script, false);
    return code;
  }
}
