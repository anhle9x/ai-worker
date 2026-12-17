# The Tunnel part of "Finish AI Worker setup", for a staff computer whose .msi an admin downloaded "with Tunnel" (/admin, board/tunnel.py
# make_staff): the computer sends through Tunnel from home, and an admin can help on it with the Viewer.
# Phần Tunnel của "Finish AI Worker setup", cho máy nhân viên có gói .msi quản trị tải "kèm Tunnel" (/admin, board/tunnel.py make_staff):
# máy gửi số liệu qua Tunnel khi ở nhà, và quản trị hỗ trợ được trên máy bằng Viewer.
# It runs inside the step that already has the computer's admin rights (install-viewer.ps1 -Elevated runs it with -Elevated), so the
# person sees one Windows prompt for both; run on its own (without -Elevated), it asks for them itself.
# Nó chạy bên trong bước đã có quyền quản trị máy (install-viewer.ps1 -Elevated chạy nó với -Elevated), nên người dùng chỉ thấy một hộp
# hỏi của Windows cho cả hai; chạy riêng (không có -Elevated) thì nó tự hỏi quyền.
# What it does, as SYSTEM-owned files: aiw-tunnel.exe and wintun.dll (its SHA-256 checked against the pin) into Program Files\AIWorkerTunnel,
# the config with the computer's private key into ProgramData\AIWorkerTunnel (SYSTEM and Administrators only), the service AIWorkerTunnel
# (automatic, as LocalSystem), Tunnel turned on, and the mark that lets the person see it and turn it back on from the icon next to the clock (never off).
# And Tunnel's updater: its own copy aiw-tunnel-update.exe and its own service AIWorkerTunnelUpdate (automatic, ends at once when it has
# nothing to do), which puts a newer Tunnel in place when the board offers one (packaging/tunnel/tunnelupdate.go).
# Việc nó làm, file thuộc SYSTEM: aiw-tunnel.exe và wintun.dll (SHA-256 kiểm với bản ghim) vào Program Files\AIWorkerTunnel, cấu hình có
# khoá riêng của máy vào ProgramData\AIWorkerTunnel (chỉ SYSTEM và Administrators), dịch vụ AIWorkerTunnel (tự chạy, LocalSystem), bật
# Tunnel, và dấu cho người dùng xem và bật lại Tunnel ở biểu tượng cạnh đồng hồ (không tắt được).
# Và bộ cập nhật của Tunnel: bản sao riêng aiw-tunnel-update.exe và dịch vụ riêng AIWorkerTunnelUpdate (tự chạy, kết thúc ngay khi không
# có việc), đặt bản Tunnel mới hơn vào khi bảng đưa ra (packaging/tunnel/tunnelupdate.go).
#   -Config    tunnel.json written by prepare.ps1 from the .msi: {"privateKey","address","serverKey","endpoint","allowedIPs","keepalive"}
#   -From      the folder holding aiw-tunnel.exe, wintun.dll and their licenses (the .msi's install folder); default: this script's folder
#   -Elevated  the second half, already running with admin rights / nửa sau, đã chạy với quyền quản trị
#   -Remove    stop and delete the service, the program and the config (uninstall.cmd runs it with admin rights)
#              dừng và xoá dịch vụ, chương trình và cấu hình (uninstall.cmd chạy nó với quyền quản trị)
param([string]$Config = '', [string]$From = '', [switch]$Elevated, [switch]$Remove)
$ErrorActionPreference = 'Stop'
if (-not $From) { $From = $PSScriptRoot }
$lang = $env:AI_WORKER_LANG
if (-not $lang) { $lang = [System.Globalization.CultureInfo]::CurrentCulture.TwoLetterISOLanguageName }
function Say([string]$en, [string]$vi) { if ($lang -like 'vi*') { Write-Host $vi } else { Write-Host $en } }
function Note([string]$en, [string]$vi) { if ($env:AI_WORKER_STEPS -eq '1') { Write-Host '@@note' -NoNewline; Write-Host ' ' -NoNewline }; Say $en $vi }

