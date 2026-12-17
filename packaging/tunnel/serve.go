package main

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"os"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

type service struct {
	confPath  string
	statePath string
	mu        sync.Mutex
	t         *tunnel
	lastErr   string
	// when the running tunnel came up, or the computer woke up: the time a first handshake is waited from
	// lúc đường hầm đang chạy được bật, hay lúc máy thức dậy: mốc để chờ lần bắt tay đầu tiên
	upAt time.Time
	// why and when the service turned the tunnel off by itself; cleared by the next on or off
	// lý do và lúc dịch vụ tự tắt đường hầm; bị xoá ở lần bật hay tắt kế tiếp
	stopped   string
	stoppedAt int64
	// the open window of AI Worker Viewer on a staff computer (viewopen.go), nil elsewhere
	// cửa mở của AI Worker Viewer trên máy nhân viên (viewopen.go), nil ở nơi khác
	open *viewerOpen
}

// A tunnel that has had no handshake with the server for this long is turned off by the service: all traffic to the server's address
// goes into it, so a tunnel the server no longer answers (its peer removed, UDP blocked on this network) cuts the computer off from the
// server altogether, SSH included. With a keepalive every 25 seconds a working tunnel renews its handshake every 2 minutes.
// Đường hầm không bắt tay được với máy chủ lâu chừng này thì dịch vụ tự tắt: mọi lưu lượng tới địa chỉ máy chủ đều đi vào nó, nên một
// đường hầm máy chủ không còn trả lời (peer đã bị gỡ, mạng này chặn UDP) cắt máy khỏi máy chủ hoàn toàn, kể cả SSH. Với keepalive mỗi
// 25 giây, đường hầm còn chạy làm mới lần bắt tay mỗi 2 phút.
// AIW_TUNNEL_NO_HANDSHAKE_SECONDS shortens it for tests/linux/test-tunnel-linux.sh; the service's own unit never sets it.
// AIW_TUNNEL_NO_HANDSHAKE_SECONDS rút ngắn nó cho tests/linux/test-tunnel-linux.sh; unit của dịch vụ không bao giờ đặt biến này.
var noHandshakeAfter = 3 * time.Minute

// stale says whether a tunnel up since upAt, whose last handshake was at handshake (zero: none yet), has gone too long without one.
// stale cho biết đường hầm bật từ upAt, lần bắt tay gần nhất lúc handshake (zero: chưa có), đã quá lâu không bắt tay chưa.
func stale(now, upAt, handshake time.Time) bool {
	since := upAt
	if handshake.After(since) {
		since = handshake
	}
	return now.Sub(since) > noHandshakeAfter
}

func serve(confPath string) error {
	stop := make(chan struct{})
	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGINT, syscall.SIGTERM)
	go func() {
		<-sig
		close(stop)
	}()
	return serveUntil(confPath, stop)
}

