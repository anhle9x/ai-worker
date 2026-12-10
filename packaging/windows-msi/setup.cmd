@echo off
chcp 65001 >nul
:: "Finish AI Worker setup": the finish screen of AI Worker plugin.msi and its Start menu entry open AIWorkerSetup.exe, which runs this file
:: with no console (AI_WORKER_HIDDEN=1): the installer window shows everything, the install itself included.
:: "Finish AI Worker setup": màn hình cuối của AI Worker plugin.msi và mục của nó trong menu Start mở AIWorkerSetup.exe, chương trình này chạy file này
:: không có cửa sổ dòng lệnh (AI_WORKER_HIDDEN=1): cửa sổ cài hiện mọi thứ, kể cả phần cài.
:: It unpacks the package into a work folder (prepare.ps1), runs the same INSTALL-Windows.bat as the zip, then deletes the work folder.
:: Nó giải nén gói vào một thư mục làm việc (prepare.ps1), chạy đúng INSTALL-Windows.bat của gói zip, rồi xoá thư mục làm việc.
:: Exit 8: there is no console and the window could not open; AIWorkerSetup.exe then runs this file again in a console window.
:: Thoát với mã 8: không có cửa sổ dòng lệnh mà cửa sổ cài không mở được; AIWorkerSetup.exe khi đó chạy lại file này trong cửa sổ dòng lệnh.
setlocal
set "HERE=%~dp0"
set "WORK=%TEMP%\ai-worker-setup-%RANDOM%%RANDOM%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%prepare.ps1" -Zip "%HERE%AI-Worker.zip" -Work "%WORK%"
if errorlevel 1 (
  if exist "%WORK%" rmdir /s /q "%WORK%"
  if not defined AI_WORKER_HIDDEN pause
  exit /b 1
)
:: Remote support (AI Worker Viewer), only in a company installer that carries it: INSTALL-Windows.bat runs it as its last step
:: (a step of the installer window), and it asks for the computer's admin rights once.
:: Hỗ trợ từ xa (AI Worker Viewer), chỉ có ở bộ cài công ty mang theo nó: INSTALL-Windows.bat chạy nó làm bước cuối
:: (một bước trong cửa sổ cài), và bước này hỏi quyền quản trị máy một lần.
set "AI_WORKER_VIEWER_EXE="
set "AI_WORKER_VIEWER_SCRIPT="
set "AI_WORKER_VIEWER_CONFIG="
if exist "%HERE%AIWorkerViewer-setup.exe" if exist "%WORK%\viewer.json" (
  set "AI_WORKER_VIEWER_EXE=%HERE%AIWorkerViewer-setup.exe"
  set "AI_WORKER_VIEWER_SCRIPT=%HERE%install-viewer.ps1"
  set "AI_WORKER_VIEWER_CONFIG=%WORK%\viewer.json"
)
call "%WORK%\AI-Worker\INSTALL-Windows.bat"
set "RESULT=%ERRORLEVEL%"
cd /d "%TEMP%"
if exist "%WORK%" rmdir /s /q "%WORK%"
:: The company settings now sit in the plugin folder: delete the copy in the registry, so the send code is kept in one place only
:: Thiết lập công ty giờ đã nằm trong thư mục plugin: xoá bản trong registry, để mã gửi chỉ nằm ở một chỗ
if exist "%USERPROFILE%\claude-plugins-ai-worker\ai-worker\web\company.json" reg delete "HKCU\Software\AI Worker Plugin" /v Company /f >nul 2>nul
exit /b %RESULT%
