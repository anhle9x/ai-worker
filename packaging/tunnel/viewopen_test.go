package main

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// openBoard answers like server/board/viewopen.py: it grants at most max seconds and remembers what it was told
// openBoard trả lời như server/board/viewopen.py: cho tối đa max giây và nhớ những gì được báo
type openBoard struct {
	max, left int64
	open      bool
	known     bool
	down      bool
	posts     []map[string]any
}

func (b *openBoard) call(method string, body any) (boardAnswer, error) {
	if b.down {
		return boardAnswer{}, errors.New("unreachable")
	}
	if method == "GET" {
		return boardAnswer{Open: b.open, Seconds: b.left, Max: b.max, Known: b.known}, nil
	}
	raw, _ := json.Marshal(body)
	var m map[string]any
	_ = json.Unmarshal(raw, &m)
	b.posts = append(b.posts, m)
	if s, ok := m["seconds"].(float64); ok {
		if b.max <= 0 {
			return boardAnswer{Max: b.max}, nil
		}
		b.open, b.known, b.left = true, true, min(int64(s), b.max)
		return boardAnswer{Open: true, Seconds: b.left, Max: b.max, Known: true}, nil
	}
	if _, ok := m["close"]; ok {
		b.open, b.known = false, false
	}
	return boardAnswer{Open: b.open, Max: b.max}, nil
}

func newTestOpen(t *testing.T, b *openBoard, now *time.Time, session *bool) *viewerOpen {
	t.Helper()
	path := filepath.Join(t.TempDir(), "viewer-open.json")
	return &viewerOpen{path: path, max: -1, now: func() time.Time { return *now }, board: b.call,
		sessionActive: func() bool { return *session },
		write:         func(p, text string, _ int) error { return os.WriteFile(p, []byte(text), 0o600) }}
}

func readOpen(t *testing.T, o *viewerOpen) (int64, string) {
	t.Helper()
	b, err := os.ReadFile(o.path)
	if err != nil {
		return 0, ""
	}
	var f struct {
		Until    int64  `json:"until"`
		Password string `json:"password"`
	}
	if err := json.Unmarshal(b, &f); err != nil {
		t.Fatal(err)
	}
	return f.Until, f.Password
}

func TestOpenTakesTheBoardsShorterTime(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	b := &openBoard{max: 3600}
	o := newTestOpen(t, b, &now, &session)
	if err := o.Open(4*3600, 501); err != nil {
		t.Fatal(err)
	}
	until, pw := readOpen(t, o)
	if until != now.Unix()+3600 {
		t.Fatalf("until %d, want the board's hour", until)
	}
	if len(pw) != openPasswordLen || strings.Trim(pw, passwordAlphabet) != "" {
		t.Fatalf("password %q", pw)
	}
	if b.posts[0]["password"] != pw {
		t.Fatal("the board was not given the password")
	}
	if st := o.State(); st.Until != until || st.Max != 3600 {
		t.Fatalf("state %+v", st)
	}
}

func TestOpenRefusedWhenTheAdminsTurnedItOff(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	o := newTestOpen(t, &openBoard{max: 0}, &now, &session)
	if err := o.Open(3600, 501); err == nil {
		t.Fatal("opened with the board's limit at 0")
	}
	if _, err := os.Stat(o.path); err == nil {
		t.Fatal("a file was written")
	}
}

func TestOpenRefusedWithoutTheBoard(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	o := newTestOpen(t, &openBoard{max: 3600, down: true}, &now, &session)
	if err := o.Open(3600, 501); err == nil {
		t.Fatal("opened without the board")
	}
}

// an admin in a session (clicked in) must not open or stretch the window from inside it
// quản trị trong một phiên (được bấm cho vào) không được mở hay kéo dài cửa từ bên trong
func TestOpenRefusedDuringASession(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), true
	b := &openBoard{max: 3600}
	o := newTestOpen(t, b, &now, &session)
	if err := o.Open(3600, 501); err == nil {
		t.Fatal("opened during a session")
	}
	if len(b.posts) != 0 {
		t.Fatal("the board was asked")
	}
}

func TestExpiryRemovesTheFileWithoutASession(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	b := &openBoard{max: 3600}
	o := newTestOpen(t, b, &now, &session)
	if err := o.Open(3600, 501); err != nil {
		t.Fatal(err)
	}
	now = now.Add(3600 * time.Second)
	o.tick()
	if _, err := os.Stat(o.path); err == nil {
		t.Fatal("the file is still there")
	}
	if st := o.State(); st.Until != 0 || st.Closed != "expired" {
		t.Fatalf("state %+v", st)
	}
	if last := b.posts[len(b.posts)-1]; last["close"] != "expired" {
		t.Fatalf("board told %v", last)
	}
}

