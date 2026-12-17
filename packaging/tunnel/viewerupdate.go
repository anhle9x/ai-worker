package main

import (
	"bytes"
	"crypto/rand"
	"crypto/sha256"
	"crypto/sha512"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"math/big"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"

	"golang.org/x/crypto/ssh"
)

// AI Worker Viewer updates on a staff computer. The Viewer runs as a system service, so only a program with the computer's admin rights
// can put a newer one in place; the Tunnel service already has them and is always on there, so it asks the board every few hours and
// installs the Viewer the board offers, but only one signed with a key compiled into this program (viewerSigners), for this computer's
// system, with a serial number higher than the last one it installed, and never while someone is controlling the computer.
// The board is reached through Tunnel, so it knows the computer by its Tunnel address and needs no other key (server/webhook.py).
// Cập nhật AI Worker Viewer trên máy nhân viên. Viewer chạy như dịch vụ hệ thống, nên chỉ chương trình có quyền quản trị máy mới đặt được
// bản mới hơn; dịch vụ Tunnel vốn có quyền đó và luôn bật ở đây, nên nó hỏi bảng mỗi vài giờ và cài bản Viewer bảng đưa, nhưng chỉ bản
// được ký bằng khoá biên dịch sẵn trong chương trình này (viewerSigners), đúng hệ của máy, có số thứ tự cao hơn lần cài trước, và không
// bao giờ trong lúc có người đang điều khiển máy. Bảng được hỏi qua Tunnel, nên nó nhận ra máy qua địa chỉ Tunnel, không cần khoá nào khác.

// viewerSigners is set when the program is built (-X main.viewerSigners=...): the public keys, "ssh-ed25519 AAAA…" separated by ";",
// whose signature a Viewer update must carry. Empty: this build never updates the Viewer. A separate key from the app updates' one.
// viewerSigners được đặt lúc dựng chương trình (-X main.viewerSigners=...): các khoá công khai, "ssh-ed25519 AAAA…" cách nhau bằng ";",
// mà bản cập nhật Viewer phải mang chữ ký. Rỗng: bản dựng này không bao giờ cập nhật Viewer. Khoá riêng, khác khoá của bản cập nhật app.
var viewerSigners = ""

// the namespace of the signature: a signature made for anything else (app updates: ai-worker-app) is refused here
// không gian tên của chữ ký: chữ ký làm cho việc khác (bản cập nhật app: ai-worker-app) bị từ chối ở đây
const viewerNamespace = "ai-worker-viewer-update"

// the largest Viewer package taken, and the most the board's answers may hold
// gói Viewer lớn nhất được nhận, và cỡ tối đa câu trả lời của bảng
const (
	viewerMaxSize   = 300 << 20
	viewerMaxAnswer = 64 << 10
)

// adminOnly is checkAdminOnly, replaced in tests, which do not run as root
// adminOnly là checkAdminOnly, được thay trong bài kiểm, vốn không chạy bằng root
var adminOnly = checkAdminOnly

type viewerManifest struct {
	Target  string
	Version string
	Serial  int64
	Size    int64
	SHA256  string
}

var (
	reTarget  = regexp.MustCompile(`^(windows|mac|linux)-(amd64|arm64|x64)$`)
	reVersion = regexp.MustCompile(`^[0-9]{1,4}(\.[0-9]{1,4}){1,3}(-[0-9]{1,4})?$`)
	reSerial  = regexp.MustCompile(`^[1-9][0-9]{0,15}$`)
	reSize    = regexp.MustCompile(`^[1-9][0-9]{0,11}$`)
	reSHA256  = regexp.MustCompile(`^[0-9a-f]{64}$`)
	reBoard   = regexp.MustCompile(`^https?://[A-Za-z0-9.-]{1,253}(:[0-9]{1,5})?$`)
)

// parseViewerManifest reads the signed manifest of a Viewer update (parseManifest).
// parseViewerManifest đọc bản kê có chữ ký của bản cập nhật Viewer (parseManifest).
func parseViewerManifest(text string) (viewerManifest, error) {
	return parseManifest(text, "ai-worker-viewer", viewerMaxSize)
}

