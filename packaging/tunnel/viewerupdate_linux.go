package main

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"time"
)

// The Ubuntu steps of the Viewer update (viewerupdate.go): the Viewer .deb, installed by apt as root. There is a Viewer for Intel and AMD
// computers only, so an ARM computer takes no update.
// Các bước Ubuntu của việc cập nhật Viewer (viewerupdate.go): gói .deb của Viewer, do apt cài bằng root. Chỉ có Viewer cho máy Intel và
// AMD, nên máy ARM không nhận bản cập nhật.

func viewerTarget() string {
	if runtime.GOARCH == "amd64" {
		return "linux-amd64"
	}
	return ""
}

func viewerInstalled() bool {
	for _, p := range []string{"/usr/bin/aiworkerviewer", "/usr/share/aiworkerviewer/aiworkerviewer"} {
		if st, err := os.Stat(p); err == nil && st.Mode().IsRegular() {
			return true
		}
	}
	return false
}

// viewerVersion: the installed package's version as dpkg knows it, "" when it is not installed through dpkg
// viewerVersion: phiên bản gói đã cài theo dpkg, "" khi nó không được cài qua dpkg
func viewerVersion() string {
	cmd := exec.Command("/usr/bin/dpkg-query", "-W", "-f=${Version}", "ai-worker-viewer")
	cmd.Env = []string{"PATH=/usr/sbin:/usr/bin:/sbin:/bin", "LANG=C"}
	out, err := cmd.Output()
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(out))
}

// viewerSessionActive: someone is connected while the Viewer's connection window runs (aiworkerviewer --cm)
// viewerSessionActive: có người đang kết nối khi cửa sổ kết nối của Viewer đang chạy (aiworkerviewer --cm)
func viewerSessionActive() bool {
	lists, _ := filepath.Glob("/proc/[0-9]*/cmdline")
	for _, p := range lists {
		b, err := os.ReadFile(p)
		if err != nil {
			continue
		}
		args := bytes.Split(b, []byte{0})
		if len(args) > 1 && bytes.HasSuffix(args[0], []byte("aiworkerviewer")) && string(args[1]) == "--cm" {
			return true
		}
	}
	return false
}

// installViewer leaves an admin's Viewer alone; apt may be busy with something else, so it waits for its lock up to 5 minutes.
// apt runs in a unit of its own (systemd-run), not inside this service's: the service's unit keeps /usr and /etc read-only and most of
// root's powers away (ProtectSystem, CapabilityBoundingSet in build-deb.py), which every program it starts inherits, so apt started
// from here directly could never unpack a package.
// installViewer để nguyên Viewer của quản trị; apt có thể đang bận việc khác, nên nó chờ khoá của apt tới 5 phút.
// apt chạy trong unit riêng (systemd-run), không phải trong unit của dịch vụ này: unit của dịch vụ giữ /usr và /etc chỉ đọc và lấy đi
// phần lớn quyền của root (ProtectSystem, CapabilityBoundingSet trong build-deb.py), mọi chương trình nó chạy đều kế thừa điều đó, nên apt
// chạy thẳng từ đây không bao giờ giải nén được gói.
func installViewer(path string) error {
	role, _ := os.ReadFile("/etc/ai-worker-viewer/ai-worker-viewer.json")
	if bytes.Contains(role, []byte(`"admin"`)) {
		return errors.New("this computer's Viewer is an admin one")
	}
	cmd := exec.Command("/usr/bin/systemd-run", aptArgs(path)...)
	cmd.Env = []string{"PATH=/usr/sbin:/usr/bin:/sbin:/bin", "LANG=C"}
	done := make(chan struct{})
	var out []byte
	var err error
	go func() { out, err = cmd.CombinedOutput(); close(done) }()
	select {
	case <-done:
	case <-time.After(16 * time.Minute):
		if cmd.Process != nil {
			_ = cmd.Process.Kill()
		}
		<-done
		return errors.New("apt did not finish in 15 minutes")
	}
	if err != nil {
		return fmt.Errorf("apt failed: %v %s", err, lastLine(out))
	}
	return nil
}

// aptArgs: systemd-run waits for the unit and passes its output and exit code back; the unit is ended after 15 minutes
// aptArgs: systemd-run chờ unit và trả lại đầu ra và mã thoát của nó; unit bị dừng sau 15 phút
func aptArgs(path string) []string {
	return []string{"--wait", "--pipe", "--quiet", "--collect", "--unit=ai-worker-viewer-update", "-p", "RuntimeMaxSec=900",
		"--setenv=DEBIAN_FRONTEND=noninteractive", "--setenv=LANG=C", "--setenv=PATH=/usr/sbin:/usr/bin:/sbin:/bin",
		"/usr/bin/apt-get", "install", "-y", "-o", "DPkg::Lock::Timeout=300", path}
}

func lastLine(out []byte) string {
	lines := bytes.Split(bytes.TrimSpace(out), []byte("\n"))
	l := string(lines[len(lines)-1])
	if len(l) > 200 {
		l = l[:200]
	}
	return l
}
