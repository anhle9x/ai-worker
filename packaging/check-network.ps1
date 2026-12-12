# Check whether this computer can reach the company server. It sends no code or numbers; a failure does not break the install.
# Thử xem máy này có tới được máy chủ công ty không. Không gửi mã hay số liệu gì; lỗi cũng không làm hỏng việc cài.
$ErrorActionPreference = 'Stop'
try {
  $langFile = Join-Path $PSScriptRoot 'lang.ps1'
  if (-not (Test-Path $langFile)) { Write-Host 'lang.ps1 is missing next to check-network.ps1. / Thiếu lang.ps1 cạnh check-network.ps1.'; exit 1 } # i18n-allow
  . $langFile
  $f = Join-Path $PSScriptRoot 'ai-worker\web\company.json'
  if (-not (Test-Path $f)) { exit 0 }
  $url = (Get-Content $f -Raw -Encoding UTF8 | ConvertFrom-Json).sharing.webhook
  if (-not $url) { exit 0 }
  # with Tunnel just switched on, the first answers can still come before the tunnel is up: try a few times
  # Tunnel vừa bật thì vài lần đầu có thể chưa qua đường hầm: thử lại vài lần
  $tries = 1
  if ($env:AI_WORKER_TUNNEL_CONFIG) { $tries = 4 }
  for ($i = 1; $i -le $tries; $i++) {
    $code = 0
    try {
      $code = (Invoke-WebRequest -Uri ($url.TrimEnd('/') + '/ingest') -Method Post -TimeoutSec 10 -UseBasicParsing).StatusCode
    } catch {
      if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
    }
    if ($code -eq 401 -or $i -eq $tries) { break }
    Start-Sleep -Seconds 3
  }
  if ($code -eq 401) {
    Say-Text 'Connection test done: this computer can reach the team server.' 'Đã kiểm tra: máy này tới được máy chủ.'
  } elseif ($code -eq 403) {
    Write-Host ''
    # in the installer window (AI_WORKER_STEPS=1) the same line is a note on its last page
    # trong cửa sổ cài (AI_WORKER_STEPS=1) cùng dòng này là một ghi chú ở trang cuối
    if ($env:AI_WORKER_STEPS -eq '1') { Write-Host '@@note ' -NoNewline }
    Say-Text 'NOTE: the server is blocking this network, so this computer''s numbers are NOT reaching the team board yet. Take a screenshot of this line and send it to your admin.' 'LƯU Ý: máy chủ đang chặn mạng này, số liệu máy này CHƯA lên được bảng nhóm. Chụp dòng này gửi người quản trị.'
  } else {
    Write-Host ''
    if ($env:AI_WORKER_STEPS -eq '1') { Write-Host '@@note ' -NoNewline }
    Say-Text "NOTE: could not reach the team server (code $code). If it keeps happening, take a screenshot of this line and send it to your admin." "LƯU Ý: chưa tới được máy chủ (mã $code). Nếu kéo dài, chụp dòng này gửi người quản trị."
  }
} catch { exit 0 }
