# Try the Windows installer on a clean machine (GitHub Actions, windows-latest): each case gets its own fake user folder,
# Thử file cài Windows trên máy sạch (GitHub Actions, windows-latest): mỗi tình huống một thư mục người dùng giả,
# a fake claude command (it logs the commands called and returns the sign-in state from a file), and prepared answers fed to stdin.
# lệnh claude giả (ghi lại lệnh được gọi, trả trạng thái đăng nhập theo file), câu trả lời soạn sẵn đưa vào stdin.
# Run: pwsh tests/windows/test-install.ps1 -Package <folder with the unzipped AI-Worker>
# Chạy: pwsh tests/windows/test-install.ps1 -Package <thư mục đã giải nén AI-Worker>
param([Parameter(Mandatory = $true)][string]$Package)
$ErrorActionPreference = 'Stop'
$root = Join-Path $env:RUNNER_TEMP 'test-install'
New-Item -ItemType Directory -Force -Path $root | Out-Null
$errors = 0

# Fake claude command: auth status reads %USERPROFILE%\login.json; every command is logged to %USERPROFILE%\commands.log
# Lệnh claude giả: auth status đọc %USERPROFILE%\login.json; mọi lệnh ghi vào %USERPROFILE%\commands.log
$fake = Join-Path $root 'fake'
New-Item -ItemType Directory -Force -Path $fake | Out-Null
Set-Content -Encoding ascii -Path (Join-Path $fake 'claude.cmd') -Value @'
@echo off
echo [claude] %*>> "%USERPROFILE%\commands.log"
if "%1 %2"=="plugin install" if exist "%USERPROFILE%\fail-install" exit /b 1
if not "%1 %2"=="auth status" exit /b 0
if exist "%USERPROFILE%\login.json" (
  type "%USERPROFILE%\login.json"
  exit /b 0
)
echo {"loggedIn": false}
exit /b 1
'@

