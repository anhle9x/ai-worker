package main

import (
	"net"
	"os/user"
	"slices"
	"strconv"

	"golang.org/x/sys/unix"
)

// Linux: the socket is root:<group> 0660, the group being the one that may use sudo on this machine (sudo on Ubuntu, wheel elsewhere),
// and each caller is checked again with SO_PEERCRED.
// Linux: socket thuộc root:<nhóm> 0660, nhóm là nhóm được dùng sudo trên máy này (sudo trên Ubuntu, wheel ở nơi khác),
// và người gọi được kiểm lại bằng SO_PEERCRED.
const sockPath = "/run/ai-worker-tunnel.sock"

func controlGID() int {
	for _, name := range []string{"sudo", "wheel", "admin"} {
		if g, err := user.LookupGroup(name); err == nil {
			if id, err := strconv.Atoi(g.Gid); err == nil {
				return id
			}
		}
	}
	return 0
}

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
	var cred *unix.Ucred
	var cerr error
	if err := raw.Control(func(fd uintptr) { cred, cerr = unix.GetsockoptUcred(int(fd), unix.SOL_SOCKET, unix.SO_PEERCRED) }); err != nil || cerr != nil {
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
	var cred *unix.Ucred
	var cerr error
	if err := raw.Control(func(fd uintptr) { cred, cerr = unix.GetsockoptUcred(int(fd), unix.SOL_SOCKET, unix.SO_PEERCRED) }); err != nil || cerr != nil {
		return false
	}
	if cred.Uid == 0 {
		return true
	}
	gid := controlGID()
	if gid == 0 {
		return false
	}
	u, err := user.LookupId(strconv.Itoa(int(cred.Uid)))
	if err != nil {
		return false
	}
	gids, err := u.GroupIds()
	return err == nil && slices.Contains(gids, strconv.Itoa(gid))
}
