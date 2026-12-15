# What is on this computer: Claude (the app and the claude command), its sign-in, Codex, Cursor, Gemini (agy), winget, the account's full name.
# Cái gì có trên máy: Claude (app và lệnh claude), việc đăng nhập, Codex, Cursor, Gemini (agy), winget, tên đầy đủ của tài khoản.
# Dot-sourced by ask-name.ps1 (the WinForms window) and install-steps.ps1 (the setup shell). Signed-In-Email reads $Claude of the caller.
# ask-name.ps1 (cửa sổ WinForms) và install-steps.ps1 (vỏ cài) nạp file này. Signed-In-Email đọc biến $Claude của nơi gọi.

# Where the Claude app keeps the Claude Code it downloads: %APPDATA%\Claude\claude-code (the usual installer, winget),
# %LOCALAPPDATA%\Claude-Data\<package>\claude-code (the Microsoft Store / MSIX app), and the MSIX app's own copy of AppData
# (%LOCALAPPDATA%\Packages\Claude_*\LocalCache\Roaming\Claude\claude-code), in case a later app writes there.
# Nơi app Claude để Claude Code nó tải về: %APPDATA%\Claude\claude-code (bộ cài thường, winget),
# %LOCALAPPDATA%\Claude-Data\<gói>\claude-code (app bản Microsoft Store / MSIX), và bản AppData riêng của app MSIX
# (%LOCALAPPDATA%\Packages\Claude_*\LocalCache\Roaming\Claude\claude-code), phòng khi app sau này ghi vào đó.
# The Claude app is installed, not only left over: an uninstall keeps %APPDATA%\Claude, its claude.exe and .claude.json,
# and the usual installer's own folder too: app-<version> with squirrel.exe left in it, and a .dead file, both written the same second
# (seen 2026-12-10), so their times cannot tell. The app itself, app-<version>\claude.exe, is what an uninstall removes.
# App Claude đang được cài, không chỉ còn sót: gỡ app vẫn để lại %APPDATA%\Claude, claude.exe trong đó và .claude.json,
# cả thư mục của bộ cài thường: app-<phiên bản> còn squirrel.exe, và file .dead, cả hai ghi cùng một giây (gặp ngày 2026-12-10),
# nên giờ sửa không phân biệt được. Chính file chạy của app, app-<phiên bản>\claude.exe, là thứ bị xoá khi gỡ.
function Claude-App-Installed {
  $sq = Join-Path $env:LOCALAPPDATA 'AnthropicClaude'
  if (Get-ChildItem -Path $sq -Filter 'app-*' -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'claude.exe') }) { return $true }
  if (Test-Path (Join-Path $env:LOCALAPPDATA 'Claude-Data')) { return $true }
  return [bool](Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'Packages') -Filter 'Claude_*' -Directory -ErrorAction SilentlyContinue | Select-Object -First 1)
}
# Where the app keeps the claude.exe of its Code tab; none when the app is gone (what it left is not signed in)
# Nơi app để claude.exe của tab Code; không có nơi nào khi app đã gỡ (phần còn sót không đăng nhập)
function Claude-App-Roots {
  if (-not (Claude-App-Installed)) { return @() }
  $r = @((Join-Path $env:APPDATA 'Claude\claude-code'), (Join-Path $env:LOCALAPPDATA 'Claude-Data'))
  $r += @(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'Packages') -Filter 'Claude_*' -Directory -ErrorAction SilentlyContinue |
    ForEach-Object { Join-Path $_.FullName 'LocalCache\Roaming\Claude\claude-code' })
  return @($r | Where-Object { Test-Path $_ })
}
function Find-Claude {
  $roots = Claude-App-Roots
  if (-not $roots) { return '' }
  $f = Get-ChildItem -Path $roots -Recurse -Filter 'claude.exe' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
  if ($f) { return $f.FullName } else { return '' }
}

