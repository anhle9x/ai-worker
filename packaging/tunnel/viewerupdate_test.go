package main

import (
	"bytes"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"crypto/sha512"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"

	"golang.org/x/crypto/ssh"
)

// signSSH makes the same signature as `ssh-keygen -Y sign -n <namespace>`, for the tests.
// signSSH làm cùng chữ ký như `ssh-keygen -Y sign -n <namespace>`, cho bài kiểm.
func signSSH(t *testing.T, priv ed25519.PrivateKey, namespace string, message []byte) string {
	t.Helper()
	signer, err := ssh.NewSignerFromKey(priv)
	if err != nil {
		t.Fatal(err)
	}
	h := sha512.Sum512(message)
	var signed bytes.Buffer
	signed.WriteString("SSHSIG")
	putString(&signed, []byte(namespace))
	putString(&signed, nil)
	putString(&signed, []byte("sha512"))
	putString(&signed, h[:])
	sig, err := signer.Sign(rand.Reader, signed.Bytes())
	if err != nil {
		t.Fatal(err)
	}
	var blob bytes.Buffer
	blob.WriteString("SSHSIG")
	blob.Write([]byte{0, 0, 0, 1})
	putString(&blob, signer.PublicKey().Marshal())
	putString(&blob, []byte(namespace))
	putString(&blob, nil)
	putString(&blob, []byte("sha512"))
	putString(&blob, ssh.Marshal(sig))
	return "-----BEGIN SSH SIGNATURE-----\n" + base64.StdEncoding.EncodeToString(blob.Bytes()) + "\n-----END SSH SIGNATURE-----\n"
}

func newKey(t *testing.T) (ed25519.PrivateKey, ssh.PublicKey) {
	t.Helper()
	pub, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	sp, err := ssh.NewPublicKey(pub)
	if err != nil {
		t.Fatal(err)
	}
	return priv, sp
}

func manifestFor(target string, serial int64, pkg []byte) string {
	sum := sha256.Sum256(pkg)
	return fmt.Sprintf("app=ai-worker-viewer\ntarget=%s\nversion=1.5.5-1\nserial=%d\nsize=%d\nsha256=%s\n", target, serial, len(pkg), hex.EncodeToString(sum[:]))
}

func TestParseViewerManifest(t *testing.T) {
	good := manifestFor("windows-amd64", 202612131200, []byte("x"))
	if m, err := parseViewerManifest(good); err != nil || m.Serial != 202612131200 || m.Size != 1 || m.Version != "1.5.5-1" {
		t.Fatalf("good manifest refused: %v %+v", err, m)
	}
	for name, bad := range map[string]string{
		"other app":     strings.Replace(good, "app=ai-worker-viewer", "app=ai-worker-menubar-windows", 1),
		"extra line":    good + "url=https://example.com/x.exe\n",
		"twice":         good + "serial=9\n",
		"bad target":    strings.Replace(good, "windows-amd64", "windows-amd64;rm", 1),
		"bad version":   strings.Replace(good, "1.5.5-1", "1.5.5 --x", 1),
		"zero serial":   strings.Replace(good, "serial=202612131200", "serial=0", 1),
		"bad sha":       strings.Replace(good, "sha256=", "sha256=Z", 1),
		"too large":     strings.Replace(good, "size=1", "size=999999999999", 1),
		"missing field": strings.Replace(good, "size=1\n", "", 1),
	} {
		if _, err := parseViewerManifest(bad); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
}

func TestVerifySSHSig(t *testing.T) {
	priv, pub := newKey(t)
	_, other := newKey(t)
	msg := []byte(manifestFor("mac-arm64", 5, []byte("pkg")))
	sig := signSSH(t, priv, viewerNamespace, msg)
	if err := verifySSHSig(msg, sig, []ssh.PublicKey{other, pub}, viewerNamespace); err != nil {
		t.Fatalf("a good signature refused: %v", err)
	}
	if verifySSHSig(msg, sig, []ssh.PublicKey{other}, viewerNamespace) == nil {
		t.Error("a key not trusted was accepted")
	}
	if verifySSHSig(append(msg, ' '), sig, []ssh.PublicKey{pub}, viewerNamespace) == nil {
		t.Error("a changed manifest was accepted")
	}
	// an app update's signature by the same key does not install a Viewer
	// chữ ký bản cập nhật app bằng cùng khoá không cài được Viewer
	if verifySSHSig(msg, signSSH(t, priv, "ai-worker-app", msg), []ssh.PublicKey{pub}, viewerNamespace) == nil {
		t.Error("another namespace was accepted")
	}
	if verifySSHSig(msg, "nothing", []ssh.PublicKey{pub}, viewerNamespace) == nil {
		t.Error("no signature was accepted")
	}
}

// TestVerifyKeygenSignature checks a signature made by ssh-keygen itself, as packaging/sign-viewer-updates.sh makes them.
// TestVerifyKeygenSignature kiểm chữ ký do chính ssh-keygen làm, như packaging/sign-viewer-updates.sh làm.
func TestVerifyKeygenSignature(t *testing.T) {
	keygen, err := exec.LookPath("ssh-keygen")
	if err != nil {
		t.Skip("no ssh-keygen")
	}
	dir := t.TempDir()
	key := filepath.Join(dir, "key")
	if out, err := exec.Command(keygen, "-q", "-t", "ed25519", "-N", "", "-C", "test", "-f", key).CombinedOutput(); err != nil {
		t.Fatalf("%v %s", err, out)
	}
	msg := []byte(manifestFor("linux-amd64", 7, []byte("deb")))
	if err := os.WriteFile(key+".msg", msg, 0o600); err != nil {
		t.Fatal(err)
	}
	if out, err := exec.Command(keygen, "-q", "-Y", "sign", "-f", key, "-n", viewerNamespace, key+".msg").CombinedOutput(); err != nil {
		t.Fatalf("%v %s", err, out)
	}
	sig, _ := os.ReadFile(key + ".msg.sig")
	pubLine, _ := os.ReadFile(key + ".pub")
	keys, err := parseSigners(" ; " + strings.TrimSpace(string(pubLine)) + ";")
	if err != nil || len(keys) != 1 {
		t.Fatalf("signers: %v", err)
	}
	if err := verifySSHSig(msg, string(sig), keys, viewerNamespace); err != nil {
		t.Fatalf("ssh-keygen's signature refused: %v", err)
	}
	if _, err := parseSigners("ssh-ed25519 notakey"); err == nil {
		t.Error("a broken key read")
	}
}

// board is a stand-in for the team board: what it offers and what it was told.
// board là bảng giả: thứ nó đưa ra và những gì nó được báo.
type fakeBoard struct {
	manifest, signature string
	pkg                 []byte
	downloads           int
	told                []viewerState
}

func (b *fakeBoard) server(t *testing.T, target string) *httptest.Server {
	return httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/app/staff/viewer/" + target:
			if b.manifest == "" {
				http.NotFound(w, r)
				return
			}
			json.NewEncoder(w).Encode(map[string]string{"manifest": b.manifest, "signature": b.signature})
		case "/app/staff/viewer/" + target + "/package":
			b.downloads++
			w.Write(b.pkg)
		case "/app/staff/viewer/state":
			var st viewerState
			json.NewDecoder(r.Body).Decode(&st)
			b.told = append(b.told, st)
		default:
			http.NotFound(w, r)
		}
	}))
}

