package main

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"os/user"
	"path/filepath"
	"strconv"
)

// Linux: the Viewer takes sessions in a process of the person signed in (run_as_user), so that person must read the file, and only them.
// Ubuntu gives each person a group of their own: the file is root's, that group may read it, nobody may change it but root. Where the
// person's group is shared, an access rule for that person alone is used instead (setfacl), and without it the window is refused.
// Linux: Viewer nhận phiên trong một tiến trình của người đăng nhập (run_as_user), nên người đó phải đọc được file, và chỉ người đó.
// Ubuntu cho mỗi người một nhóm riêng: file là của root, nhóm đó được đọc, không ai ngoài root sửa được. Khi nhóm của người đó dùng chung,
// một luật quyền chỉ cho người đó được dùng thay (setfacl), và không có nó thì cửa bị từ chối.
func viewerOpenPath() string {
	return "/etc/ai-worker-viewer/viewer-open.json"
}

func writeOpenFile(path, text string, reader int) error {
	u, err := user.LookupId(strconv.Itoa(reader))
	if err != nil || reader <= 0 {
		return errors.New("who asked is not known")
	}
	gid := 0
	if g, err := user.LookupGroupId(u.Gid); err == nil && g.Name == u.Username {
		gid, _ = strconv.Atoi(u.Gid)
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
	if gid != 0 {
		if err := tmp.Chown(0, gid); err != nil {
			tmp.Close()
			return err
		}
		if err := tmp.Chmod(0o640); err != nil {
			tmp.Close()
			return err
		}
	} else {
		cmd := exec.Command("setfacl", "-m", "u:"+strconv.Itoa(reader)+":r", tmp.Name())
		cmd.Env = []string{"PATH=/usr/sbin:/usr/bin:/sbin:/bin"}
		if out, err := cmd.CombinedOutput(); err != nil {
			tmp.Close()
			return fmt.Errorf("this person has no group of their own and setfacl failed: %v %s", err, out)
		}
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
