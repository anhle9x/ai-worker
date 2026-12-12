package main

// The server side of Tunnel: `aiw-tunnel server <folder>` runs the board server's end of the tunnel (Linux only, server_linux.go),
// in place of a kernel card set up by other tools. The folder (tunnel-server.sh makes it, /etc/ai-worker-tunnel-server) holds:
//   server.conf   the server's private key, its UDP port and its address in the tunnel (10.99.0.1/24); read once at start
//   devices.conf  the admins' devices tunnel-server.sh added (phones, computers): one [Peer] block each, a "# name" line, PublicKey,
//                 and AllowedIPs one /32 from 10.99.0.2 to .127; read again whenever it changes
// and the board's own list of computers (DATA_DIR/tunnel/peers, written by board/tunnel.py) is read whenever it changes too.
// The board's list is written by the web process, so nothing in it is trusted: the same rules tunnel-peers.sh held, line for line
// (boardPeers below). This file holds only what can be tried on any system; server_test.go tries it.
// Phía máy chủ của Tunnel: `aiw-tunnel server <thư mục>` chạy đầu máy chủ bảng của đường hầm (chỉ Linux, server_linux.go),
// thay cho một card kernel do công cụ khác dựng. Thư mục (tunnel-server.sh tạo, /etc/ai-worker-tunnel-server) gồm:
//   server.conf   khoá riêng của máy chủ, cổng UDP và địa chỉ của nó trong đường hầm (10.99.0.1/24); đọc một lần lúc bật
//   devices.conf  các thiết bị của quản trị do tunnel-server.sh thêm (điện thoại, máy tính): mỗi thiết bị một khối [Peer], một dòng
//                 "# tên", PublicKey, và AllowedIPs một /32 từ 10.99.0.2 tới .127; đọc lại mỗi khi file đổi
// còn danh sách máy của bảng (DATA_DIR/tunnel/peers, board/tunnel.py ghi) cũng được đọc lại mỗi khi đổi.
// Danh sách của bảng do tiến trình web ghi, nên không tin gì trong đó: đúng các quy tắc tunnel-peers.sh từng giữ, từng dòng
// (boardPeers bên dưới). File này chỉ chứa phần thử được trên mọi hệ; server_test.go thử nó.

import (
	"bufio"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/netip"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
)

const (
	// the card the server makes; apart from aiw0, the computers' own card
	// card máy chủ tạo; khác với aiw0, card của các máy khách
	serverIface = "aiws0"
	// at most this many computers from the board's list, whatever the board says (board/tunnel.py MAX_DEVICES is the same)
	// tối đa bấy nhiêu máy từ danh sách của bảng, dù bảng nói gì (board/tunnel.py MAX_DEVICES cũng vậy)
	boardMax      = 64
	boardMaxBytes = 4096
	// the default places; the service's unit can set others (TUNNEL_PEERS_FILE, RUNTIME_DIRECTORY)
	// các chỗ mặc định; unit của dịch vụ có thể đặt chỗ khác (TUNNEL_PEERS_FILE, RUNTIME_DIRECTORY)
	defaultBoardList = "/opt/ai-worker/data/tunnel/peers"
	defaultStatusDir = "/run/ai-worker-tunnel-server"
)

var (
	// the tunnel's network and the server's own address in it: the board (10.99.0.x) and Caddy count on it
	// mạng của đường hầm và địa chỉ của chính máy chủ trong đó: bảng (10.99.0.x) và Caddy dựa vào nó
	tunnelNet     = netip.MustParsePrefix("10.99.0.0/24")
	serverAddress = netip.MustParsePrefix("10.99.0.1/24")
	// a line of the board's list: an address .128 to .254, one space, a public key (the last character before = is one a real key can end in)
	// một dòng của danh sách bảng: địa chỉ .128 tới .254, một dấu cách, một khoá công khai (ký tự trước dấu = là ký tự khoá thật có thể kết thúc)
	boardLine = regexp.MustCompile(`^10\.99\.0\.(12[89]|1[3-9][0-9]|2[0-4][0-9]|25[0-4]) [A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$`)
	publicKey = regexp.MustCompile(`^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$`)
)

