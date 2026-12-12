//go:build !windows

package main

import (
	"fmt"
	"net"
	"os"
	"time"
)

// The control channel and private files on macOS and Linux: a Unix socket root:<admin group> 0660, files mode 600.
// Kênh điều khiển và file riêng trên macOS và Linux: socket Unix root:<nhóm quản trị> 0660, file quyền 600.

func isAdmin() bool { return os.Geteuid() == 0 }

// listenControl opens the socket. On a staff computer (usersMaySwitch) every account signed in may knock (0666), so a person who is not
// an admin of the computer can still see Tunnel and turn it back on; what they may ask stays staffMay (serve.go handle).
// listenControl mở socket. Trên máy nhân viên (usersMaySwitch) mọi tài khoản đăng nhập đều gõ cửa được (0666), để người không phải quản
// trị máy vẫn xem được Tunnel và bật lại; những gì họ được hỏi vẫn chỉ là staffMay (serve.go handle).
func listenControl(staff bool) (net.Listener, error) {
	_ = os.Remove(sockPath)
	l, err := net.Listen("unix", sockPath)
	if err != nil {
		return nil, err
	}
	if err := os.Chown(sockPath, 0, controlGID()); err != nil {
		l.Close()
		return nil, err
	}
	mode := os.FileMode(0o660)
	if staff {
		mode = 0o666
	}
	if err := os.Chmod(sockPath, mode); err != nil {
		l.Close()
		return nil, err
	}
	return l, nil
}

func cleanupControl() { _ = os.Remove(sockPath) }

func dialControl() (net.Conn, error) { return net.DialTimeout("unix", sockPath, 3*time.Second) }

func checkPrivate(path string, st os.FileInfo) error {
	if st.Mode().Perm()&0o077 != 0 {
		return fmt.Errorf("%s can be read by others: chmod 600 %s", path, path)
	}
	return nil
}

func restrictPrivate(string) error { return nil }
