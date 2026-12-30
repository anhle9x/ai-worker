"""Install packages built on request: TV, menu bar for Mac, Windows (.msi, .zip) and Ubuntu (.deb).
Gói cài dựng khi được yêu cầu: TV, thanh menu cho Mac, Windows (.msi, .zip) và Ubuntu (.deb)."""

import base64
import hashlib
import io
import json
import os
import re
import tarfile
import zipfile
from typing import Optional

from board import lang
from board.settings import SERVER_DIR

# only digits are accepted; at 6 digits it submits by itself, no button needed
# File for the computer plugged into the TV: it holds only the board address, no code or key. The Windows version is plain ASCII so cmd's code page is no problem.
# The Windows version copies itself into the startup folder with type, not copy: the new file does not carry the "downloaded from the internet" mark, so it is not asked about again at startup.
# chỉ nhận chữ số; đủ 6 số thì tự gửi, không cần bấm nút
# File cho máy tính cắm TV: chỉ chứa địa chỉ bảng, không có mã hay khoá. Bản Windows chỉ dùng ký tự ASCII để khỏi vướng bảng mã của cmd.
# Bản Windows chép mình vào thư mục khởi động bằng type, không dùng copy: file mới không mang dấu "tải từ mạng", nên bật máy không bị hỏi lại.
TV_INSTALL_WINDOWS = r"""@echo off
setlocal
set "BOARD_URL=__BOARD_URL__"
set "STARTUP_FILE=%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\AI Worker TV.bat"
if /i "%~f0"=="%STARTUP_FILE%" goto open
echo AI Worker wall screen
echo.
echo   1. Open full screen every time this computer starts
echo   2. Remove it, stop opening
choice /c 12 /m "Choose"
if errorlevel 2 goto remove
type "%~f0" > "%STARTUP_FILE%"
if errorlevel 1 goto copyerror
echo Installed. It opens every time the computer starts. Exit full screen: Alt+F4.
goto open
:remove
del "%STARTUP_FILE%" >nul 2>&1
echo Removed. It will not open at startup any more.
pause
exit /b 0
:copyerror
echo Could not write to the Startup folder.
pause
exit /b 1
:open
set "CHROME=%ProgramFiles%\Google\Chrome\Application\chrome.exe"
if not exist "%CHROME%" set "CHROME=%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe"
if not exist "%CHROME%" set "CHROME=%LOCALAPPDATA%\Google\Chrome\Application\chrome.exe"
if exist "%CHROME%" goto run
echo Google Chrome is not installed on this computer. Install Chrome, then run this file again.
pause
exit /b 1
:run
start "" "%CHROME%" --kiosk --no-first-run --user-data-dir="%LOCALAPPDATA%\AI-Worker-TV" "%BOARD_URL%"
exit /b 0
""".replace("\n", "\r\n")

TV_INSTALL_MAC = r"""#!/bin/bash
BOARD_URL="__BOARD_URL__"
PLIST="$HOME/Library/LaunchAgents/com.ai-worker.tv.plist"
if ! [ -d "/Applications/Google Chrome.app" ] && ! [ -d "$HOME/Applications/Google Chrome.app" ]; then
  echo "Google Chrome is not installed on this computer. Install Chrome, then run this file again."
  read -r -p "Press Enter to close " _
  exit 1
fi
echo "AI Worker wall screen"
echo
echo "  1. Open full screen every time you log in to this computer"
echo "  2. Remove it, stop opening"
echo
read -r -p "Choose 1 or 2: " CHOICE
launchctl unload "$PLIST" 2>/dev/null
if [ "$CHOICE" = 2 ]; then
  rm -f "$PLIST"
  echo "Removed."
  read -r -p "Press Enter to close " _
  exit 0
fi
[ "$CHOICE" = 1 ] || { echo "Nothing chosen, nothing changed."; exit 1; }
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>com.ai-worker.tv</string>
<key>RunAtLoad</key><true/>
<key>ProgramArguments</key><array>
<string>/usr/bin/open</string><string>-na</string><string>Google Chrome</string><string>--args</string>
<string>--kiosk</string><string>--no-first-run</string><string>--user-data-dir=$HOME/AI-Worker-TV</string><string>$BOARD_URL</string>
</array>
</dict></plist>
EOF
launchctl load "$PLIST"
echo "Installed and opening now. Exit full screen: Cmd+Q."
"""


def tv_mac_zip(board_url: str) -> bytes:
    """A zip to keep the run permission of the .command file; a file downloaded directly cannot be double-clicked on macOS.
    Zip để giữ quyền chạy của file .command; tải thẳng file thì macOS không cho bấm đúp."""
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        info = zipfile.ZipInfo("AI-Worker-TV.command", date_time=(2026, 1, 1, 0, 0, 0))
        info.external_attr = 0o100755 << 16
        info.compress_type = zipfile.ZIP_DEFLATED
        z.writestr(info, TV_INSTALL_MAC.replace("__BOARD_URL__", board_url))
    return out.getvalue()


MENUBAR_DIR = os.path.join(SERVER_DIR, "menubar")
# the company's own logo for the menu bar (icon-black.png, icon-white.png); unset means the logo shipped in menubar/icons
# logo riêng của công ty cho thanh menu (icon-black.png, icon-white.png); không đặt thì dùng logo trong menubar/icons
MENUBAR_ICON_DIR = os.environ.get("MENUBAR_ICON_DIR", "")
# the macOS app built for this server by menubar/macos-app/build.sh (a .zip); set, the Mac download gives the app instead of the SwiftBar installer
# app macOS đã đóng gói cho máy chủ này bằng menubar/macos-app/build.sh (file .zip); có đặt thì nút tải cho Mac trả app thay cho gói SwiftBar
# build.sh also leaves the same app as a .dmg next to the .zip; when it is there, Admin offers it too
# build.sh còn để cùng app dạng .dmg cạnh file .zip; có file đó thì trang Quản trị cho tải thêm
MENUBAR_MAC_APP = os.environ.get("MENUBAR_MAC_APP", "")


# the manager browser extension zipped by packaging/build-extension.sh; when it is there, Admin offers it
# tiện ích trình duyệt cho quản lý do packaging/build-extension.sh nén; có file đó thì trang Quản trị cho tải
def menubar_extension() -> str:
    """The extension zip in menubar/, or '' when there is none.
    File zip tiện ích trong menubar/, hoặc '' khi không có."""
    path = os.path.join(MENUBAR_DIR, "AI-Worker-extension.zip")
    return path if os.path.isfile(path) else ""


# the admin tunnel for macOS built by packaging/tunnel/build-pkg.sh; when it is there, Admin offers it next to the menu bar app
# đường hầm quản trị cho macOS do packaging/tunnel/build-pkg.sh đóng gói; có file đó thì trang Quản trị cho tải cạnh app thanh menu
def menubar_tunnel_pkg() -> str:
    """The tunnel .pkg in menubar/, or '' when there is none.
    File .pkg đường hầm trong menubar/, hoặc '' khi không có."""
    path = os.path.join(MENUBAR_DIR, "AI-Worker-tunnel.pkg")
    return path if os.path.isfile(path) else ""