# Email of the signed-in account: ask the claude command, else read the config file; '' = not signed in
# Email tài khoản đang đăng nhập: hỏi lệnh claude, không được thì đọc file cấu hình; '' = chưa đăng nhập
# $Status: the output of "claude auth status --json" when the caller already ran it (the window runs it in the background)
# $Status: kết quả của "claude auth status --json" khi nơi gọi đã chạy sẵn (cửa sổ chạy nó ở nền)
function Signed-In-Email([string]$Status) {
  if ($Claude) {
    try {
      if (-not $PSBoundParameters.ContainsKey('Status')) { $Status = (& $Claude auth status --json 2>$null | Out-String) }
      $j = $Status | ConvertFrom-Json
      if ($j.loggedIn -eq $true) { return ([string]$j.email).Trim().ToLower() }
      # The Claude app (Microsoft Store or the usual installer) keeps its sign-in inside the app, so the claude command it downloaded,
      # run from here, says "not signed in": then the email in .claude.json, which the app's Code tab writes, is the one to use.
      # Only a claude command installed on its own that says "not signed in" means it.
      # App Claude (bản Microsoft Store hay bộ cài thường) giữ đăng nhập bên trong app, nên lệnh claude do app tải về, chạy từ đây,
      # báo "chưa đăng nhập": khi đó email trong .claude.json, do tab Code của app ghi, là email cần dùng.
      # Chỉ lệnh claude cài riêng báo "chưa đăng nhập" mới đúng là chưa đăng nhập.
      $fromApp = [bool](Claude-App-Roots | Where-Object { $Claude.StartsWith($_ + '\', [StringComparison]::OrdinalIgnoreCase) })
      if ($j.loggedIn -eq $false -and -not $fromApp -and -not (Test-Path (Join-Path $env:LOCALAPPDATA 'Claude-Data'))) { return '' }
    } catch { }
  }
  # No claude command and no Claude app: the .claude.json an uninstalled app left behind is not a sign-in
  # Không có lệnh claude, cũng không có app Claude: file .claude.json app đã gỡ để lại không phải là đăng nhập
  if (-not $Claude -and -not (Claude-App-Installed)) { return '' }
  try {
    $folder = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { $env:USERPROFILE }
    # Read with a regular expression, not ConvertFrom-Json: this file can be very large
    # Đọc bằng biểu thức, không ConvertFrom-Json: file này có thể rất lớn
    $m = [regex]::Match([IO.File]::ReadAllText((Join-Path $folder '.claude.json')), '"emailAddress"\s*:\s*"([^"\s]+@[^"\s]+)"')
    if ($m.Success) { return $m.Groups[1].Value.ToLower() }
  } catch { }
  return ''
}

# Codex: lệnh, và email tài khoản ChatGPT, đọc từ token định danh trong auth.json (codex login status không in ra)
function Find-Codex {
  $c = Get-Command codex -ErrorAction SilentlyContinue
  if ($c) { return $c.Source }
  foreach ($d in @((Join-Path $env:LOCALAPPDATA 'Programs\OpenAI\Codex\bin'), (Join-Path $env:APPDATA 'npm'))) {
    foreach ($n in @('codex.exe', 'codex.cmd')) { if (Test-Path (Join-Path $d $n)) { return (Join-Path $d $n) } }
  }
  # Codex\bin above is a junction to the release folder. Started from the .msi, Windows may refuse to go through it
  # ("untrusted mount point"), so Codex looked "not installed" on the AI Lead page (seen 2026-12-10): the release folder itself
  # Codex\bin ở trên là junction tới thư mục bản phát hành. Mở từ gói .msi, Windows có thể không cho đi qua nó
  # ("untrusted mount point"), nên trang AI Lead ghi Codex "chưa cài" (gặp ngày 2026-12-10): tìm thẳng thư mục bản phát hành
  $codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
  $release = Get-ChildItem -Path (Join-Path $codexHome 'packages\standalone\releases') -Directory -ErrorAction SilentlyContinue |
    Where-Object { Test-Path (Join-Path $_.FullName 'bin\codex.exe') } | Sort-Object LastWriteTime | Select-Object -Last 1
  if ($release) { return (Join-Path $release.FullName 'bin\codex.exe') }
  return ''
}
function Codex-Email {
  try {
    $codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
    $token = ([IO.File]::ReadAllText((Join-Path $codexHome 'auth.json')) | ConvertFrom-Json).tokens.id_token
    $part = $token.Split('.')[1].Replace('-', '+').Replace('_', '/')
    while ($part.Length % 4) { $part += '=' }
    return ([string]([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($part)) | ConvertFrom-Json).email).ToLower()
  } catch { return '' }
}
# Gemini: the agy command of Antigravity CLI
# Gemini: lệnh agy của Antigravity CLI
function Find-Agy {
  $c = Get-Command agy -ErrorAction SilentlyContinue
  if ($c) { return $c.Source }
  # the same folders as helpers.ps1, %LOCALAPPDATA%\agy\bin included: the window may still have the PATH from before Gemini was installed
  # cùng các thư mục như helpers.ps1, có %LOCALAPPDATA%\agy\bin: cửa sổ có thể còn giữ PATH từ trước khi cài Gemini
  foreach ($d in @((Join-Path $env:USERPROFILE '.local\bin'), (Join-Path $env:LOCALAPPDATA 'agy\bin'), (Join-Path $env:LOCALAPPDATA 'Programs\Antigravity\bin'))) {
    foreach ($n in @('agy.exe', 'agy.cmd')) { if (Test-Path (Join-Path $d $n)) { return (Join-Path $d $n) } }
  }
  return ''
}
# The Claude Desktop app, by the same signs INSTALL-Windows.bat looks at
# App Claude Desktop, theo đúng các dấu hiệu INSTALL-Windows.bat xem
function Has-ClaudeApp { return (Claude-App-Installed) }
function Find-Winget {
  $c = Get-Command winget -ErrorAction SilentlyContinue
  if ($c) { return $c.Source }
  $p = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
  if (Test-Path $p) { return $p }
  return ''
}
function Has-Cursor {
  if (Get-Command cursor -ErrorAction SilentlyContinue) { return $true }
  return (Test-Path (Join-Path $env:LOCALAPPDATA 'Programs\cursor\Cursor.exe')) -or ($env:ProgramFiles -and (Test-Path (Join-Path $env:ProgramFiles 'Cursor\Cursor.exe')))
}
# The full name of this Windows account (the display name of a domain account), never the computer's name ("DESKTOP-..."); '' when none
# Tên đầy đủ của tài khoản Windows này (tên hiển thị của tài khoản domain), không bao giờ là tên máy ("DESKTOP-..."); '' khi không có
function Full-Name {
  try {
    Add-Type -AssemblyName System.DirectoryServices.AccountManagement
    $n = [string][System.DirectoryServices.AccountManagement.UserPrincipal]::Current.DisplayName
    if ($n.Trim()) { return $n.Trim() }
  } catch { }
  try {
    $n = [string]([adsi]"WinNT://$env:USERDOMAIN/$env:USERNAME,user").FullName
    if ($n.Trim()) { return $n.Trim() }
  } catch { }
  return ''
}
