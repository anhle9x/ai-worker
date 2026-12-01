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

	l, err := listenControl()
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
	if !allowed(c) {
		fmt.Fprintln(c, `{"error":"Only an admin of this Mac can turn remote access on or off."}`)
		return
	}
	r := bufio.NewReader(io.LimitReader(c, 16<<10))
	line, err := r.ReadString('\n')
	if err != nil && line == "" {
		return
	}
	var st status
	switch strings.TrimSpace(line) {
	case "on":
		s.setState("on")
		s.bringUp()
	case "off":
		s.setState("off")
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
	log.Printf("On: %s, encrypted packets leave by %s", s.t.ifname, s.t.physName())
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
		st = status{Error: s.lastErr}
	} else {
		st = s.t.status()
	}
	st.Configured = configured(s.confPath)
	st.Version = version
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