def menubar_tunnel_deb(arch: str) -> str:
    """The Ubuntu Tunnel .deb for amd64 or arm64 in menubar/ (packaging/tunnel/build-deb.py), or '' when there is none.
    Gói .deb Tunnel cho Ubuntu amd64 hay arm64 trong menubar/ (packaging/tunnel/build-deb.py), hoặc '' khi không có."""
    path = os.path.join(MENUBAR_DIR, "ai-worker-tunnel_%s.deb" % arch) if arch in ("amd64", "arm64") else ""
    return path if path and os.path.isfile(path) else ""


def menubar_mac_pkg() -> str:
    """The installer with the menu bar app and Tunnel together (AI-Worker.pkg from packaging/tunnel/build-pkg.sh, copied next to MENUBAR_MAC_APP),
    or '' when there is none. Admins and managers install it in one go; staff computers never get it.
    Bộ cài gồm cả app thanh menu lẫn Tunnel (AI-Worker.pkg do packaging/tunnel/build-pkg.sh dựng, chép vào cạnh MENUBAR_MAC_APP), hoặc '' khi không có.
    Quản trị và quản lý cài một lần là xong; máy nhân viên không bao giờ nhận gói này."""
    # AI-Worker.pkg since 0.67.0; the old name is still read so a server keeps offering it until the new file is copied in
    # AI-Worker.pkg từ 0.67.0; tên cũ vẫn được đọc để máy chủ vẫn phát cho tới khi chép file mới vào
    if not MENUBAR_MAC_APP.endswith(".zip"):
        return ""
    for pkg in (os.path.join(os.path.dirname(MENUBAR_MAC_APP), "AI-Worker.pkg"), re.sub(r"\.zip$", ".pkg", MENUBAR_MAC_APP)):
        if os.path.isfile(pkg):
            return pkg
    return ""


def menubar_mac_dmg() -> str:
    """The .dmg build.sh made next to MENUBAR_MAC_APP, or '' when there is none.
    File .dmg build.sh tạo cạnh MENUBAR_MAC_APP, hoặc '' khi không có."""
    dmg = re.sub(r"\.zip$", ".dmg", MENUBAR_MAC_APP) if MENUBAR_MAC_APP.endswith(".zip") else ""
    return dmg if dmg and os.path.isfile(dmg) else ""


# AI Worker.msi (built on GitHub's Windows from menubar/windows-app, fetched by fetch-msi.sh) carries this placeholder in its SERVER property;
# the server replaces it with its own address padded with spaces, so one package serves every server.
# AI Worker.msi (dựng trên Windows của GitHub từ menubar/windows-app, lấy về bằng fetch-msi.sh) mang chuỗi giữ chỗ này ở thuộc tính SERVER;
# máy chủ thay bằng địa chỉ của nó, đệm dấu cách, nên một gói dùng được cho mọi máy chủ.
MSI_PLACEHOLDER = b"AIWORKER-SERVER-0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWX"


def menubar_msi(board_url: str):
    """The .msi with this server's address filled in; None without a package, with an odd or too long address, or a placeholder not found exactly once.
    Gói .msi đã điền địa chỉ máy chủ này; None khi không có gói, địa chỉ lạ hay quá dài, hoặc chuỗi giữ chỗ không đúng một lần."""
    # the board address comes with a trailing slash; the app adds its own paths
    # địa chỉ bảng có dấu / ở cuối; app tự thêm đường dẫn của nó
    board_url = board_url.rstrip("/")
    path = os.path.join(MENUBAR_DIR, "AI-Worker.msi")
    if not os.path.isfile(path) or not re.fullmatch(r"https?://[A-Za-z0-9.:\[\]-]+", board_url) or len(board_url) > len(MSI_PLACEHOLDER):
        return None
    with open(path, "rb") as f:
        package = f.read()
    if package.count(MSI_PLACEHOLDER) != 1:
        return None
    return package.replace(MSI_PLACEHOLDER, board_url.encode("ascii").ljust(len(MSI_PLACEHOLDER)))


# The plugin installer for staff computers on Windows (packaging/windows-msi, built by GitHub, fetched by packaging/windows-msi/fetch-msi.sh).
# Unlike the menu bar app it carries the send code, so only an admin downloads it, and it is never kept in git.
# Gói cài plugin cho máy nhân viên Windows (packaging/windows-msi, GitHub dựng, lấy về bằng packaging/windows-msi/fetch-msi.sh).
# Khác app thanh menu, gói này mang mã gửi, nên chỉ quản trị được tải, và không bao giờ nằm trong git.
PLUGIN_MSI_NAME = "AI-Worker-Plugin.msi"
# the same text as $placeholder in packaging/windows-msi/build-msi.ps1: 2048 characters, filled with base64 text padded with spaces
# đúng chữ $placeholder trong packaging/windows-msi/build-msi.ps1: 2048 ký tự, được điền chữ base64 đệm dấu cách
PLUGIN_MSI_PLACEHOLDER = b"AIWORKER-COMPANY-" + b"0" * 2031


# The staff installers for Mac and Ubuntu (packaging/build.sh with packaging/company.json): the board address and the send code are
# already inside, written at build time. Copied here under these names after a release; never kept in git, admins only.
# Bộ cài nhân viên cho Mac và Ubuntu (packaging/build.sh với packaging/company.json): địa chỉ bảng và mã gửi đã nằm sẵn bên trong, ghi
# lúc dựng. Chép vào đây dưới các tên này sau mỗi lần phát hành; không bao giờ nằm trong git, chỉ quản trị được tải.
PLUGIN_STAFF_FILES = {"mac": ("AI-Worker-Plugin.dmg", "application/x-apple-diskimage"),
                      "ubuntu": ("AI-Worker-Plugin.deb", "application/vnd.debian.binary-package")}


def plugin_staff_file(system: str) -> str:
    """The path of the staff installer for 'mac' or 'ubuntu', or '' when the server has none.
    Đường dẫn bộ cài nhân viên cho 'mac' hay 'ubuntu', hoặc '' khi máy chủ không có."""
    name = PLUGIN_STAFF_FILES.get(system, ("",))[0]
    path = os.path.join(MENUBAR_DIR, name) if name else ""
    return path if path and os.path.isfile(path) else ""


def plugin_msi_available() -> bool:
    """Whether the server holds the plugin .msi, for the button on the Admin page.
    Máy chủ có gói .msi plugin không, cho nút ở trang Quản trị."""
    return os.path.isfile(os.path.join(MENUBAR_DIR, PLUGIN_MSI_NAME))


def release_signers(releases_dir: str) -> str:
    """The update signing keys inside the newest release (packaging/release.sh puts them there), or '' with no release.
    The installed plugin needs them to accept /update; they are public keys, not secrets.
    Khoá ký bản cập nhật trong bản phát hành mới nhất (packaging/release.sh đưa vào), hoặc '' khi chưa phát hành.
    Plugin đã cài cần chúng để nhận /update; đây là khoá công khai, không phải bí mật."""
    try:
        with open(os.path.join(releases_dir, "latest.json"), encoding="utf-8") as f:
            name = json.load(f).get("name", "")
        if not re.fullmatch(r"ai-worker-[0-9.]+\.zip", name):
            return ""
        with zipfile.ZipFile(os.path.join(releases_dir, name)) as z:
            text = z.read("keys/allowed_signers").decode("utf-8")
    except (OSError, ValueError, KeyError, zipfile.BadZipFile):
        return ""
    return text if re.search(r"(?m)^\s*ai-worker\s+ssh-", text) else ""


