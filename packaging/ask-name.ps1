# The questions of the Windows installer (called by INSTALL-Windows.bat): the AI Lead, the Claude sign-in, the display name.
# Các câu hỏi của file cài Windows (INSTALL-Windows.bat gọi): AI Lead, đăng nhập Claude, tên hiển thị.
# It receives its input through environment variables (empty parameters are easily dropped by PowerShell 5):
# Nhận qua biến môi trường (tham số rỗng dễ bị PowerShell 5 bỏ mất):
#   AI_WORKER_CLAUDE         the claude command that was found (empty if none)
#   AI_WORKER_CLAUDE         lệnh claude đã tìm thấy (rỗng nếu chưa có)
#   AI_WORKER_HAS_APP        1 if the computer has the Claude Desktop app
#   AI_WORKER_HAS_APP        1 nếu máy có app Claude Desktop
#   AI_WORKER_USER_FILE      user.json to write when the name is needed (empty = normal package, do not ask the name)
#   AI_WORKER_USER_FILE      file user.json cần ghi khi cần hỏi tên (rỗng = gói thường, không hỏi tên)
#   AI_WORKER_SETTINGS_FILE  user.json that always gets the language field
#   AI_WORKER_SETTINGS_FILE  user.json luôn được ghi trường language
#   AI_WORKER_CMD_OUT        file to report back the claude command found after the app is opened (the app downloads it when the Code tab opens)
#   AI_WORKER_CMD_OUT        file để báo lại lệnh claude tìm thấy sau khi mở app (app tải về khi mở tab Code)
#   AI_WORKER_LEAD_OUT       file to report back the AI Lead chosen: claude, codex or cursor
#   AI_WORKER_LEAD_OUT       file để báo lại AI Lead đã chọn: claude, codex hoặc cursor
#   AI_WORKER_LANG_OUT       file to report back the language chosen: en or vi
#   AI_WORKER_LANG_OUT       file để báo lại ngôn ngữ đã chọn: en hoặc vi
#   AI_WORKER_CHOICES_OUT    file to report back what the window chose, one KEY=value per line for INSTALL-Windows.bat:
#   AI_WORKER_CHOICES_OUT    file để báo lại những gì cửa sổ đã chọn, mỗi dòng một KEY=giá trị cho INSTALL-Windows.bat:
#                            HAS_APP (Claude Desktop installed from the window), AI_WORKER_CODEX / CODEX_LOGIN / GEMMA / GEMINI / OPEN_PAGE (y or n)
#                            HAS_APP (Claude Desktop được cài từ cửa sổ), AI_WORKER_CODEX / CODEX_LOGIN / GEMMA / GEMINI / OPEN_PAGE (y hoặc n)
#   AI_WORKER_ASK_LANG       1 when no language was given: the window's first page asks it, or a text question
#   AI_WORKER_ASK_LANG       1 khi chưa có ngôn ngữ: trang đầu của cửa sổ hỏi, hoặc một câu hỏi bằng chữ
#   AI_WORKER_NO_WINDOW      1 = ask in text even when a window could open
#   AI_WORKER_NO_WINDOW      1 = hỏi bằng chữ dù mở được cửa sổ
# The questions open in a window (install-window.ps1) when Windows can show one; else they are asked in text, as before.
# Các câu hỏi mở trong một cửa sổ (install-window.ps1) khi Windows hiện được; không thì hỏi bằng chữ như cũ.
# Exit codes: 0 done, 1 no name, 3 out of answers, 4 Claude chosen but missing, 5 the window was closed.
# Mã thoát: 0 xong, 1 không có tên, 3 hết câu trả lời, 4 chọn Claude mà máy chưa có, 5 người dùng đóng cửa sổ.
# PowerShell reads Vietnamese typed in; cmd may not.
# PowerShell đọc được tiếng Việt gõ vào; cmd thì không chắc.
$Claude = [string]$env:AI_WORKER_CLAUDE
$HasApp = [string]$env:AI_WORKER_HAS_APP
$UserFile = [string]$env:AI_WORKER_USER_FILE
$SettingsFile = [string]$env:AI_WORKER_SETTINGS_FILE
$CmdOut = [string]$env:AI_WORKER_CMD_OUT
$LeadOut = [string]$env:AI_WORKER_LEAD_OUT
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$langFile = Join-Path $PSScriptRoot 'lang.ps1'
if (-not (Test-Path $langFile)) { Write-Host 'lang.ps1 is missing next to this file: unzip the whole zip file and run again. / Thiếu lang.ps1 cạnh file này: giải nén cả file zip rồi chạy lại.'; exit 1 } # i18n-allow
. $langFile
# Ask one line; for automatic install / tests: take answers one by one from the file AI_WORKER_ANSWERS_FILE (PowerShell swallows stdin when it starts)
# Hỏi một dòng; cài tự động / thử nghiệm: lấy lần lượt từ file AI_WORKER_ANSWERS_FILE (stdin bị PowerShell đọc mất khi khởi động)
function Ask([string]$question) {
  if ($env:AI_WORKER_ANSWERS_FILE) {
    $counter = "$env:AI_WORKER_ANSWERS_FILE.pos"
    $i = 0
    if (Test-Path $counter) { $i = [int](Get-Content $counter) }
    Set-Content -Path $counter -Value ($i + 1)
    $lines = @([IO.File]::ReadAllLines($env:AI_WORKER_ANSWERS_FILE, [Text.Encoding]::UTF8))
    if ($i -ge $lines.Count) {
      Say-Text "${question}: (out of answers)" "${question}: (hết câu trả lời)"
      exit 3
    }
    Write-Host "${question}: $($lines[$i])"
    return [string]$lines[$i]
  }
  return [string](Read-Host $question)
}

