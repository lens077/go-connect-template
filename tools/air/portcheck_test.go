package main

import (
	"fmt"
	"net"
	"os"
	"path/filepath"
	"testing"
)

func TestDevelopmentPortPreflight(t *testing.T) {
	file := filepath.Join(t.TempDir(), "dev.yml")
	write := func(config string) {
		t.Helper()
		if err := os.WriteFile(file, []byte(config), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	write(fmt.Sprintf("server:\n  addr: %q\n", listener.Addr().String()))
	if check(file) == nil {
		t.Fatal("occupied port was accepted")
	}
	addr := listener.Addr().String()
	if err := listener.Close(); err != nil {
		t.Fatal(err)
	}
	if err := check(file); err != nil {
		t.Fatalf("available address %s refused: %v", addr, err)
	}
	for _, invalid := range []string{"server: [", "server:\n  addr: '127.0.0.1:0'\n", "server:\n  addr: missing-port\n"} {
		write(invalid)
		if check(file) == nil {
			t.Fatalf("invalid config accepted: %q", invalid)
		}
	}
}
