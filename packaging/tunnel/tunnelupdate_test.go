package main

import (
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"golang.org/x/crypto/ssh"
)

// The Tunnel update (tunnelupdate.go) with a fake program: a file whose text is "aiw-tunnel <version>", read back as its version.
// Cập nhật Tunnel (tunnelupdate.go) với chương trình giả: một file có nội dung "aiw-tunnel <số bản>", đọc lại thành số bản của nó.

func fakeProgram(v string) []byte { return []byte("aiw-tunnel " + v + "\n") }

func fakeVersion(path string) (string, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return "", err
	}
	v, ok := strings.CutPrefix(strings.TrimSpace(string(b)), "aiw-tunnel ")
	if !ok {
		return "", errors.New("the new program does not run")
	}
	return v, nil
}

func tunnelManifestFor(target, v string, serial int64, pkg []byte) string {
	sum := sha256.Sum256(pkg)
	return fmt.Sprintf("app=ai-worker-tunnel\ntarget=%s\nversion=%s\nserial=%d\nsize=%d\nsha256=%s\n", target, v, serial, len(pkg), hex.EncodeToString(sum[:]))
}

func readText(t *testing.T, path string) string {
	t.Helper()
	b, err := os.ReadFile(path)
	if err != nil {
		return ""
	}
	return string(b)
}

func exists(path string) bool {
	_, err := os.Lstat(path)
	return err == nil
}

// rig is one staff computer in a folder: the settings folder, the program folder, the service that runs the program, and a clock
// rig là một máy nhân viên trong một thư mục: thư mục thiết lập, thư mục chương trình, dịch vụ chạy chương trình, và một đồng hồ
type rig struct {
	t       *testing.T
	dir     string
	program string
	updater string
	priv    ed25519.PrivateKey
	keys    []ssh.PublicKey
	mu      sync.Mutex
	clock   time.Time
	// what the service runs now ("" when stopped), and how many times it was started
	// dịch vụ đang chạy gì ("" khi đã dừng), và đã được bật mấy lần
	running string
	starts  int
	// works says whether a program of that version reaches the board once started
	// works cho biết chương trình bản đó có tới được bảng khi được bật không
	works func(v string) bool
	// stopsHold: the service on Windows holds its program; replacing it while it runs fails
	// stopsHold: dịch vụ trên Windows giữ chương trình; thay nó khi đang chạy thì hỏng
	stopsHold bool
}

