// An AI Worker tunnel for macOS: only the board server's own IP goes through it, so /admin opens from any network.
// Đường hầm AI Worker cho macOS: chỉ IP của chính máy chủ bảng đi qua nó, nên /admin mở được từ mọi mạng.
//
// The protocol and the cryptography come from an open-source library (LICENSES.txt), pinned in go.mod and not modified.
// This program reads a config, opens a utun card, hands the keys to the library over its UAPI text,
// adds one route for the server's IP, and removes both when it stops.
// Giao thức và mã hoá lấy từ một thư viện mã nguồn mở (LICENSES.txt), ghim trong go.mod, không sửa.
// Chương trình này đọc cấu hình, mở một card utun, đưa khoá cho thư viện qua chuỗi UAPI của nó,
// thêm một route cho IP của máy chủ, và gỡ cả hai khi dừng.
//
//	aiw-tunnel init <config>        make a private key on this Mac, write it to <config> (mode 600), print only the public key
//	sudo aiw-tunnel up <config>     run in this terminal until Ctrl+C
//	aiw-tunnel serve <config>       the background service (LaunchDaemon), switched on and off over a local socket
//	aiw-tunnel on | off | status    talk to that service (an admin of this Mac, or root)
//	aiw-tunnel pubkey               the service makes its key the first time and prints the public half
//	aiw-tunnel setup < lines        give the service the Address and [Peer] lines tunnel-server.sh printed
//	aiw-tunnel enroll <board> < invite   join with a one-time invite from /admin, then switch on
//	aiw-tunnel viewer-open <seconds>|today|off   a staff computer: let admins in without a click for a while (viewopen.go)
//	aiw-tunnel self-update <config>  a staff computer: the updater's own service puts a new Tunnel in place (tunnelupdate.go)
//
// On the board server (Linux), run by tunnel-server.sh and the ai-worker-tunnel-server service:
// Trên máy chủ bảng (Linux), do tunnel-server.sh và dịch vụ ai-worker-tunnel-server chạy:
//
//	aiw-tunnel server <folder>               the server's end of the tunnel (server_linux.go), until stopped
//	aiw-tunnel server-check <folder> [file]  read the folder as the service would (file: a devices.conf to try instead), print the facts
//	aiw-tunnel server-show <folder>          each admin device with its last handshake
//	aiw-tunnel genkey                        print a new private key
//	aiw-tunnel pubkey - < private key        print the public key of a private key read on stdin
package main

import (
	"bufio"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/netip"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"
)

// version is the tunnel's own number, set by build.sh / số bản của đường hầm, build.sh đặt
var version = "dev"

type config struct {
	privateKey string // hex
	address    netip.Prefix
	peerKey    string // hex
	// host:port as written; resolved each time the tunnel starts
	// như ghi trong file; phân giải mỗi lần bật
	endpoint  string
	allowed   []netip.Prefix
	keepalive int
}

