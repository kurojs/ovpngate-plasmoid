package openvpn

import (
	"fmt"
	"strings"
)

// ClassifyLog scans OpenVPN log lines (newest first) for a known failure and
// returns a user-facing error, or nil when nothing recognisable is found.
func ClassifyLog(lines []string) error {
	for i := len(lines) - 1; i >= 0; i-- {
		line := strings.TrimSpace(lines[i])
		if line == "" {
			continue
		}
		lower := strings.ToLower(line)
		switch {
		case strings.Contains(lower, "failed to negotiate cipher"):
			return fmt.Errorf("cipher negotiation failed: allow AES-128-CBC")
		case strings.Contains(lower, "auth-failure"),
			strings.Contains(lower, "auth failure"),
			strings.Contains(lower, "auth_failed"),
			strings.Contains(lower, "authentication failed"):
			return fmt.Errorf("auth failed: use username/password vpn/vpn")
		case strings.Contains(lower, "tls error"):
			return fmt.Errorf("tls error: %s", line)
		case strings.Contains(lower, "cannot resolve"):
			return fmt.Errorf("dns error: %s", line)
		case strings.Contains(lower, "connection reset"):
			return fmt.Errorf("connection reset: %s", line)
		case strings.Contains(lower, "fatal") || strings.Contains(lower, "exiting"):
			return fmt.Errorf("openvpn: %s", line)
		}
	}
	return nil
}
