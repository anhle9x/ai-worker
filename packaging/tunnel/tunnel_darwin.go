package main

import (
	"errors"
	"fmt"
	"net"
	"os"
	"os/exec"
	"regexp"
	"time"

	"aiworker/tunnel/internal/core/conn"
	"aiworker/tunnel/internal/core/tun"
	"golang.org/x/sys/unix"
)

// macOS: a utun card; the encrypted packets are tied to the physical card with IP_BOUND_IF (bind_darwin.go), and follow it when the
// network changes (watch); address and routes with ifconfig and route.
// macOS: một card utun; gói đã mã hoá được buộc vào card vật lý bằng IP_BOUND_IF (bind_darwin.go), và đi theo khi đổi mạng (watch);
// địa chỉ và route bằng ifconfig và route.

const deviceExtra = ""

var ifaceLine = regexp.MustCompile(`(?m)^\s*interface:\s*(\S+)`)

// defaultInterface is the card the default route uses now (Wi-Fi, Ethernet, a phone): the encrypted packets are tied to it.
// defaultInterface là card mà route mặc định đang dùng (Wi-Fi, dây, điện thoại): gói đã mã hoá được buộc vào card này.
func defaultInterface() (*net.Interface, error) {
	out, err := exec.Command("route", "-n", "get", "default").Output()
	if err != nil {
		return nil, errors.New("This Mac has no network connection: check Wi-Fi or the cable.")
	}
	m := ifaceLine.FindSubmatch(out)
	if m == nil {
		return nil, errors.New("No network card found for the default route.")
	}
	return net.InterfaceByName(string(m[1]))
}

func (t *tunnel) newCard() (tun.Device, conn.Bind, error) {
	phys, err := defaultInterface()
	if err != nil {
		return nil, nil, err
	}
	tdev, err := tun.CreateTUN("utun", 1420)
	if err != nil {
		return nil, nil, fmt.Errorf("creating utun: %w", err)
	}
	b := newBoundBind(phys.Index)
	t.ifIndex, t.phys = &b.ifIndex, phys.Name
	return tdev, b, nil
}

func (t *tunnel) configure(c *config) error {
	a := c.address.Addr().String()
	if err := run("ifconfig", t.ifname, "inet", a, a, "netmask", "255.255.255.255", "up"); err != nil {
		return err
	}
	for _, p := range c.allowed {
		// a route that is already there belongs to another tunnel (the official app?): stop rather than take it over
		// route đã có là của một đường hầm khác (app chính thức?): dừng chứ không giành lấy
		if err := run("route", "-q", "-n", "add", "-inet", p.String(), "-interface", t.ifname); err != nil {
			return fmt.Errorf("could not add the route to %s, another tunnel may be on: %w", p, err)
		}
		t.routes = append(t.routes, p)
	}
	return nil
}

func (t *tunnel) unconfigure() {
	for _, p := range t.routes {
		if err := run("route", "-q", "-n", "delete", "-inet", p.String(), "-interface", t.ifname); err != nil {
			t.log("Removing the route: " + err.Error())
		}
	}
}

// watch follows the routing table: when the default route moves to another card (cable pulled, other Wi-Fi, phone),
// the library's socket is opened again on the new card, so the tunnel carries on without a restart.
// watch theo dõi bảng route: khi route mặc định chuyển sang card khác (rút dây, Wi-Fi khác, điện thoại),
// socket của thư viện được mở lại trên card mới, nên đường hầm chạy tiếp mà không phải bật lại.
func (t *tunnel) watch() {
	defer t.done.Done()
	events := make(chan struct{}, 1)
	fd, err := unix.Socket(unix.AF_ROUTE, unix.SOCK_RAW, unix.AF_UNSPEC)
	if err == nil {
		_ = unix.SetNonblock(fd, true)
		f := os.NewFile(uintptr(fd), "route")
		defer f.Close()
		go func() {
			buf := make([]byte, 4096)
			for {
				if _, err := f.Read(buf); err != nil {
					return
				}
				select {
				case events <- struct{}{}:
				default:
				}
			}
		}()
	} else {
		t.log("No routing socket, checking every 30 seconds only: " + err.Error())
	}
	// a slow check as well, in case a change came without a message
	// thêm một lần kiểm chậm, phòng khi có thay đổi mà không có thông báo
	slow := time.NewTicker(30 * time.Second)
	defer slow.Stop()
	var settle <-chan time.Time
	for {
		select {
		case <-t.quit:
			return
		case <-events:
			// a change comes as a burst of messages: wait for it to settle
			// một lần đổi mạng đến thành một loạt thông báo: chờ yên rồi mới kiểm
			settle = time.After(time.Second)
		case <-settle:
			settle = nil
			t.recheck()
		case <-slow.C:
			t.recheck()
		}
	}
}

func (t *tunnel) recheck() {
	phys, err := defaultInterface()
	if err != nil || phys.Name == t.ifname {
		// offline, or a default route through our own card: keep the old one
		// mất mạng, hoặc route mặc định qua chính card này: giữ card cũ
		return
	}
	if int(t.ifIndex.Load()) == phys.Index {
		return
	}
	t.ifIndex.Store(int32(phys.Index))
	if err := t.dev.BindUpdate(); err != nil {
		t.log("Opening the socket again on " + phys.Name + ": " + err.Error())
		return
	}
	t.mu.Lock()
	old := t.phys
	t.phys = phys.Name
	t.mu.Unlock()
	t.log(fmt.Sprintf("Network changed: encrypted packets moved from %s to %s", old, phys.Name))
	// a handshake at once instead of waiting for the next keepalive
	// bắt tay ngay thay vì chờ lần giữ kết nối sau
	t.dev.SendKeepalivesToPeersWithCurrentKeypair()
}
