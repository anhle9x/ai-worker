#!/bin/bash
# Package AI Worker as a zip to send to another team. Run: bash packaging/build.sh
# Đóng gói AI Worker thành zip gửi team khác. Chạy: bash packaging/build.sh
# Company package (turns on the dashboard, with the webhook address written in): bash packaging/build.sh packaging/company.json
# Gói cho nhóm (bật bảng nhóm, ghi sẵn địa chỉ webhook): bash packaging/build.sh packaging/company.json
#   (template: packaging/company.example.json); the installer will ask for the user's name and email.
#   (mẫu: packaging/company.example.json); file cài sẽ hỏi tên + email của người dùng.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$ROOT/packaging/lang.sh" ] || { echo "packaging/lang.sh is missing. / Thiếu packaging/lang.sh." >&2; exit 1; } # i18n-allow
. "$ROOT/packaging/lang.sh"
VERSION=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$ROOT/.claude-plugin/plugin.json")
NAME="AI-Worker"
OUT_DIR="$ROOT/dist"
TMP=$(mktemp -d)
PKG="$TMP/$NAME"
# Only the installers and the guides sit at the top; the plugin and helper files go into setup/
# Ngoài cùng chỉ có file cài và hướng dẫn; plugin và file phụ vào setup/
SETUP="$PKG/setup"

mkdir -p "$SETUP/.claude-plugin" "$OUT_DIR"
cat > "$SETUP/.claude-plugin/marketplace.json" <<'EOF'
{
  "name": "ai-worker",
  "owner": { "name": "AI Worker" },
  "plugins": [
    { "name": "ai-worker", "source": "./ai-worker", "description": "Measures AI cost and speed for a team, turns procedures (SOPs) into skills, keeps AI from leaking passwords" }
  ]
}
EOF

rsync -a --exclude assets --exclude extensions --exclude packaging --exclude dist --exclude server --exclude tests --exclude TRANG-THAI.md --exclude .git --exclude .github --exclude .gitignore \
  --exclude .DS_Store --exclude node_modules "$ROOT/" "$SETUP/ai-worker/"
# The public keys that sign updates live outside git: without them the installed plugin does not update itself
# Khoá công khai ký bản cập nhật nằm ngoài git: thiếu chúng thì plugin đã cài không tự cập nhật
SIGNERS="${SIGNERS:-$HOME/.ai-worker-keys/allowed_signers}"
[ -f "$SIGNERS" ] && cp "$SIGNERS" "$SETUP/ai-worker/keys/allowed_signers"
grep -qE '^[[:space:]]*ai-worker[[:space:]]+ssh-' "$SETUP/ai-worker/keys/allowed_signers" 2>/dev/null ||
  say "Note: no signing key in $SIGNERS, so this package will not update itself" "Lưu ý: chưa có khoá ký trong $SIGNERS, gói này sẽ không tự cập nhật" >&2
# The on-computer page and the server page share the drawing code: the two copies must be identical
# Trang trên máy và trang máy chủ dùng chung phần vẽ: hai bản phải giống nhau
for f in i18n.js ops.vi.js ops.js ops.css ops3d.js; do
  cmp -s "$ROOT/web/$f" "$ROOT/server/static/$f" || {
    say "web/$f differs from server/static/$f: copy it over and build again" "web/$f khác server/static/$f: chép lại rồi đóng gói" >&2
    exit 1
  }
done
cp "$ROOT/packaging/INSTALL-Mac.command" "$ROOT/packaging/INSTALL-Windows.bat" "$ROOT/packaging/INSTALL-Linux.sh" \
  "$ROOT/packaging/GUIDE.txt" "$ROOT/packaging/GUIDE.vi.txt" "$PKG/"
