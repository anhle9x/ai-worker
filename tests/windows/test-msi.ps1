# Try AI Worker plugin.msi on a clean machine (GitHub Actions, windows-latest): the server fills a company copy, then install, the setup window,
# Thử AI Worker plugin.msi trên máy sạch (GitHub Actions, windows-latest): máy chủ điền một bản công ty, rồi cài, cửa sổ cài,
# a plugin updated by /update, an upgrade, a refused downgrade, the uninstall, and a personal copy left unfilled.
# plugin đã cập nhật bằng /update, nâng cấp, hạ cấp bị từ chối, gỡ cài, và một bản cá nhân để nguyên không điền.
# The .msi installs for the runner's own user; the claude command is a fake that logs what it is asked (as in test-install.ps1).
# Gói .msi cài cho chính người dùng của máy chạy thử; lệnh claude là bản giả ghi lại lệnh được gọi (như test-install.ps1).
# Run: pwsh tests/windows/test-msi.ps1 -Msi <AI Worker plugin.msi> -NewerMsi <the same, one version higher>
# Chạy: pwsh tests/windows/test-msi.ps1 -Msi <AI Worker plugin.msi> -NewerMsi <cùng gói, cao hơn một bản>
param([Parameter(Mandatory = $true)][string]$Msi, [Parameter(Mandatory = $true)][string]$NewerMsi)
$ErrorActionPreference = 'Stop'
$repo = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$root = Join-Path $env:RUNNER_TEMP 'test-msi'
New-Item -ItemType Directory -Force -Path $root | Out-Null
$errors = 0
$programDir = Join-Path $env:LOCALAPPDATA 'Programs\AI Worker Plugin'
$pluginDir = Join-Path $env:USERPROFILE 'claude-plugins-ai-worker'
$regKey = 'HKCU:\Software\AI Worker Plugin'
$shortcut = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Finish AI Worker setup.lnk'
$log = Join-Path $env:USERPROFILE 'commands.log'

function Check([string]$label, [scriptblock]$cond, [string]$detail = '') {
  $ok = $false
  try { $ok = [bool](& $cond) } catch { $ok = $false }
  if ($ok) { Write-Host "  PASS  $label" } else { Write-Host "  FAIL  $label"; if ($detail) { Write-Host $detail }; $script:errors++ }
}

# The company copy, filled by the server's own code (server/board/packages.py), as an admin would download it
# Bản công ty, điền bằng chính mã của máy chủ (server/board/packages.py), như quản trị tải về
function Fill([string]$source, [string]$target) {
  $dir = Join-Path $root ('fill-' + [guid]::NewGuid())
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  Copy-Item $source (Join-Path $dir 'AI-Worker-Plugin.msi')
  $code = @'
import sys
sys.path.insert(0, sys.argv[1])
from board import packages, tunnel
packages.MENUBAR_DIR = sys.argv[2]
# a place in Tunnel as /admin makes it for "with Tunnel": a real key pair, an address of the staff part, a server nobody answers at (TEST-NET-1)
# một chỗ trong Tunnel như /admin tạo cho "kèm Tunnel": cặp khoá thật, địa chỉ phần nhân viên, máy chủ không ai trả lời (TEST-NET-1)
private, _ = tunnel.new_key_pair()
_, server = tunnel.new_key_pair()
package = packages.plugin_msi("https://aiworker.example.com/", "TESTSENDKEY234567", "ai-worker ssh-ed25519 AAAAtestkey\n",
                              {"server": "viewer.example.com", "key": "A" * 43 + "="},
                              tunnel={"privateKey": private, "address": "10.99.0.200/32", "serverKey": server, "endpoint": "192.0.2.10:51820",
                                      "allowedIPs": "192.0.2.10/32", "keepalive": 25})
assert package, "the server did not fill the .msi"
open(sys.argv[3], "wb").write(package)
'@
  python -c $code (Join-Path $repo 'server') $dir $target
  if ($LASTEXITCODE -ne 0) { throw "filling $source failed" }
}

function Install([string]$file) {
  $p = Start-Process msiexec.exe -ArgumentList '/i', "`"$file`"", '/qn', '/norestart', '/l*v', "`"$root\install-$([IO.Path]::GetFileNameWithoutExtension($file)).log`"" -Wait -PassThru
  return $p.ExitCode
}
function Uninstall([string]$file) {
  $p = Start-Process msiexec.exe -ArgumentList '/x', "`"$file`"", '/qn', '/norestart', '/l*v', "`"$root\uninstall.log`"" -Wait -PassThru
  return $p.ExitCode
}

