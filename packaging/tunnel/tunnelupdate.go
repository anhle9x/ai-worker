package main

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"sync"
	"time"

	"golang.org/x/crypto/ssh"
)

// Tunnel updates itself on a staff computer. Two programs share the work. The Tunnel service (this program, "serve") asks the board
// through Tunnel every few hours, takes only an update signed with a key compiled into it (the Viewer update key or the spare key), for
// this system and chip, newer than itself and with a serial number higher than the last one installed, fetches it into a folder only an
// admin may write, runs it once to read its version, and hands over to the updater. The updater ("self-update", a copy of the program
// installed next to it as its own service, never the program it replaces) checks it all again, writes each step in a journal, puts the
// new program in place with one rename, starts it and waits up to 10 minutes for it to reach the board through Tunnel; if it does not,
// the old program goes back. Killed or cut off by a power cut, the updater reads the journal when it starts again (at the latest when
// the computer starts) and goes on or puts the old program back. Nothing is done while the door is open (viewopen.go), while someone
// controls the computer, or while the Viewer is being updated.
// Tunnel tự cập nhật trên máy nhân viên. Hai chương trình chia việc. Dịch vụ Tunnel (chương trình này, "serve") hỏi bảng qua Tunnel mỗi
// vài giờ, chỉ nhận bản cập nhật được ký bằng khoá biên dịch sẵn (khoá cập nhật Viewer hoặc khoá dự phòng), đúng hệ và chip, mới hơn chính
// nó và có số thứ tự cao hơn lần cài trước, tải về thư mục chỉ quản trị ghi được, chạy thử một lần để đọc số bản, rồi giao cho bộ cập
// nhật. Bộ cập nhật ("self-update", bản sao chương trình cài cạnh nó thành dịch vụ riêng, không bao giờ là chương trình nó thay) kiểm lại
// tất cả, ghi từng bước vào sổ, đặt chương trình mới vào bằng một lần đổi tên, bật nó và chờ tới 10 phút để nó tới được bảng qua Tunnel;
// không tới được thì đặt lại chương trình cũ. Bị giết hay mất điện, bộ cập nhật đọc sổ khi chạy lại (muộn nhất là lúc máy khởi động) rồi
// làm tiếp hoặc đặt lại bản cũ. Không làm gì khi cửa đang mở (viewopen.go), khi có người điều khiển máy, hay khi Viewer đang được cập nhật.

// spareSigners is set when the program is built (-X main.spareSigners=...): the spare key's public half, kept away from the signing
// computer, for the day the Viewer update key is lost (docs/TUNNEL-UPDATES.md). Tunnel updates take either key; Viewer updates only
// viewerSigners.
// spareSigners được đặt lúc dựng chương trình (-X main.spareSigners=...): nửa công khai của khoá dự phòng, cất xa máy ký, cho ngày mất
// khoá cập nhật Viewer (docs/TUNNEL-UPDATES.vi.md). Bản cập nhật Tunnel nhận một trong hai khoá; bản cập nhật Viewer chỉ nhận viewerSigners.
var spareSigners = ""

// the namespace of a Tunnel update's signature: a Viewer or app update's signature is refused here
// không gian tên của chữ ký bản cập nhật Tunnel: chữ ký của bản cập nhật Viewer hay app bị từ chối ở đây
const tunnelNamespace = "ai-worker-tunnel-update"

const (
	// the largest Tunnel program taken
	// chương trình Tunnel lớn nhất được nhận
	tunnelMaxSize = 64 << 20
	// how long the updater waits for the new program to reach the board
	// bộ cập nhật chờ chương trình mới tới được bảng bao lâu
	tunnelConfirmWait = 10 * time.Minute
	// an update that went back is tried again after this, three times at most
	// bản cập nhật bị quay lui được thử lại sau khoảng này, nhiều nhất ba lần
	tunnelRetryAfter = 24 * time.Hour
	tunnelMaxTries   = 3
	// the go mark older than this is from a service that stopped before its updater ran: the files are dropped, not installed
	// dấu "go" cũ hơn mức này là của dịch vụ đã dừng trước khi bộ cập nhật chạy: các file bị bỏ, không cài
	tunnelGoFresh = 15 * time.Minute
)

// the files next to the settings, in the folder only an admin may write
// các file cạnh thiết lập, trong thư mục chỉ quản trị ghi được
const (
	tunnelSerialFile  = "tunnel-serial"
	tunnelFailedFile  = "tunnel-failed"
	tunnelJournalFile = "tunnel-update.journal"
	tunnelConfirmFile = "tunnel-confirmed"
	tunnelResultFile  = "tunnel-update.result"
	// in the update folder (updateFolder): the program, its manifest and signature, and the mark that hands them to the updater
	// trong thư mục cập nhật (updateFolder): chương trình, bản kê và chữ ký, và dấu giao chúng cho bộ cập nhật
	tunnelStagedName = "aiw-tunnel-new" + exeSuffix
	tunnelManifest   = "tunnel.manifest"
	tunnelSignature  = "tunnel.manifest.sig"
	tunnelGoMark     = "tunnel.go"
)

// updateRounds lets one update round run at a time: the Viewer's (viewerupdate.go) and Tunnel's take turns
// updateRounds cho mỗi lúc một vòng cập nhật: vòng của Viewer (viewerupdate.go) và của Tunnel lần lượt
var updateRounds sync.Mutex

// tunnelKeys are the keys a Tunnel update may be signed with: the Viewer update keys and the spare keys
// tunnelKeys là các khoá được ký bản cập nhật Tunnel: các khoá cập nhật Viewer và các khoá dự phòng
func tunnelKeys() ([]ssh.PublicKey, error) {
	return parseSigners(viewerSigners + ";" + spareSigners)
}