def plugin_msi(board_url: str, ingest_key: str, signers: str, viewer: Optional[dict] = None, tunnel: Optional[dict] = None):
    """The plugin .msi with this server's address, the send code and the signing keys filled in; None without a package or a send code,
    with an odd address, settings too long for the placeholder, or a placeholder not found exactly once.
    Gói .msi plugin đã điền địa chỉ máy chủ này, mã gửi và khoá ký; None khi không có gói hay mã gửi,
    địa chỉ lạ, thiết lập dài quá chuỗi giữ chỗ, hoặc chuỗi giữ chỗ không đúng một lần."""
    board_url = board_url.rstrip("/")
    path = os.path.join(MENUBAR_DIR, PLUGIN_MSI_NAME)
    if not ingest_key or not os.path.isfile(path) or not re.fullmatch(r"https?://[A-Za-z0-9.:\[\]-]+", board_url):
        return None
    # the same company.json as packaging/company.example.json; prepare.ps1 on the computer writes it into the plugin folder
    # đúng company.json như packaging/company.example.json; prepare.ps1 trên máy ghi nó vào thư mục plugin
    settings = {"company": {"sharing": {"enabled": True, "webhook": board_url, "ingestKey": ingest_key}}, "signers": signers}
    # AI Worker Viewer: the ID server and its public key, for the remote-control part the setup installs (it asks for the computer's admin rights)
    # AI Worker Viewer: máy chủ ID và khoá công khai, cho phần điều khiển từ xa mà bước cài đặt cài (bước này hỏi quyền quản trị máy)
    if viewer and viewer.get("server") and viewer.get("key"):
        settings["viewer"] = {"server": viewer["server"], "key": viewer["key"]}
    # Tunnel for a staff computer (board/tunnel.py make_staff): its own private key, its address and the server's lines; the setup hands
    # them to the Tunnel service with the computer's admin rights and turns it on (packaging/windows-msi/install-tunnel.ps1)
    # Tunnel cho máy nhân viên (board/tunnel.py make_staff): khoá riêng của máy, địa chỉ và các dòng của máy chủ; bước cài giao chúng
    # cho dịch vụ Tunnel bằng quyền quản trị máy và bật lên (packaging/windows-msi/install-tunnel.ps1)
    if tunnel:
        settings["tunnel"] = {k: tunnel[k] for k in ("privateKey", "address", "serverKey", "endpoint", "allowedIPs", "keepalive")}
    filled = base64.b64encode(json.dumps(settings, separators=(",", ":")).encode("utf-8"))
    if len(filled) > len(PLUGIN_MSI_PLACEHOLDER):
        return None
    with open(path, "rb") as f:
        package = f.read()
    if package.count(PLUGIN_MSI_PLACEHOLDER) != 1:
        return None
    return package.replace(PLUGIN_MSI_PLACEHOLDER, filled.ljust(len(PLUGIN_MSI_PLACEHOLDER)))


# ---- Tunnel for staff Macs and Ubuntu computers ----
# ---- Tunnel cho máy nhân viên Mac và Ubuntu ----

def tunnel_conf(tunnel: dict) -> str:
    """The lines aiw-tunnel serve reads (packaging/tunnel/main.go), from board/tunnel.py make_staff: the computer's private key included.
    Các dòng aiw-tunnel serve đọc (packaging/tunnel/main.go), từ board/tunnel.py make_staff: gồm cả khoá riêng của máy."""
    return ("[Interface]\nPrivateKey = %(privateKey)s\nAddress = %(address)s\n\n[Peer]\nPublicKey = %(serverKey)s\nEndpoint = %(endpoint)s\n"
            "AllowedIPs = %(allowedIPs)s\nPersistentKeepalive = %(keepalive)d\n") % tunnel


# The staff installer for Mac with Tunnel: "Install AI Worker.app" zipped (packaging/macos-installer/build.sh), next to the .dmg. The app
# carries a file of this fixed size at Contents/Resources/setup/tunnel.conf; the server writes one computer's lines into it. The app is
# signed (ad hoc, or with a Developer ID), and the signature holds a hash of each file: the hash of that file in _CodeSignature/CodeResources
# and the hash of CodeResources in the program's signature are swapped for the new ones, so macOS still finds the app intact. The hashes
# have a fixed length, so nothing moves. With a Developer ID signature this no longer holds (the signature itself covers those hashes):
# plugin_mac_zip then returns None.
# Bộ cài nhân viên cho Mac kèm Tunnel: "Install AI Worker.app" nén zip (packaging/macos-installer/build.sh), cạnh file .dmg. App mang
# một file cỡ cố định ở Contents/Resources/setup/tunnel.conf; máy chủ ghi các dòng của một máy vào đó. App có chữ ký (tạm, hay bằng
# Developer ID), và chữ ký giữ dấu băm của từng file: dấu băm của file đó trong _CodeSignature/CodeResources và dấu băm của CodeResources
# trong chữ ký của chương trình được thay bằng dấu mới, nên macOS vẫn thấy app nguyên vẹn. Dấu băm dài cố định, nên không gì xê dịch.
# Với chữ ký Developer ID thì không còn đúng (chính chữ ký phủ lên các dấu băm đó): khi đó plugin_mac_zip trả None.
PLUGIN_MAC_ZIP = "AI-Worker-Plugin-Mac.zip"
MAC_APP = "Install AI Worker.app/Contents/"
MAC_TUNNEL_PLACEHOLDER = b"AIWORKER-TUNNEL-" + b"0" * 1008


def plugin_tunnel_available(system: str) -> bool:
    """Whether the server can make a staff installer with Tunnel for 'windows', 'mac' or 'ubuntu', for the buttons on the Admin page.
    Máy chủ có làm được bộ cài nhân viên kèm Tunnel cho 'windows', 'mac' hay 'ubuntu' không, cho các nút ở trang Quản trị."""
    if system == "windows":
        return plugin_msi_available()
    if system == "mac":
        return os.path.isfile(os.path.join(MENUBAR_DIR, PLUGIN_MAC_ZIP))
    return system == "ubuntu" and bool(plugin_staff_file("ubuntu") and menubar_tunnel_deb("amd64") and menubar_tunnel_deb("arm64"))


def plugin_mac_zip(tunnel: dict):
    """The staff Mac installer with one computer's Tunnel lines written in; None without the zip, or when its signature cannot take them.
    Bộ cài nhân viên Mac có ghi các dòng Tunnel của một máy; None khi không có file zip, hoặc chữ ký của nó không nhận được chúng."""
    path = os.path.join(MENUBAR_DIR, PLUGIN_MAC_ZIP)
    if not os.path.isfile(path):
        return None
    filled = tunnel_conf(tunnel).encode()
    if len(filled) > len(MAC_TUNNEL_PLACEHOLDER):
        return None
    filled = filled.ljust(len(MAC_TUNNEL_PLACEHOLDER), b"\n")
    names = {"conf": MAC_APP + "Resources/setup/tunnel.conf", "seal": MAC_APP + "_CodeSignature/CodeResources",
             "program": MAC_APP + "MacOS/Installer"}
    with zipfile.ZipFile(path) as z:
        entries = [(info, z.read(info)) for info in z.infolist()]
    data = {key: next((d for i, d in entries if i.filename == name), None) for key, name in names.items()}
    if data["conf"] != MAC_TUNNEL_PLACEHOLDER or data["seal"] is None or data["program"] is None:
        return None
    seal, program = data["seal"], data["program"]
    for h in (hashlib.sha1, hashlib.sha256):
        old, new = base64.b64encode(h(MAC_TUNNEL_PLACEHOLDER).digest()), base64.b64encode(h(filled).digest())
        if seal.count(old) != 1:
            return None
        seal = seal.replace(old, new)
    # the program's signature holds the seal's SHA-256, once for each chip (Apple silicon, Intel); a CMS signature (Developer ID) is refused
    # chữ ký của chương trình giữ SHA-256 của tệp niêm phong, một lần cho mỗi loại chip (Apple silicon, Intel); chữ ký CMS (Developer ID) bị từ chối
    old, new = hashlib.sha256(data["seal"]).digest(), hashlib.sha256(seal).digest()
    if program.count(old) < 1 or b"Apple Certification Authority" in program:
        return None
    program = program.replace(old, new)
    swap = {names["conf"]: filled, names["seal"]: seal, names["program"]: program}
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for info, d in entries:
            z.writestr(info, swap.get(info.filename, d))
    return out.getvalue()