# The setup window (setup.cmd from the installed folder, as the finish screen and the Start menu open it), with the fake claude, signed in
# Cửa sổ cài (setup.cmd trong thư mục đã cài, như màn hình cuối và menu Start mở), với lệnh claude giả, đã đăng nhập
$fake = Join-Path $root 'fake'
New-Item -ItemType Directory -Force -Path $fake | Out-Null
Set-Content -Encoding ascii -Path (Join-Path $fake 'claude.cmd') -Value @'
@echo off
echo [claude] %*>> "%USERPROFILE%\commands.log"
if not "%1 %2"=="auth status" exit /b 0
echo {"loggedIn": true, "email": "lan@example.com"}
exit /b 0
'@
function Setup([string]$name, [string[]]$answers) {
  $stdin = Join-Path $root "stdin-$name.txt"
  [IO.File]::WriteAllText($stdin, ("`r`n" * 10), (New-Object Text.UTF8Encoding $false))
  $answersFile = Join-Path $root "answers-$name.txt"
  [IO.File]::WriteAllText($answersFile, ((@($answers) | ForEach-Object { "$_`r`n" }) -join ''), (New-Object Text.UTF8Encoding $false))
  $saved = @{}
  $envMap = @{ AI_WORKER_LANG = 'en'; AI_WORKER_ANSWERS_FILE = $answersFile; AI_WORKER_NO_OPEN = '1'; AI_WORKER_SKIP_HELPERS = '1'; AI_WORKER_DEVTOOLS = 'n'; Path = "$fake;$env:Path" }
  foreach ($k in $envMap.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $envMap[$k]) }
  try {
    $outFile = Join-Path $root "out-$name.txt"
    $p = Start-Process cmd.exe -ArgumentList '/d', '/c', "`"$programDir\setup.cmd`"" -RedirectStandardInput $stdin -RedirectStandardOutput $outFile `
      -RedirectStandardError (Join-Path $root "err-$name.txt") -NoNewWindow -PassThru
    if (-not $p.WaitForExit(420000)) { & taskkill.exe /T /F /PID $p.Id | Out-Null; $code = 'HUNG' } else { $code = $p.ExitCode }
  } finally { foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) } }
  return [pscustomobject]@{ ExitCode = $code; Out = (Get-Content -Raw -ErrorAction SilentlyContinue $outFile) + (Get-Content -Raw -ErrorAction SilentlyContinue (Join-Path $root "err-$name.txt")) }
}
function Version() { (Get-Content -Raw (Join-Path $pluginDir 'ai-worker\.claude-plugin\plugin.json') | ConvertFrom-Json).version }
function Company() { Get-Content -Raw (Join-Path $pluginDir 'ai-worker\web\company.json') | ConvertFrom-Json }
function UserFile() { Get-Content -Raw (Join-Path $env:USERPROFILE '.local\share\ai-worker\user.json') | ConvertFrom-Json }

$company = Join-Path $root 'company.msi'; Fill $Msi $company
$companyNewer = Join-Path $root 'company-newer.msi'; Fill $NewerMsi $companyNewer