# wintun.dll from wintun.net, version 0.14.1 (packaging/tunnel/wintun-lock.json pins the same): the copy for this computer's chip
# wintun.dll của wintun.net, bản 0.14.1 (packaging/tunnel/wintun-lock.json ghim cùng bản): bản cho chip của máy này
$WintunSha256 = @{ 'AMD64' = 'E5DA8447DC2C320EDC0FC52FA01885C103DE8C118481F683643CACC3220DAFCE'; 'ARM64' = 'F7BA89005544BE9D85231A9E0D5F23B2D15B3311667E2DAD0DEBD344918A3F80' }
$programFiles = if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }
$installDir = Join-Path $programFiles 'AIWorkerTunnel'
$dataDir = Join-Path $env:ProgramData 'AIWorkerTunnel'
$conf = Join-Path $dataDir 'tunnel.conf'
$service = 'AIWorkerTunnel'
$updateService = 'AIWorkerTunnelUpdate'

# The settings, checked here again: the file sits in a folder the person can write, and this half runs with admin rights.
# Only a staff address (10.99.0.192 to .254) and single addresses for the server.
# Thiết lập, kiểm lại ở đây: file nằm trong thư mục người dùng ghi được, và nửa này chạy với quyền quản trị.
# Chỉ địa chỉ nhân viên (10.99.0.192 tới .254) và địa chỉ lẻ cho máy chủ.
function Read-TunnelSettings([string]$path) {
  $c = [IO.File]::ReadAllText($path) | ConvertFrom-Json
  $key = '^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$'
  $ip = '(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])(\.(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])){3}'
  if ([string]$c.privateKey -notmatch '^[A-Za-z0-9+/]{43}=$') { throw 'the Tunnel key in this installer is not valid' }
  if ([string]$c.serverKey -notmatch $key) { throw 'the Tunnel server key in this installer is not valid' }
  if ([string]$c.address -notmatch '^10\.99\.0\.(19[2-9]|2[0-4][0-9]|25[0-4])/32$') { throw 'the Tunnel address in this installer is not valid' }
  if ([string]$c.endpoint -notmatch "^$ip`:[0-9]{1,5}$") { throw 'the Tunnel server address in this installer is not valid' }
  if ([string]$c.allowedIPs -notmatch "^$ip/32$") { throw 'the board address in this installer is not valid' }
  $keepalive = [int]$c.keepalive
  if ($keepalive -lt 0 -or $keepalive -gt 600) { $keepalive = 25 }
  # the board's address, for the Viewer updates (packaging/tunnel/viewerupdate.go); an installer without it still sets Tunnel up
  # địa chỉ bảng, cho việc cập nhật Viewer (packaging/tunnel/viewerupdate.go); bộ cài không có nó vẫn cài được Tunnel
  $board = ([string]$c.board).TrimEnd('/')
  if ($board -notmatch '^https?://[A-Za-z0-9.-]{1,253}(:[0-9]{1,5})?$') { $board = '' }
  return [ordered]@{ privateKey = [string]$c.privateKey; address = [string]$c.address; serverKey = [string]$c.serverKey
    endpoint = [string]$c.endpoint; allowedIPs = [string]$c.allowedIPs; keepalive = $keepalive; board = $board }
}

# Only SYSTEM and Administrators, nothing inherited: what aiw-tunnel checks before it reads a private file (os_windows.go checkPrivate).
# SIDs, not names: the names are translated on a Windows in another language.
# Chỉ SYSTEM và Administrators, không thừa kế gì: điều aiw-tunnel kiểm trước khi đọc file riêng (os_windows.go checkPrivate).
# Dùng SID, không dùng tên: tên được dịch trên Windows ngôn ngữ khác.
# SHA256 with .NET, not Get-FileHash: a Windows PowerShell started from PowerShell 7 may inherit its module path and lose that cmdlet
# SHA256 bằng .NET, không dùng Get-FileHash: Windows PowerShell mở từ PowerShell 7 có thể mang theo đường dẫn module của nó và mất lệnh đó
function Sha256Of([string]$path) {
  $sha = [Security.Cryptography.SHA256]::Create()
  $stream = [IO.File]::OpenRead($path)
  try { return ([BitConverter]::ToString($sha.ComputeHash($stream)) -replace '-', '') } finally { $stream.Dispose(); $sha.Dispose() }
}

