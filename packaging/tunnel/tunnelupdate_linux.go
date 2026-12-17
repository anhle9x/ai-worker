package main

import (
	"bytes"
	"os"
	"path/filepath"
	"runtime"
)

// The Ubuntu steps of the Tunnel update (tunnelupdate.go). The service's unit may not write the program's folder (ProtectSystem in
// build-deb.py), so the updater runs as a unit of its own, ai-worker-tunnel-update, at start-up and when the service hands it an update.
// The staff installer carries a program per chip behind a small script that picks one (board/packages.py plugin_deb_tunnel): the
// program of this chip is the one replaced, never the script.
// Các bước Ubuntu của việc cập nhật Tunnel (tunnelupdate.go). Unit của dịch vụ không được ghi thư mục chương trình (ProtectSystem trong
// build-deb.py), nên bộ cập nhật chạy thành unit riêng, ai-worker-tunnel-update, lúc khởi động máy và khi dịch vụ giao bản cập nhật.
// Bộ cài nhân viên mang mỗi chip một chương trình sau một script nhỏ chọn đúng chương trình (board/packages.py plugin_deb_tunnel): chương
// trình của chip này là cái được thay, không bao giờ là script.

const linuxTunnelLib = "/usr/lib/ai-worker-tunnel"

func isProgram(path string) bool {
	st, err := os.Lstat(path)
	if err != nil || !st.Mode().IsRegular() {
		return false
	}
	f, err := os.Open(path)
	if err != nil {
		return false
	}
	defer f.Close()
	head := make([]byte, 4)
	_, err = f.Read(head)
	return err == nil && bytes.Equal(head, []byte("\x7fELF"))
}

func programPaths() (string, string) {
	for _, name := range []string{"aiw-tunnel-" + runtime.GOARCH, "aiw-tunnel"} {
		if p := filepath.Join(linuxTunnelLib, name); isProgram(p) {
			updater := filepath.Join(linuxTunnelLib, "aiw-tunnel-update-"+runtime.GOARCH)
			if !isProgram(updater) {
				updater = filepath.Join(linuxTunnelLib, "aiw-tunnel-update")
			}
			return p, updater
		}
	}
	return "", ""
}

func startMainService() error {
	return run("/bin/systemctl", "restart", "ai-worker-tunnel.service")
}

// launchUpdater asks systemd to start the updater's unit; it runs outside the service's unit, so stopping the service never stops it
// launchUpdater nhờ systemd bật unit của bộ cập nhật; nó chạy ngoài unit của dịch vụ, nên dừng dịch vụ không bao giờ dừng nó
func launchUpdater() error {
	return run("/bin/systemctl", "start", "--no-block", "ai-worker-tunnel-update.service")
}