// the user's choice: a session already in goes on past the end; nobody new comes in (the Viewer checks until), and the file goes when
// that session ends
// người dùng chọn: phiên đã vào chạy tiếp qua giờ hết hạn; không ai mới vào được (Viewer kiểm until), và file bị xoá khi phiên đó kết thúc
func TestASessionOutlivesTheEnd(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	o := newTestOpen(t, &openBoard{max: 3600}, &now, &session)
	if err := o.Open(3600, 501); err != nil {
		t.Fatal(err)
	}
	_, pw := readOpen(t, o)
	session = true
	o.tick()
	now = now.Add(3601 * time.Second)
	o.tick()
	if until, p := readOpen(t, o); p != pw || until > now.Unix() {
		t.Fatalf("file %d %q while the session goes on", until, p)
	}
	session = false
	o.tick()
	if _, err := os.Stat(o.path); err == nil {
		t.Fatal("the file outlived the session")
	}
}

// turning it off ends a session already in: the file goes at once
// tắt thì kết thúc cả phiên đã vào: file bị xoá ngay
func TestOffEndsASession(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	o := newTestOpen(t, &openBoard{max: 3600}, &now, &session)
	if err := o.Open(3600, 501); err != nil {
		t.Fatal(err)
	}
	session = true
	o.tick()
	if err := o.Open(0, 501); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(o.path); err == nil {
		t.Fatal("the file is still there after off")
	}
}

func TestTheBoardClosesOrShortensIt(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	b := &openBoard{max: 8 * 3600}
	o := newTestOpen(t, b, &now, &session)
	if err := o.Open(8*3600, 501); err != nil {
		t.Fatal(err)
	}
	// the admin lowered the limit to one hour
	// quản trị hạ mức xuống một giờ
	b.max, b.left = 3600, 3600
	now = now.Add(openBoardEvery)
	o.tick()
	if until, _ := readOpen(t, o); until != now.Unix()+3600 {
		t.Fatalf("until %d, want an hour from now", until)
	}
	// an admin closed it
	// quản trị đóng cửa
	b.open = false
	now = now.Add(openBoardEvery)
	o.tick()
	if _, err := os.Stat(o.path); err == nil {
		t.Fatal("still open after the admin closed it")
	}
	if o.State().Closed != "admin" {
		t.Fatalf("state %+v", o.State())
	}
}

func TestNoBoardForTooLongCloses(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	b := &openBoard{max: 4 * 3600}
	o := newTestOpen(t, b, &now, &session)
	if err := o.Open(4*3600, 501); err != nil {
		t.Fatal(err)
	}
	b.down = true
	for i := 0; i < 5; i++ {
		now = now.Add(openBoardEvery)
		o.tick()
	}
	if _, err := os.Stat(o.path); err != nil {
		t.Fatal("closed before the grace was over")
	}
	now = now.Add(2 * openBoardEvery)
	o.tick()
	if _, err := os.Stat(o.path); err == nil {
		t.Fatal("still open with the board gone")
	}
}

// the board keeps the password in memory only: after its restart it is given again, the same one
// bảng chỉ giữ mật khẩu trong bộ nhớ: sau khi nó khởi động lại thì được đưa lại, vẫn mật khẩu đó
func TestTheBoardIsGivenThePasswordAgain(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	b := &openBoard{max: 3600}
	o := newTestOpen(t, b, &now, &session)
	if err := o.Open(3600, 501); err != nil {
		t.Fatal(err)
	}
	_, pw := readOpen(t, o)
	b.known = false
	now = now.Add(openBoardEvery)
	o.tick()
	last := b.posts[len(b.posts)-1]
	if last["password"] != pw || last["again"] != true {
		t.Fatalf("board told %v", last)
	}
}

func TestAChangedFileCloses(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	o := newTestOpen(t, &openBoard{max: 3600}, &now, &session)
	if err := o.Open(3600, 501); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(o.path, []byte(`{"until":9999999999,"password":"AAAAAAAAAAAAAAAAAAAA"}`), 0o600); err != nil {
		t.Fatal(err)
	}
	o.tick()
	if _, err := os.Stat(o.path); err == nil || o.State().Closed != "gone" {
		t.Fatal("a changed file was kept")
	}
}

func TestParseOpenArg(t *testing.T) {
	now := time.Date(2026, 12, 14, 22, 0, 0, 0, time.Local)
	if n, _ := parseOpenArg("today", now); n != 2*3600 {
		t.Fatalf("today: %d", n)
	}
	if n, err := parseOpenArg("off", now); err != nil || n != 0 {
		t.Fatal("off")
	}
	for _, bad := range []string{"", "-5", "59", "86401", "1h", "3600 "} {
		if _, err := parseOpenArg(bad, now); err == nil {
			t.Fatalf("%q taken", bad)
		}
	}
}

