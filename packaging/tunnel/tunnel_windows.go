package main

import (
	"fmt"
	"net"
	"time"

	"aiworker/tunnel/internal/core/conn"
	"aiworker/tunnel/internal/core/tun"
	"golang.org/x/sys/windows"
)

// Windows: a Wintun card named "AI Worker" (wintun.dll, the official signed driver, sits next to the program). The encrypted packets are
// tied to the card the default route uses with the library's own BindSocketToInterface4 (IP_UNICAST_IF), as the library's own Windows client does,
// and tied again when that card changes; address and route with netsh.
// Windows: một card Wintun tên "AI Worker" (wintun.dll, driver chính thức đã ký, nằm cạnh chương trình). Gói đã mã hoá được buộc vào
// card mà route mặc định đang dùng bằng chính BindSocketToInterface4 của thư viện (IP_UNICAST_IF), như app Windows của chính thư viện làm, và buộc
// lại khi card đó đổi; địa chỉ và route bằng netsh.

const cardName = "AI Worker"

const deviceExtra = ""

// defaultIndex is the card Windows would use for an address on the Internet (no packet is sent).
// defaultIndex là card Windows sẽ dùng cho một địa chỉ trên Internet (không gửi gói nào).
func defaultIndex() (uint32, error) {
	var idx uint32
	err := windows.GetBestInterfaceEx(&windows.SockaddrInet4{Addr: [4]byte{1, 1, 1, 1}}, &idx)
	return idx, err
}

func (t *tunnel) newCard() (tun.Device, conn.Bind, error) {
	tdev, err := tun.CreateTUN(cardName, 1420)
	if err != nil {
		return nil, nil, fmt.Errorf("creating the %s card (is wintun.dll next to the program?): %w", cardName, err)
	}
	t.bind = conn.NewDefaultBind()
	return tdev, t.bind, nil
}

func (t *tunnel) tie() error {
	idx, err := defaultIndex()
	if err != nil {
		return fmt.Errorf("No network card found for the default route.")
	}
	b, ok := t.bind.(conn.BindSocketToInterface)
	if !ok {
		return fmt.Errorf("this library cannot tie its socket to a card")
	}
	if err := b.BindSocketToInterface4(idx, false); err != nil {
		return err
	}
	t.mu.Lock()
	t.boundIndex = idx
	if ifc, err := net.InterfaceByIndex(int(idx)); err == nil {
		t.phys = ifc.Name
	}
	t.mu.Unlock()
	return nil
}

func (t *tunnel) configure(c *config) error {
	if err := t.tie(); err != nil {
		return err
	}
	if err := run("netsh", "interface", "ipv4", "set", "address", "name="+t.ifname, "source=static",
		"address="+c.address.Addr().String(), "mask=255.255.255.255"); err != nil {
		return err
	}
	for _, p := range c.allowed {
		if err := run("netsh", "interface", "ipv4", "add", "route", "prefix="+p.String(), "interface="+t.ifname, "metric=1", "store=active"); err != nil {
			return fmt.Errorf("could not add the route to %s, another tunnel may be on: %w", p, err)
		}
		t.routes = append(t.routes, p)
	}
	return nil
}

func (t *tunnel) unconfigure() {
	for _, p := range t.routes {
		if err := run("netsh", "interface", "ipv4", "delete", "route", "prefix="+p.String(), "interface="+t.ifname, "store=active"); err != nil {
			t.log("Removing the route: " + err.Error())
		}
	}
}

// watch ties the encrypted packets again when the default route moves to another card (Wi-Fi, cable, a phone), every 5 seconds.
// watch buộc lại gói đã mã hoá khi route mặc định chuyển sang card khác (Wi-Fi, dây, điện thoại), mỗi 5 giây.
func (t *tunnel) watch() {
	defer t.done.Done()
	tick := time.NewTicker(5 * time.Second)
	defer tick.Stop()
	for {
		select {
		case <-t.quit:
			return
		case <-tick.C:
			idx, err := defaultIndex()
			t.mu.Lock()
			same := err != nil || idx == t.boundIndex
			old := t.phys
			t.mu.Unlock()
			if same {
				continue
			}
			if err := t.tie(); err != nil {
				t.log("Tying the socket again: " + err.Error())
				continue
			}
			t.log(fmt.Sprintf("Network changed: encrypted packets moved from %s to %s", old, t.physName()))
			t.dev.SendKeepalivesToPeersWithCurrentKeypair()
		}
	}
}
