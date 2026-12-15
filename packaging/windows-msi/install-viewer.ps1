# The remote-support part of "Finish AI Worker setup" (INSTALL-Windows.bat calls it as its last step, with the paths setup.cmd gives): set up AI Worker Viewer, so an admin of the team can help on this computer.
# Phần hỗ trợ từ xa của "Finish AI Worker setup" (INSTALL-Windows.bat gọi làm bước cuối, với các đường dẫn setup.cmd đưa): cài AI Worker Viewer, để quản trị của nhóm hỗ trợ được trên máy này.
# The Viewer runs as a Windows service, so this step asks for the computer's admin rights once (the Windows prompt). Saying No skips only this step:
# Viewer chạy như một dịch vụ Windows, nên bước này hỏi quyền quản trị máy một lần (hộp hỏi của Windows). Chọn No thì chỉ bỏ qua bước này:
# the plugin is already set up, and "Finish AI Worker setup" in the Start menu runs the step again.
# plugin đã cài xong, và "Finish AI Worker setup" trong menu Start chạy lại bước này.
# The Viewer on a staff computer can only be controlled, never control another computer; each session must be accepted with a click.
# Viewer trên máy nhân viên chỉ bị điều khiển, không điều khiển được máy nào; mỗi phiên phải bấm chấp nhận.
#   -Exe     the Viewer setup program the .msi carries / chương trình cài Viewer mà .msi mang theo
#   -Config  viewer.json written by prepare.ps1: {"role":"staff","server":"host[:port]","key":"<44 characters>"}
#   -Tunnel  tunnel.json written by prepare.ps1, when the .msi was downloaded "with Tunnel": install-tunnel.ps1 runs in the same elevated
#            half, so one Windows prompt covers both / khi .msi được tải "kèm Tunnel": install-tunnel.ps1 chạy trong cùng nửa có quyền
#            quản trị, để một hộp hỏi của Windows dùng cho cả hai
#   -Elevated  the second half, already running with admin rights / nửa sau, đã chạy với quyền quản trị
# With no Viewer in the .msi (-Exe missing or empty) only the Tunnel part runs. / Không có Viewer trong .msi (-Exe thiếu hay rỗng) thì chỉ chạy phần Tunnel.
param([string]$Exe = '', [string]$Config = '', [string]$Tunnel = '', [switch]$Elevated)
$ErrorActionPreference = 'Stop'
$lang = $env:AI_WORKER_LANG
if (-not $lang) { $lang = [System.Globalization.CultureInfo]::CurrentCulture.TwoLetterISOLanguageName }
function Say([string]$en, [string]$vi) { if ($lang -like 'vi*') { Write-Host $vi } else { Write-Host $en } }
# A line the person must see: in the installer window (AI_WORKER_STEPS=1) a note on its last page, else printed as it is
# Dòng người dùng phải thấy: trong cửa sổ cài (AI_WORKER_STEPS=1) là một ghi chú ở trang cuối, không thì in ra như thường
function Note([string]$en, [string]$vi) { if ($env:AI_WORKER_STEPS -eq '1') { Write-Host '@@note' -NoNewline; Write-Host ' ' -NoNewline }; Say $en $vi }
# from a 32-bit program (the .msi starts the setup that way) ProgramFiles is "Program Files (x86)"; the Viewer is in the 64-bit one
# từ một chương trình 32-bit (.msi mở bước cài theo cách đó) ProgramFiles là "Program Files (x86)"; Viewer nằm ở thư mục 64-bit
$programFiles = if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }
$installDir = Join-Path $programFiles 'AIWorkerViewer'
$installed = Join-Path $installDir 'AIWorkerViewer.exe'
$roleFile = Join-Path $installDir 'ai-worker-viewer.json'

# The settings, checked again here: this half may run as another account, and the file sits in a folder the person can write
# Thiết lập, kiểm lại ở đây: nửa này có thể chạy bằng tài khoản khác, và file nằm trong thư mục người dùng ghi được
function Read-Settings([string]$path) {
  $c = [IO.File]::ReadAllText($path) | ConvertFrom-Json
  if ([string]$c.server -notmatch '^[A-Za-z0-9.-]{1,253}(:[0-9]{1,5})?$') { throw 'the Viewer server address is not valid' }
  if ([string]$c.key -notmatch '^[A-Za-z0-9+/]{43}=$') { throw 'the Viewer server key is not valid' }
  # always staff: this installer is the one for staff computers
  # luôn là staff: đây là bộ cài cho máy nhân viên
  return [ordered]@{ role = 'staff'; server = [string]$c.server; key = [string]$c.key }
}
function Version-Of([string]$file) { try { [version]((Get-Item $file).VersionInfo.ProductVersion -replace '[^0-9.].*$', '') } catch { [version]'0.0' } }