# Removing it on Windows: UNINSTALL-Windows.bat asks, then runs the same uninstall.cmd as AI-Worker-Plugin.msi
# Gỡ trên Windows: UNINSTALL-Windows.bat hỏi lại, rồi chạy đúng uninstall.cmd của AI-Worker-Plugin.msi
cp "$ROOT/packaging/UNINSTALL-Windows.bat" "$PKG/"
cp "$ROOT/packaging/windows-msi/uninstall.cmd" "$SETUP/"
# Codex, Cursor and Gemini CLI go through the connector (connectors/ in the plugin folder): the installers run it for the AI Lead
# and for the tools found on the computer, so the package has no installer of its own for them
# Codex, Cursor và Gemini CLI đi qua bộ nối (connectors/ trong thư mục plugin): các bộ cài chạy nó cho AI Lead và cho các công cụ
# tìm thấy trên máy, nên gói không có bộ cài riêng cho chúng
chmod +x "$SETUP/ai-worker/connectors/install.sh" "$SETUP/ai-worker/connectors/ai-worker-hook.sh"
cp "$ROOT/packaging/ask-name.ps1" "$ROOT/packaging/find-tools.ps1" "$ROOT/packaging/install-steps.ps1" "$ROOT/packaging/install-window.ps1" \
  "$ROOT/packaging/ask-install.sh" "$ROOT/packaging/install-steps.sh" "$ROOT/packaging/install-cursor.sh" "$ROOT/packaging/merge-mcp.js" \
  "$ROOT/packaging/lang.sh" "$ROOT/packaging/lang.ps1" \
  "$ROOT/packaging/install-desktop.sh" "$ROOT/packaging/install-desktop.ps1" \
  "$ROOT/packaging/helpers.sh" "$ROOT/packaging/helpers.ps1" "$ROOT/packaging/after-install.ps1" \
  "$ROOT/packaging/check-network.sh" "$ROOT/packaging/check-network.ps1" "$SETUP/"
# The coding tools (Node.js and two MCP servers for the AI Lead): the last step of every install, unless company.json says "devTools": false
# Công cụ lập trình (Node.js và hai máy chủ MCP cho AI Lead): bước cuối của mọi lần cài, trừ khi company.json ghi "devTools": false
cp "$ROOT/packaging/install-deps.sh" "$ROOT/packaging/install-deps.ps1" "$SETUP/"
# The setup window on Ubuntu (Python 3 + GTK 3), and the Vietnamese words of all three setup windows (Mac, Windows, Ubuntu), so they
# say the same words; the Mac app takes its own copy (macos-installer/build.sh)
# Cửa sổ cài trên Ubuntu (Python 3 + GTK 3), và chữ tiếng Việt của cả ba cửa sổ cài (Mac, Windows, Ubuntu), để chúng nói cùng một lời;
# app Mac lấy bản của riêng nó (macos-installer/build.sh)
cp "$ROOT/packaging/linux-installer/setup-window.py" "$SETUP/"
cp "$ROOT/packaging/setup-strings.vi.json" "$SETUP/"
# The installer window's own icon on Windows
# Biểu tượng của cửa sổ cài trên Windows
cp "$ROOT/server/menubar/windows-app/app.ico" "$SETUP/ai-worker.ico"
# The setup window on Windows: the shell pinned in setup-shell-lock.json (AIW_SETUP_SHELL_WINDOWS names one built here; "none" leaves it
# out), its pages and the version it shows. Without it INSTALL-Windows.bat opens the older window, install-window.ps1.
# Cửa sổ cài trên Windows: vỏ ghim trong setup-shell-lock.json (AIW_SETUP_SHELL_WINDOWS chỉ một bản dựng tại máy; "none" thì bỏ ra),
# các trang của nó và phiên bản nó hiện. Không có nó thì INSTALL-Windows.bat mở cửa sổ cũ, install-window.ps1.
WIN_SHELL="${AIW_SETUP_SHELL_WINDOWS:-}"
if [ -z "$WIN_SHELL" ]; then
  if bash "$ROOT/packaging/fetch-setup-shell.sh" windows-x64 "$SETUP/ai-worker-setup.exe"; then
    WIN_SHELL="$SETUP/ai-worker-setup.exe"
  else
    rc=$?
    if [ "$rc" != 3 ]; then echo "The Windows setup window could not be fetched (code $rc)." >&2; exit 1; fi
    echo "Note: setup-shell-lock.json pins no shell: the Windows package keeps only its older setup window." >&2
    WIN_SHELL=none
  fi
elif [ "$WIN_SHELL" != none ]; then
  cp "$WIN_SHELL" "$SETUP/ai-worker-setup.exe"
