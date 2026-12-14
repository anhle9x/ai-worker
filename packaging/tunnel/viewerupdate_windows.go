package main

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/svc"
	"golang.org/x/sys/windows/svc/mgr"
)

// The Windows steps of the Viewer update (viewerupdate.go): the setup program the staff .msi carries, run as SYSTEM.
// Các bước Windows của việc cập nhật Viewer (viewerupdate.go): chương trình cài mà .msi nhân viên mang theo, chạy bằng SYSTEM.

// checkAdminOnly: the same rule as the Tunnel settings, only SYSTEM and Administrators in the access list.
// checkAdminOnly: cùng luật với thiết lập Tunnel, chỉ SYSTEM và Administrators trong danh sách quyền.
func checkAdminOnly(path string, st os.FileInfo) error { return checkPrivate(path, st) }

// one Viewer build for every Windows computer: it is a 64-bit Intel program, which Windows on ARM runs too
// một bản Viewer cho mọi máy Windows: chương trình Intel 64-bit, Windows trên ARM cũng chạy được
func viewerTarget() string { return "windows-amd64" }

func viewerDir() string {
	pf := os.Getenv("ProgramW6432")
	if pf == "" {
		pf = os.Getenv("ProgramFiles")
	}
	return filepath.Join(pf, "AIWorkerViewer")
}

func viewerInstalled() bool {
	st, err := os.Stat(filepath.Join(viewerDir(), "AIWorkerViewer.exe"))
	return err == nil && st.Mode().IsRegular()
}

func system32(name string) string {
	return filepath.Join(os.Getenv("SystemRoot"), "System32", name)
}

// viewerVersion: the product version in the installed program's version resource, "" when it cannot be read
// viewerVersion: phiên bản sản phẩm trong phần thông tin phiên bản của chương trình đã cài, "" khi không đọc được
func viewerVersion() string {
	exe := filepath.Join(viewerDir(), "AIWorkerViewer.exe")
	size, err := windows.GetFileVersionInfoSize(exe, nil)
	if err != nil || size == 0 || size > 1<<20 {
		return ""
	}
	buf := make([]byte, size)
	if err := windows.GetFileVersionInfo(exe, 0, size, unsafe.Pointer(&buf[0])); err != nil {
		return ""
	}
	var info *windows.VS_FIXEDFILEINFO
	var n uint32
	if err := windows.VerQueryValue(unsafe.Pointer(&buf[0]), `\`, unsafe.Pointer(&info), &n); err != nil || info == nil || n == 0 {
		return ""
	}
	return fmt.Sprintf("%d.%d.%d", info.ProductVersionMS>>16, info.ProductVersionMS&0xffff, info.ProductVersionLS>>16)
}

// viewerSessionActive: someone is connected while the Viewer's connection window runs (AIWorkerViewer.exe --cm). The command lines are
// read with PowerShell from System32, by its full path.
// viewerSessionActive: có người đang kết nối khi cửa sổ kết nối của Viewer đang chạy (AIWorkerViewer.exe --cm). Dòng lệnh được đọc bằng
// PowerShell trong System32, theo đường dẫn đầy đủ.
func viewerSessionActive() bool {
	cmd := exec.Command(system32(`WindowsPowerShell\v1.0\powershell.exe`), "-NoProfile", "-NonInteractive", "-Command",
		`Get-CimInstance Win32_Process -Filter "Name='AIWorkerViewer.exe'" | ForEach-Object { $_.CommandLine }`)
	out, err := cmd.Output()
	if err != nil {
		// unknown: taken as a session, so an update never cuts one
		// không biết: coi như có phiên, để bản cập nhật không bao giờ cắt ngang phiên nào
		return true
	}
	for _, line := range strings.Split(string(out), "\n") {
		if strings.Contains(line, " --cm") {
			return true
		}
	}
	return false
}

// installViewer runs the setup program as install-viewer.ps1 does, puts the role file back if the setup changed it, and restarts the
// Viewer's service so it reads that file.
// installViewer chạy chương trình cài như install-viewer.ps1, đặt lại file vai trò nếu bước cài đã đổi nó, rồi khởi động lại dịch vụ của
// Viewer để nó đọc file đó.
func installViewer(path string) error {
	exe := filepath.Join(viewerDir(), "AIWorkerViewer.exe")
	role := filepath.Join(viewerDir(), "ai-worker-viewer.json")
	saved, err := os.ReadFile(role)
	if err != nil || !bytes.Contains(saved, []byte(`"staff"`)) {
		return errors.New("this computer's Viewer is not a staff one")
	}
	before, _ := os.Stat(exe)
	cmd := exec.Command(path, "--silent-install")
	if err := cmd.Start(); err != nil {
		return err
	}
	done := make(chan error, 1)
	go func() { done <- cmd.Wait() }()
	select {
	case err = <-done:
	case <-time.After(5 * time.Minute):
		_ = cmd.Process.Kill()
		return errors.New("the Viewer setup did not finish in 5 minutes")
	}
	if err != nil {
		return fmt.Errorf("the Viewer setup failed: %v", err)
	}
	// the setup hands over to the Viewer it unpacked: wait until the installed program is replaced
	// chương trình cài giao việc cho bản Viewer nó giải nén: chờ tới khi chương trình đã cài được thay
	for i := 0; i < 60; i++ {
		if st, err := os.Stat(exe); err == nil && (before == nil || !st.ModTime().Equal(before.ModTime()) || st.Size() != before.Size()) {
			break
		}
		time.Sleep(2 * time.Second)
	}
	time.Sleep(5 * time.Second)
	if now, _ := os.ReadFile(role); !bytes.Equal(now, saved) {
		if err := os.WriteFile(role, saved, 0o644); err != nil {
			return err
		}
	}
	return restartService("AIWorkerViewer")
}

func restartService(name string) error {
	m, err := mgr.Connect()
	if err != nil {
		return err
	}
	defer m.Disconnect()
	s, err := m.OpenService(name)
	if err != nil {
		return err
	}
	defer s.Close()
	if st, err := s.Query(); err == nil && st.State != svc.Stopped {
		_, _ = s.Control(svc.Stop)
		for i := 0; i < 30; i++ {
			if st, err := s.Query(); err == nil && st.State == svc.Stopped {
				break
			}
			time.Sleep(time.Second)
		}
	}
	return s.Start()
}