# The staff Ubuntu installer with Tunnel: AI-Worker-Plugin.deb with the Tunnel service of the ai-worker-tunnel packages for both chips (the
# right program is picked when it runs) and one computer's lines in /var/lib/ai-worker-tunnel, readable by root only. apt runs postinst as
# root, so Tunnel is on before the finish window opens; prerm tells the board the computer leaves (through Tunnel, POST /ingest/leave),
# then stops it; apt remove takes the key away with the package.
# Bộ cài nhân viên Ubuntu kèm Tunnel: AI-Worker-Plugin.deb thêm dịch vụ Tunnel của các gói ai-worker-tunnel cho cả hai loại chip (chương
# trình đúng loại được chọn lúc chạy) và các dòng của một máy trong /var/lib/ai-worker-tunnel, chỉ root đọc được. apt chạy postinst bằng
# root, nên Tunnel bật trước khi cửa sổ hoàn tất mở; prerm báo bảng máy rời đi (qua Tunnel, POST /ingest/leave), rồi dừng nó; apt remove
# mang khoá đi cùng gói.
TUNNEL_LIB = "usr/lib/ai-worker-tunnel"
TUNNEL_STATE = "var/lib/ai-worker-tunnel"
# Tunnel first: the finish window checks the connection to the board through it. An update this install replaces is forgotten first, so
# its updater never puts back what it found (packaging/tunnel/tunnelupdate.go); the serial stays
# Tunnel trước: cửa sổ hoàn tất kiểm kết nối tới bảng qua nó. Bản cập nhật mà lần cài này thay thế bị quên đi trước, để bộ cập nhật của
# nó không đặt lại thứ nó gặp (packaging/tunnel/tunnelupdate.go); số thứ tự giữ lại
STAFF_TUNNEL_POSTINST = """rm -f /%(s)s/tunnel-update.journal /%(s)s/tunnel-confirmed /%(s)s/tunnel-failed /%(s)s/update/tunnel.go /%(s)s/update/tunnel.manifest /%(s)s/update/tunnel.manifest.sig
systemctl daemon-reload >/dev/null 2>&1 || true
systemctl enable ai-worker-tunnel.service ai-worker-tunnel-update.service >/dev/null 2>&1 || true
systemctl restart ai-worker-tunnel.service >/dev/null 2>&1 || true
i=0
while [ $i -lt 20 ] && [ ! -S /run/ai-worker-tunnel.sock ]; do sleep 0.5; i=$((i+1)); done
""" % {"s": TUNNEL_STATE}
# Removed for good (not upgraded): tell the board first, through Tunnel, so it takes out this computer's place and key (a few seconds at
# most); then stopping the service removes its rule, table and card
# Gỡ hẳn (không phải nâng cấp): báo bảng trước, qua Tunnel, để bảng gỡ chỗ và khoá của máy này (nhiều nhất vài giây); rồi dừng dịch vụ là
# gỡ luật, bảng và card của nó
STAFF_TUNNEL_PRERM = """#!/bin/sh
if [ "$1" = remove ]; then
  u=$(sed -n 's|.*"webhook"[[:space:]]*:[[:space:]]*"\\(https\\{0,1\\}://[A-Za-z0-9.:-]*\\)/\\{0,1\\}".*|\\1|p' /opt/ai-worker/setup/ai-worker/web/company.json 2>/dev/null | head -1)
  [ -n "$u" ] && curl -fsS -m 8 -X POST -H 'Content-Type: application/json' -d '{}' "$u/ingest/leave" >/dev/null 2>&1 || true
fi
systemctl disable --now ai-worker-tunnel-update.service >/dev/null 2>&1 || true
systemctl disable --now ai-worker-tunnel.service >/dev/null 2>&1 || true
exit 0
"""
# apt purge: the key and the staff role file of the Viewer go too (an admin's role file is left as it is)
# apt purge: khoá và file vai trò nhân viên của Viewer cũng bị xoá (file vai trò của quản trị để nguyên)
STAFF_TUNNEL_POSTRM = """#!/bin/sh
systemctl daemon-reload >/dev/null 2>&1 || true
rm -f /%s/aiw-tunnel-amd64.old /%s/aiw-tunnel-arm64.old /%s/aiw-tunnel-amd64.new /%s/aiw-tunnel-arm64.new
[ "$1" = purge ] && rm -rf /%s
[ "$1" = purge ] && grep -qs '"role" *: *"staff"' /etc/ai-worker-viewer/ai-worker-viewer.json && rm -f /etc/ai-worker-viewer/ai-worker-viewer.json && rmdir /etc/ai-worker-viewer 2>/dev/null
exit 0
""" % (TUNNEL_LIB, TUNNEL_LIB, TUNNEL_LIB, TUNNEL_LIB, TUNNEL_STATE)
# the program for this computer's chip; the same for Tunnel's updater, which runs its own copy (packaging/tunnel/tunnelupdate.go)
# chương trình cho loại chip của máy này; cũng vậy cho bộ cập nhật của Tunnel, vốn chạy bản sao riêng (packaging/tunnel/tunnelupdate.go)
STAFF_TUNNEL_PICK = """#!/bin/sh
case "$(uname -m)" in aarch64|arm64) chip=arm64 ;; *) chip=amd64 ;; esac
exec /%s/%%s-$chip "$@"
""" % TUNNEL_LIB
TUNNEL_PROGRAMS = ("aiw-tunnel", "aiw-tunnel-update")


# Where the plugin .deb keeps the Ubuntu AI Worker Viewer part (packaging/build.sh): its postinst copies the role file to /etc, the setup
# window installs the Viewer package
# Chỗ gói .deb plugin giữ phần AI Worker Viewer cho Ubuntu (packaging/build.sh): postinst của nó chép file vai trò vào /etc, cửa sổ thiết
# lập cài gói Viewer
DEB_VIEWER = "opt/ai-worker/setup/viewer/"