fi
# The same window for Ubuntu, both chips, for the .deb only (kept out of the zip, like the Ubuntu Viewer): the shells the lock file pins,
# or none with AIW_SETUP_SHELL_LINUX=none. Without them the .deb opens the older GTK window.
# Cùng cửa sổ đó cho Ubuntu, cả hai loại chip, chỉ cho gói .deb (để ngoài zip, như Viewer Ubuntu): các vỏ mà file khoá ghim, hoặc không
# có khi đặt AIW_SETUP_SHELL_LINUX=none. Thiếu chúng thì gói .deb mở cửa sổ GTK cũ.
SHELL_LINUX=""
if [ "${AIW_SETUP_SHELL_LINUX:-}" != none ]; then
  SHELL_LINUX="$TMP/shell-linux"
  mkdir -p "$SHELL_LINUX"
  for chip in amd64 arm64; do
    rc=0
    bash "$ROOT/packaging/fetch-setup-shell.sh" "linux-$chip" "$SHELL_LINUX/ai-worker-setup-linux-$chip" >&2 || rc=$?
    if [ "$rc" = 3 ]; then
      echo "Note: setup-shell-lock.json pins no shell for linux-$chip: the Ubuntu package keeps the GTK window there." >&2
    elif [ "$rc" != 0 ]; then
      echo "The Ubuntu setup window ($chip) could not be fetched (code $rc)." >&2; exit 1
    fi
  done
  [ -n "$(ls -A "$SHELL_LINUX")" ] || { rm -rf "$SHELL_LINUX"; SHELL_LINUX=""; }
fi
if [ "$WIN_SHELL" != none ] || [ -n "$SHELL_LINUX" ]; then
  mkdir -p "$SETUP/ui"
  cp "$ROOT/packaging/setup-ui/index.html" "$ROOT/packaging/setup-ui/style.css" "$ROOT/packaging/setup-ui/logic.js" \
    "$ROOT/packaging/setup-ui/app.js" "$ROOT/packaging/setup-strings.vi.json" "$SETUP/ui/"
  printf '%s\n' "$VERSION" > "$SETUP/version"
fi
chmod +x "$PKG/INSTALL-Mac.command" "$PKG/INSTALL-Linux.sh" "$SETUP/ask-install.sh" "$SETUP/install-steps.sh"

if [ -n "$1" ]; then
  python3 -c '
import json, sys
c = json.load(open(sys.argv[1]))["sharing"]
if "<" in json.dumps(c, ensure_ascii=False): sys.exit(11)
if not (c.get("webhook") or c.get("folders")): sys.exit(12)
if c.get("viewCode"): sys.exit(13)
' "$1" || {
    RC=$?
    case $RC in
      11)
        say "A <...> placeholder is still not filled in $1" "còn chỗ <...> chưa điền trong $1" >&2 ;;
      12)
        say "A webhook (or folders) is needed" "cần webhook (hoặc folders)" >&2 ;;
      13)
        say "Do not put viewCode in the staff package" "không đưa viewCode vào gói nhân viên" >&2 ;;
    esac
    exit 1
  }
  cp "$1" "$SETUP/ai-worker/web/company.json"
  # When the installer sees this file it asks for the name (the email comes from the account signed in to Claude)
  # File cài thấy file này thì hỏi tên (email tự lấy từ tài khoản đang đăng nhập Claude)
  echo "Team package: the team board is on." > "$SETUP/ASK-NAME"
  # "locate": true: the Mac installers set up the location app. The app is copied as built (ditto keeps its signature): signing it again
  # would make it a new app to macOS, and every computer would be asked for the permission again. Not built yet: skipped, not an error.
  # "locate": true: bộ cài Mac cài app định vị. App được chép nguyên như đã dựng (ditto giữ chữ ký): ký lại thì macOS coi là app
  # mới và mọi máy bị xin quyền lại. Chưa dựng thì bỏ qua, không báo lỗi.
  LOCATE_APP=$(ls -d "$ROOT/packaging/locate-mac/build/"*.app 2>/dev/null | head -1)
  if grep -q '"locate"[[:space:]]*:[[:space:]]*true' "$1"; then
    if [ -n "$LOCATE_APP" ] && command -v ditto >/dev/null 2>&1; then
      mkdir -p "$SETUP/locate"
      ditto "$LOCATE_APP" "$SETUP/locate/$(basename "$LOCATE_APP")"
    else
      say "Note: \"locate\" is on but packaging/locate-mac/build/ has no app (bash packaging/locate-mac/build-locate.sh on a Mac); the package skips it" "Lưu ý: \"locate\" đang bật nhưng packaging/locate-mac/build/ chưa có app (bash packaging/locate-mac/build-locate.sh trên Mac); gói bỏ qua phần này" >&2
    fi
  fi
  # "menuBar": true: the Mac installers also put the menu bar app in staff mode (Let IT see my screen). It is the managers' app as
  # server/menubar/macos-app/build.sh built it, copied as built (ditto keeps its signature); it must be built for the webhook's address,
  # because the computer's own key works only on that server.
  # "menuBar": true: bộ cài Mac cài thêm app thanh menu ở chế độ nhân viên (Cho IT xem màn hình). Đó chính là app của quản lý do
  # server/menubar/macos-app/build.sh dựng, chép nguyên như đã dựng (ditto giữ chữ ký); app phải dựng cho đúng địa chỉ webhook, vì khoá
  # riêng của máy chỉ dùng được trên máy chủ đó.
  if grep -q '"menuBar"[[:space:]]*:[[:space:]]*true' "$1"; then
    MENUBAR_APP=$(ls -d "$ROOT/server/menubar/macos-app/dist/"*.app 2>/dev/null | head -1)
    if [ -z "$MENUBAR_APP" ] || ! command -v ditto >/dev/null 2>&1; then
      say "Note: \"menuBar\" is on but server/menubar/macos-app/dist/ has no app (bash server/menubar/macos-app/build.sh <address> on a Mac); the package skips it" "Lưu ý: \"menuBar\" đang bật nhưng server/menubar/macos-app/dist/ chưa có app (bash server/menubar/macos-app/build.sh <địa-chỉ> trên Mac); gói bỏ qua phần này" >&2
    elif ! python3 -c '