// adminRange says whether a is one of the addresses tunnel-server.sh gives (10.99.0.2 to .127); boardRange, one the board gives.
// adminRange cho biết a có là địa chỉ tunnel-server.sh cấp (10.99.0.2 tới .127) không; boardRange, địa chỉ bảng cấp.
func adminRange(a netip.Addr) bool {
	return tunnelNet.Contains(a) && a.As4()[3] >= 2 && a.As4()[3] <= 127
}

func boardRange(a netip.Addr) bool {
	return tunnelNet.Contains(a) && a.As4()[3] >= 128 && a.As4()[3] <= 254
}

type serverConf struct {
	privateKey []byte
	publicKey  string
	port       int
	address    netip.Prefix
}

// peerEntry is one device in the tunnel: from devices.conf (with a name) or from the board's list.
// peerEntry là một thiết bị trong đường hầm: từ devices.conf (có tên) hoặc từ danh sách của bảng.
type peerEntry struct {
	name string
	key  string
	addr netip.Addr
}

// privateFile refuses a link and a file others may read: the folder holds the server's private key.
// privateFile từ chối liên kết và file người khác đọc được: thư mục chứa khoá riêng của máy chủ.
func privateFile(path string) error {
	st, err := os.Lstat(path)
	if err != nil {
		return err
	}
	if !st.Mode().IsRegular() {
		return fmt.Errorf("%s is not a regular file", path)
	}
	if st.Mode().Perm()&0o007 != 0 {
		return fmt.Errorf("%s can be read by others: chmod 640 %s", path, path)
	}
	return nil
}

// confLines reads key = value lines, with the section each sits in and the comment lines before it. At most 64 KiB.
// confLines đọc các dòng khoá = giá trị, kèm phần mà mỗi dòng nằm trong và các dòng chú thích phía trước. Tối đa 64 KiB.
type confLine struct {
	section, key, value string
	n                   int
}

func readConf(path string, onComment func(section, text string, n int)) ([]confLine, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	var out []confLine
	section := ""
	s := bufio.NewScanner(io.LimitReader(f, 64<<10))
	n := 0
	for s.Scan() {
		n++
		line := strings.TrimSpace(s.Text())
		switch {
		case line == "":
		case strings.HasPrefix(line, "#"):
			if onComment != nil {
				onComment(section, strings.TrimSpace(strings.TrimPrefix(line, "#")), n)
			}
		case strings.HasPrefix(line, "["):
			if line != "[Interface]" && line != "[Peer]" {
				return nil, fmt.Errorf("%s line %d: unknown section %s", filepath.Base(path), n, line)
			}
			section = line
			out = append(out, confLine{section: section, n: n})
		default:
			k, v, ok := strings.Cut(line, "=")
			if !ok {
				return nil, fmt.Errorf("%s line %d: not key = value", filepath.Base(path), n)
			}
			out = append(out, confLine{section: section, key: strings.ToLower(strings.TrimSpace(k)), value: strings.TrimSpace(v), n: n})
		}
	}
	return out, s.Err()
}

func decodeKey(b64 string) ([]byte, error) {
	b, err := base64.StdEncoding.DecodeString(b64)
	if err != nil || len(b) != 32 || base64.StdEncoding.EncodeToString(b) != b64 {
		return nil, errors.New("malformed key (44 base64 characters ending in =)")
	}
	return b, nil
}

// readServerConf reads server.conf: [Interface] with PrivateKey, ListenPort and Address only.
// readServerConf đọc server.conf: [Interface] chỉ có PrivateKey, ListenPort và Address.
func readServerConf(path string) (*serverConf, error) {
	if err := privateFile(path); err != nil {
		return nil, err
	}
	lines, err := readConf(path, nil)
	if err != nil {
		return nil, err
	}
	c := &serverConf{}
	for _, l := range lines {
		if l.key == "" {
			if l.section != "[Interface]" {
				return nil, fmt.Errorf("server.conf line %d: only [Interface] belongs here; devices go in devices.conf", l.n)
			}
			continue
		}
		if l.section != "[Interface]" {
			return nil, fmt.Errorf("server.conf line %d: outside [Interface]", l.n)
		}
		switch l.key {
		case "privatekey":
			if c.privateKey, err = decodeKey(l.value); err != nil {
				return nil, fmt.Errorf("server.conf PrivateKey: %w", err)
			}
		case "listenport":
			if c.port, err = strconv.Atoi(l.value); err != nil || c.port < 1 || c.port > 65535 {
				return nil, fmt.Errorf("server.conf ListenPort: not a port: %q", l.value)
			}
		case "address":
			if c.address, err = netip.ParsePrefix(l.value); err != nil || c.address != serverAddress {
				return nil, fmt.Errorf("server.conf Address: must be %s, not %q", serverAddress, l.value)
			}
		default:
			return nil, fmt.Errorf("server.conf line %d: unknown setting %q", l.n, l.key)
		}
	}
	if c.privateKey == nil || c.port == 0 || !c.address.IsValid() {
		return nil, errors.New("server.conf needs PrivateKey, ListenPort and Address")
	}
	if c.publicKey, err = publicOf(c.privateKey); err != nil {
		return nil, err
	}
	return c, nil
}

