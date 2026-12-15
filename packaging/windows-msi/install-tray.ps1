# The AI Worker icon next to the clock in staff mode (Open board, Tunnel, Language): setup.cmd runs this after the plugin setup, with the AI-Worker.msi the plugin .msi
# carries (built by build-msi.ps1 -TrayApp) and tray.json written by prepare.ps1 ({"server":"https://..."}, only in a company install).
# Biểu tượng AI Worker cạnh đồng hồ ở chế độ nhân viên (Mở bảng, Tunnel, Ngôn ngữ): setup.cmd chạy script này sau bước cài plugin, với AI-Worker.msi mà .msi plugin
# mang theo (build-msi.ps1 -TrayApp dựng) và tray.json do prepare.ps1 ghi ({"server":"https://..."}, chỉ có ở bản cài công ty).
# It installs that .msi for this user only (no admin rights), quietly, with the team server's address, writes menubar-staff in the app's settings folder
# (%APPDATA%\ai-worker) and then starts the app. A computer whose app is paired with a manager's account (a non-empty menubar-session there) keeps it as it is.
# Nó cài .msi đó cho riêng người dùng (không cần quyền quản trị), lặng lẽ, kèm địa chỉ máy chủ nhóm, ghi menubar-staff vào thư mục cài đặt của app
# (%APPDATA%\ai-worker) rồi mở app. Máy có app đã ghép với tài khoản quản lý (ở đó có menubar-session không rỗng) thì giữ nguyên.
# An app already in staff mode is not installed over: it updates itself from the team server, and this .msi may be older.
# App đã ở chế độ nhân viên thì không cài đè: nó tự cập nhật từ máy chủ nhóm, và .msi này có thể cũ hơn.
# -Remove: what uninstall.cmd starts, detached, when the plugin .msi is removed: removes the staff app (only one in staff mode) once that .msi has finished.
# -Remove: thứ uninstall.cmd mở, tách riêng, khi gỡ .msi plugin: gỡ app chế độ nhân viên (chỉ app ở chế độ nhân viên) khi .msi đó đã chạy xong.
# Never fails the setup: the rest of AI Worker works without the icon.
# Không bao giờ làm hỏng bước cài: phần còn lại của AI Worker chạy được khi không có biểu tượng.
param([string]$Msi = '', [string]$Config = '', [switch]$Remove)
$ErrorActionPreference = 'Stop'
$lang = $env:AI_WORKER_LANG
if (-not $lang) { $lang = [System.Globalization.CultureInfo]::CurrentCulture.TwoLetterISOLanguageName }
function Say([string]$en, [string]$vi) { if ($lang -like 'vi*') { Write-Host $vi } else { Write-Host $en } }

# the same UpgradeCode as server/menubar/windows-app/AIWorker.wxs and Program.cs
# đúng UpgradeCode của server/menubar/windows-app/AIWorker.wxs và Program.cs
$trayUpgradeCode = '{CD80F6D2-E13A-423F-A6E7-0D2FC58C8EAE}'
$dataDir = Join-Path $env:APPDATA 'ai-worker'
$staffMark = Join-Path $dataDir 'menubar-staff'
$sessionFile = Join-Path $dataDir 'menubar-session'
$appExe = Join-Path $env:LOCALAPPDATA 'Programs\AI Worker\AI Worker.exe'

function Test-Paired { (Test-Path $sessionFile) -and (Get-Item $sessionFile).Length -gt 0 }

# msiexec, again while another install is running (1618: the plugin .msi itself, for a while); returns its exit code
# msiexec, chạy lại khi đang có bản cài khác chạy (1618: chính .msi plugin, trong một lúc); trả mã thoát của nó
function Invoke-Msiexec([string[]]$msiArgs, [int]$tries) {
  $code = -1
  for ($i = 0; $i -lt $tries; $i++) {
    $code = (Start-Process -FilePath 'msiexec.exe' -ArgumentList $msiArgs -Wait -PassThru -WindowStyle Hidden).ExitCode
    if ($code -ne 1618) { break }
    Start-Sleep -Seconds 5
  }
  return $code
}

if ($Remove) {
  try {
    # a manager paired this app after the staff setup: it is theirs now, it stays
    # quản lý đã ghép app này sau bước cài nhân viên: giờ là app của họ, giữ lại
    if ((Test-Path $staffMark) -and -not (Test-Paired)) {
      $installer = New-Object -ComObject WindowsInstaller.Installer
      foreach ($product in @($installer.RelatedProducts($trayUpgradeCode))) { Invoke-Msiexec @('/x', $product, '/qn', '/norestart') 60 | Out-Null }
      # the settings folder goes only once the app is gone: an app left without its staff mark would start in the managers' mode
      # thư mục cài đặt chỉ xoá khi app đã gỡ xong: app còn đó mà mất dấu nhân viên sẽ chạy ở chế độ quản lý
      if (@($installer.RelatedProducts($trayUpgradeCode)).Count -eq 0 -and (Split-Path -Leaf $dataDir) -eq 'ai-worker' -and -not (Test-Paired)) {
        Remove-Item -Recurse -Force $dataDir -ErrorAction SilentlyContinue
      }
    }
  } catch { }
  # this copy sits in a temporary folder (uninstall.cmd put it there): it goes too
  # bản này nằm trong thư mục tạm (uninstall.cmd đặt vào): xoá luôn
  Remove-Item -Force $PSCommandPath -ErrorAction SilentlyContinue
  exit 0
}