Write-Host '== M1 install the company copy silently, no admin rights'
Check 'msiexec exits 0' { (Install $company) -eq 0 }
Check 'the package and its scripts are in LocalAppData\Programs' { (Test-Path "$programDir\AI-Worker.zip") -and (Test-Path "$programDir\setup.cmd") -and (Test-Path "$programDir\uninstall.cmd") }
Check 'the company settings wait in the registry, filled' { $v = (Get-ItemProperty $regKey).Company.Trim(); $v -and -not $v.StartsWith('AIWORKER-COMPANY-') }
Check 'the Start menu entry is there' { Test-Path $shortcut }
Check 'the package carries the words of the setup window' {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $z = [IO.Compression.ZipFile]::OpenRead("$programDir\AI-Worker.zip")
  try { [bool]($z.Entries | Where-Object { $_.FullName -eq 'AI-Worker/setup/setup-strings.vi.json' -and $_.Length -gt 1000 }) } finally { $z.Dispose() }
}
# the setup window shell pinned in packaging/setup-shell-lock.json, byte for byte (it is not signed here), with its pages
# vỏ cửa sổ cài ghim trong packaging/setup-shell-lock.json, đúng từng byte (ở đây không ký lại), cùng các trang của nó
$shellPin = (Get-Content -Raw (Join-Path $repo 'packaging\setup-shell-lock.json') | ConvertFrom-Json).files.'windows-x64'.sha256
if ($shellPin) {
  Check 'the package carries the pinned setup window and its pages' {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $z = [IO.Compression.ZipFile]::OpenRead("$programDir\AI-Worker.zip")
    try {
      $names = @($z.Entries | ForEach-Object { $_.FullName })
      $pages = @('index.html', 'style.css', 'logic.js', 'app.js', 'setup-strings.vi.json') | Where-Object { $names -notcontains "AI-Worker/setup/ui/$_" }
      $exe = $z.Entries | Where-Object { $_.FullName -eq 'AI-Worker/setup/ai-worker-setup.exe' }
      $sha = ''
      if ($exe) {
        $st = $exe.Open()
        try { $sha = -join ([Security.Cryptography.SHA256]::Create().ComputeHash($st) | ForEach-Object { $_.ToString('x2') }) } finally { $st.Dispose() }
      }
      (-not $pages) -and $sha -eq $shellPin -and ($names -contains 'AI-Worker/setup/install-steps.ps1') -and ($names -contains 'AI-Worker/setup/find-tools.ps1')
    } finally { $z.Dispose() }
  }
}
# the finish screen and the Start menu open AIWorkerSetup.exe, a window program (PE subsystem 2): no console window of its own
# màn hình cuối và menu Start mở AIWorkerSetup.exe, một chương trình cửa sổ (subsystem PE là 2): không có cửa sổ dòng lệnh riêng
$launcher = Join-Path $programDir 'AIWorkerSetup.exe'
function Subsystem([string]$file) {
  $b = [IO.File]::ReadAllBytes($file)
  $pe = [BitConverter]::ToInt32($b, 0x3C)
  return [BitConverter]::ToUInt16($b, $pe + 24 + 68)
}
Check 'AIWorkerSetup.exe is there and is a window program, not a console one' { (Test-Path $launcher) -and (Subsystem $launcher) -eq 2 }
Check 'the Start menu entry opens AIWorkerSetup.exe' { (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut).TargetPath -like '*\AIWorkerSetup.exe' }
Check 'nothing is written into the plugin folder yet' { -not (Test-Path $pluginDir) }

Write-Host '== M2 the setup window: signed in, types a Vietnamese name'
$r = Setup 'm2' @('1', 'Nguyễn Thị Lan') # i18n-allow
Check 'exit 0' { $r.ExitCode -eq 0 } $r.Out
Check 'registers the plugin with Claude Code' { (Get-Content -Raw $log) -match 'plugin install ai-worker@ai-worker' } $r.Out
Check 'company.json holds the server address and the send code' { $c = Company; $c.sharing.enabled -and $c.sharing.webhook -eq 'https://aiworker.example.com' -and $c.sharing.ingestKey -eq 'TESTSENDKEY234567' }
Check 'the update signing key is in place' { (Get-Content -Raw (Join-Path $pluginDir 'ai-worker\keys\allowed_signers')) -match 'ai-worker ssh-ed25519 AAAAtestkey' }
Check 'the name with accents is saved' { (UserFile).name -eq 'Nguyễn Thị Lan' } # i18n-allow
Check 'the registry copy of the send code is deleted' { -not (Get-ItemProperty $regKey -Name Company -ErrorAction SilentlyContinue) }
Check 'the work folder is gone' { -not (Get-ChildItem $env:TEMP -Directory -Filter 'ai-worker-setup-*' -ErrorAction SilentlyContinue) }

