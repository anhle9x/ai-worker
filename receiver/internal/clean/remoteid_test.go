package clean_test

import (
	"encoding/json"
	"testing"

	"aiworker/receiver/internal/clean"
	"aiworker/receiver/internal/pyjson"
)

// TestRemoteID keeps an AI Worker Viewer ID of 6 to 16 letters, digits, _ or -, and drops anything else, as clean_payload does.
// TestRemoteID giữ mã AI Worker Viewer gồm 6 tới 16 chữ, số, _ hay -, và bỏ mọi thứ khác, như clean_payload làm.
func TestRemoteID(t *testing.T) {
	cases := []struct {
		id   any
		kept bool
	}{
		{"123456789", true},
		{"ab_CD-12", true},
		{"123456", true},
		{"abcdefghij123456", true},
		{"12345", false},
		{"abcdefghij1234567", false},
		{"12 34", false},
		{"../x", false},
		{"123456789\n", false},
		{"12345678\u00e9", false},
		{"", false},
		{123456789, false},
		{nil, false},
	}
	for _, c := range cases {
		send := map[string]any{"v": 2, "device": "device-remote", "updatedAt": 1795200000000, "remoteId": c.id}
		b, err := json.Marshal(send)
		if err != nil {
			t.Fatal(err)
		}
		v, err := pyjson.Parse(b)
		if err != nil {
			t.Fatal(err)
		}
		d := clean.Payload(v, 1795200000)
		if d == nil {
			t.Fatalf("%v: not cleaned", c.id)
		}
		got, ok := d.Get("remoteId")
		if ok != c.kept {
			t.Errorf("%q: kept %v, want %v", c.id, ok, c.kept)
		}
		if ok && got != c.id {
			t.Errorf("%q: got %v", c.id, got)
		}
	}
}