// readDevices reads devices.conf; a missing file is no device. One bad block and the whole file is refused.
// readDevices đọc devices.conf; thiếu file là không có thiết bị nào. Sai một khối là cả file bị từ chối.
func readDevices(path, serverKey string) ([]peerEntry, error) {
	if _, err := os.Lstat(path); errors.Is(err, os.ErrNotExist) {
		return nil, nil
	}
	if err := privateFile(path); err != nil {
		return nil, err
	}
	var out []peerEntry
	var cur *peerEntry
	var curAllowed string
	start := 0
	finish := func() error {
		if cur == nil {
			return nil
		}
		if cur.key == "" {
			return fmt.Errorf("devices.conf: the block at line %d has no PublicKey", start)
		}
		p, err := netip.ParsePrefix(curAllowed)
		if err != nil || p.Bits() != 32 || !p.Addr().Is4() || !adminRange(p.Addr()) {
			return fmt.Errorf("devices.conf: the block at line %d needs AllowedIPs one address 10.99.0.2/32 to 10.99.0.127/32, not %q", start, curAllowed)
		}
		cur.addr = p.Addr()
		for _, e := range out {
			if e.key == cur.key {
				return fmt.Errorf("devices.conf: the key at line %d is there twice", start)
			}
			if e.addr == cur.addr {
				return fmt.Errorf("devices.conf: %s is there twice", cur.addr)
			}
		}
		if cur.key == serverKey {
			return fmt.Errorf("devices.conf: the block at line %d holds the server's own key", start)
		}
		out = append(out, *cur)
		cur = nil
		return nil
	}
	var names = map[int]string{}
	lines, err := readConf(path, func(section, text string, n int) {
		if section == "[Peer]" && text != "" {
			names[n] = text
		}
	})
	if err != nil {
		return nil, err
	}
	// the first comment inside a block names it
	// chú thích đầu tiên trong một khối là tên của nó
	commentAfter := func(from, to int) string {
		for n := from; n < to; n++ {
			if s, ok := names[n]; ok {
				return s
			}
		}
		return ""
	}
	for i, l := range lines {
		if l.key == "" {
			if err := finish(); err != nil {
				return nil, err
			}
			if l.section != "[Peer]" {
				return nil, fmt.Errorf("devices.conf line %d: only [Peer] blocks belong here", l.n)
			}
			end := 1 << 30
			for _, next := range lines[i+1:] {
				if next.key == "" {
					end = next.n
					break
				}
			}
			cur, curAllowed, start = &peerEntry{name: commentAfter(l.n, end)}, "", l.n
			continue
		}
		if cur == nil {
			return nil, fmt.Errorf("devices.conf line %d: outside a [Peer] block", l.n)
		}
		switch l.key {
		case "publickey":
			if cur.key != "" || !publicKey.MatchString(l.value) {
				return nil, fmt.Errorf("devices.conf line %d: PublicKey must be one key of 44 characters ending in =", l.n)
			}
			cur.key = l.value
		case "allowedips":
			if curAllowed != "" {
				return nil, fmt.Errorf("devices.conf line %d: AllowedIPs twice", l.n)
			}
			curAllowed = l.value
		default:
			return nil, fmt.Errorf("devices.conf line %d: unknown setting %q (only PublicKey and AllowedIPs)", l.n, l.key)
		}
	}
	if err := finish(); err != nil {
		return nil, err
	}
	return out, nil
}