// parseManifest reads a signed manifest: exactly the lines app, target, version, serial, size and sha256, each once, nothing else; app
// must be the one named, and the package no larger than max.
// parseManifest đọc một bản kê có chữ ký: đúng các dòng app, target, version, serial, size và sha256, mỗi dòng một lần, không gì khác;
// app phải đúng tên được nêu, và gói không lớn hơn max.
func parseManifest(text, app string, max int64) (viewerManifest, error) {
	var m viewerManifest
	if len(text) > 4096 {
		return m, errors.New("the manifest is too long")
	}
	seen := map[string]string{}
	for _, line := range strings.Split(strings.TrimRight(text, "\n"), "\n") {
		k, v, ok := strings.Cut(line, "=")
		if !ok || seen[k] != "" {
			return m, fmt.Errorf("the manifest has a bad line: %.40q", line)
		}
		seen[k] = v
	}
	if len(seen) != 6 || seen["app"] != app || !reTarget.MatchString(seen["target"]) || !reVersion.MatchString(seen["version"]) ||
		!reSerial.MatchString(seen["serial"]) || !reSize.MatchString(seen["size"]) || !reSHA256.MatchString(seen["sha256"]) {
		return m, errors.New("the manifest is not an update for " + app)
	}
	m.Target, m.Version, m.SHA256 = seen["target"], seen["version"], seen["sha256"]
	m.Serial, _ = strconv.ParseInt(seen["serial"], 10, 64)
	m.Size, _ = strconv.ParseInt(seen["size"], 10, 64)
	if m.Size > max {
		return m, errors.New("the package is too large")
	}
	return m, nil
}

// parseSigners reads viewerSigners; a key that does not read is an error, so a build with a broken key never runs as if it had none.
// parseSigners đọc viewerSigners; khoá không đọc được là lỗi, để bản dựng có khoá hỏng không bao giờ chạy như thể không có khoá.
func parseSigners(list string) ([]ssh.PublicKey, error) {
	var keys []ssh.PublicKey
	for _, line := range strings.Split(list, ";") {
		line = strings.TrimSpace(line)
		if line == "" {
			continue
		}
		k, _, _, _, err := ssh.ParseAuthorizedKey([]byte(line))
		if err != nil {
			return nil, fmt.Errorf("a Viewer update key in this build does not read: %v", err)
		}
		keys = append(keys, k)
	}
	return keys, nil
}

// sshString reads one length-prefixed string of the SSH wire format.
// sshString đọc một chuỗi có tiền tố độ dài của định dạng SSH.
func sshString(b []byte) ([]byte, []byte, error) {
	if len(b) < 4 {
		return nil, nil, errors.New("short")
	}
	n := binary.BigEndian.Uint32(b)
	if uint64(n) > uint64(len(b)-4) {
		return nil, nil, errors.New("short")
	}
	return b[4 : 4+n], b[4+n:], nil
}

func putString(buf *bytes.Buffer, s []byte) {
	var n [4]byte
	binary.BigEndian.PutUint32(n[:], uint32(len(s)))
	buf.Write(n[:])
	buf.Write(s)
}

