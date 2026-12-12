#!/bin/bash
# The menu bar script against a fake server: first round shows a pairing code, the next shows 2 people waiting.
# Script thanh menu với máy chủ giả: lượt đầu hiện mã ghép, lượt sau hiện 2 người đang chờ.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
# MENUBAR_TEST_PORT picks another port when 8792 is taken
# MENUBAR_TEST_PORT chọn cổng khác khi cổng 8792 đang bận
PORT="${MENUBAR_TEST_PORT:-8792}"
export MENUBAR_TEST_HOSTILE="$TMP/hostile"
export MENUBAR_TEST_BLOCKED="$TMP/blocked"
python3 "$ROOT/tests/menubar/fake_server.py" "$PORT" > "$TMP/server.log" 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT
for _ in $(seq 1 30); do grep -q ready "$TMP/server.log" && break; sleep 0.5; done
export AI_WORKER_MENUBAR_DIR="$TMP/cfg"
mkdir -p "$AI_WORKER_MENUBAR_DIR"
echo "{\"server\": \"http://127.0.0.1:$PORT\", \"lang\": \"en\"}" > "$AI_WORKER_MENUBAR_DIR/menubar.json"
fail=0
check() { if [ "$1" = ok ]; then echo "PASS $2"; else echo "FAIL $2"; fail=1; fi; }
first="$(python3 "$ROOT/server/menubar/ai-worker.1m.py")"
echo "$first" | grep -Eq "Pairing code: [0-9]{4}-[0-9]{4}|/mini/pair#c=[0-9]{8}" && check ok "first round shows a pairing code" || check no "first round shows a pairing code"
sleep 1
second="$(python3 "$ROOT/server/menubar/ai-worker.1m.py")"
echo "$second" | head -1 | grep -q "^2 |" && check ok "second round shows 2 waiting" || check no "second round shows 2 waiting: $(echo "$second" | head -1 | cut -c1-60)"
echo "$second" | grep -q "/mini?h=" && check ok "the window link carries a one-time code" || check no "the window link carries a one-time code"
mode="$(stat -c %a "$AI_WORKER_MENUBAR_DIR/menubar-session" 2>/dev/null || stat -f %Lp "$AI_WORKER_MENUBAR_DIR/menubar-session")"
[ "$mode" = 600 ] && check ok "the session file is private" || check no "the session file is private ($mode)"
# a hostile server's window code never reaches the menu line (SwiftBar) or the command (Argos): the window link falls back to the board
# mã mở khung của máy chủ xấu không bao giờ vào dòng menu (SwiftBar) hay câu lệnh (Argos): đường mở khung quay về bảng
touch "$MENUBAR_TEST_HOSTILE"
for platform in darwin linux; do
  out="$(python3 -c 'import runpy, sys, urllib.request; sys.platform = sys.argv[1]; sys.argv = sys.argv[2:]; runpy.run_path(sys.argv[0], run_name="__main__")' "$platform" "$ROOT/server/menubar/ai-worker.1m.py")"
  if echo "$out" | grep -q "pwned\|/usr/bin/touch\|mini?h="; then check no "hostile window code is dropped ($platform)"; else check ok "hostile window code is dropped ($platform)"; fi
  echo "$out" | grep -q "127.0.0.1:$PORT/board" && check ok "the window opens the board instead ($platform)" || check no "the window opens the board instead ($platform)"
