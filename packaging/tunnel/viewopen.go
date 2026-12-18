package main

import (
	"bytes"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"math/big"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"
)

// The open window of AI Worker Viewer on a staff computer: the person signed in lets admins in without a click for a while (1, 4 or
// 8 hours, or until the end of the day), never longer than the board allows. This service alone writes the window: a file next to the
// Viewer's role file with the end time and a fresh random password (viewerOpenPath, per system). The Viewer reads it again at each
// login and every second of a session let in by it, and ends that session when the file goes, runs out or changes
// (ai_worker_role::open_window in the Viewer). Admins get the password from the board, which may only shorten or refuse a window.
// The window closes when its time is up, when the person turns it off, when an admin closes it or sets the board's limit lower, when
// the board cannot be reached for openBoardGrace, and when this service starts (so a restart of the computer closes it).
// Cửa mở của AI Worker Viewer trên máy nhân viên: người đăng nhập cho quản trị vào không cần bấm trong một thời gian (1, 4 hay 8 giờ,
// hay tới hết ngày), không bao giờ dài hơn mức bảng cho phép. Chỉ dịch vụ này ghi cửa: một file cạnh file vai trò của Viewer, có giờ
// hết hạn và một mật khẩu ngẫu nhiên mới (viewerOpenPath, theo từng hệ). Viewer đọc lại file mỗi lần đăng nhập và mỗi giây của phiên vào
// bằng nó, và kết thúc phiên đó khi file mất, hết giờ hay đổi (ai_worker_role::open_window trong Viewer). Quản trị lấy mật khẩu ở bảng,
// bảng chỉ được rút ngắn hay từ chối cửa. Cửa đóng khi hết giờ, khi người dùng tắt, khi quản trị đóng hay hạ mức của bảng, khi không tới
// được bảng quá openBoardGrace, và khi dịch vụ này khởi động (nên khởi động lại máy là đóng cửa).

const (
	// the Viewer refuses a window that ends further away than this (OPEN_MAX_SECONDS there)
	// Viewer từ chối cửa kết thúc xa hơn mức này (OPEN_MAX_SECONDS bên đó)
	openMaxSeconds  = 24 * 3600
	openPasswordLen = 20
	// how often the board is asked while a window is open, and how long it may stay unreached before the window closes
	// bao lâu hỏi bảng một lần khi cửa đang mở, và bảng được phép không trả lời bao lâu trước khi cửa đóng
	openBoardEvery = time.Minute
	openBoardGrace = 5 * time.Minute
	// while no window is open, the board's limit is asked this often, for the tray menu
	// khi không có cửa nào mở, mức của bảng được hỏi theo nhịp này, cho menu khay
	openLimitEvery = 10 * time.Minute
	// a limit older than this is asked again when the tray reads the status, so a change on the Admin page shows within a minute
	// mức cũ hơn khoảng này được hỏi lại khi khay đọc status, để thay đổi trên trang Quản trị hiện ra trong vòng một phút
	openLimitFresh = time.Minute
	// a limit question that found no board (no network yet, Tunnel still connecting) is asked again after this, not after openLimitEvery
	// câu hỏi mức không tới được bảng (chưa có mạng, Tunnel còn đang nối) được hỏi lại sau khoảng này, không phải sau openLimitEvery
	openLimitRetry = time.Minute
)

const passwordAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789"

// openState is what the tray reads in the status answer
// openState là phần khay đọc trong câu trả lời status
type openState struct {
	// Unix seconds the window ends at, 0 when closed
	// giây Unix cửa đóng, 0 khi đang đóng
	Until int64 `json:"until"`
	// the longest window the board allows in seconds: 0 turned off by an admin, -1 not known yet
	// cửa dài nhất bảng cho phép, tính bằng giây: 0 là quản trị đã tắt, -1 là chưa biết
	Max int64 `json:"max"`
	// someone is connected through the Viewer right now
	// đang có người kết nối qua Viewer
	Session bool `json:"session"`
	// why the last window closed by itself: expired, admin, board, gone
	// lý do cửa gần nhất tự đóng: expired, admin, board, gone
	Closed   string `json:"closed,omitempty"`
	ClosedAt int64  `json:"closedAt,omitempty"`
	// the length the person picked for the open window ("3600", "today"...), so the tray ticks it
	// thời lượng người dùng đã chọn cho cửa đang mở ("3600", "today"...), để khay tích vào đó
	Choice string `json:"choice,omitempty"`
}

