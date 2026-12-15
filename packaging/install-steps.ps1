# The commands the setup shell (the Tauri window, packaging/setup-ui) runs on Windows, the same as install-steps.sh on macOS and Ubuntu:
#   probe     what is on this computer, as key=value lines
#   desktop   install the Claude app with winget
#   claude-app open the Claude app so the person signs in
#   install   the install itself: writes user.json, then runs INSTALL-Windows.bat with AI_WORKER_STEPS=1, which prints the @@ lines
# Các lệnh vỏ cài (cửa sổ Tauri, packaging/setup-ui) chạy trên Windows, giống install-steps.sh trên macOS và Ubuntu:
#   probe     cái gì có trên máy, thành các dòng khoá=giá trị
#   desktop   cài app Claude bằng winget
#   claude-app mở app Claude để người dùng đăng nhập
#   install   phần cài thật: ghi user.json, rồi chạy INSTALL-Windows.bat với AI_WORKER_STEPS=1, file đó in các dòng @@
# The page's answers come in the environment: AI_WORKER_LANG, AI_WORKER_LEAD, AI_WORKER_NAME, AI_WORKER_CODEX, AI_WORKER_GEMMA,
# AI_WORKER_GEMINI, AI_WORKER_DEVTOOLS, AI_WORKER_OPEN_PAGE. The .msi's setup.cmd adds the Viewer and Tunnel ones, passed on as they are.
# Câu trả lời của trang đến qua biến môi trường: AI_WORKER_LANG, AI_WORKER_LEAD, AI_WORKER_NAME, AI_WORKER_CODEX, AI_WORKER_GEMMA,
# AI_WORKER_GEMINI, AI_WORKER_DEVTOOLS, AI_WORKER_OPEN_PAGE. setup.cmd của gói .msi thêm các biến Viewer và Tunnel, chuyển tiếp nguyên vẹn.
param([string]$Command = '')
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = New-Object Text.UTF8Encoding $false
$OutputEncoding = [Console]::OutputEncoding
. (Join-Path $PSScriptRoot 'find-tools.ps1')

$UserFile = Join-Path $env:USERPROFILE '.local\share\ai-worker\user.json'
$CompanyFile = Join-Path $PSScriptRoot 'ai-worker\web\company.json'
$Company = ''
if (Test-Path -LiteralPath $CompanyFile) { $Company = [IO.File]::ReadAllText($CompanyFile) }

# The claude command, looked for as INSTALL-Windows.bat does: on the PATH, installed on its own, then the one the Claude app downloaded
# Lệnh claude, tìm như INSTALL-Windows.bat: trên PATH, cài riêng, rồi bản app Claude tải về
function Find-ClaudeCommand {
  $c = Get-Command claude -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c) { return $c.Source }
  $own = Join-Path $env:USERPROFILE '.local\bin\claude.exe'
  if (Test-Path -LiteralPath $own) { return $own }
  return (Find-Claude)
}
$Claude = Find-ClaudeCommand

# A user.json field, kept with the others
# Một trường của user.json, giữ nguyên các trường khác
function Set-UserField([string]$key, [string]$value) {
  New-Item -ItemType Directory -Force -Path (Split-Path $UserFile) | Out-Null
  $data = [pscustomobject]@{}
  try { if ((Test-Path $UserFile) -and ([IO.File]::ReadAllText($UserFile).Trim())) { $data = [IO.File]::ReadAllText($UserFile) | ConvertFrom-Json } } catch { }
  $data | Add-Member -NotePropertyName $key -NotePropertyValue $value -Force
  [IO.File]::WriteAllText($UserFile, ($data | ConvertTo-Json -Compress), (New-Object Text.UTF8Encoding $false))
}
function Has-Name {
  try { return [bool]([IO.File]::ReadAllText($UserFile) | ConvertFrom-Json).name } catch { return $false }
}
# A program of the install, its output passed straight through (no new console, no re-encoding); returns its exit code
# Một chương trình của phần cài, đầu ra đi thẳng ra ngoài (không mở cửa sổ dòng lệnh mới, không mã hoá lại); trả về mã thoát
function Run-Through([string]$file, [string]$arguments, [string]$folder) {
  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = $file
  $psi.Arguments = $arguments
  $psi.UseShellExecute = $false
  if ($folder) { $psi.WorkingDirectory = $folder }
  $p = [Diagnostics.Process]::Start($psi)
  $p.WaitForExit()
  return $p.ExitCode
}

