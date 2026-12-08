package main

// A UDP transport for the library whose socket is tied to the physical card with IP_BOUND_IF.
// The tunnel routes the server's IP into utun, and the encrypted packets go to that same IP:
// without the tie they would be routed back into utun forever. The library's own StdNetBind
// has no such option on macOS (only on Windows), and the official macOS app gets it from
// NetworkExtension. This changes nothing in the protocol: it only says which card the UDP leaves by.
// Một đường UDP cho thư viện, socket được buộc vào card vật lý bằng IP_BOUND_IF.
// Đường hầm route IP máy chủ vào utun, mà gói đã mã hoá cũng tới đúng IP đó:
// không buộc thì chúng bị route ngược vào utun mãi. StdNetBind của thư viện không có tuỳ chọn
// này trên macOS (chỉ có trên Windows); app chính thức trên macOS có nó nhờ NetworkExtension.
// Phần này không đổi gì trong giao thức: chỉ nói UDP đi ra card nào.

import (
	"context"
	"net"
	"net/netip"
	"strconv"
	"sync"
	"sync/atomic"
	"syscall"

	"aiworker/tunnel/internal/core/conn"
	"golang.org/x/sys/unix"
)

type boundBind struct {
	// changed by the network watcher, read at each Open / bộ theo dõi mạng đổi giá trị này, mỗi lần Open đọc lại
	ifIndex atomic.Int32
	mu      sync.Mutex
	c       *net.UDPConn
}

type endpoint struct{ ap netip.AddrPort }

func (e *endpoint) ClearSrc()           {}
func (e *endpoint) SrcToString() string { return "" }
func (e *endpoint) DstToString() string { return e.ap.String() }
func (e *endpoint) DstToBytes() []byte  { b, _ := e.ap.MarshalBinary(); return b }
func (e *endpoint) DstIP() netip.Addr   { return e.ap.Addr() }
func (e *endpoint) SrcIP() netip.Addr   { return netip.Addr{} }

func newBoundBind(ifIndex int) *boundBind {
	b := &boundBind{}
	b.ifIndex.Store(int32(ifIndex))
	return b
}

func (b *boundBind) Open(port uint16) ([]conn.ReceiveFunc, uint16, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.c != nil {
		return nil, 0, conn.ErrBindAlreadyOpen
	}
	ifIndex := int(b.ifIndex.Load())
	lc := net.ListenConfig{Control: func(network, address string, rc syscall.RawConn) error {
		var serr error
		if err := rc.Control(func(fd uintptr) {
			serr = unix.SetsockoptInt(int(fd), unix.IPPROTO_IP, unix.IP_BOUND_IF, ifIndex)
		}); err != nil {
			return err
		}
		return serr
	}}
	pc, err := lc.ListenPacket(context.Background(), "udp4", ":"+strconv.Itoa(int(port)))
	if err != nil {
		return nil, 0, err
	}
	c := pc.(*net.UDPConn)
	b.c = c
	recv := func(packets [][]byte, sizes []int, eps []conn.Endpoint) (int, error) {
		n, ap, err := c.ReadFromUDPAddrPort(packets[0])
		if err != nil {
			return 0, err
		}
		sizes[0] = n
		eps[0] = &endpoint{netip.AddrPortFrom(ap.Addr().Unmap(), ap.Port())}
		return 1, nil
	}
	return []conn.ReceiveFunc{recv}, uint16(c.LocalAddr().(*net.UDPAddr).Port), nil
}

func (b *boundBind) Close() error {
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.c == nil {
		return nil
	}
	err := b.c.Close()
	b.c = nil
	return err
}

func (b *boundBind) SetMark(uint32) error { return nil }
func (b *boundBind) BatchSize() int       { return 1 }

func (b *boundBind) Send(bufs [][]byte, ep conn.Endpoint) error {
	e, ok := ep.(*endpoint)
	if !ok {
		return conn.ErrWrongEndpointType
	}
	b.mu.Lock()
	c := b.c
	b.mu.Unlock()
	if c == nil {
		return net.ErrClosed
	}
	for _, buf := range bufs {
		if _, err := c.WriteToUDPAddrPort(buf, e.ap); err != nil {
			return err
		}
	}
	return nil
}

func (b *boundBind) ParseEndpoint(s string) (conn.Endpoint, error) {
	ap, err := netip.ParseAddrPort(s)
	if err != nil {
		return nil, err
	}
	return &endpoint{netip.AddrPortFrom(ap.Addr().Unmap(), ap.Port())}, nil
}