// boardAnswer is the board's side of /app/staff/viewer/open (server/board/viewopen.py)
// boardAnswer là phía bảng của /app/staff/viewer/open (server/board/viewopen.py)
type boardAnswer struct {
	Open    bool   `json:"open"`
	Seconds int64  `json:"seconds"`
	Max     int64  `json:"max"`
	Known   bool   `json:"known"`
	Error   string `json:"error"`
}

type viewerOpen struct {
	mu   sync.Mutex
	path string
	// the steps that touch the system and the board, replaced in tests
	// các bước chạm tới hệ thống và bảng, thay được trong bài kiểm
	now           func() time.Time
	board         func(method string, body any) (boardAnswer, error)
	sessionActive func() bool
	write         func(path, text string, reader int) error

	// the end by the wall clock; it carries the monotonic reading of when it was set, so a clock moved back does not stretch it
	// giờ đóng theo giờ thường; nó mang số đọc đơn điệu lúc đặt, nên đồng hồ bị lùi không kéo dài được cửa
	until    time.Time
	password string
	reader   int
	// the last time the board answered
	// lần gần nhất bảng trả lời
	asked    time.Time
	lastAsk  time.Time
	max      int64
	session  bool
	closed   string
	closedAt int64
	// the window's time is up but its file stays, with the same password, for the session already in: removed when that session ends
	// cửa đã hết giờ nhưng file vẫn còn, cùng mật khẩu, cho phiên đã vào: xoá khi phiên đó kết thúc
	lingering bool
	// the length picked for the open window, as the tray sent it
	// thời lượng đã chọn cho cửa đang mở, như khay gửi
	choice string
	// a Viewer update is being installed: its installer may take the window's file away, which then is put back (Hold, Restore)
	// đang cài bản cập nhật Viewer: bộ cài có thể xoá file cửa, file được đặt lại sau đó (Hold, Restore)
	holding bool
}

func newViewerOpen(confPath string) *viewerOpen {
	if !usersMaySwitch(confPath) {
		return nil
	}
	path := viewerOpenPath()
	if path == "" {
		return nil
	}
	dir := filepath.Dir(confPath)
	client := &http.Client{Timeout: 20 * time.Second}
	o := &viewerOpen{path: path, now: time.Now, sessionActive: viewerSessionActive, write: writeOpenFile, max: -1}
	o.board = func(method string, body any) (boardAnswer, error) {
		var a boardAnswer
		board := readBoard(dir)
		if board == "" {
			return a, errors.New("no board address on this computer")
		}
		var rd io.Reader
		if body != nil {
			b, _ := json.Marshal(body)
			rd = bytes.NewReader(b)
		}
		req, err := http.NewRequest(method, board+"/app/staff/viewer/open", rd)
		if err != nil {
			return a, err
		}
		if body != nil {
			req.Header.Set("Content-Type", "application/json")
		}
		// a new connection each time, as for the Tunnel's own reports (tunnelupdate.go reportTunnelWhy): one opened before the tunnel
		// was up would keep every later ask outside, refused by the board
		// mỗi lần một kết nối mới, như lần báo của chính Tunnel (tunnelupdate.go reportTunnelWhy): kết nối mở trước khi đường hầm lên
		// sẽ giữ mọi lần hỏi sau ở bên ngoài, bị bảng từ chối
		req.Close = true
		resp, err := client.Do(req)
		if err != nil {
			return a, err
		}
		defer resp.Body.Close()
		if err := json.NewDecoder(io.LimitReader(resp.Body, 4096)).Decode(&a); err != nil {
			return a, fmt.Errorf("the board answered %d", resp.StatusCode)
		}
		if resp.StatusCode != 200 {
			if a.Error == "" {
				a.Error = fmt.Sprintf("the board answered %d", resp.StatusCode)
			}
			return a, errors.New(a.Error)
		}
		return a, nil
	}
	return o
}

