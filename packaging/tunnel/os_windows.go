package main

import (
	"fmt"
	"net"
	"os"
	"time"

	"aiworker/tunnel/internal/core/ipc/namedpipe"
	"golang.org/x/sys/windows"
)

// The control channel and private files on Windows: a named pipe that interactive users may open but whose caller must be an
// administrator of this computer (checked on its token, UAC included); files readable by SYSTEM and Administrators only.
// Kênh điều khiển và file riêng trên Windows: một named pipe mà người dùng đăng nhập mở được nhưng người gọi phải là quản trị của
// máy này (kiểm trên token của họ, kể cả UAC); file chỉ SYSTEM và Administrators đọc được.

const sockPath = `\\.\pipe\ai-worker-tunnel`

// SYSTEM and Administrators full, interactive users read and write (the token check in allowed decides)
// SYSTEM và Administrators toàn quyền, người dùng đăng nhập đọc và ghi (phép kiểm token trong allowed quyết định)
const pipeSDDL = "O:SYD:P(A;;GA;;;SY)(A;;GA;;;BA)(A;;GRGW;;;IU)"

// only SYSTEM and Administrators, nothing inherited from the folder
// chỉ SYSTEM và Administrators, không thừa kế gì từ thư mục
const fileSDDL = "D:P(A;;FA;;;SY)(A;;FA;;;BA)"

func isAdmin() bool { return windows.GetCurrentProcessToken().IsElevated() }

// staff changes nothing here: the pipe already lets every account knock (pipeSDDL)
// staff không đổi gì ở đây: pipe vốn đã cho mọi tài khoản gõ cửa (pipeSDDL)
func listenControl(_ bool) (net.Listener, error) {
	sd, err := windows.SecurityDescriptorFromString(pipeSDDL)
	if err != nil {
		return nil, err
	}
	return (&namedpipe.ListenConfig{SecurityDescriptor: sd}).Listen(sockPath)
}

func cleanupControl() {}

// peerUID: the Viewer reads the open window as SYSTEM on Windows, so who asked does not matter for the file
// peerUID: trên Windows Viewer đọc cửa mở bằng SYSTEM, nên ai xin không ảnh hưởng tới file
func peerUID(net.Conn) int { return -1 }

func dialControl() (net.Conn, error) { return namedpipe.DialTimeout(sockPath, 3*time.Second) }

// allowed: the caller's process token, or the full token behind it when UAC gave the person a filtered one, holds Administrators.
// So an administrator can switch it from the tray app without "Run as administrator", and a standard user cannot.
// allowed: token tiến trình của người gọi, hoặc token đầy đủ phía sau khi UAC chỉ đưa cho họ token đã lọc, có nhóm Administrators.
// Nhờ vậy quản trị bật tắt được từ app khay mà không cần "Run as administrator", còn người dùng thường thì không.
func allowed(c net.Conn) bool {
	p, ok := c.(interface{ Handle() windows.Handle })
	if !ok {
		return false
	}
	var pid uint32
	if windows.GetNamedPipeClientProcessId(p.Handle(), &pid) != nil {
		return false
	}
	proc, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return false
	}
	defer windows.CloseHandle(proc)
	var tok windows.Token
	if windows.OpenProcessToken(proc, windows.TOKEN_QUERY, &tok) != nil {
		return false
	}
	defer tok.Close()
	admins, err := windows.CreateWellKnownSid(windows.WinBuiltinAdministratorsSid)
	if err != nil {
		return false
	}
	if tok.IsElevated() {
		return true
	}
	if member, err := tok.IsMember(admins); err == nil && member {
		return true
	}
	linked, err := tok.GetLinkedToken()
	if err != nil {
		return false
	}
	defer linked.Close()
	member, err := linked.IsMember(admins)
	return err == nil && member
}

func checkPrivate(path string, _ os.FileInfo) error {
	sd, err := windows.GetNamedSecurityInfo(path, windows.SE_FILE_OBJECT, windows.DACL_SECURITY_INFORMATION)
	if err != nil {
		return err
	}
	dacl, _, err := sd.DACL()
	if err != nil || dacl == nil {
		return fmt.Errorf("%s has no access list: reinstall to fix it", path)
	}
	// every entry must grant to SYSTEM or Administrators only
	// mọi mục phải chỉ cấp cho SYSTEM hoặc Administrators
	system, _ := windows.CreateWellKnownSid(windows.WinLocalSystemSid)
	admins, _ := windows.CreateWellKnownSid(windows.WinBuiltinAdministratorsSid)
	for i := uint32(0); i < uint32(dacl.AceCount); i++ {
		var ace *windows.ACCESS_ALLOWED_ACE
		if windows.GetAce(dacl, i, &ace) != nil {
			return fmt.Errorf("%s: unreadable access list", path)
		}
		if ace.Header.AceType != windows.ACCESS_ALLOWED_ACE_TYPE {
			continue
		}
		sid := (*windows.SID)(unsafePointer(&ace.SidStart))
		if !sid.Equals(system) && !sid.Equals(admins) {
			return fmt.Errorf("%s can be read by others than SYSTEM and Administrators", path)
		}
	}
	return nil
}

func restrictPrivate(path string) error {
	sd, err := windows.SecurityDescriptorFromString(fileSDDL)
	if err != nil {
		return err
	}
	dacl, _, err := sd.DACL()
	if err != nil {
		return err
	}
	return windows.SetNamedSecurityInfo(path, windows.SE_FILE_OBJECT,
		windows.DACL_SECURITY_INFORMATION|windows.PROTECTED_DACL_SECURITY_INFORMATION, nil, nil, dacl, nil)
}
