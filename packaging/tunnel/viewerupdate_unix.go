//go:build !windows

package main

import (
	"errors"
	"os"
	"syscall"
)

// checkAdminOnly says whether only root can change a file or folder: owned by root, not writable by its group or others.
// checkAdminOnly cho biết chỉ root mới sửa được một file hay thư mục: thuộc root, nhóm và người khác không ghi được.
func checkAdminOnly(path string, st os.FileInfo) error {
	sys, ok := st.Sys().(*syscall.Stat_t)
	if !ok || sys.Uid != 0 || st.Mode().Perm()&0o022 != 0 {
		return errors.New(path + " may be changed by others than root")
	}
	return nil
}
