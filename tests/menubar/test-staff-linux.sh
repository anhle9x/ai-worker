#!/bin/bash
# The Ubuntu menu bar icon in staff mode, against a small fake team server: the usage line from the plugin's store, Open board, the
# Tunnel line, English until the person picks a language, and the update from /app/staff/linux installed by the helper in the person's
# own folder, with no password.
# Biểu tượng thanh menu Ubuntu ở chế độ nhân viên, với một máy chủ nhóm giả nhỏ: dòng số liệu từ kho của plugin, Mở bảng, dòng Tunnel,
# tiếng Anh cho tới khi người dùng chọn ngôn ngữ, và bản cập nhật từ /app/staff/linux do chương trình phụ cài trong thư mục riêng của
# người dùng, không hỏi mật khẩu.
# Usage: bash tests/menubar/test-staff-linux.sh (macOS or Linux; needs python3 and ssh-keygen; no screen needed)
# Cách dùng: bash tests/menubar/test-staff-linux.sh (macOS hoặc Linux; cần python3 và ssh-keygen; không cần màn hình)
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TMP="$(mktemp -d)"
PORT="${MENUBAR_STAFF_TEST_PORT:-8796}"
fail=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }

# a throwaway HOME: the app in ~/.local/share/ai-worker/menubar as the installer leaves it, the plugin's store with a key
# một HOME dùng xong bỏ: app trong ~/.local/share/ai-worker/menubar như bộ cài để lại, kho của plugin có khoá
export HOME="$TMP/home"
unset AI_WORKER_MENUBAR_DIR AI_WORKER_HELPER_TEST_LIB
APP="$HOME/.local/share/ai-worker/menubar"
mkdir -p "$APP" "$HOME/.config/ai-worker" "$HOME/.claude/plugins/store"
cp "$ROOT/server/menubar/ai-worker-indicator.py" "$ROOT/server/menubar/ai-worker.1m.py" "$ROOT/server/menubar/vi.json" "$APP/"
cp "$ROOT/server/menubar/update-helper.py" "$APP/update-helper"
echo "{\"server\": \"http://127.0.0.1:$PORT\", \"lang\": \"vi\", \"name\": \"AI Worker\", \"version\": \"2.0\"}" > "$APP/config.json"
KEY="awd1.$(printf 'k%.0s' $(seq 1 40))"
NOW_MS=$(python3 -c 'import time; print(int(time.time() * 1000))')
echo "{\"deviceKey\": \"$KEY\", \"sharedLast\": {\"at\": $NOW_MS}}" > "$HOME/.claude/plugins/store/ai-worker_one.json"
echo '{"deviceKey": "not a key", "sharedLast": {"at": 1000}}' > "$HOME/.claude/plugins/store/ai-worker_two.json"

# the signed app package, as packaging/sign-app-updates.sh makes it, with a test key
# gói app có chữ ký, như packaging/sign-app-updates.sh tạo, bằng khoá thử
ssh-keygen -q -t ed25519 -N "" -C test -f "$TMP/key"
echo "ai-worker $(cut -d' ' -f1,2 "$TMP/key.pub")" > "$APP/update-signers"
mkdir -p "$TMP/new"
cp "$ROOT/server/menubar/ai-worker-indicator.py" "$ROOT/server/menubar/ai-worker.1m.py" "$ROOT/server/menubar/vi.json" "$TMP/new/"
echo "# newer" >> "$TMP/new/ai-worker.1m.py"
python3 - "$TMP/new" "$TMP/app.tar" <<'PY'
import os, sys, tarfile
with tarfile.open(sys.argv[2], "w", format=tarfile.USTAR_FORMAT) as tar:
    for name in ("ai-worker-indicator.py", "ai-worker.1m.py", "vi.json"):
        tar.add(os.path.join(sys.argv[1], name), arcname=name)
PY
printf 'app=ai-worker-menubar-linux\nversion=2.1\nsize=%s\nsha256=%s\n' "$(wc -c < "$TMP/app.tar" | tr -d ' ')" \
  "$(python3 -c 'import hashlib, sys; print(hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$TMP/app.tar")" > "$TMP/app.tar.manifest"
ssh-keygen -q -Y sign -f "$TMP/key" -n ai-worker-app "$TMP/app.tar.manifest" < /dev/null

