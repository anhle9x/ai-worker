# The window of the Windows installer, like "Install AI Worker" on the Mac: the language, the AI Lead and its sign-in, the display name.
# Cửa sổ của bộ cài Windows, giống "Install AI Worker" trên Mac: ngôn ngữ, AI Lead và việc đăng nhập, tên hiển thị.
# ask-name.ps1 dot-sources it and uses its answers in place of the text questions; it needs nothing but Windows (Windows Forms).
# ask-name.ps1 nạp file này và dùng câu trả lời của nó thay cho các câu hỏi bằng chữ; chỉ cần Windows (Windows Forms), không cài thêm gì.
# It calls the functions of ask-name.ps1: Find-Claude, Signed-In-Email, Find-Codex, Codex-Email, Has-Cursor, Full-Name, and reads $Claude, $HasApp.
# Nó gọi các hàm của ask-name.ps1: Find-Claude, Signed-In-Email, Find-Codex, Codex-Email, Has-Cursor, Full-Name, và đọc $Claude, $HasApp.
# After Install the window stays: it runs INSTALL-Windows.bat again, hidden (AI_WORKER_STEPS=1), reads what it prints, and turns
# the @@ lines into its progress page, like the Mac installer app with install-steps.sh: @@steps, @@step, @@manual, @@note,
# @@codex-login, @@gemini-login, @@page, @@chrome, @@done ok|manual|fail; every other line goes to the log. Nothing waits in a console.
# Sau khi bấm Cài đặt, cửa sổ vẫn ở lại: nó chạy lại INSTALL-Windows.bat, ẩn (AI_WORKER_STEPS=1), đọc những gì file đó in ra, và biến
# các dòng @@ thành trang tiến trình, như app cài trên Mac với install-steps.sh: @@steps, @@step, @@manual, @@note, @@codex-login,
# @@gemini-login, @@page, @@chrome, @@done ok|manual|fail; các dòng khác vào nhật ký. Không có gì chờ trong cửa sổ dòng lệnh.

# Whether to open the window. AI_WORKER_WINDOW_AUTO (tests) always opens it and clicks through it by itself.
# Có mở cửa sổ không. AI_WORKER_WINDOW_AUTO (bài kiểm) luôn mở và tự bấm qua các trang.
# Answers from a file, AI_WORKER_NO_WINDOW=1, typed input from a pipe, or no desktop: the text questions, as before.
# Câu trả lời từ file, AI_WORKER_NO_WINDOW=1, đầu vào đưa qua ống, hoặc không có màn hình: hỏi bằng chữ như cũ.
function Window-Wanted {
  if ($env:AI_WORKER_WINDOW_AUTO) { return $true }
  if ($env:AI_WORKER_NO_WINDOW -eq '1' -or $env:AI_WORKER_ANSWERS_FILE) { return $false }
  if (-not [Environment]::UserInteractive) { return $false }
  try { if ([Console]::IsInputRedirected) { return $false } } catch { }
  return $true
}

# English or Vietnamese, by the language chosen now (the switch on the first page changes it)
# Tiếng Anh hoặc tiếng Việt, theo ngôn ngữ đang chọn (công tắc ở trang đầu đổi được)
function T([string]$en, [string]$vi) { if ($env:AI_WORKER_LANG -eq 'vi') { return $vi } return $en }

