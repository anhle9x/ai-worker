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

func listenControl() (net.Listener, error) {
	_ = os.Remove(sockPath)
	l, err := net.Listen("unix", sockPath)
	if err != nil {
		return nil, err
	}
	if err := os.Chown(sockPath, 0, controlGID()); err != nil {
		l.Close()
		return nil, err
	}
	if err := os.Chmod(sockPath, 0o660); err != nil {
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