# the fake server: refuses an Origin header and any other key; every request is logged
# máy chủ giả: từ chối header Origin và mọi khoá khác; mọi yêu cầu được ghi lại
cat > "$TMP/server.py" <<'PY'
import json, os, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
tmp, port, key = sys.argv[1], int(sys.argv[2]), sys.argv[3]
class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass
    def send(self, status, body, kind="application/json"):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
    def handle_any(self):
        with open(os.path.join(tmp, "requests.log"), "a") as f:
            f.write("%s %s origin=%s\n" % (self.command, self.path, self.headers.get("Origin") or "-"))
        if self.headers.get("Origin"):
            return self.send(403, {"error": "Wrong origin"})
        if self.headers.get("Authorization") != "Bearer " + key:
            return self.send(401, {"error": "bad key"})
        if self.command == "GET" and self.path == "/app/staff/linux":
            return self.send(200, {"manifest": open(os.path.join(tmp, "app.tar.manifest")).read(),
                                   "signature": open(os.path.join(tmp, "app.tar.manifest.sig")).read()})
        if self.command == "GET" and self.path == "/app/staff/linux/package":
            return self.send(200, open(os.path.join(tmp, "app.tar"), "rb").read(), "application/x-tar")
        self.send(404, {"error": "Not found"})
    do_GET = do_POST = handle_any
print("ready", flush=True)
ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
PY
python3 "$TMP/server.py" "$TMP" "$PORT" "$KEY" > "$TMP/server.log" 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null; rm -rf "$TMP"' EXIT
for _ in $(seq 1 30); do grep -q ready "$TMP/server.log" && break; sleep 0.3; done

# run a function of the installed app and print its answer as JSON
# chạy một hàm của app đã cài và in câu trả lời dạng JSON
app() { (cd "$APP" && python3 -c 'import importlib.util, json, sys; s = importlib.util.spec_from_file_location("i", "ai-worker-indicator.py"); m = importlib.util.module_from_spec(s); s.loader.exec_module(m); print(json.dumps(eval(sys.argv[1])))' "$1"); }