# The functions that look at this computer: find-tools.ps1, shared with install-steps.ps1
# Các hàm dò máy: find-tools.ps1, dùng chung với install-steps.ps1
$toolsFile = Join-Path $PSScriptRoot 'find-tools.ps1'
if (-not (Test-Path $toolsFile)) { Write-Host 'find-tools.ps1 is missing next to this file: unzip the whole zip file and run again. / Thiếu find-tools.ps1 cạnh file này: giải nén cả file zip rồi chạy lại.'; exit 1 } # i18n-allow
. $toolsFile

# Save the language and the AI Lead in user.json (the plugin reads them); other fields stay as they are
# Ghi ngôn ngữ và AI Lead vào user.json (plugin đọc các trường này); các trường khác giữ nguyên
function Save-Language {
  if (-not $SettingsFile) { return }
  try {
    New-Item -ItemType Directory -Force -Path (Split-Path $SettingsFile) | Out-Null
    $data = [pscustomobject]@{}
    if ((Test-Path $SettingsFile) -and ([IO.File]::ReadAllText($SettingsFile).Trim())) {
      $data = [IO.File]::ReadAllText($SettingsFile) | ConvertFrom-Json
    }
    $data | Add-Member -NotePropertyName language -NotePropertyValue $env:AI_WORKER_LANG -Force
    if ($script:lead) { $data | Add-Member -NotePropertyName lead -NotePropertyValue $script:lead -Force }
    [IO.File]::WriteAllText($SettingsFile, ($data | ConvertTo-Json -Compress), (New-Object Text.UTF8Encoding $false))
  } catch { }
}

function State([bool]$here) { if ($here) { return (Say-Text -AsString 'installed' 'đã cài') } else { return (Say-Text -AsString 'not installed' 'chưa cài') } } # i18n-allow

# Ask for a name only when user.json has no name yet (it may hold just the language from an earlier install)
# Chỉ hỏi tên khi user.json chưa có tên (file có thể chỉ có ngôn ngữ từ lần cài trước)
$hasName = $false
if ($UserFile -and (Test-Path $UserFile)) {
  try { $hasName = [bool]([IO.File]::ReadAllText($UserFile) | ConvertFrom-Json).name } catch { $hasName = $false }
}
$needName = [bool]($UserFile -and -not $hasName)

