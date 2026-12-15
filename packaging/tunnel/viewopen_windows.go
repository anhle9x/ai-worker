package main

import (
	"os"
	"path/filepath"
)

// Windows: the Viewer takes sessions as SYSTEM, so the file is for SYSTEM and Administrators only. Its folder lets everyone read, so the
// temporary file is locked before anything is written in it, and only then put in place.
// Windows: Viewer nhận phiên bằng SYSTEM, nên file chỉ dành cho SYSTEM và Administrators. Thư mục của nó cho mọi người đọc, nên file tạm
// được khoá trước khi ghi gì vào, rồi mới đặt vào chỗ.
func viewerOpenPath() string {
	return filepath.Join(viewerDir(), "viewer-open.json")
}

func writeOpenFile(path, text string, _ int) error {
	tmp, err := os.CreateTemp(filepath.Dir(path), ".viewer-open-*")
	if err != nil {
		return err
	}
	name := tmp.Name()
	defer os.Remove(name)
	if err := restrictPrivate(name); err != nil {
		tmp.Close()
		return err
	}
	if _, err := tmp.WriteString(text); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(name, path)
}