// tunnelTarget is the system and chip this program was built for: windows-amd64, windows-arm64, mac-arm64, mac-x64, linux-amd64,
// linux-arm64. A Mac takes the target of its own chip, though the program is built for both.
// tunnelTarget là hệ và chip mà chương trình này được dựng cho: windows-amd64, windows-arm64, mac-arm64, mac-x64, linux-amd64,
// linux-arm64. Máy Mac lấy target theo chip của nó, dù chương trình được dựng cho cả hai.
func tunnelTarget() string {
	osName := map[string]string{"windows": "windows", "darwin": "mac", "linux": "linux"}[runtime.GOOS]
	arch := runtime.GOARCH
	if osName == "" || (arch != "amd64" && arch != "arm64") {
		return ""
	}
	if osName == "mac" && arch == "amd64" {
		arch = "x64"
	}
	return osName + "-" + arch
}

// compareVersions compares two versions as reVersion reads them ("0.6.2", "0.6.2-1"): -1, 0 or 1. A version that does not read is the
// lowest, so "dev" is never newer than anything.
// compareVersions so hai phiên bản theo cách reVersion đọc ("0.6.2", "0.6.2-1"): -1, 0 hoặc 1. Phiên bản không đọc được là thấp nhất,
// nên "dev" không bao giờ mới hơn bản nào.
func compareVersions(a, b string) int {
	pa, pb := versionParts(a), versionParts(b)
	for i := 0; i < len(pa) || i < len(pb); i++ {
		x, y := -1, -1
		if i < len(pa) {
			x = pa[i]
		}
		if i < len(pb) {
			y = pb[i]
		}
		if x != y {
			if x < y {
				return -1
			}
			return 1
		}
	}
	return 0
}

// versionParts: the four numbers of a version, the dotted ones padded to three and the build after "-" last (0 when none); nil when
// the version does not read
// versionParts: bốn con số của một phiên bản, phần có dấu chấm đủ ba số và số dựng sau "-" ở cuối (0 khi không có); nil khi không đọc được
func versionParts(v string) []int {
	if !reVersion.MatchString(v) {
		return nil
	}
	main, build, _ := strings.Cut(v, "-")
	var out []int
	for _, p := range strings.Split(main, ".") {
		n, _ := strconv.Atoi(p)
		out = append(out, n)
	}
	for len(out) < 4 {
		out = append(out, 0)
	}
	if build != "" {
		n, _ := strconv.Atoi(build)
		out = append(out, n)
	} else {
		out = append(out, 0)
	}
	return out
}

// tunnelState is what the board is told after each round and step, shown in the Tunnel column of the Admin page: the version that
// runs, the update offered, the serial installed and how it went, nothing else.
// tunnelState là những gì bảng được báo sau mỗi vòng và bước, hiện ở cột Tunnel của trang Quản trị: số bản đang chạy, bản cập nhật
// được đưa, số thứ tự đã cài và kết quả, không gì khác.
type tunnelState struct {
	Version string `json:"version"`
	Offered string `json:"offered,omitempty"`
	Serial  int64  `json:"serial,omitempty"`
	Result  string `json:"result"`
	Detail  string `json:"detail,omitempty"`
}

// tunnelFailure is the tunnel-failed file: the update that went back, how many times, and when last
// tunnelFailure là file tunnel-failed: bản cập nhật đã bị quay lui, mấy lần, và lần cuối lúc nào
type tunnelFailure struct {
	Serial int64
	Tries  int
	At     int64
}

func readFailure(dir string) tunnelFailure {
	var f tunnelFailure
	b, _ := os.ReadFile(filepath.Join(dir, tunnelFailedFile))
	_, _ = fmt.Sscan(string(b), &f.Serial, &f.Tries, &f.At)
	return f
}

// noteFailure counts one more failed try of the update with this serial
// noteFailure đếm thêm một lần thử hỏng của bản cập nhật có số thứ tự này
func noteFailure(dir string, serial int64, now time.Time) {
	f := readFailure(dir)
	if f.Serial != serial {
		f = tunnelFailure{Serial: serial}
	}
	f.Tries++
	f.At = now.Unix()
	_ = writeFileSync(filepath.Join(dir, tunnelFailedFile), []byte(fmt.Sprintf("%d %d %d\n", f.Serial, f.Tries, f.At)))
}

// writeFileSync writes a file whole or not at all: a new file beside it, flushed to the disk, then renamed over it.
// writeFileSync ghi trọn một file hoặc không ghi gì: file mới bên cạnh, đẩy xuống đĩa, rồi đổi tên đè lên.
func writeFileSync(path string, data []byte) error {
	tmp := path + ".tmp"
	f, err := os.OpenFile(tmp, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0o600)
	if err != nil {
		return err
	}
	_, err = f.Write(data)
	if serr := f.Sync(); err == nil {
		err = serr
	}
	if cerr := f.Close(); err == nil {
		err = cerr
	}
	if err == nil {
		err = os.Rename(tmp, path)
	}
	if err != nil {
		_ = os.Remove(tmp)
	}
	return err
}

// copyFileSync copies a file to a new one flushed to the disk, which takes the access list of the folder it is made in
// copyFileSync chép một file sang file mới đã đẩy xuống đĩa, file mới nhận danh sách quyền của thư mục chứa nó
func copyFileSync(src, dst string, mode os.FileMode) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	_ = os.Remove(dst)
	out, err := os.OpenFile(dst, os.O_CREATE|os.O_EXCL|os.O_WRONLY, mode)
	if err != nil {
		return err
	}
	_, err = io.Copy(out, in)
	if serr := out.Sync(); err == nil {
		err = serr
	}
	if cerr := out.Close(); err == nil {
		err = cerr
	}
	if err != nil {
		_ = os.Remove(dst)
	}
	return err
}

// runVersionWait is how long runVersion waits: the first run of a new program on Windows can take over 20 seconds while it is scanned
// runVersionWait là thời gian runVersion chờ: lần chạy đầu một chương trình mới trên Windows có thể mất hơn 20 giây vì bị quét
var runVersionWait = 2 * time.Minute