try {
  if (-not $Msi -or -not (Test-Path $Msi) -or -not $Config -or -not (Test-Path $Config)) { exit 0 }
  # the address is checked again here like the app checks it: https, or http only to this very computer
  # địa chỉ được kiểm lại ở đây như app kiểm: https, hoặc http chỉ tới chính máy này
  $teamServer = ([string]([IO.File]::ReadAllText($Config) | ConvertFrom-Json).server).TrimEnd('/')
  if ($teamServer -notmatch '^(https://[A-Za-z0-9.:\[\]-]+|http://(localhost|127\.0\.0\.1|\[::1\])(:[0-9]{1,5})?)$') { throw 'the team server address is not valid' }
  if (Test-Paired) {
    Say 'The AI Worker icon on this computer is paired with a manager''s account; it stays as it is.' 'Biểu tượng AI Worker trên máy này đang ghép với tài khoản quản lý; giữ nguyên.' # i18n-allow
    exit 0
  }
  New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
  # an app installed without the release key (an early staff installer) can never update itself: it is installed again
  # app cài thiếu khoá phát hành (bộ cài nhân viên đời đầu) không bao giờ tự cập nhật được: cài lại nó
  $signers = Join-Path (Split-Path $appExe) 'update-signers'
  $hasKey = (Test-Path $signers) -and (Get-Item $signers).Length -gt 20
  if ((Test-Path $staffMark) -and (Test-Path $appExe) -and $hasKey) {
    # already in staff mode: only the address, in case the team server moved; the app updates itself
    # đã ở chế độ nhân viên: chỉ ghi lại địa chỉ, phòng khi máy chủ nhóm đổi chỗ; app tự cập nhật
    New-Item -Force -Path 'HKCU:\Software\AI Worker' | Out-Null
    Set-ItemProperty -Path 'HKCU:\Software\AI Worker' -Name Server -Value $teamServer
  } else {
    Say 'Installing the AI Worker icon next to the clock ...' 'Cài biểu tượng AI Worker cạnh đồng hồ ...' # i18n-allow
    # a copy started before the mark existed reads it only when it starts again
    # bản đã chạy từ trước khi có dấu chỉ đọc dấu khi mở lại
    Get-Process -Name 'AI Worker' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $appExe } | Stop-Process -Force -ErrorAction SilentlyContinue
    # hidden from Installed apps (ARPSYSTEMCOMPONENT): the person sees only "AI Worker plugin", and removing it removes this app too (-Remove)
    # ẩn khỏi Installed apps (ARPSYSTEMCOMPONENT): người dùng chỉ thấy "AI Worker plugin", và gỡ nó là gỡ luôn app này (-Remove)
    $code = Invoke-Msiexec @('/i', "`"$Msi`"", '/qn', '/norestart', "SERVER=`"$teamServer`"", 'ARPSYSTEMCOMPONENT=1') 12
    if ($code -ne 0 -and $code -ne 3010) { throw "msiexec ended with code $code" }
    # the mark goes in before the app first starts, so it never shows a pairing code on a staff computer
    # dấu được ghi trước khi app chạy lần đầu, để nó không bao giờ hiện mã ghép trên máy nhân viên
    [IO.File]::WriteAllText($staffMark, "1`r`n", (New-Object Text.UTF8Encoding $false))
  }
  # the language is left to the app: English until the person picks one in its menu (Language)
  # ngôn ngữ để app tự lo: tiếng Anh cho tới khi người dùng chọn trong menu của nó (Ngôn ngữ)
  $running = @(Get-Process -Name 'AI Worker' -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $appExe })
  if ($running.Count -eq 0 -and (Test-Path $appExe) -and $env:AI_WORKER_NO_OPEN -ne '1') { Start-Process -FilePath $appExe }
  exit 0
} catch {
  Say "Could not install the AI Worker icon next to the clock: $($_.Exception.Message). The rest of AI Worker works without it." "Chưa cài được biểu tượng AI Worker cạnh đồng hồ: $($_.Exception.Message). Phần còn lại của AI Worker vẫn chạy bình thường." # i18n-allow
  exit 0
}
