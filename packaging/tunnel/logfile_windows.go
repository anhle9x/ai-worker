package main

import (
	"log"
	"os"
	"path/filepath"
)

// On Windows a service has nowhere to write: what the service and the updater log goes to a file next to the settings, in the folder only
// SYSTEM and Administrators may read (install-tunnel.ps1). One older file is kept, so the log never grows past twice logFileMax.
// Trên Windows dịch vụ không có chỗ ghi: những gì dịch vụ và bộ cập nhật ghi đi vào một file cạnh thiết lập, trong thư mục chỉ SYSTEM và
// Administrators đọc được (install-tunnel.ps1). Giữ một file cũ hơn, nên nhật ký không bao giờ lớn quá hai lần logFileMax.

const logFileMax = 1 << 20

// logToFile sends the log to dir\name; when it cannot, the log stays where it was.
// logToFile đưa nhật ký vào dir\name; không được thì nhật ký giữ chỗ cũ.
func logToFile(dir, name string) {
	path := filepath.Join(dir, name)
	if st, err := os.Lstat(path); err == nil && st.Size() > logFileMax {
		_ = os.Rename(path, path+".old")
	}
	f, err := os.OpenFile(path, os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o600)
	if err != nil {
		return
	}
	log.SetOutput(f)
}
