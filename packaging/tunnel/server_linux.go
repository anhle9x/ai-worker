package main

import (
	"errors"
	"fmt"
	"log"
	"net"
	"net/netip"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"aiworker/tunnel/internal/core/conn"
	"aiworker/tunnel/internal/core/device"
	"aiworker/tunnel/internal/core/tun"
)

// The board server's end of the tunnel on Linux: one TUN card (aiws0) with the server's address, the library's device listening on the
// UDP port of server.conf, and the peers of devices.conf and the board's list. Run by the ai-worker-tunnel-server service as a user of its
// own that keeps only CAP_NET_ADMIN (to make the card and give it its address): the `ip` it runs inherits that right and nothing more.
// Đầu máy chủ bảng của đường hầm trên Linux: một card TUN (aiws0) mang địa chỉ của máy chủ, device của thư viện nghe ở cổng UDP trong
// server.conf, và các peer của devices.conf cùng danh sách của bảng. Dịch vụ ai-worker-tunnel-server chạy nó bằng một người dùng riêng
// chỉ giữ CAP_NET_ADMIN (để tạo card và gán địa chỉ): lệnh `ip` nó chạy thừa hưởng đúng quyền đó, không hơn.

// how often the two lists are looked at for a change, and how often everything is applied again and the status written
// bao lâu xem hai danh sách có đổi không một lần, và bao lâu áp lại mọi thứ và ghi trạng thái một lần
const (
	serverPoll  = 2 * time.Second
	serverRound = 10 * time.Second
)

type tunServer struct {
	conf        *serverConf
	dir         string
	boardList   string
	statusDir   string
	dev         *device.Device
	devices     []peerEntry
	board       []peerEntry
	lastFault   string
	lastSkipped string
	lastChange  string
}

// stamp is what tells a file changed: its size, time and inode, or nothing when it is missing.
// stamp là thứ cho biết file đã đổi: kích thước, thời điểm và inode của nó, hoặc rỗng khi thiếu file.
func stamp(path string) string {
	st, err := os.Lstat(path)
	if err != nil {
		return ""
	}
	var ino uint64
	if s, ok := st.Sys().(*syscall.Stat_t); ok {
		ino = s.Ino
	}
	return fmt.Sprintf("%d %d %d", st.Size(), st.ModTime().UnixNano(), ino)
}

func (s *tunServer) fault(msg string) {
	if msg != s.lastFault && msg != "" {
		log.Println(msg)
	}
	s.lastFault = msg
}

// reload reads both lists again; a list that fails keeps the peers it gave before.
// reload đọc lại cả hai danh sách; danh sách nào lỗi thì giữ các peer nó đã cho trước đó.
func (s *tunServer) reload() {
	var faults []string
	if devs, err := readDevices(filepath.Join(s.dir, "devices.conf"), s.conf.publicKey); err != nil {
		faults = append(faults, err.Error()+" (kept the devices as they were)")
	} else {
		s.devices = devs
	}
	if b, err := boardPeers(s.boardList); err != nil {
		faults = append(faults, err.Error()+" (kept the board's computers as they were)")
	} else {
		s.board = b
	}
	s.fault(strings.Join(faults, "; "))
}

// apply brings the card's peers to the wanted ones and writes the status.
// apply đưa các peer của card về đúng các peer mong muốn và ghi trạng thái.
func (s *tunServer) apply() {
	want, skipped := wanted(s.conf.publicKey, s.devices, s.board)
	if msg := strings.Join(skipped, ", "); msg != s.lastSkipped {
		if msg != "" {
			log.Println("skipped " + msg + ": key in use")
		}
		s.lastSkipped = msg
	}
	text, err := s.dev.IpcGet()
	if err != nil {
		log.Println("reading the device:", err)
		return
	}
	live := parseIpcGet(text)
	if ch := changes(live, want); ch != "" {
		if err := s.dev.IpcSet(ch); err != nil {
			log.Println("changing the peers:", err)
		}
		if text, err = s.dev.IpcGet(); err != nil {
			return
		}
		live = parseIpcGet(text)
		if msg := fmt.Sprintf("peers: %d devices, %d board computers", len(s.devices), len(want)-len(s.devices)); msg != s.lastChange {
			log.Println(msg)
			s.lastChange = msg
		}
	}
	if err := writeStatus(s.statusDir, makeStatus(time.Now().Unix(), s.conf, live)); err != nil {
		log.Println("writing the status:", err)
	}
}