func newRig(t *testing.T) *rig {
	t.Helper()
	adminOnly = func(string, os.FileInfo) error { return nil }
	t.Cleanup(func() { adminOnly = checkAdminOnly })
	base := t.TempDir()
	r := &rig{t: t, dir: filepath.Join(base, "data"), program: filepath.Join(base, "bin", "aiw-tunnel"),
		clock: time.Date(2026, 12, 16, 9, 0, 0, 0, time.UTC), works: func(string) bool { return true }}
	r.updater = filepath.Join(base, "bin", "aiw-tunnel-update")
	for _, d := range []string{r.dir, filepath.Dir(r.program), filepath.Join(r.dir, "update")} {
		if err := os.MkdirAll(d, 0o700); err != nil {
			t.Fatal(err)
		}
	}
	if err := os.WriteFile(r.program, fakeProgram("0.6.2"), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(r.updater, fakeProgram("0.6.2"), 0o755); err != nil {
		t.Fatal(err)
	}
	var pub ssh.PublicKey
	r.priv, pub = newKey(t)
	r.keys = []ssh.PublicKey{pub}
	r.running = "0.6.2"
	return r
}

// stage puts what the service fetched into the update folder, as check does, with a fresh go mark
// stage đặt những gì dịch vụ đã tải vào thư mục cập nhật, như check làm, kèm dấu go mới
func (r *rig) stage(v string, serial int64, program []byte) {
	r.t.Helper()
	up := filepath.Join(r.dir, "update")
	text := tunnelManifestFor("linux-amd64", v, serial, program)
	for name, data := range map[string][]byte{tunnelStagedName: program, tunnelManifest: []byte(text),
		tunnelSignature: []byte(signSSH(r.t, r.priv, tunnelNamespace, []byte(text))), tunnelGoMark: []byte("x\n")} {
		if err := os.WriteFile(filepath.Join(up, name), data, 0o700); err != nil {
			r.t.Fatal(err)
		}
	}
	_ = os.Chtimes(filepath.Join(up, tunnelGoMark), r.clock, r.clock)
}

func (r *rig) now() time.Time {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.clock
}

func (r *rig) sleep(d time.Duration) {
	r.mu.Lock()
	r.clock = r.clock.Add(d)
	r.mu.Unlock()
}

// swapper is the updater on this computer; after, when given, runs after each step is written
// swapper là bộ cập nhật trên máy này; after, nếu có, chạy sau khi mỗi bước được ghi
func (r *rig) swapper(after func(string)) *swapper {
	return &swapper{dir: r.dir, program: r.program, updater: r.updater, keys: r.keys, target: "linux-amd64", have: "0.6.2",
		stopMain: func() error { r.running = ""; return nil },
		startMain: func() error {
			// where the service holds its program (Windows), one already running is not started again
			// nơi dịch vụ giữ chương trình của nó (Windows), dịch vụ đang chạy thì không được bật lại
			if r.stopsHold && r.running != "" {
				return nil
			}
			v, err := fakeVersion(r.program)
			if err != nil {
				return err
			}
			r.running, r.starts = v, r.starts+1
			// the new program reaches the board and writes the confirm file, as tunnelAfterStart does
			// chương trình mới tới được bảng và ghi file xác nhận, như tunnelAfterStart làm
			if r.works(v) {
				if b, err := os.ReadFile(filepath.Join(r.dir, tunnelJournalFile)); err == nil {
					var j journal
					if json.Unmarshal(b, &j) == nil && j.Version == v {
						_ = os.WriteFile(filepath.Join(r.dir, tunnelConfirmFile), []byte(strconv.FormatInt(j.Serial, 10)+"\n"), 0o600)
					}
				}
			}
			return nil
		},
		replace: func(src, dst string) error {
			if r.stopsHold && dst == r.program && r.running != "" {
				return errors.New("in use")
			}
			return os.Rename(src, dst)
		},
		runVersion: fakeVersion, now: r.now, sleep: r.sleep, wait: tunnelConfirmWait, after: after}
}

// clean says the computer is left as it should be after a round: no journal, no leftovers, the service running
// clean cho biết máy được để lại đúng như sau một vòng: không có sổ, không đồ thừa, dịch vụ đang chạy
func (r *rig) clean(wantRunning string) {
	r.t.Helper()
	for _, p := range []string{filepath.Join(r.dir, tunnelJournalFile), r.program + ".old", r.program + ".new", r.program + ".old.tmp",
		filepath.Join(r.dir, "update", tunnelStagedName), filepath.Join(r.dir, "update", tunnelGoMark), filepath.Join(r.dir, tunnelConfirmFile)} {
		if exists(p) {
			r.t.Errorf("left behind: %s", filepath.Base(p))
		}
	}
	if got, _ := fakeVersion(r.program); got != wantRunning {
		r.t.Errorf("program is %q, want %q", got, wantRunning)
	}
	if r.running != wantRunning {
		r.t.Errorf("the service runs %q, want %q", r.running, wantRunning)
	}
}

func (r *rig) result() tunnelState {
	var st tunnelState
	_ = json.Unmarshal([]byte(readText(r.t, filepath.Join(r.dir, tunnelResultFile))), &st)
	return st
}

// A program that does not answer in time is reported as that, not as one that does not run.
// Chương trình không trả lời kịp được báo đúng như thế, không phải là chương trình không chạy.
func TestRunVersionTooSlow(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("uses a shell script")
	}
	slow := filepath.Join(t.TempDir(), "slow")
	if err := os.WriteFile(slow, []byte("#!/bin/sh\nexec sleep 5\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	defer func(w time.Duration) { runVersionWait = w }(runVersionWait)
	runVersionWait = 200 * time.Millisecond
	if _, err := runVersion(slow); err == nil || !strings.Contains(err.Error(), "did not answer in") {
		t.Fatalf("got %v", err)
	}
}

func TestCompareVersions(t *testing.T) {
	for _, c := range []struct {
		a, b string
		want int
	}{
		{"0.6.3", "0.6.2", 1}, {"0.6.2", "0.6.2", 0}, {"0.6.2-1", "0.6.2", 1}, {"0.6.10", "0.6.9", 1}, {"1.0", "0.9.9", 1},
		{"0.6.2", "0.7", -1}, {"0.6.2", "dev", 1}, {"dev", "0.0.1", -1}, {"0.6.2.0", "0.6.2", 0},
	} {
		if got := compareVersions(c.a, c.b); got != c.want {
			t.Errorf("compareVersions(%q, %q) = %d, want %d", c.a, c.b, got, c.want)
		}
	}
}

func TestTunnelTarget(t *testing.T) {
	if got := tunnelTarget(); !reTarget.MatchString(got) {
		t.Fatalf("tunnelTarget() = %q", got)
	}
}

// Either key is taken (the Viewer update key or the spare one); anything else, another kind of update, another system, an older or
// the same version, an older or the same serial is not.
// Nhận một trong hai khoá (khoá cập nhật Viewer hay khoá dự phòng); khoá khác, loại cập nhật khác, hệ khác, bản cũ hơn hay bằng, số thứ
// tự cũ hơn hay bằng thì không.
func TestCheckOffer(t *testing.T) {
	dir := t.TempDir()
	viewerPriv, viewerPub := newKey(t)
	sparePriv, sparePub := newKey(t)
	otherPriv, _ := newKey(t)
	keys := []ssh.PublicKey{viewerPub, sparePub}
	good := tunnelManifestFor("windows-arm64", "0.7.0", 20261216, []byte("p"))
	for name, priv := range map[string]ed25519.PrivateKey{"Viewer key": viewerPriv, "spare key": sparePriv} {
		if _, err := checkOffer(dir, good, signSSH(t, priv, tunnelNamespace, []byte(good)), keys, "windows-arm64", "0.6.2", nil); err != nil {
			t.Errorf("%s refused: %v", name, err)
		}
	}
	if err := os.WriteFile(filepath.Join(dir, tunnelSerialFile), []byte("20261215\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	for name, c := range map[string]struct {
		text, sig, target, have string
		notNewer                bool
	}{
		"other key":        {good, signSSH(t, otherPriv, tunnelNamespace, []byte(good)), "windows-arm64", "0.6.2", false},
		"Viewer namespace": {good, signSSH(t, viewerPriv, viewerNamespace, []byte(good)), "windows-arm64", "0.6.2", false},
		"other system":     {good, signSSH(t, viewerPriv, tunnelNamespace, []byte(good)), "windows-amd64", "0.6.2", false},
		"same version":     {good, signSSH(t, viewerPriv, tunnelNamespace, []byte(good)), "windows-arm64", "0.7.0", true},
		"older version":    {good, signSSH(t, viewerPriv, tunnelNamespace, []byte(good)), "windows-arm64", "0.8.0", true},
	} {
		_, err := checkOffer(dir, c.text, c.sig, keys, c.target, c.have, nil)
		if err == nil || (err == errNotNewer) != c.notNewer {
			t.Errorf("%s: %v", name, err)
		}
	}
	viewer := strings.Replace(good, "app=ai-worker-tunnel", "app=ai-worker-viewer", 1)
	if _, err := checkOffer(dir, viewer, signSSH(t, viewerPriv, tunnelNamespace, []byte(viewer)), keys, "windows-arm64", "0.6.2", nil); err == nil {
		t.Error("a Viewer manifest was taken for Tunnel")
	}
	for _, serial := range []int64{20261215, 20261214} {
		old := tunnelManifestFor("windows-arm64", "0.7.0", serial, []byte("p"))
		if _, err := checkOffer(dir, old, signSSH(t, viewerPriv, tunnelNamespace, []byte(old)), keys, "windows-arm64", "0.6.2", nil); err != errNotNewer {
			t.Errorf("serial %d not above the one installed: %v", serial, err)
		}
	}
}

func TestSwapperInstalls(t *testing.T) {
	r := newRig(t)
	r.stage("0.7.0", 20261216, fakeProgram("0.7.0"))
	if err := r.swapper(nil).run(); err != nil {
		t.Fatal(err)
	}
	r.clean("0.7.0")
	if got := strings.TrimSpace(readText(t, filepath.Join(r.dir, tunnelSerialFile))); got != "20261216" {
		t.Errorf("serial written %q", got)
	}
	if st := r.result(); st.Result != "installed" || st.Version != "0.7.0" {
		t.Errorf("result %+v", st)
	}
	// the updater's copy is the program that just proved itself
	// bản sao của bộ cập nhật là chương trình vừa chạy tốt
	if got, _ := fakeVersion(r.updater); got != "0.7.0" {
		t.Errorf("updater copy is %q", got)
	}
}

// Windows: the program cannot be replaced while the service runs it; the updater stops it first
// Windows: không thay được chương trình khi dịch vụ đang chạy nó; bộ cập nhật dừng nó trước
func TestSwapperStopsTheServiceWhereItHoldsItsProgram(t *testing.T) {
	r := newRig(t)
	r.stopsHold = true
	r.stage("0.7.0", 20261216, fakeProgram("0.7.0"))
	if err := r.swapper(nil).run(); err != nil {
		t.Fatal(err)
	}
	r.clean("0.7.0")
}

func TestSwapperGoesBackWhenTheBoardIsNotReached(t *testing.T) {
	r := newRig(t)
	r.works = func(v string) bool { return v != "0.7.0" }
	r.stage("0.7.0", 20261216, fakeProgram("0.7.0"))
	start := r.now()
	if err := r.swapper(nil).run(); err == nil {
		t.Fatal("no error after going back")
	}
	r.clean("0.6.2")
	if waited := r.now().Sub(start); waited < tunnelConfirmWait || waited > tunnelConfirmWait+time.Minute {
		t.Errorf("waited %v", waited)
	}
	if f := readFailure(r.dir); f.Serial != 20261216 || f.Tries != 1 {
		t.Errorf("failure noted %+v", f)
	}
	if st := r.result(); st.Result != "rolled-back" || st.Version != "0.6.2" || st.Offered != "0.7.0" {
		t.Errorf("result %+v", st)
	}
	if exists(filepath.Join(r.dir, tunnelSerialFile)) {
		t.Error("serial written for an update that went back")
	}
	if got, _ := fakeVersion(r.updater); got != "0.6.2" {
		t.Errorf("updater copy changed to %q", got)
	}
}

// A computer that sleeps while it waits does not go back for that: the sleep is added to the wait.
// Máy ngủ trong lúc chờ không bị quay lui vì thế: thời gian ngủ được cộng vào thời gian chờ.
func TestSwapperSleepDoesNotCount(t *testing.T) {
	r := newRig(t)
	r.works = func(string) bool { return false }
	r.stage("0.7.0", 20261216, fakeProgram("0.7.0"))
	s := r.swapper(nil)
	slept := false
	s.sleep = func(d time.Duration) {
		r.sleep(d)
		if !slept && r.now().Sub(time.Date(2026, 12, 16, 9, 0, 0, 0, time.UTC)) > 5*time.Minute {
			// the lid is closed for two hours, then the new program reaches the board three minutes after the computer wakes
			// đóng nắp hai giờ, rồi chương trình mới tới được bảng ba phút sau khi máy thức
			slept = true
			r.sleep(2 * time.Hour)
		}
		if slept && r.now().Sub(time.Date(2026, 12, 16, 11, 8, 0, 0, time.UTC)) > 0 {
			_ = os.WriteFile(filepath.Join(r.dir, tunnelConfirmFile), []byte("20261216\n"), 0o600)
		}
	}
	if err := s.run(); err != nil {
		t.Fatal(err)
	}
	r.clean("0.7.0")
}

// Killed after each step (or the power cut), the updater taken up again goes on to the end, or puts the old program back.
// Bị giết sau mỗi bước (hay mất điện), bộ cập nhật được nhận lại làm tiếp tới cùng, hoặc đặt lại chương trình cũ.
func TestSwapperKilledAtEachStep(t *testing.T) {
	type killed struct{}
	for _, step := range []string{stepChecked, stepStopped, stepBackedUp, stepSwapped, stepStarted} {
		for _, works := range []bool{true, false} {
			t.Run(fmt.Sprintf("%s works=%v", step, works), func(t *testing.T) {
				r := newRig(t)
				r.stopsHold = true
				r.works = func(v string) bool { return works || v != "0.7.0" }
				r.stage("0.7.0", 20261216, fakeProgram("0.7.0"))
				func() {
					defer func() {
						if p := recover(); p != nil {
							if _, ok := p.(killed); !ok {
								panic(p)
							}
						}
					}()
					_ = r.swapper(func(s string) {
						if s == step {
							panic(killed{})
						}
					}).run()
					t.Fatal("not killed")
				}()
				// the computer starts again: the service with whatever program is in place, then the updater
				// máy khởi động lại: dịch vụ với chương trình đang ở chỗ, rồi bộ cập nhật
				r.running, _ = fakeVersion(r.program)
				_ = r.swapper(nil).run()
				if works {
					r.clean("0.7.0")
				} else {
					r.clean("0.6.2")
				}
			})
		}
	}
}

// Killed right after it started the new program, before it wrote so: the new program runs and confirmed. Taken up again, the updater
// stops it before it removes the confirm file, so the start it makes brings a fresh confirm and the update is kept.
// Bị giết ngay sau khi bật chương trình mới, trước khi kịp ghi lại: chương trình mới đang chạy và đã xác nhận. Nhận lại, bộ cập nhật dừng
// nó trước khi xoá file xác nhận, nên lần bật của nó mang tới xác nhận mới và bản cập nhật được giữ.
func TestSwapperKilledRightAfterTheStart(t *testing.T) {
	type killed struct{}
	r := newRig(t)
	r.stopsHold = true
	r.stage("0.7.0", 20261216, fakeProgram("0.7.0"))
	func() {
		defer func() {
			if p := recover(); p != nil {
				if _, ok := p.(killed); !ok {
					panic(p)
				}
			}
		}()
		s := r.swapper(nil)
		start := s.startMain
		s.startMain = func() error {
			_ = start()
			panic(killed{})
		}
		_ = s.run()
		t.Fatal("not killed")
	}()
	if r.running != "0.7.0" || !exists(filepath.Join(r.dir, tunnelConfirmFile)) {
		t.Fatalf("the new program should run and have confirmed: %q", r.running)
	}
	if err := r.swapper(nil).run(); err != nil {
		t.Fatal(err)
	}
	r.clean("0.7.0")
}

// A copy of the old program cut halfway is never taken for it: the updater copies it again.
// Bản chép dở của chương trình cũ không bao giờ bị coi là nó: bộ cập nhật chép lại.
func TestSwapperHalfCopiedBackup(t *testing.T) {
	r := newRig(t)
	r.stopsHold = true
	r.works = func(v string) bool { return v != "0.7.0" }
	r.stage("0.7.0", 20261216, fakeProgram("0.7.0"))
	j := &journal{Serial: 20261216, Version: "0.7.0", From: "0.6.2"}
	s := r.swapper(nil)
	if err := s.write(j, stepStopped); err != nil {
		t.Fatal(err)
	}
	_ = os.WriteFile(r.program+".old.tmp", []byte("aiw-tu"), 0o755)
	_ = s.run()
	r.clean("0.6.2")
}

// The files changed after the first check (someone with admin rights, or a bad disk): caught before the swap, nothing changes.
// Các file đổi sau lần kiểm đầu (ai đó có quyền quản trị, hay đĩa hỏng): bắt được trước khi thay, không gì thay đổi.
func TestSwapperFilesChangedHalfway(t *testing.T) {
	r := newRig(t)
	r.stage("0.7.0", 20261216, fakeProgram("0.7.0"))
	err := r.swapper(func(step string) {
		if step == stepBackedUp {
			_ = os.WriteFile(filepath.Join(r.dir, "update", tunnelStagedName), fakeProgram("0.7.1"), 0o700)
		}
	}).run()
	if err == nil {
		t.Fatal("a changed program was installed")
	}
	r.clean("0.6.2")
}

func TestSwapperRefuses(t *testing.T) {
	for name, c := range map[string]struct {
		v       string
		serial  int64
		program []byte
	}{
		"older version": {"0.6.1", 20261216, fakeProgram("0.6.1")},
		"same version":  {"0.6.2", 20261216, fakeProgram("0.6.2")},
		"older serial":  {"0.7.0", 20261201, fakeProgram("0.7.0")},
		"says another":  {"0.7.0", 20261216, fakeProgram("0.7.1")},
		"does not run":  {"0.7.0", 20261216, []byte("garbage")},
	} {
		t.Run(name, func(t *testing.T) {
			r := newRig(t)
			_ = os.WriteFile(filepath.Join(r.dir, tunnelSerialFile), []byte("20261210\n"), 0o600)
			r.stage(c.v, c.serial, c.program)
			if err := r.swapper(nil).run(); err == nil {
				t.Fatal("installed")
			}
			r.clean("0.6.2")
			if r.starts != 0 {
				t.Error("the service was restarted for nothing")
			}
		})
	}
}

// Files without a fresh go mark were left by a service that stopped before its updater ran: dropped, never installed at start-up.
// File không có dấu go mới là của dịch vụ đã dừng trước khi bộ cập nhật chạy: bị bỏ, không bao giờ cài lúc khởi động máy.
func TestSwapperStaleGoMark(t *testing.T) {
	r := newRig(t)
	r.stage("0.7.0", 20261216, fakeProgram("0.7.0"))
	r.sleep(time.Hour)
	if err := r.swapper(nil).run(); err != nil {
		t.Fatal(err)
	}
	r.clean("0.6.2")
	if exists(filepath.Join(r.dir, "update", tunnelManifest)) {
		t.Error("the stale manifest stayed")
	}
	// no mark at all: nothing to do
	// không có dấu nào: không có gì để làm
	if err := r.swapper(nil).run(); err != nil || r.starts != 0 {
		t.Fatalf("%v, %d starts", err, r.starts)
	}
}

func TestSwapperBadJournalGoesBack(t *testing.T) {
	r := newRig(t)
	_ = os.WriteFile(r.program+".old", fakeProgram("0.6.2"), 0o755)
	_ = os.WriteFile(r.program, fakeProgram("0.7.0"), 0o755)
	_ = os.WriteFile(filepath.Join(r.dir, tunnelJournalFile), []byte("{not json"), 0o600)
	_ = r.swapper(nil).run()
	r.clean("0.6.2")
}

// Stopped halfway again and again (a crash loop): after three times the old program goes back for good.
// Dừng giữa chừng hết lần này tới lần khác (vòng sập): sau ba lần chương trình cũ được đặt lại hẳn.
func TestSwapperTooManyResumes(t *testing.T) {
	r := newRig(t)
	_ = os.WriteFile(r.program+".old", fakeProgram("0.6.2"), 0o755)
	_ = os.WriteFile(r.program, fakeProgram("0.7.0"), 0o755)
	b, _ := json.Marshal(journal{Serial: 20261216, Version: "0.7.0", From: "0.6.2", Step: stepStarted, Resumed: tunnelMaxTries})
	_ = os.WriteFile(filepath.Join(r.dir, tunnelJournalFile), b, 0o600)
	_ = r.swapper(nil).run()
	r.clean("0.6.2")
	if st := r.result(); st.Result != "rolled-back" {
		t.Errorf("result %+v", st)
	}
}

// The service's round: what it fetches, what it refuses, and when it waits.
// Vòng của dịch vụ: thứ nó tải, thứ nó từ chối, và khi nào nó chờ.
func TestTunnelUpdaterCheck(t *testing.T) {
	adminOnly = func(string, os.FileInfo) error { return nil }
	defer func() { adminOnly = checkAdminOnly }()
	saved := version
	version = "0.6.2"
	defer func() { version = saved }()
	priv, pub := newKey(t)
	program := fakeProgram("0.7.0")
	text := tunnelManifestFor("linux-amd64", "0.7.0", 20261216, program)
	offer, _ := json.Marshal(map[string]string{"manifest": text, "signature": signSSH(t, priv, tunnelNamespace, []byte(text))})
	board := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/app/staff/tunnel/linux-amd64":
			w.Write(offer)
		case "/app/staff/tunnel/linux-amd64/package":
			w.Write(program)
		default:
			http.NotFound(w, r)
		}
	}))
	defer board.Close()
	now := time.Date(2026, 12, 16, 9, 0, 0, 0, time.UTC)
	newU := func() (*tunnelUpdater, *int, *bool) {
		launched, session := 0, false
		dir := t.TempDir()
		u := &tunnelUpdater{dir: dir, board: board.URL, target: "linux-amd64", keys: []ssh.PublicKey{pub}, client: board.Client(),
			sessionActive: func() bool { return session }, launch: func() error { launched++; return nil }, runVersion: fakeVersion,
			now: func() time.Time { return now }}
		return u, &launched, &session
	}

	u, launched, _ := newU()
	if st := u.check(); st.Result != "installing" || st.Offered != "0.7.0" || *launched != 1 {
		t.Fatalf("%+v, launched %d", st, *launched)
	}
	for _, n := range []string{tunnelStagedName, tunnelManifest, tunnelSignature, tunnelGoMark} {
		if !exists(filepath.Join(u.dir, "update", n)) {
			t.Errorf("%s not staged", n)
		}
	}

	u, launched, session := newU()
	*session = true
	if st := u.check(); st.Result != "waiting" || *launched != 0 {
		t.Errorf("during a session: %+v", st)
	}

	u, launched, _ = newU()
	_ = os.WriteFile(filepath.Join(u.dir, tunnelJournalFile), []byte("{}"), 0o600)
	if st := u.check(); st.Result != "installing" || *launched != 0 {
		t.Errorf("during an update: %+v", st)
	}

	u, launched, _ = newU()
	_ = os.WriteFile(filepath.Join(u.dir, tunnelSerialFile), []byte("20261216\n"), 0o600)
	if st := u.check(); st.Result != "current" || *launched != 0 {
		t.Errorf("same serial: %+v", st)
	}

	// went back an hour ago: a day later; three times: never again; more than a day ago: tried
	// quay lui một giờ trước: một ngày sau; ba lần: không bao giờ nữa; hơn một ngày trước: thử lại
	for _, c := range []struct {
		tries int
		ago   time.Duration
		want  string
	}{{1, time.Hour, "failed"}, {3, 48 * time.Hour, "failed"}, {2, 25 * time.Hour, "installing"}} {
		u, _, _ = newU()
		_ = os.WriteFile(filepath.Join(u.dir, tunnelFailedFile), []byte(fmt.Sprintf("20261216 %d %d\n", c.tries, now.Add(-c.ago).Unix())), 0o600)
		if st := u.check(); st.Result != c.want {
			t.Errorf("%d tries %v ago: %+v", c.tries, c.ago, st)
		}
	}

	// a program that does not say the version its manifest gives is never handed over
	// chương trình không in đúng số bản trong bản kê không bao giờ được giao đi
	u, launched, _ = newU()
	u.runVersion = func(string) (string, error) { return "0.6.9", nil }
	if st := u.check(); st.Result != "error" || *launched != 0 || exists(filepath.Join(u.dir, "update", tunnelGoMark)) {
		t.Errorf("wrong version inside: %+v", st)
	}
}

