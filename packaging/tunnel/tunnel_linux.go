package main

import (
	"fmt"
	"os"
	"strconv"

	"aiworker/tunnel/internal/core/conn"
	"aiworker/tunnel/internal/core/tun"
)

// Linux: a TUN card named aiw0. The library marks its encrypted packets (fwmark, SO_MARK); one rule sends every unmarked packet to a
// table of our own that holds only the server's /32 through aiw0, so the encrypted packets themselves never enter the tunnel. This is
// the way the library's own Linux scripts do it, and it needs no watcher: the kernel picks the new card by itself when the network changes.
// Linux: một card TUN tên aiw0. Thư viện đánh dấu gói đã mã hoá (fwmark, SO_MARK); một luật đưa mọi gói không có dấu vào một bảng
// riêng chỉ có /32 của máy chủ qua aiw0, nên chính gói đã mã hoá không bao giờ đi vào đường hầm. Script Linux của chính thư viện làm đúng như vậy, và không
// cần bộ theo dõi: khi đổi mạng, kernel tự chọn card mới.

// one number for the mark, the table and (offset) the rule's priority; far from the 51820 those scripts use
// một số cho dấu, cho bảng và (cộng thêm) cho độ ưu tiên của luật; cách xa số 51820 mà các script đó dùng
const mark = 51871

var deviceExtra = "fwmark=" + strconv.Itoa(mark) + "\n"

func (t *tunnel) newCard() (tun.Device, conn.Bind, error) {
	tdev, err := tun.CreateTUN("aiw0", 1420)
	if err != nil {
		return nil, nil, fmt.Errorf("creating aiw0: %w", err)
	}
	return tdev, conn.NewDefaultBind(), nil
}

func (t *tunnel) configure(c *config) error {
	table := strconv.Itoa(mark)
	if err := run("ip", "-4", "address", "add", c.address.String(), "dev", t.ifname); err != nil {
		return err
	}
	if err := run("ip", "link", "set", t.ifname, "up"); err != nil {
		return err
	}
	for _, p := range c.allowed {
		if err := run("ip", "-4", "route", "replace", p.String(), "dev", t.ifname, "table", table); err != nil {
			return err
		}
		t.routes = append(t.routes, p)
	}
	// a rule left by a tunnel that stopped badly is removed first, so there is never two
	// luật sót lại từ một đường hầm dừng đột ngột được gỡ trước, để không bao giờ có hai luật
	for run("ip", "-4", "rule", "del", "not", "fwmark", table, "table", table) == nil {
	}
	if err := run("ip", "-4", "rule", "add", "not", "fwmark", table, "table", table, "priority", strconv.Itoa(mark-46000)); err != nil {
		return err
	}
	// the answers come back on the physical card: with a strict reverse-path check they need the mark taken into account, as those scripts set
	// câu trả lời quay về trên card vật lý: khi kernel kiểm đường ngược chặt, cần tính tới dấu, như các script đó đặt
	_ = os.WriteFile("/proc/sys/net/ipv4/conf/all/src_valid_mark", []byte("1"), 0o644)
	t.phys = "kernel"
	return nil
}

func (t *tunnel) unconfigure() {
	table := strconv.Itoa(mark)
	for run("ip", "-4", "rule", "del", "not", "fwmark", table, "table", table) == nil {
	}
	_ = run("ip", "-4", "route", "flush", "table", table)
}

// nothing to follow: the kernel routes the marked packets by the main table, whatever the card
// không có gì để theo: kernel route gói có dấu theo bảng chính, dù card nào
func (t *tunnel) watch() {
	defer t.done.Done()
	<-t.quit
}