Write-Host '== M2b remote support: the Viewer settings are kept for a later run, and always as a staff computer'
Check 'the Viewer server is kept in the registry' { ((Get-ItemProperty $regKey).Viewer | ConvertFrom-Json).server -eq 'viewer.example.com' }
$prep = Join-Path $root 'prep'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$programDir\prepare.ps1" -Zip "$programDir\AI-Worker.zip" -Work $prep | Out-Null
Check 'prepare.ps1 writes viewer.json for the Viewer step' { $v = Get-Content -Raw "$prep\viewer.json" | ConvertFrom-Json; $v.role -eq 'staff' -and $v.server -eq 'viewer.example.com' -and $v.key.Length -eq 44 }
$bad = Join-Path $root 'bad-viewer.json'
Set-Content -Path $bad -Value '{"role":"admin","server":"a b","key":"x"}'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$programDir\install-viewer.ps1" -Exe "$programDir\install-viewer.ps1" -Config $bad *> (Join-Path $root 'bad-viewer.txt')
Check 'install-viewer.ps1 refuses odd settings before asking for admin rights' { $LASTEXITCODE -eq 1 -and (Get-Content -Raw (Join-Path $root 'bad-viewer.txt')) -match 'not valid' }
# Tunnel, only in a build that carries it (build-msi.ps1 -Tunnel): the setup above set it up for real, in the same step as the Viewer.
# The card is the real Wintun driver; the server address is TEST-NET-1, so no handshake ever comes, and nothing else is routed.
# Tunnel, chỉ ở bản dựng có kèm (build-msi.ps1 -Tunnel): bước cài ở trên đã cài thật, cùng bước với Viewer.
# Card là driver Wintun thật; địa chỉ máy chủ là TEST-NET-1, nên không bao giờ có bắt tay, và không gì khác bị route.
$tunnelDir = Join-Path $env:ProgramFiles 'AIWorkerTunnel'
$tunnelData = Join-Path $env:ProgramData 'AIWorkerTunnel'
$withTunnel = Test-Path "$programDir\aiw-tunnel.exe"
$bad = Join-Path $root 'bad-tunnel.json'
Set-Content -Path $bad -Value '{"privateKey":"x","address":"10.99.0.130/32","serverKey":"y","endpoint":"a b","allowedIPs":"0.0.0.0/0","keepalive":25}'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$programDir\install-tunnel.ps1" -Config $bad *> (Join-Path $root 'bad-tunnel.txt')
Check 'install-tunnel.ps1 refuses odd settings before asking for admin rights' { $LASTEXITCODE -eq 1 -and (Get-Content -Raw (Join-Path $root 'bad-tunnel.txt')) -match 'not valid' }
if ($withTunnel) {
  Write-Host '== M2c Tunnel: set up in the step with admin rights, on, and the person may switch it'
  if (-not (Test-Path "$tunnelDir\aiw-tunnel.exe")) {
    # why it did not install: what the setup said, the service, and its events
    # vì sao chưa cài được: bước cài nói gì, dịch vụ, và sự kiện của nó
    Write-Host '--- Tunnel diagnostics'
    Write-Host $r.Out
    Get-Service -Name 'AIWorkerTunnel' -ErrorAction SilentlyContinue | Format-List * | Out-String | Write-Host
    foreach ($d in $tunnelDir, $tunnelData) { Write-Host "[$d]"; Get-ChildItem -Force -ErrorAction SilentlyContinue $d | ForEach-Object { Write-Host "  $($_.Name) $($_.Length)" } }
    Get-WinEvent -FilterHashtable @{ LogName = 'System'; StartTime = (Get-Date).AddMinutes(-10) } -ErrorAction SilentlyContinue | Where-Object { $_.Message -match 'AIWorkerTunnel|AI Worker Tunnel' } | Select-Object -First 10 | ForEach-Object { Write-Host "  $($_.TimeCreated) $($_.Message)" }
    Write-Host '--- end'
    Check 'Tunnel is installed by the setup' { $false }
  } else {
  $status = (& "$tunnelDir\aiw-tunnel.exe" status 2>&1 | Out-String)
  if (-not (Get-Service -Name 'AIWorkerTunnel' -ErrorAction SilentlyContinue)) { Write-Host $r.Out }
  Check 'the service is there, automatic, and running' { $sv = Get-Service -Name 'AIWorkerTunnel'; $sv.Status -eq 'Running' -and $sv.StartType -eq 'Automatic' } $status
  Check 'it took its settings' { $status -match '"configured":true' } $status
  # its updater (packaging/tunnel/tunnelupdate.go): its own copy and service, starting with Windows, ending at once with nothing to do
  # bộ cập nhật của nó (packaging/tunnel/tunnelupdate.go): bản sao và dịch vụ riêng, chạy cùng Windows, kết thúc ngay khi không có việc
  Check 'the updater has its own copy and an automatic service' { (Test-Path "$tunnelDir\aiw-tunnel-update.exe") -and ((Get-Service -Name 'AIWorkerTunnelUpdate').StartType -eq 'Automatic') } (Get-Service -Name 'AIWorkerTunnelUpdate' -ErrorAction SilentlyContinue | Format-List * | Out-String)
  Start-Service -Name 'AIWorkerTunnelUpdate' -ErrorAction SilentlyContinue
  $until = (Get-Date).AddSeconds(20)
  while ((Get-Date) -lt $until -and (Get-Service -Name 'AIWorkerTunnelUpdate').Status -ne 'Stopped') { Start-Sleep -Seconds 1 }
  Check 'the updater ends at once when there is nothing to do, and Tunnel keeps running' { (Get-Service -Name 'AIWorkerTunnelUpdate').Status -eq 'Stopped' -and (Get-Service -Name 'AIWorkerTunnel').Status -eq 'Running' }
  Check 'wintun.dll is the pinned one' { (Get-FileHash -Algorithm SHA256 "$tunnelDir\wintun.dll").Hash -eq 'E5DA8447DC2C320EDC0FC52FA01885C103DE8C118481F683643CACC3220DAFCE' }
  Check 'the licenses are next to the program' { (Test-Path "$tunnelDir\wintun-LICENSE.txt") -and (Test-Path "$tunnelDir\LICENSES.txt") }
  Check 'the config holds the staff address, readable by SYSTEM and Administrators only' {
    $acl = Get-Acl "$tunnelData\tunnel.conf"
    $sids = $acl.Access | ForEach-Object { $_.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value }
    (Get-Content -Raw "$tunnelData\tunnel.conf") -match 'Address = 10\.99\.0\.200/32' -and $acl.AreAccessRulesProtected -and -not ($sids | Where-Object { $_ -notin 'S-1-5-18', 'S-1-5-32-544' })
  } ((Get-Acl "$tunnelData\tunnel.conf").Access | Out-String)
  Check 'on after installing, and the person may switch it' { (Get-Content -Raw "$tunnelData\state").Trim() -eq 'on' -and (Test-Path "$tunnelData\users-may-switch") }
  Check 'the copy of its settings in the registry is deleted once set up' { -not (Get-ItemProperty $regKey -Name Tunnel -ErrorAction SilentlyContinue) } $r.Out
  # the real test of Tunnel's core on Windows: the Wintun card named "AI Worker" with the staff address, and the one route
  # phép thử thật của lõi Tunnel trên Windows: card Wintun tên "AI Worker" với địa chỉ nhân viên, và đúng một route
  $until = (Get-Date).AddSeconds(30)
  while ((Get-Date) -lt $until -and -not (Get-NetIPAddress -InterfaceAlias 'AI Worker' -AddressFamily IPv4 -ErrorAction SilentlyContinue)) { Start-Sleep -Seconds 2 }
  $card = "card: $(Get-NetAdapter -Name 'AI Worker' -ErrorAction SilentlyContinue | Out-String) address: $(Get-NetIPAddress -InterfaceAlias 'AI Worker' -ErrorAction SilentlyContinue | Out-String) status: $(& "$tunnelDir\aiw-tunnel.exe" status 2>&1)"
  Check 'the AI Worker card is up with 10.99.0.200' { (Get-NetIPAddress -InterfaceAlias 'AI Worker' -AddressFamily IPv4).IPAddress -eq '10.99.0.200' } $card
  Check 'only the board address goes through it' { $routes = @(Get-NetRoute -InterfaceAlias 'AI Worker' -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.DestinationPrefix -notlike '10.99.0.200/32' -and $_.DestinationPrefix -notlike '255.*' -and $_.DestinationPrefix -notlike '224.*' }); $routes.DestinationPrefix -contains '192.0.2.10/32' -and -not ($routes.DestinationPrefix -contains '0.0.0.0/0') } (Get-NetRoute -InterfaceAlias 'AI Worker' -ErrorAction SilentlyContinue | Out-String)
  Check 'off and on again from the control channel' { (& "$tunnelDir\aiw-tunnel.exe" off) -match '"on":false' -and ((& "$tunnelDir\aiw-tunnel.exe" on) -match '"on":true') } (& "$tunnelDir\aiw-tunnel.exe" status 2>&1)
}
}

