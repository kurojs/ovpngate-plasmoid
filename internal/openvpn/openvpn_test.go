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
