# The last part of the Windows install (INSTALL-Windows.bat calls it after the plugin and the helpers): AI Worker for Codex or Cursor
# when one of them is the AI Lead, the other AI tools on the board, the coding tools, then the Done lines. The same steps as
# install-steps.sh on macOS and Ubuntu.
# Phần cuối của việc cài trên Windows (INSTALL-Windows.bat gọi sau plugin và trợ lý): AI Worker cho Codex hoặc Cursor khi một trong
# hai làm AI Lead, các công cụ AI khác lên bảng, công cụ lập trình, rồi các dòng Hoàn tất. Đúng các bước của install-steps.sh trên
# macOS và Ubuntu.
# Input through environment variables: AI_WORKER_LEAD (claude, codex or cursor), AI_WORKER_CLAUDE (the claude command, may be empty),
# AI_WORKER_PLUGIN_IN (1 when the plugin is in Claude Code), AI_WORKER_DEVTOOLS (n to leave the coding tools out).
# Đầu vào qua biến môi trường: AI_WORKER_LEAD (claude, codex hoặc cursor), AI_WORKER_CLAUDE (lệnh claude, có thể rỗng),
# AI_WORKER_PLUGIN_IN (1 khi plugin đã vào Claude Code), AI_WORKER_DEVTOOLS (n để bỏ công cụ lập trình).
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$langFile = Join-Path $PSScriptRoot 'lang.ps1'
if (-not (Test-Path $langFile)) { Write-Host 'lang.ps1 is missing next to after-install.ps1.'; exit 1 }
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
    if ($i -ge $lines.Count) { Write-Host "${question}: "; return '' }
    Write-Host "${question}: $($lines[$i])"
    return [string]$lines[$i]
  }
  return [string](Read-Host $question)
}

$lead = [string]$env:AI_WORKER_LEAD
if ($lead -ne 'codex' -and $lead -ne 'cursor') { $lead = 'claude' }
$leadName = @{ claude = 'Claude Code'; codex = 'Codex'; cursor = 'Cursor' }[$lead]
$claude = [string]$env:AI_WORKER_CLAUDE
$pluginDir = Join-Path $env:USERPROFILE 'claude-plugins-ai-worker\ai-worker'
$companyFile = Join-Path $pluginDir 'web\company.json'
$userFile = Join-Path $env:USERPROFILE '.local\share\ai-worker\user.json'
$company = ''
if (Test-Path $companyFile) { $company = [IO.File]::ReadAllText($companyFile) }
$board = $company -match '"webhook"\s*:\s*"https?://'
$notes = @()
# Run by the installer window (AI_WORKER_STEPS=1): @@step lines for its progress page, the notes as @@note, and the My sessions page
# as @@page, which the window opens when it is closed, instead of here in the middle of the install
# Cửa sổ cài chạy (AI_WORKER_STEPS=1): dòng @@step cho trang tiến trình, các ghi chú thành @@note, và trang Phiên của tôi thành @@page,
# để cửa sổ mở khi người dùng đóng nó, thay vì mở ở đây giữa lúc cài
$inWindow = $env:AI_WORKER_STEPS -eq '1'
function Step([string]$id) { if ($inWindow) { Write-Host "@@step $id" } }

function Find-Codex {
  $c = Get-Command codex -ErrorAction SilentlyContinue
  if ($c) { return $c.Source }
  foreach ($d in @((Join-Path $env:LOCALAPPDATA 'Programs\OpenAI\Codex\bin'), (Join-Path $env:APPDATA 'npm'))) {
    foreach ($n in @('codex.exe', 'codex.cmd')) { if (Test-Path (Join-Path $d $n)) { return (Join-Path $d $n) } }
  }
  return ''
}
function Has-Cursor {
  if (Get-Command cursor -ErrorAction SilentlyContinue) { return $true }
  return (Test-Path (Join-Path $env:LOCALAPPDATA 'Programs\cursor\Cursor.exe')) -or ($env:ProgramFiles -and (Test-Path (Join-Path $env:ProgramFiles 'Cursor\Cursor.exe')))
}
$codex = Find-Codex