// serveUntil runs the service until stop is closed: by a signal (macOS, Linux) or by the Windows service manager (main_windows.go).
// serveUntil chạy dịch vụ tới khi stop bị đóng: do tín hiệu (macOS, Linux) hoặc do trình quản lý dịch vụ của Windows (main_windows.go).
func serveUntil(confPath string, stop <-chan struct{}) error {
	if !isAdmin() {
		return errors.New("the service runs as root (or SYSTEM on Windows)")
	}
	log.SetFlags(log.LstdFlags)
	s := &service{confPath: confPath, statePath: filepath.Join(filepath.Dir(confPath), "state")}
	if n, err := strconv.Atoi(os.Getenv("AIW_TUNNEL_NO_HANDSHAKE_SECONDS")); err == nil && n >= 10 {
		noHandshakeAfter = time.Duration(n) * time.Second
	}

	l, err := listenControl(usersMaySwitch(confPath))
	if err != nil {
		return err
	}

	// the tunnel comes back after a restart or a reboot if it was on
	// đường hầm tự bật lại sau khi khởi động lại nếu trước đó đang bật
	// and keeps trying while it should be on but is not (no network yet at boot, Wi-Fi gone for a while)
	// và thử lại trong lúc lẽ ra phải bật mà chưa bật được (lúc khởi động chưa có mạng, mất Wi-Fi một lúc)
	go func() {
		for ; ; time.Sleep(10 * time.Second) {
			if b, _ := os.ReadFile(s.statePath); strings.TrimSpace(string(b)) == "on" {
				s.bringUp()
			}
		}
	}()

	// every 10 seconds: a tunnel without a handshake for too long is turned off. Wall-clock time, so a gap far longer than 10 seconds
	// means the computer slept: the wait then starts again from the wake, instead of the tunnel being dropped the moment the lid opens
	// mỗi 10 giây: đường hầm quá lâu không bắt tay thì bị tắt. Dùng giờ đồng hồ thật, nên một khoảng cách dài hơn 10 giây nhiều nghĩa là
	// máy vừa ngủ: khi đó mốc chờ tính lại từ lúc thức, thay vì đường hầm bị bỏ ngay lúc mở nắp máy
	go func() {
		last := time.Now().Round(0)
		for range time.Tick(10 * time.Second) {
			now := time.Now().Round(0)
			s.watchHandshake(now, now.Sub(last) > 40*time.Second)
			last = now
		}
	}()

	// on a staff computer, AI Worker Viewer updates (viewerupdate.go); nothing in a build without their key
	// trên máy nhân viên, cập nhật AI Worker Viewer (viewerupdate.go); không có gì ở bản dựng không mang khoá của chúng
	// and its open window: admins in without a click for a while (viewopen.go), kept open across a Viewer update
	// và cửa mở của nó: quản trị vào không cần bấm trong một thời gian (viewopen.go), giữ mở qua lần cập nhật Viewer
	s.open = newViewerOpen(confPath)
	go runViewerOpen(s.open, stop)
	go runViewerUpdates(confPath, s.open, stop)
	// and Tunnel's own updates (tunnelupdate.go), on the same rhythm, one round at a time with the Viewer's
	// và bản cập nhật của chính Tunnel (tunnelupdate.go), cùng nhịp, lần lượt từng vòng với vòng của Viewer
	go runTunnelUpdates(confPath, s.open, stop)

	go func() {
		<-stop
		l.Close()
	}()
	log.Println("Tunnel service ready at", sockPath)
	for {
		c, err := l.Accept()
		if err != nil {
			break
		}
		go s.handle(c)
	}
	s.mu.Lock()
	if s.t != nil {
		s.t.stop()
		s.t = nil
	}
	s.mu.Unlock()
	cleanupControl()
	log.Println("Service stopped, route and card removed")
	return nil
}

