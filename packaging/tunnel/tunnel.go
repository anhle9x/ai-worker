package main

import (
	"fmt"
	"net"
	"net/netip"
	"os"
	"strings"
	"sync"
	"sync/atomic"

	"aiworker/tunnel/internal/core/conn"
	"aiworker/tunnel/internal/core/device"
)

// tunnel is one running tunnel: the card, the library's device, the routes, and (on macOS) the watcher that follows network changes.
// tunnel là một đường hầm đang chạy: card, device của thư viện, các route, và (trên macOS) bộ theo dõi đổi mạng.
type tunnel struct {
	ifname string
	dev    *device.Device
	routes []netip.Prefix
	log    func(string)
	// macOS: the card index the encrypted packets are tied to (bind_darwin.go); unused elsewhere
	// macOS: số của card mà gói đã mã hoá được buộc vào (bind_darwin.go); hệ khác không dùng
	ifIndex *atomic.Int32
	// Windows: the library's bind and the card index it is tied to (tunnel_windows.go)
	// Windows: bind của thư viện và số của card mà nó được buộc vào (tunnel_windows.go)
	bind       conn.Bind
	boundIndex uint32

	mu   sync.Mutex
	phys string
	quit chan struct{}
	done sync.WaitGroup
	once sync.Once
}

type status struct {
	On        bool   `json:"on"`
	Iface     string `json:"iface,omitempty"`
	Phys      string `json:"phys,omitempty"`
	Address   string `json:"address,omitempty"`
	Handshake int64  `json:"handshake"`
	Rx        int64  `json:"rx"`
	Tx        int64  `json:"tx"`
	Error     string `json:"error,omitempty"`
	// "no-handshake" when the service turned the tunnel off by itself (serve.go), with the time in Unix seconds
	// "no-handshake" khi dịch vụ tự tắt đường hầm (serve.go), kèm thời điểm tính bằng giây Unix
	Stopped   string `json:"stopped,omitempty"`
	StoppedAt int64  `json:"stoppedAt,omitempty"`
	// filled by the service / dịch vụ điền
	Configured bool   `json:"configured"`
	PublicKey  string `json:"publicKey,omitempty"`
	Version    string `json:"version,omitempty"`
	// on a staff computer: the Viewer's open window (viewopen.go)
	// trên máy nhân viên: cửa mở của Viewer (viewopen.go)
	ViewerOpen *openState `json:"viewerOpen,omitempty"`
}

func startTunnel(c *config, log func(string)) (*tunnel, error) {
	ua, err := net.ResolveUDPAddr("udp4", c.endpoint)
	if err != nil {
		return nil, fmt.Errorf("Endpoint: %w", err)
	}
	ep := netip.AddrPortFrom(ua.AddrPort().Addr().Unmap(), ua.AddrPort().Port())
	t := &tunnel{log: log, quit: make(chan struct{})}
	// each system's own part: its card, how the encrypted packets avoid the tunnel, its address and routes (tunnel_<os>.go)
	// phần riêng của mỗi hệ: card của nó, cách gói đã mã hoá tránh đường hầm, địa chỉ và route của nó (tunnel_<hệ>.go)
	tdev, bind, err := t.newCard()
	if err != nil {
		return nil, err
	}
	if t.ifname, err = tdev.Name(); err != nil {
		tdev.Close()
		return nil, err
	}
	level := device.LogLevelError
	if os.Getenv("AIW_TUNNEL_VERBOSE") == "1" {
		level = device.LogLevelVerbose
	}
	t.dev = device.NewDevice(tdev, bind, device.NewLogger(level, "("+t.ifname+") "))

	uapi := fmt.Sprintf("private_key=%s\n%sreplace_peers=true\npublic_key=%s\nendpoint=%s\npersistent_keepalive_interval=%d\nreplace_allowed_ips=true\n",
		c.privateKey, deviceExtra, c.peerKey, ep, c.keepalive)
	for _, p := range c.allowed {
		uapi += "allowed_ip=" + p.String() + "\n"
	}
	fail := func(err error) (*tunnel, error) { t.stop(); return nil, err }
	if err := t.dev.IpcSet(uapi); err != nil {
		return fail(fmt.Errorf("setting the device up: %w", err))
	}
	if err := t.dev.Up(); err != nil {
		return fail(err)
	}
	if err := t.configure(c); err != nil {
		return fail(err)
	}
	t.done.Add(1)
	go t.watch()
	return t, nil
}

func (t *tunnel) physName() string {
	t.mu.Lock()
	defer t.mu.Unlock()
	return t.phys
}

func (t *tunnel) stop() {
	t.once.Do(func() {
		close(t.quit)
		t.done.Wait()
		if t.ifname != "" {
			t.unconfigure()
		}
		// closes the card too
		// đóng luôn card
		if t.dev != nil {
			t.dev.Close()
		}
	})
}

// status reads only the counters from UAPI; the private key line of the same text is never kept or returned.
// status chỉ đọc các bộ đếm từ UAPI; dòng khoá riêng trong cùng chuỗi đó không bao giờ được giữ hay trả ra.
func (t *tunnel) status() status {
	st := status{On: true, Iface: t.ifname, Phys: t.physName()}
	s, err := t.dev.IpcGet()
	if err != nil {
		st.Error = err.Error()
		return st
	}
	for _, l := range strings.Split(s, "\n") {
		k, v, _ := strings.Cut(l, "=")
		switch k {
		case "last_handshake_time_sec":
			fmt.Sscan(v, &st.Handshake)
		case "rx_bytes":
			fmt.Sscan(v, &st.Rx)
		case "tx_bytes":
			fmt.Sscan(v, &st.Tx)
		}
	}
	return st
}