switch ($Command) {
  'probe' {
    $codex = Find-Codex
    $out = @('os=windows', "claude=$Claude")
    if (Claude-App-Installed) { $out += 'app=1' }
    $out += "account=$(Signed-In-Email)"
    $out += "codex=$codex"
    if ($codex) {
      & $codex login status *> $null
      if ($LASTEXITCODE -eq 0) { $out += 'codexin=1' }
    }
    $out += "codexaccount=$(Codex-Email)"
    if (Has-Cursor) { $out += 'cursor=1' }
    $out += 'cursoraccount='
    $out += "fullname=$(Full-Name)"
    $out += "login=$env:USERNAME"
    if (Test-Path (Join-Path $PSScriptRoot 'ASK-NAME')) { $out += 'askname=1' }
    if (Has-Name) { $out += 'hasname=1' }
    if ($Company -match '"webhook"\s*:\s*"https?://') { $out += 'board=1' }
    if ($Company -match '"devTools"\s*:\s*false') { $out += 'devtools=0' }
    if ($env:AI_WORKER_SKIP_HELPERS) { $out += 'skiphelpers=1' }
    if (Find-Winget) { $out += 'winget=1' }
    $out | ForEach-Object { Write-Output $_ }
    exit 0
  }
  'desktop' {
    $wg = Find-Winget
    if (-not $wg) { Write-Output 'this computer has no winget'; exit 1 }
    exit (Run-Through $wg 'install --id Anthropic.Claude --exact --silent --accept-package-agreements --accept-source-agreements' '')
  }
  'claude-app' {
    # through explorer.exe, as ask-name.ps1 does: the app does not share a console with the installer
    # qua explorer.exe, như ask-name.ps1: app không dùng chung cửa sổ dòng lệnh với bộ cài
    $exe = Join-Path $env:LOCALAPPDATA 'AnthropicClaude\claude.exe'
    if (Test-Path 'Registry::HKEY_CLASSES_ROOT\claude') { Start-Process explorer.exe 'claude://' }
    elseif (Test-Path $exe) { Start-Process explorer.exe $exe }
    else { exit 1 }
    exit 0
  }
  'install' {
    $lead = [string]$env:AI_WORKER_LEAD
    if ($lead -ne 'codex' -and $lead -ne 'cursor') { $lead = 'claude' }
    $lang = if ([string]$env:AI_WORKER_LANG -like 'vi*') { 'vi' } else { 'en' }
    # The name and the account, only for a company package (ASK-NAME) whose user.json has no name yet; the account is the Lead's
    # Tên và tài khoản, chỉ với gói công ty (ASK-NAME) mà user.json chưa có tên; tài khoản là của Lead
    if ((Test-Path (Join-Path $PSScriptRoot 'ASK-NAME')) -and -not (Has-Name)) {
      $name = (([string]$env:AI_WORKER_NAME -replace '[\x00-\x1f]', ' ') -replace '["\\]', '').Trim()
      if (-not $name) {
        if ($lang -eq 'vi') { Write-Output 'Chưa có tên hiển thị.' } else { Write-Output 'No display name was given.' } # i18n-allow
        Write-Output '@@done fail'
        exit 1
      }
      $account = switch ($lead) { 'codex' { Codex-Email } 'cursor' { '' } default { Signed-In-Email } }
      Set-UserField 'name' $name
      Set-UserField 'account' ([string]$account)
    }
    Set-UserField 'language' $lang
    Set-UserField 'lead' $lead
    # What the page chose, for INSTALL-Windows.bat and the files it runs: nothing may ask, and My sessions opens when the window closes
    # Những gì trang đã chọn, cho INSTALL-Windows.bat và các file nó chạy: không gì được hỏi, và trang Phiên của tôi mở khi đóng cửa sổ
    $env:AI_WORKER_STEPS = '1'
    $env:AI_WORKER_LANG = $lang
    $env:AI_WORKER_LEAD = $lead
    $env:AI_WORKER_CLAUDE = $Claude
    $env:AI_WORKER_HAS_APP = if (Claude-App-Installed) { '1' } else { '' }
    $env:AI_WORKER_CODEX_LOGIN = 'y'
    if ($lead -eq 'codex') { $env:AI_WORKER_CODEX = 'y' }
    if (-not $env:AI_WORKER_OPEN_PAGE) { $env:AI_WORKER_OPEN_PAGE = 'y' }
    Remove-Item Env:AI_WORKER_ANSWERS_FILE, Env:AI_WORKER_WINDOW_AUTO, Env:AI_WORKER_HIDDEN -ErrorAction SilentlyContinue
    $top = Split-Path -Parent $PSScriptRoot
    $bat = Join-Path $top 'INSTALL-Windows.bat'
    if (-not (Test-Path -LiteralPath $bat)) { $bat = Join-Path $PSScriptRoot 'INSTALL-Windows.bat' }
    if (-not (Test-Path -LiteralPath $bat)) { Write-Output "INSTALL-Windows.bat not found next to $PSScriptRoot"; Write-Output '@@done fail'; exit 1 }
    exit (Run-Through $env:ComSpec ('/d /c "' + $bat + '"') (Split-Path -Parent $bat))
  }
  default {
    Write-Output 'Usage: install-steps.ps1 probe | desktop | claude-app | install'
    exit 2
  }
}