check "without the mark the icon is the managers' one" '[ "$(app "m.STAFF")" = false ]'
echo 1 > "$HOME/.config/ai-worker/menubar-staff"
check "with the mark, a copy in the person's folder is in staff mode" '[ "$(app "m.STAFF")" = true ]'
# a menubar.json of the person naming another server does not move the staff copy away from the installer's address
# menubar.json của người dùng ghi máy chủ khác không kéo bản nhân viên rời địa chỉ bộ cài ghi
echo '{"server": "https://other.example.com"}' > "$HOME/.config/ai-worker/menubar.json"
ONCE="$(cd "$APP" && python3 ai-worker-indicator.py --once)"
check "--once shows the staff view on the installer's server" 'echo "$ONCE" | python3 -c "import json, sys; v = json.load(sys.stdin); sys.exit(0 if v[\"state\"] == \"staff\" and v[\"server\"] == \"http://127.0.0.1:$PORT\" and v[\"key\"] is True else 1)"'
check "the usage line gives today's time" 'echo "$ONCE" | grep -Eq "\"sent\": \"Usage sent at [0-9]{2}:[0-9]{2}\""'
check "a staff computer starts in English, whatever the package says" 'echo "$ONCE" | grep -q "\"lang\": \"en\""'
check "Open board is empty before Claude has copied the page" 'echo "$ONCE" | grep -q "\"board\": \"\""'
mkdir -p "$HOME/.local/share/ai-worker" && echo '<html></html>' > "$HOME/.local/share/ai-worker/index.html"
check "Open board finds the page /me opens" '[ "$(app "m.board_page()")" = "\"$HOME/.local/share/ai-worker/index.html\"" ]'
check "a chosen language wins" '[ "$(echo "{\"lang\": \"vi\"}" > "$HOME/.config/ai-worker/menubar.json"; app "m.core.LANG")" = "\"vi\"" ]'
echo '{"server": "https://other.example.com"}' > "$HOME/.config/ai-worker/menubar.json"
check "the Tunnel line: connected" '[[ "$(app "m.tunnel_line({\"on\": True, \"handshake\": 1000}, now=1060)")" == "\"Connected at "* ]]'
check "the Tunnel line: waiting for the server" '[ "$(app "m.tunnel_line({\"on\": True, \"handshake\": 0}, now=1060)")" = "\"Connecting\u2026\"" ]'
check "the Tunnel line: off by itself" '[[ "$(app "m.tunnel_line({\"on\": False, \"stopped\": \"no-handshake\", \"stoppedAt\": 1000})")" == "\"Turned off by itself at "* ]]'
check "the Tunnel line: off by hand says nothing" '[ "$(app "m.tunnel_line({\"on\": False})")" = "\"\"" ]'
# letting admins in without asking: lengths past the board's limit are greyed out, 0 turns the item off, no door no item
# cho quản trị vào không cần hỏi: thời lượng quá mức bảng cho phép thì mờ, 0 thì tắt mục, không có cửa thì không có mục
check "the door: lengths past the limit are greyed out" '[ "$(app "[a for _, a, ok in m.door_choices({\"until\": 0, \"max\": 14400}) if ok]")" = "[\"3600\", \"14400\", \"today\"]" ]'
check "the door: turned off by the admins" '[ "$(app "m.door_choices({\"until\": 0, \"max\": 0})")" = "[]" ]'
check "the door: none without the Tunnel's door" '[ "$(app "m.door_choices(None)")" = "null" ]'
check "the door: 10 minutes before the end" '[ "$(app "[t for t, _ in m.door_notes({\"until\": 5000}, {\"until\": 5000}, now=4500)]")" = "[\"Admins can come in without asking\"]" ]'
check "the door: told once at the end" '[ "$(app "len(m.door_notes({\"until\": 5000, \"warned\": True}, {\"until\": 0}, now=5001))")" = 1 ]'
check "the door: a session while it is open" '[ "$(app "[t for t, _ in m.door_notes({\"until\": 9000, \"warned\": True}, {\"until\": 9000, \"session\": True}, now=10)]")" = "[\"An admin is controlling this computer\"]" ]'
check "a newer signed app is seen with the computer's key" 'echo "$ONCE" | grep -q "\"update\": \"2.1\""'
check "no request carried an Origin header" '! grep -v "origin=-" "$TMP/requests.log"'
check "another day shows the date" '[[ "$(app "m.last_sent_line(now=$NOW_MS / 1000 + 2 * 86400)")" =~ ^\"Usage\ sent\ at\ [0-9]{2}/[0-9]{2}\ [0-9]{2}:[0-9]{2}\"$ ]]'
UNTIL=$((NOW_MS + 3600000))
echo "{\"shareRefused\": {\"until\": $UNTIL}}" > "$HOME/.claude/plugins/store/ai-worker_three.json"
check "a refusal still running wins" '[ "$(app "m.last_sent_line()")" = "\"The team board is not taking this computer'"'"'s usage\"" ]'
rm "$HOME/.claude/plugins/store/ai-worker_three.json"

S="\"http://127.0.0.1:$PORT\""
# the update: fetched with the computer's key and no ticket, then the helper swaps the files in the person's own folder as them
# bản cập nhật: lấy bằng khoá của máy, không vé, rồi chương trình phụ thay file trong thư mục riêng của người dùng bằng tài khoản của họ
FOLDER="$(app "m.fetch_update($S, \"2.1\", key=m.device_key())" | tr -d '"')"
check "the package is fetched with the computer's key and checked" '[ -s "$FOLDER/package.tar" ]'
check "it asked /app/staff/linux/package" 'grep -q "GET /app/staff/linux/package origin=-" "$TMP/requests.log"'
check "a staff copy may update itself without pkexec" '[ "$(PATH=/usr/bin:/bin app "m.can_update_itself()")" = true ]'
python3 "$APP/update-helper" "$FOLDER/package.tar" "$FOLDER/manifest" "$FOLDER/manifest.sig" > "$TMP/helper.log" 2>&1
check "the helper installs into its own folder" 'cmp -s "$APP/ai-worker.1m.py" "$TMP/new/ai-worker.1m.py" && grep -q "\"version\": \"2.1\"" "$APP/config.json" && grep -q "127.0.0.1:$PORT" "$APP/config.json"'
check "nothing newer once updated" '[ "$(app "m.staff_update_version($S)")" = "\"\"" ]'
exit $fail