// The new program tells the board until it answers, then writes the confirm file; the outcome is told after.
// Chương trình mới báo bảng tới khi bảng trả lời, rồi ghi file xác nhận; kết quả được báo sau đó.
func TestTunnelAfterStart(t *testing.T) {
	saved := version
	version = "0.7.0"
	defer func() { version = saved }()
	var mu sync.Mutex
	var told []tunnelState
	fail := 2
	board := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var st tunnelState
		_ = json.NewDecoder(r.Body).Decode(&st)
		mu.Lock()
		defer mu.Unlock()
		if fail > 0 {
			fail--
			w.WriteHeader(403)
			return
		}
		told = append(told, st)
	}))
	defer board.Close()
	dir := t.TempDir()
	b, _ := json.Marshal(journal{Serial: 20261216, Version: "0.7.0", Step: stepStarted})
	_ = os.WriteFile(filepath.Join(dir, tunnelJournalFile), b, 0o600)
	done := make(chan struct{})
	go func() { tunnelAfterStart(dir, board.URL, board.Client(), nil, 10*time.Millisecond); close(done) }()
	deadline := time.Now().Add(5 * time.Second)
	for !exists(filepath.Join(dir, tunnelConfirmFile)) && time.Now().Before(deadline) {
		time.Sleep(5 * time.Millisecond)
	}
	if got := strings.TrimSpace(readText(t, filepath.Join(dir, tunnelConfirmFile))); got != "20261216" {
		t.Fatalf("confirm file %q", got)
	}
	// the updater finishes: the outcome is told, then its file goes
	// bộ cập nhật xong: kết quả được báo, rồi file của nó bị xoá
	_ = os.WriteFile(filepath.Join(dir, tunnelResultFile), []byte(`{"version":"0.7.0","serial":20261216,"result":"installed"}`), 0o600)
	_ = os.Remove(filepath.Join(dir, tunnelJournalFile))
	<-done
	mu.Lock()
	defer mu.Unlock()
	if len(told) != 2 || told[0].Result != "confirming" || told[1].Result != "installed" || exists(filepath.Join(dir, tunnelResultFile)) {
		t.Errorf("told %+v", told)
	}
}