function Run([string]$name, [hashtable]$opts) {
  # $opts: HasCmd (bool), LoggedIn (email or ''), HasApp (bool), Company (bool), Answers (answers to the PowerShell questions, in order),
  # $opts: HasCmd (bool), LoggedIn (email hoặc ''), HasApp (bool), Company (bool), Answers (câu trả lời cho các câu hỏi PowerShell, theo thứ tự),
  #       HasUser (user.json exists before), Helpers (bool), Lang (en or vi, default en). The cmd "press any key" steps take Enter from stdin.
  #       HasUser (user.json có trước), Helpers (bool), Lang (en hoặc vi, mặc định en). Các lần 'nhấn phím' của cmd lấy Enter từ stdin.
  #       NoLang (no AI_WORKER_LANG: the installer asks it), Window (JSON for AI_WORKER_WINDOW_AUTO: the window opens and clicks through by itself).
  #       NoLang (không có AI_WORKER_LANG: bộ cài tự hỏi), Window (JSON cho AI_WORKER_WINDOW_AUTO: cửa sổ mở ra và tự bấm qua các trang).
  #       Shell (the new setup window, setup\ai-worker-setup.exe, clicks through by itself: AIW_SETUP_AUTO=1, its log in Out).
  #       Shell (cửa sổ cài mới, setup\ai-worker-setup.exe, tự bấm qua: AIW_SETUP_AUTO=1, nhật ký của nó nằm trong Out).
  #       FailInstall (the fake claude fails "plugin install"). With Window, the window keeps a picture of its last page in
  #       $env:RUNNER_TEMP\window-<case>.png (kept by the workflow).
  #       FailInstall (lệnh claude giả báo lỗi ở "plugin install"). Có Window thì cửa sổ giữ ảnh trang cuối ở
  #       $env:RUNNER_TEMP\window-<tình huống>.png (workflow giữ lại).
  $userHome = Join-Path $root $name
  New-Item -ItemType Directory -Force -Path $userHome, "$userHome\AppData\Roaming", "$userHome\AppData\Local", "$userHome\Temp" | Out-Null
  $folder = Join-Path $root "package-$name"
  Copy-Item -Recurse -Force $Package $folder
  if ($opts.Company) { Set-Content -Path (Join-Path $folder 'setup\ASK-NAME') -Value 'test' } else { Remove-Item -ErrorAction SilentlyContinue (Join-Path $folder 'setup\ASK-NAME') }
  if ($opts.LoggedIn) { Set-Content -Encoding utf8 -Path "$userHome\login.json" -Value "{`"loggedIn`": true, `"email`": `"$($opts.LoggedIn)`"}" }
  # the app itself is app-<version>\claude.exe: what an uninstall removes
  # chính app là app-<phiên bản>\claude.exe: thứ bị xoá khi gỡ
  if ($opts.HasApp) { New-Item -ItemType Directory -Force -Path "$userHome\AppData\Local\AnthropicClaude\app-1.0.0" | Out-Null; Set-Content -Path "$userHome\AppData\Local\AnthropicClaude\app-1.0.0\claude.exe" -Value '' }
  # the Claude app from the Microsoft Store (MSIX): its data folder, without the claude command yet
  # app Claude cài từ Microsoft Store (MSIX): thư mục dữ liệu của nó, chưa có lệnh claude
  if ($opts.MsixApp) { New-Item -ItemType Directory -Force -Path "$userHome\AppData\Local\Claude-Data\claude_test" | Out-Null }
  # the email the app's Code tab wrote into .claude.json
  # email mà tab Code của app ghi vào .claude.json
  # the Claude app from the usual installer, with the claude.exe its Code tab downloaded: that one says "not signed in", the sign-in lives in the app
  # app Claude từ bộ cài thường, kèm claude.exe do tab Code tải về: lệnh đó báo "chưa đăng nhập", việc đăng nhập nằm trong app
  if ($opts.AppClaudeExe) {
    # 'msix': the Store app's own copy of AppData, under Packages\Claude_*\LocalCache
    # 'msix': bản AppData riêng của app Store, trong Packages\Claude_*\LocalCache
    if ($opts.AppClaudeExe -eq 'msix') {
      $exeDir = "$userHome\AppData\Local\Packages\Claude_test\LocalCache\Roaming\Claude\claude-code\2.1.0\abc"
    } else {
      New-Item -ItemType Directory -Force -Path "$userHome\AppData\Local\AnthropicClaude\app-1.0.0" | Out-Null
      Set-Content -Path "$userHome\AppData\Local\AnthropicClaude\app-1.0.0\squirrel.exe" -Value ''
      if ($opts.AppClaudeExe -ne 'gone') { Set-Content -Path "$userHome\AppData\Local\AnthropicClaude\app-1.0.0\claude.exe" -Value '' }
      # 'gone': the app was uninstalled; Windows' uninstaller leaves the folders and writes .dead
      # 'gone': app đã gỡ; trình gỡ của Windows để lại các thư mục và ghi file .dead
      # (dated after the app- folder, as on a real machine)
      # (ghi sau thư mục app-, như trên máy thật)
      if ($opts.AppClaudeExe -eq 'again') { Set-Content -Path "$userHome\AppData\Local\AnthropicClaude\.dead" -Value ''; (Get-Item "$userHome\AppData\Local\AnthropicClaude\.dead" -Force).LastWriteTime = (Get-Date).AddHours(-1) }
      # as on a real computer: .dead written the same second as the app- folder, which keeps squirrel.exe but not claude.exe
      # như trên máy thật: .dead ghi cùng giây với thư mục app-, thư mục này còn squirrel.exe nhưng không còn claude.exe
      if ($opts.AppClaudeExe -eq 'gone') { Set-Content -Path "$userHome\AppData\Local\AnthropicClaude\.dead" -Value ''; (Get-Item "$userHome\AppData\Local\AnthropicClaude\app-1.0.0").LastWriteTime = (Get-Item "$userHome\AppData\Local\AnthropicClaude\.dead" -Force).LastWriteTime.AddMilliseconds(300) }
      $exeDir = "$userHome\AppData\Roaming\Claude\claude-code\2.1.0\abc"
    }
    New-Item -ItemType Directory -Force -Path $exeDir | Out-Null
    # a real claude.exe, built with the .NET Framework compiler every Windows has (Add-Type cannot build an .exe in PowerShell 7)
    # một claude.exe thật, dịch bằng trình dịch .NET Framework có sẵn trên mọi máy Windows (Add-Type của PowerShell 7 không dựng được .exe)
    $cs = Join-Path $root "fake-claude-$name.cs"
    Set-Content -Encoding ascii -Path $cs -Value 'public static class P { public static int Main(string[] a) { if (a.Length >= 2 && a[0] == "auth" && a[1] == "status") { System.Console.WriteLine("{\"loggedIn\": false, \"authMethod\": \"none\"}"); return 1; } return 0; } }'
    $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    & $csc /nologo /target:exe "/out:$(Join-Path $exeDir 'claude.exe')" $cs | Out-Null
    if (-not (Test-Path (Join-Path $exeDir 'claude.exe'))) { throw "could not build the fake claude.exe with $csc" }
  }
  # Codex already downloaded by OpenAI's installer, which stopped before making the folder on PATH (no junction, not on PATH)
  # Codex đã được bộ cài OpenAI tải về nhưng dừng trước khi tạo thư mục trên PATH (chưa có junction, chưa có trong PATH)
  if ($opts.CodexRelease) {
    $relBin = "$userHome\.codex\packages\standalone\releases\0.175.0-x86_64-pc-windows-msvc\bin"
    New-Item -ItemType Directory -Force -Path $relBin | Out-Null
    $ccs = Join-Path $root "fake-codex-$name.cs"
    Set-Content -Encoding ascii -Path $ccs -Value 'public static class P { public static int Main(string[] a) { if (a.Length >= 2 && a[0] == "login" && a[1] == "status") { return 1; } return 0; } }'
    $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    & $csc /nologo /target:exe "/out:$(Join-Path $relBin 'codex.exe')" $ccs | Out-Null
    if (-not (Test-Path (Join-Path $relBin 'codex.exe'))) { throw "could not build the fake codex.exe with $csc" }
  }
  # Gemini installed before (agy in %USERPROFILE%\.local\bin), maybe never signed in
  # Gemini đã cài từ trước (agy trong %USERPROFILE%\.local\bin), có thể chưa đăng nhập
  if ($opts.Agy) {
    New-Item -ItemType Directory -Force -Path "$userHome\.local\bin" | Out-Null
    Set-Content -Encoding ascii -Path "$userHome\.local\bin\agy.cmd" -Value '@exit /b 0'
  }
  # Gemini where Antigravity's installer puts it on a real computer, not on this test's PATH
  # Gemini ở chỗ bộ cài Antigravity đặt trên máy thật, không có trong PATH của bài kiểm này
  if ($opts.AgyLocal) {
    New-Item -ItemType Directory -Force -Path "$userHome\AppData\Local\agy\bin" | Out-Null
    Set-Content -Encoding ascii -Path "$userHome\AppData\Local\agy\bin\agy.cmd" -Value '@exit /b 0'
  }
  if ($opts.FailInstall) { Set-Content -Path "$userHome\fail-install" -Value '' }
  if ($opts.DotClaudeEmail) { Set-Content -Encoding utf8 -Path "$userHome\.claude.json" -Value "{`"oauthAccount`": {`"emailAddress`": `"$($opts.DotClaudeEmail)`"}}" }
  if ($opts.HasUser) {
    New-Item -ItemType Directory -Force -Path "$userHome\.local\share\ai-worker" | Out-Null
    Set-Content -Encoding utf8 -Path "$userHome\.local\share\ai-worker\user.json" -Value '{"name":"Cu","account":"cu@example.com"}'
  }
  $stdin = Join-Path $root "stdin-$name.txt"
  [IO.File]::WriteAllText($stdin, ("`r`n" * 10), (New-Object Text.UTF8Encoding $false))
  $answersFile = Join-Path $root "answers-$name.txt"
  [IO.File]::WriteAllText($answersFile, ((@($opts.Answers) | ForEach-Object { "$_`r`n" }) -join ''), (New-Object Text.UTF8Encoding $false))
  $path = 'C:\Windows\System32;C:\Windows;C:\Windows\System32\WindowsPowerShell\v1.0;C:\Windows\System32\Wbem'
  if ($opts.HasCmd) { $path = "$fake;$path" }
  # A stand-in for winget that exits with the given code
  # Bản giả của winget, thoát với mã được chỉ định
  # a fake codex command, for Codex as the AI Lead
  # lệnh codex giả, cho Codex làm AI Lead
  if ($opts.Codex) {
    $codexDir = Join-Path $root "codex-$name"
    New-Item -ItemType Directory -Force -Path $codexDir | Out-Null
    Set-Content -Encoding ascii -Path (Join-Path $codexDir 'codex.cmd') -Value "@echo [codex] %*>> `"%USERPROFILE%\commands.log`"`r`n@exit /b 0"
    $path = "$codexDir;$path"
  }
  if ($null -ne $opts.Winget) {
    $wingetDir = Join-Path $root "winget-$name"
    New-Item -ItemType Directory -Force -Path $wingetDir | Out-Null
    # the fake prints a download line like the real one ("60.0 MB / 120 MB"), for the window's progress bar
    # bản giả in một dòng tải như bản thật ("60.0 MB / 120 MB"), cho thanh tiến trình của cửa sổ
    Set-Content -Path (Join-Path $wingetDir 'winget.cmd') -Value "@echo %* > `"$wingetDir\args.txt`"`r`n@echo   60.0 MB / 120 MB`r`n@exit /b $($opts.Winget)"
    $path = "$wingetDir;$path"
  }
  $envMap = @{
    AI_WORKER_LANG = $(if ($opts.NoLang) { $null } elseif ($opts.Lang) { $opts.Lang } else { 'en' }); AI_WORKER_WINDOW_AUTO = $opts.Window; AI_WORKER_ANSWERS_FILE = $(if ($opts.Shell) { $null } else { $answersFile })
    AIW_SETUP_AUTO = $(if ($opts.Shell) { '1' } else { $null }); AI_WORKER_HIDDEN = $(if ($opts.Shell) { '1' } else { $null }); AIW_SETUP_LOG = $(if ($opts.Shell) { Join-Path $root "shell-$name.txt" } else { $null })
    AI_WORKER_WINDOW_SHOT = $(if ($opts.Window) { Join-Path $env:RUNNER_TEMP "window-$name.png" } else { $null }); AI_WORKER_WINDOW_SCALE = $opts.Scale; USERPROFILE = $userHome; APPDATA = "$userHome\AppData\Roaming"; LOCALAPPDATA = "$userHome\AppData\Local"; TEMP = "$userHome\Temp"; TMP = "$userHome\Temp"; Path = $path
  }
  $saved = @{}
  foreach ($k in $envMap.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $envMap[$k]) }
  # never open a browser on the test machine
  # không mở trình duyệt trên máy chạy thử
  $env:AI_WORKER_NO_OPEN = '1'
  # the coding tools would download Node with winget: left out here
  # công cụ lập trình sẽ tải Node bằng winget: ở đây bỏ qua
  $env:AI_WORKER_DEVTOOLS = 'n'
  if (-not $opts.Helpers) { $env:AI_WORKER_SKIP_HELPERS = '1' } else { Remove-Item Env:AI_WORKER_SKIP_HELPERS -ErrorAction SilentlyContinue }
  try {
    # Each case gets 4 minutes at most: if it hangs (waiting for a key), cut it and print where it waits
    # Mỗi tình huống tối đa 4 phút: treo (chờ phím) thì cắt và in ra chỗ đang chờ
    $outFile = Join-Path $root "out-$name.txt"; $errFile = Join-Path $root "err-$name.txt"
    $p = Start-Process cmd.exe -ArgumentList '/d', '/c', "`"$folder\INSTALL-Windows.bat`"" -RedirectStandardInput $stdin `
      -RedirectStandardOutput $outFile -RedirectStandardError $errFile -NoNewWindow -PassThru
    if (-not $p.WaitForExit(240000)) {
      & taskkill.exe /T /F /PID $p.Id | Out-Null
      $exitCode = 'HUNG'
    } else { $exitCode = $p.ExitCode }
    $out = (Get-Content -Raw -ErrorAction SilentlyContinue $outFile) + (Get-Content -Raw -ErrorAction SilentlyContinue $errFile)
    # what the new setup window saw, page by page (Shell)
    # những gì cửa sổ cài mới thấy, từng trang (Shell)
    if ($opts.Shell) { $out += [string](Get-Content -Raw -Encoding utf8 -ErrorAction SilentlyContinue (Join-Path $root "shell-$name.txt")) }
  } finally {
    foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
  }
  $userFile = Join-Path $userHome '.local\share\ai-worker\user.json'
  return [pscustomobject]@{
    Name = $name; ExitCode = $exitCode; Out = $out
    User = $(if (Test-Path $userFile) { [IO.File]::ReadAllText($userFile).Trim() } else { '' })
    Cmds = $(if (Test-Path "$userHome\commands.log") { Get-Content -Raw "$userHome\commands.log" } else { '' })
    Home = $userHome
  }
}

