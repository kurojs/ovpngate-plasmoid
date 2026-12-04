// Package openvpn holds the pieces of OpenVPN handling that do not depend on
// how the process is launched: checking the binary, preparing the config
// VPN Gate hands out, building the command line and reading failures from the log.
package openvpn

import (
	"fmt"
	"os/exec"
	"strings"
)

// CheckInstalled reports a friendly error when the openvpn binary is missing.
func CheckInstalled() error {
	if _, err := exec.LookPath("openvpn"); err != nil {
		return fmt.Errorf("openvpn not found: install it first (e.g. 'sudo pacman -S openvpn')")
	}
	return nil
}

// BaseArgs returns the OpenVPN arguments for a relay config: the config file,
// verbosity, a status file and the data cipher detected in the config (VPN Gate
// relays still use legacy ciphers such as AES-128-CBC).
func BaseArgs(ovpnConfig []byte, configPath, statusPath string) []string {
	args := []string{
		"--config", configPath,
		"--verb", "4",
		"--status", statusPath, "2",
	}
	if c := extractCipher(ovpnConfig); c != "" {
		return append(args,
			"--data-ciphers", "DEFAULT:"+c,
			"--data-ciphers-fallback", c,
		)
	}
	return append(args,
		"--data-ciphers", "DEFAULT:AES-128-CBC",
		"--data-ciphers-fallback", "AES-128-CBC",
	)
}

// NeedsAuth reports whether the config asks for a username and password.
func NeedsAuth(ovpnConfig []byte) bool {
	return strings.Contains(string(ovpnConfig), "auth-user-pass")
}

func extractCipher(ovpnConfig []byte) string {
	for _, line := range strings.Split(string(ovpnConfig), "\n") {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, ";") {
			continue
		}
		fields := strings.Fields(line)
		if len(fields) >= 2 && strings.EqualFold(fields[0], "cipher") {
			return fields[1]
		}
	}
	return ""
}

// SanitizeConfig drops the directives the caller sets itself (logging, pid,
// status, management, daemon mode, credentials) so they cannot conflict.
func SanitizeConfig(raw []byte) []byte {
	lines := strings.Split(string(raw), "\n")
	out := make([]string, 0, len(lines))
	skipKeys := map[string]struct{}{
		"log":            {},
		"log-append":     {},
		"status":         {},
		"daemon":         {},
		"writepid":       {},
		"verb":           {},
		"persist-key":    {},
		"syslog":         {},
		"management":     {},
		"auth-user-pass": {},
	}

	for _, line := range lines {
		trimmed := strings.TrimSpace(line)
		if trimmed == "" || strings.HasPrefix(trimmed, "#") || strings.HasPrefix(trimmed, ";") {
			out = append(out, line)
			continue
		}
		fields := strings.Fields(trimmed)
		if len(fields) == 0 {
			continue
		}
		if _, skip := skipKeys[strings.ToLower(fields[0])]; skip {
			continue
		}
		out = append(out, line)
	}
	return []byte(strings.Join(out, "\n"))
}
