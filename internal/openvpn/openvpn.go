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
		args = append(args,
			"--data-ciphers", "DEFAULT:"+c,
			"--data-ciphers-fallback", c,
		)
	} else {
		args = append(args,
			"--data-ciphers", "DEFAULT:AES-128-CBC",
			"--data-ciphers-fallback", "AES-128-CBC",
		)
	}
	// Last on purpose: an option given after --config wins over the file. The
	// config comes from a volunteer's server, so it must never be allowed to
	// raise this and run scripts as root. Level 1 only allows OpenVPN's own
	// calls to ip/ifconfig/route, which is all a tunnel needs.
	return append(args, "--script-security", "1")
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

// directives the caller manages itself, so the config must not set them.
var managedDirectives = []string{
	"log", "log-append", "status", "daemon", "writepid", "verb", "persist-key",
	"syslog", "auth-user-pass",
}

// directives that make a root OpenVPN run programs, load code or touch the
// file system. A relay's config is untrusted input (anyone can run a VPN Gate
// relay), so none of these may reach OpenVPN.
var unsafeDirectives = []string{
	// run commands
	"script-security", "up", "down", "up-restart", "up-delay", "down-pre",
	"route-up", "route-pre-down", "ipchange", "tls-verify", "auth-user-pass-verify",
	"client-connect", "client-disconnect", "learn-address", "iproute",
	// load shared libraries
	"plugin", "engine", "pkcs11-providers",
	// file system and process environment
	"cd", "chroot", "tmp-dir", "tls-export-cert", "config", "user", "group", "setcon",
}

var skipDirective = func() map[string]struct{} {
	m := map[string]struct{}{}
	for _, k := range managedDirectives {
		m[k] = struct{}{}
	}
	for _, k := range unsafeDirectives {
		m[k] = struct{}{}
	}
	return m
}()

// inline blocks whose content is data (certificates, keys), not directives.
var dataBlocks = map[string]struct{}{
	"ca": {}, "cert": {}, "key": {}, "dh": {}, "extra-certs": {}, "crl-verify": {},
	"tls-auth": {}, "tls-crypt": {}, "tls-crypt-v2": {}, "secret": {}, "pkcs12": {},
	"peer-fingerprint": {},
}

// providers is allowed only for the OpenSSL providers that ship with it; a
// provider name can otherwise point at code to load.
var safeProviders = map[string]struct{}{"default": {}, "legacy": {}, "base": {}, "fips": {}}

// directiveName returns the option a config line sets, the way OpenVPN reads
// it: an optional leading "--" and optional quotes are accepted by its parser.
func directiveName(field string) string {
	field = strings.Trim(field, "\"'")
	field = strings.TrimLeft(field, "-")
	return strings.ToLower(field)
}

// SanitizeConfig removes the directives the caller sets itself and the ones
// that are unsafe in an untrusted config (see unsafeDirectives).
func SanitizeConfig(raw []byte) []byte {
	lines := strings.Split(string(raw), "\n")
	out := make([]string, 0, len(lines))
	block := "" // data block we are inside, e.g. "ca"

	for _, line := range lines {
		trimmed := strings.TrimSpace(line)

		if block != "" {
			out = append(out, line)
			if strings.EqualFold(trimmed, "</"+block+">") {
				block = ""
			}
			continue
		}
		if trimmed == "" || strings.HasPrefix(trimmed, "#") || strings.HasPrefix(trimmed, ";") {
			out = append(out, line)
			continue
		}
		if strings.HasPrefix(trimmed, "<") && strings.HasSuffix(trimmed, ">") && !strings.HasPrefix(trimmed, "</") {
			tag := strings.ToLower(strings.Trim(trimmed, "<>"))
			if _, isData := dataBlocks[tag]; isData {
				block = tag
				out = append(out, line)
				continue
			}
		}

		fields := strings.Fields(trimmed)
		name := directiveName(fields[0])
		if _, skip := skipDirective[name]; skip || strings.HasPrefix(name, "management") {
			continue
		}
		if name == "providers" {
			ok := len(fields) > 1
			for _, f := range fields[1:] {
				if _, safe := safeProviders[strings.ToLower(strings.Trim(f, "\"'"))]; !safe {
					ok = false
				}
			}
			if !ok {
				continue
			}
		}
		out = append(out, line)
	}
	return []byte(strings.Join(out, "\n"))
}
