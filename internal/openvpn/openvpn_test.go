package openvpn

import (
	"strings"
	"testing"
)

func TestClassifyLog(t *testing.T) {
	if ClassifyLog(nil) != nil {
		t.Fatal("an empty log must not be an error")
	}
	if err := ClassifyLog([]string{"all good", "AUTH_FAILED"}); err == nil || !strings.Contains(err.Error(), "auth failed") {
		t.Fatalf("auth failure not detected: %v", err)
	}
	if err := ClassifyLog([]string{"TLS Error: key negotiation failed"}); err == nil || !strings.HasPrefix(err.Error(), "tls error") {
		t.Fatalf("tls error not detected: %v", err)
	}
}

func TestBaseArgs(t *testing.T) {
	joined := strings.Join(BaseArgs([]byte("remote 1.2.3.4 443\ncipher AES-256-CBC\n"), "/c", "/s"), " ")
	for _, want := range []string{"--config /c", "--status /s 2", "DEFAULT:AES-256-CBC", "--data-ciphers-fallback AES-256-CBC"} {
		if !strings.Contains(joined, want) {
			t.Errorf("args %q lack %q", joined, want)
		}
	}
	if fallback := strings.Join(BaseArgs([]byte("remote 1.2.3.4 443\n"), "/c", "/s"), " "); !strings.Contains(fallback, "DEFAULT:AES-128-CBC") {
		t.Errorf("fallback args %q lack the AES-128-CBC default", fallback)
	}
}

func TestSanitizeConfig(t *testing.T) {
	in := "client\nlog /tmp/x\nstatus /tmp/s 2\nauth-user-pass\nremote 1.2.3.4 443\n# keep me\n"
	out := string(SanitizeConfig([]byte(in)))
	for _, gone := range []string{"log /tmp/x", "status /tmp/s", "auth-user-pass"} {
		if strings.Contains(out, gone) {
			t.Errorf("sanitized config still has %q", gone)
		}
	}
	for _, kept := range []string{"client", "remote 1.2.3.4 443", "# keep me"} {
		if !strings.Contains(out, kept) {
			t.Errorf("sanitized config lost %q", kept)
		}
	}
}

// A relay's config is untrusted: nothing in it may run a program as root.
func TestSanitizeConfigDropsUnsafeDirectives(t *testing.T) {
	hostile := []string{
		"script-security 2",
		"up /tmp/pwn.sh",
		"down /tmp/pwn.sh",
		"route-up /tmp/pwn.sh",
		"plugin /tmp/evil.so",
		"engine /tmp/evil.so",
		"pkcs11-providers /tmp/evil.so",
		"tls-verify /tmp/pwn.sh",
		"auth-user-pass-verify /tmp/pwn.sh via-env",
		"client-connect /tmp/pwn.sh",
		"iproute /tmp/pwn.sh",
		"config /etc/shadow",
		"chroot /tmp",
		"cd /",
		"tls-export-cert /etc",
		"management 127.0.0.1 7505",
		"management-client-user root",
		// OpenVPN's parser also accepts these spellings
		"--up /tmp/pwn.sh",
		"--script-security 2",
		`"up" /tmp/pwn.sh`,
		"UP /tmp/pwn.sh",
		"\tup\t/tmp/pwn.sh",
		"providers /tmp/evil",
	}
	cfg := "client\nremote 1.2.3.4 443\n" + strings.Join(hostile, "\n") + "\nproto udp\n"
	out := string(SanitizeConfig([]byte(cfg)))
	for _, h := range hostile {
		if strings.Contains(out, strings.TrimSpace(h)) {
			t.Errorf("hostile directive survived: %q", h)
		}
	}
	for _, kept := range []string{"client", "remote 1.2.3.4 443", "proto udp"} {
		if !strings.Contains(out, kept) {
			t.Errorf("sanitizing lost %q", kept)
		}
	}
}

func TestSanitizeConfigProvidersAllowlist(t *testing.T) {
	out := string(SanitizeConfig([]byte("providers legacy default\n")))
	if !strings.Contains(out, "providers legacy default") {
		t.Errorf("the OpenSSL legacy provider is needed for old ciphers and must be kept: %q", out)
	}
}

// Certificates are data, whatever their lines look like.
func TestSanitizeConfigKeepsDataBlocks(t *testing.T) {
	cfg := "<ca>\n-----BEGIN CERTIFICATE-----\nup\nlog\nMIIB\n-----END CERTIFICATE-----\n</ca>\nup /tmp/pwn.sh\n"
	out := string(SanitizeConfig([]byte(cfg)))
	if !strings.Contains(out, "-----BEGIN CERTIFICATE-----\nup\nlog\nMIIB") {
		t.Errorf("certificate content was altered: %q", out)
	}
	if strings.Contains(out, "/tmp/pwn.sh") {
		t.Errorf("a directive after the block survived: %q", out)
	}
}

func TestBaseArgsNeutraliseScriptSecurity(t *testing.T) {
	args := BaseArgs([]byte("remote 1.2.3.4 443\n"), "/c", "/s")
	cfgAt, secAt := -1, -1
	for i, a := range args {
		if a == "--config" {
			cfgAt = i
		}
		if a == "--script-security" {
			secAt = i
			if args[i+1] != "1" {
				t.Fatalf("script-security must be 1, got %s", args[i+1])
			}
		}
	}
	if secAt < 0 || secAt < cfgAt {
		t.Fatalf("--script-security must come after --config so it wins: %v", args)
	}
}
