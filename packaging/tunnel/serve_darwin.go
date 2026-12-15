package main

import (
	"net"
	"os/user"
	"slices"
	"strconv"

	"golang.org/x/sys/unix"
)

// The background service listens on a local socket that only root and the Mac's admins may open:
// the file is root:admin 0660, and each caller's user is checked again with LOCAL_PEERCRED.
// It answers on, off, status, pubkey (the public key only) and setup (the lines the server printed); no answer carries a private key.
// Dịch vụ nền nghe trên một socket cục bộ mà chỉ root và quản trị của máy Mac mở được:
// file thuộc root:admin 0660, và người gọi được kiểm lại bằng LOCAL_PEERCRED.
// Nó trả lời on, off, status, pubkey (chỉ khoá công khai) và setup (các dòng máy chủ in ra); không câu trả lời nào mang khoá riêng.
const sockPath = "/var/run/ai-worker-tunnel.sock"

// the "admin" group on macOS
// nhóm "admin" trên macOS
const adminGID = 80

func controlGID() int { return adminGID }

// allowed answers whether the caller is root or in the admin group.
// allowed trả lời người gọi có phải root hay thuộc nhóm admin không.
// peerUID is the user id of the process at the other end of the socket, -1 when it cannot be read
// peerUID là mã người dùng của tiến trình ở đầu kia socket, -1 khi không đọc được
func peerUID(conn net.Conn) int {
	c, ok := conn.(*net.UnixConn)
	if !ok {
		return -1
	}
	raw, err := c.SyscallConn()
	if err != nil {
		return -1
	}
	var cred *unix.Xucred
	var cerr error
	if err := raw.Control(func(fd uintptr) { cred, cerr = unix.GetsockoptXucred(int(fd), unix.SOL_LOCAL, unix.LOCAL_PEERCRED) }); err != nil || cerr != nil {
		return -1
	}
	return int(cred.Uid)
}

func allowed(conn net.Conn) bool {
	c, ok := conn.(*net.UnixConn)
	if !ok {
		return false
	}
	raw, err := c.SyscallConn()
	if err != nil {
		return false
	}
	var cred *unix.Xucred
	var cerr error
	if err := raw.Control(func(fd uintptr) { cred, cerr = unix.GetsockoptXucred(int(fd), unix.SOL_LOCAL, unix.LOCAL_PEERCRED) }); err != nil || cerr != nil {
		return false
	}
	if cred.Uid == 0 {
		return true
	}
	u, err := user.LookupId(strconv.Itoa(int(cred.Uid)))
	if err != nil {
		return false
	}
	gids, err := u.GroupIds()
	return err == nil && slices.Contains(gids, strconv.Itoa(adminGID))
}