func runServer(dir string) error {
	c, err := readServerConf(filepath.Join(dir, "server.conf"))
	if err != nil {
		return err
	}
	devs, err := readDevices(filepath.Join(dir, "devices.conf"), c.publicKey)
	if err != nil {
		return err
	}
	s := &tunServer{conf: c, dir: dir, devices: devs, boardList: os.Getenv("TUNNEL_PEERS_FILE"), statusDir: os.Getenv("RUNTIME_DIRECTORY")}
	if s.boardList == "" {
		s.boardList = defaultBoardList
	}
	if s.statusDir == "" {
		s.statusDir = defaultStatusDir
	}
	// systemd may give several folders, separated by ':'; the first is this one
	// systemd có thể đưa nhiều thư mục, cách nhau bằng ':'; thư mục đầu là của dịch vụ này
	s.statusDir, _, _ = strings.Cut(s.statusDir, ":")
	if err := os.MkdirAll(s.statusDir, 0o755); err != nil {
		return err
	}
	if s.board, err = boardPeers(s.boardList); err != nil {
		// at start there is nothing to keep: no board computer until the list is good again
		// lúc bật không có gì để giữ: không có máy nào của bảng cho tới khi danh sách đúng trở lại
		log.Println(err)
	}

	tdev, err := tun.CreateTUN(serverIface, 1420)
	if err != nil {
		return fmt.Errorf("creating %s: %w", serverIface, err)
	}
	name, err := tdev.Name()
	if err != nil {
		tdev.Close()
		return err
	}
	level := device.LogLevelError
	if os.Getenv("AIW_TUNNEL_VERBOSE") == "1" {
		level = device.LogLevelVerbose
	}
	s.dev = device.NewDevice(tdev, conn.NewDefaultBind(), device.NewLogger(level, "("+name+") "))
	defer func() {
		// closes the card too, which takes its address and route with it
		// đóng luôn card, card mang theo địa chỉ và route của nó
		s.dev.Close()
		_ = os.Remove(filepath.Join(s.statusDir, "status"))
	}()
	if err := s.dev.IpcSet(fmt.Sprintf("private_key=%x\nlisten_port=%d\nreplace_peers=true\n", c.privateKey, c.port)); err != nil {
		return fmt.Errorf("setting the device up: %w", err)
	}
	if err := s.dev.Up(); err != nil {
		return fmt.Errorf("listening on UDP %d: %w", c.port, err)
	}
	if err := run("ip", "-4", "address", "replace", c.address.String(), "dev", name); err != nil {
		return err
	}
	if err := run("ip", "link", "set", name, "up"); err != nil {
		return err
	}
	// the board's computers are answered from the board's address (boardReplyRoute); without it only the Viewer's UDP fails, so a
	// failure is said and the tunnel runs on
	// các máy của bảng được trả lời bằng địa chỉ bảng (boardReplyRoute); thiếu nó chỉ UDP của Viewer hỏng, nên lỗi được báo và đường hầm
	// vẫn chạy
	if args := boardReplyRoute(c.address, outwardAddr(), name); args != nil {
		if err := run("ip", args...); err != nil {
			log.Println(err)
		}
	}
	s.apply()
	log.Printf("Tunnel server on %s %s, UDP %d, key %s, %d devices, %d board computers", name, c.address, c.port, c.publicKey, len(s.devices), len(s.board))

	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGINT, syscall.SIGTERM, syscall.SIGHUP)
	poll := time.NewTicker(serverPoll)
	defer poll.Stop()
	round := time.NewTicker(serverRound)
	defer round.Stop()
	devStamp, boardStamp := stamp(filepath.Join(dir, "devices.conf")), stamp(s.boardList)
	for {
		select {
		case v := <-sig:
			if v == syscall.SIGHUP {
				s.reload()
				s.apply()
				continue
			}
			log.Println("Tunnel server stopped")
			return nil
		case <-s.dev.Wait():
			return errors.New("the device stopped")
		case <-poll.C:
			d, b := stamp(filepath.Join(dir, "devices.conf")), stamp(s.boardList)
			if d != devStamp || b != boardStamp {
				devStamp, boardStamp = d, b
				s.reload()
				s.apply()
			}
		case <-round.C:
			s.reload()
			s.apply()
		}
	}
}

// outwardAddr is the address the kernel would send from to reach the Internet; a UDP "connect" sends nothing. Invalid when there is none.
// outwardAddr là địa chỉ kernel sẽ dùng để gửi ra Internet; "connect" UDP không gửi gì. Không hợp lệ khi không có.
func outwardAddr() netip.Addr {
	c, err := net.Dial("udp4", "192.0.2.1:9")
	if err != nil {
		return netip.Addr{}
	}
	defer c.Close()
	if a, ok := c.LocalAddr().(*net.UDPAddr); ok {
		if ip, ok := netip.AddrFromSlice(a.IP.To4()); ok {
			return ip
		}
	}
	return netip.Addr{}
}
