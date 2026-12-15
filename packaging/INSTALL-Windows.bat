@echo off
chcp 65001 >nul
:: Install AI Worker on Windows: for Claude Code, Codex or Cursor as the AI Lead. Double-click this file to run it.
:: Cài AI Worker trên Windows: cho Claude Code, Codex hoặc Cursor làm AI Lead. Bấm đúp file này để chạy.
:: AI_WORKER_STEPS=1: the installer window (install-window.ps1) runs this file again, hidden, for the install itself: it asks
:: nothing, never waits for a key, and prints @@ lines (@@steps, @@step, @@manual, @@note, @@done ok|manual|fail) that the window
:: turns into its progress page, as the Mac installer app does with install-steps.sh.
:: AI_WORKER_STEPS=1: cửa sổ cài (install-window.ps1) chạy lại file này, ẩn, cho phần cài thật: không hỏi gì, không bao giờ chờ
:: phím, và in các dòng @@ (@@steps, @@step, @@manual, @@note, @@done ok|manual|fail) để cửa sổ dựng trang tiến trình, như app cài
:: trên Mac làm với install-steps.sh.
:: AI_WORKER_HIDDEN=1: started with no console (AIWorkerSetup.exe of the .msi): nothing may wait for a key; when the window
:: cannot open, exit 8 so the caller opens this setup again in a console window.
:: AI_WORKER_HIDDEN=1: chạy không có cửa sổ dòng lệnh (AIWorkerSetup.exe của gói .msi): không chỗ nào được chờ phím; khi không
:: mở được cửa sổ cài thì thoát với mã 8 để nơi gọi mở lại bước cài trong một cửa sổ dòng lệnh.
set "AI_WORKER_BAT=%~f0"
cd /d "%~dp0"
:: The helper files and the plugin sit in setup\, so only the installers show at the top of the zip
:: File phụ và plugin nằm trong setup\, để ngoài cùng của zip chỉ còn các file cài
if exist "%~dp0setup\" cd /d "%~dp0setup"
:: Language: AI_WORKER_LANG (en or vi) wins; else ask-name.ps1 asks it, on the first page of its window
:: (or as a text question when no window can open), and this file prints English until then
:: Ngôn ngữ: AI_WORKER_LANG (en hoặc vi) thắng; không có thì ask-name.ps1 hỏi, ở trang đầu cửa sổ của nó
:: (hoặc bằng chữ khi không mở được cửa sổ), và tới lúc đó file này in tiếng Anh
set "AI_WORKER_ASK_LANG="
if defined AI_WORKER_LANG goto :have_lang
set "AI_WORKER_ASK_LANG=1"
goto :lang_done
:have_lang
if /i "%AI_WORKER_LANG:~0,2%"=="vi" (set "AI_WORKER_LANG=vi") else (set "AI_WORKER_LANG=en")
:lang_done
if not exist "ai-worker\" (
  call :say "Cannot find the ai-worker folder in the setup folder: unzip the whole zip file and run again." "Không thấy thư mục ai-worker trong thư mục setup: giải nén cả file zip rồi chạy lại."
  call :fail
  exit /b 1
)
if not exist "%CD%\lang.ps1" (
  call :say "lang.ps1 is missing in the setup folder: unzip the whole zip file and run again." "Thiếu lang.ps1 trong thư mục setup: giải nén cả file zip rồi chạy lại."
  call :fail
  exit /b 1
)

set "INSTALL_DIR=%USERPROFILE%\claude-plugins-ai-worker"
set "USER_FILE=%USERPROFILE%\.local\share\ai-worker\user.json"
:: Run by the installer window for the install itself: what the window chose comes in the environment
:: Cửa sổ cài chạy cho phần cài thật: những gì cửa sổ đã chọn đến qua biến môi trường
if "%AI_WORKER_STEPS%"=="1" goto :steps