function Set-Private([string]$path) {
  & icacls.exe $path /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' /Q | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "could not restrict $path (icacls $LASTEXITCODE)" }
}
function Set-PrivateFile([string]$path) {
  & icacls.exe $path /inheritance:r /grant:r '*S-1-5-18:F' '*S-1-5-32-544:F' /Q | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "could not restrict $path (icacls $LASTEXITCODE)" }
}

# The elevated half. Throws on failure.
# Nửa có quyền quản trị. Lỗi thì ném ngoại lệ.
function Install-Tunnel([string]$ConfigPath, [string]$FromDir) {
  $s = Read-TunnelSettings $ConfigPath
  $chip = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
  if (-not $WintunSha256.ContainsKey($chip)) { throw "Tunnel does not run on this chip ($chip)" }
  $exeName = if ($chip -eq 'ARM64') { 'aiw-tunnel-arm64.exe' } else { 'aiw-tunnel.exe' }
  $dllName = if ($chip -eq 'ARM64') { 'wintun-arm64.dll' } else { 'wintun.dll' }
  $exe = Join-Path $FromDir $exeName
  $dll = Join-Path $FromDir $dllName
  if (-not (Test-Path $exe) -or -not (Test-Path $dll)) { throw "this installer has no Tunnel for this chip ($chip)" }
  if ((Sha256Of $dll) -ne $WintunSha256[$chip]) { throw 'wintun.dll is not the pinned one' }

  # a service already there is stopped first, so its files can be replaced; the updater first, so it does not start the service again
  # dịch vụ đã có thì dừng trước, để thay được file của nó; bộ cập nhật trước, để nó không bật lại dịch vụ
  foreach ($name in $updateService, $service) {
    $existing = Get-Service -Name $name -ErrorAction SilentlyContinue
    if ($existing -and $existing.Status -ne 'Stopped') { Stop-Service -Name $name -Force; (Get-Service -Name $name).WaitForStatus('Stopped', '00:00:30') }
  }
  New-Item -ItemType Directory -Force -Path $installDir | Out-Null
  Copy-Item -Force $exe (Join-Path $installDir 'aiw-tunnel.exe')
  Copy-Item -Force $exe (Join-Path $installDir 'aiw-tunnel-update.exe')
  Copy-Item -Force $dll (Join-Path $installDir 'wintun.dll')
  foreach ($name in 'LICENSES.txt', 'wintun-LICENSE.txt') { $f = Join-Path $FromDir $name; if (Test-Path $f) { Copy-Item -Force $f (Join-Path $installDir $name) } }
  # the folder in Program Files inherits "users may read and run", never write; checked again against a copy swapped meanwhile
  # thư mục trong Program Files thừa kế quyền "người dùng đọc và chạy", không bao giờ ghi; kiểm lại phòng bản bị tráo trong lúc chép
  if ((Sha256Of (Join-Path $installDir 'wintun.dll')) -ne $WintunSha256[$chip]) { throw 'wintun.dll changed while it was copied' }

  New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
  Set-Private $dataDir
  # an update this install replaces is forgotten, so its updater never puts back what it found; the serial stays, so an older update
  # is still never taken
  # bản cập nhật mà lần cài này thay thế bị quên đi, để bộ cập nhật của nó không đặt lại thứ nó gặp; số thứ tự giữ lại, để bản cập nhật
  # cũ hơn vẫn không bao giờ được nhận
  foreach ($f in (Join-Path $dataDir 'tunnel-update.journal'), (Join-Path $dataDir 'tunnel-confirmed'), (Join-Path $dataDir 'tunnel-failed'),
      (Join-Path $dataDir 'update\tunnel.go'), (Join-Path $dataDir 'update\tunnel.manifest'), (Join-Path $dataDir 'update\tunnel.manifest.sig'),
      (Join-Path $dataDir 'update\aiw-tunnel-new.exe'), (Join-Path $installDir 'aiw-tunnel.exe.old'), (Join-Path $installDir 'aiw-tunnel.exe.new'),
      (Join-Path $installDir 'aiw-tunnel-update.exe.prev'), (Join-Path $installDir 'aiw-tunnel-update.exe.next')) {
    Remove-Item -Force -ErrorAction SilentlyContinue $f
  }
  $text = "[Interface]`r`nPrivateKey = $($s.privateKey)`r`nAddress = $($s.address)`r`n`r`n[Peer]`r`nPublicKey = $($s.serverKey)`r`nEndpoint = $($s.endpoint)`r`nAllowedIPs = $($s.allowedIPs)`r`nPersistentKeepalive = $($s.keepalive)`r`n"
  $utf8 = New-Object Text.UTF8Encoding $false
  $tmp = Join-Path $dataDir ('.tunnel-' + [guid]::NewGuid().ToString('N') + '.conf')
  [IO.File]::WriteAllText($tmp, $text, $utf8)
  Set-PrivateFile $tmp
  Move-Item -Force $tmp $conf
  Set-PrivateFile $conf
  # on after installing, and the person may turn it back on, never off (packaging/tunnel/serve.go usersMaySwitch, staffMay)
  # bật sẵn sau khi cài, và người dùng bật lại được, không tắt được (packaging/tunnel/serve.go usersMaySwitch, staffMay)
  $files = @(@('state', "on`n"), @('users-may-switch', "staff`n"))
  if ($s.board) { $files += ,@('board', "$($s.board)`n") }
  foreach ($pair in $files) {
    $f = Join-Path $dataDir $pair[0]
    [IO.File]::WriteAllText($f, $pair[1], $utf8)
    Set-PrivateFile $f
  }

  # the command line goes through the cmdlet or the registry, never through sc.exe: Windows PowerShell 5 drops the quotes inside an argument
  # dòng lệnh đi qua cmdlet hay registry, không qua sc.exe: Windows PowerShell 5 làm rơi dấu nháy bên trong một tham số
  $bin = '"' + (Join-Path $installDir 'aiw-tunnel.exe') + '" serve "' + $conf + '"'
  $description = 'AI Worker Tunnel: sends this computer''s numbers to the team board from any network.'
  if (Get-Service -Name $service -ErrorAction SilentlyContinue) {
    Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$service" -Name ImagePath -Value $bin
    Set-Service -Name $service -StartupType Automatic -Description $description
  } else {
    New-Service -Name $service -BinaryPathName $bin -DisplayName 'AI Worker Tunnel' -Description $description -StartupType Automatic | Out-Null
  }
  # started again after a crash: 5 seconds, then 30, then each minute
  # khởi động lại sau khi lỗi: 5 giây, rồi 30, rồi mỗi phút
  & sc.exe failure $service reset= 86400 actions= restart/5000/restart/30000/restart/60000 | Out-Null
  # the updater: made here, never by the program itself. It starts with Windows so an update cut by a power cut is finished or undone,
  # ends at once when there is nothing to do, and is started again if it dies halfway
  # bộ cập nhật: tạo ở đây, không bao giờ do chính chương trình tạo. Nó chạy cùng Windows để bản cập nhật bị mất điện cắt ngang được làm
  # nốt hoặc hoàn lại, kết thúc ngay khi không có việc, và được bật lại nếu chết giữa chừng
  $updateBin = '"' + (Join-Path $installDir 'aiw-tunnel-update.exe') + '" self-update "' + $conf + '"'
  $updateDescription = 'AI Worker Tunnel updater: puts a newer Tunnel in place when the team board offers one, and puts the old one back if it does not work.'
  if (Get-Service -Name $updateService -ErrorAction SilentlyContinue) {
    Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$updateService" -Name ImagePath -Value $updateBin
    Set-Service -Name $updateService -StartupType Automatic -Description $updateDescription
  } else {
    New-Service -Name $updateService -BinaryPathName $updateBin -DisplayName 'AI Worker Tunnel Update' -Description $updateDescription -StartupType Automatic | Out-Null
  }
  & sc.exe failure $updateService reset= 86400 actions= restart/10000/restart/30000/restart/60000 | Out-Null
  Start-Service -Name $service
  # the service answers on its pipe within seconds; its state says whether the settings were taken
  # dịch vụ trả lời trên pipe trong vài giây; trạng thái của nó cho biết thiết lập đã được nhận chưa
  $until = (Get-Date).AddSeconds(20)
  $answer = ''
  while ((Get-Date) -lt $until) {
    $answer = (& (Join-Path $installDir 'aiw-tunnel.exe') status 2>$null | Select-Object -First 1)
    if ($answer -match '"configured":true') { break }
    Start-Sleep -Seconds 1
  }
  if ($answer -notmatch '"configured":true') { throw "the Tunnel service did not take its settings: $answer" }
}