func TestViewerUpdateRound(t *testing.T) {
	priv, pub := newKey(t)
	target := "linux-amd64"
	pkg := []byte("the viewer package")
	b := &fakeBoard{pkg: pkg}
	srv := b.server(t, target)
	defer srv.Close()
	dir := t.TempDir()
	adminOnly = func(string, os.FileInfo) error { return nil }
	defer func() { adminOnly = checkAdminOnly }()
	var installed []string
	session := false
	failNext := false
	u := &viewerUpdater{dir: dir, board: srv.URL, target: target, keys: []ssh.PublicKey{pub}, client: srv.Client(),
		installed: func() bool { return true }, sessionActive: func() bool { return session },
		install: func(p string) error {
			got, _ := os.ReadFile(p)
			if !bytes.Equal(got, pkg) {
				t.Errorf("installed bytes differ")
			}
			if failNext {
				return errors.New("setup failed")
			}
			installed = append(installed, p)
			return nil
		}}
	offer := func(serial int64, target string, data []byte) {
		b.manifest = manifestFor(target, serial, data)
		b.signature = signSSH(t, priv, viewerNamespace, []byte(b.manifest))
	}

	// nothing signed on the board yet: nothing to do, not a failure
	// bảng chưa có gì được ký: không có việc gì, không phải lỗi
	if st := u.check(); st.Result != "none" {
		t.Fatalf("no update on the board: %+v", st)
	}
	offer(10, target, pkg)
	session = true
	if st := u.check(); st.Result != "waiting" || len(installed) != 0 || b.downloads != 0 {
		t.Fatalf("installed during a session: %+v", st)
	}
	session = false
	if st := u.check(); st.Result != "installed" || st.Serial != 10 || len(installed) != 1 {
		t.Fatalf("not installed: %+v", st)
	}
	if _, err := os.Stat(installed[0]); !os.IsNotExist(err) {
		t.Error("the downloaded package was kept")
	}
	// the same manifest played again, or an older one: nothing installed
	// cùng bản kê phát lại, hay bản cũ hơn: không cài gì
	if st := u.check(); st.Result != "current" || len(installed) != 1 {
		t.Fatalf("installed again: %+v", st)
	}
	offer(9, target, pkg)
	if st := u.check(); st.Result != "current" || len(installed) != 1 {
		t.Fatalf("went back to an older Viewer: %+v", st)
	}
	// another system's package, a package that is not the one signed, a signature by another key
	// gói của hệ khác, gói không đúng gói đã ký, chữ ký bằng khoá khác
	offer(11, "windows-amd64", pkg)
	if st := u.check(); st.Result != "refused" {
		t.Fatalf("another system's update: %+v", st)
	}
	offer(11, target, []byte("something else"))
	if st := u.check(); st.Result != "error" || len(installed) != 1 {
		t.Fatalf("a package that does not match: %+v", st)
	}
	other, _ := newKey(t)
	b.manifest = manifestFor(target, 12, pkg)
	b.signature = signSSH(t, other, viewerNamespace, []byte(b.manifest))
	if st := u.check(); st.Result != "refused" || len(installed) != 1 {
		t.Fatalf("another key: %+v", st)
	}
	// a failed install is not tried again and again
	// một lần cài hỏng không bị thử đi thử lại
	offer(13, target, pkg)
	failNext = true
	if st := u.check(); st.Result != "failed" {
		t.Fatalf("a failure not reported: %+v", st)
	}
	n := b.downloads
	if st := u.check(); st.Result != "failed" || b.downloads != n {
		t.Fatalf("a failed update tried again: %+v", st)
	}
	u.report(viewerState{Result: "current", Serial: 10})
	if len(b.told) != 1 || b.told[0].Serial != 10 {
		t.Fatalf("the board was not told: %+v", b.told)
	}
}