// verifySSHSig checks a signature made by `ssh-keygen -Y sign -n <namespace>` (the SSHSIG format) over message, by one of keys.
// verifySSHSig kiểm chữ ký do `ssh-keygen -Y sign -n <namespace>` làm (định dạng SSHSIG) trên message, bởi một trong các khoá keys.
func verifySSHSig(message []byte, armored string, keys []ssh.PublicKey, namespace string) error {
	const begin, end = "-----BEGIN SSH SIGNATURE-----", "-----END SSH SIGNATURE-----"
	i, j := strings.Index(armored, begin), strings.Index(armored, end)
	if i < 0 || j < i {
		return errors.New("no SSH signature")
	}
	raw, err := base64.StdEncoding.DecodeString(strings.Join(strings.Fields(armored[i+len(begin):j]), ""))
	if err != nil || len(raw) < 10 || string(raw[:6]) != "SSHSIG" || binary.BigEndian.Uint32(raw[6:10]) != 1 {
		return errors.New("the signature does not read")
	}
	rest := raw[10:]
	var pub, ns, reserved, hashAlg, sigBlob []byte
	for _, p := range []*[]byte{&pub, &ns, &reserved, &hashAlg, &sigBlob} {
		if *p, rest, err = sshString(rest); err != nil {
			return errors.New("the signature does not read")
		}
	}
	if len(rest) != 0 || string(ns) != namespace || string(hashAlg) != "sha512" {
		return errors.New("the signature is not for this kind of update")
	}
	var key ssh.PublicKey
	for _, k := range keys {
		if bytes.Equal(k.Marshal(), pub) {
			key = k
		}
	}
	if key == nil {
		return errors.New("the signature is not by a key this program trusts")
	}
	var sig ssh.Signature
	if err := ssh.Unmarshal(sigBlob, &sig); err != nil {
		return errors.New("the signature does not read")
	}
	h := sha512.Sum512(message)
	var signed bytes.Buffer
	signed.WriteString("SSHSIG")
	putString(&signed, ns)
	putString(&signed, reserved)
	putString(&signed, hashAlg)
	putString(&signed, h[:])
	if err := key.Verify(signed.Bytes(), &sig); err != nil {
		return errors.New("the signature does not match the manifest")
	}
	return nil
}

// viewerState is what the board is told after each round, shown on the Admin page: never more than the Viewer's version and how it went.
// viewerState là những gì bảng được báo sau mỗi vòng, hiện trên trang Quản trị: không bao giờ hơn số bản Viewer và kết quả.
type viewerState struct {
	Version string `json:"version,omitempty"`
	Serial  int64  `json:"serial,omitempty"`
	Result  string `json:"result"`
	Detail  string `json:"detail,omitempty"`
}

type viewerUpdater struct {
	dir    string
	board  string
	target string
	keys   []ssh.PublicKey
	client *http.Client
	// the steps that differ by system (viewerupdate_<os>.go), replaced in tests
	// các bước khác nhau theo hệ (viewerupdate_<os>.go), thay được trong bài kiểm
	installed func() bool
	// the installed Viewer's own version ("1.5.5"), "" when it cannot be read
	// phiên bản của chính Viewer đang cài ("1.5.5"), "" khi không đọc được
	version       func() string
	sessionActive func() bool
	install       func(path string) error
	// the open window (viewopen.go), kept open across the install; nil when there is none
	// cửa mở (viewopen.go), giữ mở qua lần cài; nil khi không có
	door *viewerOpen
}

// readBoard reads the board's address the installer wrote next to the settings, in a file only an admin may write.
// readBoard đọc địa chỉ bảng mà bộ cài ghi cạnh thiết lập, trong file chỉ quản trị ghi được.
func readBoard(dir string) string {
	p := filepath.Join(dir, "board")
	st, err := os.Lstat(p)
	if err != nil || !st.Mode().IsRegular() || st.Size() > 300 || adminOnly(p, st) != nil {
		return ""
	}
	b, _ := os.ReadFile(p)
	u := strings.TrimRight(strings.TrimSpace(string(b)), "/")
	if !reBoard.MatchString(u) {
		return ""
	}
	return u
}

var reVersionNumber = regexp.MustCompile(`^[0-9]{1,4}(\.[0-9]{1,4}){1,2}`)

// versionNumber is the dotted number a version starts with, three parts at most ("1.5.5" of "1.5.5-1", "v1.5.5" or Windows' "1.5.5.0"),
// "" when there is none
// versionNumber là dãy số có dấu chấm mà một phiên bản bắt đầu bằng, tối đa ba phần ("1.5.5" của "1.5.5-1", "v1.5.5" hay "1.5.5.0" của
// Windows), "" khi không có
func versionNumber(v string) string {
	return reVersionNumber.FindString(strings.TrimPrefix(strings.TrimSpace(v), "v"))
}

