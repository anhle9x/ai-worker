package main

import (
	"bufio"
	"crypto/rand"
	"encoding/base64"
	"errors"
	"fmt"
	"net/netip"
	"os"
	"path/filepath"
	"strings"

	"golang.org/x/crypto/curve25519"
)

// Setting the tunnel up on a Mac without typing a command: the service makes the private key itself and gives out only the
// public one (to paste into tunnel-server.sh --add <name> <IP> --key on the server); the lines the script prints back
// (Address and the [Peer] block) are then pasted into the service. A private key is never accepted from outside and never leaves.
// Dựng đường hầm trên máy Mac mà không gõ lệnh: dịch vụ tự tạo khoá riêng và chỉ đưa ra khoá công khai (để dán vào
// tunnel-server.sh --add <tên> <IP> --key trên máy chủ); các dòng script in lại (Address và khối [Peer]) được dán vào dịch vụ.
// Khoá riêng không bao giờ được nhận từ ngoài vào và không bao giờ đi ra.

func newPrivateKey() ([]byte, error) {
	priv := make([]byte, 32)
	if _, err := rand.Read(priv); err != nil {
		return nil, err
	}
	priv[0] &= 248
	priv[31] = (priv[31] & 127) | 64
	return priv, nil
}

func publicOf(priv []byte) (string, error) {
	pub, err := curve25519.X25519(priv, curve25519.Basepoint)
	if err != nil {
		return "", err
	}
	return base64.StdEncoding.EncodeToString(pub), nil
}

// readPrivate returns the private key in the config, or nil when there is none yet.
// readPrivate trả khoá riêng trong cấu hình, hoặc nil khi chưa có.
func readPrivate(path string) ([]byte, error) {
	f, err := os.Open(path)
	if errors.Is(err, os.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	defer f.Close()
	s := bufio.NewScanner(f)
	for s.Scan() {
		k, v, ok := strings.Cut(s.Text(), "=")
		if ok && strings.EqualFold(strings.TrimSpace(k), "PrivateKey") {
			b, err := base64.StdEncoding.DecodeString(strings.TrimSpace(v))
			if err != nil || len(b) != 32 {
				return nil, errors.New("the PrivateKey in the settings is damaged")
			}
			return b, nil
		}
	}
	return nil, s.Err()
}

// writePrivateFile replaces path with text, mode 600, through a temporary file in the same folder.
// writePrivateFile thay path bằng text, quyền 600, qua một file tạm cùng thư mục.
func writePrivateFile(path, text string) error {
	tmp, err := os.CreateTemp(filepath.Dir(path), ".tunnel-*.conf")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if err := tmp.Chmod(0o600); err != nil {
		tmp.Close()
		return err
	}
	if _, err := tmp.WriteString(text); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	if err := os.Rename(tmp.Name(), path); err != nil {
		return err
	}
	return restrictPrivate(path)
}

// ensureKey makes a key the first time and answers the public half.
// ensureKey tạo khoá ở lần đầu và trả nửa công khai.
func ensureKey(path string) (string, error) {
	priv, err := readPrivate(path)
	if err != nil {
		return "", err
	}
	if priv == nil {
		if priv, err = newPrivateKey(); err != nil {
			return "", err
		}
		if err := writePrivateFile(path, "[Interface]\nPrivateKey = "+base64.StdEncoding.EncodeToString(priv)+"\n"); err != nil {
			return "", err
		}
	}
	return publicOf(priv)
}

// peerKeys are the only lines taken from pasted text; everything else (the script's own sentences, blank lines) is skipped.
// peerKeys là những dòng duy nhất được lấy từ chữ dán vào; mọi thứ khác (câu của script, dòng trống) bị bỏ qua.
var peerKeys = map[string]string{"address": "Address", "publickey": "PublicKey", "endpoint": "Endpoint", "allowedips": "AllowedIPs", "persistentkeepalive": "PersistentKeepalive"}

// applySetup keeps the private key already here and takes Address and the [Peer] lines from the pasted text.
// applySetup giữ khoá riêng đang có và lấy Address cùng các dòng [Peer] từ chữ dán vào.
func applySetup(path, pasted string) error {
	priv, err := readPrivate(path)
	if err != nil {
		return err
	}
	if priv == nil {
		return errors.New("No key yet: choose Copy public key first.")
	}
	got := map[string]string{}
	for _, line := range strings.Split(pasted, "\n") {
		k, v, ok := strings.Cut(line, "=")
		k, v = strings.ToLower(strings.TrimSpace(k)), strings.TrimSpace(v)
		if !ok || k == "" {
			continue
		}
		if k == "privatekey" {
			return errors.New("The pasted text contains a private key: paste only the Address line and the [Peer] block the server printed.")
		}
		if name, known := peerKeys[k]; known {
			if _, dup := got[name]; dup {
				return fmt.Errorf("%s is there twice: paste one device only", name)
			}
			got[name] = v
		}
	}
	for _, need := range []string{"Address", "PublicKey", "Endpoint", "AllowedIPs"} {
		if got[need] == "" {
			return fmt.Errorf("The %s line is missing: paste the Address line and the whole [Peer] block the server printed.", need)
		}
	}
	// only single addresses: this tunnel carries the server's own IP, never a whole network or everything
	// chỉ địa chỉ lẻ: đường hầm này chở đúng IP của máy chủ, không bao giờ cả một mạng hay mọi thứ
	for _, p := range strings.Split(got["AllowedIPs"], ",") {
		pp, err := netip.ParsePrefix(strings.TrimSpace(p))
		if err != nil || !pp.Addr().Is4() || pp.Bits() != 32 {
			return fmt.Errorf("AllowedIPs takes only single IPv4 addresses like x.x.x.x/32, not %q", strings.TrimSpace(p))
		}
	}
	text := "[Interface]\nPrivateKey = " + base64.StdEncoding.EncodeToString(priv) + "\nAddress = " + got["Address"] + "\n\n[Peer]\n"
	for _, name := range []string{"PublicKey", "Endpoint", "AllowedIPs", "PersistentKeepalive"} {
		if got[name] != "" {
			text += name + " = " + got[name] + "\n"
		}
	}
	// checked with the same reader the tunnel uses, before anything is replaced
	// kiểm bằng chính bộ đọc mà đường hầm dùng, trước khi thay gì
	tmp, err := os.CreateTemp(filepath.Dir(path), ".check-*.conf")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	tmp.Chmod(0o600)
	tmp.WriteString(text)
	tmp.Close()
	if _, err := parse(tmp.Name()); err != nil {
		return err
	}
	return writePrivateFile(path, text)
}

// configured answers whether the config has everything the tunnel needs.
// configured trả lời cấu hình đã đủ cho đường hầm chưa.
func configured(path string) bool {
	_, err := parse(path)
	return err == nil
}
