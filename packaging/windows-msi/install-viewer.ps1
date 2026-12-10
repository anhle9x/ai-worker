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
#   -Elevated  the second half, already running with admin rights / nửa sau, đã chạy với quyền quản trị
param([Parameter(Mandatory = $true)][string]$Exe, [Parameter(Mandatory = $true)][string]$Config, [switch]$Elevated)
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

if ($Elevated) {
  try {
    $settings = Read-Settings $Config
    # install, or put a newer Viewer over an older one; the same or an older setup program leaves the installed one alone
    # cài, hoặc đè bản Viewer mới lên bản cũ; chương trình cài cùng bản hay cũ hơn thì để nguyên bản đang có
    if (-not (Test-Path $installed) -or (Version-Of $Exe) -gt (Version-Of $installed)) {
      # what the setup program prints is kept, so a failure says why
      # giữ lại những gì chương trình cài in ra, để khi hỏng biết vì sao
      $p = Start-Process -FilePath $Exe -ArgumentList '--silent-install' -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Config.setup-out" -RedirectStandardError "$Config.setup-err"
      $p.WaitForExit(120000) | Out-Null
      # the setup program hands over to the Viewer it unpacked: wait for the installed file and its service
      # chương trình cài giao việc cho bản Viewer nó giải nén: chờ file đã cài và dịch vụ của nó
      $until = (Get-Date).AddSeconds(60)
      while ((Get-Date) -lt $until -and -not ((Test-Path $installed) -and (Get-Service -Name 'AIWorkerViewer' -ErrorAction SilentlyContinue))) { Start-Sleep -Seconds 2 }
      if (-not (Test-Path $installed)) {
        $said = (@("$Config.setup-out", "$Config.setup-err") | Where-Object { Test-Path $_ } | ForEach-Object { [IO.File]::ReadAllText($_) }) -join ' '
        throw ("the Viewer did not install (setup program " + $(if ($p.HasExited) { "ended with code $($p.ExitCode)" } else { 'still running' }) + ") $said").Trim()
      }
    }
    $json = $settings | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($roleFile, $json, (New-Object Text.UTF8Encoding $false))
    # the service reads the file when it starts
    # dịch vụ đọc file này lúc khởi động
    $service = Get-Service -Name 'AIWorkerViewer' -ErrorAction SilentlyContinue
    if ($service) { Restart-Service -Name 'AIWorkerViewer' -Force -ErrorAction SilentlyContinue }
    exit 0
  } catch {
    [IO.File]::WriteAllText("$Config.error", [string]$_.Exception.Message, (New-Object Text.UTF8Encoding $false))
    exit 1
  }
}

try {
  if (-not (Test-Path $Exe)) { exit 0 }
  $settings = Read-Settings $Config
  # already set up with the same settings and not older than this installer: nothing to ask
  # đã cài với đúng thiết lập này và không cũ hơn bộ cài: không cần hỏi gì
  if ((Test-Path $installed) -and (Test-Path $roleFile) -and (Version-Of $installed) -ge (Version-Of $Exe)) {
    $have = [IO.File]::ReadAllText($roleFile) | ConvertFrom-Json
    if ($have.server -eq $settings.server -and $have.key -eq $settings.key -and $have.role -eq 'staff') { exit 0 }
  }
  Say '' ''
  Say 'Remote support: your admin can help on this computer when you accept. Windows now asks for the computer''s admin rights once.' 'Hỗ trợ từ xa: quản trị hỗ trợ được trên máy này khi bạn chấp nhận. Windows sẽ hỏi quyền quản trị máy một lần.' # i18n-allow
  $shell = (Get-Process -Id $PID).Path
  $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Exe', "`"$Exe`"", '-Config', "`"$Config`"", '-Elevated')
  try {
    $p = Start-Process -FilePath $shell -ArgumentList $arguments -Verb RunAs -WindowStyle Hidden -Wait -PassThru
  } catch {
    Note 'Remote support was skipped (no admin rights given). To set it up later: Start menu > Finish AI Worker setup.' 'Đã bỏ qua phần hỗ trợ từ xa (chưa cấp quyền quản trị). Muốn cài sau: menu Start > Finish AI Worker setup.' # i18n-allow
    exit 2
  }
  if ($p.ExitCode -ne 0) {
    $why = ''
    if (Test-Path "$Config.error") { $why = [IO.File]::ReadAllText("$Config.error") }
    throw "the Viewer step failed: $why"
  }
  Say 'Remote support is set up.' 'Đã cài xong phần hỗ trợ từ xa.' # i18n-allow
  exit 0
} catch {
  Note "Could not set up remote support: $($_.Exception.Message). The plugin itself is set up. Take a screenshot of this window and send it to your admin." "Không cài được phần hỗ trợ từ xa: $($_.Exception.Message). Plugin thì đã cài xong. Chụp màn hình cửa sổ này gửi người quản trị." # i18n-allow
  exit 1
}