func readSerial(path string) int64 {
	b, _ := os.ReadFile(path)
	n, _ := strconv.ParseInt(strings.TrimSpace(string(b)), 10, 64)
	return n
}

// newViewerUpdater is nil when this computer takes no Viewer updates: a build without keys, not a staff computer, no board address,
// or a system with no Viewer package (Linux on ARM).
// newViewerUpdater là nil khi máy này không nhận bản cập nhật Viewer: bản dựng không có khoá, không phải máy nhân viên, không có địa chỉ
// bảng, hay hệ không có gói Viewer (Linux trên ARM).
func newViewerUpdater(confPath string) (*viewerUpdater, error) {
	keys, err := parseSigners(viewerSigners)
	if err != nil || len(keys) == 0 || !usersMaySwitch(confPath) {
		return nil, err
	}
	dir := filepath.Dir(confPath)
	board, target := readBoard(dir), viewerTarget()
	if board == "" || target == "" {
		return nil, nil
	}
	return &viewerUpdater{dir: dir, board: board, target: target, keys: keys,
		client:    &http.Client{Timeout: 10 * time.Minute},
		installed: viewerInstalled, version: viewerVersion, sessionActive: viewerSessionActive, install: installViewer}, nil
}

// errNoUpdate: the board has no Viewer update for this system (404), which is not a failure
// errNoUpdate: bảng không có bản cập nhật Viewer cho hệ này (404), không phải là lỗi
var errNoUpdate = errors.New("no update on the board")

func (u *viewerUpdater) get(path string, limit int64, w io.Writer) error {
	return boardGet(u.client, u.board, path, limit, w)
}

// boardGet fetches path from the board into w, at most limit bytes; a 404 is errNoUpdate.
// boardGet lấy path từ bảng vào w, nhiều nhất limit byte; 404 là errNoUpdate.
func boardGet(client *http.Client, board, path string, limit int64, w io.Writer) error {
	resp, err := client.Get(board + path)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode == 404 {
		return errNoUpdate
	}
	if resp.StatusCode != 200 {
		return fmt.Errorf("the board answered %d", resp.StatusCode)
	}
	n, err := io.Copy(w, io.LimitReader(resp.Body, limit+1))
	if err == nil && n > limit {
		err = errors.New("the board's answer is too long")
	}
	return err
}

