//go:build linux

package openvpn

import (
	"os/exec"
	"strings"
)

// FindTunnelIP returns the IPv4 address of the first tun/tap interface, which
// is how a tunnel started outside the widget is noticed.
func FindTunnelIP() (string, bool) {
	out, err := exec.Command("ip", "-o", "-4", "addr", "show").Output()
	if err != nil {
		return "", false
	}
	for _, line := range strings.Split(string(out), "\n") {
		fields := strings.Fields(line)
		if len(fields) < 4 {
			continue
		}
		iface := fields[1]
		if strings.HasPrefix(iface, "tun") || strings.HasPrefix(iface, "tap") {
			return strings.Split(fields[3], "/")[0], true
		}
	}
	return "", false
}