# Codex and Cursor on this computer that are not the Lead: shown on the team board too, without asking
# Codex và Cursor có trên máy mà không phải Lead: cũng hiện lên bảng nhóm, không hỏi
$others = @()
if ($board) {
  if ($lead -ne 'codex' -and $codex) { $others += 'codex' }
  if ($lead -ne 'cursor' -and (Has-Cursor)) { $others += 'cursor' }
}
$connector = Join-Path $pluginDir 'connectors\install.ps1'
$name = ''; $account = ''
try { $u = [IO.File]::ReadAllText($userFile) | ConvertFrom-Json; $name = [string]$u.name; $account = [string]$u.account } catch { }
if (-not $name) { $name = [string]$env:USERNAME }
function Connect([string[]]$tools, [bool]$skills) {
  if (-not (Test-Path $connector)) { return $false }
  if (-not $board) {
    if ($skills) { & powershell -NoProfile -ExecutionPolicy Bypass -File $connector -SkillsOnly; return $LASTEXITCODE -eq 0 }
    return $true
  }
  $flag = if ($skills) { '-Skills' } else { '-NoSkills' }
  & powershell -NoProfile -ExecutionPolicy Bypass -File $connector -Tools ($tools -join ',') -Name $name -Account $account $flag
  return $LASTEXITCODE -eq 0
}

Write-Host ''
# AI Worker for Codex or Cursor as the Lead: the hooks and the skills; every connected tool goes in one run, because the connector
# takes the hooks out of a tool left out of its list
# AI Worker cho Codex hay Cursor làm Lead: hook và skill; mọi công cụ nối lên bảng đi trong một lần chạy, vì bộ nối gỡ hook khỏi
# công cụ không có trong danh sách
if ($lead -ne 'claude') {
  Step 'lead'
  if (-not (Connect (@($lead) + $others) $true)) {
    $notes += (Say-Text -AsString "AI Worker for $leadName was not fully set up; see the lines above." "AI Worker cho $leadName chưa cài trọn; xem các dòng ở trên.") # i18n-allow
  }
} elseif ($others.Count) {
  Step 'board'
  [void](Connect $others $false)
}
$shown = @()
if ($board -and $lead -ne 'claude' -and $env:AI_WORKER_PLUGIN_IN -eq '1') { $shown += 'Claude Code' }
foreach ($t in $others) { $shown += @{ codex = 'Codex'; cursor = 'Cursor' }[$t] }
if ($board -and (($lead -eq 'codex') -or ($others -contains 'codex'))) {
  $notes += (Say-Text -AsString 'Codex: open it, type /hooks and trust the AI Worker hooks, so its sessions show on the board.' 'Codex: mở Codex, gõ /hooks và bấm tin cậy các hook của AI Worker, để phiên Codex hiện lên bảng.') # i18n-allow
}

# The coding tools come last: on a slow network everything above is already done
# Công cụ lập trình chạy sau cùng: mạng chậm thì mọi phần ở trên đã xong trước
$devTools = $env:AI_WORKER_DEVTOOLS -ne 'n' -and $company -notmatch '"devTools"\s*:\s*false'
$deps = Join-Path $PSScriptRoot 'install-deps.ps1'
if ($devTools -and (Test-Path $deps)) {
  Step 'devtools'
  # an empty value is left out: PowerShell 5 drops an empty argument, and the parameter before it is then missing its value
  # giá trị rỗng thì bỏ ra: PowerShell 5 bỏ mất tham số rỗng, và tham số đứng trước nó thiếu giá trị
  $depsArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $deps, '-Plugin', $pluginDir, '-Lead', $lead)
  if ($claude) { $depsArgs += @('-Claude', $claude) }
  if ($codex) { $depsArgs += @('-Codex', $codex) }
  & powershell @depsArgs
}