func main() {
	var err error
	switch {
	case len(os.Args) == 3 && os.Args[1] == "init":
		err = initKey(os.Args[2])
	case len(os.Args) == 3 && os.Args[1] == "up":
		err = runForeground(os.Args[2])
	case len(os.Args) == 3 && os.Args[1] == "serve":
		err = serveMain(os.Args[2])
	case len(os.Args) == 3 && os.Args[1] == "self-update":
		// the updater, run by its own service from its own copy, never by hand (tunnelupdate.go)
		// bộ cập nhật, do dịch vụ riêng chạy từ bản sao riêng, không chạy tay (tunnelupdate.go)
		err = selfUpdateMain(os.Args[2])
	case len(os.Args) == 3 && os.Args[1] == "enroll":
		// the invite comes on stdin, so it never shows in the list of running programs
		// mã mời đi vào qua stdin, nên không hiện trong danh sách tiến trình đang chạy
		var code []byte
		if code, err = io.ReadAll(io.LimitReader(os.Stdin, 256)); err == nil {
			err = enroll(os.Args[2], string(code))
		}
		if err == nil {
			fmt.Println(`{"ok":true}`)
		}
	case len(os.Args) == 2 && os.Args[1] == "version":
		fmt.Println(version)
	case len(os.Args) == 3 && os.Args[1] == "server":
		err = runServer(os.Args[2])
	case (len(os.Args) == 3 || len(os.Args) == 4) && os.Args[1] == "server-check":
		devices := ""
		if len(os.Args) == 4 {
			devices = os.Args[3]
		}
		err = serverCheck(os.Args[2], devices, os.Stdout)
	case len(os.Args) == 3 && os.Args[1] == "server-show":
		dir := os.Getenv("AIW_TUNNEL_STATUS_DIR")
		if dir == "" {
			dir = defaultStatusDir
		}
		err = serverShow(os.Args[2], filepath.Join(dir, "status"), time.Now().Unix(), os.Stdout)
	case len(os.Args) == 2 && os.Args[1] == "genkey":
		// for a phone's keys and the server's own, in place of other tools; printed for a pipe, never for a file left behind
		// cho khoá của điện thoại và của chính máy chủ, thay cho công cụ khác; in ra cho một đường ống, không để lại file nào
		var priv []byte
		if priv, err = newPrivateKey(); err == nil {
			fmt.Println(base64.StdEncoding.EncodeToString(priv))
		}
	case len(os.Args) == 3 && os.Args[1] == "pubkey" && os.Args[2] == "-":
		var in []byte
		if in, err = io.ReadAll(io.LimitReader(os.Stdin, 256)); err == nil {
			var priv []byte
			if priv, err = decodeKey(strings.TrimSpace(string(in))); err == nil {
				var pub string
				if pub, err = publicOf(priv); err == nil {
					fmt.Println(pub)
				}
			}
		}
	case len(os.Args) == 2 && (os.Args[1] == "on" || os.Args[1] == "off" || os.Args[1] == "status" || os.Args[1] == "pubkey" || os.Args[1] == "setup"):
		var body []byte
		if os.Args[1] == "setup" {
			// the lines tunnel-server.sh printed, pasted or piped in / các dòng tunnel-server.sh in ra, dán hoặc đưa vào qua ống
			if body, err = io.ReadAll(io.LimitReader(os.Stdin, 16<<10)); err != nil {
				break
			}
		}
		var reply string
		reply, err = ask(os.Args[1], body)
		if err == nil {
			fmt.Println(reply)
		}
	case len(os.Args) == 3 && os.Args[1] == "viewer-open":
		// let admins in without a click: 3600, 14400, 28800 seconds, today or off (viewopen.go)
		// cho quản trị vào không cần bấm: 3600, 14400, 28800 giây, today hay off (viewopen.go)
		var reply string
		reply, err = ask("viewer-open "+os.Args[2], nil)
		if err == nil {
			fmt.Println(reply)
		}
	default:
		fmt.Fprintln(os.Stderr, "Usage: aiw-tunnel init <config> | sudo aiw-tunnel up <config> | aiw-tunnel serve <config> | aiw-tunnel self-update <config> | aiw-tunnel on|off|status|pubkey|version | aiw-tunnel viewer-open <seconds>|today|off | aiw-tunnel setup < lines from the server | aiw-tunnel enroll <board address> < invite | aiw-tunnel server <folder> | aiw-tunnel server-check <folder> [devices file] | aiw-tunnel server-show <folder> | aiw-tunnel genkey | aiw-tunnel pubkey - < private key")
		os.Exit(2)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(1)
	}
}

// initKey writes a new private key; the key never reaches the terminal, only its public half does.
// initKey ghi một khoá riêng mới; khoá không bao giờ ra terminal, chỉ nửa công khai của nó.
func initKey(path string) error {
	if _, err := os.Stat(path); err == nil {
		return fmt.Errorf("%s exists: not overwritten", path)
	}
	priv, err := newPrivateKey()
	if err != nil {
		return err
	}
	pub, err := publicOf(priv)
	if err != nil {
		return err
	}
	f, err := os.OpenFile(path, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o600)
	if err != nil {
		return err
	}
	_, err = fmt.Fprintf(f, "[Interface]\nPrivateKey = %s\n", base64.StdEncoding.EncodeToString(priv))
	if cerr := f.Close(); err == nil {
		err = cerr
	}
	if err != nil {
		return err
	}
	fmt.Println("Public key (paste it into tunnel-server.sh --add ... --key):")
	fmt.Println(pub)
	return nil
}