done
[ ! -e "$MENUBAR_TEST_HOSTILE.pwned" ] && check ok "nothing ran from the hostile code" || check no "nothing ran from the hostile code"
rm -f "$MENUBAR_TEST_HOSTILE"
# a network the proxy does not allow: the plain 403 page is not the board saying the session is gone, so it is kept and the menu says why
# mạng proxy không cho phép: trang 403 chữ thường không phải bảng nói phiên đã mất, nên phiên được giữ và menu nói lý do
touch "$MENUBAR_TEST_BLOCKED"
blocked="$(python3 "$ROOT/server/menubar/ai-worker.1m.py")"
echo "$blocked" | grep -q "This network may not reach the board" && check ok "a proxy's 403 says the network may not reach the board" || check no "a proxy's 403 says the network may not reach the board"
[ -s "$AI_WORKER_MENUBAR_DIR/menubar-session" ] && check ok "a proxy's 403 keeps the session" || check no "a proxy's 403 keeps the session"
rm -f "$MENUBAR_TEST_BLOCKED"
python3 "$ROOT/server/menubar/ai-worker.1m.py" | head -1 | grep -q "^2 |" && check ok "back on an allowed network, no pairing again" || check no "back on an allowed network, no pairing again"
# the Ubuntu icon offers a newer .deb the server hands out, only when its own version (from the .deb's config.json) is older
# biểu tượng Ubuntu báo gói .deb mới hơn máy chủ đang phát, chỉ khi số bản của nó (từ config.json của gói .deb) cũ hơn
APPDIR="$TMP/app"
mkdir -p "$APPDIR"
cp "$ROOT/server/menubar/ai-worker-indicator.py" "$ROOT/server/menubar/ai-worker.1m.py" "$ROOT/server/menubar/vi.json" "$APPDIR/"
LINUX="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["linux"])' "$ROOT/server/menubar/app-versions.json")"
echo '{"version": "0.1"}' > "$APPDIR/config.json"
old="$(python3 "$APPDIR/ai-worker-indicator.py" --once)"
echo "$old" | python3 -c 'import json, sys; u = json.load(sys.stdin).get("update") or {}; sys.exit(0 if u.get("version") == sys.argv[1] and u.get("url") == sys.argv[2] else 1)' "$LINUX" "http://127.0.0.1:$PORT/menubar/install-ubuntu.deb" \
  && check ok "an older Ubuntu icon offers the new .deb" || check no "an older Ubuntu icon offers the new .deb: $(echo "$old" | cut -c1-200)"
[ "$(cat "$AI_WORKER_MENUBAR_DIR/menubar-update-notified" 2>/dev/null)" = "$LINUX" ] && check ok "the new version is notified once and remembered" || check no "the new version is notified once and remembered"
echo "{\"version\": \"$LINUX\"}" > "$APPDIR/config.json"
python3 "$APPDIR/ai-worker-indicator.py" --once | python3 -c 'import json, sys; sys.exit(0 if json.load(sys.stdin).get("update") is None else 1)' \
  && check ok "an up-to-date Ubuntu icon offers nothing" || check no "an up-to-date Ubuntu icon offers nothing"
# the Ubuntu icon updates itself: sign-app-updates.sh signs the code with a test key, the icon fetches and checks it with a one-time
# ticket, and the helper (here not as root, on a copy of /usr/lib) checks again and swaps the files; a manifest signed by another key is refused
# biểu tượng Ubuntu tự cập nhật: sign-app-updates.sh ký mã bằng khoá thử, biểu tượng lấy và kiểm bằng vé dùng một lần, và chương trình phụ
# (ở đây không chạy root, trên bản sao của /usr/lib) kiểm lại rồi thay file; bản kê ký bằng khoá khác bị từ chối
SIGNED="$TMP/signed"
mkdir -p "$SIGNED/packaging" "$SIGNED/server/menubar"
cp "$ROOT/packaging/sign-app-updates.sh" "$SIGNED/packaging/"
cp "$ROOT/server/menubar/ai-worker-indicator.py" "$ROOT/server/menubar/ai-worker.1m.py" "$ROOT/server/menubar/vi.json" "$SIGNED/server/menubar/"
echo "{\"mac\": \"1.0\", \"windows\": \"1.0\", \"linux\": \"$LINUX\"}" > "$SIGNED/server/menubar/app-versions.json"
ssh-keygen -q -t ed25519 -N "" -C test -f "$TMP/key"
echo "ai-worker $(cut -d' ' -f1,2 "$TMP/key.pub")" > "$TMP/signers"
KEY="$TMP/key" SIGNERS="$TMP/signers" bash "$SIGNED/packaging/sign-app-updates.sh" > "$TMP/sign.log" 2>&1
kill $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
MENUBAR_TEST_DIR="$SIGNED/server/menubar" python3 "$ROOT/tests/menubar/fake_server.py" "$PORT" > "$TMP/server2.log" 2>&1 &
SERVER=$!
for _ in $(seq 1 30); do grep -q ready "$TMP/server2.log" && break; sleep 0.5; done
rm -f "$AI_WORKER_MENUBAR_DIR/menubar-session" "$AI_WORKER_MENUBAR_DIR/menubar-pending.json"
echo "{\"server\": \"http://127.0.0.1:$PORT\", \"lang\": \"en\"}" > "$AI_WORKER_MENUBAR_DIR/menubar.json"
cp "$SIGNED/server/menubar/update-signers" "$APPDIR/update-signers"
cp "$ROOT/server/menubar/update-helper.py" "$APPDIR/update-helper"
echo '{"server": "x", "version": "2.6"}' > "$APPDIR/config.json"
python3 "$APPDIR/ai-worker-indicator.py" --once > /dev/null; sleep 1
offer="$(python3 "$APPDIR/ai-worker-indicator.py" --once)"
echo "$offer" | python3 -c 'import json, sys; u = json.load(sys.stdin).get("update") or {}; sys.exit(0 if u.get("version") == sys.argv[1] and u.get("auto") is True else 1)' "$LINUX" \
  && check ok "the server offers a signed Ubuntu update" || check no "the server offers a signed Ubuntu update: $(echo "$offer" | cut -c1-200)"