// runVersion runs a program with "version" and returns what it printed; two minutes at most
// runVersion chạy một chương trình với "version" và trả những gì nó in; nhiều nhất hai phút
func runVersion(path string) (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), runVersionWait)
	defer cancel()
	out, err := exec.CommandContext(ctx, path, "version").Output()
	if ctx.Err() == context.DeadlineExceeded {
		return "", fmt.Errorf("the new program did not answer in %v", runVersionWait)
	}
	if err != nil {
		return "", fmt.Errorf("the new program does not run: %v", err)
	}
	return strings.TrimSpace(string(out)), nil
}

// checkStaged is the check both sides make, each with its own keys: the manifest and signature in the update folder are for this
// target, signed by keys, newer than have, with a serial above the one installed; the program is the one the manifest names and, run,
// says the version the manifest gives. Returns the manifest.
// checkStaged là phép kiểm cả hai phía đều làm, mỗi bên bằng khoá của mình: bản kê và chữ ký trong thư mục cập nhật đúng target này, ký
// bằng keys, mới hơn have, số thứ tự cao hơn số đã cài; chương trình đúng là cái bản kê nêu và, khi chạy, in đúng số bản trong bản kê.
// Trả về bản kê.
func checkStaged(dir, updates string, keys []ssh.PublicKey, target, have string, run func(string) (string, error)) (viewerManifest, error) {
	if st, err := os.Lstat(updates); err != nil || !st.IsDir() || adminOnly(updates, st) != nil {
		return viewerManifest{}, errors.New("the update folder may be written by others")
	}
	text, err := readSmall(filepath.Join(updates, tunnelManifest))
	if err != nil {
		return viewerManifest{}, err
	}
	sig, err := readSmall(filepath.Join(updates, tunnelSignature))
	if err != nil {
		return viewerManifest{}, err
	}
	return checkOffer(dir, text, sig, keys, target, have, func(m viewerManifest) error {
		path := filepath.Join(updates, tunnelStagedName)
		if err := matchesManifest(path, m); err != nil {
			return err
		}
		got, err := run(path)
		if err != nil {
			return err
		}
		if got != m.Version {
			return fmt.Errorf("the new program says it is %.20q, not %s", got, m.Version)
		}
		return nil
	})
}

// checkOffer checks a manifest and its signature, then more (the program itself) when given
// checkOffer kiểm một bản kê và chữ ký của nó, rồi thêm (chính chương trình) khi được đưa
func checkOffer(dir, text, sig string, keys []ssh.PublicKey, target, have string, more func(viewerManifest) error) (viewerManifest, error) {
	if err := verifySSHSig([]byte(text), sig, keys, tunnelNamespace); err != nil {
		return viewerManifest{}, err
	}
	m, err := parseManifest(text, "ai-worker-tunnel", tunnelMaxSize)
	if err != nil {
		return m, err
	}
	if m.Target != target {
		return m, errors.New("the update is for another system")
	}
	// never back to an older program, nor the same one again: the version against the one built in, the serial against the last
	// không bao giờ quay về chương trình cũ hơn, hay cài lại đúng nó: số bản so với số dựng sẵn, số thứ tự so với lần cài trước
	if compareVersions(m.Version, have) <= 0 || m.Serial <= readSerial(filepath.Join(dir, tunnelSerialFile)) {
		return m, errNotNewer
	}
	if more != nil {
		return m, more(m)
	}
	return m, nil
}

// errNotNewer: the update offered is not newer than what runs, which is not a failure
// errNotNewer: bản cập nhật được đưa không mới hơn bản đang chạy, không phải là lỗi
var errNotNewer = errors.New("not newer than this program")

// sha256Of reads r to its end: its SHA-256 in hex and its length
// sha256Of đọc r tới hết: SHA-256 dạng hex và độ dài
func sha256Of(r io.Reader) (string, int64, error) {
	h := sha256.New()
	n, err := io.Copy(h, r)
	return hex.EncodeToString(h.Sum(nil)), n, err
}

func readSmall(path string) (string, error) {
	st, err := os.Lstat(path)
	if err != nil || !st.Mode().IsRegular() || st.Size() > 8192 {
		return "", errors.New("the update files are missing")
	}
	b, err := os.ReadFile(path)
	return string(b), err
}

// matchesManifest: the file has the size and SHA-256 the manifest gives
// matchesManifest: file có đúng cỡ và SHA-256 mà bản kê ghi
func matchesManifest(path string, m viewerManifest) error {
	f, err := os.Open(path)
	if err != nil {
		return err
	}
	defer f.Close()
	if sum, n, err := sha256Of(f); err != nil || n != m.Size || sum != m.SHA256 {
		return errors.New("the program is not the one the manifest names")
	}
	return nil
}

// ---------------------------------------------------------------------------------------------------------------------------------
// The updater: the journal and its steps.
// Bộ cập nhật: sổ ghi và các bước.

// the steps the journal records, in order; each is written only once it is done
// các bước sổ ghi lại, theo thứ tự; mỗi bước chỉ được ghi khi đã xong
const (
	// the files were checked again / đã kiểm lại các file
	stepChecked = "checked"
	// the Tunnel service is stopped (Windows) / dịch vụ Tunnel đã dừng (Windows)
	stepStopped = "stopped"
	// the old program is copied whole to .old / chương trình cũ đã chép trọn sang .old
	stepBackedUp = "backed-up"
	// the new program is in place / chương trình mới đã vào chỗ
	stepSwapped = "swapped"
	// the service runs the new program, waiting for it to reach the board / dịch vụ chạy bản mới, chờ nó tới được bảng
	stepStarted = "started"
)

// journal is the updater's record on the disk, written whole after each step (writeFileSync)
// journal là bản ghi của bộ cập nhật trên đĩa, ghi trọn sau mỗi bước (writeFileSync)
type journal struct {
	Serial  int64  `json:"serial"`
	Version string `json:"version"`
	// the version that ran before, told to the board when it goes back
	// bản chạy trước đó, báo bảng khi quay lui
	From string `json:"from"`
	Step string `json:"step"`
	// how many times the updater took up this journal again after it stopped halfway
	// số lần bộ cập nhật nhận lại sổ này sau khi dừng giữa chừng
	Resumed int `json:"resumed"`
}

