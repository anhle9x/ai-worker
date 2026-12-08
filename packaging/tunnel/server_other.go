//go:build !linux

package main

import "errors"

// The server side runs on the board server, which is Linux (install.sh needs systemd).
// Phía máy chủ chạy trên máy chủ bảng, vốn là Linux (install.sh cần systemd).
func runServer(string) error { return errors.New("aiw-tunnel server runs on Linux only") }