folder="$(cd "$APPDIR" && python3 -c 'import importlib.util, sys; s = importlib.util.spec_from_file_location("i", "ai-worker-indicator.py"); m = importlib.util.module_from_spec(s); s.loader.exec_module(m); print(m.fetch_update(sys.argv[1], sys.argv[2]))' "http://127.0.0.1:$PORT" "$LINUX" 2>&1)"
[ -s "$folder/package.tar" ] && check ok "the icon fetches the package with a ticket and checks it" || check no "the icon fetches the package with a ticket and checks it: $folder"
AI_WORKER_HELPER_TEST_LIB="$APPDIR" python3 "$APPDIR/update-helper" "$folder/package.tar" "$folder/manifest" "$folder/manifest.sig" > "$TMP/helper.log" 2>&1
python3 -c 'import json, sys; sys.exit(0 if json.load(open(sys.argv[1]))["version"] == sys.argv[2] else 1)' "$APPDIR/config.json" "$LINUX" \
  && cmp -s "$APPDIR/ai-worker-indicator.py" "$ROOT/server/menubar/ai-worker-indicator.py" \
  && check ok "the helper checks again and installs the new files" || check no "the helper checks again and installs the new files: $(cat "$TMP/helper.log")"
ssh-keygen -q -t ed25519 -N "" -C other -f "$TMP/other"
echo '{"server": "x", "version": "2.6"}' > "$APPDIR/config.json"
rm -f "$folder/manifest.sig"
ssh-keygen -q -Y sign -f "$TMP/other" -n ai-worker-app "$folder/manifest" < /dev/null
AI_WORKER_HELPER_TEST_LIB="$APPDIR" python3 "$APPDIR/update-helper" "$folder/package.tar" "$folder/manifest" "$folder/manifest.sig" > "$TMP/helper2.log" 2>&1 \
  && check no "a manifest signed by another key is refused" || check ok "a manifest signed by another key is refused"
# http is only for this very computer: a name that merely starts with localhost is refused
# http chỉ dành cho chính máy này: tên chỉ bắt đầu bằng localhost bị từ chối
echo '{"server": "http://localhost.evil.example.com", "lang": "en"}' > "$AI_WORKER_MENUBAR_DIR/menubar.json"
python3 "$ROOT/server/menubar/ai-worker.1m.py" | grep -q "Not set up" && check ok "http to another host is refused" || check no "http to another host is refused"
# the same icon in staff mode (Share my screen, updates with this computer's own key): its own small fake server
# cùng biểu tượng ở chế độ nhân viên (Chia sẻ màn hình, cập nhật bằng khoá riêng của máy này): máy chủ giả nhỏ riêng
bash "$ROOT/tests/menubar/test-staff-linux.sh" || fail=1
exit $fail