// check runs one round and says how it went; the caller tells the board.
// check chạy một vòng và cho biết kết quả; phía gọi báo bảng.
func (u *viewerUpdater) check() viewerState {
	serialFile, failedFile := filepath.Join(u.dir, "viewer-serial"), filepath.Join(u.dir, "viewer-failed")
	st := viewerState{Serial: readSerial(serialFile)}
	if !u.installed() {
		st.Result = "no-viewer"
		return st
	}
	var answer bytes.Buffer
	if err := u.get("/app/staff/viewer/"+u.target, viewerMaxAnswer, &answer); err == errNoUpdate {
		st.Result = "none"
		return st
	} else if err != nil {
		st.Result, st.Detail = "error", err.Error()
		return st
	}
	var offer struct{ Manifest, Signature string }
	if err := json.Unmarshal(answer.Bytes(), &offer); err != nil || offer.Manifest == "" {
		st.Result = "none"
		return st
	}
	if err := verifySSHSig([]byte(offer.Manifest), offer.Signature, u.keys, viewerNamespace); err != nil {
		st.Result, st.Detail = "refused", err.Error()
		return st
	}
	m, err := parseViewerManifest(offer.Manifest)
	if err != nil || m.Target != u.target {
		st.Result, st.Detail = "refused", "the update is for another system"
		return st
	}
	// an older or the same serial is an old manifest played again: never installed (no going back to an older Viewer)
	// số thứ tự cũ hơn hay bằng là bản kê cũ bị phát lại: không bao giờ cài (không quay về Viewer cũ hơn)
	if m.Serial <= st.Serial {
		st.Result = "current"
		return st
	}
	// A computer just installed has no serial yet, though its installer brought the Viewer the board hands out: taking that one as
	// installed spares the computer reinstalling the same Viewer, a few minutes in which nobody can help on it. Only the version
	// number is compared ("1.5.5" of "1.5.5-1"), so a rebuild of the same version is taken at the next serial.
	// Máy vừa cài chưa có số thứ tự, dù bộ cài đã mang đúng Viewer bảng đang phát: coi bản đó là đã cài giúp máy khỏi cài lại cùng
	// một Viewer, vài phút không ai hỗ trợ được trên máy. Chỉ so số phiên bản ("1.5.5" của "1.5.5-1"), nên một bản dựng lại của
	// cùng phiên bản được nhận ở số thứ tự sau.
	if st.Serial == 0 && u.version != nil {
		if have := versionNumber(u.version()); have != "" && have == versionNumber(m.Version) {
			if err := os.WriteFile(serialFile, []byte(strconv.FormatInt(m.Serial, 10)+"\n"), 0o600); err != nil {
				st.Result, st.Detail = "error", err.Error()
				return st
			}
			_ = os.Remove(failedFile)
			return viewerState{Version: m.Version, Serial: m.Serial, Result: "current"}
		}
	}
	if readSerial(failedFile) == m.Serial {
		st.Result, st.Detail, st.Version = "failed", "this update failed here before", m.Version
		return st
	}
	if u.sessionActive() {
		st.Result, st.Version = "waiting", m.Version
		return st
	}
	path, err := u.download(m)
	if err != nil {
		st.Result, st.Detail = "error", err.Error()
		return st
	}
	defer os.Remove(path)
	log.Printf("Installing AI Worker Viewer %s (update %d)", m.Version, m.Serial)
	// the Viewer's installer replaces its folder, the window's file with it: the window is held and its file written again after
	// bộ cài Viewer thay thư mục của nó, cả file cửa: cửa được giữ và file được ghi lại sau đó
	u.door.Hold()
	err = u.install(path)
	u.door.Restore()
	if err != nil {
		_ = os.WriteFile(failedFile, []byte(strconv.FormatInt(m.Serial, 10)+"\n"), 0o600)
		log.Println("The Viewer update failed:", err)
		st.Result, st.Detail, st.Version = "failed", err.Error(), m.Version
		return st
	}
	if err := os.WriteFile(serialFile, []byte(strconv.FormatInt(m.Serial, 10)+"\n"), 0o600); err != nil {
		st.Result, st.Detail = "error", err.Error()
		return st
	}
	_ = os.Remove(failedFile)
	log.Printf("AI Worker Viewer %s installed", m.Version)
	return viewerState{Version: m.Version, Serial: m.Serial, Result: "installed"}
}

// download fetches the package into a folder only an admin can open, checks its size and SHA-256, and returns its path.
// download tải gói vào thư mục chỉ quản trị mở được, kiểm cỡ và SHA-256, rồi trả đường dẫn của nó.
func (u *viewerUpdater) download(m viewerManifest) (string, error) {
	ext := map[string]string{"windows": ".exe", "mac": ".pkg", "linux": ".deb"}[strings.SplitN(m.Target, "-", 2)[0]]
	return fetchPackage(u.client, u.board, u.dir, "AIWorkerViewer-update"+ext, "/app/staff/viewer/"+m.Target+"/package", m)
}

// updateFolder is the folder updates are fetched into, next to the settings: made if missing, only an admin may write it.
// updateFolder là thư mục tải bản cập nhật vào, cạnh thiết lập: tạo nếu chưa có, chỉ quản trị ghi được.
func updateFolder(dir string) (string, error) {
	dir = filepath.Join(dir, "update")
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return "", err
	}
	// on Windows the folder takes the access list of the settings (SYSTEM and Administrators only); nothing to do elsewhere
	// trên Windows thư mục nhận danh sách quyền của thiết lập (chỉ SYSTEM và Administrators); ở hệ khác không cần làm gì
	if err := restrictPrivate(dir); err != nil {
		return "", err
	}
	if st, err := os.Lstat(dir); err != nil || !st.IsDir() || adminOnly(dir, st) != nil {
		return "", errors.New("the update folder may be written by others")
	}
	return dir, nil
}