$tunnelScript = Join-Path $PSScriptRoot 'install-tunnel.ps1'
$withViewer = $Exe -and $Config -and (Test-Path $Exe) -and (Test-Path $Config)
$withTunnel = $Tunnel -and (Test-Path $Tunnel) -and (Test-Path $tunnelScript)
# where a failure of the elevated half is written for the first half to read
# nơi nửa có quyền quản trị ghi lỗi để nửa đầu đọc
$errorFile = if ($Config) { "$Config.error" } else { "$Tunnel.error" }

if ($Elevated) {
  try {
    # Tunnel first: the Viewer reaches the server through it from home
    # Tunnel trước: ở nhà Viewer tới máy chủ qua nó
    if ($withTunnel) {
      & $tunnelScript -Config $Tunnel -From $PSScriptRoot -Elevated
      if ($LASTEXITCODE -ne 0) { throw ('Tunnel: ' + $(if (Test-Path "$Tunnel.error") { [IO.File]::ReadAllText("$Tunnel.error") } else { "failed ($LASTEXITCODE)" })) }
    }
    if (-not $withViewer) { exit 0 }
    $settings = Read-Settings $Config
    # install, or put a newer Viewer over an older one; the same or an older setup program leaves the installed one alone
    # cài, hoặc đè bản Viewer mới lên bản cũ; chương trình cài cùng bản hay cũ hơn thì để nguyên bản đang có
    if (-not (Test-Path $installed) -or (Version-Of $Exe) -gt (Version-Of $installed)) {
      # the Viewer already there, to tell when the setup has put the new one in its place
      # bản Viewer đang có, để biết lúc chương trình cài đã đặt bản mới vào chỗ của nó
      $before = Get-Item $installed -ErrorAction SilentlyContinue
      # what the setup program prints is kept, so a failure says why
      # giữ lại những gì chương trình cài in ra, để khi hỏng biết vì sao
      $p = Start-Process -FilePath $Exe -ArgumentList '--silent-install' -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Config.setup-out" -RedirectStandardError "$Config.setup-err"
      $p.WaitForExit(120000) | Out-Null
      # the setup program hands over to the Viewer it unpacked: wait for the installed file and its service. Over an older Viewer the
      # old file is there from the start, so wait until it is replaced: that copy clears the folder, the role file with it
      # chương trình cài giao việc cho bản Viewer nó giải nén: chờ file đã cài và dịch vụ của nó. Khi đè lên bản cũ thì file cũ có sẵn
      # từ đầu, nên chờ tới khi nó được thay: lần chép đó dọn sạch thư mục, cả file vai trò
      $until = (Get-Date).AddSeconds(120)
      while ((Get-Date) -lt $until) {
        $now = Get-Item $installed -ErrorAction SilentlyContinue
        $replaced = $now -and (-not $before -or $now.LastWriteTimeUtc -ne $before.LastWriteTimeUtc -or $now.Length -ne $before.Length)
        if ($replaced -and (Get-Service -Name 'AIWorkerViewer' -ErrorAction SilentlyContinue)) { break }
        Start-Sleep -Seconds 2
      }
      # the copy may still be going on for a few seconds after the program file
      # việc chép có thể còn chạy vài giây sau file chương trình
      Start-Sleep -Seconds 5
      if (-not (Test-Path $installed)) {
        $said = (@("$Config.setup-out", "$Config.setup-err") | Where-Object { Test-Path $_ } | ForEach-Object { [IO.File]::ReadAllText($_) }) -join ' '
        throw ("the Viewer did not install (setup program " + $(if ($p.HasExited) { "ended with code $($p.ExitCode)" } else { 'still running' }) + ") $said").Trim()
      }
    }
    $json = $settings | ConvertTo-Json -Compress
    # Without the role file the Viewer does not know the team's server (it shows offline on /admin) and Tunnel refuses its updates.
    # Write it, restart the service so it reads the file, then look again a little later: a setup still running in the background
    # may have cleared the folder meanwhile. Up to three rounds.
    # Thiếu file vai trò thì Viewer không biết máy chủ của nhóm (trang Quản trị thấy offline) và Tunnel từ chối các bản cập nhật của nó.
    # Ghi file, khởi động lại dịch vụ để nó đọc file, rồi xem lại sau một lúc: chương trình cài còn chạy ngầm có thể đã dọn thư mục trong lúc đó.
    # Tối đa ba vòng.
    for ($round = 1; $round -le 3; $round++) {
      [IO.File]::WriteAllText($roleFile, $json, (New-Object Text.UTF8Encoding $false))
      # right after the install the Viewer's own setup may still be changing its service, which then cannot be opened for a while: try again
      # ngay sau khi cài, chương trình cài của Viewer có thể còn đang sửa dịch vụ, nên một lúc chưa mở được: thử lại
      $tries = 0
      while ($true) {
        try {
          if (Get-Service -Name 'AIWorkerViewer' -ErrorAction SilentlyContinue) { Restart-Service -Name 'AIWorkerViewer' -Force -ErrorAction Stop }
          break
        } catch {
          $tries++
          if ($tries -ge 15) { throw }
          Start-Sleep -Seconds 2
        }
      }
      Start-Sleep -Seconds 10
      if ((Test-Path $roleFile) -and [IO.File]::ReadAllText($roleFile) -eq $json) { exit 0 }
    }
    throw 'the Viewer role file did not stay in place after the install'
  } catch {
    [IO.File]::WriteAllText($errorFile, [string]$_.Exception.Message, (New-Object Text.UTF8Encoding $false))
    exit 1
  }
}