// newPassword: openPasswordLen letters and digits without look-alikes, from the system's random source
// newPassword: openPasswordLen chữ cái và chữ số không dễ nhầm, lấy từ nguồn ngẫu nhiên của hệ thống
func newPassword() (string, error) {
	var b strings.Builder
	n := big.NewInt(int64(len(passwordAlphabet)))
	for i := 0; i < openPasswordLen; i++ {
		k, err := rand.Int(rand.Reader, n)
		if err != nil {
			return "", err
		}
		b.WriteByte(passwordAlphabet[k.Int64()])
	}
	return b.String(), nil
}

// endOfToday: seconds from now to the next midnight of this computer's time zone
// endOfToday: số giây từ bây giờ tới nửa đêm kế tiếp theo múi giờ của máy này
func endOfToday(now time.Time) int64 {
	y, m, d := now.Date()
	return int64(time.Date(y, m, d+1, 0, 0, 0, 0, now.Location()).Sub(now) / time.Second)
}

// parseOpenArg reads what the tray asks: seconds (60 to openMaxSeconds), "today" or "off"; 0 means off
// parseOpenArg đọc điều khay xin: số giây (60 tới openMaxSeconds), "today" hay "off"; 0 nghĩa là tắt
func parseOpenArg(arg string, now time.Time) (int64, error) {
	switch arg {
	case "off":
		return 0, nil
	case "today":
		return endOfToday(now), nil
	}
	n, err := strconv.ParseInt(arg, 10, 64)
	if err != nil || n < 60 || n > openMaxSeconds {
		return 0, errors.New("unknown length of time")
	}
	return n, nil
}

// OpenAs is Open for a length the tray picked: the same length picked again while the window is open changes nothing, so a second
// click gives no new password and no new message to the admins.
// OpenAs là Open cho một thời lượng khay chọn: chọn lại đúng thời lượng đó khi cửa đang mở thì không đổi gì, nên bấm lần hai không sinh
// mật khẩu mới và không báo thêm cho quản trị.
func (o *viewerOpen) OpenAs(choice string, seconds int64, reader int) error {
	o.mu.Lock()
	same := seconds > 0 && o.password != "" && o.choice == choice
	o.mu.Unlock()
	if same {
		return nil
	}
	if err := o.Open(seconds, reader); err != nil {
		return err
	}
	if seconds > 0 {
		o.mu.Lock()
		o.choice = choice
		o.mu.Unlock()
	}
	return nil
}

// Hold keeps the window open while a Viewer update is installed, whose installer may remove the window's file; Restore writes the
// file again and lets tick check it as before. Both do nothing on a computer without a window.
// Hold giữ cửa mở trong lúc cài bản cập nhật Viewer, mà bộ cài có thể xoá file cửa; Restore ghi lại file và để tick kiểm như trước. Cả
// hai không làm gì trên máy không có cửa.
func (o *viewerOpen) Hold() {
	if o == nil {
		return
	}
	o.mu.Lock()
	o.holding = true
	o.mu.Unlock()
}

func (o *viewerOpen) Restore() {
	if o == nil {
		return
	}
	o.mu.Lock()
	o.holding = false
	var err error
	if o.password != "" {
		err = o.write(o.path, openFileText(o.until, o.password), o.reader)
	}
	o.mu.Unlock()
	if err != nil {
		log.Println("Viewer: writing the window again after the update:", err)
		o.Close("gone", true)
	}
}