import json, sys
a = json.load(open(sys.argv[1]))["server"].rstrip("/")
b = json.load(open(sys.argv[2]))["sharing"].get("webhook", "").rstrip("/")
sys.exit(0 if a and a == b else 1)
' "$MENUBAR_APP/Contents/Resources/config.json" "$1"; then
      say "Note: the menu bar app in server/menubar/macos-app/dist/ was built for another address than the webhook in $1; the package skips it" "Lưu ý: app thanh menu trong server/menubar/macos-app/dist/ dựng cho địa chỉ khác với webhook trong $1; gói bỏ qua phần này" >&2
    else
      mkdir -p "$SETUP/menubar"
      ditto "$MENUBAR_APP" "$SETUP/menubar/$(basename "$MENUBAR_APP")"
    fi
    # Ubuntu: the same app files the managers' .deb carries (server/board/packages.py), in setup/menubar-linux/, with a config.json that
    # names the webhook's address. The Ubuntu installer copies them into the person's own folder, so no admin password is needed. Its
    # updates are checked with the release key's public half (server/menubar/update-signers, else the SIGNERS file above); without it the
    # app still runs, it just does not update itself.
    # Ubuntu: đúng các file app mà gói .deb của quản lý mang (server/board/packages.py), trong setup/menubar-linux/, kèm config.json ghi
    # địa chỉ webhook. Bộ cài Ubuntu chép chúng vào thư mục riêng của người dùng, nên không cần mật khẩu quản trị. Bản cập nhật của nó
    # được kiểm bằng nửa công khai của khoá phát hành (server/menubar/update-signers, không có thì file SIGNERS ở trên); thiếu thì app
    # vẫn chạy, chỉ không tự cập nhật.
    MB_LINUX="$SETUP/menubar-linux"
    MB_FROM="$ROOT/server/menubar"
    if [ -f "$MB_FROM/ai-worker-indicator.py" ] && [ -f "$MB_FROM/ai-worker.1m.py" ] && [ -f "$MB_FROM/vi.json" ] && [ -f "$MB_FROM/update-helper.py" ] &&
      python3 -c '