try {
  if (-not $withViewer -and -not $withTunnel) { exit 0 }
  $needViewer = $false
  if ($withViewer) {
    $settings = Read-Settings $Config
    $needViewer = $true
    # already set up with the same settings and not older than this installer: nothing to ask for the Viewer
    # đã cài với đúng thiết lập này và không cũ hơn bộ cài: không cần hỏi gì cho Viewer
    if ((Test-Path $installed) -and (Test-Path $roleFile) -and (Version-Of $installed) -ge (Version-Of $Exe)) {
      $have = [IO.File]::ReadAllText($roleFile) | ConvertFrom-Json
      if ($have.server -eq $settings.server -and $have.key -eq $settings.key -and $have.role -eq 'staff') { $needViewer = $false }
    }
  }
  if (-not $needViewer -and -not $withTunnel) {
    # say so in the details, so a skipped step is not mistaken for one that did nothing
    # ghi vào phần chi tiết, để bước bỏ qua không bị hiểu là bước không làm gì
    Say '' ''
    Say 'Remote support: already set up on this computer, nothing to ask.' 'Hỗ trợ từ xa: đã cài sẵn trên máy này, không cần hỏi gì.' # i18n-allow
    exit 0
  }
  Say '' ''
  if ($withTunnel) {
    Say 'Remote support and Tunnel: this computer sends to the team board from any network, and your admin can help on it when you accept. Windows now asks for the computer''s admin rights once.' 'Hỗ trợ từ xa và Tunnel: máy này gửi số liệu lên bảng nhóm từ mọi mạng, và quản trị hỗ trợ được trên máy khi bạn chấp nhận. Windows sẽ hỏi quyền quản trị máy một lần.' # i18n-allow
  } else {
    Say 'Remote support: your admin can help on this computer when you accept. Windows now asks for the computer''s admin rights once.' 'Hỗ trợ từ xa: quản trị hỗ trợ được trên máy này khi bạn chấp nhận. Windows sẽ hỏi quyền quản trị máy một lần.' # i18n-allow
  }
  $shell = (Get-Process -Id $PID).Path
  $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Exe', "`"$Exe`"", '-Config', "`"$Config`"", '-Tunnel', "`"$Tunnel`"", '-Elevated')
  try {
    $p = Start-Process -FilePath $shell -ArgumentList $arguments -Verb RunAs -WindowStyle Hidden -Wait -PassThru
  } catch {
    Note 'Remote support was skipped (no admin rights given). To set it up later: Start menu > Finish AI Worker setup.' 'Đã bỏ qua phần hỗ trợ từ xa (chưa cấp quyền quản trị). Muốn cài sau: menu Start > Finish AI Worker setup.' # i18n-allow
    exit 2
  }
  if ($p.ExitCode -ne 0) {
    $why = ''
    if (Test-Path $errorFile) { $why = [IO.File]::ReadAllText($errorFile) }
    throw "the step with admin rights failed: $why"
  }
  if ($withTunnel) {
    # set up: the copy of its settings kept for running this step again is no longer needed (it holds the computer's Tunnel key)
    # đã cài: bản thiết lập giữ lại để chạy lại bước này không cần nữa (nó mang khoá Tunnel của máy)
    Remove-ItemProperty -Path 'HKCU:\Software\AI Worker Plugin' -Name Tunnel -ErrorAction SilentlyContinue
    Say 'Tunnel is set up and on.' 'Đã cài Tunnel và đang bật.' # i18n-allow
  }
  if ($withViewer) { Say 'Remote support is set up.' 'Đã cài xong phần hỗ trợ từ xa.' } # i18n-allow
  exit 0
} catch {
  Note "Could not set up remote support: $($_.Exception.Message). The plugin itself is set up. Take a screenshot of this window and send it to your admin." "Không cài được phần hỗ trợ từ xa: $($_.Exception.Message). Plugin thì đã cài xong. Chụp màn hình cửa sổ này gửi người quản trị." # i18n-allow
  exit 1
}