function Check($result, [string]$label, [scriptblock]$cond) {
  $ok = $false
  try { $ok = [bool](& $cond $result) } catch { $ok = $false }
  if ($ok) { Write-Host "  PASS  $label" } else {
    Write-Host "  FAIL  $label"
    $script:errors++
    Write-Host '---- installer window ----'; Write-Host $result.Out
    Write-Host "---- user.json: $($result.User)"; Write-Host "---- commands: $($result.Cmds)"
  }
}

Write-Host '== W0 every PowerShell file of the package parses (Windows PowerShell 5, the one the installer runs)'
foreach ($f in Get-ChildItem -Path (Join-Path $Package 'setup') -Filter '*.ps1') {
  $parseErrors = & powershell -NoProfile -Command "`$e = `$null; `$t = `$null; [void][System.Management.Automation.Language.Parser]::ParseFile('$($f.FullName)', [ref]`$t, [ref]`$e); `$e | ForEach-Object { `$_.Extent.StartLineNumber.ToString() + ': ' + `$_.Message }"
  if ($parseErrors) { Write-Host "  FAIL  $($f.Name): $($parseErrors -join '; ')"; $errors++ } else { Write-Host "  PASS  $($f.Name)" }
}

Write-Host '== W1 normal package, already signed in'
$k = Run 'w1' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Answers = @('') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'calls plugin install' { param($k) $k.Cmds -match 'plugin install ai-worker@ai-worker' }
Check $k 'asks only the AI Lead (no name saved, no answers ran out)' { param($k) -not ($k.User | ConvertFrom-Json).name -and $k.Out -notmatch 'out of answers' }
Check $k 'says it is signed in' { param($k) $k.Out -match 'Claude is signed in: lan@example.com' }
Check $k 'saves the language en' { param($k) ($k.User | ConvertFrom-Json).language -eq 'en' }
Check $k 'saves the Lead, Claude Code' { param($k) ($k.User | ConvertFrom-Json).lead -eq 'claude' }
Check $k 'says to type /me' { param($k) $k.Out -match 'type /me' }