func (s *service) handle(c net.Conn) {
	defer c.Close()
	_ = c.SetDeadline(time.Now().Add(30 * time.Second))
	r := bufio.NewReader(io.LimitReader(c, 16<<10))
	line, err := r.ReadString('\n')
	if err != nil && line == "" {
		return
	}
	cmd := strings.TrimSpace(line)
	// on a staff computer (usersMaySwitch) anyone signed in may turn it on and read its state (staffMay); turning it off and setting it
	// up stay with admins
	// trên máy nhân viên (usersMaySwitch) ai đăng nhập cũng bật và xem trạng thái được (staffMay); tắt và dựng nó vẫn chỉ quản trị
	if !allowed(c) && !(usersMaySwitch(s.confPath) && staffMay(cmd)) {
		if cmd == "off" && usersMaySwitch(s.confPath) {
			fmt.Fprintln(c, `{"error":"Tunnel stays on on this computer, so IT can help you from anywhere. To take this computer out, ask IT."}`)
		} else {
			fmt.Fprintln(c, `{"error":"Only an admin of this computer can turn Tunnel on or off."}`)
		}
		return
	}
	var st status
	if arg, ok := strings.CutPrefix(cmd, "viewer-open "); ok {
		if s.open == nil {
			st.Error = "Not available on this computer."
		} else if n, err := parseOpenArg(arg, time.Now()); err != nil {
			st.Error = err.Error()
		} else if err := s.open.OpenAs(arg, n, peerUID(c)); err != nil {
			st.Error = err.Error()
		}
		cmd = "status"
	}
	switch cmd {
	case "on":
		s.setState("on")
		s.clearStopped()
		s.bringUp()
	case "off":
		s.setState("off")
		s.clearStopped()
		s.bringDown()
	case "status":
	case "pubkey":
		pub, err := ensureKey(s.confPath)
		if err != nil {
			st.Error = err.Error()
		}
		st.PublicKey = pub
	case "setup":
		// the pasted lines follow until the caller closes its side
		// các dòng dán vào theo sau cho tới khi phía gọi đóng chiều gửi
		// until the caller closes its side, or a line with a single dot (a Windows pipe cannot half-close)
		// tới khi phía gọi đóng chiều gửi, hoặc một dòng chỉ có dấu chấm (pipe của Windows không đóng được một chiều)
		var pasted strings.Builder
		for {
			l, err := r.ReadString('\n')
			if strings.TrimSpace(l) == "." {
				break
			}
			pasted.WriteString(l)
			if err != nil {
				break
			}
		}
		if err := applySetup(s.confPath, pasted.String()); err != nil {
			st.Error = err.Error()
		} else {
			log.Println("New settings taken")
			// a running tunnel picks the new lines up
			// đường hầm đang chạy nhận các dòng mới
			s.bringDown()
			s.bringUp()
		}
	default:
		fmt.Fprintln(c, `{"error":"unknown command"}`)
		return
	}
	out := s.status()
	if st.Error != "" {
		out.Error = st.Error
	}
	out.PublicKey = st.PublicKey
	b, _ := json.Marshal(out)
	c.Write(append(b, '\n'))
}

// usersMaySwitch says whether the people signed in to this computer may turn Tunnel on and off themselves: a file next to the config
// that only an admin can write, put there by the staff installer (packaging/windows-msi/install-tunnel.ps1). The pipe already lets
// them knock (os_windows.go); on macOS and Linux the staff installer writes it too, and the socket then opens to everyone (os_unix.go).
// usersMaySwitch cho biết người đăng nhập máy này có tự bật tắt Tunnel được không: một file cạnh cấu hình mà chỉ quản trị ghi được, do
// bộ cài nhân viên đặt (packaging/windows-msi/install-tunnel.ps1). Pipe vốn đã cho họ gõ cửa (os_windows.go); trên macOS và Linux bộ
// cài nhân viên cũng ghi nó, và khi đó socket mở cho mọi người (os_unix.go).
const usersMayFile = "users-may-switch"

// staffMay is what a person signed in to a staff computer may ask: turn Tunnel on and read its state, never turn it off, and open or
// close the Viewer's open window (viewopen.go). Tunnel is how
// an admin reaches a staff computer away from the office (the board, the Viewer); an admin takes one out on the Admin page.
// staffMay là những gì người đăng nhập máy nhân viên được hỏi: bật Tunnel và xem trạng thái, không bao giờ tắt, và mở hay đóng cửa mở
// của Viewer (viewopen.go). Tunnel là đường quản trị
// tới máy nhân viên ở ngoài văn phòng (bảng, Viewer); quản trị gỡ một máy ở trang Quản trị.
func staffMay(cmd string) bool {
	return cmd == "on" || cmd == "status" || strings.HasPrefix(cmd, "viewer-open ")
}

func usersMaySwitch(confPath string) bool {
	p := filepath.Join(filepath.Dir(confPath), usersMayFile)
	st, err := os.Lstat(p)
	return err == nil && st.Mode().IsRegular() && checkPrivate(p, st) == nil
}