// boardPeers reads the board's list with the rules tunnel-peers.sh held: a regular file (not a link) of at most 4096 bytes, at most 64
// lines, each "address key" with the address from .128 to .254, no address or key twice. Missing or empty: no computer.
// Any fault and the whole list is refused (the caller then keeps the computers it had).
// boardPeers đọc danh sách của bảng theo đúng quy tắc tunnel-peers.sh từng giữ: file thường (không phải liên kết) tối đa 4096 byte, tối đa
// 64 dòng, mỗi dòng "địa chỉ khoá" với địa chỉ từ .128 tới .254, không địa chỉ hay khoá nào hai lần. Thiếu hay rỗng: không có máy nào.
// Sai bất cứ chỗ nào là cả danh sách bị từ chối (bên gọi khi đó giữ các máy đang có).
func boardPeers(path string) ([]peerEntry, error) {
	st, err := os.Lstat(path)
	if errors.Is(err, os.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	if !st.Mode().IsRegular() || st.Size() > boardMaxBytes {
		return nil, fmt.Errorf("refused %s: not a small regular file", path)
	}
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	if len(b) > boardMaxBytes {
		return nil, fmt.Errorf("refused %s: not a small regular file", path)
	}
	// as the shell's $(cat) did: the newlines at the end do not count
	// như $(cat) của shell: các dấu xuống dòng ở cuối không tính
	text := strings.TrimRight(string(b), "\n")
	if text == "" {
		return nil, nil
	}
	lines := strings.Split(text, "\n")
	bad := fmt.Errorf("refused %s: a line is not 'address key' in range, too many lines, or an address or key twice", path)
	if len(lines) > boardMax {
		return nil, bad
	}
	var out []peerEntry
	seen := map[string]bool{}
	for _, l := range lines {
		if !boardLine.MatchString(l) {
			return nil, bad
		}
		a, k, _ := strings.Cut(l, " ")
		if seen[a] || seen[k] {
			return nil, bad
		}
		seen[a], seen[k] = true, true
		out = append(out, peerEntry{key: k, addr: netip.MustParseAddr(a)})
	}
	return out, nil
}

// wanted joins the two lists into the peers the card should have: every admin device, then each computer of the board whose key is
// neither the server's own nor an admin device's (those are skipped, and named in skipped).
// wanted gộp hai danh sách thành các peer card cần có: mọi thiết bị của quản trị, rồi từng máy của bảng có khoá không phải của chính máy chủ
// hay của một thiết bị quản trị (những máy đó bị bỏ qua, và nêu trong skipped).
func wanted(serverKey string, devices, board []peerEntry) (want map[string]netip.Addr, skipped []string) {
	want = map[string]netip.Addr{}
	for _, d := range devices {
		want[d.key] = d.addr
	}
	for _, b := range board {
		if _, taken := want[b.key]; taken || b.key == serverKey {
			skipped = append(skipped, b.addr.String())
			continue
		}
		want[b.key] = b.addr
	}
	return want, skipped
}

// livePeer is one peer as the library reports it over UAPI.
// livePeer là một peer như thư viện báo qua UAPI.
type livePeer struct {
	allowed   []string
	handshake int64
}

// parseIpcGet reads the peers out of the library's UAPI text. The private key line of the same text is skipped and never kept.
// parseIpcGet đọc các peer ra khỏi chuỗi UAPI của thư viện. Dòng khoá riêng trong cùng chuỗi bị bỏ qua, không bao giờ được giữ.
func parseIpcGet(s string) map[string]*livePeer {
	out := map[string]*livePeer{}
	var cur *livePeer
	for _, l := range strings.Split(s, "\n") {
		k, v, _ := strings.Cut(l, "=")
		switch k {
		case "public_key":
			b, err := hex.DecodeString(v)
			if err != nil || len(b) != 32 {
				cur = nil
				continue
			}
			cur = &livePeer{}
			out[base64.StdEncoding.EncodeToString(b)] = cur
		case "allowed_ip":
			if cur != nil {
				cur.allowed = append(cur.allowed, v)
			}
		case "last_handshake_time_sec":
			if cur != nil {
				cur.handshake, _ = strconv.ParseInt(v, 10, 64)
			}
		}
	}
	return out
}

func b64hex(k string) string {
	b, _ := base64.StdEncoding.DecodeString(k)
	return hex.EncodeToString(b)
}

// changes is the UAPI text that turns the live peers into the wanted ones: a peer not wanted is removed, a wanted one missing or with
// other addresses is set to its one /32. Peers already right are not touched, so their tunnel never drops. Empty when nothing changes.
// changes là chuỗi UAPI biến các peer đang có thành các peer mong muốn: peer không còn muốn thì gỡ, peer muốn mà thiếu hay có địa chỉ
// khác thì đặt đúng một /32 của nó. Peer đã đúng không bị đụng, nên đường hầm của chúng không bao giờ rớt. Rỗng khi không có gì đổi.
func changes(live map[string]*livePeer, want map[string]netip.Addr) string {
	var b strings.Builder
	keys := make([]string, 0, len(live))
	for k := range live {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	for _, k := range keys {
		if _, ok := want[k]; !ok {
			fmt.Fprintf(&b, "public_key=%s\nremove=true\n", b64hex(k))
		}
	}
	keys = keys[:0]
	for k := range want {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	for _, k := range keys {
		p := netip.PrefixFrom(want[k], 32).String()
		if l, ok := live[k]; ok && len(l.allowed) == 1 && l.allowed[0] == p {
			continue
		}
		fmt.Fprintf(&b, "public_key=%s\nreplace_allowed_ips=true\nallowed_ip=%s\n", b64hex(k), p)
	}
	return b.String()
}

// serverStatus is what the board reads (board/tunnel.py server_status), in the same form tunnel-peers.sh wrote: the server's public key
// and port, the last handshake of each board computer, the keys of the other devices (so the board refuses them). devices adds the last
// handshake of each admin device, for tunnel-server.sh --status. Public facts only.
// serverStatus là thứ bảng đọc (board/tunnel.py server_status), cùng dạng tunnel-peers.sh từng ghi: khoá công khai và cổng của máy chủ,
// lần bắt tay gần nhất của mỗi máy của bảng, khoá của các thiết bị khác (để bảng từ chối chúng). devices thêm lần bắt tay gần nhất của mỗi
// thiết bị quản trị, cho tunnel-server.sh --status. Chỉ thông tin công khai.
type serverStatus struct {
	At         int64            `json:"at"`
	PublicKey  string           `json:"publicKey"`
	Port       int              `json:"port"`
	Handshakes map[string]int64 `json:"handshakes"`
	OtherKeys  []string         `json:"otherKeys"`
	Devices    map[string]int64 `json:"devices"`
}

func makeStatus(now int64, c *serverConf, live map[string]*livePeer) serverStatus {
	st := serverStatus{At: now, PublicKey: c.publicKey, Port: c.port, Handshakes: map[string]int64{}, OtherKeys: []string{}, Devices: map[string]int64{}}
	for k, p := range live {
		board := len(p.allowed) > 0
		for _, a := range p.allowed {
			pp, err := netip.ParsePrefix(a)
			if err != nil || pp.Bits() != 32 || !boardRange(pp.Addr()) {
				board = false
			}
		}
		if board {
			st.Handshakes[k] = p.handshake
		} else {
			st.OtherKeys = append(st.OtherKeys, k)
			st.Devices[k] = p.handshake
		}
	}
	sort.Strings(st.OtherKeys)
	return st
}

// writeStatus replaces dir/status whole, readable by the board's own user.
// writeStatus thay nguyên file dir/status, người dùng của bảng đọc được.
func writeStatus(dir string, st serverStatus) error {
	b, err := json.Marshal(st)
	if err != nil {
		return err
	}
	tmp := filepath.Join(dir, ".status.tmp")
	if err := os.WriteFile(tmp, append(b, '\n'), 0o644); err != nil {
		return err
	}
	if err := os.Chmod(tmp, 0o644); err != nil {
		return err
	}
	return os.Rename(tmp, filepath.Join(dir, "status"))
}

// serverCheck reads the folder as the service would and prints what tunnel-server.sh needs: the server's public key, port and address,
// and one line per admin device. devicesPath, when given, is tried in place of the folder's devices.conf (a new file before it replaces the old).
// serverCheck đọc thư mục như dịch vụ sẽ đọc và in những gì tunnel-server.sh cần: khoá công khai, cổng và địa chỉ của máy chủ,
// và mỗi thiết bị quản trị một dòng. devicesPath, khi có, được thử thay cho devices.conf của thư mục (file mới trước khi thay file cũ).
func serverCheck(dir, devicesPath string, w io.Writer) error {
	c, err := readServerConf(filepath.Join(dir, "server.conf"))
	if err != nil {
		return err
	}
	if devicesPath == "" {
		devicesPath = filepath.Join(dir, "devices.conf")
	}
	devs, err := readDevices(devicesPath, c.publicKey)
	if err != nil {
		return err
	}
	fmt.Fprintf(w, "publicKey=%s\nport=%d\naddress=%s\n", c.publicKey, c.port, c.address)
	for _, d := range devs {
		fmt.Fprintf(w, "device=%s %s %s\n", d.addr, d.key, d.name)
	}
	return nil
}

// serverShow prints each admin device with its last handshake, and how many board computers there are, from the service's status.
// serverShow in mỗi thiết bị quản trị kèm lần bắt tay gần nhất, và số máy của bảng, từ trạng thái của dịch vụ.
func serverShow(dir, statusPath string, now int64, w io.Writer) error {
	c, err := readServerConf(filepath.Join(dir, "server.conf"))
	if err != nil {
		return err
	}
	devs, err := readDevices(filepath.Join(dir, "devices.conf"), c.publicKey)
	if err != nil {
		return err
	}
	b, err := os.ReadFile(statusPath)
	if err != nil {
		return fmt.Errorf("the Tunnel server is not running (%w)", err)
	}
	var st serverStatus
	if err := json.Unmarshal(b, &st); err != nil {
		return err
	}
	ago := func(t int64) string {
		if t == 0 {
			return "never"
		}
		return fmt.Sprintf("%ds ago", now-t)
	}
	fmt.Fprintf(w, "Tunnel server: %s, port %d, key %s, status %ds old\n", c.address, st.Port, st.PublicKey, now-st.At)
	for _, d := range devs {
		fmt.Fprintf(w, "  %-15s %-24s last handshake %s\n", d.addr, d.name, ago(st.Devices[d.key]))
	}
	fmt.Fprintf(w, "  board computers: %d\n", len(st.Handshakes))
	return nil
}

// boardReplyRoute is the route that makes the server answer the board's computers (the upper half of the tunnel's /24, .128 to .255) from
// the board's own address: their Tunnel takes packets from that address only (board/tunnel.py gives them AllowedIPs = the board's IP/32).
// A program that answers from a socket bound to every address, as the Viewer's ID server does on UDP, would otherwise answer from the
// card's address (10.99.0.1) and the computer would drop every answer. from is the address the server reaches the Internet with, which is
// the one the board's name points to. Nil when the tunnel is not a /24 or from is not a public-looking IPv4 outside the tunnel.
// boardReplyRoute là route khiến máy chủ trả lời các máy của bảng (nửa trên của /24 đường hầm, .128 tới .255) bằng chính địa chỉ của
// bảng: Tunnel của các máy đó chỉ nhận gói từ địa chỉ đó (board/tunnel.py cho chúng AllowedIPs = IP bảng/32). Chương trình trả lời từ
// socket gắn mọi địa chỉ, như máy chủ ID của Viewer trên UDP, nếu không sẽ trả lời bằng địa chỉ của card (10.99.0.1) và máy sẽ bỏ mọi
// câu trả lời. from là địa chỉ máy chủ dùng để ra Internet, cũng là địa chỉ tên bảng trỏ tới. Nil khi đường hầm không phải /24 hoặc from
// không phải một IPv4 công khai nằm ngoài đường hầm.
func boardReplyRoute(tunnel netip.Prefix, from netip.Addr, iface string) []string {
	if !tunnel.Addr().Is4() || tunnel.Bits() != 24 || !from.Is4() || tunnel.Contains(from) ||
		from.IsLoopback() || from.IsUnspecified() || from.IsLinkLocalUnicast() || from.IsMulticast() {
		return nil
	}
	b := tunnel.Masked().Addr().As4()
	b[3] = 128
	return []string{"-4", "route", "replace", netip.PrefixFrom(netip.AddrFrom4(b), 25).String(), "dev", iface, "src", from.String()}
}
