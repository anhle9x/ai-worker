package main

import (
	"os"
	"path/filepath"
)

// The macOS steps of the Tunnel update (tunnelupdate.go). The program and the updater's copy sit in the Tunnel folder (install-staff.sh);
// the updater runs as its own LaunchDaemon, com.ai-worker.tunnel-update, at start-up and when the service hands it an update.
// Các bước macOS của việc cập nhật Tunnel (tunnelupdate.go). Chương trình và bản sao của bộ cập nhật nằm trong thư mục Tunnel
// (install-staff.sh); bộ cập nhật chạy thành LaunchDaemon riêng, com.ai-worker.tunnel-update, lúc khởi động máy và khi dịch vụ giao bản cập nhật.

const macTunnelDir = "/Library/Application Support/AI Worker Tunnel"

func programPaths() (string, string) {
	program := filepath.Join(macTunnelDir, "aiw-tunnel")
	if st, err := os.Lstat(program); err != nil || !st.Mode().IsRegular() {
		return "", ""
	}
	return program, filepath.Join(macTunnelDir, "aiw-tunnel-update")
}

// startMainService restarts the service: launchd stops the old program and starts the one now in place
// startMainService khởi động lại dịch vụ: launchd dừng chương trình cũ và chạy chương trình vừa vào chỗ
func startMainService() error {
	return run("/bin/launchctl", "kickstart", "-k", "system/com.ai-worker.tunnel")
}

func launchUpdater() error {
	return run("/bin/launchctl", "kickstart", "system/com.ai-worker.tunnel-update")
}
