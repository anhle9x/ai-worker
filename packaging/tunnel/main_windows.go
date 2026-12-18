package main

import (
	"path/filepath"

	"golang.org/x/sys/windows/svc"
)

// On Windows, "aiw-tunnel serve" started by the service manager (the AIWorkerTunnel service the .msi installs) answers it: it starts,
// and stops with everything removed when Windows asks.
// Trên Windows, "aiw-tunnel serve" do trình quản lý dịch vụ khởi động (dịch vụ AIWorkerTunnel mà gói .msi cài) trả lời nó: bật lên,
// và dừng, gỡ hết, khi Windows yêu cầu.

const serviceName = "AIWorkerTunnel"

func serveMain(conf string) error {
	if is, err := svc.IsWindowsService(); err != nil || !is {
		return serve(conf)
	}
	logToFile(filepath.Dir(conf), "tunnel.log")
	return svc.Run(serviceName, &winService{conf: conf})
}

type winService struct{ conf string }

func (w *winService) Execute(_ []string, req <-chan svc.ChangeRequest, status chan<- svc.Status) (bool, uint32) {
	status <- svc.Status{State: svc.StartPending}
	stop := make(chan struct{})
	done := make(chan error, 1)
	go func() { done <- serveUntil(w.conf, stop) }()
	status <- svc.Status{State: svc.Running, Accepts: svc.AcceptStop | svc.AcceptShutdown}
	for {
		select {
		case c := <-req:
			switch c.Cmd {
			case svc.Interrogate:
				status <- c.CurrentStatus
			case svc.Stop, svc.Shutdown:
				status <- svc.Status{State: svc.StopPending}
				close(stop)
				<-done
				return false, 0
			}
		case err := <-done:
			if err != nil {
				return true, 1
			}
			return false, 0
		}
	}
}
