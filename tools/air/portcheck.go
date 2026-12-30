// Local development preflight. Read only the configured listen address.
package main

import (
	"fmt"
	"net"
	"os"
	"strconv"

	"gopkg.in/yaml.v3"
)

func check(path string) error {
	body, err := os.ReadFile(path)
	if err != nil {
		return fmt.Errorf("cannot read development configuration")
	}
	var config struct {
		Server struct {
			Addr string `yaml:"addr"`
		} `yaml:"server"`
	}
	if yaml.Unmarshal(body, &config) != nil {
		return fmt.Errorf("invalid development configuration")
	}
	_, port, err := net.SplitHostPort(config.Server.Addr)
	if err != nil {
		return fmt.Errorf("server.addr must contain an explicit TCP port")
	}
	n, err := strconv.Atoi(port)
	if err != nil || n <= 0 || n > 65535 {
		return fmt.Errorf("invalid development TCP port")
	}
	l, err := net.Listen("tcp", config.Server.Addr)
	if err != nil {
		return fmt.Errorf("development address cannot be bound (check for port conflict): %w", err)
	}
	return l.Close()
}

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: portcheck FILE")
		os.Exit(2)
	}
	if err := check(os.Args[1]); err != nil {
		fmt.Fprintln(os.Stderr, "air:", err)
		os.Exit(1)
	}
}
