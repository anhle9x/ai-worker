#!/bin/bash
# Tries server/tunnel-peers.sh against a fake `wg` that keeps the tunnel card's peers in a file: peers added and removed from the board's list, a
# tunnel-server.sh peer never touched, every bad list refused whole, the server's key and a tunnel-server.sh key skipped, the status file.
# tunnel-peers.sh serves only a server still on the older setup (before 0.71.0); the new server program does the same in Go (packaging/tunnel/server_test.go).
# Needs bash 4 or newer (Ubuntu's); no root, no tunnel. Run from the repository root: bash tests/linux/test-tunnel-peers.sh
# Thử server/tunnel-peers.sh với một `wg` giả giữ các peer của card đường hầm trong một file: peer được thêm và gỡ theo danh sách của bảng, peer
# của tunnel-server.sh không bao giờ bị đụng, mọi danh sách sai bị từ chối cả, khoá của máy chủ và khoá của tunnel-server.sh bị bỏ qua, file trạng thái.
# tunnel-peers.sh chỉ còn phục vụ máy chủ vẫn ở cách dựng cũ (trước 0.71.0); chương trình máy chủ mới làm cùng việc bằng Go (packaging/tunnel/server_test.go).
# Cần bash 4 trở lên (của Ubuntu); không cần root hay đường hầm. Chạy ở thư mục gốc repo: bash tests/linux/test-tunnel-peers.sh
set -u
errors=0
D=$(mktemp -d)
trap 'rm -rf "$D"' EXIT
SERVER=uO1GwhvggUqxAwnXmUKfet46u+Xf75chTenouIZyNE4=
PHONE=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
MAC1=gKjafXbB8VXBrOxm/U/eV1XppAU5lFU9WDOLN8bqa2U=
MAC2=BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBA=

# the fake wg: the card's peers are lines "key<TAB>ips" in $D/peers
# wg giả: các peer của card là các dòng "khoá<TAB>địa chỉ" trong $D/peers
cat > "$D/wg" <<'EOF'
#!/bin/bash
P="$(dirname "$0")/peers"
case "$1 $3" in
  "show public-key") echo uO1GwhvggUqxAwnXmUKfet46u+Xf75chTenouIZyNE4= ;;
  "show listen-port") echo 51820 ;;
  "show allowed-ips") cat "$P" ;;
  "show latest-handshakes") cut -f1 "$P" | sed 's/$/\t1796113000/' ;;
  "set peer")
    grep -v "^$4	" "$P" > "$P.n"
    [ "${5:-}" = remove ] || printf '%s\t%s\n' "$4" "$6" >> "$P.n"
    mv "$P.n" "$P" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$D/wg"
run() { WG="$D/wg" TUNNEL_PEERS_FILE="$D/want" TUNNEL_STATUS_DIR="$D/run" bash server/tunnel-peers.sh 2> "$D/err"; }
peers() { sort "$D/peers" | tr '\t' ' '; }
check() { if eval "$2"; then echo "  PASS  $1"; else echo "  FAIL  $1"; errors=$((errors + 1)); echo "---- peers"; cat "$D/peers"; cat "$D/err"; fi; }

printf '%s\t10.99.0.2/32\n' "$PHONE" > "$D/peers"
run
check "no list yet: the phone stays, status written" '[ "$(peers)" = "$PHONE 10.99.0.2/32" ] && grep -q "\"port\": 51820" "$D/run/status"'

printf '10.99.0.128 %s\n10.99.0.129 %s\n' "$MAC1" "$MAC2" > "$D/want"
run
check "two computers added, the phone kept" '[ "$(peers | wc -l)" = 3 ] && grep -q "$MAC1 10.99.0.128/32" <(peers) && grep -q "$MAC2 10.99.0.129/32" <(peers)'
check "status: server key, handshakes of managed peers, the phone as another key" 'python3 -c "import json,sys; s=json.load(open(sys.argv[1])); assert s[\"publicKey\"]==sys.argv[2] and set(s[\"handshakes\"])=={sys.argv[3],sys.argv[4]} and s[\"otherKeys\"]==[sys.argv[5]]" "$D/run/status" "$SERVER" "$MAC1" "$MAC2" "$PHONE"'

printf '10.99.0.129 %s\n' "$MAC2" > "$D/want"
run
check "one revoked: removed, the others kept" '[ "$(peers | wc -l)" = 2 ] && ! grep -q "$MAC1" "$D/peers" && grep -q "$PHONE" "$D/peers"'

before=$(peers)
for bad in "10.99.0.2 $MAC1" "10.99.0.255 $MAC1" "10.99.0.130 short=" "10.99.0.130/24 $MAC1" "10.99.0.130 $MAC1 extra" \
           "$(printf '10.99.0.130 %s\n10.99.0.131 %s' "$MAC1" "$MAC1")" "$(printf '10.99.0.130 %s\n10.99.0.130 %s' "$MAC1" "$MAC2")" "0.0.0.0 $MAC1"; do
  printf '%s\n' "$bad" > "$D/want"
  run
  check "bad list refused whole: $(printf '%s' "$bad" | head -1 | cut -c1-40)" '[ "$(peers)" = "$before" ]'
done
python3 -c 'import string; a=string.ascii_letters; [print("10.99.0.%d %s" % (128 + i, "C" * 40 + a[i] + a[i] + "A=")) for i in range(17)]' > "$D/want"
run
check "more than 16 lines refused whole" '[ "$(peers)" = "$before" ]'

ln -sf /etc/hostname "$D/want.link"; rm -f "$D/want"; ln -s "$D/want.link" "$D/want"
run
check "a link instead of a file is refused" '[ "$(peers)" = "$before" ]'
rm -f "$D/want" "$D/want.link"

printf '10.99.0.130 %s\n10.99.0.131 %s\n10.99.0.132 %s\n' "$SERVER" "$PHONE" "$MAC1" > "$D/want"
run
check "the server's key and the phone's key skipped, the good line taken" 'grep -q "$MAC1 10.99.0.132/32" <(peers) && [ "$(grep -c "$PHONE" "$D/peers")" = 1 ] && ! grep -q "$SERVER" "$D/peers" && grep -q "$PHONE 10.99.0.2/32" <(peers)'

: > "$D/want"
run
check "an empty list removes every managed peer, never the phone" '[ "$(peers)" = "$PHONE 10.99.0.2/32" ]'

echo
if [ "$errors" = 0 ]; then echo "ALL PASS"; else echo "$errors FAILED"; exit 1; fi
