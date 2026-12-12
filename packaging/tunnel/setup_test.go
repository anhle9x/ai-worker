package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// what tunnel-server.sh --add <name> <IP> --key prints, sentences included
// những gì tunnel-server.sh --add <tên> <IP> --key in ra, kể cả các câu chữ
const printed = `=== On the computer: in its tunnel app, edit the tunnel that made this key. Keep its PrivateKey line, add the Address line under [Interface], and the [Peer] block after it, then save: ===
Address = 10.99.0.4/32

[Peer]
PublicKey = uO1GwhvggUqxAwnXmUKfet46u+Xf75chTenouIZyNE4=
Endpoint = 203.0.113.10:51820
AllowedIPs = 203.0.113.10/32
PersistentKeepalive = 25
`

func TestSetupFlow(t *testing.T) {
	conf := filepath.Join(t.TempDir(), "tunnel.conf")
	if configured(conf) {
		t.Fatal("configured before anything")
	}
	if err := applySetup(conf, printed); err == nil {
		t.Fatal("setup accepted without a key")
	}
	pub, err := ensureKey(conf)
	if err != nil || len(pub) != 44 {
		t.Fatalf("ensureKey: %q %v", pub, err)
	}
	if again, _ := ensureKey(conf); again != pub {
		t.Fatal("the key changed on the second call")
	}
	if st, _ := os.Stat(conf); st.Mode().Perm() != 0o600 {
		t.Fatalf("mode %v", st.Mode().Perm())
	}
	if err := applySetup(conf, printed); err != nil {
		t.Fatal(err)
	}
	if !configured(conf) {
		t.Fatal("not configured after setup")
	}
	if again, _ := ensureKey(conf); again != pub {
		t.Fatal("setup lost the private key")
	}
	c, _ := parse(conf)
	if c.address.String() != "10.99.0.4/32" || c.endpoint != "203.0.113.10:51820" || c.keepalive != 25 {
		t.Fatalf("parsed %+v", c)
	}
}

func TestSetupRefuses(t *testing.T) {
	conf := filepath.Join(t.TempDir(), "tunnel.conf")
	if _, err := ensureKey(conf); err != nil {
		t.Fatal(err)
	}
	before, _ := os.ReadFile(conf)
	for name, text := range map[string]string{
		"private key":  printed + "PrivateKey = aGVsbG9oZWxsb2hlbGxvaGVsbG9oZWxsb2hlbGxvaGU=\n",
		"whole net":    strings.Replace(printed, "203.0.113.10/32", "0.0.0.0/0", 1),
		"no peer key":  strings.Replace(printed, "PublicKey", "# PublicKey", 1),
		"bad peer key": strings.Replace(printed, "NE4=", "NE=", 1),
		"two devices":  printed + printed,
		"empty":        "",
	} {
		if err := applySetup(conf, text); err == nil {
			t.Errorf("%s: accepted", name)
		}
		if after, _ := os.ReadFile(conf); string(after) != string(before) {
			t.Errorf("%s: config changed", name)
		}
	}
}

// usersMaySwitch: only a private file next to the config lets people who are not admins turn Tunnel on and off
// usersMaySwitch: chỉ một file riêng cạnh cấu hình mới cho người không phải quản trị bật tắt Tunnel
func TestUsersMaySwitch(t *testing.T) {
	dir := t.TempDir()
	conf := filepath.Join(dir, "tunnel.conf")
	if usersMaySwitch(conf) {
		t.Fatal("allowed with no file")
	}
	marker := filepath.Join(dir, usersMayFile)
	if err := os.WriteFile(marker, []byte("staff\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if usersMaySwitch(conf) {
		t.Error("allowed with a file others can read or write")
	}
	if err := os.Chmod(marker, 0o600); err != nil {
		t.Fatal(err)
	}
	if !usersMaySwitch(conf) {
		t.Error("refused with the private file")
	}
	os.Remove(marker)
	os.Mkdir(marker, 0o700)
	if usersMaySwitch(conf) {
		t.Error("allowed with a folder in place of the file")
	}
}

// staffMay: a person on a staff computer turns Tunnel on and reads it, never turns it off or sets it up
// staffMay: người dùng máy nhân viên bật Tunnel và xem nó, không bao giờ tắt hay dựng nó
func TestStaffMayOnlyTurnItOn(t *testing.T) {
	for cmd, want := range map[string]bool{"on": true, "status": true, "off": false, "setup": false, "pubkey": false, "": false} {
		if got := staffMay(cmd); got != want {
			t.Errorf("staffMay(%q) = %v, want %v", cmd, got, want)
		}
	}
}