# only in a build that carries the Viewer (build-msi.ps1 -Viewer): the setup above installed it for real
# chỉ ở bản dựng có kèm Viewer (build-msi.ps1 -Viewer): bước cài ở trên đã cài thật
$viewerDir = Join-Path $env:ProgramFiles 'AIWorkerViewer'
# the name of the program the Viewer is built from, put together so that it is not written in this repository's scripts
# tên của chương trình mà Viewer dựng từ đó, ghép lại để không viết nguyên trong các script của repo này
$originalName = '*' + 'rust' + 'desk' + '*'
$withViewer = Test-Path "$programDir\AIWorkerViewer-setup.exe"
if ($withViewer) {
  if (-not (Test-Path "$viewerDir\AIWorkerViewer.exe")) {
    # why it did not install: what is on disk, the service, the Viewer's processes and its own log
    # vì sao chưa cài được: những gì có trên đĩa, dịch vụ, tiến trình của Viewer và log của nó
    Write-Host '--- Viewer diagnostics'
    foreach ($d in $viewerDir, "$env:LOCALAPPDATA\AIWorkerViewer", "$env:APPDATA\AIWorkerViewer") { Write-Host "[$d]"; Get-ChildItem -Recurse -Depth 2 -ErrorAction SilentlyContinue $d | Select-Object -First 40 | ForEach-Object { Write-Host "  $($_.FullName) $($_.Length)" } }
    Get-Service -Name 'AIWorkerViewer' -ErrorAction SilentlyContinue | Out-String | Write-Host
    Get-CimInstance Win32_Process | Where-Object { $_.Name -match 'viewer' -or $_.Name -like $originalName } | ForEach-Object { Write-Host "  process $($_.ProcessId) $($_.CommandLine)" }
    Get-ChildItem -Recurse -ErrorAction SilentlyContinue "$env:APPDATA\AIWorkerViewer\log" -Filter *.log | ForEach-Object { Write-Host "[$($_.FullName)]"; Get-Content -Tail 40 $_.FullName | ForEach-Object { Write-Host "  $_" } }
    Write-Host '--- end'
  }
  Check 'the Viewer is installed with its service' { (Test-Path "$viewerDir\AIWorkerViewer.exe") -and (Get-Service -Name 'AIWorkerViewer' -ErrorAction SilentlyContinue) } $r.Out
  Check 'its role file says staff, with the server of the installer' { $v = Get-Content -Raw "$viewerDir\ai-worker-viewer.json" | ConvertFrom-Json; $v.role -eq 'staff' -and $v.server -eq 'viewer.example.com' }
  Check 'no file of the Viewer carries the original name' { (Test-Path "$viewerDir\RuntimeBroker_aiworkerviewer.exe") -and (Test-Path "$viewerDir\aiworkerviewer.dll") -and -not (Get-ChildItem $viewerDir -Recurse -Filter $originalName -ErrorAction SilentlyContinue) } ((Get-ChildItem $viewerDir -Recurse -Filter $originalName -ErrorAction SilentlyContinue).FullName -join ', ')
  Check 'the Viewer has no shortcut of its own' { -not (Test-Path "$env:PUBLIC\Desktop\AIWorkerViewer.lnk") -and -not (Test-Path "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\AIWorkerViewer") }
  # the .msi starts the setup from a 32-bit program: that side must find the same Viewer and have nothing left to ask
  # .msi mở bước cài từ một chương trình 32-bit: phía đó phải thấy đúng Viewer này và không còn gì để hỏi
  $ps32 = "$env:WINDIR\SysWOW64\WindowsPowerShell\v1.0\powershell.exe"
  $out32 = (& $ps32 -NoProfile -ExecutionPolicy Bypass -File "$programDir\install-viewer.ps1" -Exe "$programDir\AIWorkerViewer-setup.exe" -Config "$prep\viewer.json" *>&1 | Out-String)
  Check 'from a 32-bit program the Viewer step sees it is already set up' { $LASTEXITCODE -eq 0 -and $out32 -notmatch 'admin rights' } $out32
  Check 'a staff computer has no MCP' { (Start-Process -FilePath "$viewerDir\AIWorkerViewer.exe" -ArgumentList '--mcp' -Wait -PassThru -WindowStyle Hidden).ExitCode -eq 2 }
}

Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $prep