# ---- done ----
# ---- hoàn tất ----
Write-Host ''
Say-Text '== Done ==' '== Hoàn tất =='
Say-Text "  + AI Worker for $leadName" "  + AI Worker cho $leadName"
if ($devTools) { Say-Text '  + Coding tools: Node.js, MCP Playwright, MCP Chrome DevTools' '  + Công cụ lập trình: Node.js, MCP Playwright, MCP Chrome DevTools' } # i18n-allow
if ($shown.Count) {
  Say-Text "  + $($shown -join ', ') now show on the team board (session counts only)" "  + $($shown -join ', ') đã hiện lên bảng nhóm (chỉ gửi số phiên)"
  if ($others.Count -or $lead -ne 'claude') {
    $off = "powershell -ExecutionPolicy Bypass -File `"$env:USERPROFILE\.local\share\ai-worker\connector\install.ps1`" -Uninstall"
    Say-Text "    To stop it: $off" "    Muốn tắt: $off"
  }
}
if ($lead -eq 'claude') {
  Say-Text '  + Skills installed, such as /make-skill, /qa-test, /draw-flow. Type / in Claude Code to see them all.' '  + Bộ skill đã cài, như /make-skill, /qa-test, /draw-flow. Gõ / trong Claude Code để xem hết.'
} else {
  Say-Text "  + Skills installed, such as /qa-test, /draw-flow. Type / in $leadName to see them all." "  + Bộ skill đã cài, như /qa-test, /draw-flow. Gõ / trong $leadName để xem hết."
}
foreach ($n in $notes) { Write-Host "  ! $n"; if ($inWindow) { Write-Host "@@note $n" } }
if ($lead -eq 'cursor') { Say-Text '  ! Sign in to Cursor when you open it the first time' '  ! Đăng nhập Cursor khi mở lần đầu' } # i18n-allow
if ($lead -eq 'cursor' -and $inWindow) { Write-Host ('@@note ' + (Say-Text -AsString 'Sign in to Cursor when you open it the first time.' 'Đăng nhập Cursor khi mở lần đầu.')) } # i18n-allow
Write-Host ''
if ($lead -eq 'claude') {
  Say-Text 'Open Claude Code and type /me to see your sessions. If it is already open, type /reload-plugins first.' 'Mở Claude Code, gõ /me để xem các phiên của bạn. Nếu đang mở sẵn thì gõ /reload-plugins trước.'
} else {
  Say-Text "Open $leadName as usual." "Mở $leadName như bình thường."
}

# The My sessions page: the plugin copies it only at its first session, so put the same files there now, then offer to open it
# Trang Phiên của tôi: plugin chỉ chép trang ở phiên đầu tiên, nên chép sẵn đúng các file đó ngay, rồi hỏi có mở không
if ($env:AI_WORKER_PLUGIN_IN -eq '1' -and -not $env:AI_WORKER_SKIP_HELPERS) {
  $web = Join-Path $env:USERPROFILE '.local\share\ai-worker'
  New-Item -ItemType Directory -Force -Path $web | Out-Null
  foreach ($f in @('index.html', 'i18n.js', 'index.vi.js', 'ops.vi.js', 'ops.js', 'ops.css', 'ops3d.js', 'three.js', 'three.LICENSE')) {
    Copy-Item -Force -ErrorAction SilentlyContinue (Join-Path $pluginDir "web\$f") $web
  }
  if (-not (Test-Path (Join-Path $web 'config.js'))) { Copy-Item -ErrorAction SilentlyContinue (Join-Path $pluginDir 'web\config.js') $web }
  $page = Join-Path $web 'index.html'
  if ((Test-Path $page) -and $inWindow) {
    if ($env:AI_WORKER_OPEN_PAGE -ne 'n') { Write-Host "@@page $page" }
  } elseif ((Test-Path $page) -and -not $env:AI_WORKER_NO_OPEN) {
    # chosen in the installer window (AI_WORKER_OPEN_PAGE = y or n), else asked here
    # đã chọn trong cửa sổ cài (AI_WORKER_OPEN_PAGE = y hoặc n), không thì hỏi ở đây
    $open = [string]$env:AI_WORKER_OPEN_PAGE
    if ($open -ne 'y' -and $open -ne 'n') {
      $reply = Ask (Say-Text -AsString 'Open My sessions in the browser? (Enter = yes, n = no)' 'Mở trang Phiên của tôi trong trình duyệt? (Enter = có, n = không)') # i18n-allow
      $open = if ($reply.Trim().ToLower() -eq 'n') { 'n' } else { 'y' }
    }
    if ($open -eq 'y') { try { Start-Process $page } catch { } }
  }
}
exit 0
