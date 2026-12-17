# Build AI Worker plugin.msi on Windows (GitHub Actions, job windows-app): stage the files, then run WiX 5.
# Dựng AI Worker plugin.msi trên Windows (GitHub Actions, job windows-app): xếp file vào chỗ, rồi chạy WiX 5.
# Run: pwsh packaging/windows-msi/build-msi.ps1 -Package <AI-Worker-x.y.z.zip from packaging/build.sh, the normal one> -Version x.y.z -Out <file.msi>
# Chạy: pwsh packaging/windows-msi/build-msi.ps1 -Package <AI-Worker-x.y.z.zip do packaging/build.sh dựng, bản thường> -Version x.y.z -Out <file.msi>
# Needs: dotnet tool wix 5.0.2 with WixToolset.UI.wixext and WixToolset.Util.wixext. The package must hold no company settings: the server fills them.
# Cần: dotnet tool wix 5.0.2 với WixToolset.UI.wixext và WixToolset.Util.wixext. Gói không được có thiết lập công ty: máy chủ điền sau.
# -Viewer <AI Worker Viewer setup .exe> (optional): the .msi then also carries the Viewer, for remote support of staff computers.
# -Viewer <file .exe cài AI Worker Viewer> (tuỳ chọn): .msi mang thêm Viewer, để hỗ trợ từ xa máy nhân viên.
# -TrayApp <AI Worker.msi, the menu bar app> (optional): the .msi then also carries it, and setup.cmd installs it in staff mode (Share my screen).
# It must be built from the same commit (job windows-app of the same run): an older one may not know staff mode and would show a pairing code.
# -TrayApp <AI Worker.msi, app thanh menu> (tuỳ chọn): .msi mang thêm nó, và setup.cmd cài nó ở chế độ nhân viên (Chia sẻ màn hình).
# Nó phải dựng từ cùng commit (job windows-app của cùng lượt chạy): bản cũ hơn có thể chưa biết chế độ nhân viên và sẽ hiện mã ghép.
# -Tunnel <folder from packaging/tunnel/build-windows.sh> (optional): the .msi then also carries Tunnel (aiw-tunnel.exe, wintun.dll, their
# ARM copies aiw-tunnel-arm64.exe and wintun-arm64.dll, and their licenses); it is set up only from a file an admin downloads "with Tunnel" (install-tunnel.ps1), any other install leaves it unused.
# -Tunnel <thư mục do packaging/tunnel/build-windows.sh dựng> (tuỳ chọn): .msi mang thêm Tunnel (aiw-tunnel.exe, wintun.dll, bản ARM của
# chúng aiw-tunnel-arm64.exe và wintun-arm64.dll, cùng giấy phép); chỉ được cài từ file quản trị tải "kèm Tunnel" (install-tunnel.ps1), bản cài khác để nguyên không dùng.
param([Parameter(Mandatory = $true)][string]$Package, [Parameter(Mandatory = $true)][string]$Version, [Parameter(Mandatory = $true)][string]$Out, [string]$Viewer = '', [string]$TrayApp = '', [string]$Tunnel = '')
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
New-Item -ItemType Directory -Force -Path (Split-Path $Out) | Out-Null
# The placeholder the server replaces (server/board/packages.py PLUGIN_MSI_PLACEHOLDER builds the same text): 2048 characters
# Chuỗi giữ chỗ máy chủ thay (server/board/packages.py PLUGIN_MSI_PLACEHOLDER dựng đúng chữ này): 2048 ký tự
$placeholder = 'AIWORKER-COMPANY-' + ('0' * 2031)

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $Package))
try {
  $names = $zip.Entries | ForEach-Object { $_.FullName }
  if ($names -contains 'AI-Worker/setup/ai-worker/web/company.json' -or $names -contains 'AI-Worker/setup/ASK-NAME') { throw "$Package is a company package: build the normal one (bash packaging/build.sh)" }
  if ($names -notcontains 'AI-Worker/INSTALL-Windows.bat') { throw "$Package has no AI-Worker/INSTALL-Windows.bat" }
} finally { $zip.Dispose() }