# Show the window and wait. Returns @{ quit; lang; lead; name; claude; email; help; outcome; code }: quit is true when the window was closed
# Mở cửa sổ và chờ. Trả về @{ quit; lang; lead; name; claude; email; help; outcome; code }: quit là true khi người dùng đóng cửa sổ
# before the last page. Throws when the window cannot open (Server Core, no desktop): the caller falls back to text.
# trước trang cuối. Ném lỗi khi không mở được cửa sổ (Server Core, không có màn hình): nơi gọi quay về hỏi bằng chữ.
# $OnInstall: called with the answers when Install is clicked; it writes them and returns 0, then the window runs the install and
# outcome is ok, manual or fail. Another code closes the window with code set. Without $OnInstall, Install only closes the window.
# $OnInstall: được gọi với các câu trả lời khi bấm Cài đặt; nó ghi chúng lại và trả về 0, rồi cửa sổ chạy phần cài và outcome là ok,
# manual hoặc fail. Mã khác thì đóng cửa sổ, kèm code. Không có $OnInstall thì Cài đặt chỉ đóng cửa sổ.
function Show-InstallWindow([bool]$NeedName, [bool]$Board, [scriptblock]$OnInstall) {
  Add-Type -AssemblyName System.Windows.Forms
  Add-Type -AssemblyName System.Drawing
  # an error inside a click must not end the window: it is written out, the window stays
  # lỗi trong một lần bấm không được đóng cửa sổ: lỗi được in ra, cửa sổ vẫn còn
  $ErrorActionPreference = 'Continue'
  if (-not ('AIWorker.Native' -as [type])) {
    try {
      Add-Type -Namespace AIWorker -Name Native -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
'@
    } catch { }
  }
  $native = 'AIWorker.Native' -as [type]
  # sharp text on a scaled screen (125%, 150%): the window scales itself from 96 dpi
  # chữ nét trên màn hình phóng to (125%, 150%): cửa sổ tự co giãn từ 96 dpi
  if ($native) { try { [void]$native::SetProcessDPIAware() } catch { } }
  [Windows.Forms.Application]::EnableVisualStyles()

  $W = @{
    page = 'welcome'; lead = 'claude'; quit = $true; opened = $false; probe = $null; steps = 0
    email = (Signed-In-Email); codex = [bool](Find-Codex); cursor = [bool](Has-Cursor)
    texts = New-Object Collections.ArrayList
    auto = $null
    # winget installing Claude Desktop in the background, and why it could not ('' = no failure)
    # winget đang cài Claude Desktop ở nền, và vì sao không cài được ('' = chưa hỏng)
    winget = $null; wingetFail = ''; wingetLog = ''; wingetStart = [datetime]::MinValue
    # the helper assistants ticked on the helpers page, and opening My sessions at the end
    # các trợ lý được tích ở trang trợ lý, và mở trang Phiên của tôi lúc cuối
    help = @{ codex = $true; gemma = $true; gemini = $false; open = $true }
    agy = [bool](Find-Agy)
    # the install run from the window: the hidden INSTALL-Windows.bat, the file it prints to and how far it was read,
    # its steps, the log, the line shown under the steps, and how it ended ('' while it runs)
    # phần cài chạy từ cửa sổ: INSTALL-Windows.bat chạy ẩn, file nó in ra và đã đọc tới đâu, các bước, nhật ký,
    # dòng hiện dưới các bước, và kết thúc ra sao ('' khi còn chạy)
    run = $null; runLog = ''; runPos = [long]0; decoder = $null; tail = ''
    stepList = New-Object Collections.ArrayList
    log = New-Object Text.StringBuilder
    status = ''; outcome = ''; code = $null; lastPage = ''; logCopied = $false
    manual = New-Object Collections.ArrayList; copied = @{}; notes = New-Object Collections.ArrayList
    # Google Chrome missing (@@chrome from install-deps.ps1): the Done page shows it with a download button
    # thiếu Google Chrome (@@chrome từ install-deps.ps1): trang Hoàn tất hiện nó kèm nút tải
    chrome = $false
    # the ChatGPT sign-in (codex login, hidden), the page it asks the browser to open, and how it stands: waiting, ok, failed, later
    # đăng nhập ChatGPT (codex login, ẩn), trang nó nhờ trình duyệt mở, và tình trạng: waiting, ok, failed, later
    codexCmd = ''; codexProc = $null; codexLog = ''; codexUrl = ''; codexState = ''
    # the boxes of the install page that were visible last time, to scroll to one when it appears
    # các khung của trang cài đã hiện ở lần vẽ trước, để cuộn tới khung nào vừa hiện ra
    shown = @{}
    geminiCmd = ''; officePage = ''
  }
  if ($env:AI_WORKER_WINDOW_AUTO) { $W.auto = $env:AI_WORKER_WINDOW_AUTO | ConvertFrom-Json }
  function Claude-Here { return [bool]($script:Claude -or $script:HasApp -eq '1') }
  function Pages {
    $p = @('welcome', 'lead')
    if ($NeedName) { $p += 'account' }
    if (-not $env:AI_WORKER_SKIP_HELPERS) { $p += 'helpers' }
    return $p
  }
  function Service { return @{ claude = 'Claude'; codex = 'ChatGPT'; cursor = 'Cursor' }[$W.lead] }
  function Lead-Email {
    if ($W.lead -eq 'claude') { return $W.email }
    if ($W.lead -eq 'codex') { return (Codex-Email) }
    return ''
  }

  $version = ''
  try { $version = [string]([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'ai-worker\.claude-plugin\plugin.json')) | ConvertFrom-Json).version } catch { }
  $white = [Drawing.Color]::White
  $grey = [Drawing.Color]::FromArgb(96, 96, 96)
  # Tests: AI_WORKER_WINDOW_SCALE=1.5 draws the window as a 150% screen would (fonts here, sizes with $form.Scale below)
  # Bài kiểm: AI_WORKER_WINDOW_SCALE=1.5 vẽ cửa sổ như màn hình phóng to 150% (font ở đây, kích thước bằng $form.Scale ở dưới)
  $testScale = 1.0
  if ($env:AI_WORKER_WINDOW_SCALE) { try { $testScale = [float]::Parse($env:AI_WORKER_WINDOW_SCALE, [Globalization.CultureInfo]::InvariantCulture) } catch { } }
  function Font([float]$size, [switch]$Bold) {
    $style = if ($Bold) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }
    return New-Object Drawing.Font('Segoe UI', ($size * $testScale), $style)
  }
  # A label that wraps at $width; $en / $vi set its text now and again when the language changes
  # Nhãn tự xuống dòng ở $width; $en / $vi là chữ của nó, đổi lại khi đổi ngôn ngữ
  function New-Label($parent, [string]$en, [string]$vi, [float]$size = 9.75, [switch]$Bold, [switch]$Muted, [int]$width = 510) {
    $l = New-Object Windows.Forms.Label
    $l.AutoSize = $true
    $l.MaximumSize = New-Object Drawing.Size($width, 0)
    $l.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 10)
    $l.Font = Font $size -Bold:$Bold
    if ($Muted) { $l.ForeColor = $grey }
    if ($en) { [void]$W.texts.Add(@($l, $en, $vi)); $l.Text = T $en $vi }
    $parent.Controls.Add($l)
    return $l
  }
  function New-Button($parent, [string]$en, [string]$vi) {
    $b = New-Object Windows.Forms.Button
    $b.AutoSize = $true
    $b.AutoSizeMode = 'GrowAndShrink'
    $b.Padding = New-Object Windows.Forms.Padding(8, 2, 8, 2)
    $b.Margin = New-Object Windows.Forms.Padding(0, 0, 8, 0)
    [void]$W.texts.Add(@($b, $en, $vi)); $b.Text = T $en $vi
    $parent.Controls.Add($b)
    return $b
  }
  function New-Page {
    $p = New-Object Windows.Forms.FlowLayoutPanel
    $p.FlowDirection = 'TopDown'
    $p.WrapContents = $false
    $p.AutoScroll = $true
    $p.Location = New-Object Drawing.Point(190, 0)
    $p.Size = New-Object Drawing.Size(570, 526)
    $p.Padding = New-Object Windows.Forms.Padding(28, 26, 20, 10)
    $form.Controls.Add($p)
    return $p
  }
  # A small coloured tag such as "installed" or "not signed in": colour green, orange or grey
  # Nhãn màu nhỏ như "đã cài" hay "chưa đăng nhập": màu xanh, cam hoặc xám
  function Set-Tag($tag, [string]$text, [string]$color) {
    $tag.Text = $text
    switch ($color) {
      'green' { $tag.BackColor = [Drawing.Color]::FromArgb(220, 252, 231); $tag.ForeColor = [Drawing.Color]::FromArgb(22, 101, 52) }
      'orange' { $tag.BackColor = [Drawing.Color]::FromArgb(255, 237, 213); $tag.ForeColor = [Drawing.Color]::FromArgb(154, 52, 18) }
      default { $tag.BackColor = [Drawing.Color]::FromArgb(236, 236, 236); $tag.ForeColor = $grey }
    }
  }

  $form = New-Object Windows.Forms.Form
  $form.AutoScaleDimensions = New-Object Drawing.SizeF(96, 96)
  $form.AutoScaleMode = 'Dpi'
  # 60 taller than before: the AI Lead step with the note and its buttons did not fit and scrolled
  # cao hơn trước 60: trang AI Lead có khung ghi chú và các nút không vừa, phải cuộn
  $form.ClientSize = New-Object Drawing.Size(760, 580)
  $form.FormBorderStyle = 'FixedSingle'
  $form.MaximizeBox = $false
  $form.StartPosition = 'CenterScreen'
  $form.BackColor = $white
  $form.Font = Font 9.75
  [void]$W.texts.Add(@($form, 'Install AI Worker', 'Cài AI Worker')) # i18n-allow
  # the AI Worker icon shipped next to this script; the icon of PowerShell would say nothing
  # biểu tượng AI Worker đi kèm cạnh script này; biểu tượng PowerShell không nói lên gì
  $ico = Join-Path $PSScriptRoot 'ai-worker.ico'
  if (Test-Path $ico) { try { $form.Icon = New-Object Drawing.Icon($ico) } catch { } }

  # ---- the sidebar: the steps, the current one in bold ----
  # ---- thanh bên: các bước, bước đang làm in đậm ----
  $side = New-Object Windows.Forms.Panel
  $side.Location = New-Object Drawing.Point(0, 0)
  $side.Size = New-Object Drawing.Size(190, 580)
  $side.BackColor = [Drawing.Color]::FromArgb(24, 32, 48)
  # a large faint G behind the name and the steps, touching the left edge, like the left image of the .msi windows:
  # the outline of the letter is measured, so it sits the same whatever the font draws around it
  # chữ G lớn mờ sau tên và các bước, chạm mép trái, như ảnh bên trái của cửa sổ .msi:
  # đo đúng đường viền của chữ, nên vị trí không đổi theo khoảng trống font vẽ quanh nó
  $side.add_Paint({
    $g = $_.Graphics
    $g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $w = $this.ClientSize.Width; $h = $this.ClientSize.Height
    $path = New-Object Drawing.Drawing2D.GraphicsPath
    $family = New-Object Drawing.FontFamily('Segoe UI')
    $brush = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(18, 255, 255, 255))
    $m = New-Object Drawing.Drawing2D.Matrix
    try {
      $path.AddString('G', $family, [int][Drawing.FontStyle]::Bold, [single]100, (New-Object Drawing.PointF(0, 0)), [Drawing.StringFormat]::GenericTypographic)
      $b = $path.GetBounds()
      $k = ($w * 1.3) / $b.Height
      $m.Translate([single]($w * 0.33), [single]($h * 0.5))
      $m.Scale([single]$k, [single]$k)
      $m.Translate([single](-($b.X + $b.Width / 2)), [single](-($b.Y + $b.Height / 2)))
      $path.Transform($m)
      $g.FillPath($brush, $path)
    } finally { $m.Dispose(); $brush.Dispose(); $family.Dispose(); $path.Dispose() }
  })
  $form.Controls.Add($side)
  $brand = New-Object Windows.Forms.Label
  $brand.Text = 'AI Worker'
  $brand.Font = Font 14 -Bold
  $brand.ForeColor = $white
  $brand.BackColor = [Drawing.Color]::Transparent
  $brand.AutoSize = $true
  $brand.Location = New-Object Drawing.Point(20, 26)
  $side.Controls.Add($brand)
  $steps = [ordered]@{ welcome = @('Introduction', 'Giới thiệu'); lead = @('AI Lead', 'AI Lead'); account = @('Account', 'Tài khoản'); helpers = @('Helpers', 'Trợ lý'); install = @('Installation', 'Cài đặt') } # i18n-allow
  if (-not $NeedName) { $steps.Remove('account') }
  if ($env:AI_WORKER_SKIP_HELPERS) { $steps.Remove('helpers') }
  $stepLabels = @{}
  $y = 84
  foreach ($k in $steps.Keys) {
    $l = New-Object Windows.Forms.Label
    $l.AutoSize = $true
    $l.Location = New-Object Drawing.Point(22, $y)
    # transparent, so the G shows behind the steps
    # trong suốt, để chữ G hiện sau các bước
    $l.BackColor = [Drawing.Color]::Transparent
    [void]$W.texts.Add(@($l, $steps[$k][0], $steps[$k][1]))
    $side.Controls.Add($l)
    $stepLabels[$k] = $l
    $y += 32
  }

  # ---- page 1: introduction and language ----
  # ---- trang 1: giới thiệu và ngôn ngữ ----
  $pWelcome = New-Page
  $top = New-Object Windows.Forms.Panel
  $top.Size = New-Object Drawing.Size(510, 40)
  $top.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 8)
  $pWelcome.Controls.Add($top)
  $title = New-Label $top 'Install AI Worker' 'Cài AI Worker' 15 -Bold -width 250 # i18n-allow
  $title.Location = New-Object Drawing.Point(0, 0)
  # English / Vietnamese as two buttons side by side, like the switch on the Mac
  # English / Tiếng Việt là hai nút cạnh nhau, giống công tắc trên Mac
  $rbEn = New-Object Windows.Forms.RadioButton
  $rbVi = New-Object Windows.Forms.RadioButton
  # each button as wide as its text needs (never under 100), laid out from the right edge, so the Vietnamese label is never cut at a
  # larger text size or scale; a fixed 100 cut it on a staff computer
  # mỗi nút rộng đúng như chữ của nó cần (không dưới 100), xếp từ mép phải, để "Tiếng Việt" không bao giờ bị cắt khi chữ hay tỉ lệ màn
  # hình lớn hơn; bề rộng cố định 100 đã cắt nó trên một máy nhân viên
  $langRow = New-Object Windows.Forms.FlowLayoutPanel
  $langRow.FlowDirection = 'RightToLeft'
  $langRow.WrapContents = $false
  $langRow.Location = New-Object Drawing.Point(250, 0)
  $langRow.Size = New-Object Drawing.Size(260, 40)
  $top.Controls.Add($langRow)
  foreach ($rb in @($rbVi, $rbEn)) {
    $rb.Appearance = 'Button'
    $rb.TextAlign = 'MiddleCenter'
    $rb.AutoSize = $true
    $rb.MinimumSize = New-Object Drawing.Size(100, 28)
    $rb.Padding = New-Object Windows.Forms.Padding(6, 0, 6, 0)
    $rb.Margin = New-Object Windows.Forms.Padding(2, 4, 0, 0)
    $langRow.Controls.Add($rb)
  }
  $rbEn.Text = 'English'
  $rbVi.Text = 'Tiếng Việt' # i18n-allow
  if ($env:AI_WORKER_LANG -eq 'vi') { $rbVi.Checked = $true } else { $rbEn.Checked = $true }
  [void](New-Label $pWelcome 'AI Worker helps the whole team use AI with less mess: see who is doing what and what it costs, hand side jobs to other AI assistants, and keep AI from leaking passwords or secret keys.' 'AI Worker giúp cả nhóm dùng AI gọn gàng hơn: biết ai đang làm gì và tốn bao nhiêu, giao bớt việc phụ cho các trợ lý AI khác, và chặn AI làm lộ mật khẩu hay khoá bí mật.') # i18n-allow
  [void](New-Label $pWelcome 'It takes about 5 minutes. You only confirm a few things; the installer does the rest.' 'Mất khoảng 5 phút. Bạn chỉ cần xác nhận vài thứ, phần còn lại bộ cài tự làm.') # i18n-allow
  if ($Board) {
    [void](New-Label $pWelcome 'Only numbers (sessions, tokens, cost) go to the team board. No chat content, no file names.' 'Chỉ gửi số liệu (số phiên, token, chi phí) lên bảng nhóm. Không gửi nội dung trò chuyện, không gửi tên file.' -Muted) # i18n-allow
  }
  if ($version) { [void](New-Label $pWelcome "Version $version" "Phiên bản $version" 8.25 -Muted) } # i18n-allow

  # ---- page 2: choosing the AI Lead ----
  # ---- trang 2: chọn AI Lead ----
  $pLead = New-Page
  [void](New-Label $pLead 'Choose the AI Lead' 'Chọn AI Lead' 15 -Bold) # i18n-allow
  [void](New-Label $pLead 'The AI Lead is where you chat and give work. It hands side jobs to the helper assistants. The installer has already looked for these tools on this computer.' 'AI Lead là nơi bạn trò chuyện và giao việc. Gặp việc phụ, nó tự chia cho các AI trợ lý. Bộ cài đã dò sẵn các công cụ trên máy.' -Muted) # i18n-allow
  $choices = [ordered]@{}
  $leadRows = @(
    @('claude', 'Claude Code', 'An AI coding assistant, uses your Claude account.', 'Trợ lý lập trình AI, dùng tài khoản Claude.'), # i18n-allow
    @('codex', 'Codex', 'Uses your ChatGPT account.', 'Dùng tài khoản ChatGPT.'), # i18n-allow
    @('cursor', 'Cursor', 'A code editor with AI, uses your Cursor account.', 'Trình soạn code có AI, dùng tài khoản Cursor.') # i18n-allow
  )
  foreach ($row in $leadRows) {
    $box = New-Object Windows.Forms.Panel
    $box.Size = New-Object Drawing.Size(510, 60)
    # grows with its text: a line that wraps to a second line was cut off at the fixed 60
    # cao theo chữ: dòng mô tả xuống dòng thứ hai từng bị cắt ở chiều cao cố định 60
    $box.MinimumSize = New-Object Drawing.Size(510, 60)
    $box.AutoSize = $true
    $box.Padding = New-Object Windows.Forms.Padding(0, 0, 0, 8)
    $box.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 6)
    $box.Cursor = 'Hand'
    $rb = New-Object Windows.Forms.RadioButton
    $rb.Text = $row[1]
    $rb.Font = Font 9.75 -Bold
    $rb.AutoSize = $true
    $rb.Location = New-Object Drawing.Point(10, 8)
    $rb.Tag = $row[0]
    $box.Controls.Add($rb)
    $tags = New-Object Windows.Forms.FlowLayoutPanel
    $tags.AutoSize = $true
    # GrowAndShrink: with the default GrowOnly the panel kept its first 200x100 and covered the middle of the line under it
    # GrowAndShrink: với GrowOnly mặc định, khung giữ cỡ 200x100 ban đầu và che mất giữa dòng mô tả bên dưới
    $tags.AutoSizeMode = 'GrowAndShrink'
    $tags.WrapContents = $false
    $tags.Location = New-Object Drawing.Point(($rb.Left + $rb.PreferredSize.Width + 8), 9)
    $box.Controls.Add($tags)
    $tagList = @()
    foreach ($i in 1..2) {
      $t = New-Object Windows.Forms.Label
      $t.AutoSize = $true
      $t.Font = Font 8.25
      $t.Padding = New-Object Windows.Forms.Padding(4, 1, 4, 1)
      $t.Margin = New-Object Windows.Forms.Padding(0, 0, 6, 0)
      $tags.Controls.Add($t)
      $tagList += $t
    }
    $detail = New-Object Windows.Forms.Label
    $detail.AutoSize = $true
    $detail.MaximumSize = New-Object Drawing.Size(470, 0)
    $detail.ForeColor = $grey
    $detail.Location = New-Object Drawing.Point(28, 33)
    [void]$W.texts.Add(@($detail, $row[2], $row[3]))
    $box.Controls.Add($detail)
    $pick = { $this.Parent.Controls[0].Checked = $true }
    $box.add_Click({ $this.Controls[0].Checked = $true })
    $detail.add_Click($pick)
    $rb.add_CheckedChanged({ if ($this.Checked) { $W.lead = $this.Tag; Update-View } })
    $pLead.Controls.Add($box)
    $choices[$row[0]] = @{ box = $box; rb = $rb; tags = $tagList }
  }
  # What the chosen Lead still needs, with the buttons that do it
  # Lead đã chọn còn thiếu gì, kèm các nút để làm
  $note = New-Object Windows.Forms.FlowLayoutPanel
  $note.FlowDirection = 'TopDown'
  $note.WrapContents = $false
  $note.AutoSize = $true
  $note.BackColor = [Drawing.Color]::FromArgb(255, 247, 237)
  $note.Padding = New-Object Windows.Forms.Padding(10, 8, 10, 8)
  $note.Margin = New-Object Windows.Forms.Padding(0, 4, 0, 0)
  $pLead.Controls.Add($note)
  $noteText = New-Label $note '' '' -width 480
  $noteText.BackColor = $note.BackColor
  $noteRow = New-Object Windows.Forms.FlowLayoutPanel
  $noteRow.AutoSize = $true
  $noteRow.WrapContents = $false
  $noteRow.Margin = New-Object Windows.Forms.Padding(0)
  $note.Controls.Add($noteRow)
  $bSignIn = New-Button $noteRow '' ''
  $W.texts.RemoveAt($W.texts.Count - 1)
  # Claude missing: install it with winget from here, or open the download page when winget cannot
  # Máy chưa có Claude: cài bằng winget ngay đây, hoặc mở trang tải khi winget không cài được
  $bInstallClaude = New-Button $noteRow 'Install Claude' 'Cài Claude' # i18n-allow
  $bClaudePage = New-Button $noteRow 'Claude download page' 'Trang tải Claude' # i18n-allow
  $busyLabel = New-Label $noteRow 'Downloading and installing Claude…' 'Đang tải và cài Claude…' -Muted # i18n-allow
  $busyLabel.Margin = New-Object Windows.Forms.Padding(4, 6, 0, 0)
  # progress while winget runs: a real percent while it downloads, a moving bar while it installs
  # tiến trình khi winget chạy: % thật lúc tải, thanh chạy qua lại lúc cài
  $busyBar = New-Object Windows.Forms.ProgressBar
  $busyBar.Size = New-Object Drawing.Size(200, 18)
  $busyBar.Margin = New-Object Windows.Forms.Padding(0, 6, 6, 0)
  $busyBar.Style = 'Marquee'
  $busyBar.MarqueeAnimationSpeed = 30
  $noteRow.Controls.Add($busyBar)
  $noteRow.Controls.SetChildIndex($busyBar, $noteRow.Controls.GetChildIndex($busyLabel))
  $bLater = New-Button $noteRow 'Later' 'Để sau' # i18n-allow
  $bCursorPage = New-Button $noteRow 'Cursor download page' 'Trang tải Cursor' # i18n-allow
  $bLook = New-Button $noteRow 'Look again' 'Xem lại' # i18n-allow
  $waitLabel = New-Label $noteRow 'Waiting for you to sign in…' 'Đang chờ bạn đăng nhập…' -Muted # i18n-allow
  $waitLabel.Margin = New-Object Windows.Forms.Padding(4, 6, 0, 0)
  $waitLabel.BackColor = $note.BackColor
  $busyLabel.BackColor = $note.BackColor
  foreach ($b in @($bSignIn, $bLater, $bCursorPage, $bLook, $bInstallClaude, $bClaudePage)) { $b.BackColor = [Drawing.SystemColors]::Control }

  # ---- page 3: the account and the display name (company package, no name saved yet) ----
  # ---- trang 3: tài khoản và tên hiển thị (gói công ty, chưa lưu tên) ----
  $pAccount = New-Page
  [void](New-Label $pAccount 'Account' 'Tài khoản' 15 -Bold) # i18n-allow
  $accIntro = New-Label $pAccount '' '' -Muted
  $accBox = New-Object Windows.Forms.Panel
  $accBox.Size = New-Object Drawing.Size(400, 58)
  # taller when a long account wraps to a second line or the text is drawn larger, never shorter
  # cao thêm khi tài khoản dài xuống dòng hay chữ được vẽ to hơn, không bao giờ thấp hơn
  $accBox.MinimumSize = $accBox.Size
  $accBox.AutoSize = $true
  $accBox.AutoSizeMode = 'GrowOnly'
  $accBox.Padding = New-Object Windows.Forms.Padding(0, 0, 0, 8)
  $accBox.BackColor = [Drawing.Color]::FromArgb(243, 244, 246)
  $accBox.Margin = New-Object Windows.Forms.Padding(0, 2, 0, 16)
  $pAccount.Controls.Add($accBox)
  $accMark = New-Object Windows.Forms.Label
  $accMark.Font = New-Object Drawing.Font('Segoe UI Symbol', 13)
  $accMark.AutoSize = $true
  $accMark.Location = New-Object Drawing.Point(10, 14)
  $accBox.Controls.Add($accMark)
  $accCaption = New-Object Windows.Forms.Label
  $accCaption.AutoSize = $true
  $accCaption.ForeColor = $grey
  $accCaption.Font = Font 8.25
  $accCaption.Location = New-Object Drawing.Point(40, 8)
  $accBox.Controls.Add($accCaption)
  $accValue = New-Object Windows.Forms.Label
  $accValue.AutoSize = $true
  $accValue.MaximumSize = New-Object Drawing.Size(350, 0)
  $accValue.Location = New-Object Drawing.Point(40, 28)
  $accBox.Controls.Add($accValue)
  $nameCaption = New-Label $pAccount 'Display name' 'Tên hiển thị' -Muted # i18n-allow
  $nameCaption.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 4)
  $nameBox = New-Object Windows.Forms.TextBox
  $nameBox.Width = 400
  $nameBox.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 6)
  $nameBox.Text = Full-Name
  if (-not $nameBox.Text) { $nameBox.Text = [string]$env:USERNAME }
  $pAccount.Controls.Add($nameBox)
  $nameWarn = New-Label $pAccount 'Check this name: write your full name, as your team knows you.' 'Xem lại tên này: ghi họ tên đầy đủ, như cả nhóm vẫn gọi bạn.' 8.25 # i18n-allow
  $nameWarn.ForeColor = [Drawing.Color]::FromArgb(194, 65, 12)
  $nameBox.add_TextChanged({ Update-View })

  # ---- page 4: the helper assistants, ticked here so nothing is asked in the console later ----
  # ---- trang 4: các trợ lý, tích ở đây để sau đó không phải hỏi gì trong cửa sổ dòng lệnh ----
  $pHelpers = New-Page
  $helpTitle = New-Label $pHelpers '' '' 15 -Bold
  $helpIntro = New-Label $pHelpers '' '' -Muted
  $helpRows = [ordered]@{}
  # Whether this computer can run Gemma, by the same rule as helpers.ps1: 32 GB RAM, a dedicated NVIDIA / AMD Radeon card,
  # 25 GB free on the user's drive. A computer that cannot gets Gemma unticked and greyed out, as on a Mac and Ubuntu.
  # Máy này có chạy được Gemma không, theo đúng luật của helpers.ps1: 32 GB RAM, card rời NVIDIA / AMD Radeon,
  # 25 GB trống trên ổ của người dùng. Máy không chạy nổi thì Gemma bị bỏ tích và làm mờ, như trên Mac và Ubuntu.
  $gemmaWeak = $false
  try {
    $ram = [math]::Floor((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
    $card = (Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name }) -join ' '
    $free = [math]::Floor((Get-PSDrive ($env:USERPROFILE.Substring(0, 1))).Free / 1GB)
    $gemmaWeak = ($ram -lt 32) -or ($card -notmatch 'NVIDIA|Radeon RX|Radeon Pro') -or ($free -lt 25)
  } catch { }
  $gemmaRow = if ($gemmaWeak) {
    @('gemma', 'Gemma (runs on this computer) - not for this computer', 'Gemma (chạy ngay trên máy) - máy không đủ mạnh', 'Needs at least 32 GB RAM, a dedicated NVIDIA or AMD Radeon graphics card and 25 GB free disk space; this computer falls short.', 'Cần ít nhất 32 GB RAM, card đồ hoạ rời NVIDIA hoặc AMD Radeon và 25 GB ổ trống; máy này chưa đủ.') # i18n-allow
  } else {
    @('gemma', 'Gemma (runs on this computer)', 'Gemma (chạy ngay trên máy)', 'Handles sensitive data, which never leaves this computer. About 17 GB, downloaded in the background; installed only on a computer with at least 32 GB RAM and a graphics card.', 'Lo dữ liệu nhạy cảm, không ra khỏi máy. Khoảng 17 GB, tải ngầm; chỉ cài trên máy có từ 32 GB RAM và card đồ hoạ rời.') # i18n-allow
  }
  $helpList = @(
    @('codex', 'ChatGPT (Codex)', 'ChatGPT (Codex)', 'Reviews code and finds bugs. The browser opens to sign in to ChatGPT during the install.', 'Review code, tìm lỗi. Trình duyệt mở trang đăng nhập ChatGPT trong lúc cài.'), # i18n-allow
    $gemmaRow,
    @('gemini', 'Gemini (Antigravity)', 'Gemini (Antigravity)', 'Web research, with your own Google account.', 'Tra cứu web, dùng tài khoản Google cá nhân.') # i18n-allow
  )
  foreach ($row in $helpList) {
    $cb = New-Object Windows.Forms.CheckBox
    $cb.AutoSize = $true
    $cb.Font = Font 9.75 -Bold
    $cb.Margin = New-Object Windows.Forms.Padding(0, 6, 0, 0)
    $cb.Tag = $row[0]
    $cb.Checked = $W.help[$row[0]]
    [void]$W.texts.Add(@($cb, $row[1], $row[2]))
    $pHelpers.Controls.Add($cb)
    $d = New-Label $pHelpers $row[3] $row[4] -Muted -width 480
    $d.Margin = New-Object Windows.Forms.Padding(20, 0, 0, 6)
    $cb.add_CheckedChanged({ $W.help[[string]$this.Tag] = $this.Checked })
    $helpRows[$row[0]] = @{ cb = $cb; detail = $d }
  }
  if ($gemmaWeak) { $W.help.gemma = $false; $helpRows.gemma.cb.Checked = $false; $helpRows.gemma.cb.Enabled = $false }
  $helpLater = New-Label $pHelpers '' '' 8.25 -Muted
  $openBox = New-Object Windows.Forms.CheckBox
  $openBox.AutoSize = $true
  $openBox.Margin = New-Object Windows.Forms.Padding(0, 12, 0, 0)
  $openBox.Checked = $W.help.open
  [void]$W.texts.Add(@($openBox, 'Open My sessions when the install is done', 'Mở trang Phiên của tôi khi cài xong')) # i18n-allow
  $openBox.add_CheckedChanged({ $W.help.open = $this.Checked })
  $pHelpers.Controls.Add($openBox)

  # ---- page 5: the install itself: the steps, the line being done, the log, and what the person still has to do ----
  # ---- trang 5: chính phần cài: các bước, dòng đang làm, nhật ký, và những gì người dùng còn phải làm ----
  $pInstall = New-Page
  $instTitle = New-Label $pInstall '' '' 15 -Bold
  $instIntro = New-Label $pInstall '' '' -Muted
  $stepsBox = New-Object Windows.Forms.FlowLayoutPanel
  $stepsBox.FlowDirection = 'TopDown'
  $stepsBox.WrapContents = $false
  $stepsBox.AutoSize = $true
  $stepsBox.AutoSizeMode = 'GrowAndShrink'
  $stepsBox.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 8)
  $pInstall.Controls.Add($stepsBox)
  $runBar = New-Object Windows.Forms.ProgressBar
  $runBar.Size = New-Object Drawing.Size(510, 10)
  $runBar.Style = 'Marquee'
  $runBar.MarqueeAnimationSpeed = 30
  $runBar.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 4)
  $pInstall.Controls.Add($runBar)
  # the last line the install printed, cut to one line
  # dòng cuối cùng phần cài in ra, cắt gọn một dòng
  $statusLine = New-Object Windows.Forms.Label
  $statusLine.AutoSize = $false
  $statusLine.AutoEllipsis = $true
  $statusLine.Size = New-Object Drawing.Size(510, 20)
  $statusLine.ForeColor = $grey
  $statusLine.Font = Font 8.25
  $statusLine.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 10)
  $pInstall.Controls.Add($statusLine)
  # A coloured box for something the person has to do or know, and a row of buttons inside it
  # Khung màu cho việc người dùng cần làm hay cần biết, và một hàng nút bên trong
  function New-Box([Drawing.Color]$color) {
    $b = New-Object Windows.Forms.FlowLayoutPanel
    $b.FlowDirection = 'TopDown'
    $b.WrapContents = $false
    $b.AutoSize = $true
    $b.AutoSizeMode = 'GrowAndShrink'
    $b.BackColor = $color
    $b.Padding = New-Object Windows.Forms.Padding(10, 8, 10, 8)
    $b.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 10)
    $pInstall.Controls.Add($b)
    return $b
  }
  function New-Row($parent) {
    $r = New-Object Windows.Forms.FlowLayoutPanel
    $r.AutoSize = $true
    $r.AutoSizeMode = 'GrowAndShrink'
    $r.WrapContents = $false
    $r.Margin = New-Object Windows.Forms.Padding(0)
    $parent.Controls.Add($r)
    return $r
  }
  $orange = [Drawing.Color]::FromArgb(255, 247, 237)
  $codexBox = New-Box $orange
  $codexText = New-Label $codexBox '' '' -width 480
  $codexRow = New-Row $codexBox
  $bCodexOpen = New-Button $codexRow '' ''
  $W.texts.RemoveAt($W.texts.Count - 1)
  $bCodexLater = New-Button $codexRow 'Later' 'Để sau' # i18n-allow
  $geminiBox = New-Box $orange
  $geminiText = New-Label $geminiBox 'Gemini is installed. If you have not signed in yet, sign in with your Google account: click the button, sign in in the window that opens, then close that window. To do it later, just click Close.' 'Gemini đã cài. Nếu chưa đăng nhập tài khoản Google: bấm nút, đăng nhập trong cửa sổ mở ra, xong thì đóng cửa sổ đó. Để sau thì cứ bấm Đóng.' -width 480 # i18n-allow
  $geminiRow = New-Row $geminiBox
  $bGemini = New-Button $geminiRow 'Sign in to Gemini' 'Đăng nhập Gemini' # i18n-allow
  $manualBox = New-Box ([Drawing.Color]::FromArgb(232, 240, 254))
  $manualText = New-Label $manualBox 'The Claude app is on this computer but not the claude command, so AI Worker goes in from the app. Open the Claude app > Code tab, paste each command below into the chat box (Ctrl+V), press Enter and wait until it says it is done. Then type /reload-plugins, then /me.' 'Máy có app Claude nhưng chưa có lệnh claude, nên cài AI Worker từ trong app. Mở app Claude > tab Code, dán lần lượt từng lệnh dưới đây vào khung chat (Ctrl+V), Enter, chờ báo xong. Sau đó gõ /reload-plugins, rồi /me.' -width 480 # i18n-allow
  $manualRows = New-Object Windows.Forms.FlowLayoutPanel
  $manualRows.FlowDirection = 'TopDown'
  $manualRows.WrapContents = $false
  $manualRows.AutoSize = $true
  $manualRows.AutoSizeMode = 'GrowAndShrink'
  $manualRows.Margin = New-Object Windows.Forms.Padding(0)
  $manualBox.Controls.Add($manualRows)
  $notesBox = New-Box ([Drawing.Color]::FromArgb(243, 244, 246))
  $notesText = New-Label $notesBox '' '' -width 480
  $chromeBox = New-Box $orange
  $chromeText = New-Label $chromeBox 'Google Chrome is not on this computer: the web testing skill needs it.' 'Máy chưa có Google Chrome: skill kiểm thử web cần nó.' -width 480 # i18n-allow
  $chromeRow = New-Row $chromeBox
  $bChrome = New-Button $chromeRow 'Download Chrome' 'Tải Chrome' # i18n-allow
  $failBox = New-Box ([Drawing.Color]::FromArgb(254, 226, 226))
  $failText = New-Label $failBox 'A step went wrong (marked with a cross). Click Copy the log and send it to your admin; the log is below.' 'Một bước bị lỗi (đánh dấu chữ X). Bấm Chép nhật ký rồi gửi cho người quản trị; nhật ký ở bên dưới.' -width 480 # i18n-allow
  $failRow = New-Row $failBox
  $bCopyLog = New-Button $failRow '' ''
  $W.texts.RemoveAt($W.texts.Count - 1)
  foreach ($b in @($bCodexOpen, $bCodexLater, $bGemini, $bChrome, $bCopyLog)) { $b.BackColor = [Drawing.SystemColors]::Control }
  foreach ($l in @($codexText, $geminiText, $manualText, $notesText, $chromeText, $failText)) { $l.BackColor = $l.Parent.BackColor }
  $logRow = New-Row $pInstall
  $bLog = New-Button $logRow '' ''
  $W.texts.RemoveAt($W.texts.Count - 1)
  $logBox = New-Object Windows.Forms.TextBox
  $logBox.Multiline = $true
  $logBox.ReadOnly = $true
  $logBox.ScrollBars = 'Vertical'
  $logBox.WordWrap = $true
  $logBox.BackColor = $white
  $logBox.Font = New-Object Drawing.Font('Consolas', 8.25)
  $logBox.Size = New-Object Drawing.Size(510, 170)
  $logBox.Margin = New-Object Windows.Forms.Padding(0, 6, 0, 0)
  $logBox.Visible = $false
  $pInstall.Controls.Add($logBox)

  # ---- the bottom bar ----
  # ---- thanh dưới ----
  $line = New-Object Windows.Forms.Label
  $line.Location = New-Object Drawing.Point(190, 526)
  $line.Size = New-Object Drawing.Size(570, 1)
  $line.BackColor = [Drawing.Color]::FromArgb(225, 225, 225)
  $form.Controls.Add($line)
  # Back and Next laid out from the right edge, each as wide as its text needs (never under 110): a fixed width cuts a long label
  # when the computer draws text larger
  # Quay lại và Tiếp xếp từ mép phải, mỗi nút rộng đúng như chữ cần (không dưới 110): bề rộng cố định cắt chữ dài khi máy vẽ chữ to hơn
  $bottomRow = New-Object Windows.Forms.FlowLayoutPanel
  $bottomRow.FlowDirection = 'RightToLeft'
  $bottomRow.WrapContents = $false
  $bottomRow.Location = New-Object Drawing.Point(200, 534)
  $bottomRow.Size = New-Object Drawing.Size(546, 40)
  $form.Controls.Add($bottomRow)
  $btnNext = New-Object Windows.Forms.Button
  $btnBack = New-Object Windows.Forms.Button
  foreach ($b in @($btnNext, $btnBack)) {
    $b.AutoSize = $true
    $b.MinimumSize = New-Object Drawing.Size(110, 30)
    $b.Padding = New-Object Windows.Forms.Padding(8, 0, 8, 0)
    $b.Margin = New-Object Windows.Forms.Padding(8, 4, 0, 0)
    $bottomRow.Controls.Add($b)
  }
  [void]$W.texts.Add(@($btnBack, 'Go Back', 'Quay lại')) # i18n-allow
  $form.AcceptButton = $btnNext
  $pages = @{ welcome = $pWelcome; lead = $pLead; account = $pAccount; helpers = $pHelpers; install = $pInstall }

  # Draw everything that depends on the state: the step, the tags, the note, the account, the buttons
  # Vẽ lại mọi thứ phụ thuộc trạng thái: bước, nhãn, ghi chú, tài khoản, các nút
  function Update-View {
    foreach ($t in $W.texts) { $t[0].Text = T $t[1] $t[2] }
    foreach ($k in $stepLabels.Keys) {
      $l = $stepLabels[$k]
      $l.Font = Font 9.75 -Bold:($k -eq $W.page)
      $l.ForeColor = if ($k -eq $W.page) { $white } else { [Drawing.Color]::FromArgb(150, 160, 178) }
    }
    foreach ($k in $pages.Keys) { $pages[$k].Visible = ($k -eq $W.page) }

    # the page that picks the AI Lead
    # trang chọn AI Lead
    foreach ($k in $choices.Keys) {
      $c = $choices[$k]
      # each choice sits in its own box, so Windows does not untick the others: done here
      # mỗi lựa chọn nằm trong khung riêng nên Windows không tự bỏ chọn các ô khác: làm ở đây
      if ($c.rb.Checked -ne ($k -eq $W.lead)) { $c.rb.Checked = ($k -eq $W.lead) }
      $c.box.BackColor = if ($k -eq $W.lead) { [Drawing.Color]::FromArgb(232, 240, 254) } else { [Drawing.Color]::FromArgb(247, 247, 247) }
    }
    Set-Tag $choices.claude.tags[0] (T 'Recommended' 'Khuyến nghị') 'green' # i18n-allow
    if ($W.email) { Set-Tag $choices.claude.tags[1] (T 'signed in' 'đã đăng nhập') 'green' } # i18n-allow
    elseif (Claude-Here) { Set-Tag $choices.claude.tags[1] (T 'not signed in' 'chưa đăng nhập') 'orange' } # i18n-allow
    else { Set-Tag $choices.claude.tags[1] (T 'not installed' 'chưa cài') 'grey' } # i18n-allow
    foreach ($k in @('codex', 'cursor')) {
      $here = $W[$k]
      if ($here) { Set-Tag $choices[$k].tags[0] (T 'installed' 'đã cài') 'green' } else { Set-Tag $choices[$k].tags[0] (T 'not installed' 'chưa cài') 'grey' } # i18n-allow
      $choices[$k].tags[1].Visible = $false
    }
    $show = @{ note = $true; signIn = $false; later = $false; cursorPage = $false; look = $false; wait = $false; install = $false; claudePage = $false; busy = $false }
    if ($W.lead -eq 'claude' -and -not (Claude-Here)) {
      if ($W.winget) {
        $noteText.Text = T 'Claude is not on this computer. The installer is installing Anthropic''s official app with winget; this can take a few minutes.' 'Máy chưa có Claude. Bộ cài đang cài app chính thức của Anthropic bằng winget, có thể mất vài phút.' # i18n-allow
        $show.busy = $true
      } elseif ($W.wingetFail) {
        $noteText.Text = T "Claude could not be installed from here ($($W.wingetFail)). Download it from claude.com/download and install it, then come back: the installer notices it." "Không cài được Claude từ đây ($($W.wingetFail)). Tải tại claude.com/download, cài xong quay lại đây: bộ cài tự nhận." # i18n-allow
        $show.claudePage = $true
      } else {
        $noteText.Text = T 'Claude is not on this computer.' 'Máy chưa có Claude.' # i18n-allow
        $show.install = $true; $show.claudePage = $true
      }
    } elseif ($W.lead -eq 'claude' -and -not $W.email) {
      if ($HasApp -eq '1') {
        $noteText.Text = T 'Claude is on this computer but not signed in. Open the Claude app and sign in, then click the Code tab once (so the app downloads Claude Code). The installer notices by itself.' 'Claude đã có trên máy nhưng chưa đăng nhập. Mở app Claude để đăng nhập, rồi bấm sang tab Code một lần (để app tải phần Claude Code về máy). Bộ cài tự nhận khi xong.' # i18n-allow
        $bSignIn.Text = T 'Open the Claude app' 'Mở app Claude' # i18n-allow
      } else {
        $noteText.Text = T 'Claude Code is on this computer but not signed in. Sign in in the browser; the installer notices by itself.' 'Claude Code đã có trên máy nhưng chưa đăng nhập. Đăng nhập trong trình duyệt, bộ cài tự nhận khi xong.' # i18n-allow
        $bSignIn.Text = T 'Sign in to Claude' 'Đăng nhập Claude' # i18n-allow
      }
      $show.signIn = $true; $show.later = $true; $show.wait = $W.opened
    } elseif ($W.lead -eq 'codex' -and -not $W.codex) {
      $noteText.Text = T 'Codex is not on this computer. The installer uses OpenAI''s official installer.' 'Máy chưa có Codex. Bộ cài dùng bộ cài chính thức của OpenAI.' # i18n-allow
    } elseif ($W.lead -eq 'cursor' -and -not $W.cursor) {
      $noteText.Text = T 'Cursor is not on this computer. Download it from cursor.com and install it, then come back: the installer notices it.' 'Máy chưa có Cursor. Tải từ cursor.com, cài xong quay lại đây: bộ cài sẽ tự nhận.' # i18n-allow
      $show.cursorPage = $true; $show.look = $true
    } else { $show.note = $false }
    $note.Visible = $show.note
    $noteRow.Visible = $show.signIn -or $show.cursorPage -or $show.install -or $show.claudePage -or $show.busy
    $bSignIn.Visible = $show.signIn; $bLater.Visible = $show.later; $waitLabel.Visible = $show.wait
    $bCursorPage.Visible = $show.cursorPage; $bLook.Visible = $show.look
    $bInstallClaude.Visible = $show.install; $bClaudePage.Visible = $show.claudePage; $busyLabel.Visible = $show.busy; $busyBar.Visible = $show.busy

    # the helpers page: never the Lead itself; a Gemini already installed stays ticked
    # trang trợ lý: không bao giờ có chính Lead; Gemini đã cài thì luôn được tích
    $leadName = @{ claude = 'Claude Code'; codex = 'Codex'; cursor = 'Cursor' }[$W.lead]
    $helpTitle.Text = T "Helpers for Lead $leadName" "Trợ lý cho Lead $leadName" # i18n-allow
    $helpIntro.Text = T "$leadName is the Lead: it keeps the main work and hands side jobs to the helpers you tick." "$leadName là Lead: nó giữ phần việc chính và giao việc phụ cho các trợ lý bạn tích." # i18n-allow
    $helpRows.codex.cb.Visible = $W.lead -ne 'codex'; $helpRows.codex.detail.Visible = $W.lead -ne 'codex'
    if ($W.agy) { $helpRows.gemini.cb.Checked = $true; $helpRows.gemini.cb.Enabled = $false }
    $helpLater.Text = T "Handing jobs from $leadName to these helpers comes in a later version; the installer sets them up now." "Việc $leadName giao cho các trợ lý này sẽ có ở bản sau; bộ cài cài sẵn chúng ngay bây giờ." # i18n-allow
    $helpLater.Visible = $W.lead -ne 'claude'

    # the account page
    # trang tài khoản
    $service = Service
    $accIntro.Text = T "Your $service account on this computer, and the name shown on the team board." "Tài khoản $service trên máy này, và tên hiện trên bảng nhóm." # i18n-allow
    $accCaption.Text = T "$service account" "Tài khoản $service" # i18n-allow
    $email = Lead-Email
    if ($email) {
      $accMark.Text = [string][char]0x2714; $accMark.ForeColor = [Drawing.Color]::FromArgb(22, 163, 74)
      $accValue.Text = $email; $accValue.Font = Font 9.75 -Bold
    } else {
      $accMark.Text = '!'; $accMark.ForeColor = [Drawing.Color]::FromArgb(234, 88, 12)
      $accValue.Text = T "Picked up by itself when you sign in to $service; nothing to type." "Tự lấy khi bạn đăng nhập $service, không cần gõ." # i18n-allow
      $accValue.Font = Font 9.75
    }
    # needs a second look: empty, only the Windows login name, or one word
    # cần xem lại: trống, chỉ là tên đăng nhập Windows, hoặc chỉ một chữ
    $n = $nameBox.Text.Trim()
    $nameWarn.Visible = (-not $n) -or ($n -eq $env:USERNAME) -or ($n -notmatch ' ')

    # the buttons
    # các nút
    $list = @(Pages)
    $i = [array]::IndexOf($list, $W.page)
    $btnBack.Visible = $i -gt 0
    if ($W.page -eq 'welcome') { $btnNext.Text = T 'Start' 'Bắt đầu' } # i18n-allow
    elseif ($i -eq $list.Count - 1) { $btnNext.Text = T 'Install' 'Cài đặt' } # i18n-allow
    else { $btnNext.Text = T 'Continue' 'Tiếp tục' } # i18n-allow
    $ok = $true
    if ($W.page -eq 'lead' -and $W.lead -eq 'cursor') { $ok = $W.cursor }
    # Claude chosen: Continue waits until Claude is on this computer (installed above, or by hand from the download page)
    # Chọn Claude: Tiếp tục chờ tới khi máy có Claude (cài bằng nút ở trên, hoặc tự cài từ trang tải)
    if ($W.page -eq 'lead' -and $W.lead -eq 'claude') { $ok = Claude-Here }
    if ($W.page -eq 'account') { $ok = [bool]$n }
    $btnNext.Enabled = $ok
    if ($W.page -eq 'install') { Update-InstallView }
  }

  # ---- the install page ----
  # ---- trang cài ----
  # What a step is called on the install page
  # Tên một bước trên trang cài
  function Step-Label([string]$id) {
    $leadName = @{ claude = 'Claude Code'; codex = 'Codex'; cursor = 'Cursor' }[$W.lead]
    switch ($id) {
      'copy' { return (T 'Copy AI Worker to this computer' 'Chép AI Worker vào máy') } # i18n-allow
      'plugin' { return (T 'Add AI Worker to Claude Code' 'Cài AI Worker vào Claude Code') } # i18n-allow
      'network' { return (T 'Check the connection to the server' 'Kiểm tra kết nối tới máy chủ') } # i18n-allow
      'helpers' { return (T 'Helper assistants' 'Các trợ lý') } # i18n-allow
      'lead' { return (T "AI Worker for $leadName" "AI Worker cho $leadName") } # i18n-allow
      'board' { return (T 'Show the other AI tools on the team board' 'Đưa các công cụ AI khác lên bảng nhóm') } # i18n-allow
      'devtools' { return (T 'Coding tools: Node.js, MCP Playwright, MCP Chrome DevTools' 'Công cụ lập trình: Node.js, MCP Playwright, MCP Chrome DevTools') } # i18n-allow
      'viewer' { return (T 'Remote support (Windows asks for admin rights)' 'Hỗ trợ từ xa (Windows sẽ hỏi quyền quản trị)') } # i18n-allow
    }
    return $id
  }
  # The rows of the steps, made again when the list changes; each row: a mark and the name
  # Các dòng bước, dựng lại khi danh sách đổi; mỗi dòng: một dấu và tên bước
  function Draw-Steps {
    $stepsBox.SuspendLayout()
    $stepsBox.Controls.Clear()
    foreach ($st in $W.stepList) {
      $row = New-Object Windows.Forms.FlowLayoutPanel
      $row.AutoSize = $true
      $row.AutoSizeMode = 'GrowAndShrink'
      $row.WrapContents = $false
      $row.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 4)
      $mark = New-Object Windows.Forms.Label
      $mark.AutoSize = $false
      $mark.Size = New-Object Drawing.Size(24, 22)
      $mark.Font = New-Object Drawing.Font('Segoe UI Symbol', 10)
      $text = New-Object Windows.Forms.Label
      $text.AutoSize = $true
      $text.MaximumSize = New-Object Drawing.Size(480, 0)
      $text.Margin = New-Object Windows.Forms.Padding(0, 2, 0, 0)
      $row.Controls.Add($mark); $row.Controls.Add($text)
      $stepsBox.Controls.Add($row)
      $st.mark = $mark; $st.text = $text
    }
    $stepsBox.ResumeLayout()
  }
  function Update-InstallView {
    $leadName = @{ claude = 'Claude Code'; codex = 'Codex'; cursor = 'Cursor' }[$W.lead]
    switch ($W.outcome) {
      'ok' {
        $instTitle.Text = T 'AI Worker is installed' 'Đã cài xong AI Worker' # i18n-allow
        if ($W.lead -eq 'claude') { $instIntro.Text = T 'Open Claude Code and type /me to see your sessions. If it is already open, type /reload-plugins first.' 'Mở Claude Code, gõ /me để xem các phiên của bạn. Nếu đang mở sẵn thì gõ /reload-plugins trước.' } # i18n-allow
        else { $instIntro.Text = T "Open $leadName as usual." "Mở $leadName như bình thường." } # i18n-allow
      }
      'manual' {
        $instTitle.Text = T 'One more step in the Claude app' 'Còn một bước trong app Claude' # i18n-allow
        $instIntro.Text = T 'Everything else is installed.' 'Mọi phần khác đã cài xong.' # i18n-allow
      }
      'fail' {
        $instTitle.Text = T 'The install did not finish' 'Cài chưa xong' # i18n-allow
        $instIntro.Text = ''
      }
      default {
        $instTitle.Text = T 'Installing AI Worker' 'Đang cài AI Worker' # i18n-allow
        $instIntro.Text = T 'This takes a few minutes. The window tells you here when something needs you.' 'Mất vài phút. Khi cần bạn làm gì, cửa sổ sẽ báo ngay ở đây.' # i18n-allow
      }
    }
    $instIntro.Visible = [bool]$instIntro.Text
    foreach ($st in $W.stepList) {
      if (-not $st.mark) { continue }
      $st.text.Text = Step-Label $st.id
      $st.text.Font = Font 9.75 -Bold:($st.state -eq 'running')
      switch ($st.state) {
        'running' { $st.mark.Text = [string][char]0x25B6; $st.mark.ForeColor = [Drawing.Color]::FromArgb(37, 99, 235) }
        'done' { $st.mark.Text = [string][char]0x2714; $st.mark.ForeColor = [Drawing.Color]::FromArgb(22, 163, 74) }
        'failed' { $st.mark.Text = [string][char]0x2716; $st.mark.ForeColor = [Drawing.Color]::FromArgb(220, 38, 38) }
        default { $st.mark.Text = [string][char]0x25CB; $st.mark.ForeColor = [Drawing.Color]::FromArgb(160, 160, 160) }
      }
    }
    $runBar.Visible = -not $W.outcome
    $statusLine.Visible = -not $W.outcome
    # ChatGPT: waiting for the browser, failed, signed in, or left for later
    # ChatGPT: đang chờ trình duyệt, chưa xong, đã đăng nhập, hay để sau
    $codexBox.Visible = [bool]$W.codexState
    $bCodexOpen.Visible = $W.codexState -eq 'waiting' -or $W.codexState -eq 'failed'
    $bCodexLater.Visible = $bCodexOpen.Visible
    switch ($W.codexState) {
      'waiting' {
        $codexText.Text = T 'ChatGPT: sign in in the browser that just opened, with your team''s ChatGPT account. The installer waits for you; there is nothing to type here.' 'ChatGPT: đăng nhập trong trình duyệt vừa mở, bằng tài khoản ChatGPT của nhóm. Bộ cài đang chờ bạn, không cần gõ gì ở đây.' # i18n-allow
        $bCodexOpen.Text = T 'Open the sign-in page again' 'Mở lại trang đăng nhập' # i18n-allow
      }
      'failed' {
        $codexText.Text = T 'ChatGPT: the sign-in did not finish.' 'ChatGPT: đăng nhập chưa xong.' # i18n-allow
        $bCodexOpen.Text = T 'Try again' 'Thử lại' # i18n-allow
      }
      'ok' { $codexText.Text = T 'ChatGPT is signed in.' 'ChatGPT đã đăng nhập.' } # i18n-allow
      'later' { $codexText.Text = T 'ChatGPT: to sign in later, open PowerShell and type  codex login' 'ChatGPT: muốn đăng nhập sau, mở PowerShell gõ  codex login' } # i18n-allow
    }
    $codexBox.BackColor = if ($W.codexState -eq 'ok') { [Drawing.Color]::FromArgb(220, 252, 231) } else { $orange }
    $codexText.BackColor = $codexBox.BackColor
    $geminiBox.Visible = [bool]$W.geminiCmd
    $manualBox.Visible = $W.manual.Count -gt 0
    foreach ($b in $manualRows.Controls) {
      $btn = $b.Controls[1]
      $btn.Text = if ($W.copied[[string]$btn.Tag]) { T 'Copied' 'Đã chép' } else { T 'Copy' 'Chép' } # i18n-allow
    }
    $notesBox.Visible = $W.notes.Count -gt 0
    $chromeBox.Visible = $W.chrome -and $W.outcome -and $W.outcome -ne 'fail'
    $notesText.Text = (@($W.notes) | ForEach-Object { [string][char]0x2022 + ' ' + $_ }) -join "`r`n"
    $failBox.Visible = $W.outcome -eq 'fail'
    $bCopyLog.Text = if ($W.logCopied) { T 'Log copied' 'Đã chép nhật ký' } else { T 'Copy the log' 'Chép nhật ký' } # i18n-allow
    $bLog.Text = if ($logBox.Visible) { T 'Hide the log' 'Ẩn nhật ký' } else { T 'Show the log' 'Xem nhật ký' } # i18n-allow
    $btnBack.Visible = $false
    if ($W.outcome) { $btnNext.Text = T 'Close' 'Đóng'; $btnNext.Enabled = $true } # i18n-allow
    else { $btnNext.Text = T 'Installing…' 'Đang cài…'; $btnNext.Enabled = $false } # i18n-allow
    Fit-Scroll $pInstall
    # a box that asks something of the person scrolls into view when it appears, so it is never below the fold
    # khung cần người dùng làm gì thì tự cuộn tới khi nó hiện ra, để không bao giờ nằm khuất dưới đáy
    foreach ($b in @($failBox, $manualBox, $codexBox, $geminiBox)) {
      $was = $W.shown[[string]$b.GetHashCode()]
      $W.shown[[string]$b.GetHashCode()] = $b.Visible
      if ($b.Visible -and -not $was) { $pInstall.ScrollControlIntoView($b); break }
    }
  }
  # The scroll range of a page reaches past its last control. A FlowLayoutPanel computes it from sizes it had before
  # a box grew, and leaves out its own bottom padding: on a 150% screen the last button stayed half under the bottom
  # bar even scrolled to the end (seen 2026-12-10). The range is set here from where the controls really are.
  # Vùng cuộn của trang dài quá nút cuối. FlowLayoutPanel tính nó theo kích thước trước khi một khung lớn lên, và bỏ
  # quên lề dưới của chính nó: trên màn hình 150%, nút cuối nằm một nửa dưới thanh dưới dù đã cuộn hết (gặp ngày 2026-12-10).
  # Ở đây đặt vùng cuộn theo đúng chỗ các nút đang nằm.
  function Page-Bottom($p) {
    $bottom = 0
    foreach ($c in $p.Controls) { if ($c.Visible -and ($c.Bottom + $c.Margin.Bottom) -gt $bottom) { $bottom = $c.Bottom + $c.Margin.Bottom } }
    # in the coordinates of the content, not of what is scrolled into view
    # theo toạ độ của nội dung, không theo phần đang cuộn tới
    return $bottom - $p.AutoScrollPosition.Y + $p.Padding.Bottom
  }
  # Scrolled to the end: "fits" when the lowest control is wholly inside what the page shows, else "cut"
  # Cuộn tới cuối: "fits" khi nút thấp nhất nằm trọn trong phần trang hiện ra, không thì "cut"
  function Last-Shown($p) {
    $p.AutoScrollPosition = New-Object Drawing.Point(0, 100000)
    $p.PerformLayout()
    $low = 0
    foreach ($c in $p.Controls) { if ($c.Visible -and $c.Bottom -gt $low) { $low = $c.Bottom } }
    return $(if ($low -le $p.ClientSize.Height) { "fits ($low of $($p.ClientSize.Height))" } else { "cut ($low of $($p.ClientSize.Height))" })
  }
  function Fit-Scroll($p) {
    if (-not $p.Visible) { return }
    $p.PerformLayout()
    $need = Page-Bottom $p
    $p.AutoScrollMinSize = New-Object Drawing.Size(0, $(if ($need -gt $p.ClientSize.Height) { $need } else { 0 }))
  }

  # A process with no window, its output in a file: cmd /c "<command>" > file
  # Một tiến trình không có cửa sổ, đầu ra ghi vào file: cmd /c "<lệnh>" > file
  function Start-Hidden([string]$command, [string]$outFile, [hashtable]$vars, [string]$folder) {
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $env:ComSpec
    $psi.Arguments = '/d /c "' + $command + ' > "' + $outFile + '" 2>&1 < nul"'
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    if ($folder) { $psi.WorkingDirectory = $folder }
    if ($vars) {
      foreach ($k in $vars.Keys) {
        if ([string]$vars[$k]) { $psi.EnvironmentVariables[$k] = [string]$vars[$k] } else { $psi.EnvironmentVariables.Remove($k) }
      }
    }
    return [Diagnostics.Process]::Start($psi)
  }
  # Stop a process and the ones it started (taskkill /T, itself with no window)
  # Dừng một tiến trình và các tiến trình nó mở (taskkill /T, cũng không có cửa sổ)
  function Stop-Tree($p) {
    if (-not $p) { return }
    try {
      if ($p.HasExited) { return }
      $k = New-Object Diagnostics.ProcessStartInfo
      $k.FileName = 'taskkill.exe'
      $k.Arguments = "/T /F /PID $($p.Id)"
      $k.UseShellExecute = $false
      $k.CreateNoWindow = $true
      [void][Diagnostics.Process]::Start($k).WaitForExit(5000)
    } catch { try { $p.Kill() } catch { } }
  }
  function Temp-File([string]$kind) { return (Join-Path ([IO.Path]::GetTempPath()) ("ai-worker-$kind-" + [guid]::NewGuid().ToString('N') + '.txt')) }

  # Run INSTALL-Windows.bat for the install itself, with what the window chose
  # Chạy INSTALL-Windows.bat cho phần cài thật, với những gì cửa sổ đã chọn
  function Start-Steps {
    $bat = [string]$env:AI_WORKER_BAT
    if (-not $bat -or -not (Test-Path -LiteralPath $bat)) { Take-Line "INSTALL-Windows.bat not found: $bat"; Finish-Run 'fail'; return }
    $vars = @{
      AI_WORKER_STEPS = '1'; AI_WORKER_LANG = $env:AI_WORKER_LANG; AI_WORKER_LEAD = $W.lead; AI_WORKER_CLAUDE = [string]$script:Claude
      AI_WORKER_HAS_APP = [string]$script:HasApp
      # nothing in the install may read prepared answers or ask: what the window chose is all it needs
      # phần cài không được đọc câu trả lời soạn sẵn hay hỏi gì: những gì cửa sổ đã chọn là đủ
      AI_WORKER_ANSWERS_FILE = ''; AI_WORKER_WINDOW_AUTO = ''
    }
    foreach ($c in @($script:choices)) {
      $kv = @(([string]$c) -split '=', 2)
      if ($kv.Count -ne 2) { continue }
      $key = if ($kv[0] -eq 'HAS_APP') { 'AI_WORKER_HAS_APP' } else { $kv[0] }
      $vars[$key] = $kv[1]
    }
    $W.runLog = Temp-File 'install'
    $W.runPos = [long]0
    $W.decoder = [Text.Encoding]::UTF8.GetDecoder()
    $W.tail = ''
    try { $W.run = Start-Hidden ('"' + $bat + '"') $W.runLog $vars (Split-Path -Parent $bat) } catch {
      Take-Line "[window] $($_.Exception.Message)"
      Finish-Run 'fail'
    }
  }
  # The new lines the install printed since the last tick; when it has ended, the rest and how it ended
  # Các dòng mới phần cài in ra từ lần trước; khi đã xong thì phần còn lại và kết quả
  function Read-Run {
    if (-not $W.runLog) { return }
    $ended = [bool]($W.run -and $W.run.HasExited)
    if (Test-Path -LiteralPath $W.runLog) {
      try {
        $fs = [IO.File]::Open($W.runLog, 'Open', 'Read', 'ReadWrite')
        try {
          if ($fs.Length -gt $W.runPos) {
            [void]$fs.Seek($W.runPos, 'Begin')
            $buf = New-Object byte[] ([int]($fs.Length - $W.runPos))
            $n = $fs.Read($buf, 0, $buf.Length)
            $W.runPos += $n
            $chars = New-Object char[] ($W.decoder.GetCharCount($buf, 0, $n))
            [void]$W.decoder.GetChars($buf, 0, $n, $chars, 0)
            $W.tail += [string]::new($chars)
          }
        } finally { $fs.Dispose() }
      } catch { }
    }
    while (($i = $W.tail.IndexOf("`n")) -ge 0) {
      $line = $W.tail.Substring(0, $i)
      $W.tail = $W.tail.Substring($i + 1)
      Take-Line $line
    }
    if (-not $ended) { return }
    if ($W.tail) { Take-Line $W.tail; $W.tail = '' }
    $code = $W.run.ExitCode
    $W.run.Dispose(); $W.run = $null
    Remove-Item -LiteralPath $W.runLog -Force -ErrorAction SilentlyContinue
    $W.runLog = ''
    if (-not $W.outcome) {
      Take-Line "[window] the install ended with code $code"
      Finish-Run $(if ($code -eq 0) { 'ok' } else { 'fail' })
    }
  }
  # One line of the install: an @@ line changes the page, any other goes to the log
  # Một dòng của phần cài: dòng @@ đổi trang, các dòng khác vào nhật ký
  function Take-Line([string]$line) {
    $line = ($line -replace "[`0\uFEFF]", '').TrimEnd("`r")
    if ($W.auto) { Write-Host $line }
    if (-not $line.StartsWith('@@')) {
      [void]$W.log.AppendLine($line)
      if ($logBox.Visible) { $logBox.AppendText($line + "`r`n") }
      if ($line.Trim()) { $W.status = $line.Trim(); $statusLine.Text = $W.status }
      return
    }
    $parts = @($line.Substring(2) -split ' ', 2)
    $key = $parts[0]
    $value = if ($parts.Count -gt 1) { $parts[1].Trim() } else { '' }
    switch ($key) {
      'steps' {
        $W.stepList.Clear()
        foreach ($id in ($value -split '\s+' | Where-Object { $_ })) { [void]$W.stepList.Add(@{ id = $id; state = 'waiting'; mark = $null; text = $null }) }
        Draw-Steps
      }
      'step' {
        foreach ($st in $W.stepList) { if ($st.state -eq 'running') { $st.state = 'done' } }
        $st = $W.stepList | Where-Object { $_.id -eq $value } | Select-Object -First 1
        if (-not $st) {
          # a step the list did not announce (board): it goes before the steps still waiting, so the order stays the real one
          # bước danh sách chưa báo trước (board): đặt trước các bước còn chờ, để thứ tự đúng như khi chạy
          $st = @{ id = $value; state = 'waiting'; mark = $null; text = $null }
          $at = $W.stepList.Count
          for ($j = 0; $j -lt $W.stepList.Count; $j++) { if ($W.stepList[$j].state -eq 'waiting') { $at = $j; break } }
          $W.stepList.Insert($at, $st)
          Draw-Steps
        }
        $st.state = 'running'
      }
      'manual' { if ($value) { [void]$W.manual.Add($value); Add-ManualRow $value } }
      'note' { if ($value) { [void]$W.notes.Add($value) } }
      'codex-login' { $W.codexCmd = $value; Start-CodexLogin }
      'gemini-login' { $W.geminiCmd = $value; if ($W.auto) { Write-Host '[window] gemini sign-in offered' } }
      'page' { $W.officePage = $value }
      'chrome' { $W.chrome = $true }
      'done' { Finish-Run $value }
      default { [void]$W.log.AppendLine($line) }
    }
    Update-View
  }
  # The install has ended: the step running is done (or failed), the steps that never ran leave the list
  # Phần cài đã xong: bước đang chạy là xong (hoặc lỗi), các bước không chạy tới bị bỏ khỏi danh sách
  function Finish-Run([string]$how) {
    if ($how -ne 'ok' -and $how -ne 'manual') { $how = 'fail' }
    if ($W.outcome) { return }
    $W.outcome = $how
    foreach ($st in @($W.stepList)) {
      if ($st.state -eq 'running') { $st.state = if ($how -eq 'fail') { 'failed' } else { 'done' } }
      elseif ($st.state -eq 'waiting' -and $how -ne 'fail') { $W.stepList.Remove($st) }
    }
    Draw-Steps
    if ($how -eq 'fail') { Show-Log $true }
    if ($W.auto) { Write-Host "[window] done $how" }
    Update-View
  }
  function Show-Log([bool]$on) {
    if ($on -and -not $logBox.Visible) { $logBox.Text = $W.log.ToString(); $logBox.SelectionStart = $logBox.TextLength; $logBox.ScrollToCaret() }
    $logBox.Visible = $on
  }
  # A command to paste in the Claude app, with its Copy button
  # Một lệnh để dán trong app Claude, kèm nút Chép
  function Add-ManualRow([string]$command) {
    $row = New-Object Windows.Forms.FlowLayoutPanel
    $row.AutoSize = $true
    $row.AutoSizeMode = 'GrowAndShrink'
    $row.WrapContents = $false
    $row.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 6)
    $box = New-Object Windows.Forms.TextBox
    $box.ReadOnly = $true
    $box.BackColor = $white
    $box.Font = New-Object Drawing.Font('Consolas', 9)
    $box.Width = 370
    $box.Text = $command
    $box.Margin = New-Object Windows.Forms.Padding(0, 1, 8, 0)
    $btn = New-Object Windows.Forms.Button
    $btn.AutoSize = $true
    $btn.AutoSizeMode = 'GrowAndShrink'
    $btn.Padding = New-Object Windows.Forms.Padding(8, 0, 8, 0)
    $btn.BackColor = [Drawing.SystemColors]::Control
    $btn.Tag = $command
    $btn.add_Click({
      try { [Windows.Forms.Clipboard]::SetText([string]$this.Tag); $W.copied[[string]$this.Tag] = $true } catch { }
      Update-View
    })
    $row.Controls.Add($box); $row.Controls.Add($btn)
    $manualRows.Controls.Add($row)
  }

  # ChatGPT sign-in: "codex login" with no window; it opens the browser and waits there; the page it opened is read from its output
  # Đăng nhập ChatGPT: "codex login" không có cửa sổ; nó mở trình duyệt rồi chờ ở đó; trang nó mở đọc từ đầu ra của nó
  function Start-CodexLogin {
    if (-not $W.codexCmd) { return }
    Stop-CodexLogin
    $W.codexLog = Temp-File 'codex-login'
    $W.codexUrl = ''
    try {
      $W.codexProc = Start-Hidden ('"' + $W.codexCmd + '" login') $W.codexLog $null ''
      $W.codexState = 'waiting'
    } catch { $W.codexState = 'failed' }
  }
  function Stop-CodexLogin {
    if ($W.codexProc) { Stop-Tree $W.codexProc; try { $W.codexProc.Dispose() } catch { }; $W.codexProc = $null }
    if ($W.codexLog) { Remove-Item -LiteralPath $W.codexLog -Force -ErrorAction SilentlyContinue; $W.codexLog = '' }
  }
  function Check-CodexLogin {
    if (-not $W.codexProc) { return }
    if (-not $W.codexUrl -and $W.codexLog -and (Test-Path -LiteralPath $W.codexLog)) {
      try {
        $fs = [IO.File]::Open($W.codexLog, 'Open', 'Read', 'ReadWrite')
        try { $text = (New-Object IO.StreamReader($fs)).ReadToEnd() } finally { $fs.Dispose() }
        $m = [regex]::Match($text, 'https://auth\.openai\.com/\S+')
        if ($m.Success) { $W.codexUrl = $m.Value }
      } catch { }
    }
    if (-not $W.codexProc.HasExited) { return }
    $code = $W.codexProc.ExitCode
    $W.codexProc.Dispose(); $W.codexProc = $null
    Remove-Item -LiteralPath $W.codexLog -Force -ErrorAction SilentlyContinue; $W.codexLog = ''
    $W.codexState = if ($code -eq 0) { 'ok' } else { 'failed' }
    if ($W.auto) { Write-Host "[window] codex login $($W.codexState)" }
    Update-View
  }
  # The window as it is, into a PNG (tests: AI_WORKER_WINDOW_SHOT), so the page can be looked at without a Windows computer
  # Cửa sổ đúng như đang hiện, ghi ra PNG (bài kiểm: AI_WORKER_WINDOW_SHOT), để xem được trang mà không cần máy Windows
  function Save-Shot {
    # tests: the end of the page is what got cut. Scrolled to the end, is the last control inside what shows? Measured with the
    # range WinForms gives by itself, then with Fit-Scroll, so the log says whether the fix is what makes it fit
    # bài kiểm: cuối trang là chỗ từng bị cắt. Cuộn tới cuối, nút cuối có nằm trong phần nhìn thấy không? Đo với vùng cuộn
    # WinForms tự tính, rồi với Fit-Scroll, để nhật ký cho biết có phải bản sửa làm nó vừa không
    $p = $pages[$W.page]
    if ($p) {
      $p.AutoScrollMinSize = New-Object Drawing.Size(0, 0); $p.PerformLayout()
      $own = Last-Shown $p
      Fit-Scroll $p
      $fixed = Last-Shown $p
      Write-Host "[window] page end without the fix: $own; with it: $fixed; content $(Page-Bottom $p), visible $($p.ClientSize.Height)"
    }
    $f = [string]$env:AI_WORKER_WINDOW_SHOT
    if (-not $f) { return }
    try {
      $bmp = New-Object Drawing.Bitmap($form.Width, $form.Height)
      $form.DrawToBitmap($bmp, (New-Object Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
      $bmp.Save($f, [Drawing.Imaging.ImageFormat]::Png)
      $bmp.Dispose()
      Write-Host "[window] shot $f"
    } catch { Write-Host "[window] shot failed: $($_.Exception.Message)" }
  }
  function Window-Result {
    return @{ quit = $W.quit; lang = $env:AI_WORKER_LANG; lead = $W.lead; name = $nameBox.Text.Trim(); claude = $script:Claude; email = $W.email; help = $W.help; outcome = $W.outcome; code = $W.code }
  }

  # Look again for the sign-in, without freezing the window: "claude auth status" runs in the background, read on a later tick
  # Xem lại việc đăng nhập mà không làm đơ cửa sổ: "claude auth status" chạy nền, kết quả đọc ở lần sau
  function Probe-Step {
    if ($W.probe) {
      if (-not $W.probe.HasExited) { return }
      $out = $W.probe.StandardOutput.ReadToEnd()
      $W.probe.Dispose(); $W.probe = $null
      $e = Signed-In-Email $out
      if ($e) { $W.email = $e; Update-View }
      return
    }
    if (-not $script:Claude) {
      # the Claude app downloads Claude Code when its Code tab opens
      # app Claude tải Claude Code về khi mở tab Code
      $found = Find-Claude
      if ($found) { $script:Claude = $found; Update-View }
    }
    if ($script:Claude) {
      $psi = New-Object Diagnostics.ProcessStartInfo
      $psi.FileName = $env:ComSpec
      $psi.Arguments = '/d /c ""' + $script:Claude + '" auth status --json 2>nul"'
      $psi.UseShellExecute = $false
      $psi.RedirectStandardOutput = $true
      $psi.CreateNoWindow = $true
      try { $W.probe = [Diagnostics.Process]::Start($psi) } catch { $W.probe = $null }
    } else {
      $e = Signed-In-Email
      if ($e) { $W.email = $e; Update-View }
    }
  }

  # ---- the clicks ----
  # ---- các lần bấm ----
  $rbEn.add_CheckedChanged({ if ($this.Checked) { $env:AI_WORKER_LANG = 'en'; Update-View } })
  $rbVi.add_CheckedChanged({ if ($this.Checked) { $env:AI_WORKER_LANG = 'vi'; Update-View } })
  $btnNext.add_Click({
    if ($W.page -eq 'install') { if ($W.outcome) { $form.Close() }; return }
    $list = @(Pages)
    $i = [array]::IndexOf($list, $W.page)
    if ($i -ge $list.Count - 1) {
      $W.quit = $false
      if (-not $OnInstall) { $form.Close(); return }
      # write the answers, then install here, on the install page
      # ghi các câu trả lời, rồi cài ngay đây, ở trang cài
      $code = 1
      try { $code = [int](@(& $OnInstall (Window-Result))[-1]) } catch { Write-Host "[window] $($_.Exception.Message)" }
      if ($code -ne 0) { $W.code = $code; $form.Close(); return }
      $W.page = 'install'
      Update-View
      Start-Steps
      return
    }
    $W.page = $list[$i + 1]
    Update-View
  })
  $btnBack.add_Click({
    $list = @(Pages)
    $i = [array]::IndexOf($list, $W.page)
    if ($i -gt 0) { $W.page = $list[$i - 1]; Update-View }
  })
  $bLater.add_Click({ $btnNext.PerformClick() })
  $bSignIn.add_Click({
    $W.opened = $true
    if (-not $env:AI_WORKER_NO_OPEN) {
      if ($HasApp -eq '1') {
        # through explorer.exe, as the text installer does: the app does not share a window with this one
        # qua explorer.exe, như bộ cài bằng chữ: app không dùng chung cửa sổ với bộ cài
        $exe = Join-Path $env:LOCALAPPDATA 'AnthropicClaude\claude.exe'
        try {
          if (Test-Path 'Registry::HKEY_CLASSES_ROOT\claude') { Start-Process explorer.exe 'claude://' }
          elseif (Test-Path $exe) { Start-Process explorer.exe $exe }
        } catch { }
      } elseif ($script:Claude) {
        try { Start-Process -WindowStyle Minimized $env:ComSpec ('/d /c ""' + $script:Claude + '" auth login --claudeai"') } catch { }
      }
    }
    Update-View
  })
  $bChrome.add_Click({ if (-not $env:AI_WORKER_NO_OPEN) { try { Start-Process 'https://www.google.com/chrome/' } catch { } } })
  $bCursorPage.add_Click({ if (-not $env:AI_WORKER_NO_OPEN) { try { Start-Process 'https://cursor.com/download' } catch { } } })
  $bLook.add_Click({ $W.cursor = [bool](Has-Cursor); Update-View })
  $bCodexOpen.add_Click({
    if ($W.codexState -eq 'waiting' -and $W.codexUrl) { if (-not $env:AI_WORKER_NO_OPEN) { try { Start-Process $W.codexUrl } catch { } } }
    else { Start-CodexLogin }
    Update-View
  })
  $bCodexLater.add_Click({ Stop-CodexLogin; $W.codexState = 'later'; Update-View })
  # agy has no sign-in command: its own screen signs in the first time, in a window of its own, opened only by this click
  # agy không có lệnh đăng nhập: màn hình riêng của nó đăng nhập ở lần đầu, trong cửa sổ riêng, chỉ mở khi bấm nút này
  $bGemini.add_Click({ if (-not $env:AI_WORKER_NO_OPEN) { try { Start-Process -FilePath $W.geminiCmd } catch { } } })
  $bCopyLog.add_Click({ try { [Windows.Forms.Clipboard]::SetText($W.log.ToString()); $W.logCopied = $true } catch { }; Update-View })
  $bLog.add_Click({ Show-Log (-not $logBox.Visible); Update-View })
  $bClaudePage.add_Click({ if (-not $env:AI_WORKER_NO_OPEN) { try { Start-Process 'https://claude.com/download' } catch { } } })
  # winget in the background, hidden: the window stays responsive and the timer reads the result
  # winget chạy nền, ẩn: cửa sổ không bị đơ, bộ đếm giờ đọc kết quả
  $bInstallClaude.add_Click({
    $wg = Find-Winget
    if (-not $wg) { $W.wingetFail = T 'this computer has no winget' 'máy này không có winget'; Update-View; return } # i18n-allow
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $env:ComSpec
    # winget's output goes to a file: its "45 MB / 130 MB" lines give the download percent
    # đầu ra của winget ghi vào file: dòng "45 MB / 130 MB" cho biết % đã tải
    $W.wingetStart = Get-Date
    $W.wingetLog = Join-Path ([IO.Path]::GetTempPath()) ("ai-worker-winget-" + [guid]::NewGuid().ToString('N') + '.txt')
    $psi.Arguments = '/d /c ""' + $wg + '" install --id Anthropic.Claude --exact --silent --accept-package-agreements --accept-source-agreements > "' + $W.wingetLog + '" 2>&1"'
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $busyBar.Style = 'Marquee'
    $busyLabel.Text = T 'Downloading and installing Claude…' 'Đang tải và cài Claude…' # i18n-allow
    try { $W.winget = [Diagnostics.Process]::Start($psi) } catch { $W.wingetFail = [string]$_.Exception.Message }
    Update-View
  })

  # The last "X MB / Y MB" (or "NN%") winget wrote, as a percent; -1 when it wrote none.
  # % theo dòng "X MB / Y MB" (hoặc "NN%") cuối cùng winget ghi; -1 khi chưa có.
  function Read-WingetPercent {
    if (-not $W.wingetLog -or -not (Test-Path -LiteralPath $W.wingetLog)) { return -1 }
    try {
      $fs = [IO.File]::Open($W.wingetLog, 'Open', 'Read', 'ReadWrite')
      try { $text = (New-Object IO.StreamReader($fs)).ReadToEnd() } finally { $fs.Dispose() }
    } catch { return -1 }
    # UTF-16 output read as UTF-8 has a NUL between letters; a comma can be the decimal mark
    # đầu ra UTF-16 đọc như UTF-8 có NUL xen giữa; dấu phẩy có thể là dấu thập phân
    $text = $text -replace "`0", ''
    # whichever comes last wins: a size line ("45 MB / 130 MB") or a percent ("80%", "12.5%")
    # dòng nào ghi sau cùng thì dùng: dòng dung lượng ("45 MB / 130 MB") hay % ("80%", "12.5%")
    $unit = @{ KB = 1KB; MB = 1MB; GB = 1GB }
    $sizes = [regex]::Matches($text, '([\d.,]+)\s*(KB|MB|GB)\s*/\s*([\d.,]+)\s*(KB|MB|GB)')
    $pcts = [regex]::Matches($text, '(?<![\d.,])(\d{1,3})(?:[.,]\d+)?\s*%')
    $size = if ($sizes.Count) { $sizes[$sizes.Count - 1] } else { $null }
    $pct = if ($pcts.Count) { $pcts[$pcts.Count - 1] } else { $null }
    if ($pct -and (-not $size -or $pct.Index -gt $size.Index)) { return [int][Math]::Min(100, [int]$pct.Groups[1].Value) }
    if ($size) {
      $g = $size.Groups
      $num = { param($v) [double]::Parse(($v -replace ',', '.'), [Globalization.CultureInfo]::InvariantCulture) }
      try {
        $done = (& $num $g[1].Value) * $unit[$g[2].Value.ToUpper()]
        $all = (& $num $g[3].Value) * $unit[$g[4].Value.ToUpper()]
        if ($all -gt 0) { return [int][Math]::Min(100, [Math]::Floor(100 * $done / $all)) }
      } catch { }
    }
    return -1
  }
  # Bytes of Claude's installer downloaded so far: winget saves it under %TEMP%\WinGet\Anthropic.Claude.<version>\
  # (winget run hidden prints no "MB / MB" line, seen on a real computer 2026-12-09); 0 when there is no such file yet
  # Số byte bộ cài Claude đã tải: winget lưu nó trong %TEMP%\WinGet\Anthropic.Claude.<bản>\
  # (winget chạy ẩn không in dòng "MB / MB", thấy trên máy thật ngày 2026-12-09); 0 khi chưa có file
  function Read-WingetDownloaded {
    try {
      $f = Get-ChildItem -Path (Join-Path ([IO.Path]::GetTempPath()) 'WinGet') -Directory -Filter 'Anthropic.Claude*' -ErrorAction SilentlyContinue |
        Get-ChildItem -File -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt $W.wingetStart } |
        Sort-Object Length | Select-Object -Last 1
      if ($f) { return [long]$f.Length }
    } catch { }
    return 0
  }
  function Show-WingetProgress {
    $p = Read-WingetPercent
    if ($p -lt 0) {
      $mb = [Math]::Floor((Read-WingetDownloaded) / 1MB)
      if ($mb -gt 0) { $busyLabel.Text = (T 'Downloading Claude…' 'Đang tải Claude…') + " $mb MB" } # i18n-allow
      return
    }
    if ($p -ge 0 -and $p -lt 100) {
      if ($busyBar.Style -ne 'Continuous') { $busyBar.Style = 'Continuous' }
      $busyBar.Value = $p
      $busyLabel.Text = (T 'Downloading Claude…' 'Đang tải Claude…') + " $p%" # i18n-allow
    } elseif ($p -ge 100) {
      if ($busyBar.Style -ne 'Marquee') { $busyBar.Style = 'Marquee' }
      $busyLabel.Text = T 'Installing Claude…' 'Đang cài Claude…' # i18n-allow
    }
  }
  # the bar moves every half second, apart from the 3-second check below
  # thanh tiến trình cập nhật nửa giây một lần, riêng với lượt kiểm 3 giây bên dưới
  $progTimer = New-Object Windows.Forms.Timer
  $progTimer.Interval = 500
  $progTimer.add_Tick({ if ($W.winget) { Show-WingetProgress } })
  $progTimer.Start()

  # every 3 seconds on the AI Lead page: did the user sign in, did Cursor arrive (no Check again button needed)
  # 3 giây một lần ở trang AI Lead: người dùng đã đăng nhập chưa, đã có Cursor chưa (không cần nút Kiểm tra lại)
  $timer = New-Object Windows.Forms.Timer
  $timer.Interval = 3000
  $timer.add_Tick({
    if ($W.page -ne 'lead') { return }
    if ($W.winget) {
      if ($W.winget.HasExited) {
        $code = $W.winget.ExitCode
        $W.winget.Dispose(); $W.winget = $null
        # tests read the last progress the window understood from winget's output
        # bài kiểm đọc % cuối cùng cửa sổ hiểu được từ đầu ra winget
        if ($env:AI_WORKER_WINDOW_AUTO) { Write-Host "[window] winget exit $code, progress $(Read-WingetPercent)" }
        if ($W.wingetLog) { Remove-Item -LiteralPath $W.wingetLog -Force -ErrorAction SilentlyContinue; $W.wingetLog = '' }
        if ($code -eq 0) { $script:HasApp = '1' } else { $W.wingetFail = T "winget stopped with code $code" "winget dừng với mã $code" } # i18n-allow
        Update-View
      }
      return
    }
    # Claude installed by hand from the download page
    # Claude được tự cài từ trang tải
    if ($W.lead -eq 'claude' -and -not (Claude-Here) -and (Has-ClaudeApp)) { $script:HasApp = '1'; Update-View }
    if ($W.lead -eq 'cursor' -and -not $W.cursor) { if (Has-Cursor) { $W.cursor = $true; Update-View } }
    if ($W.lead -eq 'claude' -and (Claude-Here) -and -not $W.email) { Probe-Step }
  })
  $timer.Start()
  # the install and the ChatGPT sign-in, read a few times a second
  # phần cài và việc đăng nhập ChatGPT, đọc vài lần mỗi giây
  $runTimer = New-Object Windows.Forms.Timer
  $runTimer.Interval = 300
  $runTimer.add_Tick({ if ($W.runLog) { Read-Run }; if ($W.codexProc) { Check-CodexLogin } })
  $runTimer.Start()

  # Tests: AI_WORKER_WINDOW_AUTO = {"lang": "vi", "lead": "claude", "name": "..."} fills each page and clicks the default button
  # Bài kiểm: AI_WORKER_WINDOW_AUTO = {"lang": "vi", "lead": "claude", "name": "..."} điền từng trang rồi bấm nút mặc định
  $auto = $null
  if ($W.auto) {
    $auto = New-Object Windows.Forms.Timer
    $auto.Interval = 400
    $auto.add_Tick({
      $a = $W.auto
      if ($W.page -ne $W.lastPage) { Write-Host "[window] $($W.page)$(if ($W.page -eq 'lead') { " (codex found: $($W.codex)) (gemini found: $($W.agy))" })"; $W.lastPage = $W.page }
      # the install page: wait until the install and the ChatGPT sign-in are over, keep a picture of the page, then Close
      # trang cài: chờ phần cài và việc đăng nhập ChatGPT xong, giữ một ảnh của trang, rồi bấm Đóng
      if ($W.page -eq 'install') {
        if (-not $W.outcome -or $W.codexState -eq 'waiting') { return }
        # "showLog": open the log first, so the page is surely taller than the window; measured and pictured on the next tick
        # "showLog": mở nhật ký trước, để trang chắc chắn cao hơn cửa sổ; đo và chụp ở lần sau
        # "shortPage": the page made shorter, so that it has to scroll even on the runner's small screen
        # "shortPage": trang thấp lại, để phải cuộn kể cả trên màn hình nhỏ của máy chạy thử
        if ($a.showLog -and -not $logBox.Visible) {
          if ($a.shortPage) { $pInstall.Height = [int]($pInstall.Height * 0.6) }
          $bLog.PerformClick(); return
        }
        Save-Shot
        $btnNext.PerformClick()
        return
      }
      $W.steps++
      switch ($W.page) {
        'welcome' { if ($a.lang -eq 'vi') { $rbVi.Checked = $true } elseif ($a.lang) { $rbEn.Checked = $true } }
        'lead' {
          if ($a.lead) { $choices[[string]$a.lead].rb.Checked = $true }
          # Claude missing: press Install Claude, then wait for winget
          # chưa có Claude: bấm Cài Claude, rồi chờ winget
          if ($W.winget) { return }
          if ($bInstallClaude.Visible) { $bInstallClaude.PerformClick(); return }
        }
        'account' { if ($null -ne $a.name) { $nameBox.Text = [string]$a.name } }
        'helpers' {
          if ($a.helpers) {
            foreach ($k in @('codex', 'gemma', 'gemini')) { if ($null -ne $a.helpers.$k) { $helpRows[$k].cb.Checked = [bool]$a.helpers.$k } }
            if ($null -ne $a.helpers.open) { $openBox.Checked = [bool]$a.helpers.open }
          }
        }
      }
      if (-not $btnNext.Enabled -or $W.steps -gt 40) { Write-Host "[window] stuck at $($W.page)"; $form.Close(); return }
      $btnNext.PerformClick()
    })
    $form.add_Shown({ $auto.Start() })
  }

  $form.add_Shown({ $form.Activate() })
  # closing while the install runs: ask first, then stop it and everything it started
  # đóng khi đang cài: hỏi trước, rồi dừng nó cùng mọi thứ nó đã mở
  $form.add_FormClosing({
    if (-not $W.run -or $W.run.HasExited -or $W.auto) { return }
    $answer = [Windows.Forms.MessageBox]::Show((T 'AI Worker is still installing. Stop the install and close?' 'AI Worker đang cài. Dừng việc cài và đóng?'), 'AI Worker', 'YesNo', 'Warning') # i18n-allow
    if ($answer -ne 'Yes') { $_.Cancel = $true; return }
    Stop-Tree $W.run
    Finish-Run 'fail'
  })
  $form.add_FormClosed({
    $timer.Stop(); $progTimer.Stop(); $runTimer.Stop(); if ($auto) { $auto.Stop() }
    if ($W.probe) { try { $W.probe.Kill() } catch { } }; if ($W.winget) { try { $W.winget.Dispose() } catch { } }
    Stop-CodexLogin
    if ($W.runLog) { Remove-Item -LiteralPath $W.runLog -Force -ErrorAction SilentlyContinue }
    # My sessions, ticked on the helpers page: opened now, from the last page, instead of in the middle of the install
    # Phiên của tôi, đã tích ở trang trợ lý: mở lúc này, từ trang cuối, thay vì giữa lúc cài
    if ($W.outcome -eq 'ok' -and $W.officePage -and -not $env:AI_WORKER_NO_OPEN) { try { Start-Process $W.officePage } catch { } }
  })
  if ($testScale -ne 1.0) { $form.Scale((New-Object Drawing.SizeF($testScale, $testScale))) }
  Update-View
  # the console window behind is not needed at all: hidden while the window is open; it comes back only when the window closes
  # without installing (the text questions or the console install go on in it)
  # cửa sổ dòng lệnh phía sau không cần tới: ẩn khi cửa sổ cài đang mở; chỉ hiện lại khi cửa sổ đóng mà chưa cài
  # (các câu hỏi bằng chữ hay việc cài trong cửa sổ dòng lệnh chạy tiếp ở đó)
  $console = [IntPtr]::Zero
  if ($native) { try { $console = $native::GetConsoleWindow() } catch { } }
  if ($console -ne [IntPtr]::Zero) { [void]$native::ShowWindow($console, 0) }
  try {
    [void]$form.ShowDialog()
  } finally {
    if ($console -ne [IntPtr]::Zero -and -not $W.outcome -and $env:AI_WORKER_HIDDEN -ne '1') { [void]$native::ShowWindow($console, 9) }
  }
  $result = Window-Result
  $form.Dispose()
  return $result
}