// swapper does the updater's work. Its fields that act on the system are set per system (tunnelupdate_<os>.go) and replaced in tests.
// swapper làm việc của bộ cập nhật. Các trường tác động lên hệ được đặt theo hệ (tunnelupdate_<os>.go) và thay được trong bài kiểm.
type swapper struct {
	// the folder of the settings and the files above; the program the service runs; the updater's own copy
	// thư mục thiết lập và các file ở trên; chương trình dịch vụ chạy; bản sao của chính bộ cập nhật
	dir, program, updater string
	keys                  []ssh.PublicKey
	target, have          string
	stopMain, startMain   func() error
	// replace renames src over dst in one step (MoveFileEx on Windows)
	// replace đổi tên src đè lên dst trong một bước (MoveFileEx trên Windows)
	replace    func(src, dst string) error
	runVersion func(string) (string, error)
	now        func() time.Time
	sleep      func(time.Duration)
	wait       time.Duration
	// closed when the updater is asked to stop (Windows shutting down): it stops between steps and the journal takes it up again
	// đóng khi bộ cập nhật được yêu cầu dừng (Windows đang tắt): nó dừng giữa hai bước và sổ ghi nhận lại sau
	quit <-chan struct{}
	// after is called once each step is written, for the tests to stop the updater there as a kill would
	// after được gọi khi mỗi bước đã ghi, để bài kiểm dừng bộ cập nhật ở đó như khi bị giết
	after func(step string)
}

// errQuit: asked to stop; the journal takes the work up again
// errQuit: được yêu cầu dừng; sổ ghi sẽ nhận lại việc
var errQuit = errors.New("asked to stop")

func (s *swapper) journalPath() string { return filepath.Join(s.dir, tunnelJournalFile) }

func (s *swapper) readJournal() *journal {
	b, err := os.ReadFile(s.journalPath())
	if err != nil {
		return nil
	}
	var j journal
	if json.Unmarshal(b, &j) != nil || j.Serial <= 0 || !reVersion.MatchString(j.Version) {
		// a journal that does not read: the old program is put back if there is one
		// sổ không đọc được: đặt lại chương trình cũ nếu có
		return &journal{Step: stepSwapped, Serial: -1}
	}
	return &j
}

func (s *swapper) write(j *journal, step string) error {
	j.Step = step
	b, _ := json.Marshal(j)
	if err := writeFileSync(s.journalPath(), b); err != nil {
		return err
	}
	if s.after != nil {
		s.after(step)
	}
	return nil
}

// result leaves what happened for the service to tell the board (tunnelAfterStart)
// result để lại điều đã xảy ra cho dịch vụ báo bảng (tunnelAfterStart)
func (s *swapper) result(st tunnelState) {
	b, _ := json.Marshal(st)
	_ = writeFileSync(filepath.Join(s.dir, tunnelResultFile), b)
}

func (s *swapper) updates() string { return filepath.Join(s.dir, "update") }

// dropStaged removes the files the service fetched, and the go mark
// dropStaged xoá các file dịch vụ đã tải, và dấu go
func (s *swapper) dropStaged() {
	for _, n := range []string{tunnelStagedName, tunnelManifest, tunnelSignature, tunnelGoMark} {
		_ = os.Remove(filepath.Join(s.updates(), n))
	}
}

// run is the updater: it takes up a journal left halfway, or the update the service handed over (the go mark), and does nothing else.
// run là bộ cập nhật: nhận lại sổ còn dở, hoặc bản cập nhật dịch vụ vừa giao (dấu go), ngoài ra không làm gì.
func (s *swapper) run() error {
	_ = os.Remove(s.updater + ".prev")
	j := s.readJournal()
	if j == nil {
		// leftovers of an update that finished or went back: none of them is in use now
		// đồ còn sót của lần cập nhật đã xong hay đã quay lui: không cái nào đang được dùng
		_ = os.Remove(s.program + ".old")
		_ = os.Remove(s.program + ".new")
		_ = os.Remove(filepath.Join(s.dir, tunnelConfirmFile))
		mark := filepath.Join(s.updates(), tunnelGoMark)
		st, err := os.Lstat(mark)
		if err != nil {
			return nil
		}
		if s.now().Sub(st.ModTime()) > tunnelGoFresh || s.now().Before(st.ModTime().Add(-time.Minute)) {
			s.dropStaged()
			return nil
		}
		_ = os.Remove(mark)
		m, err := checkStaged(s.dir, s.updates(), s.keys, s.target, s.have, s.runVersion)
		if err != nil {
			s.dropStaged()
			s.result(tunnelState{Version: s.have, Offered: m.Version, Result: "refused", Detail: err.Error()})
			return err
		}
		j = &journal{Serial: m.Serial, Version: m.Version, From: s.have}
		if err := s.write(j, stepChecked); err != nil {
			s.dropStaged()
			return err
		}
		log.Printf("Tunnel update: %s to %s (update %d)", s.have, m.Version, m.Serial)
		return s.steps(j)
	}
	if j.Serial < 0 {
		return s.rollBack(j, "the update journal does not read")
	}
	j.Resumed++
	log.Printf("Tunnel update: taking up update %d again at step %q", j.Serial, j.Step)
	if j.Resumed > tunnelMaxTries {
		if j.Step == stepChecked || j.Step == stepStopped {
			return s.abort(j, "the update stopped halfway too many times")
		}
		return s.rollBack(j, "the update stopped halfway too many times")
	}
	return s.steps(j)
}