:: The setup window (setup\ai-worker-setup.exe with the pages of setup\ui, docs/SETUP-WINDOW.md): it asks the questions and runs
:: install-steps.ps1, which runs this file again with AI_WORKER_STEPS=1. The older window (install-window.ps1) instead when the
:: shell is missing, WebView2 is missing, the shell cannot open (code 9), AI_WORKER_SETUP_WINDOW=classic, or a test drives it.
:: Cửa sổ cài (setup\ai-worker-setup.exe với các trang trong setup\ui, docs/SETUP-WINDOW.vi.md): nó hỏi các câu hỏi rồi chạy
:: install-steps.ps1, file đó chạy lại file này với AI_WORKER_STEPS=1. Dùng cửa sổ cũ (install-window.ps1) khi thiếu vỏ, thiếu
:: WebView2, vỏ không mở được (mã 9), AI_WORKER_SETUP_WINDOW=classic, hoặc bài thử điều khiển cửa sổ cũ.
if defined AI_WORKER_ANSWERS_FILE goto :classic_window
if defined AI_WORKER_WINDOW_AUTO goto :classic_window
if defined AI_WORKER_NO_WINDOW goto :classic_window
if /i "%AI_WORKER_SETUP_WINDOW%"=="classic" goto :classic_window
if not exist "%CD%\ai-worker-setup.exe" goto :classic_window
if not exist "%CD%\ui\index.html" goto :classic_window
call :webview2 || goto :classic_window
:: Double-clicked: the console window is not needed, so it closes at once. Hidden (setup.cmd of the .msi): wait, setup.cmd cleans up after.
:: Bấm đúp: không cần cửa sổ dòng lệnh nên đóng ngay. Chạy ẩn (setup.cmd của gói .msi): chờ, vì setup.cmd dọn dẹp sau đó.
if not defined AI_WORKER_HIDDEN (
  start "" "%CD%\ai-worker-setup.exe"
  exit /b 0
)
start "" /wait "%CD%\ai-worker-setup.exe"
set "SHELL_RC=%ERRORLEVEL%"
if not "%SHELL_RC%"=="9" exit /b %SHELL_RC%
:classic_window

call :say "== Installing AI Worker ==" "== Cài AI Worker =="
:: The claude command: installed on its own, or maybe bundled with the Claude Desktop app; if missing, install with commands typed in the app
:: Lệnh claude: cài riêng, hoặc bản app Claude Desktop có thể kèm sẵn; không có thì cài bằng lệnh gõ trong app
:: The Claude app is installed, not only left over: an uninstall keeps %APPDATA%\Claude and the installer's folder (app-<version>
:: with squirrel.exe, and .dead, written the same second), but removes the app itself, app-<version>\claude.exe
:: App Claude đang được cài, không chỉ còn sót: gỡ app vẫn để lại %APPDATA%\Claude và thư mục của bộ cài (app-<phiên bản>
:: còn squirrel.exe, và .dead, ghi cùng một giây), nhưng xoá chính file chạy của app, app-<phiên bản>\claude.exe
set "HAS_APP="
for /d %%D in ("%LOCALAPPDATA%\AnthropicClaude\app-*") do if exist "%%D\claude.exe" set "HAS_APP=1"
if exist "%LOCALAPPDATA%\Claude-Data" set "HAS_APP=1"
for /d %%D in ("%LOCALAPPDATA%\Packages\Claude_*") do set "HAS_APP=1"
set "CLAUDE="
where claude >nul 2>nul && set "CLAUDE=claude"
if not defined CLAUDE if exist "%USERPROFILE%\.local\bin\claude.exe" set "CLAUDE=%USERPROFILE%\.local\bin\claude.exe"
if not defined CLAUDE if defined HAS_APP for /f "delims=" %%F in ('dir /s /b /o:d "%APPDATA%\Claude\claude-code\claude.exe" 2^>nul') do set "CLAUDE=%%F"
:: The app from the Microsoft Store (MSIX) keeps Claude Code in %LOCALAPPDATA%\Claude-Data\<package>\claude-code\
:: App cài từ Microsoft Store (MSIX) để Claude Code trong %LOCALAPPDATA%\Claude-Data\<gói>\claude-code\
if not defined CLAUDE if defined HAS_APP for /f "delims=" %%F in ('dir /s /b /o:d "%LOCALAPPDATA%\Claude-Data\claude.exe" 2^>nul') do set "CLAUDE=%%F"
:: and the MSIX app's own copy of AppData, in case a later app writes there
:: và bản AppData riêng của app MSIX, phòng khi app sau này ghi vào đó
if not defined CLAUDE if defined HAS_APP for /d %%D in ("%LOCALAPPDATA%\Packages\Claude_*") do for /f "delims=" %%F in ('dir /s /b /o:d "%%D\LocalCache\Roaming\Claude\claude-code\claude.exe" 2^>nul') do set "CLAUDE=%%F"