// An older program does not confirm a journal meant for another version (it is the one put back)
// Chương trình cũ hơn không xác nhận sổ dành cho bản khác (nó là bản được đặt lại)
func TestTunnelAfterStartOtherVersion(t *testing.T) {
	saved := version
	version = "0.6.2"
	defer func() { version = saved }()
	dir := t.TempDir()
	b, _ := json.Marshal(journal{Serial: 20261216, Version: "0.7.0", Step: stepStarted})
	_ = os.WriteFile(filepath.Join(dir, tunnelJournalFile), b, 0o600)
	board := httptest.NewServer(http.HandlerFunc(func(http.ResponseWriter, *http.Request) {}))
	defer board.Close()
	stop := make(chan struct{})
	go func() { time.Sleep(50 * time.Millisecond); close(stop) }()
	tunnelAfterStart(dir, board.URL, board.Client(), stop, 10*time.Millisecond)
	if exists(filepath.Join(dir, tunnelConfirmFile)) {
		t.Error("an older program confirmed the update")
	}
}

// A report never rides on the connection of an earlier one: the first try after a start may leave before the tunnel is up, by the
// computer's own network, and a connection kept from it would carry every later try the same way (refused as outside, KC 2026-12-17).
// Lần báo không bao giờ đi trên kết nối của lần trước: lần thử đầu sau khi khởi động có thể đi trước khi đường hầm lên, bằng mạng của
// chính máy, và một kết nối giữ lại từ nó sẽ chở mọi lần thử sau đi đúng đường đó (bị từ chối như máy ngoài, KC 17/12/2026).
func TestReportTunnelOpensANewConnectionEachTime(t *testing.T) {
	var mu sync.Mutex
	conns := 0
	board := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(403)
	}))
	board.Config.ConnState = func(_ net.Conn, s http.ConnState) {
		if s == http.StateNew {
			mu.Lock()
			conns++
			mu.Unlock()
		}
	}
	board.Start()
	defer board.Close()
	client := &http.Client{Timeout: 5 * time.Second}
	for i := 0; i < 3; i++ {
		if err := reportTunnelWhy(client, board.URL, tunnelState{Version: "0.7.3", Result: "confirming"}); err == nil || !strings.Contains(err.Error(), "403") {
			t.Fatalf("want a 403 error, got %v", err)
		}
	}
	mu.Lock()
	defer mu.Unlock()
	if conns != 3 {
		t.Fatalf("3 reports used %d connections, want 3", conns)
	}
}