import json, sys
c = json.load(open(sys.argv[1]))
url = c["sharing"].get("webhook", "").rstrip("/")
if not url.startswith("https://"): sys.exit(1)
json.dump({"server": url, "lang": "auto", "name": "AI Worker", "version": json.load(open(sys.argv[2]))["linux"]}, open(sys.argv[3], "w"))
' "$1" "$MB_FROM/app-versions.json" "$TMP/menubar-linux.json"; then
      mkdir -p "$MB_LINUX/icons"
      cp "$MB_FROM/ai-worker-indicator.py" "$MB_FROM/ai-worker.1m.py" "$MB_FROM/vi.json" "$MB_LINUX/"
      cp "$MB_FROM/update-helper.py" "$MB_LINUX/update-helper"
      mv "$TMP/menubar-linux.json" "$MB_LINUX/config.json"
      cp "$MB_FROM/icons/generic-black.png" "$MB_LINUX/icons/icon-black.png"
      cp "$MB_FROM/icons/generic-white.png" "$MB_LINUX/icons/icon-white.png"
      cp "$MB_FROM/icons/app-icon.png" "$MB_LINUX/app-icon.png"
      if grep -qE '^[[:space:]]*ai-worker[[:space:]]+ssh-' "$MB_FROM/update-signers" 2>/dev/null; then
        grep -E '^[[:space:]]*ai-worker[[:space:]]+ssh-' "$MB_FROM/update-signers" > "$MB_LINUX/update-signers"
      elif grep -qE '^[[:space:]]*ai-worker[[:space:]]+ssh-' "$SIGNERS" 2>/dev/null; then
        grep -E '^[[:space:]]*ai-worker[[:space:]]+ssh-' "$SIGNERS" > "$MB_LINUX/update-signers"
      fi
      # the same launcher as the .deb's /usr/bin/ai-worker-menubar, next to the app: on Wayland the small window goes through XWayland
      # cùng chương trình mở như /usr/bin/ai-worker-menubar của gói .deb, cạnh app: trên Wayland khung nhỏ đi qua XWayland
      printf '%s\n' '#!/bin/sh' \
        'if [ "$XDG_SESSION_TYPE" = wayland ] && [ -n "$DISPLAY" ]; then export GDK_BACKEND=x11; fi' \
        'exec /usr/bin/python3 "$(dirname "$0")/ai-worker-indicator.py" "$@"' > "$MB_LINUX/ai-worker-menubar"
      chmod 755 "$MB_LINUX/ai-worker-menubar" "$MB_LINUX/ai-worker-indicator.py" "$MB_LINUX/update-helper"
    else
      rm -f "$TMP/menubar-linux.json"
      say "Note: \"menuBar\" is on but the Ubuntu menu bar files or an https webhook are missing; the Ubuntu package skips the menu bar app" "Lưu ý: \"menuBar\" đang bật nhưng thiếu file thanh menu Ubuntu hoặc webhook https; gói Ubuntu bỏ qua app thanh menu" >&2
    fi
  fi
  # "viewer": {"server": "host[:port]", "key": "<public key of the ID server>"}: the Mac installers also set up AI Worker Viewer, so an
  # admin can help on the computer once the person accepts (staff computers can only be controlled). The part is built here from the
  # Viewer app as built: VIEWER_APP_ARM64 / VIEWER_APP_X64 name one for each kind of Mac, else the build packaging/viewer-lock.json pins
  # is fetched and checked. It asks for the Mac's admin password once during the install. Nothing to build from: skipped, not an error.
  # "viewer": {"server": "host[:port]", "key": "<khoá công khai của máy chủ ID>"}: bộ cài Mac cài thêm AI Worker Viewer, để quản trị
  # hỗ trợ được trên máy khi người dùng chấp nhận (máy nhân viên chỉ bị điều khiển). Phần này dựng ở đây từ app Viewer nguyên như đã
  # dựng: VIEWER_APP_ARM64 / VIEWER_APP_X64 trỏ tới app cho từng loại Mac, không có thì tải và kiểm bản packaging/viewer-lock.json ghim.
  # Lúc cài nó hỏi mật khẩu quản trị máy một lần. Không có gì để dựng thì bỏ qua, không báo lỗi.
  VIEWER_SETTINGS=$(python3 -c '
import json, re, sys
v = json.load(open(sys.argv[1])).get("viewer") or {}
s, k = str(v.get("server", "")), str(v.get("key", ""))
if re.fullmatch(r"[A-Za-z0-9.\-]{1,253}(:[0-9]{1,5})?", s) and re.fullmatch(r"[A-Za-z0-9+/]{43}=", k): print(s, k)
' "$1")
  if [ -n "$VIEWER_SETTINGS" ] && command -v pkgbuild >/dev/null 2>&1; then
    VIEWER_TMP=$(mktemp -d)
    for VIEWER_ARCH in arm64 x86_64; do
      case "$VIEWER_ARCH" in arm64) VIEWER_SRC="${VIEWER_APP_ARM64:-}"; VIEWER_PIN=mac-arm64 ;; *) VIEWER_SRC="${VIEWER_APP_X64:-}"; VIEWER_PIN=mac-x64 ;; esac
      if [ -z "$VIEWER_SRC" ] && bash "$ROOT/packaging/fetch-viewer.sh" "$VIEWER_PIN" "$VIEWER_TMP/$VIEWER_ARCH.dmg" 2>/dev/null; then
        mkdir -p "$VIEWER_TMP/mnt-$VIEWER_ARCH"
        if hdiutil attach -quiet -nobrowse -readonly -mountpoint "$VIEWER_TMP/mnt-$VIEWER_ARCH" "$VIEWER_TMP/$VIEWER_ARCH.dmg"; then
          ditto "$VIEWER_TMP/mnt-$VIEWER_ARCH/AIWorkerViewer.app" "$VIEWER_TMP/$VIEWER_ARCH/AIWorkerViewer.app" && VIEWER_SRC="$VIEWER_TMP/$VIEWER_ARCH/AIWorkerViewer.app"
          hdiutil detach -quiet "$VIEWER_TMP/mnt-$VIEWER_ARCH" || true
        fi
      fi
      if [ -n "$VIEWER_SRC" ]; then
        VIEWER_SERVER="${VIEWER_SETTINGS% *}" VIEWER_KEY="${VIEWER_SETTINGS#* }" \
          bash "$ROOT/packaging/viewer/build-mac-pkg.sh" staff "$VIEWER_SRC" "$SETUP/viewer/AI-Worker-Viewer-$VIEWER_ARCH.pkg"
      else
        say "Note: \"viewer\" is set but there is no AI Worker Viewer for $VIEWER_ARCH Macs (VIEWER_APP_ARM64 / VIEWER_APP_X64, or a pin in packaging/viewer-lock.json); the package skips it" "Lưu ý: đã đặt \"viewer\" nhưng chưa có AI Worker Viewer cho Mac $VIEWER_ARCH (VIEWER_APP_ARM64 / VIEWER_APP_X64, hoặc bản ghim trong packaging/viewer-lock.json); gói bỏ qua phần này" >&2
      fi
    done
    rm -rf "$VIEWER_TMP"
    [ -d "$SETUP/viewer" ] && cp "$ROOT/packaging/viewer/uninstall-mac.sh" "$SETUP/viewer/"
  fi
  # The Ubuntu part of the Viewer, for the .deb only: the package packaging/viewer-lock.json pins (linux-deb) or VIEWER_DEB_AMD64 for a
  # local build, the role file (staff) and install-linux.sh. The setup window installs it with the computer's password; x86_64 only.
  # Phần Viewer cho Ubuntu, chỉ cho gói .deb: gói packaging/viewer-lock.json ghim (linux-deb) hoặc VIEWER_DEB_AMD64 khi dựng thử, file
  # vai trò (staff) và install-linux.sh. Cửa sổ thiết lập cài nó bằng mật khẩu máy; chỉ x86_64.
  if [ -n "$VIEWER_SETTINGS" ]; then
    VIEWER_LINUX="$TMP/viewer-linux"
    mkdir -p "$VIEWER_LINUX"
    if { [ -n "${VIEWER_DEB_AMD64:-}" ] && cp "$VIEWER_DEB_AMD64" "$VIEWER_LINUX/ai-worker-viewer-amd64.deb"; } ||
       { [ -z "${VIEWER_DEB_AMD64:-}" ] && bash "$ROOT/packaging/fetch-viewer.sh" linux-deb "$VIEWER_LINUX/ai-worker-viewer-amd64.deb" 2>/dev/null; }; then
      printf '{"role":"staff","server":"%s","key":"%s"}\n' "${VIEWER_SETTINGS% *}" "${VIEWER_SETTINGS#* }" > "$VIEWER_LINUX/ai-worker-viewer.json"
      cp "$ROOT/packaging/viewer/install-linux.sh" "$VIEWER_LINUX/"
    else
      rm -rf "$VIEWER_LINUX"; VIEWER_LINUX=""
      say "Note: \"viewer\" is set but there is no AI Worker Viewer for Ubuntu (VIEWER_DEB_AMD64, or a linux-deb pin in packaging/viewer-lock.json); the Ubuntu package skips it" "Lưu ý: đã đặt \"viewer\" nhưng chưa có AI Worker Viewer cho Ubuntu (VIEWER_DEB_AMD64, hoặc bản ghim linux-deb trong packaging/viewer-lock.json); gói Ubuntu bỏ qua phần này" >&2
    fi
  fi
  NAME="$NAME"; SUFFIX="-company"