:: The AI Lead, the sign-in (open the Claude app so the user signs in) and the display name: asked in PowerShell
:: AI Lead, đăng nhập (mở app Claude cho nhân viên tự đăng nhập) và tên hiển thị: hỏi trong PowerShell
set "AI_WORKER_CLAUDE=%CLAUDE%"
set "AI_WORKER_HAS_APP=%HAS_APP%"
set "AI_WORKER_USER_FILE="
set "AI_WORKER_SETTINGS_FILE=%USER_FILE%"
if exist "ASK-NAME" set "AI_WORKER_USER_FILE=%USER_FILE%"
set "AI_WORKER_CMD_OUT=%TEMP%\ai-worker-claude-%RANDOM%.txt"
set "AI_WORKER_LEAD_OUT=%TEMP%\ai-worker-lead-%RANDOM%.txt"
set "AI_WORKER_LANG_OUT=%TEMP%\ai-worker-lang-%RANDOM%.txt"
set "AI_WORKER_CHOICES_OUT=%TEMP%\ai-worker-choices-%RANDOM%.txt"
powershell -NoProfile -ExecutionPolicy Bypass -File "%CD%\ask-name.ps1"
set "PS_ERR=%errorlevel%"
if exist "%AI_WORKER_LANG_OUT%" (
  set /p AI_WORKER_LANG=<"%AI_WORKER_LANG_OUT%"
  del "%AI_WORKER_LANG_OUT%" >nul 2>nul
)
if not defined AI_WORKER_LANG set "AI_WORKER_LANG=en"
set "AI_WORKER_ASK_LANG="
:: The installer window was closed before its last page: stop here, nothing is installed
:: Cửa sổ cài bị đóng trước trang cuối: dừng ở đây, chưa cài gì
if "%PS_ERR%"=="5" exit /b 1
:: The install ran inside the window (6 done, 7 failed): nothing is left to do here, and no key to wait for
:: Việc cài đã chạy trong cửa sổ (6 xong, 7 lỗi): ở đây không còn gì để làm, cũng không chờ phím
if "%PS_ERR%"=="6" exit /b 0
if "%PS_ERR%"=="7" exit /b 1
:: No console and no window (8), or anything else that would ask in this hidden console: the caller opens a console window instead
:: Không có cửa sổ dòng lệnh lẫn cửa sổ cài (8), hay bất cứ gì sẽ hỏi trong cửa sổ dòng lệnh đang ẩn: nơi gọi mở cửa sổ dòng lệnh thay vào
if "%PS_ERR%"=="8" exit /b 8
if defined AI_WORKER_HIDDEN exit /b 8
if exist "%AI_WORKER_CMD_OUT%" (
  set /p CLAUDE=<"%AI_WORKER_CMD_OUT%"
  del "%AI_WORKER_CMD_OUT%" >nul 2>nul
)
set "LEAD=claude"
if exist "%AI_WORKER_LEAD_OUT%" (
  set /p LEAD=<"%AI_WORKER_LEAD_OUT%"
  del "%AI_WORKER_LEAD_OUT%" >nul 2>nul
)
set "AI_WORKER_LEAD=%LEAD%"
:: What the installer window chose (Claude Desktop installed, the helpers, My sessions): the later steps then ask nothing
:: Những gì cửa sổ cài đã chọn (đã cài Claude Desktop, các trợ lý, trang Phiên của tôi): các bước sau không hỏi lại
if exist "%AI_WORKER_CHOICES_OUT%" (
  for /f "usebackq tokens=1,* delims==" %%A in ("%AI_WORKER_CHOICES_OUT%") do set "%%A=%%B"
  del "%AI_WORKER_CHOICES_OUT%" >nul 2>nul
)
:: Claude Code as the Lead, and no Claude at all (ask-name.ps1 exits with 4): offer to install it
:: Claude Code làm Lead mà máy không có Claude nào (ask-name.ps1 thoát với mã 4): đề nghị cài
if "%PS_ERR%"=="4" goto :no_claude
if "%LEAD%"=="claude" if not defined CLAUDE if not defined HAS_APP goto :no_claude
if not defined AI_WORKER_USER_FILE goto :after_ask
if "%PS_ERR%"=="0" goto :after_ask
if exist "%USER_FILE%" findstr /c:name "%USER_FILE%" >nul 2>nul && goto :after_ask
:: PowerShell is blocked: ask with cmd (a name with accents may break, fix it in the file later)
:: PowerShell bị chặn: hỏi bằng cmd (tên có dấu có thể bị lỗi, sửa lại trong file sau)
echo.
call :say "This package sends usage numbers (sessions, tokens, cost; NOT chat content or file names)" "Gói này gửi số liệu sử dụng (số phiên, token, chi phí; KHÔNG có nội dung chat hay tên file)"
call :say "to the team board." "lên bảng nhóm."
set "TRY=0"
:ask_name
:: Do not ask forever when nobody answers (automatic install)
:: Không hỏi lại mãi khi không có ai trả lời (cài tự động)
set /a TRY+=1
if %TRY% GTR 5 goto :after_ask
set "NAME="
call :say "Your full name: " "Họ tên của bạn: " nonl
set /p "NAME="
if not defined NAME goto :ask_name
:ask_account
set /a TRY+=1
if %TRY% GTR 10 goto :save_name
set "ACCOUNT="
call :say "Claude account email (Enter to skip): " "Email tài khoản Claude (Enter để bỏ qua): " nonl
set /p "ACCOUNT="
if not defined ACCOUNT goto :save_name
echo %ACCOUNT%| find "@" >nul || goto :ask_account
:save_name
set "NAME=%NAME:"=%"
if defined ACCOUNT set "ACCOUNT=%ACCOUNT:"=%"
if defined ACCOUNT set "ACCOUNT=%ACCOUNT: =%"
if not exist "%USERPROFILE%\.local\share\ai-worker" mkdir "%USERPROFILE%\.local\share\ai-worker"
> "%USER_FILE%" echo {"name": "%NAME%", "account": "%ACCOUNT%", "language": "%AI_WORKER_LANG%"}
call :say "Saved. You can edit it later at: %USER_FILE%" "Đã lưu. Sửa sau ở: %USER_FILE%"
:after_ask
:: If PowerShell could not write user.json, at least save the language
:: Nếu PowerShell không ghi được user.json thì ít nhất ghi ngôn ngữ
if not exist "%USER_FILE%" (
  if not exist "%USERPROFILE%\.local\share\ai-worker" mkdir "%USERPROFILE%\.local\share\ai-worker"
  > "%USER_FILE%" echo {"language": "%AI_WORKER_LANG%"}
)