Write-Host '== W2 company package, signed in, Vietnamese name'
$k = Run 'w2' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Company = $true; Answers = @('1', 'Nguyễn Thị Lan') } # i18n-allow
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'saves the name with accents, the detected email and the language' { param($k) ($k.User | ConvertFrom-Json).name -eq 'Nguyễn Thị Lan' -and ($k.User | ConvertFrom-Json).account -eq 'lan@example.com' -and ($k.User | ConvertFrom-Json).language -eq 'en' } # i18n-allow

Write-Host '== W3 company package, not signed in, no app, declines the browser: no email is asked, it comes with the sign-in'
$k = Run 'w3' @{ HasCmd = $true; Company = $true; Answers = @('1', 'n', 'Minh') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'does not call auth login' { param($k) $k.Cmds -notmatch 'auth login' }
Check $k 'says the email is picked up later' { param($k) $k.Out -match 'picked up by itself when you sign in' }
Check $k 'saves the name and an empty email' { param($k) ($k.User | ConvertFrom-Json).name -eq 'Minh' -and ($k.User | ConvertFrom-Json).account -eq '' }

Write-Host '== W4 company package: Enter keeps the display name offered, the name of the Windows account'
$k = Run 'w4' @{ HasCmd = $true; LoggedIn = 'tuan@example.com'; Company = $true; Answers = @('1', '') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'offers a display name' { param($k) $k.Out -match 'Display name \[.+\]' }
Check $k 'saves the name offered' { param($k) [bool]($k.User | ConvertFrom-Json).name }

Write-Host '== W5 Claude is not installed at all, the user declines the install'
$k = Run 'w5' @{ Answers = @('', 'n') }
Check $k 'exit 1' { param($k) $k.ExitCode -eq 1 }
Check $k 'tells the user to download Claude Desktop' { param($k) $k.Out -match 'Claude is not installed on this computer' }

Write-Host '== W5b no Claude, agrees, winget installs it'
$k = Run 'w5b' @{ Winget = 0; Answers = @('', '') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'calls winget for the Anthropic package' { param($k) (Get-Content (Join-Path $root 'winget-w5b\args.txt') -Raw) -match 'install --id Anthropic\.Claude --exact' }
Check $k 'tells the user to sign in and run again' { param($k) $k.Out -match 'Claude Desktop is installed' }
Write-Host '== W5c no Claude, agrees, winget fails'
$k = Run 'w5c' @{ Winget = 5; Answers = @('', 'y') }
Check $k 'exit 1' { param($k) $k.ExitCode -eq 1 }
Check $k 'falls back to the download link' { param($k) $k.Out -match 'claude\.com/download' }
Write-Host '== W5d no Claude, agrees, no winget'
$k = Run 'w5d' @{ Answers = @('', 'y') }
Check $k 'exit 1' { param($k) $k.ExitCode -eq 1 }
Check $k 'says winget is missing' { param($k) $k.Out -match 'no winget' }
Write-Host '== W5e the package id still exists at Microsoft'
$real = (Get-Command winget -ErrorAction SilentlyContinue).Source
if ($real) { $show = & $real show --id Anthropic.Claude --exact --accept-source-agreements 2>&1 | Out-String; Write-Host ($show.Substring(0, [Math]::Min(300, $show.Length))); if ($show -match 'Anthropic') { Write-Host '  PASS  winget knows Anthropic.Claude' } else { Write-Host '  FAIL  winget does not know Anthropic.Claude'; $errors++ } } else { Write-Host '  SKIP  this runner has no winget' }
Write-Host '== W6 app but no claude command: copies the commands to paste'
$k = Run 'w6' @{ HasApp = $true; Answers = @('1', '') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'explains how to paste the command' { param($k) $k.Out -match 'Command copied' }
Check $k 'copied the plugin into the user folder' { param($k) Test-Path (Join-Path $k.Home 'claude-plugins-ai-worker\ai-worker\.claude-plugin\plugin.json') }

Write-Host '== W6b the Claude app from the Microsoft Store (MSIX), no claude command yet: seen as installed, copies the commands to paste'
$k = Run 'w6b' @{ MsixApp = $true; Answers = @('1', '') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'does not say Claude is missing' { param($k) $k.Out -notmatch 'not on this computer|not installed on this computer' }
Check $k 'explains how to paste the command' { param($k) $k.Out -match 'Command copied' }
Check $k 'copied the plugin into the user folder' { param($k) Test-Path (Join-Path $k.Home 'claude-plugins-ai-worker\ai-worker\.claude-plugin\plugin.json') }

Write-Host '== W6c Store app, the claude command says not signed in (the sign-in lives in the app): the email comes from .claude.json'
$k = Run 'w6c' @{ MsixApp = $true; HasCmd = $true; DotClaudeEmail = 'lan@example.com'; Company = $true; Answers = @('1', 'Lan') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'says it is signed in, without offering the browser' { param($k) $k.Out -match 'Claude is signed in: lan@example.com' -and $k.Out -notmatch 'Open the browser to sign in' }
Check $k 'saves the email and the name' { param($k) ($k.User | ConvertFrom-Json).account -eq 'lan@example.com' -and ($k.User | ConvertFrom-Json).name -eq 'Lan' }

Write-Host '== W6d Claude app from the usual installer (winget, claude.com), its claude.exe says not signed in: the email comes from .claude.json'
$k = Run 'w6d' @{ AppClaudeExe = 'roaming'; DotClaudeEmail = 'lan@example.com'; Company = $true; Answers = @('1', 'Lan') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'says it is signed in, without offering the browser' { param($k) $k.Out -match 'Claude is signed in: lan@example.com' -and $k.Out -notmatch 'Open the browser to sign in' }
Check $k 'saves the email and the name' { param($k) ($k.User | ConvertFrom-Json).account -eq 'lan@example.com' -and ($k.User | ConvertFrom-Json).name -eq 'Lan' }

Write-Host '== W6e Store app whose Claude Code sits in its own copy of AppData (Packages\Claude_*\LocalCache): found, and the email comes from .claude.json'
$k = Run 'w6e' @{ AppClaudeExe = 'msix'; DotClaudeEmail = 'lan@example.com'; Company = $true; Answers = @('1', 'Lan') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'says it is signed in, without offering the browser' { param($k) $k.Out -match 'Claude is signed in: lan@example.com' -and $k.Out -notmatch 'Open the browser to sign in' }
Check $k 'saves the email and the name' { param($k) ($k.User | ConvertFrom-Json).account -eq 'lan@example.com' -and ($k.User | ConvertFrom-Json).name -eq 'Lan' }

Write-Host '== W6f the Claude app was uninstalled, its claude.exe, .claude.json and installer folder (with .dead) are left: Claude is missing'
$k = Run 'w6f' @{ AppClaudeExe = 'gone'; DotClaudeEmail = 'lan@example.com'; Answers = @('', 'n') }
Check $k 'exit 1' { param($k) $k.ExitCode -eq 1 }
Check $k 'tells the user to download Claude Desktop' { param($k) $k.Out -match 'Claude is not installed on this computer' }
Check $k 'does not say it is signed in' { param($k) $k.Out -notmatch 'Claude is signed in' }
Check $k 'lists Claude Code as not installed' { param($k) $k.Out -match 'Claude Code \(not installed\)' }

Write-Host '== W6g the Claude app uninstalled then installed again: app-<version>\claude.exe is back, so the app counts'
$k = Run 'w6g' @{ AppClaudeExe = 'again'; DotClaudeEmail = 'lan@example.com'; Company = $true; Answers = @('1', 'Lan') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'says it is signed in' { param($k) $k.Out -match 'Claude is signed in: lan@example.com' }

Write-Host '== W7 reinstall when a name already exists'
$k = Run 'w7' @{ HasCmd = $true; LoggedIn = 'cu@example.com'; Company = $true; HasUser = $true; Answers = @('1') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'keeps the old name' { param($k) ($k.User | ConvertFrom-Json).name -eq 'Cu' }
Check $k 'adds the language and keeps the account' { param($k) ($k.User | ConvertFrom-Json).language -eq 'en' -and ($k.User | ConvertFrom-Json).account -eq 'cu@example.com' }

Write-Host '== W8 helper AI assistants: real Codex install, declines Codex sign-in, declines Gemma, no Gemini'
$k = Run 'w8' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Helpers = $true; Answers = @('1', 'n', 'n', '') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'Codex is installed' { param($k) $k.Out -match 'ChatGPT \(Codex\): needs sign-in|ChatGPT \(Codex\): installed' }
Check $k 'Gemma: offers one size or gives the reason' { param($k) $k.Out -match 'install version gemma4:|Gemma: not installed' }
Check $k 'Gemini is not installed' { param($k) $k.Out -match 'Gemini: not installed' }

Write-Host '== W8b Codex already downloaded, not on PATH: finished from the release folder, OpenAI installer not run again'
$k = Run 'w8b' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Helpers = $true; CodexRelease = $true; Answers = @('1', 'n', 'n', '') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'does not run the OpenAI installer' { param($k) $k.Out -notmatch 'Installing Codex CLI' }
Check $k 'says Codex is ready' { param($k) $k.Out -match 'Codex is ready' }
Check $k 'Codex counts as installed' { param($k) $k.Out -match 'ChatGPT \(Codex\): needs sign-in|ChatGPT \(Codex\): installed' -and $k.Out -notmatch 'could not install' }
Check $k 'makes the folder on PATH' { param($k) Test-Path (Join-Path $k.Home 'AppData\Local\Programs\OpenAI\Codex\bin\codex.exe') }

Write-Host '== W9 Vietnamese: AI_WORKER_LANG=vi shows Vietnamese and saves vi'
$k = Run 'w9' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Lang = 'vi'; Answers = @('1') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'prints the Vietnamese sign-in line' { param($k) $k.Out -match 'Claude đã đăng nhập: lan@example.com' } # i18n-allow
Check $k 'saves the language vi' { param($k) ($k.User | ConvertFrom-Json).language -eq 'vi' }

Write-Host '== W11 Codex as the AI Lead, no team board: the skills go to .agents\skills, the plugin still goes into Claude Code'
$k = Run 'w11' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Codex = $true; Answers = @('2') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'saves the Lead, Codex' { param($k) ($k.User | ConvertFrom-Json).lead -eq 'codex' }
Check $k 'copies the skills for Codex' { param($k) Test-Path (Join-Path $k.Home '.agents\skills\qa-test\SKILL.md') }
Check $k 'the plugin still goes into Claude Code' { param($k) $k.Cmds -match 'plugin install ai-worker@ai-worker' }
Check $k 'says to open Codex' { param($k) $k.Out -match 'Open Codex as usual' }

# UNINSTALL-Windows.bat on a computer set up by case $name: $answer is typed at "Remove it? (y/N)"
# UNINSTALL-Windows.bat trên máy đã cài ở tình huống $name: $answer là câu gõ vào "Remove it? (y/N)"
function Remove-Case([string]$name, [string]$answer) {
  $userHome = Join-Path $root $name
  $folder = Join-Path $root "package-$name"
  $stdin = Join-Path $root "stdin-remove-$name.txt"
  [IO.File]::WriteAllText($stdin, ("`r`n" * 5), (New-Object Text.UTF8Encoding $false))
  $answersFile = Join-Path $root "answers-remove-$name.txt"
  [IO.File]::WriteAllText($answersFile, "$answer`r`n", (New-Object Text.UTF8Encoding $false))
  Remove-Item -ErrorAction SilentlyContinue "$userHome\commands.log"
  $envMap = @{ AI_WORKER_LANG = 'en'; AI_WORKER_ANSWERS_FILE = $answersFile; USERPROFILE = $userHome; APPDATA = "$userHome\AppData\Roaming"; LOCALAPPDATA = "$userHome\AppData\Local"; Path = "$fake;C:\Windows\System32;C:\Windows;C:\Windows\System32\WindowsPowerShell\v1.0" }
  $saved = @{}
  foreach ($k in $envMap.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $envMap[$k]) }
  try {
    $outFile = Join-Path $root "out-remove-$name.txt"
    $p = Start-Process cmd.exe -ArgumentList '/d', '/c', "`"$folder\UNINSTALL-Windows.bat`"" -RedirectStandardInput $stdin `
      -RedirectStandardOutput $outFile -RedirectStandardError (Join-Path $root "err-remove-$name.txt") -NoNewWindow -PassThru
    if (-not $p.WaitForExit(120000)) { & taskkill.exe /T /F /PID $p.Id | Out-Null; $exitCode = 'HUNG' } else { $exitCode = $p.ExitCode }
  } finally { foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) } }
  return [pscustomobject]@{
    Name = $name; ExitCode = $exitCode; Out = (Get-Content -Raw -ErrorAction SilentlyContinue $outFile); User = ''; Home = $userHome
    Cmds = $(if (Test-Path "$userHome\commands.log") { Get-Content -Raw "$userHome\commands.log" } else { '' })
  }
}

Write-Host '== W10 UNINSTALL-Windows.bat: answering no changes nothing, answering y removes the plugin and keeps user.json'
$null = Run 'w10' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Company = $true; Answers = @('1', 'Lan') }
$k = Remove-Case 'w10' ''
Check $k 'no: exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'no: the plugin folder stays' { param($k) Test-Path (Join-Path $k.Home 'claude-plugins-ai-worker\ai-worker\.claude-plugin\plugin.json') }
Check $k 'no: claude is not asked to uninstall' { param($k) $k.Cmds -notmatch 'plugin uninstall' }
$k = Remove-Case 'w10' 'y'
Check $k 'y: exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'y: unregisters the plugin and the marketplace' { param($k) $k.Cmds -match 'plugin uninstall ai-worker@ai-worker' -and $k.Cmds -match 'plugin marketplace remove ai-worker' }
Check $k 'y: the plugin folder with company.json is gone' { param($k) -not (Test-Path (Join-Path $k.Home 'claude-plugins-ai-worker')) }
Check $k 'y: user.json stays' { param($k) Test-Path (Join-Path $k.Home '.local\share\ai-worker\user.json') }
Check $k 'y: says done' { param($k) $k.Out -match 'Done\. If Claude Code is open' }

Write-Host '== W12 the installer window (company package, no language given): it opens, picks Vietnamese, Claude Code and a name, and the install goes on'
$k = Run 'w12' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Company = $true; NoLang = $true; Window = '{"lang": "vi", "lead": "claude", "name": "Nguyễn Văn An"}' } # i18n-allow
if ($k.Out -match '\[window\] .*(UserInteractive|modal dialog|desktop)') {
  # this runner has no desktop to show a window on: the text questions are tested above
  # máy chạy thử không có màn hình để hiện cửa sổ: các câu hỏi bằng chữ đã được kiểm ở trên
  Write-Host "  SKIP  no desktop on this runner: $(([regex]::Match($k.Out, '\[window\] [^\r\n]*')).Value)"
} else {
  Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
  Check $k 'goes through the three pages, never stuck' { param($k) $k.Out -match '\[window\] welcome' -and $k.Out -match '\[window\] lead' -and $k.Out -match '\[window\] account' -and $k.Out -notmatch '\[window\] stuck' }
  Check $k 'asks nothing in text' { param($k) $k.Out -notmatch 'Language / |out of answers|Display name|Tên hiển thị \[' } # i18n-allow
  Check $k 'saves the name typed, the detected email, vi and the Lead' { param($k) $u = $k.User | ConvertFrom-Json; $u.name -eq 'Nguyễn Văn An' -and $u.account -eq 'lan@example.com' -and $u.language -eq 'vi' -and $u.lead -eq 'claude' } # i18n-allow
  Check $k 'the rest of the install speaks Vietnamese' { param($k) $k.Out -match 'Claude đã đăng nhập: lan@example.com' } # i18n-allow
  Check $k 'the window takes its Vietnamese words from setup-strings.vi.json' { param($k) $k.Out -match '\[window\] next button: Tiếp tục' } # i18n-allow
  Check $k 'calls plugin install' { param($k) $k.Cmds -match 'plugin install ai-worker@ai-worker' }
  Check $k 'installs inside the window: steps, done, and the Close page' { param($k) $k.Out -match '@@steps copy plugin' -and $k.Out -match '@@done ok' -and $k.Out -match '\[window\] done ok' -and $k.Out -match '\[window\] install' }
  Check $k 'nothing waits in a console' { param($k) $k.Out -notmatch 'Press any key|Nhấn phím bất kỳ|Command copied' } # i18n-allow
}

Write-Host '== W14 the installer window with the helpers page: all helpers unticked, and nothing is asked in text afterwards'
$k = Run 'w14' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Helpers = $true; Window = '{"lang": "en", "lead": "claude", "helpers": {"codex": false, "gemma": false, "gemini": false, "open": false}}' }
if ($k.Out -match '\[window\] .*(UserInteractive|modal dialog|desktop)') {
  Write-Host "  SKIP  no desktop on this runner"
} else {
  Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
  Check $k 'shows the helpers page, never stuck' { param($k) $k.Out -match '\[window\] helpers' -and $k.Out -notmatch '\[window\] stuck' }
  Check $k 'asks nothing in text' { param($k) $k.Out -notmatch 'out of answers|\(Enter = yes|\(type y = yes' }
  Check $k 'skips Codex' { param($k) $k.Out -match 'ChatGPT \(Codex\): not chosen' }
  Check $k 'skips Gemma' { param($k) $k.Out -match 'Gemma: skipped|Gemma: not installed|Gemma: .* is already there' }
  Check $k 'skips Gemini' { param($k) $k.Out -match 'Gemini: not installed|Gemini: installed' }
  Check $k 'runs the helpers as a step of the window, which ends on its Close page' { param($k) $k.Out -match '@@step helpers' -and $k.Out -match '\[window\] done ok' }
  Check $k 'nothing waits in a console' { param($k) $k.Out -notmatch 'Press any key|Command copied' }
}

Write-Host '== W15 the installer window, no Claude at all: Install Claude runs winget from the window, no [Y/n] question in the console'
$k = Run 'w15' @{ Winget = 0; Window = '{"lang": "en", "lead": "claude"}' }
if ($k.Out -match '\[window\] .*(UserInteractive|modal dialog|desktop)') {
  Write-Host "  SKIP  no desktop on this runner"
} else {
  Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
  Check $k 'never stuck' { param($k) $k.Out -notmatch '\[window\] stuck' }
  Check $k 'winget installs Anthropic.Claude' { param($k) (Get-Content -Raw -ErrorAction SilentlyContinue (Join-Path $root 'winget-w15\args.txt')) -match 'install --id Anthropic\.Claude' }
  Check $k 'no winget question in the console' { param($k) $k.Out -notmatch '\[Y/n\]|out of answers' }
  Check $k 'reads the download percent from winget' { param($k) $k.Out -match '\[window\] winget exit 0, progress 50' }
}

# The window, then the install inside it: what used to wait in the black console window now shows on the window's install page
# Cửa sổ, rồi phần cài bên trong nó: những gì trước đây chờ trong cửa sổ dòng lệnh đen nay hiện ở trang cài của cửa sổ
Write-Host '== W16 the window, Claude app but no claude command: the two /plugin commands show in the window, nothing is copied or waited for in a console'
$k = Run 'w16' @{ HasApp = $true; Window = '{"lang": "en", "lead": "claude"}' }
if ($k.Out -match '\[window\] .*(UserInteractive|modal dialog|desktop)') {
  Write-Host "  SKIP  no desktop on this runner"
} else {
  Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
  Check $k 'shows the two commands in the window' { param($k) $k.Out -match '@@manual /plugin marketplace add .*claude-plugins-ai-worker' -and $k.Out -match '@@manual /plugin install ai-worker@ai-worker' }
  Check $k 'ends on the page for the manual step' { param($k) $k.Out -match '@@done manual' -and $k.Out -match '\[window\] done manual' }
  Check $k 'nothing waits in a console' { param($k) $k.Out -notmatch 'Command copied|Press any key|press any key' }
  Check $k 'copied the plugin into the user folder' { param($k) Test-Path (Join-Path $k.Home 'claude-plugins-ai-worker\ai-worker\.claude-plugin\plugin.json') }
  Check $k 'keeps a picture of the last page' { param($k) Test-Path (Join-Path $env:RUNNER_TEMP 'window-w16.png') }
}

Write-Host '== W17 the window, the plugin install fails: the window shows the error page with the log, the exit code says it failed'
$k = Run 'w17' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; FailInstall = $true; Window = '{"lang": "en", "lead": "claude"}' }
if ($k.Out -match '\[window\] .*(UserInteractive|modal dialog|desktop)') {
  Write-Host "  SKIP  no desktop on this runner"
} else {
  Check $k 'exit 1' { param($k) $k.ExitCode -eq 1 }
  Check $k 'the plugin step fails and the window says so' { param($k) $k.Out -match '@@step plugin' -and $k.Out -match '@@done fail' -and $k.Out -match '\[window\] done fail' }
  Check $k 'no pause in a console' { param($k) $k.Out -notmatch 'Press any key' }
}

Write-Host '== W18 the window with Codex downloaded but not signed in: the window runs codex login itself, from the release folder'
$k = Run 'w18' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Helpers = $true; CodexRelease = $true; Window = '{"lang": "en", "lead": "claude", "helpers": {"codex": true, "gemma": false, "gemini": false, "open": false}}' }
if ($k.Out -match '\[window\] .*(UserInteractive|modal dialog|desktop)') {
  Write-Host "  SKIP  no desktop on this runner"
} else {
  Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
  Check $k 'the sign-in goes to the window, with codex.exe from the release folder (not through the junction)' { param($k) $k.Out -match '@@codex-login .*\\releases\\[^\\]+\\bin\\codex\.exe' }
  Check $k 'the window signs in and waits for it before the Close page' { param($k) $k.Out -match '\[window\] codex login ok' -and $k.Out -match '\[window\] done ok' }
  Check $k 'nothing waits in a console' { param($k) $k.Out -notmatch 'Press any key|Open the browser to sign in now' }
  Check $k 'the AI Lead page finds Codex in the release folder (no junction, not on PATH)' { param($k) $k.Out -match '\[window\] lead \(codex found: True\)' }
  Check $k 'the end of the install page can be scrolled to' { param($k) $k.Out -match '\[window\] page end without the fix: .*; with it: fits' }
}

# 125%: at 150% the window is taller than the runner's 1024x768 screen and Windows cuts it, which would test nothing
# 125%: ở 150% cửa sổ cao hơn màn hình 1024x768 của máy chạy thử và Windows cắt bớt, thành ra không kiểm được gì
Write-Host '== W18b a 125% screen, the ChatGPT box and the log open, so the page is taller than the window: its end can still be scrolled to'
$k = Run 'w18b' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Helpers = $true; CodexRelease = $true; Company = $true; Scale = '1.25'; Window = '{"lang": "vi", "lead": "claude", "name": "An", "showLog": true, "shortPage": true, "helpers": {"codex": true, "gemma": false, "gemini": false, "open": false}}' }
if ($k.Out -match '\[window\] .*(UserInteractive|modal dialog|desktop)') {
  Write-Host "  SKIP  no desktop on this runner"
} else {
  Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
  Check $k 'the page is taller than what shows, and scrolled to the end its last control shows whole' { param($k) $k.Out -match '\[window\] page end without the fix: .*; with it: fits .*; content (\d+), visible (\d+)' -and [int]$Matches[1] -gt [int]$Matches[2] }
  Write-Host ("  " + (($k.Out -split "`n") | Where-Object { $_ -match '\[window\] page end' }))
}

Write-Host '== W18c Gemini ticked and already installed: the window still offers its sign-in button'
$k = Run 'w18c' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Helpers = $true; Agy = $true; Window = '{"lang": "en", "lead": "claude", "helpers": {"codex": false, "gemma": false, "gemini": true, "open": false}}' }
if ($k.Out -match '\[window\] .*(UserInteractive|modal dialog|desktop)') {
  Write-Host "  SKIP  no desktop on this runner"
} else {
  Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
  Check $k 'says Gemini is installed' { param($k) $k.Out -match 'Gemini: installed \(Antigravity CLI\)' }
  Check $k 'the sign-in button gets agy.cmd' { param($k) $k.Out -match '@@gemini-login .*\\\.local\\bin\\agy\.cmd' }
  Check $k 'the window shows the Gemini box and reaches the Close page' { param($k) $k.Out -match '\[window\] gemini sign-in offered' -and $k.Out -match '\[window\] done ok' }
}

