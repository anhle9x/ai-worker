//go:build !windows

package main

func serveMain(conf string) error { return serve(conf) }