func (s *service) setState(v string) {
	if err := os.WriteFile(s.statePath, []byte(v+"\n"), 0o600); err != nil {
		log.Println("Writing the state:", err)
	}
}

func (s *service) bringUp() {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.t != nil {
		return
	}
	if b, _ := os.ReadFile(s.statePath); strings.TrimSpace(string(b)) != "on" {
		// switched off meanwhile
		// vừa bị tắt
		return
	}
	c, err := parse(s.confPath)
	if err == nil {
		s.t, err = startTunnel(c, func(m string) { log.Println(m) })
	}
	if err != nil {
		if err.Error() != s.lastErr {
			log.Println("Turning the tunnel on:", err)
		}
		s.lastErr = err.Error()
		return
	}
	s.lastErr = ""
	s.upAt = time.Now().Round(0)
	log.Printf("On: %s, encrypted packets leave by %s", s.t.ifname, s.t.physName())
}

func (s *service) clearStopped() {
	s.mu.Lock()
	s.stopped, s.stoppedAt = "", 0
	s.mu.Unlock()
}

// watchHandshake turns the tunnel off, and keeps it off across restarts, when it has gone too long without a handshake; on a staff
// computer it is only taken down, and tried again every 10 seconds.
// watchHandshake tắt đường hầm, và giữ tắt qua các lần khởi động lại, khi nó quá lâu không bắt tay; trên máy nhân viên nó chỉ bị gỡ
// xuống, và được thử lại mỗi 10 giây.
func (s *service) watchHandshake(now time.Time, woke bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.t == nil {
		return
	}
	if woke {
		s.upAt = now
		return
	}
	st := s.t.status()
	var hs time.Time
	if st.Handshake > 0 {
		hs = time.Unix(st.Handshake, 0)
	}
	if !stale(now, s.upAt, hs) {
		return
	}
	// a staff computer keeps it on: it comes back by itself once the server answers again (the loop in serveUntil)
	// máy nhân viên giữ nó bật: nó tự lên lại khi máy chủ trả lời lại (vòng lặp trong serveUntil)
	if !usersMaySwitch(s.confPath) {
		s.setState("off")
	}
	s.t.stop()
	log.Printf("Off by itself: no handshake with the server for %v, route and card removed %s", noHandshakeAfter, s.t.ifname)
	s.t = nil
	s.stopped, s.stoppedAt = "no-handshake", now.Unix()
}

func (s *service) bringDown() {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.lastErr = ""
	if s.t == nil {
		return
	}
	s.t.stop()
	log.Println("Off: route and card removed", s.t.ifname)
	s.t = nil
}

func (s *service) status() status {
	s.mu.Lock()
	defer s.mu.Unlock()
	var st status
	if s.t == nil {
		st = status{Error: s.lastErr, Stopped: s.stopped, StoppedAt: s.stoppedAt}
	} else {
		st = s.t.status()
	}
	st.Configured = configured(s.confPath)
	st.Version = version
	if s.open != nil {
		st.ViewerOpen = s.open.State()
	}
	return st
}

// ask is the client side: aiw-tunnel on|off|status.
// ask là phía gọi: aiw-tunnel on|off|status.
func ask(cmd string, body []byte) (string, error) {
	c, err := dialControl()
	if err != nil {
		return "", fmt.Errorf("cannot reach the tunnel service (%v): is it installed, and is this an admin account?", err)
	}
	defer c.Close()
	_ = c.SetDeadline(time.Now().Add(30 * time.Second))
	fmt.Fprintln(c, cmd)
	if body != nil {
		c.Write(body)
		fmt.Fprint(c, "\n.\n")
		if hc, ok := c.(interface{ CloseWrite() error }); ok {
			hc.CloseWrite()
		}
	}
	line, err := bufio.NewReader(c).ReadString('\n')
	return strings.TrimSpace(line), err
}