$stage = Join-Path ([IO.Path]::GetTempPath()) ('ai-worker-plugin-msi-' + [guid]::NewGuid())
New-Item -ItemType Directory -Force -Path $stage | Out-Null
try {
  Copy-Item (Resolve-Path $Package) (Join-Path $stage 'AI-Worker.zip')
  # Windows files: CRLF line ends; PowerShell 5 reads Vietnamese in a .ps1 correctly only with a UTF-8 BOM
  # File cho Windows: xuống dòng CRLF; PowerShell 5 chỉ đọc đúng tiếng Việt trong .ps1 khi có BOM UTF-8
  $hasViewer = 0
  if ($Viewer) { Copy-Item (Resolve-Path $Viewer) (Join-Path $stage 'AIWorkerViewer-setup.exe'); $hasViewer = 1 }
  $hasTray = 0
  if ($TrayApp) {
    # the menu bar app's .msi, checked like server/menubar/windows-app/fetch-msi.sh does: its address placeholder exactly once
    # .msi của app thanh menu, kiểm như server/menubar/windows-app/fetch-msi.sh: chuỗi giữ chỗ địa chỉ đúng một lần
    $trayText = [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes((Resolve-Path $TrayApp)))
    $trayCount = ([regex]::Matches($trayText, 'AIWORKER-SERVER-0123456789abcdef')).Count
    if ($trayCount -ne 1) { throw "$TrayApp is not the menu bar app's .msi (its address placeholder is there $trayCount times)" }
    Copy-Item (Resolve-Path $TrayApp) (Join-Path $stage 'AI-Worker.msi')
    $hasTray = 1
  }
  $hasTunnel = 0
  if ($Tunnel) {
    foreach ($name in 'aiw-tunnel.exe', 'aiw-tunnel-arm64.exe', 'wintun.dll', 'wintun-arm64.dll', 'wintun-LICENSE.txt', 'LICENSES.txt') {
      $f = Join-Path $Tunnel $name
      if (-not (Test-Path $f)) { throw "$Tunnel has no $name (build it with packaging/tunnel/build-windows.sh)" }
      Copy-Item $f (Join-Path $stage $name)
    }
    $hasTunnel = 1
  }
  foreach ($name in 'setup.cmd', 'uninstall.cmd', 'prepare.ps1', 'install-viewer.ps1', 'install-tray.ps1', 'install-tunnel.ps1') {
    $text = [IO.File]::ReadAllText((Join-Path $here $name)) -replace "`r?`n", "`r`n"
    [IO.File]::WriteAllText((Join-Path $stage $name), $text, (New-Object Text.UTF8Encoding ($name -like '*.ps1')))
  }
  $menubar = Join-Path $here '..\..\server\menubar\windows-app'
  # AIWorkerSetup.exe, the window program that runs setup.cmd with no console window (launcher.cs), with the AI Worker icon
  # AIWorkerSetup.exe, chương trình cửa sổ chạy setup.cmd không có cửa sổ dòng lệnh (launcher.cs), mang biểu tượng AI Worker
  $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
  if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
  & $csc /nologo /target:winexe /optimize "/win32icon:$(Join-Path $menubar 'app.ico')" "/out:$(Join-Path $stage 'AIWorkerSetup.exe')" (Join-Path $here 'launcher.cs')
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $stage 'AIWorkerSetup.exe'))) { throw "building AIWorkerSetup.exe failed ($LASTEXITCODE)" }
  Push-Location $here
  try {
    & wix build AIWorkerPlugin.wxs -d "Version=$Version" -d "StageDir=$stage" -d "MenubarDir=$menubar" -d "CompanyPlaceholder=$placeholder" -d "HasViewer=$hasViewer" -d "HasTrayApp=$hasTray" -d "HasTunnel=$hasTunnel" `
      -ext WixToolset.UI.wixext -ext WixToolset.Util.wixext -o $Out
    if ($LASTEXITCODE -ne 0) { throw "wix build failed ($LASTEXITCODE)" }
  } finally { Pop-Location }
} finally { Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue }

# The server fills the placeholder in place, so it must sit in the file in one piece, exactly once
# Máy chủ điền chuỗi giữ chỗ ngay trong file, nên nó phải nằm liền một khúc, đúng một lần
$bytes = [IO.File]::ReadAllBytes((Resolve-Path $Out))
$text = [Text.Encoding]::GetEncoding(28591).GetString($bytes)
$count = ([regex]::Matches($text, [regex]::Escape($placeholder))).Count
if ($count -ne 1) { throw "The .msi holds the placeholder $count times, not exactly once" }
Write-Host "Built $Out ($($bytes.Length) bytes, version $Version$(if ($hasTray) { ', with the menu bar app' })$(if ($hasTunnel) { ', with Tunnel' }))"
