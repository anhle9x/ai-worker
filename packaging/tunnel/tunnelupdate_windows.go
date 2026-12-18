package main

import (
	"errors"
	"os"
	"path/filepath"
	"time"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/svc"
	"golang.org/x/sys/windows/svc/mgr"
)

// The Windows steps of the Tunnel update (tunnelupdate.go). A running program cannot be replaced on Windows, so the updater stops the
// service AIWorkerTunnel before it swaps the program and starts it after. The updater is a service of its own, AIWorkerTunnelUpdate,
// running its own copy (aiw-tunnel-update.exe), both put there by the installer (packaging/windows-msi/install-tunnel.ps1), so the
// program never makes a service itself. It starts with Windows (and ends at once when it has nothing to do) and when the service hands
// it an update; Windows starts it again if it dies.
// Các bước Windows của việc cập nhật Tunnel (tunnelupdate.go). Trên Windows không thay được chương trình đang chạy, nên bộ cập nhật dừng
// dịch vụ AIWorkerTunnel trước khi đổi chương trình và bật nó sau đó. Bộ cập nhật là dịch vụ riêng, AIWorkerTunnelUpdate, chạy bản sao
// riêng (aiw-tunnel-update.exe), cả hai do bộ cài đặt (packaging/windows-msi/install-tunnel.ps1), nên chương trình không bao giờ tự tạo
// dịch vụ. Nó chạy cùng Windows (và kết thúc ngay khi không có việc) và khi dịch vụ giao bản cập nhật; Windows bật lại nếu nó chết.

const exeSuffix = ".exe"

const updateServiceName = "AIWorkerTunnelUpdate"

func tunnelProgramDir() string {
	pf := os.Getenv("ProgramW6432")
	if pf == "" {
		pf = os.Getenv("ProgramFiles")
	}
	return filepath.Join(pf, "AIWorkerTunnel")
}

func programPaths() (string, string) {
	program := filepath.Join(tunnelProgramDir(), "aiw-tunnel.exe")
	if st, err := os.Lstat(program); err != nil || !st.Mode().IsRegular() {
		return "", ""
	}
	return program, filepath.Join(tunnelProgramDir(), "aiw-tunnel-update.exe")
}

// replaceFile renames src over dst, flushed to the disk before it returns
// replaceFile đổi tên src đè lên dst, đẩy xuống đĩa trước khi trả về
func replaceFile(src, dst string) error {
	from, err := windows.UTF16PtrFromString(src)
	if err != nil {
		return err
	}
	to, err := windows.UTF16PtrFromString(dst)
	if err != nil {
		return err
	}
	return windows.MoveFileEx(from, to, windows.MOVEFILE_REPLACE_EXISTING|windows.MOVEFILE_WRITE_THROUGH)
}

func openService(name string) (*mgr.Mgr, *mgr.Service, error) {
	m, err := mgr.Connect()
	if err != nil {
		return nil, nil, err
	}
	s, err := m.OpenService(name)
	if err != nil {
		m.Disconnect()
		return nil, nil, err
	}
	return m, s, nil
}

// stopMainService stops AIWorkerTunnel and waits until its program is let go: a minute at most, then its process is ended.
// stopMainService dừng AIWorkerTunnel và chờ tới khi chương trình của nó được nhả: nhiều nhất một phút, rồi kết thúc tiến trình.
func stopMainService() error {
	m, s, err := openService(serviceName)
	if err != nil {
		return err
	}
	defer m.Disconnect()
	defer s.Close()
	st, err := s.Query()
	if err != nil {
		return err
	}
	if st.State == svc.Stopped {
		return nil
	}
	_, _ = s.Control(svc.Stop)
	for i := 0; i < 60; i++ {
		if st, err = s.Query(); err == nil && st.State == svc.Stopped {
			return nil
		}
		time.Sleep(time.Second)
	}
	if st.ProcessId != 0 {
		if p, err := windows.OpenProcess(windows.PROCESS_TERMINATE|windows.SYNCHRONIZE, false, st.ProcessId); err == nil {
			_ = windows.TerminateProcess(p, 1)
			_, _ = windows.WaitForSingleObject(p, 30000)
			windows.CloseHandle(p)
		}
	}
	for i := 0; i < 10; i++ {
		if st, err = s.Query(); err == nil && st.State == svc.Stopped {
			return nil
		}
		time.Sleep(time.Second)
	}
	return errors.New("the Tunnel service did not stop")
}

func startMainService() error {
	return startService(serviceName)
}

func launchUpdater() error {
	return startService(updateServiceName)
}

// startService starts a service; one already running is fine
// startService bật một dịch vụ; dịch vụ đang chạy rồi thì thôi
func startService(name string) error {
	m, s, err := openService(name)
	if err != nil {
		return err
	}
	defer m.Disconnect()
	defer s.Close()
	if st, err := s.Query(); err == nil && (st.State == svc.Running || st.State == svc.StartPending) {
		return nil
	}
	err = s.Start()
	if errors.Is(err, windows.ERROR_SERVICE_ALREADY_RUNNING) {
		return nil
	}
	return err
}

// selfUpdateMain: run by the service manager as AIWorkerTunnelUpdate; a stop asked by Windows ends it between two steps
// selfUpdateMain: do trình quản lý dịch vụ chạy thành AIWorkerTunnelUpdate; yêu cầu dừng của Windows kết thúc nó giữa hai bước
func selfUpdateMain(conf string) error {
	if is, err := svc.IsWindowsService(); err != nil || !is {
		return selfUpdate(conf, nil)
	}
	logToFile(filepath.Dir(conf), "tunnel-update.log")
	return svc.Run(updateServiceName, &updateService{conf: conf})
}

type updateService struct{ conf string }

func (w *updateService) Execute(_ []string, req <-chan svc.ChangeRequest, status chan<- svc.Status) (bool, uint32) {
	status <- svc.Status{State: svc.StartPending}
	quit := make(chan struct{})
	done := make(chan error, 1)
	go func() { done <- selfUpdate(w.conf, quit) }()
	status <- svc.Status{State: svc.Running, Accepts: svc.AcceptStop | svc.AcceptShutdown}
	for {
		select {
		case c := <-req:
			switch c.Cmd {
			case svc.Interrogate:
				status <- c.CurrentStatus
			case svc.Stop, svc.Shutdown:
				status <- svc.Status{State: svc.StopPending}
				close(quit)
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
