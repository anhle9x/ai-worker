//go:build !linux

package device

import (
	"aiworker/tunnel/internal/core/conn"
	"aiworker/tunnel/internal/core/rwcancel"
)

func (device *Device) startRouteListener(_ conn.Bind) (*rwcancel.RWCancel, error) {
	return nil, nil
}
