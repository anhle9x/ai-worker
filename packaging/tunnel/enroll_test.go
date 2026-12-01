package main

import (
	"encoding/json"

	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"
)

const serverPublic = "uO1GwhvggUqxAwnXmUKfet46u+Xf75chTenouIZyNE4="

// a fake service: records what it was asked, answers like serve.go
// dịch vụ giả: ghi lại những gì được hỏi, trả lời như serve.go
type fakeService struct {
	calls []string
	setup string
}

func (f *fakeService) ask(cmd string, body []byte) (string, error) {
	f.calls = append(f.calls, cmd)
	switch cmd {
	case "pubkey":
		return `{"publicKey":"gKjafXbB8VXBrOxm/U/eV1XppAU5lFU9WDOLN8bqa2U="}`, nil
	case "setup":
		f.setup = string(body)
	}
	return `{}`, nil
}

func board(t *testing.T, reply map[string]any, code int) *httptest.Server {
	return httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var in map[string]string
		json.NewDecoder(r.Body).Decode(&in)
		if r.URL.Path != "/tunnel/enroll" || in["code"] != "invite-0123456789abcdef" || len(in["publicKey"]) != 44 {
			w.WriteHeader(404)
			json.NewEncoder(w).Encode(map[string]string{"error": "This invite cannot be used. Make a new one on the Admin page."})
			return
		}
		w.WriteHeader(code)
		json.NewEncoder(w).Encode(reply)
	}))
}

func good() map[string]any {
	return map[string]any{"address": "10.99.0.130/32", "serverKey": serverPublic, "endpoint": "203.0.113.10:51820", "allowedIPs": "203.0.113.10/32", "keepalive": 25}
}

func tryEnroll(t *testing.T, reply map[string]any, code int, invite string) (*fakeService, error) {
	srv := board(t, reply, code)
	defer srv.Close()
	f := &fakeService{}
	lookup := func(string) ([]netip.Addr, error) { return []netip.Addr{netip.MustParseAddr("203.0.113.10")}, nil }
	return f, enrollWith(srv.URL, invite, srv.Client(), lookup, f.ask)
}

func TestEnrollTakesTheBoardLines(t *testing.T) {
	f, err := tryEnroll(t, good(), 200, "invite-0123456789abcdef\n")
	if err != nil {
		t.Fatal(err)
	}
	if strings.Join(f.calls, ",") != "pubkey,setup,on" {
		t.Fatalf("calls %v", f.calls)
	}
	// the lines given to the service go through the same checks as a paste
	// các dòng đưa cho dịch vụ đi qua cùng phép kiểm như khi dán
	conf := t.TempDir() + "/x.conf"
	if _, err := ensureKey(conf); err != nil {
		t.Fatal(err)
	}
	if err := applySetup(conf, f.setup); err != nil || !configured(conf) {
		t.Fatalf("the service would refuse what enroll sends: %v", err)
	}
	if !strings.Contains(f.setup, "AllowedIPs = 203.0.113.10/32") || !strings.Contains(f.setup, "Address = 10.99.0.130/32") {
		t.Fatalf("setup %q", f.setup)
	}
}

func TestEnrollRefuses(t *testing.T) {
	for name, change := range map[string]func(map[string]any){
		"endpoint elsewhere": func(m map[string]any) { m["endpoint"] = "198.51.100.7:51820"; m["allowedIPs"] = "198.51.100.7/32" },
		"whole internet":     func(m map[string]any) { m["allowedIPs"] = "0.0.0.0/0" },
		"other address":      func(m map[string]any) { m["allowedIPs"] = "10.0.0.0/8" },
	} {
		r := good()
		change(r)
		f, err := tryEnroll(t, r, 200, "invite-0123456789abcdef")
		if err == nil {
			t.Errorf("%s: accepted", name)
		}
		for _, c := range f.calls {
			if c == "setup" || c == "on" {
				t.Errorf("%s: service told to %s", name, c)
			}
		}
	}
	if _, err := tryEnroll(t, good(), 200, "wrong-code-0123456789"); err == nil || !strings.Contains(err.Error(), "invite") {
		t.Errorf("a refused invite: %v", err)
	}
	if _, err := tryEnroll(t, good(), 200, "short"); err == nil {
		t.Error("a short code was sent")
	}
	f := &fakeService{}
	if err := enrollWith("http://board.example", "invite-0123456789abcdef", http.DefaultClient, nil, f.ask); err == nil || len(f.calls) != 0 {
		t.Error("plain http was used")
	}

}