call :steps_list
call :step copy
call :say "Copying the plugin to %INSTALL_DIR% ..." "Chép plugin vào %INSTALL_DIR% ..."
if exist "%INSTALL_DIR%" rmdir /s /q "%INSTALL_DIR%"
mkdir "%INSTALL_DIR%"
xcopy /e /i /q /y ".claude-plugin" "%INSTALL_DIR%\.claude-plugin" >nul
xcopy /e /i /q /y "ai-worker" "%INSTALL_DIR%\ai-worker" >nul

set "AI_WORKER_PLUGIN_IN="
call :step plugin
if defined CLAUDE goto :have_cmd
:: Another Lead and no claude command: the plugin waits for Claude Code; the rest goes on
:: Lead khác và không có lệnh claude: plugin chờ Claude Code; phần còn lại vẫn cài tiếp
if not "%LEAD%"=="claude" goto :after_register
:: The Claude app is here but not the claude command: install with two commands typed in the Code tab, each one copied for the user
:: Có app Claude nhưng chưa có lệnh claude: cài bằng hai lệnh gõ trong tab Code, chép sẵn từng lệnh
set "CMD=/plugin marketplace add %INSTALL_DIR%"
if not "%INSTALL_DIR: =%"=="%INSTALL_DIR%" set "CMD=/plugin marketplace add "%INSTALL_DIR%""
:: In the window: the two commands, each with its Copy button, and nothing waits here
:: Trong cửa sổ: hai lệnh, mỗi lệnh có nút Chép, và ở đây không chờ gì
if "%AI_WORKER_STEPS%"=="1" goto :manual_steps
echo.
call :say "This computer has the Claude app but the 'claude' command was not found. Install inside the app, in two steps:" "Máy có app Claude nhưng chưa tìm thấy lệnh 'claude'. Cài trong app, hai bước:"
call :say "Open the Claude app > Code tab (start a new session if needed)." "Mở app Claude > tab Code (mở phiên mới nếu cần)."
<nul set /p "=%CMD%" | clip
call :say "  1. Command copied:" "  1. Đã chép lệnh:"
echo     %CMD%
call :say "     Paste it into the chat box (Ctrl+V), press Enter, and wait until it says it is done." "     Dán vào khung chat (Ctrl+V) rồi Enter, chờ báo xong."
call :say "     When done, press any key here to copy the second command..." "     Xong thì nhấn phím bất kỳ ở đây để chép lệnh thứ hai..."
pause >nul
<nul set /p "=/plugin install ai-worker@ai-worker" | clip
call :say "  2. Command copied:  /plugin install ai-worker@ai-worker" "  2. Đã chép lệnh:  /plugin install ai-worker@ai-worker"
call :say "     Paste it into the chat box and press Enter. Then type /reload-plugins, then /me." "     Dán vào khung chat rồi Enter. Sau đó gõ /reload-plugins, rồi /me."
if not defined AI_WORKER_SKIP_HELPERS if exist "%CD%\helpers.ps1" powershell -NoProfile -ExecutionPolicy Bypass -File "%CD%\helpers.ps1"
call :viewer
pause
exit /b 0