Write-Host '== W18d Gemini in %LOCALAPPDATA%\agy\bin, not on PATH: the AI Lead page and the helpers step both find it'
$k = Run 'w18d' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Helpers = $true; AgyLocal = $true; Window = '{"lang": "en", "lead": "claude", "helpers": {"codex": false, "gemma": false, "gemini": true, "open": false}}' }
if ($k.Out -match '\[window\] .*(UserInteractive|modal dialog|desktop)') {
  Write-Host "  SKIP  no desktop on this runner"
} else {
  Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
  Check $k 'the AI Lead page finds Gemini' { param($k) $k.Out -match '\[window\] lead \(codex found: \w+\) \(gemini found: True\)' }
  Check $k 'the helpers step finds it and offers the sign-in' { param($k) $k.Out -match 'Gemini: installed \(Antigravity CLI\)' -and $k.Out -match '@@gemini-login .*\\agy\\bin\\agy\.cmd' -and $k.Out -match '\[window\] done ok' }
}

Write-Host '== W19 the new setup window (setup\ai-worker-setup.exe, Tauri): company package, signed in, Vietnamese; it clicks through and installs'
if (-not (Test-Path (Join-Path $Package 'setup\ai-worker-setup.exe'))) {
  Write-Host '  SKIP  the package carries no setup window shell (packaging/setup-shell-lock.json pins none)'
} else {
  $k = Run 'w19' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; Company = $true; Lang = 'vi'; Shell = $true }
  Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
  Check $k 'goes through its pages, in Vietnamese' { param($k) $k.Out -match 'page=welcome button=Bắt đầu' -and $k.Out -match 'page=lead ' -and $k.Out -match 'page=account ' -and $k.Out -match 'page=install ' -and $k.Out -match 'page=done ' } # i18n-allow
  Check $k 'the install ends well, the plugin step done' { param($k) $k.Out -match 'outcome=ok' -and $k.Out -match 'plugin:done' }
  Check $k 'saves the name, the detected email, vi and the Lead' { param($k) $u = $k.User | ConvertFrom-Json; $u.name -and $u.account -eq 'lan@example.com' -and $u.language -eq 'vi' -and $u.lead -eq 'claude' }
  Check $k 'calls plugin install' { param($k) $k.Cmds -match 'plugin install ai-worker@ai-worker' }
  Check $k 'the older window did not open' { param($k) $k.Out -notmatch '\[window\]' }
}

Write-Host '== W13 no language given and no window (answers from a file): the language is asked in text first'
$k = Run 'w13' @{ HasCmd = $true; LoggedIn = 'lan@example.com'; NoLang = $true; Answers = @('2', '1') }
Check $k 'exit 0' { param($k) $k.ExitCode -eq 0 }
Check $k 'asks the language' { param($k) $k.Out -match 'Language / ' }
Check $k 'saves the language vi and speaks it' { param($k) ($k.User | ConvertFrom-Json).language -eq 'vi' -and $k.Out -match 'Claude đã đăng nhập' } # i18n-allow

if ($errors) { Write-Host "$errors checks FAILED"; exit 1 }
Write-Host 'All passed.'