def plugin_deb_tunnel(tunnel: dict, viewer: Optional[dict] = None):
    """The staff Ubuntu installer with one computer's Tunnel lines; None without the plugin .deb or the two tunnel packages. When the
    package carries the Viewer, its role file takes this server's ID server and key (settings.VIEWER_SERVER / VIEWER_KEY), if set.
    Bộ cài nhân viên Ubuntu kèm các dòng Tunnel của một máy; None khi thiếu gói .deb plugin hay hai gói đường hầm. Khi gói mang Viewer,
    file vai trò của nó lấy máy chủ ID và khoá của máy chủ này (settings.VIEWER_SERVER / VIEWER_KEY), nếu đã đặt."""
    if not plugin_tunnel_available("ubuntu"):
        return None
    plugin = _deb_members(plugin_staff_file("ubuntu"))
    files = _tar_files(plugin["data.tar.gz"])
    server, key = str((viewer or {}).get("server") or ""), str((viewer or {}).get("key") or "")
    if (any(name == DEB_VIEWER + "ai-worker-viewer-amd64.deb" for name, _, _ in files)
            and re.fullmatch(r"[A-Za-z0-9.\-]{1,253}(:[0-9]{1,5})?", server) and re.fullmatch(r"[A-Za-z0-9+/]{43}=", key)):
        role = json.dumps({"role": "staff", "server": server, "key": key}, separators=(",", ":")).encode() + b"\n"
        files = [f for f in files if f[0] != DEB_VIEWER + "ai-worker-viewer.json"] + [(DEB_VIEWER + "ai-worker-viewer.json", role, 0o644)]
    control_files = {name: data for name, data, _mode in _tar_files(plugin["control.tar.gz"])}
    for arch in ("amd64", "arm64"):
        for name, data, mode in _tar_files(_deb_members(menubar_tunnel_deb(arch))["data.tar.gz"]):
            if name in [TUNNEL_LIB + "/" + p for p in TUNNEL_PROGRAMS]:
                files.append((name + "-" + arch, data, 0o755))
            elif arch == "amd64":
                files.append((name, data, mode))
    for program in TUNNEL_PROGRAMS:
        if any(n == TUNNEL_LIB + "/" + program + "-amd64" for n, _, _ in files):
            files.append((TUNNEL_LIB + "/" + program, (STAFF_TUNNEL_PICK % program).encode(), 0o755))
    # on after installing, and the person may turn it back on, never off (packaging/tunnel/serve.go usersMaySwitch, staffMay)
    # bật sẵn sau khi cài, và người dùng bật lại được, không tắt được (packaging/tunnel/serve.go usersMaySwitch, staffMay)
    files += [(TUNNEL_STATE + "/tunnel.conf", tunnel_conf(tunnel).encode(), 0o600), (TUNNEL_STATE + "/users-may-switch", b"staff\n", 0o600),
              (TUNNEL_STATE + "/state", b"on\n", 0o600)]
    # the board's address from the package's company settings, for the Viewer updates (packaging/tunnel/viewerupdate.go)
    # địa chỉ bảng lấy từ thiết lập công ty trong gói, cho việc cập nhật Viewer (packaging/tunnel/viewerupdate.go)
    try:
        company = json.loads(next(d for n, d, _ in files if n == "opt/ai-worker/setup/ai-worker/web/company.json"))
        board = str(company["sharing"]["webhook"]).rstrip("/")
    except (StopIteration, ValueError, KeyError, TypeError):
        board = ""
    if re.fullmatch(r"https?://[A-Za-z0-9.\-]{1,253}(:[0-9]{1,5})?", board):
        files.append((TUNNEL_STATE + "/board", board.encode() + b"\n", 0o644))
    control = control_files.get("control", b"").decode()
    control = re.sub(r"(?m)^Depends: (.+)$", r"Depends: \1, iproute2, systemd", control, count=1)
    control = re.sub(r"(?m)^Installed-Size: .*$", "Installed-Size: %d" % max(1, sum(len(d) for _, d, _ in files) // 1024), control)
    control = control.rstrip("\n") + "\n"
    control = control.replace("\nDescription:", "\nConflicts: ai-worker-tunnel\nReplaces: ai-worker-tunnel\n"
                                                "Provides: ai-worker-tunnel\nDescription:", 1)
    postinst = control_files.get("postinst", b"#!/bin/sh\nset -e\nexit 0\n").decode()
    if "set -e\n" not in postinst:
        return None
    postinst = postinst.replace("set -e\n", "set -e\n" + STAFF_TUNNEL_POSTINST, 1)
    md5 = "".join("%s  %s\n" % (hashlib.md5(d).hexdigest(), p) for p, d, _ in files)
    members = [("debian-binary", b"2.0\n"),
               ("control.tar.gz", _tar_gz([("control", control.encode(), 0o644), ("md5sums", md5.encode(), 0o644),
                                           ("postinst", postinst.encode(), 0o755), ("prerm", STAFF_TUNNEL_PRERM.encode(), 0o755),
                                           ("postrm", STAFF_TUNNEL_POSTRM.encode(), 0o755)])),
               ("data.tar.gz", _tar_gz(files, private_dirs=(TUNNEL_STATE,)))]
    return _ar(members)


def _tar_gz(entries: list, private_dirs: tuple = ()) -> bytes:
    """A .tar.gz of (path, bytes, mode), owned by root, with every folder above each file; folders in private_dirs get mode 700.
    Một .tar.gz từ (đường dẫn, nội dung, quyền), thuộc root, kèm mọi thư mục phía trên mỗi file; thư mục trong private_dirs có quyền 700."""
    out = io.BytesIO()
    with tarfile.open(fileobj=out, mode="w:gz", format=tarfile.GNU_FORMAT) as tar:
        made: set = set()
        for path, data, mode in entries:
            parts = path.split("/")[:-1]
            for i in range(1, len(parts) + 1):
                d = "/".join(parts[:i])
                if d and d not in made:
                    made.add(d)
                    info = tarfile.TarInfo("./" + d)
                    info.type, info.mode, info.mtime = tarfile.DIRTYPE, 0o700 if d in private_dirs else 0o755, 1767225600
                    tar.addfile(info)
            info = tarfile.TarInfo("./" + path)
            info.size, info.mode, info.mtime = len(data), mode, 1767225600
            tar.addfile(info, io.BytesIO(data))
    return out.getvalue()


def _ar(members: list) -> bytes:
    """A .deb (an ar archive) from (name, bytes).
    Một file .deb (kho ar) từ (tên, nội dung)."""
    out = io.BytesIO()
    out.write(b"!<arch>\n")
    for name, data in members:
        out.write(("%-16s%-12d%-6d%-6d%-8s%-10d`\n" % (name, 1767225600, 0, 0, "100644", len(data))).encode())
        out.write(data + (b"\n" if len(data) % 2 else b""))
    return out.getvalue()


def menubar_zip(board_url: str, system: str) -> bytes:
    """The menu bar installer for one system, with this server's address written in. Holds no key and no session: pairing happens after.
    Gói cài thanh menu cho một hệ điều hành, đã ghi sẵn địa chỉ máy chủ này. Không có khoá hay phiên nào: ghép máy làm sau."""
    files = {"mac": [("install-mac.command", "Install AI Worker menu bar.command", 0o755), ("ai-worker.1m.py", "ai-worker.1m.py", 0o755)],
             "windows": [("install-windows.bat", "Install AI Worker icon.bat", 0o644), ("install-menubar.ps1", "install-menubar.ps1", 0o644),
                         ("ai-worker-tray.ps1", "ai-worker-tray.ps1", 0o644)]}[system]
    files.append(("vi.json", "vi.json", 0o644))
    if system == "windows":
        # the small window like the Mac app: its code (compiled at run time) and Microsoft's WebView2 libraries with their license
        # khung nhỏ giống app Mac: mã khung (dịch lúc chạy) và thư viện WebView2 của Microsoft, kèm giấy phép
        files.append(("menubar-popup.cs", "menubar-popup.cs", 0o644))
        root = os.path.join(MENUBAR_DIR, "webview2")
        for folder, _, names in sorted(os.walk(root)):
            for name in sorted(names):
                relative = os.path.relpath(os.path.join(folder, name), MENUBAR_DIR).replace(os.sep, "/")
                files.append((relative, relative, 0o644))
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        def add(name, data, mode):
            info = zipfile.ZipInfo("AI-Worker-menu-bar/" + name, date_time=(2026, 1, 1, 0, 0, 0))
            info.external_attr = (0o100000 | mode) << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(info, data)
        for source, name, mode in files:
            with open(os.path.join(MENUBAR_DIR, source), "rb") as f:
                add(name, f.read().replace(b"__BOARD_URL__", board_url.encode()), mode)
        for color in ("black", "white"):
            own = os.path.join(MENUBAR_ICON_DIR, "icon-%s.png" % color) if MENUBAR_ICON_DIR else ""
            path = own if own and os.path.isfile(own) else os.path.join(MENUBAR_DIR, "icons", "generic-%s.png" % color)
            with open(path, "rb") as f:
                add("icon-%s.png" % color, f.read(), 0o644)
        # the app's logo (the same as the Mac and Ubuntu apps), used as the logo of Windows notifications
        # logo của app (cùng logo app Mac và Ubuntu), dùng làm logo trong thông báo Windows
        with open(os.path.join(MENUBAR_DIR, "icons", "app-icon.png"), "rb") as f:
            add("app-icon.png", f.read(), 0o644)
    return out.getvalue()


MENUBAR_DEB_NAME = "ai-worker-menubar"
# each menu bar app's own version, raised when that app changes: the apps compare it with what the server offers to say a new one is ready
# số bản riêng của từng app thanh menu, nâng khi app đó đổi: app so số này với bản máy chủ đang có để báo có bản mới
with open(os.path.join(MENUBAR_DIR, "app-versions.json"), encoding="utf-8") as _f:
    APP_VERSIONS = json.load(_f)
MENUBAR_DEB_VERSION = APP_VERSIONS["linux"]
# What's new in the menu bar apps, newest release first: the app version on each system and short notes in English and Vietnamese;
# add an entry when the apps change
# Có gì mới trong app thanh menu, bản mới nhất trước: số bản app trên từng hệ và ghi chú ngắn tiếng Anh và tiếng Việt;
# thêm một mục khi app đổi
with open(os.path.join(MENUBAR_DIR, "app-news.json"), encoding="utf-8") as _f:
    APP_NEWS = json.load(_f)[:8]
_MAC_VERSION_CACHE: dict = {}


def mac_app_version() -> str:
    """The version inside the Mac app's .zip (written by build.sh into its config.json), or '' without one. Read from the package itself,
    so an app built before a change never claims to be newer than it is.
    Số bản nằm trong file .zip của app Mac (build.sh ghi vào config.json của nó), hoặc '' khi không có. Đọc từ chính gói,
    nên app dựng trước một thay đổi không bao giờ tự nhận là mới hơn thật."""
    path = MENUBAR_MAC_APP
    try:
        stamp = (path, os.path.getmtime(path))
    except OSError:
        return ""
    if _MAC_VERSION_CACHE.get("stamp") != stamp:
        version = ""
        try:
            with zipfile.ZipFile(path) as z:
                name = next((n for n in z.namelist() if n.endswith(".app/Contents/Resources/config.json")), "")
                if name:
                    version = str(json.loads(z.read(name)).get("version") or "")
        except (OSError, ValueError, zipfile.BadZipFile):
            version = ""
        _MAC_VERSION_CACHE.update(stamp=stamp, version=version if re.fullmatch(r"\d+(\.\d+){0,3}", version) else "")
    return _MAC_VERSION_CACHE["version"]


def app_package(system: str) -> dict:
    """The package a paired app may fetch to update itself, with its signed manifest: {path, manifest, signature}, or {} when the
    server has no signed package for that system. The manifest names the version, sha256 and size and is signed with a key the server
    never holds (build.sh on the Mac that built the app), so a server taken over cannot make an app install something else.
    Gói app đã ghép được tải để tự cập nhật, kèm bản kê có chữ ký: {path, manifest, signature}, hoặc {} khi máy chủ không có gói
    có chữ ký cho hệ đó. Bản kê ghi số bản, sha256 và cỡ, ký bằng khoá máy chủ không bao giờ giữ (build.sh trên máy Mac dựng app),
    nên máy chủ bị chiếm cũng không làm app cài thứ khác được."""
    # Mac: the app this team built with its own key; Windows: the .msi as GitHub built it, before the server fills in its address;
    # Ubuntu: the app's code files; the last two are signed with the release key by packaging/sign-app-updates.sh
    # Mac: app nhóm này dựng bằng khoá riêng; Windows: file .msi đúng như GitHub dựng, trước khi máy chủ điền địa chỉ;
    # Ubuntu: các file mã của app; hai cái sau ký bằng khoá phát hành qua packaging/sign-app-updates.sh
    path = {"mac": MENUBAR_MAC_APP, "windows": os.path.join(MENUBAR_DIR, "AI-Worker.msi"),
            "linux": os.path.join(MENUBAR_DIR, "AI-Worker-linux-app.tar")}.get(system, "")
    if not path:
        return {}
    try:
        with open(path + ".manifest", encoding="utf-8") as f:
            manifest = f.read(8192)
        with open(path + ".manifest.sig", encoding="utf-8") as f:
            signature = f.read(4096)
    except OSError:
        return {}
    if not os.path.isfile(path) or "-----BEGIN SSH SIGNATURE-----" not in signature:
        return {}
    return {"path": path, "manifest": manifest, "signature": signature}


# AI Worker Viewer updates for staff computers (packaging/tunnel/viewerupdate.go): one folder per system and chip under
# server/menubar/viewer-updates, each with the package and its manifest signed by packaging/sign-viewer-updates.sh
# Bản cập nhật AI Worker Viewer cho máy nhân viên (packaging/tunnel/viewerupdate.go): mỗi hệ và loại chip một thư mục trong
# server/menubar/viewer-updates, mỗi thư mục có gói và bản kê do packaging/sign-viewer-updates.sh ký
VIEWER_TARGETS = ("windows-amd64", "mac-arm64", "mac-x64", "linux-amd64")
VIEWER_UPDATE_DIR = os.path.join(MENUBAR_DIR, "viewer-updates")


def viewer_update(target: str) -> dict:
    """The Viewer update a staff computer's Tunnel may fetch: {path, manifest, signature}, or {} when there is none for that system.
    The server only hands it out: the Tunnel checks the signature with keys compiled into it, which the server never holds.
    Bản cập nhật Viewer mà Tunnel của máy nhân viên được tải: {path, manifest, signature}, hoặc {} khi không có cho hệ đó.
    Máy chủ chỉ phát: Tunnel kiểm chữ ký bằng khoá biên dịch sẵn trong nó, máy chủ không bao giờ giữ khoá đó."""
    if target not in VIEWER_TARGETS:
        return {}
    path = os.path.join(VIEWER_UPDATE_DIR, target, "package")
    try:
        with open(path + ".manifest", encoding="utf-8") as f:
            manifest = f.read(4096)
        with open(path + ".manifest.sig", encoding="utf-8") as f:
            signature = f.read(4096)
    except OSError:
        return {}
    if not os.path.isfile(path) or "-----BEGIN SSH SIGNATURE-----" not in signature or "\ntarget=%s\n" % target not in "\n" + manifest:
        return {}
    return {"path": path, "manifest": manifest, "signature": signature}


# Tunnel's own updates for staff computers (packaging/tunnel/tunnelupdate.go): one folder per system and chip under
# server/menubar/tunnel-updates, each with the program and its manifest signed by packaging/sign-tunnel-updates.sh
# Bản cập nhật của chính Tunnel cho máy nhân viên (packaging/tunnel/tunnelupdate.go): mỗi hệ và loại chip một thư mục trong
# server/menubar/tunnel-updates, mỗi thư mục có chương trình và bản kê do packaging/sign-tunnel-updates.sh ký
TUNNEL_TARGETS = ("windows-amd64", "windows-arm64", "mac-arm64", "mac-x64", "linux-amd64", "linux-arm64")
TUNNEL_UPDATE_DIR = os.path.join(MENUBAR_DIR, "tunnel-updates")


def tunnel_update(target: str) -> dict:
    """The Tunnel update a staff computer's Tunnel may fetch: {path, manifest, signature, version, serial}, or {} when there is none for
    that system. As for the Viewer, the server only hands it out: the Tunnel checks the signature with keys compiled into it.
    Bản cập nhật Tunnel mà Tunnel của máy nhân viên được tải: {path, manifest, signature, version, serial}, hoặc {} khi không có cho hệ
    đó. Như với Viewer, máy chủ chỉ phát: Tunnel kiểm chữ ký bằng khoá biên dịch sẵn trong nó."""
    if target not in TUNNEL_TARGETS:
        return {}
    path = os.path.join(TUNNEL_UPDATE_DIR, target, "package")
    try:
        with open(path + ".manifest", encoding="utf-8") as f:
            manifest = f.read(4096)
        with open(path + ".manifest.sig", encoding="utf-8") as f:
            signature = f.read(4096)
    except OSError:
        return {}
    lines = dict(line.split("=", 1) for line in manifest.splitlines() if "=" in line)
    if (not os.path.isfile(path) or "-----BEGIN SSH SIGNATURE-----" not in signature or lines.get("app") != "ai-worker-tunnel"
            or lines.get("target") != target or not re.fullmatch(r"[0-9]{1,4}(\.[0-9]{1,4}){1,3}(-[0-9]{1,4})?", lines.get("version", ""))
            or not re.fullmatch(r"[1-9][0-9]{0,15}", lines.get("serial", ""))):
        return {}
    return {"path": path, "manifest": manifest, "signature": signature, "version": lines["version"], "serial": int(lines["serial"])}


def tunnel_updates() -> dict:
    """For the Admin page: the Tunnel update on offer for each system and chip, {target: {version, serial}}; a system with none is left out.
    Cho trang Quản trị: bản cập nhật Tunnel đang đưa ra cho mỗi hệ và chip, {target: {version, serial}}; hệ không có thì bỏ qua."""
    out = {}
    for target in TUNNEL_TARGETS:
        u = tunnel_update(target)
        if u:
            out[target] = {"version": u["version"], "serial": u["serial"]}
    return out


def menubar_updates() -> dict:
    """For each system, the menu bar app this server can hand out: its version and where an admin downloads it. A system with no package is left out.
    Với mỗi hệ điều hành, app thanh menu máy chủ này phát được: số bản và chỗ quản trị tải về. Hệ nào không có gói thì bỏ qua."""
    out = {}
    mac = mac_app_version()
    if mac:
        out["mac"] = {"version": mac, "path": "/menubar/install-mac.dmg" if menubar_mac_dmg() else "/menubar/install-mac.zip"}
        # an app that can update itself fetches the signed package from /mini/app/mac; older apps ignore this field
        # app tự cập nhật được thì lấy gói có chữ ký từ /mini/app/mac; app cũ bỏ qua trường này
        if app_package("mac"):
            out["mac"]["auto"] = True
    if os.path.isfile(os.path.join(MENUBAR_DIR, "AI-Worker.msi")):
        out["windows"] = {"version": APP_VERSIONS["windows"], "path": "/menubar/install-windows.msi"}
    out["linux"] = {"version": MENUBAR_DEB_VERSION, "path": "/menubar/install-ubuntu.deb"}
    for system in ("windows", "linux"):
        if system in out and app_package(system):
            out[system]["auto"] = True
    return out


def _deb_members(path: str) -> dict:
    """The members of a .deb (an ar archive) by name: debian-binary, control.tar.gz, data.tar.gz.
    Các thành phần của một file .deb (kho ar) theo tên: debian-binary, control.tar.gz, data.tar.gz."""
    with open(path, "rb") as f:
        return _deb_members_of(f.read())


def _deb_members_of(raw: bytes) -> dict:
    """The same, from the bytes of a .deb.
    Như trên, từ nội dung của một file .deb."""
    if not raw.startswith(b"!<arch>\n"):
        raise ValueError("not a .deb")
    out, at = {}, 8
    while at + 60 <= len(raw):
        head = raw[at:at + 60]
        name, size = head[:16].decode().strip().rstrip("/"), int(head[48:58].decode().strip())
        out[name] = raw[at + 60:at + 60 + size]
        at += 60 + size + (size % 2)
    return out


def _tar_files(data: bytes) -> list:
    """The regular files of a .tar.gz as (path without ./, bytes, mode).
    Các file thường trong một .tar.gz dạng (đường dẫn bỏ ./, nội dung, quyền)."""
    out = []
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as tar:
        for m in tar.getmembers():
            if m.isfile():
                out.append((m.name[2:] if m.name.startswith("./") else m.name, tar.extractfile(m).read(), m.mode & 0o777))
    return out


def menubar_deb(board_url: str, arch: str = "") -> bytes:
    """The Ubuntu menu bar icon as a .deb, with this server's address written in: apt installs the AppIndicator libraries it needs,
    the icon starts at login for every user, and apt remove takes it away. Built here with the standard library, so no Linux build machine.
    With arch (amd64 or arm64) it carries Tunnel too, taken from that architecture's tunnel package in menubar/: the installer for
    admins and managers, one package that replaces a separate ai-worker-tunnel. A ValueError when that tunnel package is missing.
    Biểu tượng thanh menu Ubuntu dạng .deb, đã ghi sẵn địa chỉ máy chủ này: apt tự cài thư viện AppIndicator cần thiết,
    biểu tượng tự chạy khi đăng nhập cho mọi người dùng, apt remove là gỡ. Đóng gói ngay tại đây bằng thư viện chuẩn, không cần máy Linux để dựng.
    Có arch (amd64 hay arm64) thì gói mang luôn Tunnel, lấy từ gói đường hầm của kiến trúc đó trong menubar/: bộ cài cho quản trị
    và quản lý, một gói thay cho gói ai-worker-tunnel riêng. ValueError khi thiếu gói đường hầm đó."""
    lib = "usr/lib/" + MENUBAR_DEB_NAME
    files: list = []
    scripts: list = []
    tunnel_depends = ""
    if arch:
        tunnel_path = menubar_tunnel_deb(arch)
        if not tunnel_path:
            raise ValueError("no tunnel package for " + arch)
        tunnel = _deb_members(tunnel_path)
        files.extend(_tar_files(tunnel["data.tar.gz"]))
        for name, data, _mode in _tar_files(tunnel["control.tar.gz"]):
            if name in ("postinst", "prerm", "postrm"):
                scripts.append((name, data, 0o755))
            elif name == "control":
                m = re.search(r"^Depends: (.+)$", data.decode(), re.M)
                tunnel_depends = ", " + m.group(1) if m else ""

    def add(path: str, data: bytes, mode: int = 0o644) -> None:
        files.append((path, data, mode))

    for source, mode in (("ai-worker-indicator.py", 0o755), ("ai-worker.1m.py", 0o644), ("vi.json", 0o644)):
        with open(os.path.join(MENUBAR_DIR, source), "rb") as f:
            add("%s/%s" % (lib, source), f.read(), mode)
    # the root helper that installs a signed update, and the release key's public half it checks with (from sign-app-updates.sh; empty
    # without one, and then the icon only says a new version is ready)
    # chương trình phụ chạy root cài bản cập nhật có chữ ký, và nửa công khai của khoá phát hành nó dùng để kiểm (từ sign-app-updates.sh;
    # rỗng khi chưa có, và khi đó biểu tượng chỉ báo có bản mới)
    with open(os.path.join(MENUBAR_DIR, "update-helper.py"), "rb") as f:
        add(lib + "/update-helper", f.read(), 0o755)
    signers = os.path.join(MENUBAR_DIR, "update-signers")
    with open(signers, "rb") if os.path.isfile(signers) else io.BytesIO(b"") as f:
        add(lib + "/update-signers", f.read(4096), 0o644)
    add(lib + "/config.json", json.dumps({"server": board_url.rstrip("/"), "lang": lang.DEFAULT_LANG or "auto", "name": "AI Worker",
                                        "version": MENUBAR_DEB_VERSION}).encode())
    for color in ("black", "white"):
        own = os.path.join(MENUBAR_ICON_DIR, "icon-%s.png" % color) if MENUBAR_ICON_DIR else ""
        path = own if own and os.path.isfile(own) else os.path.join(MENUBAR_DIR, "icons", "generic-%s.png" % color)
        with open(path, "rb") as f:
            add("%s/icons/icon-%s.png" % (lib, color), f.read())
    # the app's logo in the app list: /usr/share/pixmaps needs no icon cache rebuild
    # logo của app trong danh sách ứng dụng: /usr/share/pixmaps không cần dựng lại bộ đệm biểu tượng
    with open(os.path.join(MENUBAR_DIR, "icons", "app-icon.png"), "rb") as f:
        add("usr/share/pixmaps/%s.png" % MENUBAR_DEB_NAME, f.read())
    # on a Wayland session GNOME ignores where an app puts its windows, so the small window would open mid-screen; through XWayland
    # (when the session has it) the window sits under the icon as on X11; the icon and notifications go through D-Bus either way
    # trên phiên Wayland GNOME bỏ qua vị trí app đặt cửa sổ, khung nhỏ sẽ ra giữa màn hình; qua XWayland (khi phiên có)
    # khung nằm ngay dưới biểu tượng như trên X11; biểu tượng và thông báo đi qua D-Bus nên không đổi
    launcher = ("#!/bin/sh\nif [ \"$XDG_SESSION_TYPE\" = wayland ] && [ -n \"$DISPLAY\" ]; then export GDK_BACKEND=x11; fi\n"
                "exec /usr/bin/python3 /%s/ai-worker-indicator.py \"$@\"\n" % lib)
    add("usr/bin/" + MENUBAR_DEB_NAME, launcher.encode(), 0o755)
    desktop = ("[Desktop Entry]\nType=Application\nName=AI Worker\nComment=Who is waiting for an answer\nExec=/usr/bin/%s\n"
               "Icon=%s\nTerminal=false\nCategories=Office;\n" % (MENUBAR_DEB_NAME, MENUBAR_DEB_NAME))
    add("usr/share/applications/%s.desktop" % MENUBAR_DEB_NAME, desktop.encode())
    add("etc/xdg/autostart/%s.desktop" % MENUBAR_DEB_NAME, (desktop + "X-GNOME-Autostart-enabled=true\n").encode())
    # with Tunnel the package replaces a separate ai-worker-tunnel already on the computer, files and service included
    # có Tunnel thì gói thay cho gói ai-worker-tunnel riêng đã có trên máy, cả file lẫn dịch vụ
    with_tunnel = ("Conflicts: ai-worker-tunnel\nReplaces: ai-worker-tunnel\nProvides: ai-worker-tunnel\n" if arch else "")
    control = (
        "Package: %s\nVersion: %s\nArchitecture: %s\nMaintainer: AI Worker <noreply@localhost>\nSection: utils\nPriority: optional\n"
        "Depends: python3, python3-gi, python3-gi-cairo, gir1.2-gtk-3.0, gir1.2-ayatanaappindicator3-0.1 | gir1.2-appindicator3-0.1, gir1.2-webkit2-4.1 | gir1.2-webkit2-4.0, openssh-client, pkexec | policykit-1%s\n"
        "Recommends: libnotify-bin, google-chrome-stable | chromium | chromium-browser, wl-clipboard | xclip\n%s"
        "Installed-Size: %d\nDescription: AI Worker menu bar icon for admins and managers\n"
        " Shows in the top bar how many people are waiting for an answer, from the board at %s.\n"
    ) % (MENUBAR_DEB_NAME, MENUBAR_DEB_VERSION, arch or "all", tunnel_depends, with_tunnel, max(1, sum(len(d) for _, d, _ in files) // 1024),
         board_url.rstrip("/"))
    if arch:
        control += " It also carries Tunnel to the board server, switched off until an admin adds this computer.\n"
    md5 = "".join("%s  %s\n" % (hashlib.md5(d).hexdigest(), p) for p, d, _ in files)

    def tar_gz(entries: list) -> bytes:
        out = io.BytesIO()
        with tarfile.open(fileobj=out, mode="w:gz", format=tarfile.GNU_FORMAT) as tar:
            made: set = set()
            for path, data, mode in entries:
                parts = path.split("/")[:-1]
                for i in range(1, len(parts) + 1):
                    d = "/".join(parts[:i])
                    if d and d not in made:
                        made.add(d)
                        info = tarfile.TarInfo("./" + d)
                        info.type, info.mode, info.mtime = tarfile.DIRTYPE, 0o755, 1767225600
                        tar.addfile(info)
                info = tarfile.TarInfo("./" + path)
                info.size, info.mode, info.mtime = len(data), mode, 1767225600
                tar.addfile(info, io.BytesIO(data))
        return out.getvalue()

    members = [("debian-binary", b"2.0\n"),
               ("control.tar.gz", tar_gz([("control", control.encode(), 0o644), ("md5sums", md5.encode(), 0o644)] + scripts)),
               ("data.tar.gz", tar_gz(files))]
    out = io.BytesIO()
    out.write(b"!<arch>\n")
    for name, data in members:
        out.write(("%-16s%-12d%-6d%-6d%-8s%-10d`\n" % (name, 1767225600, 0, 0, "100644", len(data))).encode())
        out.write(data + (b"\n" if len(data) % 2 else b""))
    return out.getvalue()