// steps does what the journal has not done yet, from its step on
// steps làm những gì sổ chưa làm, từ bước của nó trở đi
func (s *swapper) steps(j *journal) error {
	for {
		select {
		case <-s.quit:
			return errQuit
		default:
		}
		switch j.Step {
		case stepChecked:
			// taken up again: the files are checked again, against this updater's keys and the serial on the disk
			// nhận lại: các file được kiểm lại, bằng khoá của bộ cập nhật này và số thứ tự trên đĩa
			if j.Resumed > 0 {
				if _, err := checkStaged(s.dir, s.updates(), s.keys, s.target, s.have, s.runVersion); err != nil {
					return s.abort(j, err.Error())
				}
			}
			if err := s.stopMain(); err != nil {
				return s.abort(j, "could not stop the Tunnel service: "+err.Error())
			}
			if err := s.write(j, stepStopped); err != nil {
				return s.abort(j, err.Error())
			}
		case stepStopped:
			// the old program, copied whole before anything is replaced; a copy cut halfway is never taken for it
			// chương trình cũ, chép trọn trước khi thay bất cứ gì; bản chép dở không bao giờ bị coi là nó
			_ = os.Remove(s.program + ".old")
			if err := copyFileSync(s.program, s.program+".old.tmp", 0o755); err != nil {
				return s.abort(j, "could not keep the old program: "+err.Error())
			}
			if err := os.Rename(s.program+".old.tmp", s.program+".old"); err != nil {
				return s.abort(j, "could not keep the old program: "+err.Error())
			}
			if err := s.write(j, stepBackedUp); err != nil {
				return s.abort(j, err.Error())
			}
		case stepBackedUp:
			// the new program next to the old one, in the program's folder (whose access list it takes), then one rename: there is
			// never a moment without a program
			// chương trình mới cạnh chương trình cũ, trong thư mục chương trình (nhận danh sách quyền của thư mục), rồi một lần đổi tên:
			// không bao giờ có lúc thiếu chương trình
			// taken up after a restart of the computer, the service may run again: it lets go of its program first (Windows)
			// nhận lại sau khi máy khởi động lại, dịch vụ có thể đang chạy lại: nó phải nhả chương trình trước (Windows)
			if err := s.stopMain(); err != nil {
				return s.rollBack(j, "could not stop the Tunnel service: "+err.Error())
			}
			m, err := checkStaged(s.dir, s.updates(), s.keys, s.target, s.have, s.runVersion)
			if err == nil && m.Serial != j.Serial {
				err = errors.New("the update files changed during the update")
			}
			if err == nil {
				err = copyFileSync(filepath.Join(s.updates(), tunnelStagedName), s.program+".new", 0o755)
			}
			if err == nil {
				err = matchesManifest(s.program+".new", m)
			}
			if err == nil {
				err = s.replace(s.program+".new", s.program)
			}
			if err != nil {
				_ = os.Remove(s.program + ".new")
				return s.rollBack(j, "could not put the new program in place: "+err.Error())
			}
			if err := s.write(j, stepSwapped); err != nil {
				return s.rollBack(j, err.Error())
			}
		case stepSwapped:
			// taken up again, the new program may already run and have confirmed; it is stopped first, so the confirm file only ever
			// comes from a start made after it is removed (a service already running is not started again on Windows)
			// nhận lại, chương trình mới có thể đã chạy và đã xác nhận; nó bị dừng trước, nên file xác nhận chỉ có thể đến từ một lần chạy
			// sau khi file bị xoá (trên Windows dịch vụ đang chạy thì không được bật lại)
			if j.Resumed > 0 {
				if err := s.stopMain(); err != nil {
					return s.rollBack(j, "could not stop the Tunnel service: "+err.Error())
				}
			}
			_ = os.Remove(filepath.Join(s.dir, tunnelConfirmFile))
			if err := s.startMain(); err != nil {
				return s.rollBack(j, "could not start the new program: "+err.Error())
			}
			if err := s.write(j, stepStarted); err != nil {
				return s.rollBack(j, err.Error())
			}
		case stepStarted:
			return s.awaitConfirm(j)
		default:
			return s.rollBack(j, "the update journal names an unknown step")
		}
	}
}

// awaitConfirm waits for the new program to write the confirm file (it reached the board through Tunnel). The wait is counted on the
// wall clock; a jump of more than a minute (the computer slept) is added to it, so a computer asleep never goes back for that alone.
// awaitConfirm chờ chương trình mới ghi file xác nhận (nó đã tới được bảng qua Tunnel). Thời gian chờ tính theo giờ đồng hồ; một bước
// nhảy quá một phút (máy vừa ngủ) được cộng thêm, nên máy ngủ không bao giờ bị quay lui chỉ vì thế.
func (s *swapper) awaitConfirm(j *journal) error {
	deadline := s.now().Add(s.wait)
	last := s.now()
	for {
		b, _ := os.ReadFile(filepath.Join(s.dir, tunnelConfirmFile))
		if strings.TrimSpace(string(b)) == strconv.FormatInt(j.Serial, 10) {
			return s.finish(j)
		}
		// the journal gone meanwhile: an install by hand took over, and what is in place now is its program, never to be undone here
		// sổ biến mất trong lúc chờ: một lần cài tay đã thay thế, và thứ đang ở chỗ là chương trình của nó, không bao giờ bị hoàn lại ở đây
		if _, err := os.Lstat(s.journalPath()); os.IsNotExist(err) {
			return errors.New("the update was replaced by an install")
		}
		now := s.now()
		if gap := now.Sub(last); gap > time.Minute {
			deadline = deadline.Add(gap)
		}
		last = now
		if now.After(deadline) {
			return s.rollBack(j, fmt.Sprintf("the new program did not reach the board in %v", s.wait))
		}
		select {
		case <-s.quit:
			return errQuit
		default:
		}
		s.sleep(5 * time.Second)
	}
}