// Open lets admins in without a click for up to seconds, as long as the board allows; reader is the user id of the person asking
// (macOS and Linux), whose Viewer reads the file.
// Open cho quản trị vào không cần bấm tối đa seconds, trong mức bảng cho phép; reader là mã người dùng của người xin (macOS và Linux),
// Viewer của người đó đọc file.
func (o *viewerOpen) Open(seconds int64, reader int) error {
	if seconds <= 0 {
		o.Close("off", true)
		return nil
	}
	// an admin in a session could otherwise open or stretch the window from inside it
	// không có dòng này thì quản trị trong một phiên có thể mở hay kéo dài cửa từ bên trong phiên đó
	if o.sessionActive() {
		return errors.New("Someone is connected to this computer now. Try again when the session has ended.")
	}
	password, err := newPassword()
	if err != nil {
		return err
	}
	a, err := o.board("POST", map[string]any{"seconds": seconds, "password": password})
	if err != nil {
		return err
	}
	if !a.Open || a.Seconds <= 0 {
		return errors.New("The admins have turned this off.")
	}
	granted := min(a.Seconds, seconds, openMaxSeconds)
	o.mu.Lock()
	defer o.mu.Unlock()
	now := o.now()
	until := now.Add(time.Duration(granted) * time.Second)
	if err := o.write(o.path, openFileText(until, password), reader); err != nil {
		o.mu.Unlock()
		_, _ = o.board("POST", map[string]any{"close": "gone"})
		o.mu.Lock()
		return fmt.Errorf("writing the window for the Viewer: %w", err)
	}
	o.until, o.password, o.reader, o.asked, o.lastAsk, o.max = until, password, reader, now, now, a.Max
	o.closed, o.closedAt = "", 0
	log.Printf("Viewer: admins may come in without asking until %s", until.Format(time.RFC3339))
	return nil
}

func openFileText(until time.Time, password string) string {
	b, _ := json.Marshal(map[string]any{"until": until.Unix(), "password": password})
	return string(b) + "\n"
}

// Close removes the window's file first, then tells the board (tell false: the board already knows, it closed it). When the time is
// up ("expired") the file stays for a session already in, which goes on (the user's choice): nobody new comes in, since the Viewer
// checks the end at each login, and the file goes when that session ends (tick). Any other reason ends that session too.
// Close xoá file của cửa trước, rồi mới báo bảng (tell false: bảng đã biết, chính nó đóng). Khi hết giờ ("expired") file được giữ
// cho phiên đã vào, phiên đó chạy tiếp (người dùng chọn vậy): không ai mới vào được, vì Viewer kiểm giờ hết hạn mỗi lần đăng nhập, và
// file bị xoá khi phiên đó kết thúc (tick). Mọi lý do khác đều kết thúc cả phiên đó.
func (o *viewerOpen) Close(why string, tell bool) {
	o.mu.Lock()
	wasOpen := o.password != ""
	if why == "expired" && wasOpen && o.session {
		o.lingering = true
	} else {
		if err := os.Remove(o.path); err != nil && !os.IsNotExist(err) {
			log.Println("Viewer: removing the window:", err)
		}
		o.lingering = false
	}
	o.until, o.password, o.choice = time.Time{}, "", ""
	if wasOpen && why != "off" {
		o.closed, o.closedAt = why, o.now().Unix()
	}
	o.mu.Unlock()
	if wasOpen {
		log.Println("Viewer: the window is closed:", why)
	}
	if tell && (wasOpen || why == "off") {
		_, _ = o.board("POST", map[string]any{"close": why})
	}
}

// State is the part of the status answer the tray shows
// State là phần của câu trả lời status mà khay hiện
func (o *viewerOpen) State() *openState {
	o.mu.Lock()
	defer o.mu.Unlock()
	st := &openState{Max: o.max, Session: o.session, Closed: o.closed, ClosedAt: o.closedAt}
	if o.password != "" {
		st.Until, st.Choice = o.until.Unix(), o.choice
	} else if now := o.now(); now.Sub(o.lastAsk) >= openLimitFresh {
		// the next round (within 10 seconds) asks the board; the menu open now shows the limit known so far
		// vòng tới (trong 10 giây) hỏi bảng; menu đang mở hiện mức đã biết tới giờ
		o.lastAsk = now.Add(-openLimitEvery)
	}
	return st
}

