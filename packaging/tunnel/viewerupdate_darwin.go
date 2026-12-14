package main

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"runtime"
	"strings"
)

// The macOS steps of the Viewer update (viewerupdate.go): the same staff package the Mac installer carries (packaging/viewer/build-mac-pkg.sh),
// one for each chip, put in place by macOS's installer as root.
// Các bước macOS của việc cập nhật Viewer (viewerupdate.go): cùng gói nhân viên mà bộ cài Mac mang (packaging/viewer/build-mac-pkg.sh),
// mỗi loại chip một gói, do trình cài của macOS đặt vào bằng root.

const viewerApp = "/Applications/AIWorkerViewer.app"

func viewerTarget() string {
	if runtime.GOARCH == "arm64" {
		return "mac-arm64"
	}
	return "mac-x64"
}

func viewerInstalled() bool {
	st, err := os.Stat(viewerApp + "/Contents/MacOS/AIWorkerViewer")
	return err == nil && st.Mode().IsRegular()
}

// viewerVersion: CFBundleShortVersionString of the installed app, "" when it cannot be read
// viewerVersion: CFBundleShortVersionString của app đã cài, "" khi không đọc được
func viewerVersion() string {
	out, err := exec.Command("/usr/bin/defaults", "read", viewerApp+"/Contents/Info", "CFBundleShortVersionString").Output()
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(out))
}

// viewerSessionActive: someone is connected while the Viewer's connection window runs (AIWorkerViewer --cm)
// viewerSessionActive: có người đang kết nối khi cửa sổ kết nối của Viewer đang chạy (AIWorkerViewer --cm)
func viewerSessionActive() bool {
	out, err := exec.Command("/bin/ps", "-axww", "-o", "command=").Output()
	if err != nil {
		return true
	}
	for _, line := range strings.Split(string(out), "\n") {
		if strings.Contains(line, "AIWorkerViewer") && strings.Contains(line, " --cm") {
			return true
		}
	}
	return false
}

// installViewer leaves an admin's Viewer alone: the staff package would make it a staff one
// installViewer để nguyên Viewer của quản trị: gói nhân viên sẽ biến nó thành Viewer nhân viên
func installViewer(path string) error {
	role, _ := os.ReadFile("/Library/Application Support/AIWorkerViewer/ai-worker-viewer.json")
	if bytes.Contains(role, []byte(`"admin"`)) {
		return errors.New("this computer's Viewer is an admin one")
	}
	out, err := exec.Command("/usr/sbin/installer", "-pkg", path, "-target", "/").CombinedOutput()
	if err != nil {
		return fmt.Errorf("the macOS installer failed: %v %s", err, lastLine(out))
	}
	return nil
}

func lastLine(out []byte) string {
	lines := strings.Split(strings.TrimSpace(string(out)), "\n")
	l := lines[len(lines)-1]
	if len(l) > 200 {
		l = l[:200]
	}
	return l
}