// finish: the new program reached the board. The serial is written first and the journal removed last, so a stop in between only
// finishes again; then the leftovers go and the updater's own copy becomes the new program.
// finish: chương trình mới đã tới bảng. Số thứ tự được ghi trước và sổ bị xoá sau cùng, nên dừng ở giữa chỉ làm lại bước xong; rồi đồ
// thừa bị dọn và bản sao của chính bộ cập nhật trở thành chương trình mới.
func (s *swapper) finish(j *journal) error {
	if err := writeFileSync(filepath.Join(s.dir, tunnelSerialFile), []byte(strconv.FormatInt(j.Serial, 10)+"\n")); err != nil {
		return err
	}
	_ = os.Remove(filepath.Join(s.dir, tunnelFailedFile))
	s.result(tunnelState{Version: j.Version, Serial: j.Serial, Result: "installed"})
	if err := os.Remove(s.journalPath()); err != nil && !os.IsNotExist(err) {
		return err
	}
	_ = os.Remove(s.program + ".old")
	_ = os.Remove(filepath.Join(s.dir, tunnelConfirmFile))
	s.dropStaged()
	log.Printf("Tunnel update: %s runs and reached the board", j.Version)
	if s.updater != "" && s.updater != s.program {
		if err := s.refreshUpdater(); err != nil {
			log.Println("Tunnel update: the updater keeps its older copy:", err)
		}
	}
	return nil
}

// refreshUpdater makes the updater's copy the program that just proved itself, for the next update. A running program on Windows can
// be renamed, not replaced, so the copy in use moves to .prev first (removed at the next run).
// refreshUpdater biến bản sao của bộ cập nhật thành chương trình vừa chạy tốt, cho lần cập nhật sau. Trên Windows chương trình đang chạy
// đổi tên được, không thay được, nên bản đang dùng chuyển sang .prev trước (xoá ở lần chạy sau).
func (s *swapper) refreshUpdater() error {
	if err := copyFileSync(s.program, s.updater+".next", 0o755); err != nil {
		return err
	}
	if runtime.GOOS == "windows" {
		_ = os.Remove(s.updater + ".prev")
		if err := os.Rename(s.updater, s.updater+".prev"); err != nil {
			_ = os.Remove(s.updater + ".next")
			return err
		}
	}
	if err := s.replace(s.updater+".next", s.updater); err != nil {
		if runtime.GOOS == "windows" {
			_ = os.Rename(s.updater+".prev", s.updater)
		}
		_ = os.Remove(s.updater + ".next")
		return err
	}
	return nil
}

// rollBack puts the old program back and starts it. The service is stopped first where it holds its program (Windows); the old copy
// is renamed over the program, so a stop halfway leaves either one whole, and the journal goes only once the old one runs.
// rollBack đặt lại chương trình cũ và bật nó. Dịch vụ được dừng trước ở nơi nó giữ chương trình (Windows); bản cũ được đổi tên đè lên
// chương trình, nên dừng giữa chừng vẫn còn trọn một trong hai, và sổ chỉ bị xoá khi bản cũ đã chạy.
func (s *swapper) rollBack(j *journal, why string) error {
	log.Println("Tunnel update: going back to the old program:", why)
	_ = s.stopMain()
	if _, err := os.Stat(s.program + ".old"); err == nil {
		var err error
		for i := 0; i < 10; i++ {
			if err = s.replace(s.program+".old", s.program); err == nil {
				break
			}
			s.sleep(time.Second)
		}
		if err != nil {
			// the journal stays, so the next start of the updater tries again
			// sổ ghi giữ nguyên, để lần chạy sau của bộ cập nhật thử lại
			_ = s.startMain()
			return fmt.Errorf("could not put the old program back: %v", err)
		}
	}
	if err := s.startMain(); err != nil {
		log.Println("Tunnel update: starting the old program:", err)
	}
	return s.closeFailed(j, "rolled-back", why)
}

// abort: nothing was replaced yet; the service is started again as it was
// abort: chưa thay gì; dịch vụ được bật lại như cũ
func (s *swapper) abort(j *journal, why string) error {
	log.Println("Tunnel update: stopped before replacing anything:", why)
	_ = os.Remove(s.program + ".old")
	_ = os.Remove(s.program + ".old.tmp")
	if err := s.startMain(); err != nil {
		log.Println("Tunnel update: starting the service:", err)
	}
	return s.closeFailed(j, "failed", why)
}

func (s *swapper) closeFailed(j *journal, result, why string) error {
	if j.Serial > 0 {
		noteFailure(s.dir, j.Serial, s.now())
	}
	from := j.From
	if from == "" {
		from = s.have
	}
	s.result(tunnelState{Version: from, Offered: j.Version, Result: result, Detail: why})
	_ = os.Remove(s.journalPath())
	_ = os.Remove(filepath.Join(s.dir, tunnelConfirmFile))
	s.dropStaged()
	return errors.New(why)
}

// ---------------------------------------------------------------------------------------------------------------------------------
// The service's side: the round that fetches an update, and what it does after it starts.
// Phía dịch vụ: vòng tải bản cập nhật, và việc nó làm sau khi khởi động.

type tunnelUpdater struct {
	dir, board, target string
	keys               []ssh.PublicKey
	client             *http.Client
	// replaced in tests
	// thay được trong bài kiểm
	sessionActive func() bool
	launch        func() error
	runVersion    func(string) (string, error)
	now           func() time.Time
	// the open window (viewopen.go); nil when there is none
	// cửa mở (viewopen.go); nil khi không có
	door *viewerOpen
}

// newTunnelUpdater is nil when this computer takes no Tunnel updates: a dev build, a build without keys, not a staff computer, no
// board address, or a system Tunnel has no update for.
// newTunnelUpdater là nil khi máy này không nhận bản cập nhật Tunnel: bản dev, bản dựng không có khoá, không phải máy nhân viên, không có
// địa chỉ bảng, hay hệ Tunnel không có bản cập nhật.
func newTunnelUpdater(confPath string) (*tunnelUpdater, error) {
	if !reVersion.MatchString(version) {
		return nil, nil
	}
	keys, err := tunnelKeys()
	if err != nil || len(keys) == 0 || !usersMaySwitch(confPath) {
		return nil, err
	}
	dir := filepath.Dir(confPath)
	board, target := readBoard(dir), tunnelTarget()
	if board == "" || target == "" {
		return nil, nil
	}
	return &tunnelUpdater{dir: dir, board: board, target: target, keys: keys, client: &http.Client{Timeout: 10 * time.Minute},
		sessionActive: viewerSessionActive, launch: launchUpdater, runVersion: runVersion, now: time.Now}, nil
}

