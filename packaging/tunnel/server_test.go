package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/netip"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// The cases tests/linux/test-tunnel-peers.sh tried on tunnel-peers.sh, now on the server's own reading of the lists.
// Các ca tests/linux/test-tunnel-peers.sh từng thử với tunnel-peers.sh, nay với chính phần đọc danh sách của máy chủ.

const (
	serverPriv = "YEocP0e2o1WT5GlvBvQzVF7EeR6Z9UvHzVz1yZ1b0Wg="
	phoneKey   = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
	mac1Key    = "gKjafXbB8VXBrOxm/U/eV1XppAU5lFU9WDOLN8bqa2U="
	mac2Key    = "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBA="
)

func writeFile(t *testing.T, path, text string, mode os.FileMode) {
	t.Helper()
	if err := os.WriteFile(path, []byte(text), mode); err != nil {
		t.Fatal(err)
	}
	if err := os.Chmod(path, mode); err != nil {
		t.Fatal(err)
	}
}

func serverDir(t *testing.T) (string, *serverConf) {
	t.Helper()
	dir := t.TempDir()
	writeFile(t, filepath.Join(dir, "server.conf"), "[Interface]\nPrivateKey = "+serverPriv+"\nListenPort = 51820\nAddress = 10.99.0.1/24\n", 0o640)
	c, err := readServerConf(filepath.Join(dir, "server.conf"))
	if err != nil {
		t.Fatal(err)
	}
	return dir, c
}