:manual_steps
echo @@manual %CMD%
echo @@manual /plugin install ai-worker@ai-worker
call :say "The Claude app is here but not the 'claude' command: the two commands are shown in the installer window." "Có app Claude nhưng chưa có lệnh 'claude': hai lệnh hiện trong cửa sổ cài."
if not defined AI_WORKER_SKIP_HELPERS if exist "%CD%\helpers.ps1" call :step helpers
if not defined AI_WORKER_SKIP_HELPERS if exist "%CD%\helpers.ps1" powershell -NoProfile -ExecutionPolicy Bypass -File "%CD%\helpers.ps1"
call :viewer
echo @@done manual
exit /b 0

:have_cmd
call :say "Registering and installing the plugin ..." "Đăng ký và cài plugin ..."
call "%CLAUDE%" plugin marketplace add "%INSTALL_DIR%" || call "%CLAUDE%" plugin marketplace update ai-worker
:: Installed over an earlier copy, the plugin already loads from the new folder, but Claude Code keeps the old version number in
:: /plugin until update records it again (the same as install-steps.sh); nothing to do when it is current
:: Cài đè lên bản trước thì plugin đã nạp từ thư mục mới, nhưng Claude Code vẫn ghi số phiên bản cũ trong /plugin cho tới khi
:: update ghi lại (như install-steps.sh); đã đúng bản thì lệnh này không làm gì
call "%CLAUDE%" plugin install ai-worker@ai-worker
if errorlevel 1 (
  if "%LEAD%"=="claude" (
    call :say "The install did not succeed. Take a screenshot of this window and send it to your admin." "Cài chưa thành công. Chụp màn hình cửa sổ này gửi người quản trị."
    call :fail
    exit /b 1
  )
) else (
  set "AI_WORKER_PLUGIN_IN=1"
  call "%CLAUDE%" plugin update ai-worker@ai-worker >nul 2>&1
)
:after_register

