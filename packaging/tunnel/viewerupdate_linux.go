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

// installViewer leaves an admin's Viewer alone; apt may be busy with something else, so it waits for its lock up to 5 minutes
// installViewer để nguyên Viewer của quản trị; apt có thể đang bận việc khác, nên nó chờ khoá của apt tới 5 phút
func installViewer(path string) error {
	role, _ := os.ReadFile("/etc/ai-worker-viewer/ai-worker-viewer.json")
	if bytes.Contains(role, []byte(`"admin"`)) {
		return errors.New("this computer's Viewer is an admin one")
	}
	cmd := exec.Command("/usr/bin/apt-get", "install", "-y", "-o", "DPkg::Lock::Timeout=300", path)
	cmd.Env = []string{"PATH=/usr/sbin:/usr/bin:/sbin:/bin", "DEBIAN_FRONTEND=noninteractive", "LANG=C"}
	done := make(chan struct{})
	var out []byte
	var err error
	go func() { out, err = cmd.CombinedOutput(); close(done) }()
	select {
	case <-done:
	case <-time.After(15 * time.Minute):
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

func lastLine(out []byte) string {
	lines := bytes.Split(bytes.TrimSpace(out), []byte("\n"))
	l := string(lines[len(lines)-1])
	if len(l) > 200 {
		l = l[:200]
	}
	return l
}