func TestServerConf(t *testing.T) {
	dir, c := serverDir(t)
	if c.port != 51820 || c.address.String() != "10.99.0.1/24" || !publicKey.MatchString(c.publicKey) {
		t.Fatalf("read %+v", c)
	}
	bad := map[string]string{
		"readable by others":   "",
		"another address":      "[Interface]\nPrivateKey = " + serverPriv + "\nListenPort = 51820\nAddress = 10.98.0.1/24\n",
		"no port":              "[Interface]\nPrivateKey = " + serverPriv + "\nAddress = 10.99.0.1/24\n",
		"a port out of range":  "[Interface]\nPrivateKey = " + serverPriv + "\nListenPort = 70000\nAddress = 10.99.0.1/24\n",
		"a short key":          "[Interface]\nPrivateKey = AAAA=\nListenPort = 51820\nAddress = 10.99.0.1/24\n",
		"an unknown setting":   "[Interface]\nPrivateKey = " + serverPriv + "\nListenPort = 51820\nAddress = 10.99.0.1/24\nPostUp = iptables -F\n",
		"a peer in the server": "[Interface]\nPrivateKey = " + serverPriv + "\nListenPort = 51820\nAddress = 10.99.0.1/24\n[Peer]\nPublicKey = " + phoneKey + "\n",
	}
	for name, text := range bad {
		p := filepath.Join(dir, "bad.conf")
		mode := os.FileMode(0o640)
		if text == "" {
			text, mode = "[Interface]\nPrivateKey = "+serverPriv+"\nListenPort = 51820\nAddress = 10.99.0.1/24\n", 0o644
		}
		writeFile(t, p, text, mode)
		if _, err := readServerConf(p); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
	link := filepath.Join(dir, "link.conf")
	os.Symlink(filepath.Join(dir, "server.conf"), link)
	if _, err := readServerConf(link); err == nil {
		t.Error("a link: accepted")
	}
}

func TestDevices(t *testing.T) {
	dir, c := serverDir(t)
	p := filepath.Join(dir, "devices.conf")
	if d, err := readDevices(p, c.publicKey); err != nil || len(d) != 0 {
		t.Fatalf("no file: %v %v", d, err)
	}
	// as tunnel-server.sh wrote them before, the first block's name with spaces
	// như tunnel-server.sh từng ghi, tên của khối đầu có dấu cách
	writeFile(t, p, "[Peer]\n# the admin's phone\nPublicKey = "+phoneKey+"\nAllowedIPs = 10.99.0.2/32\n\n[Peer]\n# mac-an\nPublicKey = "+mac2Key+"\nAllowedIPs = 10.99.0.3/32\n", 0o640)
	d, err := readDevices(p, c.publicKey)
	if err != nil || len(d) != 2 || d[0].name != "the admin's phone" || d[1].name != "mac-an" || d[1].addr.String() != "10.99.0.3" {
		t.Fatalf("read %+v %v", d, err)
	}
	bad := map[string]string{
		"a board address":    "[Peer]\nPublicKey = " + phoneKey + "\nAllowedIPs = 10.99.0.130/32\n",
		"the server address": "[Peer]\nPublicKey = " + phoneKey + "\nAllowedIPs = 10.99.0.1/32\n",
		"a whole network":    "[Peer]\nPublicKey = " + phoneKey + "\nAllowedIPs = 10.99.0.0/24\n",
		"everything":         "[Peer]\nPublicKey = " + phoneKey + "\nAllowedIPs = 0.0.0.0/0\n",
		"two addresses":      "[Peer]\nPublicKey = " + phoneKey + "\nAllowedIPs = 10.99.0.2/32, 10.99.0.3/32\n",
		"no key":             "[Peer]\nAllowedIPs = 10.99.0.2/32\n",
		"a key twice":        "[Peer]\nPublicKey = " + phoneKey + "\nAllowedIPs = 10.99.0.2/32\n[Peer]\nPublicKey = " + phoneKey + "\nAllowedIPs = 10.99.0.3/32\n",
		"an address twice":   "[Peer]\nPublicKey = " + phoneKey + "\nAllowedIPs = 10.99.0.2/32\n[Peer]\nPublicKey = " + mac1Key + "\nAllowedIPs = 10.99.0.2/32\n",
		"the server's key":   "[Peer]\nPublicKey = " + c.publicKey + "\nAllowedIPs = 10.99.0.2/32\n",
		"a shared secret":    "[Peer]\nPublicKey = " + phoneKey + "\nPresharedKey = " + mac1Key + "\nAllowedIPs = 10.99.0.2/32\n",
		"an [Interface]":     "[Interface]\nPrivateKey = " + serverPriv + "\n",
		"a line outside":     "PublicKey = " + phoneKey + "\n",
		"a malformed key":    "[Peer]\nPublicKey = " + phoneKey + "=\nAllowedIPs = 10.99.0.2/32\n",
	}
	for name, text := range bad {
		writeFile(t, p, text, 0o640)
		if _, err := readDevices(p, c.publicKey); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
	writeFile(t, p, "[Peer]\nPublicKey = "+phoneKey+"\nAllowedIPs = 10.99.0.2/32\n", 0o644)
	if _, err := readDevices(p, c.publicKey); err == nil {
		t.Error("readable by others: accepted")
	}
}

func TestBoardList(t *testing.T) {
	dir := t.TempDir()
	p := filepath.Join(dir, "peers")
	if b, err := boardPeers(p); err != nil || len(b) != 0 {
		t.Fatalf("no list yet: %v %v", b, err)
	}
	writeFile(t, p, fmt.Sprintf("10.99.0.128 %s\n10.99.0.129 %s\n", mac1Key, mac2Key), 0o640)
	b, err := boardPeers(p)
	if err != nil || len(b) != 2 || b[0].key != mac1Key || b[1].addr.String() != "10.99.0.129" {
		t.Fatalf("two computers: %+v %v", b, err)
	}
	writeFile(t, p, "", 0o640)
	if b, err := boardPeers(p); err != nil || len(b) != 0 {
		t.Fatalf("an empty list: %v %v", b, err)
	}
	for _, bad := range []string{
		"10.99.0.2 " + mac1Key, "10.99.0.255 " + mac1Key, "10.99.0.130 short=", "10.99.0.130/24 " + mac1Key, "10.99.0.130 " + mac1Key + " extra",
		"10.99.0.130 " + mac1Key + "\n10.99.0.131 " + mac1Key, "10.99.0.130 " + mac1Key + "\n10.99.0.130 " + mac2Key, "0.0.0.0 " + mac1Key,
		"10.99.0.130  " + mac1Key, " 10.99.0.130 " + mac1Key, "10.99.0.130 " + mac1Key + "\r", "10.99.0.130 " + mac1Key + "\n\n10.99.0.131 " + mac2Key,
		// a key whose last character no real key ends in
		// một khoá có ký tự cuối mà không khoá thật nào có
		"10.99.0.130 BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=",
	} {
		writeFile(t, p, bad+"\n", 0o640)
		if _, err := boardPeers(p); err == nil {
			t.Errorf("bad list accepted: %q", bad)
		}
	}
	// the whole ceiling (admins .128 to .191 and staff from .192) is taken; one more line and the list is refused
	// cả trần (quản trị .128 tới .191 và nhân viên từ .192) được nhận; thêm một dòng là cả danh sách bị từ chối
	letters := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
	lines := func(n int) string {
		var many strings.Builder
		for i := 0; i < n; i++ {
			fmt.Fprintf(&many, "10.99.0.%d %s%c%cA=\n", 128+i, strings.Repeat("C", 40), letters[i%52], letters[i/52])
		}
		return many.String()
	}
	writeFile(t, p, lines(boardMax), 0o640)
	if got, err := boardPeers(p); err != nil || len(got) != boardMax {
		t.Errorf("a full list of %d refused: %v", boardMax, err)
	}
	writeFile(t, p, lines(boardMax+1), 0o640)
	if _, err := boardPeers(p); err == nil {
		t.Errorf("more than %d lines accepted", boardMax)
	}
	writeFile(t, p, strings.Repeat("#", 5000), 0o640)
	if _, err := boardPeers(p); err == nil {
		t.Error("a big file accepted")
	}
	os.Remove(p)
	os.Symlink("/etc/hostname", p)
	if _, err := boardPeers(p); err == nil {
		t.Error("a link instead of a file accepted")
	}
}

func TestWantedAndChanges(t *testing.T) {
	_, c := serverDir(t)
	phone := peerEntry{name: "phone", key: phoneKey, addr: netip.MustParseAddr("10.99.0.2")}
	board := []peerEntry{
		{key: c.publicKey, addr: netip.MustParseAddr("10.99.0.130")},
		{key: phoneKey, addr: netip.MustParseAddr("10.99.0.131")},
		{key: mac1Key, addr: netip.MustParseAddr("10.99.0.132")},
	}
	want, skipped := wanted(c.publicKey, []peerEntry{phone}, board)
	if len(want) != 2 || want[phoneKey].String() != "10.99.0.2" || want[mac1Key].String() != "10.99.0.132" || strings.Join(skipped, " ") != "10.99.0.130 10.99.0.131" {
		t.Fatalf("the server's key and the phone's key skipped, the good line taken: %v %v", want, skipped)
	}

	// a peer already right is not touched; one gone is removed; one with another address is set again
	// peer đã đúng không bị đụng; peer không còn thì bị gỡ; peer có địa chỉ khác thì được đặt lại
	live := map[string]*livePeer{
		phoneKey: {allowed: []string{"10.99.0.2/32"}},
		mac1Key:  {allowed: []string{"10.99.0.140/32"}},
		mac2Key:  {allowed: []string{"10.99.0.129/32"}},
	}
	ch := changes(live, want)
	if strings.Contains(ch, b64hex(phoneKey)) {
		t.Errorf("the phone was touched: %s", ch)
	}
	if !strings.Contains(ch, "public_key="+b64hex(mac2Key)+"\nremove=true\n") {
		t.Errorf("mac2 not removed: %s", ch)
	}
	if !strings.Contains(ch, "public_key="+b64hex(mac1Key)+"\nreplace_allowed_ips=true\nallowed_ip=10.99.0.132/32\n") {
		t.Errorf("mac1 not set to its address: %s", ch)
	}
	live = map[string]*livePeer{phoneKey: {allowed: []string{"10.99.0.2/32"}}, mac1Key: {allowed: []string{"10.99.0.132/32"}}}
	if ch := changes(live, want); ch != "" {
		t.Errorf("nothing to change, yet: %s", ch)
	}
	// an empty board list removes every board computer, never the phone
	// danh sách bảng rỗng gỡ mọi máy của bảng, không bao giờ gỡ điện thoại
	want, _ = wanted(c.publicKey, []peerEntry{phone}, nil)
	if ch := changes(live, want); ch != "public_key="+b64hex(mac1Key)+"\nremove=true\n" {
		t.Errorf("empty list: %s", ch)
	}
}

func TestIpcAndStatus(t *testing.T) {
	_, c := serverDir(t)
	text := "private_key=" + strings.Repeat("ab", 32) + "\nlisten_port=51820\n" +
		"public_key=" + b64hex(phoneKey) + "\nlast_handshake_time_sec=1796113000\nallowed_ip=10.99.0.2/32\n" +
		"public_key=" + b64hex(mac1Key) + "\nlast_handshake_time_sec=1796113005\nallowed_ip=10.99.0.128/32\n" +
		"public_key=" + b64hex(mac2Key) + "\nlast_handshake_time_sec=0\nallowed_ip=10.99.0.129/32\nerrno=0\n"
	live := parseIpcGet(text)
	if len(live) != 3 || live[mac1Key].handshake != 1796113005 || live[phoneKey].allowed[0] != "10.99.0.2/32" {
		t.Fatalf("parsed %+v", live)
	}
	dir := t.TempDir()
	if err := writeStatus(dir, makeStatus(1796113010, c, live)); err != nil {
		t.Fatal(err)
	}
	b, _ := os.ReadFile(filepath.Join(dir, "status"))
	if bytes.Contains(b, []byte(serverPriv)) || bytes.Contains(b, []byte("private")) {
		t.Fatal("a private key in the status")
	}
	// read as board/tunnel.py does
	// đọc như board/tunnel.py đọc
	var st map[string]any
	if err := json.Unmarshal(b, &st); err != nil {
		t.Fatal(err)
	}
	hs := st["handshakes"].(map[string]any)
	if st["publicKey"] != c.publicKey || st["port"].(float64) != 51820 || st["at"].(float64) != 1796113010 ||
		len(hs) != 2 || hs[mac1Key].(float64) != 1796113005 || hs[mac2Key].(float64) != 0 {
		t.Errorf("status %s", b)
	}
	if other := st["otherKeys"].([]any); len(other) != 1 || other[0] != phoneKey {
		t.Errorf("the phone is not another key: %s", b)
	}
	if fi, _ := os.Stat(filepath.Join(dir, "status")); fi.Mode().Perm() != 0o644 {
		t.Errorf("status mode %v", fi.Mode())
	}
}

func TestServerCheckAndShow(t *testing.T) {
	dir, c := serverDir(t)
	writeFile(t, filepath.Join(dir, "devices.conf"), "[Peer]\n# phone\nPublicKey = "+phoneKey+"\nAllowedIPs = 10.99.0.2/32\n", 0o640)
	var out bytes.Buffer
	if err := serverCheck(dir, "", &out); err != nil {
		t.Fatal(err)
	}
	want := "publicKey=" + c.publicKey + "\nport=51820\naddress=10.99.0.1/24\ndevice=10.99.0.2 " + phoneKey + " phone\n"
	if out.String() != want {
		t.Errorf("check printed %q", out.String())
	}
	if strings.Contains(out.String(), serverPriv) {
		t.Error("the private key printed")
	}
	other := filepath.Join(dir, "try.conf")
	writeFile(t, other, "[Peer]\nPublicKey = "+phoneKey+"\nAllowedIPs = 10.99.0.200/32\n", 0o640)
	if err := serverCheck(dir, other, &out); err == nil {
		t.Error("a bad file to try: accepted")
	}
	st := filepath.Join(dir, "status")
	writeFile(t, st, `{"at": 1000, "publicKey": "`+c.publicKey+`", "port": 51820, "handshakes": {}, "otherKeys": [], "devices": {"`+phoneKey+`": 990}}`, 0o644)
	out.Reset()
	if err := serverShow(dir, st, 1000, &out); err != nil || !strings.Contains(out.String(), "phone") || !strings.Contains(out.String(), "10s ago") {
		t.Errorf("show: %v %s", err, out.String())
	}
}

// The board's computers are answered from the board's address, never from the card's: their Tunnel takes only that address.
// Các máy của bảng được trả lời bằng địa chỉ bảng, không bao giờ bằng địa chỉ card: Tunnel của chúng chỉ nhận địa chỉ đó.
func TestBoardReplyRoute(t *testing.T) {
	tun := netip.MustParsePrefix("10.99.0.1/24")
	got := strings.Join(boardReplyRoute(tun, netip.MustParseAddr("203.0.113.10"), "aiws0"), " ")
	if want := "-4 route replace 10.99.0.128/25 dev aiws0 src 203.0.113.10"; got != want {
		t.Fatalf("got %q, want %q", got, want)
	}
	for _, c := range []struct{ tun, from string }{
		{"10.99.0.1/24", "10.99.0.1"},   // the card itself
		{"10.99.0.1/24", "127.0.0.1"},   // no way out
		{"10.99.0.1/24", "::1"},         // not IPv4
		{"10.99.0.1/16", "203.0.113.5"}, // not the /24 the board's halves are cut from
	} {
		if r := boardReplyRoute(netip.MustParsePrefix(c.tun), netip.MustParseAddr(c.from), "aiws0"); r != nil {
			t.Errorf("%s from %s: want no route, got %v", c.tun, c.from, r)
		}
	}
}