:: Company package: check whether this computer can reach the server (with Tunnel: after the Tunnel step, below)
:: Gói công ty: thử xem máy này có tới được máy chủ không (có Tunnel thì làm sau bước Tunnel, ở dưới)
if not defined AI_WORKER_TUNNEL_CONFIG call :network

:: Helper AI assistants: Codex (default), Gemma by computer size, Gemini optional
:: Nhân viên AI phụ: Codex (mặc định), Gemma theo máy, Gemini tuỳ chọn
if not defined AI_WORKER_SKIP_HELPERS if exist "%CD%\helpers.ps1" call :step helpers
if not defined AI_WORKER_SKIP_HELPERS if exist "%CD%\helpers.ps1" powershell -NoProfile -ExecutionPolicy Bypass -File "%CD%\helpers.ps1"

:: Codex or Cursor as the Lead, the other AI tools on the board, the coding tools, the Done lines and the My sessions page
:: Codex hoặc Cursor làm Lead, các công cụ AI khác lên bảng, công cụ lập trình, các dòng Hoàn tất và trang Phiên của tôi
set "AI_WORKER_CLAUDE=%CLAUDE%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%CD%\after-install.ps1"
call :viewer
if defined AI_WORKER_TUNNEL_CONFIG call :network
if "%AI_WORKER_STEPS%"=="1" echo @@done ok
if "%AI_WORKER_STEPS%"=="1" exit /b 0
pause
exit /b 0

:no_claude
:: Claude Desktop is missing: offer to install it. Either way the user signs in first, then runs this file again.
:: Thiếu Claude Desktop: đề nghị cài. Dù cách nào thì người dùng cũng đăng nhập trước, rồi chạy lại file này.
powershell -NoProfile -ExecutionPolicy Bypass -File "%CD%\install-desktop.ps1"
set "DESKTOP_RESULT=%ERRORLEVEL%"
pause
exit /b %DESKTOP_RESULT%

:steps
:: The install itself, for the installer window: the Lead, the claude command and the choices come from the window
:: Phần cài thật, cho cửa sổ cài: Lead, lệnh claude và các lựa chọn đến từ cửa sổ
set "CLAUDE=%AI_WORKER_CLAUDE%"
set "HAS_APP=%AI_WORKER_HAS_APP%"
set "LEAD=%AI_WORKER_LEAD%"
if not defined LEAD set "LEAD=claude"
goto :after_ask

:steps_list
:: The steps the window lists, in order; a step that turns out not to run is left off when the install is done
:: Các bước cửa sổ liệt kê, theo thứ tự; bước nào rốt cuộc không chạy thì bị bỏ khỏi danh sách khi cài xong
if not "%AI_WORKER_STEPS%"=="1" exit /b 0
set "STEPS=copy plugin"
if not defined AI_WORKER_TUNNEL_CONFIG if exist "%CD%\ASK-NAME" if exist "%CD%\check-network.ps1" set "STEPS=%STEPS% network"
if not defined AI_WORKER_SKIP_HELPERS set "STEPS=%STEPS% helpers"
if not "%LEAD%"=="claude" set "STEPS=%STEPS% lead"
if not "%AI_WORKER_DEVTOOLS%"=="n" set "STEPS=%STEPS% devtools"
if defined AI_WORKER_VIEWER_CONFIG set "STEPS=%STEPS% viewer"
if not defined AI_WORKER_VIEWER_CONFIG if defined AI_WORKER_TUNNEL_CONFIG set "STEPS=%STEPS% viewer"
if defined AI_WORKER_TUNNEL_CONFIG if exist "%CD%\ASK-NAME" if exist "%CD%\check-network.ps1" set "STEPS=%STEPS% network"
echo @@steps %STEPS%
exit /b 0