fi
# Windows needs CRLF for .bat files
# Windows cần CRLF cho file .bat
perl -pi -e 's/\r?\n/\r\n/' "$PKG/INSTALL-Windows.bat" "$PKG/UNINSTALL-Windows.bat" "$SETUP/uninstall.cmd" "$SETUP/install-deps.ps1" "$SETUP/ask-name.ps1" "$SETUP/find-tools.ps1" "$SETUP/install-steps.ps1" "$SETUP/install-window.ps1" "$SETUP/install-desktop.ps1" "$SETUP/helpers.ps1" "$SETUP/after-install.ps1" "$SETUP/lang.ps1" "$SETUP/check-network.ps1"
# PowerShell 5 (built into Windows) reads Vietnamese in a .ps1 correctly only when the file has a UTF-8 BOM
# PowerShell 5 (có sẵn trên Windows) chỉ đọc đúng tiếng Việt trong .ps1 khi file có BOM UTF-8
for f in ask-name find-tools install-steps install-window install-desktop helpers after-install lang check-network install-deps; do
  printf '\357\273\277' | cat - "$SETUP/$f.ps1" > "$SETUP/$f.tmp" && mv "$SETUP/$f.tmp" "$SETUP/$f.ps1"
done

# The Mac installer with a window (packaging/macos-installer/), next to INSTALL-Mac.command and also as a .dmg in dist/.
# It needs swiftc, so it is built only on a Mac; elsewhere (Linux CI) the package keeps only the Terminal installer. AI_WORKER_NO_MAC_APP=1 skips it.
# Bộ cài có cửa sổ cho Mac (packaging/macos-installer/), cạnh INSTALL-Mac.command và thêm một file .dmg trong dist/.
# Nó cần swiftc nên chỉ dựng trên máy Mac; nơi khác (CI Linux) gói chỉ có bộ cài Terminal. AI_WORKER_NO_MAC_APP=1 bỏ qua bước này.
if [ "$(uname -s)" = Darwin ] && command -v swiftc >/dev/null 2>&1 && [ -z "${AI_WORKER_NO_MAC_APP:-}" ]; then
  bash "$ROOT/packaging/macos-installer/build.sh" "$SETUP" "$PKG" "$OUT_DIR/$NAME-$VERSION${SUFFIX:-}-Mac.dmg" >&2 || exit 1
else
  say "Note: the Mac installer app is built only on a Mac with swiftc; this package has INSTALL-Mac.command only" "Lưu ý: app cài cho Mac chỉ dựng trên máy Mac có swiftc; gói này chỉ có INSTALL-Mac.command" >&2
fi

# The Ubuntu installer as one .deb in dist/: the same setup/ folder in /opt/ai-worker, with the menu entry "Finish AI Worker setup"
# Bộ cài Ubuntu dạng một file .deb trong dist/: cùng thư mục setup/ đặt trong /opt/ai-worker, kèm mục menu "Finish AI Worker setup"
python3 "$ROOT/packaging/build-plugin-deb.py" "$SETUP" "$PKG/INSTALL-Linux.sh" "$OUT_DIR/$NAME-$VERSION${SUFFIX:-}-Ubuntu.deb" ${VIEWER_LINUX:+"$VIEWER_LINUX"} ${SHELL_LINUX:+--shell "$SHELL_LINUX"} >&2 || exit 1

ZIP="$OUT_DIR/$NAME-$VERSION${SUFFIX:-}.zip"
rm -f "$ZIP"
(cd "$TMP" && zip -qr -X "$ZIP" "$NAME")
rm -rf "$TMP"
echo "$ZIP"
