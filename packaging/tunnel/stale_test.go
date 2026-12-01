package main

import (
	"testing"
	"time"
)

func TestStale(t *testing.T) {
	up := time.Unix(1_000_000, 0)
	cases := []struct {
		name      string
		now       time.Time
		handshake time.Time
		want      bool
	}{
		{"just on, no handshake yet", up.Add(time.Minute), time.Time{}, false},
		{"on 3 minutes, never a handshake", up.Add(noHandshakeAfter + time.Second), time.Time{}, true},
		{"handshake 2 minutes ago", up.Add(10 * time.Minute), up.Add(8 * time.Minute), false},
		{"last handshake long ago", up.Add(10 * time.Minute), up.Add(5 * time.Minute), true},
		{"handshake from before the tunnel came up counts from the start", up.Add(time.Minute), up.Add(-time.Hour), false},
	}
	for _, c := range cases {
		if got := stale(c.now, up, c.handshake); got != c.want {
			t.Errorf("%s: stale = %v, want %v", c.name, got, c.want)
		}
	}
}