func keyHex(b64 string) (string, error) {
	b, err := base64.StdEncoding.DecodeString(b64)
	if err != nil || len(b) != 32 {
		return "", errors.New("malformed key (44 base64 characters)")
	}
	return hex.EncodeToString(b), nil
}

func parse(path string) (*config, error) {
	st, err := os.Stat(path)
	if err != nil {
		return nil, err
	}
	if err := checkPrivate(path, st); err != nil {
		return nil, err
	}
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	c := &config{}
	s := bufio.NewScanner(f)
	for s.Scan() {
		line := strings.TrimSpace(s.Text())
		if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, "[") {
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		if !ok {
			return nil, fmt.Errorf("odd line: %q", strings.SplitN(line, " ", 2)[0])
		}
		k, v = strings.TrimSpace(k), strings.TrimSpace(v)
		switch strings.ToLower(k) {
		case "privatekey":
			if c.privateKey, err = keyHex(v); err != nil {
				return nil, fmt.Errorf("PrivateKey: %w", err)
			}
		case "address":
			if c.address, err = netip.ParsePrefix(v); err != nil {
				return nil, fmt.Errorf("Address: %w", err)
			}
		case "publickey":
			if c.peerKey, err = keyHex(v); err != nil {
				return nil, fmt.Errorf("PublicKey: %w", err)
			}
		case "endpoint":
			c.endpoint = v
		case "allowedips":
			for _, p := range strings.Split(v, ",") {
				pp, err := netip.ParsePrefix(strings.TrimSpace(p))
				if err != nil {
					return nil, fmt.Errorf("AllowedIPs: %w", err)
				}
				c.allowed = append(c.allowed, pp)
			}
		case "persistentkeepalive":
			fmt.Sscan(v, &c.keepalive)
		}
	}
	if err := s.Err(); err != nil {
		return nil, err
	}
	if c.privateKey == "" || !c.address.IsValid() || c.peerKey == "" || c.endpoint == "" || len(c.allowed) == 0 {
		return nil, errors.New("Not set up yet: ask an admin to click Turn Tunnel on for this computer on the Admin page.")
	}
	return c, nil
}

func run(name string, args ...string) error {
	out, err := exec.Command(name, args...).CombinedOutput()
	if err != nil {
		return fmt.Errorf("%s %s: %v: %s", name, strings.Join(args, " "), err, strings.TrimSpace(string(out)))
	}
	return nil
}

func runForeground(path string) error {
	if !isAdmin() {
		return errors.New("run it with sudo (as an administrator on Windows)")
	}
	c, err := parse(path)
	if err != nil {
		return err
	}
	t0 := time.Now()
	t, err := startTunnel(c, func(s string) { fmt.Println(time.Now().Format("15:04:05"), s) })
	if err != nil {
		return err
	}
	fmt.Printf("On: %s address %s, route %v; encrypted packets leave by %s. Took %v. Ctrl+C to stop.\n",
		t.ifname, c.address, c.allowed, t.physName(), time.Since(t0).Round(time.Millisecond))
	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGINT, syscall.SIGTERM, syscall.SIGHUP)
	tick := time.NewTicker(5 * time.Second)
	defer tick.Stop()
	last := ""
	for {
		select {
		case <-sig:
			t.stop()
			fmt.Println("Removed the route and the card", t.ifname)
			return nil
		case <-t.dev.Wait():
			t.stop()
			return errors.New("the device stopped")
		case <-tick.C:
			st := t.status()
			s := fmt.Sprintf("last handshake %s, received %d bytes, sent %d bytes", hhmm(st.Handshake), st.Rx, st.Tx)
			if s != last {
				fmt.Println(time.Now().Format("15:04:05"), s)
				last = s
			}
		}
	}
}

func hhmm(sec int64) string {
	if sec == 0 {
		return "none yet"
	}
	return time.Unix(sec, 0).Format("15:04:05")
}