// check runs one round; the caller tells the board how it went.
// check chạy một vòng; phía gọi báo bảng kết quả.
func (u *tunnelUpdater) check() tunnelState {
	st := tunnelState{Version: version, Serial: readSerial(filepath.Join(u.dir, tunnelSerialFile))}
	if _, err := os.Lstat(filepath.Join(u.dir, tunnelJournalFile)); err == nil {
		st.Result = "installing"
		return st
	}
	var answer bytes.Buffer
	if err := boardGet(u.client, u.board, "/app/staff/tunnel/"+u.target, viewerMaxAnswer, &answer); err == errNoUpdate {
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
	m, err := checkOffer(u.dir, offer.Manifest, offer.Signature, u.keys, u.target, version, nil)
	if err == errNotNewer {
		st.Result = "current"
		return st
	} else if err != nil {
		st.Result, st.Detail = "refused", err.Error()
		return st
	}
	st.Offered = m.Version
	// an update that went back here waits a day before the next try, and is not tried more than three times
	// bản cập nhật đã bị quay lui ở đây chờ một ngày mới thử lại, và không thử quá ba lần
	if f := readFailure(u.dir); f.Serial == m.Serial {
		if f.Tries >= tunnelMaxTries {
			st.Result, st.Detail = "failed", fmt.Sprintf("went back %d times; not tried again", f.Tries)
			return st
		}
		if u.now().Sub(time.Unix(f.At, 0)) < tunnelRetryAfter {
			st.Result, st.Detail = "failed", "went back; tries again a day after"
			return st
		}
	}
	// restarting Tunnel closes the door: never while it is open, nor while someone controls the computer
	// khởi động lại Tunnel là đóng cửa: không bao giờ khi cửa đang mở, hay khi có người đang điều khiển máy
	if (u.door != nil && u.door.State().Until > 0) || u.sessionActive() {
		st.Result = "waiting"
		return st
	}
	updates, err := updateFolder(u.dir)
	if err == nil {
		for _, n := range []string{tunnelGoMark, tunnelManifest, tunnelSignature} {
			_ = os.Remove(filepath.Join(updates, n))
		}
		_, err = fetchPackage(u.client, u.board, u.dir, tunnelStagedName, "/app/staff/tunnel/"+u.target+"/package", m)
	}
	if err == nil {
		err = writeFileSync(filepath.Join(updates, tunnelManifest), []byte(offer.Manifest))
	}
	if err == nil {
		err = writeFileSync(filepath.Join(updates, tunnelSignature), []byte(offer.Signature))
	}
	if err == nil {
		// the same check the updater makes, the new program run once included, before anything is stopped
		// cùng phép kiểm mà bộ cập nhật làm, gồm cả chạy thử chương trình mới một lần, trước khi dừng bất cứ gì
		_, err = checkStaged(u.dir, updates, u.keys, u.target, version, u.runVersion)
	}
	if err == nil {
		err = writeFileSync(filepath.Join(updates, tunnelGoMark), []byte(strconv.FormatInt(m.Serial, 10)+"\n"))
	}
	if err == nil {
		err = u.launch()
	}
	if err != nil {
		if updates != "" {
			for _, n := range []string{tunnelGoMark, tunnelStagedName, tunnelManifest, tunnelSignature} {
				_ = os.Remove(filepath.Join(updates, n))
			}
		}
		st.Result, st.Detail = "error", err.Error()
		return st
	}
	log.Printf("Tunnel update %s (update %d) handed to the updater", m.Version, m.Serial)
	st.Result = "installing"
	return st
}

// report tells the board; true when it answered 200, which only happens through Tunnel (server/webhook.py post_staff_tunnel_state)
// report báo bảng; true khi bảng trả 200, điều chỉ xảy ra qua Tunnel (server/webhook.py post_staff_tunnel_state)
func reportTunnel(client *http.Client, board string, st tunnelState) bool {
	return reportTunnelWhy(client, board, st) == nil
}

// reportTunnelWhy is reportTunnel with the reason it did not reach the board, for the log
// reportTunnelWhy là reportTunnel kèm lý do không tới được bảng, để ghi nhật ký
func reportTunnelWhy(client *http.Client, board string, st tunnelState) error {
	if len(st.Detail) > 160 {
		st.Detail = st.Detail[:160]
	}
	b, _ := json.Marshal(st)
	req, err := http.NewRequest(http.MethodPost, board+"/app/staff/tunnel/state", bytes.NewReader(b))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	// a new connection each time: the first try after a start may leave by the computer's own network before the tunnel is up, and a
	// connection kept from it would carry every later try that way too, refused by the board as outside (KC 2026-12-17)
	// mỗi lần một kết nối mới: lần thử đầu sau khi khởi động có thể đi bằng mạng của chính máy trước khi đường hầm lên, và một kết nối
	// giữ lại từ nó sẽ chở mọi lần thử sau đi đường đó, bị bảng từ chối như máy ngoài (KC 17/12/2026)
	req.Close = true
	resp, err := client.Do(req)
	if err != nil {
		return err
	}
	resp.Body.Close()
	if resp.StatusCode != 200 {
		return fmt.Errorf("the board answered %d", resp.StatusCode)
	}
	return nil
}

// tunnelAfterStart runs once when the service starts. If this program is the one an update just put in place, it tells the board
// until the board answers, then writes the confirm file the updater waits for. Then the outcome the updater left is told.
// tunnelAfterStart chạy một lần khi dịch vụ khởi động. Nếu chương trình này là bản vừa được cập nhật đặt vào, nó báo bảng tới khi bảng
// trả lời, rồi ghi file xác nhận mà bộ cập nhật đang chờ. Sau đó báo kết quả bộ cập nhật để lại.
func tunnelAfterStart(dir, board string, client *http.Client, stop <-chan struct{}, every time.Duration) {
	if b, err := os.ReadFile(filepath.Join(dir, tunnelJournalFile)); err == nil {
		var j journal
		jerr := json.Unmarshal(b, &j)
		if jerr != nil || j.Version != version || (j.Step != stepSwapped && j.Step != stepStarted) {
			log.Printf("Tunnel %s: an update journal is there but not for this start (version %q, step %q, %v)", version, j.Version, j.Step, jerr)
		}
		if jerr == nil && j.Version == version && (j.Step == stepSwapped || j.Step == stepStarted) {
			log.Printf("Tunnel %s started by update %d (step %s): telling the board", version, j.Serial, j.Step)
			for i := 0; ; i++ {
				err := reportTunnelWhy(client, board, tunnelState{Version: version, Serial: j.Serial, Result: "confirming"})
				if err == nil {
					if werr := writeFileSync(filepath.Join(dir, tunnelConfirmFile), []byte(strconv.FormatInt(j.Serial, 10)+"\n")); werr != nil {
						log.Printf("Tunnel %s reached the board but could not write the confirm file: %v", version, werr)
					}
					log.Printf("Tunnel %s reached the board: update confirmed", version)
					break
				}
				// the first tries fail while the tunnel comes up; after that, one line a few minutes is enough to see why
				// các lần đầu trượt trong lúc đường hầm đang lên; sau đó, vài phút một dòng là đủ để thấy vì sao
				if i == 0 || i%10 == 3 {
					log.Printf("Tunnel %s has not reached the board yet (try %d): %v", version, i+1, err)
				}
				if i*int(every/time.Second) > int(tunnelConfirmWait/time.Second)*2 {
					return
				}
				select {
				case <-stop:
					return
				case <-time.After(every):
				}
			}
		}
	}
	// the updater writes the outcome once it is done: up to a minute after confirming
	// bộ cập nhật ghi kết quả khi xong: tới một phút sau khi xác nhận
	path := filepath.Join(dir, tunnelResultFile)
	for i := 0; i < 60; i++ {
		b, err := os.ReadFile(path)
		if err == nil {
			var st tunnelState
			if json.Unmarshal(b, &st) == nil && st.Result != "" && reportTunnel(client, board, st) {
				_ = os.Remove(path)
				return
			}
		} else if _, jerr := os.Lstat(filepath.Join(dir, tunnelJournalFile)); jerr != nil {
			return
		}
		select {
		case <-stop:
			return
		case <-time.After(every):
		}
	}
}

// runTunnelUpdates asks the board 10 to 40 minutes after the service starts, then every 5 to 7 hours, until stop is closed; a round
// waits while a Viewer update round runs. A panic in a round is caught, so the tunnel never goes down with it.
// runTunnelUpdates hỏi bảng 10 tới 40 phút sau khi dịch vụ chạy, rồi mỗi 5 tới 7 giờ, tới khi stop bị đóng; một vòng chờ khi vòng cập
// nhật Viewer đang chạy. Lỗi nặng trong một vòng bị chặn lại, để đường hầm không bao giờ sập theo.
func runTunnelUpdates(confPath string, door *viewerOpen, stop <-chan struct{}) {
	u, err := newTunnelUpdater(confPath)
	if err != nil {
		log.Println("Tunnel updates are off:", err)
	}
	if u == nil {
		return
	}
	u.door = door
	go tunnelAfterStart(u.dir, u.board, &http.Client{Timeout: 30 * time.Second}, stop, 20*time.Second)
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
					log.Println("Tunnel update round stopped:", r)
				}
			}()
			if board := readBoard(u.dir); board != "" {
				u.board = board
			}
			// held with defer, so a panic in the round lets the other kind of round go on
			// giữ bằng defer, để lỗi nặng trong vòng không chặn loại vòng kia
			st := func() tunnelState {
				updateRounds.Lock()
				defer updateRounds.Unlock()
				return u.check()
			}()
			reportTunnel(u.client, u.board, st)
			if st.Result == "waiting" || st.Result == "error" || st.Result == "installing" {
				wait = 20*time.Minute + jitter(20*time.Minute)
			} else {
				wait = 5*time.Hour + jitter(2*time.Hour)
			}
		}()
	}
}