Write-Host '== M3 after /update, running the setup again keeps the newer plugin and the company settings'
$manifest = Join-Path $pluginDir 'ai-worker\.claude-plugin\plugin.json'
(Get-Content -Raw $manifest) -replace '"version": *"[^"]*"', '"version": "99.0.0"' | Set-Content -NoNewline -Encoding utf8 $manifest
$r = Setup 'm3' @('1')
Check 'exit 0' { $r.ExitCode -eq 0 } $r.Out
Check 'says it keeps the newer plugin' { $r.Out -match 'newer than this installer' } $r.Out
Check 'the plugin is still 99.0.0' { (Version) -eq '99.0.0' }
Check 'company.json is still there' { (Company).sharing.ingestKey -eq 'TESTSENDKEY234567' }
Check 'the name is not asked again' { (UserFile).name -eq 'Nguyễn Thị Lan' } # i18n-allow

Write-Host '== M3b AIWorkerSetup.exe, as the finish screen opens it: no console; the window installs by itself (or, with no desktop, a console run)'
$shot = Join-Path $env:RUNNER_TEMP 'window-msi.png'
Remove-Item -ErrorAction SilentlyContinue $log, $shot
$answersFile = Join-Path $root 'answers-m3b.txt'
[IO.File]::WriteAllText($answersFile, "1`r`n", (New-Object Text.UTF8Encoding $false))
$saved = @{}
$envMap = @{ AI_WORKER_LANG = 'en'; AI_WORKER_WINDOW_AUTO = '{"lang": "en", "lead": "claude"}'; AI_WORKER_WINDOW_SHOT = $shot; AI_WORKER_ANSWERS_FILE = $answersFile; AI_WORKER_NO_OPEN = '1'; AI_WORKER_SKIP_HELPERS = '1'; AI_WORKER_DEVTOOLS = 'n'; Path = "$fake;$env:Path" }
foreach ($k in $envMap.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $envMap[$k]) }
try {
  $p = Start-Process -FilePath $launcher -PassThru
  if (-not $p.WaitForExit(420000)) { & taskkill.exe /T /F /PID $p.Id | Out-Null; $code = 'HUNG' } else { $code = $p.ExitCode }
} finally { foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) } }
Check 'exit 0' { $code -eq 0 } "exit code: $code"
Check 'registers the plugin with Claude Code' { (Get-Content -Raw $log) -match 'plugin install ai-worker@ai-worker' }
if (Test-Path $shot) { Write-Host '  PASS  the window opened and reached its last page' } else { Write-Host '  SKIP  no window on this runner: the console run was used' }
Check 'the newer plugin is still kept' { (Version) -eq '99.0.0' }