:webview2
:: WebView2, which the setup window draws with: on every Windows 11, and on Windows 10 with Edge; per machine or per user
:: WebView2, thứ cửa sổ cài dùng để vẽ: có trên mọi Windows 11, và Windows 10 có Edge; cài cho cả máy hoặc cho riêng người dùng
set "WV2={F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}"
reg query "HKLM\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\%WV2%" /v pv >nul 2>nul && exit /b 0
reg query "HKLM\SOFTWARE\Microsoft\EdgeUpdate\Clients\%WV2%" /v pv >nul 2>nul && exit /b 0
reg query "HKCU\SOFTWARE\Microsoft\EdgeUpdate\Clients\%WV2%" /v pv >nul 2>nul && exit /b 0
exit /b 1

:step
:: Tell the installer window which step starts now (only when the window runs this file)
:: Báo cửa sổ cài bước nào bắt đầu (chỉ khi cửa sổ chạy file này)
if "%AI_WORKER_STEPS%"=="1" echo @@step %~1
exit /b 0

:fail
:: A step failed: the window shows its error page; in a console, wait so the message can be read; hidden, nobody can read it, so no wait
:: Một bước lỗi: cửa sổ hiện trang lỗi; trong cửa sổ dòng lệnh thì chờ để đọc được thông báo; khi ẩn thì không ai đọc được nên không chờ
if "%AI_WORKER_STEPS%"=="1" echo @@done fail
if "%AI_WORKER_STEPS%"=="1" exit /b 0
if defined AI_WORKER_HIDDEN exit /b 0
pause
exit /b 0

:network
:: Check whether this computer reaches the team server, in a company package only
:: Thử xem máy này có tới được máy chủ của nhóm không, chỉ trong gói công ty
if not exist "%CD%\ASK-NAME" exit /b 0
if not exist "%CD%\check-network.ps1" exit /b 0
call :step network
powershell -NoProfile -ExecutionPolicy Bypass -File "%CD%\check-network.ps1"
exit /b 0

:viewer
:: Remote support (AI Worker Viewer), only from a company .msi that carries it (setup.cmd sets these): asks for admin rights once.
:: A failure or a "No" does not change the result of the plugin setup; the step can be run again from the Start menu.
:: Hỗ trợ từ xa (AI Worker Viewer), chỉ từ gói .msi công ty có mang nó (setup.cmd đặt các biến này): hỏi quyền quản trị một lần.
:: Lỗi hay chọn "No" không đổi kết quả cài plugin; bước này chạy lại được từ menu Start.
:: Tunnel for a staff computer (setup.cmd sets AI_WORKER_TUNNEL_CONFIG) runs in the same step, under the same prompt.
:: Tunnel cho máy nhân viên (setup.cmd đặt AI_WORKER_TUNNEL_CONFIG) chạy trong cùng bước, dưới cùng hộp hỏi.
if not defined AI_WORKER_VIEWER_CONFIG if not defined AI_WORKER_TUNNEL_CONFIG exit /b 0
call :step viewer
powershell -NoProfile -ExecutionPolicy Bypass -File "%AI_WORKER_VIEWER_SCRIPT%" -Exe "%AI_WORKER_VIEWER_EXE%" -Config "%AI_WORKER_VIEWER_CONFIG%" -Tunnel "%AI_WORKER_TUNNEL_CONFIG%"
exit /b 0

:say
:: Print English or Vietnamese, by AI_WORKER_LANG. Third argument "nonl" = no line break. Delayed expansion keeps characters such as ( ) & safe.
:: In ra tiếng Anh hoặc tiếng Việt, theo AI_WORKER_LANG. Tham số thứ ba "nonl" = không xuống dòng. Mở rộng trễ giữ an toàn cho các ký tự như ( ) &.
setlocal EnableDelayedExpansion
set "SAY_TEXT=%~1"
if /i "!AI_WORKER_LANG!"=="vi" set "SAY_TEXT=%~2"
if /i "%~3"=="nonl" (
  <nul set /p "=!SAY_TEXT!"
) else (
  echo(!SAY_TEXT!
)
endlocal
exit /b 0