// selfUpdate is "aiw-tunnel self-update <config>" (selfUpdateMain, per system): the updater, started by its own service (tunnelupdate_<os>.go launchUpdater),
// and by the system at start-up so a journal left halfway is taken up again.
// selfUpdate là "aiw-tunnel self-update <config>" (selfUpdateMain, theo hệ): bộ cập nhật, do dịch vụ riêng của nó khởi động (tunnelupdate_<os>.go
// launchUpdater), và do hệ thống lúc khởi động máy để sổ còn dở được nhận lại.
func selfUpdate(confPath string, quit <-chan struct{}) error {
	if !isAdmin() {
		return errors.New("the updater runs as root (or SYSTEM on Windows)")
	}
	log.SetFlags(log.LstdFlags)
	dir := filepath.Dir(confPath)
	keys, err := tunnelKeys()
	if err != nil {
		return err
	}
	s := newSwapper(dir, keys, quit)
	if s == nil {
		return nil
	}
	err = s.run()
	if err == errQuit {
		return nil
	}
	return err
}

// newSwapper: the updater for this system, nil where Tunnel takes no updates (a dev build, or no program where the installer puts it)
// newSwapper: bộ cập nhật cho hệ này, nil ở nơi Tunnel không nhận bản cập nhật (bản dev, hay không có chương trình ở chỗ bộ cài đặt)
func newSwapper(dir string, keys []ssh.PublicKey, quit <-chan struct{}) *swapper {
	program, updater := programPaths()
	if !reVersion.MatchString(version) || program == "" || tunnelTarget() == "" {
		return nil
	}
	return &swapper{dir: dir, program: program, updater: updater, keys: keys, target: tunnelTarget(), have: version,
		stopMain: stopMainService, startMain: startMainService, replace: replaceFile, runVersion: runVersion,
		now: time.Now, sleep: time.Sleep, wait: tunnelConfirmWait, quit: quit}
}