if ($Remove) {
  # stopping the service removes its card and route; whatever fails, the rest is still tried
  # dừng dịch vụ là gỡ card và route của nó; bước nào hỏng thì các bước sau vẫn chạy
  Stop-Service -Name $updateService -Force -ErrorAction SilentlyContinue
  & sc.exe delete $updateService | Out-Null
  Stop-Service -Name $service -Force -ErrorAction SilentlyContinue
  & sc.exe delete $service | Out-Null
  Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $dataDir, $installDir
  exit 0
}
if (-not $Config) { throw 'install-tunnel.ps1 needs -Config' }

if ($Elevated) {
  try {
    Install-Tunnel $Config $From
    exit 0
  } catch {
    [IO.File]::WriteAllText("$Config.error", [string]$_.Exception.Message, (New-Object Text.UTF8Encoding $false))
    exit 1
  }
}

# On its own (Start menu > Finish AI Worker setup without the Viewer): ask for the admin rights once and run the half above
# Chạy riêng (menu Start > Finish AI Worker setup khi không có Viewer): hỏi quyền quản trị một lần rồi chạy nửa trên
try {
  [void](Read-TunnelSettings $Config)
  Say '' ''
  Say 'Tunnel: this computer sends to the team board from any network. Windows now asks for the computer''s admin rights once.' 'Tunnel: máy này gửi số liệu lên bảng nhóm từ mọi mạng. Windows sẽ hỏi quyền quản trị máy một lần.' # i18n-allow
  $shell = (Get-Process -Id $PID).Path
  $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Config', "`"$Config`"", '-From', "`"$From`"", '-Elevated')
  try {
    $p = Start-Process -FilePath $shell -ArgumentList $arguments -Verb RunAs -WindowStyle Hidden -Wait -PassThru
  } catch {
    Note 'Tunnel was skipped (no admin rights given). To set it up later: Start menu > Finish AI Worker setup.' 'Đã bỏ qua Tunnel (chưa cấp quyền quản trị). Muốn cài sau: menu Start > Finish AI Worker setup.' # i18n-allow
    exit 2
  }
  if ($p.ExitCode -ne 0) {
    $why = ''
    if (Test-Path "$Config.error") { $why = [IO.File]::ReadAllText("$Config.error") }
    throw "the Tunnel step failed: $why"
  }
  Remove-ItemProperty -Path 'HKCU:\Software\AI Worker Plugin' -Name Tunnel -ErrorAction SilentlyContinue
  Say 'Tunnel is set up and on.' 'Đã cài Tunnel và đang bật.' # i18n-allow
  exit 0
} catch {
  Note "Could not set up Tunnel: $($_.Exception.Message). The plugin itself is set up. Take a screenshot of this window and send it to your admin." "Không cài được Tunnel: $($_.Exception.Message). Plugin thì đã cài xong. Chụp màn hình cửa sổ này gửi người quản trị." # i18n-allow
  exit 1
}
