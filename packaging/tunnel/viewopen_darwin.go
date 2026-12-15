package main

import (
	"fmt"
	"os"
	"os/exec"
	"os/user"
	"path/filepath"
	"strconv"
)

// macOS: the Viewer takes sessions in a process of the person signed in (its LaunchAgent), so the file is root's, mode 600, with one
// access rule that lets that person, the one who asked on the socket, read it. Root stays its owner, so the person cannot change it.
// macOS: Viewer nhận phiên trong một tiến trình của người đăng nhập (LaunchAgent của nó), nên file là của root, quyền 600, kèm một luật
// quyền cho người đó, người đã xin qua socket, đọc nó. Root vẫn là chủ, nên người đó không sửa được file.
func viewerOpenPath() string {
	return "/Library/Application Support/AIWorkerViewer/" + "viewer-open.json"
}

func writeOpenFile(path, text string, reader int) error {
	u, err := user.LookupId(strconv.Itoa(reader))
	if err != nil || reader <= 0 {
		return fmt.Errorf("who asked is not known")
	}
	tmp, err := os.CreateTemp(filepath.Dir(path), ".viewer-open-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())
	if err := tmp.Chmod(0o600); err != nil {
		tmp.Close()
		return err
	}
	// the rule before the content: the password is never readable by anyone else, not even for a moment
	// luật quyền trước nội dung: mật khẩu không bao giờ để người khác đọc được, dù chỉ một lúc
	if out, err := exec.Command("/bin/chmod", "+a", "user:"+u.Username+" allow read", tmp.Name()).CombinedOutput(); err != nil {
		tmp.Close()
		return fmt.Errorf("chmod +a: %v %s", err, out)
	}
	if _, err := tmp.WriteString(text); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), path)
}
