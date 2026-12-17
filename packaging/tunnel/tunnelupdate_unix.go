//go:build !windows

package main

import (
	"os"
	"os/signal"
	"syscall"
)

// On macOS and Linux a running program can be renamed over: the service keeps running its old copy until it is restarted, so it is
// never stopped first.
// Trên macOS và Linux đổi tên đè lên chương trình đang chạy được: dịch vụ chạy tiếp bản cũ tới khi được khởi động lại, nên không bao
// giờ phải dừng nó trước.

const exeSuffix = ""

func replaceFile(src, dst string) error { return os.Rename(src, dst) }

func stopMainService() error { return nil }

// selfUpdateMain: a stop asked by the system ends the updater between two steps; the journal takes it up at the next start
// selfUpdateMain: yêu cầu dừng của hệ thống kết thúc bộ cập nhật giữa hai bước; sổ ghi nhận lại ở lần chạy sau
func selfUpdateMain(conf string) error {
	quit := make(chan struct{})
	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGINT, syscall.SIGTERM)
	go func() {
		<-sig
		close(quit)
	}()
	return selfUpdate(conf, quit)
}