# ---- after the questions: what the window chose, or the text questions when there was no window; writes the answers for ----
# ---- INSTALL-Windows.bat (language, Lead, claude command, choices, user.json). Returns the exit code: 0 done, 1 no name, ----
# ---- 4 Claude chosen but missing. The window calls it when Install is clicked, then runs the install itself. ----
# ---- sau các câu hỏi: những gì cửa sổ đã chọn, hoặc các câu hỏi bằng chữ khi không có cửa sổ; ghi câu trả lời cho ----
# ---- INSTALL-Windows.bat (ngôn ngữ, Lead, lệnh claude, lựa chọn, user.json). Trả về mã thoát: 0 xong, 1 không có tên, ----
# ---- 4 chọn Claude mà máy chưa có. Cửa sổ gọi hàm này khi bấm Cài đặt, rồi tự chạy phần cài. ----
$script:lead = ''
$script:choices = @()
function Finish-Questions($window) {
  if ($window) {
    $env:AI_WORKER_LANG = $window.lang
    # the Claude app downloaded Claude Code while the window was open: report the command back to INSTALL-Windows.bat
    # app Claude tải Claude Code về trong lúc cửa sổ mở: báo lệnh đó lại cho INSTALL-Windows.bat
    if ($window.claude -and $window.claude -ne [string]$env:AI_WORKER_CLAUDE) {
      $script:Claude = $window.claude
      if ($CmdOut) { [IO.File]::WriteAllText($CmdOut, $script:Claude, (New-Object Text.UTF8Encoding $false)) }
    }
    # Claude installed while the window was open, and the window did not look for its claude.exe: look once more before the plugin step
    # Claude được cài trong lúc cửa sổ mở mà cửa sổ chưa tìm claude.exe của nó: tìm thêm lần nữa trước bước cài plugin
    if (-not $script:Claude -and $window.lead -eq 'claude') {
      $script:Claude = Find-Claude
      if ($script:Claude -and $CmdOut) { [IO.File]::WriteAllText($CmdOut, $script:Claude, (New-Object Text.UTF8Encoding $false)) }
    }
  } elseif ($env:AI_WORKER_ASK_LANG -eq '1') {
    Write-Host 'Language / Ngôn ngữ:  1) English   2) Tiếng Việt' # i18n-allow
    $env:AI_WORKER_LANG = if (([string](Ask '[1]')).Trim() -eq '2') { 'vi' } else { 'en' }
  }
  if ($env:AI_WORKER_LANG_OUT) { [IO.File]::WriteAllText($env:AI_WORKER_LANG_OUT, $env:AI_WORKER_LANG, (New-Object Text.UTF8Encoding $false)) }

  # ---- the AI Lead: where the person chats and gives work; it hands side jobs to the helpers ----
  # ---- AI Lead: nơi người dùng trò chuyện và giao việc; nó chia việc phụ cho các trợ lý ----
  $codexHere = [bool](Find-Codex)
  $claudeState = if (Signed-In-Email) { Say-Text -AsString 'signed in' 'đã đăng nhập' } elseif ($script:Claude -or $script:HasApp -eq '1') { Say-Text -AsString 'not signed in' 'chưa đăng nhập' } else { Say-Text -AsString 'not installed' 'chưa cài' } # i18n-allow
  $script:lead = ''
  if ($window) { $script:lead = $window.lead }
  $tries = 0
  while (-not $script:lead) {
    $tries++
    # Cursor still missing after three tries: Claude Code, the recommended one
    # ba lần vẫn chưa có Cursor: Claude Code, Lead được khuyến nghị
    if ($tries -gt 3) { $script:lead = 'claude'; break }
    Write-Host ''
    Say-Text "Found on this computer: Claude Code ($claudeState), Codex ($(State $codexHere)), Cursor ($(State (Has-Cursor)))" "Đã dò trên máy: Claude Code ($claudeState), Codex ($(State $codexHere)), Cursor ($(State (Has-Cursor)))"
    Say-Text 'Choose the AI Lead (where you chat and give work; it hands side jobs to the helpers):' 'Chọn AI Lead (nơi bạn trò chuyện và giao việc; nó chia việc phụ cho các trợ lý):'
    Say-Text '  1) Claude Code (recommended)' '  1) Claude Code (khuyến nghị)'
    Write-Host '  2) Codex'
    Write-Host '  3) Cursor'
    $pick = ([string](Ask (Say-Text -AsString 'Choose [1]' 'Chọn [1]'))).Trim() # i18n-allow
    switch ($pick) {
      '2' {
        # a missing Codex is installed with OpenAI's official installer at the helpers step (helpers.ps1)
        # Codex còn thiếu được cài bằng bộ cài chính thức của OpenAI ở bước trợ lý (helpers.ps1)
        if (-not $codexHere) { Say-Text 'Codex is not on this computer yet: the installer adds it with OpenAI''s official installer.' 'Máy chưa có Codex: bộ cài sẽ thêm nó bằng bộ cài chính thức của OpenAI.' } # i18n-allow
        $script:lead = 'codex'
      }
      '3' {
        if (-not (Has-Cursor)) {
          Say-Text 'Cursor is not on this computer. Download it at https://cursor.com/download and install it.' 'Máy chưa có Cursor. Tải tại https://cursor.com/download rồi cài.'
          if (-not $env:AI_WORKER_NO_OPEN) { try { Start-Process 'https://cursor.com/download' } catch { } }
          [void](Ask (Say-Text -AsString 'When it is installed, press Enter to look again' 'Cài xong thì nhấn Enter để kiểm lại')) # i18n-allow
        }
        if (Has-Cursor) { $script:lead = 'cursor' }
      }
      default { $script:lead = 'claude' }
    }
  }
  $lead = $script:lead
  if ($LeadOut) { [IO.File]::WriteAllText($LeadOut, $lead, (New-Object Text.UTF8Encoding $false)) }
  # What the window chose, so the later steps ask nothing (no window: nothing written, they ask as before);
  # the window passes the same lines to the install it runs
  # Những gì cửa sổ đã chọn, để các bước sau không hỏi gì (không có cửa sổ: không ghi, các bước sau hỏi như cũ);
  # cửa sổ truyền đúng các dòng này cho phần cài nó chạy
  $script:choices = @()
  if ($window) {
    if ($script:HasApp -eq '1') { $script:choices += 'HAS_APP=1' }
    if (-not $env:AI_WORKER_SKIP_HELPERS -and $window.help) {
      $h = $window.help
      $yn = { param($b) if ($b) { 'y' } else { 'n' } }
      # Codex as the Lead is always installed at the helpers step
      # Codex làm Lead thì luôn được cài ở bước trợ lý
      $script:choices += "AI_WORKER_CODEX=$(& $yn ($lead -eq 'codex' -or $h.codex))"
      $script:choices += 'AI_WORKER_CODEX_LOGIN=y'
      $script:choices += "AI_WORKER_GEMMA=$(& $yn $h.gemma)"
      $script:choices += "AI_WORKER_GEMINI=$(& $yn $h.gemini)"
      $script:choices += "AI_WORKER_OPEN_PAGE=$(& $yn $h.open)"
    }
    if ($env:AI_WORKER_CHOICES_OUT) {
      [IO.File]::WriteAllText($env:AI_WORKER_CHOICES_OUT, (($script:choices | ForEach-Object { "$_`r`n" }) -join ''), (New-Object Text.UTF8Encoding $false))
    }
  }
  # Claude chosen but not on this computer: INSTALL-Windows.bat offers to install it (exit code 4), so nothing more to ask here
  # Chọn Claude mà máy chưa có: INSTALL-Windows.bat đề nghị cài (mã thoát 4), nên ở đây không hỏi gì thêm
  if ($lead -eq 'claude' -and -not $script:Claude -and $script:HasApp -ne '1') { return 4 }

  # Sign in (Claude as the Lead): we cannot sign in to the Claude app for the user, so open the app, let them sign in, then wait for confirmation
  # Đăng nhập (Claude làm Lead): không đăng nhập hộ được app Claude, nên mở app cho nhân viên tự đăng nhập rồi chờ xác nhận
  $account = Signed-In-Email
  if ($lead -ne 'claude') {
    # the email comes from the Lead's account
    # email lấy từ tài khoản của Lead
    if ($lead -eq 'codex') { $account = Codex-Email } else { $account = '' }
  } elseif ($account) {
    Say-Text "Claude is signed in: $account" "Claude đã đăng nhập: $account"
  } elseif ($window) {
    # the window already offered the sign-in, with its own buttons: nothing more to ask
    # cửa sổ đã mời đăng nhập bằng nút của nó: không hỏi gì thêm
  } elseif ($script:HasApp -eq '1') {
    Write-Host ''
    Say-Text 'Claude does not look signed in on this computer. Opening the Claude app...' 'Chưa thấy Claude đăng nhập trên máy này. Đang mở app Claude...'
    # Through explorer.exe the app does not share this window, so its warnings do not print here.
    # Mở qua explorer.exe thì app không dùng chung cửa sổ này, nên cảnh báo của app không in ra đây.
    $exe = Join-Path $env:LOCALAPPDATA 'AnthropicClaude\claude.exe'
    try {
      if (Test-Path 'Registry::HKEY_CLASSES_ROOT\claude') { Start-Process explorer.exe 'claude://' }
      elseif (Test-Path $exe) { Start-Process explorer.exe $exe }
    } catch { }
    Say-Text 'In the Claude app: if you see the sign-in screen, sign in,' 'Trong app Claude: nếu thấy màn hình đăng nhập thì đăng nhập,'
    Say-Text 'then click the Code tab once (so the app downloads Claude Code to this computer).' 'rồi bấm sang tab Code một lần (để app tải phần Claude Code về máy).'
    [void](Ask (
      Say-Text -AsString 'When done, press Enter here to continue installing' 'Xong thì nhấn Enter ở đây để cài tiếp'))
    if (-not $script:Claude) {
      $script:Claude = Find-Claude
      if ($script:Claude -and $CmdOut) { [IO.File]::WriteAllText($CmdOut, $script:Claude, (New-Object Text.UTF8Encoding $false)) }
    }
    $account = Signed-In-Email
    if ($account) {
      Say-Text "Claude is signed in: $account" "Claude đã đăng nhập: $account"
    }
  } elseif ($script:Claude) {
    Write-Host ''
    Say-Text 'Claude Code is not signed in.' 'Claude Code chưa đăng nhập.'
    $answer = (Ask (
      Say-Text -AsString 'Open the browser to sign in now? (Enter = yes, type n = later)' 'Mở trình duyệt để đăng nhập ngay? (Enter = có, gõ n = để sau)'))
    if ($answer.Trim().ToLower() -ne 'n') {
      try { & $script:Claude auth login --claudeai } catch {
        Say-Text 'Sign-in not finished; you can sign in later.' 'Đăng nhập chưa xong; đăng nhập sau cũng được.'
      }
      $account = Signed-In-Email
      if ($account) {
        Say-Text "Claude is signed in: $account" "Claude đã đăng nhập: $account"
      }
    }
  }

  if (-not $needName) { Save-Language; return 0 }

  Write-Host ''
  Say-Text 'Only numbers (sessions, tokens, cost) go to the team board. No chat content, no file names.' 'Chỉ gửi số liệu (số phiên, token, chi phí) lên bảng nhóm. Không gửi nội dung trò chuyện, không gửi tên file.'
  $service = @{ claude = 'Claude'; codex = 'ChatGPT'; cursor = 'Cursor' }[$lead]
  if ($account) { Say-Text "$service account: $account" "Tài khoản ${service}: $account" } # i18n-allow
  else { Say-Text "$service account: picked up by itself when you sign in to $service" "Tài khoản ${service}: tự lấy khi bạn đăng nhập $service" } # i18n-allow
  # The display name: the full name of this Windows account, Enter keeps it; never the computer's name
  # Tên hiển thị: tên đầy đủ của tài khoản Windows này, Enter là giữ; không bao giờ là tên máy
  $default = Full-Name
  if (-not $default) { $default = [string]$env:USERNAME }
  $name = ''
  if ($window) { $name = [string]$window.name }
  $asked = 0
  while (-not $name.Trim()) {
    $asked++
    if ($asked -gt 5) { return 1 }
    if ($default) { $name = [string](Ask (Say-Text -AsString "Display name [$default]" "Tên hiển thị [$default]")) } else { $name = [string](Ask (Say-Text -AsString 'Display name' 'Tên hiển thị')) } # i18n-allow
    if (-not $name.Trim()) { $name = $default }
  }
  $name = (($name -replace '[\x00-\x1f]', ' ') -replace '["\\]', '').Trim()

  New-Item -ItemType Directory -Force -Path (Split-Path $UserFile) | Out-Null
  $json = @{ name = $name; account = $account } | ConvertTo-Json -Compress
  [IO.File]::WriteAllText($UserFile, $json, (New-Object Text.UTF8Encoding $false))
  Say-Text "Saved. You can edit it later at: $UserFile" "Đã lưu. Sửa sau ở: $UserFile"
  Save-Language
  return 0
}

