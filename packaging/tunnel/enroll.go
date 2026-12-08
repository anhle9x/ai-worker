package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"strings"
	"time"
)

// enroll joins this computer to the board server with a one-time invite an admin made on /admin:
// the service gives its public key, the board answers with the lines tunnel-server.sh would have printed, the service takes them.
// It runs as the person (the menu bar app calls it), never as root; the private key stays inside the service.
// enroll nối máy này với máy chủ bảng bằng mã mời dùng một lần mà quản trị tạo trên /admin:
// dịch vụ đưa khoá công khai, bảng trả lại các dòng mà tunnel-server.sh lẽ ra in ra, dịch vụ nhận chúng.
// Chạy bằng quyền người dùng (app thanh menu gọi), không bao giờ bằng root; khoá riêng ở yên trong dịch vụ.

type enrollReply struct {
	Address    string `json:"address"`
	ServerKey  string `json:"serverKey"`
	Endpoint   string `json:"endpoint"`
	AllowedIPs string `json:"allowedIPs"`
	Keepalive  int    `json:"keepalive"`
	Error      string `json:"error"`
}

// enrollWith is enroll with its parts passed in, so a test can give a fake board and a fake service.
// enrollWith là enroll với các phần được truyền vào, để bài thử đưa bảng giả và dịch vụ giả.
func enrollWith(board, code string, client *http.Client, lookup func(string) ([]netip.Addr, error), service func(string, []byte) (string, error)) error {
	u, err := url.Parse(strings.TrimRight(board, "/"))
	if err != nil || u.Scheme != "https" || u.Hostname() == "" || u.Path != "" {
		return errors.New("the board address must look like https://name")
	}
	code = strings.TrimSpace(code)
	if len(code) < 16 || len(code) > 64 || strings.ContainsAny(code, " \t\r\n") {
		return errors.New("That code does not look right: copy it again from the Admin page.")
	}
	reply, err := service("pubkey", nil)
	if err != nil {
		return err
	}
	var st status
	if err := json.Unmarshal([]byte(reply), &st); err != nil || len(st.PublicKey) != 44 {
		return errors.New("The tunnel service gave no public key.")
	}
	body, _ := json.Marshal(map[string]string{"code": code, "publicKey": st.PublicKey})
	resp, err := client.Post(u.String()+"/tunnel/enroll", "application/json", bytes.NewReader(body))
	if err != nil {
		return fmt.Errorf("Could not reach the board: %w", err)
	}
	defer resp.Body.Close()
	var r enrollReply
	if err := json.NewDecoder(io.LimitReader(resp.Body, 8<<10)).Decode(&r); err != nil {
		return fmt.Errorf("The board gave an odd answer (status %d)", resp.StatusCode)
	}
	if resp.StatusCode != 200 {
		if r.Error != "" {
			return errors.New(r.Error)
		}
		return fmt.Errorf("The board refused (status %d)", resp.StatusCode)
	}
	// the tunnel carries only the board's own address: AllowedIPs and Endpoint must both be the IP the board's name points to,
	// so a wrong answer cannot turn this into a tunnel for something else
	// đường hầm chỉ chở đúng địa chỉ của bảng: AllowedIPs và Endpoint đều phải là IP mà tên bảng trỏ tới,
	// nên một câu trả lời sai không biến nó thành đường hầm cho thứ khác
	ips, err := lookup(u.Hostname())
	if err != nil || len(ips) == 0 {
		return fmt.Errorf("Could not look up the address of %s", u.Hostname())
	}
	ep, err := netip.ParseAddrPort(r.Endpoint)
	if err != nil {
		return errors.New("The board gave a malformed Endpoint.")
	}
	match := false
	for _, ip := range ips {
		if ip.Unmap() == ep.Addr().Unmap() {
			match = true
		}
	}
	if !match {
		return fmt.Errorf("Endpoint %s is not the address of %s", ep.Addr(), u.Hostname())
	}
	if r.AllowedIPs != ep.Addr().String()+"/32" {
		return fmt.Errorf("AllowedIPs %q must be exactly %s/32", r.AllowedIPs, ep.Addr())
	}
	keepalive := r.Keepalive
	if keepalive <= 0 || keepalive > 120 {
		keepalive = 25
	}
	lines := fmt.Sprintf("Address = %s\n[Peer]\nPublicKey = %s\nEndpoint = %s\nAllowedIPs = %s\nPersistentKeepalive = %d\n",
		r.Address, r.ServerKey, r.Endpoint, r.AllowedIPs, keepalive)
	reply, err = service("setup", []byte(lines))
	if err != nil {
		return err
	}
	if err := json.Unmarshal([]byte(reply), &st); err == nil && st.Error != "" {
		return errors.New(st.Error)
	}
	_, err = service("on", nil)
	return err
}

func enroll(board, code string) error {
	client := &http.Client{Timeout: 20 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	lookup := func(host string) ([]netip.Addr, error) {
		addrs, err := net.LookupHost(host)
		var out []netip.Addr
		for _, a := range addrs {
			if ip, e := netip.ParseAddr(a); e == nil && ip.Is4() {
				out = append(out, ip)
			}
		}
		return out, err
	}
	return enrollWith(board, code, client, lookup, ask)
}