func TestStaffMayOpen(t *testing.T) {
	if !staffMay("viewer-open 3600") || !staffMay("viewer-open off") || staffMay("off") || staffMay("viewer-openx") {
		t.Fatal("staffMay")
	}
}

// A limit question that found no board is asked again a minute later, not ten minutes later
// Câu hỏi mức không tới được bảng được hỏi lại sau một phút, không phải mười phút
func TestLimitAskedAgainSoonAfterTheBoardWasUnreached(t *testing.T) {
	now, session := time.Unix(1_800_000_000, 0), false
	b := &openBoard{max: 3600, down: true}
	o := newTestOpen(t, b, &now, &session)
	o.lastAsk = now.Add(-openLimitEvery)
	o.tick()
	if got := o.State().Max; got != -1 {
		t.Fatalf("max = %d with the board down, want -1", got)
	}
	b.down = false
	now = now.Add(openLimitRetry)
	o.tick()
	if got := o.State().Max; got != 3600 {
		t.Fatalf("max = %d a minute after the board came back, want 3600", got)
	}
}

// The tray reading the status asks the board again for a limit older than a minute, so a change on the Admin page shows soon
// Khay đọc status thì bảng được hỏi lại khi mức cũ hơn một phút, để thay đổi trên trang Quản trị sớm hiện ra
func TestStatusAsksForAStaleLimit(t *testing.T) {
	now, session := time.Unix(1_800_000_000, 0), false
	b := &openBoard{max: 0}
	o := newTestOpen(t, b, &now, &session)
	o.lastAsk = now.Add(-openLimitEvery)
	o.tick()
	if got := o.State().Max; got != 0 {
		t.Fatalf("max = %d, want 0", got)
	}
	b.max = 3600
	// within a minute of the last answer the tray gets what is known, and nothing is asked
	// trong vòng một phút từ lần trả lời trước khay nhận mức đã biết, và không hỏi gì
	now = now.Add(30 * time.Second)
	o.State()
	o.tick()
	if got := o.State().Max; got != 0 {
		t.Fatalf("max = %d half a minute later, want 0 still", got)
	}
	now = now.Add(openLimitFresh)
	o.State()
	o.tick()
	if got := o.State().Max; got != 3600 {
		t.Fatalf("max = %d after the tray read a stale status, want 3600", got)
	}
	// without the tray reading, the next question waits for openLimitEvery as before
	// khay không đọc thì câu hỏi tới vẫn chờ openLimitEvery như trước
	b.max = 0
	now = now.Add(5 * time.Minute)
	o.tick()
	if got := o.State().Max; got != 3600 {
		t.Fatalf("max = %d five minutes later without the tray, want 3600", got)
	}
}

func TestTheSameLengthPickedAgainChangesNothing(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	b := &openBoard{max: 3600}
	o := newTestOpen(t, b, &now, &session)
	if err := o.OpenAs("3600", 3600, 501); err != nil {
		t.Fatal(err)
	}
	_, pw := readOpen(t, o)
	if err := o.OpenAs("3600", 3600, 501); err != nil {
		t.Fatal(err)
	}
	if _, again := readOpen(t, o); again != pw || len(b.posts) != 1 {
		t.Fatalf("a second click changed the password or told the board again: %d posts", len(b.posts))
	}
	if st := o.State(); st.Choice != "3600" {
		t.Fatalf("choice %q", st.Choice)
	}
	if err := o.OpenAs("today", 3000, 501); err != nil {
		t.Fatal(err)
	}
	if st := o.State(); st.Choice != "today" || len(b.posts) != 2 {
		t.Fatalf("another length was not taken: %+v, %d posts", st, len(b.posts))
	}
	o.Close("off", true)
	if st := o.State(); st.Choice != "" {
		t.Fatalf("choice %q after off", st.Choice)
	}
}

func TestAViewerUpdateKeepsTheWindow(t *testing.T) {
	now, session := time.Unix(1_000_000, 0), false
	b := &openBoard{max: 3600}
	o := newTestOpen(t, b, &now, &session)
	if err := o.OpenAs("3600", 3600, 501); err != nil {
		t.Fatal(err)
	}
	until, pw := readOpen(t, o)
	o.Hold()
	// the Viewer's installer replaces its folder
	// bộ cài Viewer thay thư mục của nó
	_ = os.Remove(o.path)
	now = now.Add(10 * time.Second)
	o.tick()
	o.Restore()
	now = now.Add(10 * time.Second)
	o.tick()
	if u, p := readOpen(t, o); u != until || p != pw || o.State().Until == 0 {
		t.Fatal("the window closed across a Viewer update")
	}
	var nilDoor *viewerOpen
	nilDoor.Hold()
	nilDoor.Restore()
}