# ---- the window: the same questions as Finish-Questions asks in text, with buttons, and then the install itself, on its ----
# ---- progress page; when it cannot open, the text questions, and INSTALL-Windows.bat installs in the console as before ----
# ---- cửa sổ: cùng các câu hỏi Finish-Questions hỏi bằng chữ, có nút bấm, rồi chính phần cài, ở trang tiến trình của nó; ----
# ---- không mở được thì hỏi bằng chữ, và INSTALL-Windows.bat cài trong cửa sổ dòng lệnh như cũ ----
# Exit codes after the window: 6 installed (done, or the two commands to paste), 7 the install failed; both already shown in the window.
# 8: no console (AI_WORKER_HIDDEN, from AIWorkerSetup.exe) and no window either: the caller opens a console window and runs again.
# Mã thoát sau cửa sổ: 6 đã cài (xong, hoặc còn hai lệnh để dán), 7 cài lỗi; cả hai đều đã hiện trong cửa sổ.
# 8: không có cửa sổ dòng lệnh (AI_WORKER_HIDDEN, từ AIWorkerSetup.exe) mà cũng không mở được cửa sổ cài: nơi gọi mở cửa sổ dòng lệnh rồi chạy lại.
$window = $null
$windowFile = Join-Path $PSScriptRoot 'install-window.ps1'
if (Test-Path $windowFile) {
  . $windowFile
  if (Window-Wanted) {
    try { $window = @(Show-InstallWindow $needName ([bool]$UserFile) { param($w) Finish-Questions $w })[-1] } catch {
      Write-Host "[window] $($_.Exception.Message)"
      $window = $null
    }
  }
}
if ($window -isnot [hashtable]) { $window = $null }
if ($window -and $window.quit) { exit 5 }
if ($window -and $window.outcome) { if ($window.outcome -eq 'fail') { exit 7 } else { exit 6 } }
# the questions were answered in the window but there is nothing to install from it (code 1 or 4): INSTALL-Windows.bat goes on
# câu hỏi đã trả lời trong cửa sổ nhưng không có gì để cài từ đó (mã 1 hoặc 4): INSTALL-Windows.bat làm tiếp
if ($window -and $null -ne $window.code) { exit ([int]$window.code) }
if ($env:AI_WORKER_HIDDEN -eq '1') { exit 8 }
exit ([int](@(Finish-Questions $window)[-1]))