// A computer just installed has the Viewer its installer brought: the first round takes the board's same version as installed
// instead of installing it again, and a different version is installed as before.
// Máy vừa cài có sẵn Viewer bộ cài mang theo: vòng đầu coi cùng phiên bản trên bảng là đã cài thay vì cài lại, còn phiên bản khác thì
// vẫn cài như trước.
func TestViewerFirstRoundSameVersion(t *testing.T) {
	priv, pub := newKey(t)
	target := "windows-amd64"
	pkg := []byte("the viewer package")
	b := &fakeBoard{pkg: pkg}
	srv := b.server(t, target)
	defer srv.Close()
	adminOnly = func(string, os.FileInfo) error { return nil }
	defer func() { adminOnly = checkAdminOnly }()
	installs := 0
	have := "1.5.5"
	newUpdater := func(dir string) *viewerUpdater {
		return &viewerUpdater{dir: dir, board: srv.URL, target: target, keys: []ssh.PublicKey{pub}, client: srv.Client(),
			installed: func() bool { return true }, version: func() string { return have },
			sessionActive: func() bool { return false }, install: func(string) error { installs++; return nil }}
	}
	b.manifest = manifestFor(target, 20, pkg)
	b.signature = signSSH(t, priv, viewerNamespace, []byte(b.manifest))

	// the same version, with a failure left from before: taken as installed, nothing downloaded, the failure forgotten
	// cùng phiên bản, còn dấu hỏng từ trước: coi là đã cài, không tải gì, dấu hỏng bị bỏ
	dir := t.TempDir()
	if err := os.WriteFile(filepath.Join(dir, "viewer-failed"), []byte("20\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	u := newUpdater(dir)
	if st := u.check(); st.Result != "current" || st.Serial != 20 || st.Version != "1.5.5-1" || installs != 0 || b.downloads != 0 {
		t.Fatalf("the same Viewer installed again: %+v", st)
	}
	if readSerial(filepath.Join(dir, "viewer-serial")) != 20 {
		t.Error("the serial was not kept")
	}
	if _, err := os.Stat(filepath.Join(dir, "viewer-failed")); !os.IsNotExist(err) {
		t.Error("the old failure was kept")
	}
	// a computer that has a serial goes by serials only: a newer one is installed even with the same version number
	// máy đã có số thứ tự chỉ xét số thứ tự: số mới hơn vẫn được cài dù cùng số phiên bản
	b.manifest = manifestFor(target, 21, pkg)
	b.signature = signSSH(t, priv, viewerNamespace, []byte(b.manifest))
	if st := u.check(); st.Result != "installed" || installs != 1 {
		t.Fatalf("a newer serial not installed: %+v", st)
	}

	// another version, or one that cannot be read: installed as before
	// phiên bản khác, hay không đọc được: cài như trước
	for _, v := range []string{"1.5.3", ""} {
		have = v
		before := installs
		if st := newUpdater(t.TempDir()).check(); st.Result != "installed" || installs != before+1 {
			t.Fatalf("version %q: %+v", v, st)
		}
	}
}

func TestVersionNumber(t *testing.T) {
	for in, want := range map[string]string{"1.5.5-1": "1.5.5", "1.5.5.0": "1.5.5", "v1.5.3": "1.5.3", " 1.5.5\n": "1.5.5", "": "", "abc": ""} {
		if got := versionNumber(in); got != want {
			t.Errorf("versionNumber(%q) = %q, want %q", in, got, want)
		}
	}
}
