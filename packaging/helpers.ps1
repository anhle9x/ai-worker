# Install the helper AI assistants for Claude on Windows (called by INSTALL-Windows.bat, after the plugin is installed):
# Cài nhân viên AI phụ cho Claude trên Windows (INSTALL-Windows.bat gọi, sau khi cài plugin):
#   ChatGPT via Codex CLI (default), Gemma via Ollama (size by computer), Gemini via Antigravity CLI (optional).
#   ChatGPT qua Codex CLI (mặc định), Gemma qua Ollama (cỡ theo máy), Gemini qua Antigravity CLI (tuỳ chọn).
# Only official installers: chatgpt.com/codex, ollama.com, antigravity.google.
# Chỉ dùng bộ cài chính thức: chatgpt.com/codex, ollama.com, antigravity.google.
# When one part fails, report it and go on; do not stop the whole installer.
# Một phần hỏng thì báo rồi đi tiếp, không dừng cả file cài.
$ErrorActionPreference = 'Continue'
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
$dataDir = Join-Path $env:USERPROFILE '.local\share\ai-worker'
# Run by the installer window (AI_WORKER_STEPS=1): nothing waits here; the sign-ins are @@ lines the window shows with its own buttons
# Cửa sổ cài chạy (AI_WORKER_STEPS=1): ở đây không chờ gì; việc đăng nhập là các dòng @@ để cửa sổ hiện kèm nút của nó
$inWindow = $env:AI_WORKER_STEPS -eq '1'
# A line the person must see: a note on the window's last page, or printed as it is
# Dòng người dùng phải thấy: ghi chú ở trang cuối của cửa sổ, hoặc in ra như thường
function Note-Text([string]$En, [string]$Vi) {
  if ($inWindow) { Write-Host ('@@note ' + (Say-Text -AsString $En $Vi)) } else { Say-Text $En $Vi }
}
New-Item -ItemType Directory -Force -Path $dataDir | Out-Null