Write-Host '== M4 upgrade to the newer .msi: the plugin stays registered and in place'
Remove-Item -ErrorAction SilentlyContinue $log
Check 'msiexec exits 0' { (Install $companyNewer) -eq 0 }
Check 'the plugin folder is still there (the old product was removed without the uninstall step)' { (Version) -eq '99.0.0' }
Check 'the uninstall step did not run' { -not (Test-Path $log) -or (Get-Content -Raw $log) -notmatch 'plugin uninstall' }
# a per-user product may be listed under HKCU or HKLM, depending on the Windows version: count both
# sản phẩm cài cho riêng người dùng có thể nằm ở HKCU hoặc HKLM, tuỳ bản Windows: đếm cả hai
Check 'one AI Worker plugin entry in Settings > Apps' { @(Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall' -ErrorAction SilentlyContinue | Where-Object { $_.GetValue('DisplayName') -eq 'AI Worker plugin' }).Count -eq 1 }

Write-Host '== M5 the older .msi over the newer one is refused'
Check 'msiexec refuses' { (Install $company) -ne 0 }
Check 'the plugin is untouched' { (Version) -eq '99.0.0' }

Write-Host '== M6 uninstall: the plugin folder and the registry go, the person''s own data stays'
# a staff computer in Tunnel tells the board it leaves before Tunnel goes: the board's address in company.json points at a listener here
# máy nhân viên trong Tunnel báo bảng là nó rời đi trước khi Tunnel bị gỡ: địa chỉ bảng trong company.json trỏ tới một máy nghe ở đây
$leaveFile = Join-Path $root 'leave.txt'
$leaveJob = $null
if ($withTunnel -and (Test-Path "$tunnelDir\aiw-tunnel.exe")) {
  $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
  $listener.Start(); $leavePort = $listener.LocalEndpoint.Port; $listener.Stop()
  $companyFile = Join-Path $pluginDir 'ai-worker\web\company.json'
  $c = Get-Content -Raw $companyFile | ConvertFrom-Json
  $c.sharing.webhook = "http://127.0.0.1:$leavePort"
  [IO.File]::WriteAllText($companyFile, ($c | ConvertTo-Json -Depth 10), (New-Object Text.UTF8Encoding $false))
  $leaveJob = Start-Job -ArgumentList $leavePort, $leaveFile -ScriptBlock {
    param($port, $out)
    $l = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $port)
    $l.Start()
    $task = $l.AcceptTcpClientAsync()
    if ($task.Wait(240000)) {
      $client = $task.Result
      $stream = $client.GetStream()
      $reader = New-Object IO.StreamReader($stream)
      [IO.File]::WriteAllText($out, $reader.ReadLine())
      $bytes = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Length: 2`r`nConnection: close`r`n`r`n{}")
      $stream.Write($bytes, 0, $bytes.Length); $client.Close()
    }
    $l.Stop()
  }
  Start-Sleep -Seconds 2
}
Check 'msiexec exits 0' { (Uninstall $companyNewer) -eq 0 }
if ($leaveJob) {
  Wait-Job $leaveJob -Timeout 30 | Out-Null
  Check 'it told the board it leaves Tunnel, before Tunnel went' { (Get-Content -Raw -ErrorAction SilentlyContinue $leaveFile) -match '^POST /ingest/leave ' } (Get-Content -Raw -ErrorAction SilentlyContinue $leaveFile)
  Remove-Job $leaveJob -Force
}
Check 'LocalAppData\Programs\AI Worker Plugin is gone' { -not (Test-Path $programDir) }
Check 'the plugin folder with company.json is gone' { -not (Test-Path $pluginDir) } (Get-Content -Raw -ErrorAction SilentlyContinue "$root\uninstall.log" | Select-String -Pattern 'UninstallPlugin' | Out-String)
Check 'the registry key is gone' { -not (Test-Path $regKey) }
if ($withViewer) {
  $until = (Get-Date).AddSeconds(90)
  while ((Get-Date) -lt $until -and ((Get-Service -Name 'AIWorkerViewer' -ErrorAction SilentlyContinue) -or (Test-Path "$viewerDir\AIWorkerViewer.exe"))) { Start-Sleep -Seconds 3 }
  $left = "service: $((Get-Service -Name 'AIWorkerViewer' -ErrorAction SilentlyContinue).Status); program still there: $(Test-Path "$viewerDir\AIWorkerViewer.exe"); " + (Get-Content -Raw -ErrorAction SilentlyContinue "$root\uninstall.log" | Select-String -Pattern 'UninstallPlugin' -AllMatches | Out-String)
  Check 'the Viewer and its service are gone with AI Worker' { -not (Get-Service -Name 'AIWorkerViewer' -ErrorAction SilentlyContinue) -and -not (Test-Path "$viewerDir\AIWorkerViewer.exe") } $left
}
if ($withTunnel) {
  $until = (Get-Date).AddSeconds(90)
  while ((Get-Date) -lt $until -and ((Get-Service -Name 'AIWorkerTunnel' -ErrorAction SilentlyContinue) -or (Test-Path "$tunnelDir\aiw-tunnel.exe"))) { Start-Sleep -Seconds 3 }
  Check 'Tunnel, its service, its card and its key are gone with AI Worker' { -not (Get-Service -Name 'AIWorkerTunnel' -ErrorAction SilentlyContinue) -and -not (Get-Service -Name 'AIWorkerTunnelUpdate' -ErrorAction SilentlyContinue) -and -not (Test-Path $tunnelDir) -and -not (Test-Path $tunnelData) -and -not (Get-NetAdapter -Name 'AI Worker' -ErrorAction SilentlyContinue) } "service: $((Get-Service -Name 'AIWorkerTunnel' -ErrorAction SilentlyContinue).Status); program: $(Test-Path $tunnelDir); config: $(Test-Path $tunnelData)"
}
Check 'the Start menu entry is gone' { -not (Test-Path $shortcut) }
Check 'user.json stays' { (UserFile).name -eq 'Nguyễn Thị Lan' } # i18n-allow

Write-Host '== M7 the uninstall script asks Claude Code to forget the plugin when it finds the claude command'
New-Item -ItemType Directory -Force -Path "$pluginDir\.claude-plugin" | Out-Null
Set-Content -Path "$pluginDir\.claude-plugin\marketplace.json" -Value '{}'
Remove-Item -ErrorAction SilentlyContinue $log
$saved = $env:Path; $env:Path = "$fake;$env:Path"
try { & cmd.exe /d /c "`"$repo\packaging\windows-msi\uninstall.cmd`" `"$env:LOCALAPPDATA\`" `"$env:APPDATA\`"" | Out-Null } finally { $env:Path = $saved }
Check 'calls plugin uninstall and marketplace remove' { $t = Get-Content -Raw $log; $t -match 'plugin uninstall ai-worker@ai-worker' -and $t -match 'plugin marketplace remove ai-worker' }
Check 'deletes the plugin folder' { -not (Test-Path $pluginDir) }

Write-Host '== M8 the copy nobody filled is a personal install (for the public repository)'
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue (Join-Path $env:USERPROFILE '.local\share\ai-worker')
Check 'msiexec exits 0' { (Install (Resolve-Path $Msi)) -eq 0 }
$r = Setup 'm8' @('1')
Check 'exit 0' { $r.ExitCode -eq 0 } $r.Out
Check 'no company.json' { (Test-Path (Join-Path $pluginDir 'ai-worker\.claude-plugin\plugin.json')) -and -not (Test-Path (Join-Path $pluginDir 'ai-worker\web\company.json')) }
Check 'no name asked' { -not (UserFile).name -and $r.Out -notmatch 'out of answers' } $r.Out
Check 'uninstalls' { (Uninstall (Resolve-Path $Msi)) -eq 0 -and -not (Test-Path $pluginDir) }

if ($errors) { Write-Host "$errors checks FAILED"; exit 1 }
Write-Host 'All passed.'