// fetchPackage fetches urlPath from the board as name in the update folder (updateFolder), checks its size and SHA-256 against m, and
// returns its path; nothing is left behind when it fails.
// fetchPackage tải urlPath từ bảng thành name trong thư mục cập nhật (updateFolder), kiểm cỡ và SHA-256 với m, rồi trả đường dẫn; hỏng
// thì không để lại gì.
func fetchPackage(client *http.Client, board, confDir, name, urlPath string, m viewerManifest) (string, error) {
	dir, err := updateFolder(confDir)
	if err != nil {
		return "", err
	}
	path := filepath.Join(dir, name)
	_ = os.Remove(path)
	f, err := os.OpenFile(path, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o700)
	if err != nil {
		return "", err
	}
	if err := restrictPrivate(path); err != nil {
		f.Close()
		_ = os.Remove(path)
		return "", err
	}
	h := sha256.New()
	err = boardGet(client, board, urlPath, m.Size, io.MultiWriter(f, h))
	if cerr := f.Close(); err == nil {
		err = cerr
	}
	if err == nil {
		if st, serr := os.Stat(path); serr != nil || st.Size() != m.Size || hex.EncodeToString(h.Sum(nil)) != m.SHA256 {
			err = errors.New("the package is not the one the manifest names")
		}
	}
	if err != nil {
		_ = os.Remove(path)
		return "", err
	}
	return path, nil
}

// report tells the board how the round went; a board that does not answer is told at the next round.
// report báo bảng kết quả của vòng; bảng không trả lời thì được báo ở vòng sau.
func (u *viewerUpdater) report(st viewerState) {
	b, _ := json.Marshal(st)
	resp, err := u.client.Post(u.board+"/app/staff/viewer/state", "application/json", bytes.NewReader(b))
	if err == nil {
		resp.Body.Close()
	}
}

func jitter(max time.Duration) time.Duration {
	n, err := rand.Int(rand.Reader, big.NewInt(int64(max)))
	if err != nil {
		return max / 2
	}
	return time.Duration(n.Int64())
}

// runViewerUpdates asks the board 10 to 40 minutes after the service starts, then every 5 to 7 hours, until stop is closed. A panic in a
// round is caught, so the tunnel never goes down with it.
// runViewerUpdates hỏi bảng 10 tới 40 phút sau khi dịch vụ chạy, rồi mỗi 5 tới 7 giờ, tới khi stop bị đóng. Lỗi nặng trong một vòng bị
// chặn lại, để đường hầm không bao giờ sập theo.
func runViewerUpdates(confPath string, door *viewerOpen, stop <-chan struct{}) {
	u, err := newViewerUpdater(confPath)
	if err != nil {
		log.Println("Viewer updates are off:", err)
	}
	if u == nil {
		return
	}
	u.door = door
	wait := 10*time.Minute + jitter(30*time.Minute)
	for {
		select {
		case <-stop:
			return
		case <-time.After(wait):
		}
		func() {
			defer func() {
				if r := recover(); r != nil {
					log.Println("Viewer update round stopped:", r)
				}
			}()
			if board := readBoard(u.dir); board != "" {
				u.board = board
			}
			// held with defer, so a panic in the round lets the other kind of round go on
			// giữ bằng defer, để lỗi nặng trong vòng không chặn loại vòng kia
			st := func() viewerState {
				updateRounds.Lock()
				defer updateRounds.Unlock()
				return u.check()
			}()
			u.report(st)
			// someone controlling the computer, or the board not reached: soon again, else in a few hours
			// có người đang điều khiển máy, hay chưa tới được bảng: thử lại sớm, không thì vài giờ nữa
			if st.Result == "waiting" || st.Result == "error" {
				wait = 20*time.Minute + jitter(20*time.Minute)
			} else {
				wait = 5*time.Hour + jitter(2*time.Hour)
			}
		}()
	}
}