function Ask-Yes([string]$question) {
  $hint = (
    Say-Text -AsString "(Enter = yes, type n = no)" "(Enter = có, gõ n = không)")
  $reply = (Ask "$question $hint")
  return ($reply.Trim().ToLower() -ne 'n')
}
# A choice made in the installer window (AI_WORKER_<NAME> = y or n) wins; without one, ask
# Lựa chọn đã làm trong cửa sổ cài (AI_WORKER_<TÊN> = y hoặc n) được dùng luôn; không có thì hỏi
function Chosen([string]$var, [scriptblock]$ask) {
  $v = [string][Environment]::GetEnvironmentVariable($var)
  if ($v -eq 'y') { return $true }
  if ($v -eq 'n') { return $false }
  return [bool](& $ask)
}
function Find([string]$name, [string[]]$folders) {
  $c = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c) { return $c.Source }
  foreach ($d in $folders) {
    foreach ($ext in @('.exe', '.cmd')) { $p = Join-Path $d "$name$ext"; if (Test-Path $p) { return $p } }
  }
  return ''
}
# Run the official installer in a separate PowerShell: an exit command in the installer does not close this file
# Chạy bộ cài chính thức trong một PowerShell riêng: lệnh exit trong bộ cài không đóng file này
# Its error lines are kept aside in $script:installerErrors, not shown: OpenAI's installer prints a red "Cannot find path" at a
# last step this file finishes itself (Finish-CodexInstall). The caller shows them with Show-InstallerErrors only when the tool is still missing.
# Các dòng lỗi của nó được giữ riêng trong $script:installerErrors, không hiện: bộ cài OpenAI in dòng đỏ "Cannot find path" ở
# bước cuối mà file này tự làm nốt (Finish-CodexInstall). Nơi gọi chỉ hiện chúng bằng Show-InstallerErrors khi vẫn chưa có công cụ.
$script:installerErrors = @()
function Run-Installer([string]$url) {
  $tmpFile = Join-Path $env:TEMP ("ai-worker-" + [IO.Path]::GetRandomFileName() + '.ps1')
  $errFile = "$tmpFile.err"
  $script:installerErrors = @()
  try {
    Invoke-WebRequest -UseBasicParsing $url -OutFile $tmpFile
    & powershell -NoProfile -ExecutionPolicy Bypass -File $tmpFile 2> $errFile
    if (Test-Path $errFile) { $script:installerErrors = @(Get-Content $errFile | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() }) }
  } catch {
    Say-Text "Error while downloading or running ${url} : $_" "Lỗi khi tải hoặc chạy ${url} : $_"
  }
  Remove-Item $tmpFile, $errFile -ErrorAction SilentlyContinue
}
function Show-InstallerErrors { foreach ($l in $script:installerErrors) { Write-Host $l } }
# The installer just added a folder to the user's PATH: read it again so it shows up in this window right away
# Bộ cài vừa thêm thư mục vào PATH của người dùng: đọc lại để thấy ngay trong cửa sổ này
function Reload-Path {
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

# OpenAI's installer can stop at its last step on Windows PowerShell 5.1: Codex is downloaded and checked in
# %USERPROFILE%\.codex\packages\standalone\releases\<version>\bin, but making the folder on PATH
# (%LOCALAPPDATA%\Programs\OpenAI\Codex\bin, a junction to current\bin) fails with "Cannot find path ...current\bin"
# (seen 2026-12-09, Codex 0.175.0). Then do that last step here: the junction to the newest release, and the folder on the user's PATH.
# Bộ cài của OpenAI có thể dừng ở bước cuối trên Windows PowerShell 5.1: Codex đã tải và kiểm xong trong
# %USERPROFILE%\.codex\packages\standalone\releases\<bản>\bin, nhưng bước tạo thư mục trên PATH
# (%LOCALAPPDATA%\Programs\OpenAI\Codex\bin, một junction tới current\bin) hỏng với lỗi "Cannot find path ...current\bin"
# (gặp ngày 2026-12-09, Codex 0.175.0). Khi đó làm nốt bước cuối ở đây: junction tới bản mới nhất, và thêm thư mục vào PATH của người dùng.
function Finish-CodexInstall {
  $codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
  $release = Get-ChildItem -Path (Join-Path $codexHome 'packages\standalone\releases') -Directory -ErrorAction SilentlyContinue |
    Where-Object { Test-Path (Join-Path $_.FullName 'bin\codex.exe') } | Sort-Object LastWriteTime | Select-Object -Last 1
  if (-not $release) { return '' }
  $bin = Join-Path $release.FullName 'bin'
  $visible = Join-Path $env:LOCALAPPDATA 'Programs\OpenAI\Codex\bin'
  try {
    if (-not (Test-Path (Join-Path $visible 'codex.exe'))) {
      # a junction OpenAI's installer left half made, or an empty folder: replaced; a real folder with files in it is left alone
      # junction bộ cài OpenAI làm dở, hoặc thư mục rỗng: thay; thư mục thật có file thì để nguyên
      $old = Get-Item -LiteralPath $visible -Force -ErrorAction SilentlyContinue
      if ($old -and ($old.Attributes -band [IO.FileAttributes]::ReparsePoint)) { cmd /d /c rmdir "$visible" | Out-Null }
      elseif ($old -and -not (Get-ChildItem -LiteralPath $visible -Force)) { Remove-Item -LiteralPath $visible -Force }
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $visible) | Out-Null
      cmd /d /c mklink /J "$visible" "$bin" | Out-Null
    }
    $userPath = [string][Environment]::GetEnvironmentVariable('Path', 'User')
    if (-not (($userPath -split ';') | Where-Object { $_.TrimEnd('\') -ieq $visible })) {
      [Environment]::SetEnvironmentVariable('Path', $(if ($userPath) { "$visible;$userPath" } else { $visible }), 'User')
    }
    Reload-Path
  } catch { }
  # This setup uses codex.exe in the release folder itself, not through the junction: started from the .msi, Windows may refuse
  # to go through a junction ("untrusted mount point", seen 2026-12-10), while a new PowerShell window goes through it fine.
  # Bộ cài này dùng codex.exe trong chính thư mục bản phát hành, không đi qua junction: mở từ gói .msi, Windows có thể không cho
  # đi qua junction ("untrusted mount point", gặp ngày 2026-12-10), trong khi cửa sổ PowerShell mới đi qua bình thường.
  $exe = Join-Path $bin 'codex.exe'
  if (-not (Test-Path $exe)) { return '' }
  Say-Text 'Codex is ready (finished the steps the OpenAI installer left).' 'Codex đã sẵn sàng (đã làm nốt các bước bộ cài OpenAI để lại).'
  return $exe
}

Write-Host ''
$leadName = @{ codex = 'Codex'; cursor = 'Cursor' }[[string]$env:AI_WORKER_LEAD]
if (-not $leadName) { $leadName = 'Claude Code' }
Say-Text "== Helpers for Lead $leadName ==" "== Trợ lý cho Lead $leadName =="

# ---- ChatGPT (Codex CLI): installed by default ----
# ---- ChatGPT (Codex CLI): mặc định cài ----
$codexDirs = @((Join-Path $env:LOCALAPPDATA 'Programs\OpenAI\Codex\bin'), (Join-Path $env:APPDATA 'npm'))
$codex = Find 'codex' $codexDirs
$wantCodex = $env:AI_WORKER_CODEX -ne 'n'
if (-not $wantCodex) {
  Say-Text 'ChatGPT (Codex): not chosen, skipped.' 'ChatGPT (Codex): không chọn, bỏ qua.'
} elseif (-not $codex) {
  # Codex already downloaded (an earlier run, or OpenAI's installer stopped at its last step): finish it, without running the installer again
  # Codex đã tải về (lần cài trước, hoặc bộ cài OpenAI dừng ở bước cuối): làm nốt, không chạy lại bộ cài
  $codex = Finish-CodexInstall
}
if ($wantCodex -and -not $codex) {
  Say-Text 'Installing Codex CLI (ChatGPT, the official OpenAI installer)...' 'Cài Codex CLI (ChatGPT, bộ cài chính thức của OpenAI)...'
  # CODEX_NON_INTERACTIVE: the installer asks nothing (its questions all default to no), so it does not open Codex's own screen
  # in the middle of this setup; the sign-in below is done with codex login
  # CODEX_NON_INTERACTIVE: bộ cài không hỏi gì (các câu hỏi của nó đều mặc định là không), nên không mở màn hình riêng của Codex
  # giữa lúc cài; đăng nhập làm ở dưới bằng codex login
  $env:CODEX_NON_INTERACTIVE = '1'
  Run-Installer 'https://chatgpt.com/codex/install.ps1'
  Remove-Item Env:CODEX_NON_INTERACTIVE -ErrorAction SilentlyContinue
  Reload-Path
  $codex = Find 'codex' $codexDirs
  if (-not $codex) { $codex = Finish-CodexInstall }
}
if ($wantCodex -and $codex) {
  & $codex login status *> $null
  if ($LASTEXITCODE -eq 0) {
    Say-Text 'ChatGPT (Codex): installed and signed in.' 'ChatGPT (Codex): đã cài, đã đăng nhập.'
  } else {
    Say-Text 'ChatGPT (Codex): needs sign-in with your team''s ChatGPT account (ask your admin if you do not have one).' 'ChatGPT (Codex): cần đăng nhập bằng tài khoản ChatGPT của nhóm (hỏi người quản trị nếu chưa có).'
    $qLogin = (
      Say-Text -AsString 'Open the browser to sign in now?' 'Mở trình duyệt để đăng nhập ngay?')
    if ($inWindow -and (Chosen 'AI_WORKER_CODEX_LOGIN' { $true })) {
      # the window runs "codex login" itself, hidden, and shows that it waits for the browser, with a button to open the page again;
      # it gets the very codex.exe found here (from the release folder, never through the junction)
      # cửa sổ tự chạy "codex login", ẩn, và báo đang chờ trình duyệt, kèm nút mở lại trang; nó nhận đúng codex.exe tìm được ở đây
      # (trong thư mục bản phát hành, không đi qua junction)
      Write-Host "@@codex-login $codex"
    } elseif (Chosen 'AI_WORKER_CODEX_LOGIN' { Ask-Yes $qLogin }) {
      & $codex login
      if ($LASTEXITCODE -ne 0) {
        Say-Text 'Codex sign-in not finished. Later, open PowerShell and type: codex login' 'Đăng nhập Codex chưa xong. Sau này mở PowerShell gõ: codex login'
      }
    } else {
      Say-Text 'Later: open PowerShell and type  codex login' 'Để sau: mở PowerShell gõ  codex login'
    }
  }
} elseif ($wantCodex) {
  Show-InstallerErrors
  Note-Text 'ChatGPT (Codex): could not install, skipped. Take a screenshot and send it to your admin.' 'ChatGPT (Codex): cài chưa được, bỏ qua. Chụp màn hình gửi người quản trị.' # i18n-allow
}

# ---- Gemma (Ollama): gemma4:26b on a computer strong enough, else none here (the plugin asks a Gemma server when one is set) ----
# ---- Gemma (Ollama): gemma4:26b trên máy đủ mạnh, nếu không thì không cài ở đây (plugin hỏi máy chủ Gemma khi có cấu hình) ----
$ramGb = 0; $slow = ''
try { $ramGb = [math]::Floor((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB) } catch { }
$noGpu = (
  Say-Text -AsString 'no dedicated graphics card' 'không có card đồ hoạ rời')
try {
  # Without a dedicated NVIDIA / AMD Radeon card Ollama runs on the CPU: too slow for this model
  # Không có card rời NVIDIA / AMD Radeon thì Ollama chạy bằng CPU: quá chậm cho mô hình này
  $card = (Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name }) -join ' '
  if ($card -notmatch 'NVIDIA|Radeon RX|Radeon Pro') { $slow = $noGpu }
} catch { $slow = $noGpu }
$freeGb = 0
try { $freeGb = [math]::Floor((Get-PSDrive ($env:USERPROFILE.Substring(0, 1))).Free / 1GB) } catch { }
# One size only: a computer that cannot run it gets no smaller one (hooks/workers.ts, GEMMA_MODEL): name, size, free disk and RAM it needs, in GB
# Chỉ một cỡ: máy không chạy nổi thì không nhận bản nhỏ hơn (hooks/workers.ts, GEMMA_MODEL): tên, dung lượng, chỗ trống và RAM cần có, theo GB
$gemma = @('gemma4:26b', 17, 25, 32)
# Why this computer does not run it, empty when it can
# Vì sao máy này không chạy được nó, để trống khi chạy được
$weak = ''
if ($ramGb -lt $gemma[3]) {
  $weak = (
    Say-Text -AsString "it needs at least $($gemma[3]) GB RAM" "cần ít nhất $($gemma[3]) GB RAM")
} elseif ($slow) {
  $weak = (
    Say-Text -AsString 'this computer would run it too slowly' 'máy này chạy nó quá chậm')
} elseif ($freeGb -lt $gemma[2]) {
  $weak = (
    Say-Text -AsString "it needs at least $($gemma[2]) GB free" "cần trống ít nhất $($gemma[2]) GB")
}
$desc = (
  Say-Text -AsString "This computer has $ramGb GB RAM and $freeGb GB free disk space" "Máy có $ramGb GB RAM, ổ còn trống $freeGb GB") + $(if ($slow) { ", $slow" } else { '' })
$api = 'http://127.0.0.1:11434'
function Ollama-Alive { try { Invoke-RestMethod "$api/api/tags" -TimeoutSec 2 | Out-Null; return $true } catch { return $false } }
$qGemma = (
  Say-Text -AsString "Gemma (runs on this computer, data stays here): $desc -> install version $($gemma[0]) (about $($gemma[1]) GB, downloaded in the background). OK?" "Gemma (chạy ngay trên máy, dữ liệu không ra ngoài): $desc -> cài bản $($gemma[0]) (khoảng $($gemma[1]) GB, tải ngầm). Đồng ý?")
# Already downloaded (Ollama running and the model listed): say so and do not ask
# Đã tải sẵn (Ollama đang chạy và có mô hình trong danh sách): báo luôn, không hỏi
$haveGemma = $false
$installed = @()
if (Ollama-Alive) {
  try { $installed = @((Invoke-RestMethod "$api/api/tags" -TimeoutSec 2).models | ForEach-Object { $_.name }) } catch { }
  $haveGemma = $installed -contains $gemma[0]
}
if ($haveGemma) {
  Say-Text "Gemma: $($gemma[0]) is already there." "Gemma: đã có sẵn $($gemma[0])."
} elseif ($weak) {
  Say-Text "Gemma: not installed on this computer ($desc; $($gemma[0]): $weak)." "Gemma: không cài trên máy này ($desc; $($gemma[0]): $weak)."
  Say-Text '  If your team runs Gemma on a server, Claude uses that one and asks you before each send. Otherwise Claude handles sensitive data itself.' '  Nếu nhóm bạn có chạy Gemma trên máy chủ, Claude dùng bản đó và hỏi bạn trước mỗi lần gửi. Nếu không, Claude tự xử lý dữ liệu nhạy cảm.'
} elseif (Chosen 'AI_WORKER_GEMMA' { Ask-Yes $qGemma }) {
  $ollama = Find 'ollama' @((Join-Path $env:LOCALAPPDATA 'Programs\Ollama'))
  if (-not $ollama) {
    Say-Text 'Installing Ollama (the official installer)...' 'Cài Ollama (bộ cài chính thức)...'
    Run-Installer 'https://ollama.com/install.ps1'
    Reload-Path
    $ollama = Find 'ollama' @((Join-Path $env:LOCALAPPDATA 'Programs\Ollama'))
  }
  if ($ollama -and -not (Ollama-Alive)) { Start-Process -WindowStyle Hidden $ollama 'serve' }
  if (-not $ollama) { Show-InstallerErrors }
  for ($i = 0; $i -lt 30 -and -not (Ollama-Alive); $i++) { Start-Sleep -Seconds 2 }
  if (Ollama-Alive) {
    $have = (Invoke-RestMethod "$api/api/tags").models | Where-Object { $_.name -eq $gemma[0] }
    if ($have) {
      Say-Text "Gemma: $($gemma[0]) is already there." "Gemma: đã có sẵn $($gemma[0])."
    } else {
      # Download with a separate curl.exe: closing this window does not stop the download
      # Tải bằng curl.exe chạy riêng: đóng cửa sổ này không dừng việc tải
      $bodyFile = Join-Path $dataDir 'gemma-download.json'
      [IO.File]::WriteAllText($bodyFile, "{`"model`":`"$($gemma[0])`"}", (New-Object Text.UTF8Encoding $false))
      Start-Process -WindowStyle Hidden 'curl.exe' @('-s', "$api/api/pull", '-d', "@$bodyFile", '-o', (Join-Path $dataDir 'gemma-download.log'))
      Say-Text "Gemma: downloading $($gemma[0]) in the background (about $($gemma[1]) GB). When it finishes, reopen Claude and the Gemma desk appears." "Gemma: đang tải ngầm $($gemma[0]) (khoảng $($gemma[1]) GB). Tải xong, mở lại Claude là bàn Gemma hiện."
    }
  } else {
    Note-Text 'Gemma: Ollama could not start, so the model was not downloaded. Take a screenshot and send it to your admin.' 'Gemma: Ollama chưa chạy được, chưa tải mô hình. Chụp màn hình gửi người quản trị.' # i18n-allow
  }
} else {
  Say-Text 'Gemma: skipped.' 'Gemma: bỏ qua.'
}
# A small Gemma from an earlier install is no longer used. Nothing is removed here: the person decides
# Bản Gemma nhỏ từ lần cài trước không còn được dùng. Ở đây không gỡ gì: người dùng tự quyết
foreach ($old in @('gemma4:e4b', 'gemma4:e2b')) {
  if ($installed -contains $old) {
    Say-Text "Gemma: $old from an earlier install is no longer used. To free its disk space, run: ollama rm $old" "Gemma: bản $old từ lần cài trước không còn được dùng. Muốn lấy lại chỗ trên ổ, chạy: ollama rm $old"
  }
}

# ---- Gemini (Antigravity CLI): optional, personal Google account ----
# ---- Gemini (Antigravity CLI): tuỳ chọn, tài khoản Google cá nhân ----
# %LOCALAPPDATA%\agy\bin: where Antigravity's installer put agy on a real computer (seen 2026-12-10)
# %LOCALAPPDATA%\agy\bin: nơi bộ cài Antigravity đặt agy trên một máy thật (gặp ngày 2026-12-10)
$agyDirs = @((Join-Path $env:USERPROFILE '.local\bin'), (Join-Path $env:LOCALAPPDATA 'agy\bin'), (Join-Path $env:LOCALAPPDATA 'Programs\Antigravity\bin'))
# a .ps1 shim would open in Notepad from the window's button: its .cmd sibling runs instead
# bản .ps1 bấm từ nút của cửa sổ sẽ mở bằng Notepad: dùng bản .cmd đi kèm
function Find-Agy {
  $a = Find 'agy' $agyDirs
  if ($a -like '*.ps1') { $c = [IO.Path]::ChangeExtension($a, '.cmd'); if (Test-Path $c) { $a = $c } }
  return $a
}
$agy = Find-Agy
if ($agy) {
  Say-Text 'Gemini: installed (Antigravity CLI).' 'Gemini: đã cài (Antigravity CLI).'
  # Installed before but maybe never signed in: when Gemini was ticked, the window still offers its sign-in button
  # (whether agy is signed in is not checked: where it keeps the sign-in on Windows is not known for sure)
  # Đã cài từ trước nhưng có thể chưa đăng nhập: có tích Gemini thì cửa sổ vẫn đưa nút đăng nhập
  # (không kiểm agy đã đăng nhập chưa: chưa chắc nó giữ phiên đăng nhập ở đâu trên Windows)
  if ($inWindow -and $env:AI_WORKER_GEMINI -eq 'y') { Write-Host "@@gemini-login $agy" }
} else {
  $qGemini = (
    Say-Text -AsString 'Also install Gemini? Free, sign in with your own Google account, used only for web research. (type y = yes, Enter = no)' 'Cài thêm Gemini? Miễn phí, đăng nhập bằng tài khoản Google của bạn, chỉ dùng tra cứu web. (gõ y = có, Enter = không)')
  if (Chosen 'AI_WORKER_GEMINI' { (Ask $qGemini).Trim().ToLower() -eq 'y' }) {
    Run-Installer 'https://antigravity.google/cli/install.ps1'
    Reload-Path
    $agy = Find-Agy
    if ($agy -and $inWindow) {
      # the first sign-in happens in agy's own screen: the window offers a button that opens it
      # lần đăng nhập đầu làm trong màn hình riêng của agy: cửa sổ có nút mở nó
      Say-Text 'Gemini: installed. Sign in with your Google account the first time you open it.' 'Gemini: đã cài. Đăng nhập tài khoản Google lần đầu mở nó.'
      Write-Host "@@gemini-login $agy"
    } elseif ($agy) {
      Say-Text 'Gemini: installed. First time: open PowerShell, type  agy  and sign in with your Google account, then press Ctrl+C to leave.' 'Gemini: đã cài. Lần đầu: mở PowerShell, gõ  agy  rồi đăng nhập tài khoản Google, xong nhấn Ctrl+C để thoát.'
    } else {
      Show-InstallerErrors
      Note-Text 'Gemini: could not install, skipped.' 'Gemini: cài chưa được, bỏ qua.' # i18n-allow
    }
  } else {
    Say-Text 'Gemini: not installed (the Gemini desk will be hidden).' 'Gemini: không cài (bàn Gemini sẽ ẩn).'
  }
}
Say-Text 'The helper AI assistants appear in the office after you reopen Claude.' 'Nhân viên AI phụ hiện lên văn phòng sau khi mở lại Claude.'
exit 0