// tick runs every 10 seconds: ends a window whose time is up (by the wall clock or the monotonic one, whichever comes first), whose
// file went or changed, or whose board is gone; asks the board while it is open; tells the board when a session starts and ends.
// tick chạy mỗi 10 giây: đóng cửa hết giờ (theo giờ thường hay giờ đơn điệu, cái nào tới trước), cửa mà file mất hay bị đổi, hay cửa
// không còn tới được bảng; hỏi bảng khi cửa đang mở; báo bảng khi một phiên bắt đầu và kết thúc.
func (o *viewerOpen) tick() {
	now := o.now()
	o.mu.Lock()
	open, until, password, reader, holding := o.password != "", o.until, o.password, o.reader, o.holding
	due := now.Sub(o.lastAsk) >= openLimitEvery
	if open {
		due = now.Sub(o.lastAsk) >= openBoardEvery
	}
	asked := o.asked
	o.mu.Unlock()

	session := o.sessionActive()
	o.mu.Lock()
	started, ended := session && !o.session, !session && o.session
	o.session = session
	o.mu.Unlock()
	if started {
		_, _ = o.board("POST", map[string]any{"session": "start"})
		log.Println("Viewer: a session started", map[bool]string{true: "while the window is open", false: "with a click"}[open])
	} else if ended {
		_, _ = o.board("POST", map[string]any{"session": "end"})
	}

	if !open {
		o.mu.Lock()
		if o.lingering && !session {
			_ = os.Remove(o.path)
			o.lingering = false
			log.Println("Viewer: the session that outlived the window has ended")
		}
		o.mu.Unlock()
		if due {
			o.mu.Lock()
			o.lastAsk = now
			o.mu.Unlock()
			a, err := o.board("GET", nil)
			o.mu.Lock()
			if err == nil {
				o.max = a.Max
			} else {
				o.lastAsk = now.Add(-openLimitEvery + openLimitRetry)
			}
			o.mu.Unlock()
		}
		return
	}
	if !now.Before(until) || until.Unix() <= now.Unix() {
		o.Close("expired", true)
		return
	}
	if b, err := os.ReadFile(o.path); !holding && (err != nil || string(b) != openFileText(until, password)) {
		o.Close("gone", true)
		return
	}
	if !due {
		return
	}
	o.mu.Lock()
	o.lastAsk = now
	o.mu.Unlock()
	a, err := o.board("GET", nil)
	if err != nil {
		if now.Sub(asked) > openBoardGrace {
			o.Close("board", false)
		}
		return
	}
	o.mu.Lock()
	o.asked, o.max = now, a.Max
	o.mu.Unlock()
	if !a.Open || a.Seconds <= 0 {
		o.Close("admin", false)
		return
	}
	// the board restarted and lost the password, which it keeps in memory only: given again, for the time left
	// bảng vừa khởi động lại và mất mật khẩu, thứ nó chỉ giữ trong bộ nhớ: đưa lại, cho thời gian còn lại
	if !a.Known {
		left := int64(until.Sub(now) / time.Second)
		if r, err := o.board("POST", map[string]any{"seconds": left, "password": password, "again": true}); err == nil && r.Open && r.Seconds > 0 {
			a.Seconds = r.Seconds
		}
	}
	// the board's limit went down: the window ends sooner, never later
	// mức của bảng vừa hạ: cửa đóng sớm hơn, không bao giờ muộn hơn
	if shorter := now.Add(time.Duration(a.Seconds) * time.Second); shorter.Before(until.Add(-5 * time.Second)) {
		o.mu.Lock()
		if o.password == password {
			if err := o.write(o.path, openFileText(shorter, password), reader); err == nil {
				o.until = shorter
				log.Printf("Viewer: the board shortened the window to %s", shorter.Format(time.RFC3339))
			}
		}
		o.mu.Unlock()
	}
}

// runViewerOpen closes a window left from before this service started, then runs tick every 10 seconds until stop is closed
// runViewerOpen đóng cửa còn sót từ trước khi dịch vụ này chạy, rồi chạy tick mỗi 10 giây tới khi stop bị đóng
func runViewerOpen(o *viewerOpen, stop <-chan struct{}) {
	if o == nil {
		return
	}
	if _, err := os.Lstat(o.path); err == nil {
		_ = os.Remove(o.path)
		log.Println("Viewer: a window left from before was closed")
		_, _ = o.board("POST", map[string]any{"close": "restart"})
	}
	// the board's limit soon after start, for the tray menu
	// mức của bảng ngay sau khi chạy, cho menu khay
	o.mu.Lock()
	o.lastAsk = o.now().Add(-openLimitEvery + time.Minute)
	o.mu.Unlock()
	t := time.NewTicker(10 * time.Second)
	defer t.Stop()
	for {
		select {
		case <-stop:
			return
		case <-t.C:
			func() {
				defer func() {
					if r := recover(); r != nil {
						log.Println("Viewer window round stopped:", r)
					}
				}()
				o.tick()
			}()
		}
	}
}
