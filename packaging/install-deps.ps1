# The coding tools, the last part of the install on Windows: Node.js, then the Playwright and Chrome DevTools MCP servers, added to the
# AI Lead chosen: Claude Code (claude mcp add), Codex (codex mcp add) or Cursor (%USERPROFILE%\.cursor\mcp.json, merged).
# Anything missing is reported at the end; it does not break the install. Python and Chrome are only checked, not installed.
# Công cụ lập trình, phần cuối của việc cài trên Windows: Node.js, rồi hai máy chủ MCP Playwright và Chrome DevTools, thêm vào
# AI Lead đã chọn: Claude Code (claude mcp add), Codex (codex mcp add) hoặc Cursor (%USERPROFILE%\.cursor\mcp.json, gộp vào).
# Thiếu gì thì báo ở cuối, không làm hỏng việc cài. Python và Chrome chỉ được kiểm, không cài.
# Two extras are installed only when asked beforehand: AI_WORKER_WITH_STAGESHOW=y, AI_WORKER_WITH_VIDEO=y.
# Hai phần thêm chỉ cài khi được yêu cầu trước: AI_WORKER_WITH_STAGESHOW=y, AI_WORKER_WITH_VIDEO=y.
param([string]$Plugin, [string]$Claude, [string]$Lead = 'claude', [string]$Codex = '')
$ErrorActionPreference = 'Continue'
$langFile = Join-Path $PSScriptRoot 'lang.ps1'
if (-not (Test-Path $langFile)) { Write-Host 'lang.ps1 is missing next to install-deps.ps1. / Thiếu lang.ps1 cạnh install-deps.ps1.'; exit 1 } # i18n-allow
. $langFile
$missing = @()
# Reviewed commits: do not take the latest, because this is third-party code that runs on staff computers
# Commit đã rà: không lấy bản mới nhất, vì đây là mã của bên thứ ba chạy trên máy nhân viên
$videoCommit = '43bd349a136651865ecfa6ea1cf012f6e957d304'
$stageshowCommit = '299140fafd08df55a9c234e610c3f64af3f45531'
function Refresh-Path { $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + "$env:USERPROFILE\.local\bin" }
function Has($name) { [bool](Get-Command $name -ErrorAction SilentlyContinue) }
function Node-Ok {
  if (-not ((Has node) -and (Has npm))) { return $false }
  # stageshow and chrome-devtools-mcp need Node 20.19 or newer
  # stageshow và chrome-devtools-mcp cần Node từ 20.19
  node -e "const [a,b]=process.versions.node.split('.').map(Number);process.exit(a>20||(a===20&&b>=19)?0:1)"
  return $LASTEXITCODE -eq 0
}
function Install-Package($package) {
  if (-not (Has winget)) { return $false }
  winget install -e --id $package --silent --accept-package-agreements --accept-source-agreements | Out-Null
  Refresh-Path
  return $true
}
Write-Host ''
Say-Text '== Coding tools ==' '== Công cụ lập trình =='
if (-not (Node-Ok)) {
  Say-Text 'Installing Node.js ...' 'Cài Node.js ...'
  $null = Install-Package 'OpenJS.NodeJS.LTS'
  if (-not (Node-Ok)) {
    $missing += (
      Say-Text -AsString 'Node.js: download it from https://nodejs.org, then run the installer again' 'Node.js: tải tại https://nodejs.org rồi chạy lại file cài')
  }
}
$hasPy = $false
foreach ($p in @('python', 'py')) { if (Has $p) { & $p --version *> $null; if ($LASTEXITCODE -eq 0) { $hasPy = $true } } }
if (-not $hasPy) {
  $missing += (
    Say-Text -AsString 'Python 3 (for ui-ux-pro-max): download it from https://www.python.org' 'Python 3 (cho ui-ux-pro-max): tải tại https://www.python.org')
}
$chrome = @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe")
if (-not ($chrome | Where-Object { Test-Path $_ })) {
  # Only checked, never installed (it needs an admin password); @@chrome lets the installer window show it on the Done page with a
  # download button, as install-deps.sh does
  # Chỉ kiểm, không cài (cần mật khẩu quản trị); @@chrome để cửa sổ cài hiện nó ở trang Hoàn tất kèm nút tải, như install-deps.sh
  if ($env:AI_WORKER_STEPS -eq '1') { Write-Host '@@chrome' }
  $missing += (
    Say-Text -AsString 'Google Chrome (for the web testing skill): download it from https://www.google.com/chrome' 'Google Chrome (cho skill kiểm thử web): tải tại https://www.google.com/chrome')
}
# One MCP server added to the AI Lead. Pinned to the versions tried (2026-11-04): @latest can change how it runs without notice.
# Một máy chủ MCP thêm vào AI Lead. Ghim đúng bản đã thử (04/11/2026): @latest có thể đổi cách chạy mà không báo.
$leadName = @{ codex = 'Codex'; cursor = 'Cursor' }[$Lead]
if (-not $leadName) { $leadName = 'Claude Code' }
function Add-Mcp([string]$name, [string[]]$npxArgs) {
  switch ($Lead) {
    'codex' {
      if (-not $Codex) { return $false }
      & cmd /d /c "`"$Codex`" mcp remove $name" *> $null
      & cmd /d /c "`"$Codex`" mcp add $name -- cmd /c npx -y $($npxArgs -join ' ')" *> $null
      return $LASTEXITCODE -eq 0
    }
    'cursor' {
      # merged into mcp.json: a server of the same name already there stays as it is, it may be the person's own
      # gộp vào mcp.json: máy chủ cùng tên đã có thì giữ nguyên, có thể là của chính người dùng
      $file = Join-Path $env:USERPROFILE '.cursor\mcp.json'
      try {
        New-Item -ItemType Directory -Force -Path (Split-Path $file) | Out-Null
        $data = [pscustomobject]@{}
        if ((Test-Path $file) -and ([IO.File]::ReadAllText($file).Trim())) { $data = [IO.File]::ReadAllText($file) | ConvertFrom-Json }
        if (-not $data.mcpServers) { $data | Add-Member -NotePropertyName mcpServers -NotePropertyValue ([pscustomobject]@{}) -Force }
        if (-not $data.mcpServers.$name) {
          $data.mcpServers | Add-Member -NotePropertyName $name -NotePropertyValue ([pscustomobject]@{ command = 'cmd'; args = @('/c', 'npx', '-y') + $npxArgs })
          [IO.File]::WriteAllText($file, ($data | ConvertTo-Json -Depth 20), (New-Object Text.UTF8Encoding $false))
        }
        return $true
      } catch { return $false }
    }
    default {
      if (-not $Claude) { return $false }
      & cmd /d /c "`"$Claude`" mcp remove --scope user $name" *> $null
      & cmd /d /c "`"$Claude`" mcp add --scope user $name -- cmd /c npx -y $($npxArgs -join ' ')" *> $null
      return $LASTEXITCODE -eq 0
    }
  }
}
if (Has npx) {
  Say-Text "Adding MCP Playwright (web testing) to $leadName ..." "Thêm MCP Playwright (test web) vào $leadName ..."
  if (-not (Add-Mcp 'playwright' @('@playwright/mcp@0.0.84', '--browser', 'chrome'))) {
    $missing += (Say-Text -AsString "MCP Playwright: could not be added to $leadName" "MCP Playwright: chưa thêm được vào $leadName") # i18n-allow
  }
  Say-Text "Adding MCP Chrome DevTools (console, network) to $leadName ..." "Thêm MCP Chrome DevTools (xem console, mạng) vào $leadName ..."
  if (-not (Add-Mcp 'chrome-devtools' @('chrome-devtools-mcp@1.12.0'))) {
    $missing += (Say-Text -AsString "MCP Chrome DevTools: could not be added to $leadName" "MCP Chrome DevTools: chưa thêm được vào $leadName") # i18n-allow
  }
}
# stageshow (sample UI images and animations): MIT code, but the app icons and logos with it belong to their owners (NOTICE.md); only when asked
# stageshow (ảnh và hoạt cảnh giao diện mẫu): mã MIT, nhưng biểu tượng ứng dụng và logo kèm theo thuộc chủ của chúng (NOTICE.md); chỉ khi được yêu cầu
$reply = $env:AI_WORKER_WITH_STAGESHOW
if ($reply -eq 'y' -or $reply -eq 'Y') {
  $d = "$env:USERPROFILE\.claude\skills\stageshow"
  if (Test-Path $d) {
    Say-Text "$d already exists, left as it is." "Đã có $d, giữ nguyên."
  } else {
    $t = Join-Path $env:TEMP ("s" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $t, $d | Out-Null
    curl.exe -fsSL -m 300 "https://codeload.github.com/benjitaylor/skills/tar.gz/$stageshowCommit" -o "$t\s.tgz"
    if ($LASTEXITCODE -eq 0) { tar.exe -xzf "$t\s.tgz" -C "$d" --strip-components=2 "skills-$stageshowCommit/stageshow" }
    if ($LASTEXITCODE -eq 0) {
      Say-Text "Installed stageshow into $d" "Đã cài stageshow vào $d"
      if (Has npm) {
        Push-Location $d
        npm ci --no-audit --no-fund --loglevel=error
        if ($LASTEXITCODE -ne 0) {
          $missing += (
            Say-Text -AsString "stageshow: go to $d and run  npm ci" "stageshow: vào $d chạy  npm ci")
        }
        Pop-Location
      } else {
        $missing += (
          Say-Text -AsString "stageshow: needs Node, then go to $d and run  npm ci" "stageshow: cần Node rồi vào $d chạy  npm ci")
      }
    } else {
      Remove-Item -Recurse -Force $d
      $missing += (
        Say-Text -AsString 'stageshow: could not be downloaded, run the installer again when you have internet' 'stageshow: tải không được, chạy lại file cài khi có mạng')
    }
    Remove-Item -Recurse -Force $t -ErrorAction SilentlyContinue
  }
}

# video-shotcraft (product videos, about 70 MB): the Remotion tool has its own license and some audio files have an unclear source; only when asked
# video-shotcraft (video sản phẩm, khoảng 70 MB): công cụ Remotion có giấy phép riêng và một số file âm thanh chưa rõ nguồn; chỉ khi được yêu cầu
$reply = $env:AI_WORKER_WITH_VIDEO
if ($reply -eq 'y' -or $reply -eq 'Y') {
  $d = "$env:USERPROFILE\.claude\skills\video-shotcraft"
  if (Test-Path $d) {
    Say-Text "$d already exists, left as it is." "Đã có $d, giữ nguyên."
  } else {
    $t = Join-Path $env:TEMP ("v" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $t, $d | Out-Null
    curl.exe -fsSL -m 600 "https://codeload.github.com/Vincentwei1021/video-shotcraft/tar.gz/$videoCommit" -o "$t\v.tgz"
    if ($LASTEXITCODE -eq 0) { tar.exe -xzf "$t\v.tgz" -C "$d" --strip-components=1 }
    if ($LASTEXITCODE -eq 0) {
      Say-Text "Installed video-shotcraft into $d" "Đã cài video-shotcraft vào $d"
    } else {
      Remove-Item -Recurse -Force $d
      $missing += (
        Say-Text -AsString 'video-shotcraft: could not be downloaded, run the installer again when you have internet' 'video-shotcraft: tải không được, chạy lại file cài khi có mạng')
    }
    Remove-Item -Recurse -Force $t -ErrorAction SilentlyContinue
  }
  if (-not (Has ffmpeg)) {
    Say-Text 'Installing ffmpeg ...' 'Cài ffmpeg ...'
    $null = Install-Package 'Gyan.FFmpeg'
    if (-not (Has ffmpeg)) {
      $missing += (
        Say-Text -AsString 'ffmpeg (for video-shotcraft): download it from https://ffmpeg.org/download.html' 'ffmpeg (cho video-shotcraft): tải tại https://ffmpeg.org/download.html')
    }
  }
}
Write-Host ''
if ($missing.Count -eq 0) {
  Say-Text 'All libraries are in place.' 'Đã đủ thư viện.'
} else {
  Say-Text 'Still missing, so the related skills cannot run yet:' 'Còn thiếu, các skill liên quan chưa chạy được:'
  $missing | ForEach-Object { Write-Host "  - $_" }
}
exit 0
