# Runs the shared @@ cases through the Windows window's reader (Read-StepLine in packaging/install-window.ps1), with no window.
# Chạy các ca @@ dùng chung qua bộ đọc của cửa sổ Windows (Read-StepLine trong packaging/install-window.ps1), không cần cửa sổ.
# run_cases.py runs it with pwsh, and with Windows PowerShell 5 on Windows (the installer window runs there).
# run_cases.py chạy nó bằng pwsh, và bằng Windows PowerShell 5 trên Windows (cửa sổ cài chạy ở đó).
# Input: a JSON file, a list of cases, each a list of lines; -Words, how many words setup-strings.vi.json holds. Output: one JSON
# list of states on stdout. It stops first when the window did not read every word (it would then speak English).
# Đầu vào: một file JSON, danh sách các ca, mỗi ca là danh sách dòng; -Words, số chữ trong setup-strings.vi.json. Đầu ra: một danh
# sách JSON các trạng thái ra stdout. Nó dừng trước khi cửa sổ không đọc đủ mọi chữ (khi đó cửa sổ sẽ nói tiếng Anh).
param([Parameter(Mandatory = $true)][string]$Cases, [int]$Words = -1)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\..\packaging\install-window.ps1')
if ($Words -ge 0 -and $script:SetupVi.Count -ne $Words) {
  throw "install-window.ps1 read $($script:SetupVi.Count) of the $Words words in setup-strings.vi.json"
}
$all = [IO.File]::ReadAllText($Cases, [Text.Encoding]::UTF8) | ConvertFrom-Json
$out = New-Object Collections.ArrayList
foreach ($lines in $all) {
  $S = New-StepState
  foreach ($line in @($lines)) { [void](Read-StepLine $S ([string]$line)) }
  [void]$out.Add([ordered]@{
    steps = [string[]]@($S.stepList | ForEach-Object { "$($_.id)=$($_.state)" })
    manual = [string[]]@($S.manual); notes = [string[]]@($S.notes)
    codex = $S.codexCmd; gemini = $S.geminiCmd; page = $S.officePage; locate = $S.locatePath
    skills = $S.skills; board = $S.boardNames; chrome = $S.chrome
    outcome = $(if ($S.outcome) { $S.outcome } else { $null }); log = $S.log.ToString()
  })
}
# UTF-8 on stdout whatever the console's code page
# UTF-8 ra stdout dù trang mã của cửa sổ dòng lệnh là gì
$text = ConvertTo-Json -InputObject @($out) -Depth 5 -Compress
$bytes = [Text.Encoding]::UTF8.GetBytes($text)
$stdout = [Console]::OpenStandardOutput()
$stdout.Write($bytes, 0, $bytes.Length)
$stdout.Flush()
