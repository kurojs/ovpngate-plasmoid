//go:build linux

package session

import (
	"bufio"
	"io"
	"net"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// writeSession lays out a fake session directory (no OpenVPN involved).
func writeSession(t *testing.T, meta sessionMeta, exit, logText string) sessionPaths {
	t.Helper()
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())
	p := pathsFor(sessionDirPath())
	if err := os.MkdirAll(p.dir, 0700); err != nil {
		t.Fatal(err)
	}
	if err := saveMeta(p, &meta); err != nil {
		t.Fatal(err)
	}
	if exit != "" {
		if err := os.WriteFile(p.exit, []byte(exit+"\n"), 0600); err != nil {
			t.Fatal(err)
		}
	}
	if logText != "" {
		if err := os.WriteFile(p.log, []byte(logText), 0600); err != nil {
			t.Fatal(err)
		}
	}
	return p
}

func TestStatusWaitingForAuthorization(t *testing.T) {
	// The launcher (this very process) is alive and left no exit code: pkexec is
	// still showing its dialog.
	writeSession(t, sessionMeta{LauncherPID: os.Getpid()}, "", "")
	if st := CurrentStatus(); st.State != StateAuthorizing {
		t.Fatalf("state = %q, want %q", st.State, StateAuthorizing)
	}
}

func TestStatusFinalisesFinishedSessions(t *testing.T) {
	cases := []struct {
		name      string
		meta      sessionMeta
		exit, log string
		state     string
		errPart   string
	}{
		{"dialog dismissed", sessionMeta{}, "126", "", StateError, "dismissed"},
		{"not authorized", sessionMeta{}, "127", "", StateError, "authorization failed"},
		{"auth failure in log", sessionMeta{}, "1", "AUTH: Received control message: AUTH_FAILED\n", StateError, "auth failed"},
		{"plain exit code", sessionMeta{}, "1", "some last line\n", StateError, "some last line"},
		{"user disconnected", sessionMeta{Stopping: true}, "0", "", StateDisconnected, ""},
		{"server closed cleanly", sessionMeta{}, "0", "", StateDisconnected, ""},
		{"timed out by us", sessionMeta{Stopping: true, FailReason: "timeout: tunnel did not come up"}, "0", "", StateError, "timeout"},
		{"launcher vanished", sessionMeta{LauncherPID: 999999999}, "", "", StateError, "exited with code -1"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			p := writeSession(t, tc.meta, tc.exit, tc.log)
			st := CurrentStatus()
			if st.State != tc.state {
				t.Fatalf("state = %q, want %q (error %q)", st.State, tc.state, st.Error)
			}
			if !strings.Contains(st.Error, tc.errPart) {
				t.Fatalf("error = %q, want it to contain %q", st.Error, tc.errPart)
			}
			if _, err := os.Stat(p.dir); !os.IsNotExist(err) {
				t.Fatal("a finished session must be cleaned up")
			}
		})
	}
}

func TestLogTailSkipsManagementNoise(t *testing.T) {
	writeSession(t, sessionMeta{}, "", "real line one\nMANAGEMENT: CMD 'state'\nreal line two\nMANAGEMENT: Client disconnected\n")
	got := LogTail(5)
	if len(got) != 2 || got[0] != "real line one" || got[1] != "real line two" {
		t.Fatalf("LogTail = %q", got)
	}
}

func TestParseManagementConnected(t *testing.T) {
	in := ">INFO:OpenVPN Management Interface Version 5 -- type 'help' for more info\n" +
		"1700000000,CONNECTED,SUCCESS,10.211.1.2,203.0.113.7,443,,\n" +
		"END\n" +
		"SUCCESS: nclients=0,bytesin=1234,bytesout=5678\n"
	info, err := parseManagement(strings.NewReader(in))
	if err != nil {
		t.Fatal(err)
	}
	if info.Name != "CONNECTED" || info.At != 1700000000 {
		t.Fatalf("state = %q at %d", info.Name, info.At)
	}
	if info.LocalIP != "10.211.1.2" || info.Remote != "203.0.113.7:443" {
		t.Fatalf("ip=%q remote=%q", info.LocalIP, info.Remote)
	}
	if info.BytesIn != 1234 || info.BytesOut != 5678 {
		t.Fatalf("bytes in=%d out=%d", info.BytesIn, info.BytesOut)
	}
}

func TestParseManagementNoStateYet(t *testing.T) {
	// Right after launch OpenVPN has no state history: only END and the counters.
	in := ">INFO:hello\nEND\nSUCCESS: nclients=0,bytesin=0,bytesout=0\n"
	info, err := parseManagement(strings.NewReader(in))
	if err != nil {
		t.Fatal(err)
	}
	if info.Name != "CONNECTING" {
		t.Fatalf("state = %q, want CONNECTING", info.Name)
	}
}

func TestParseManagementGarbage(t *testing.T) {
	if _, err := parseManagement(strings.NewReader("")); err == nil {
		t.Fatal("expected an error for an empty answer")
	}
	if _, err := parseManagement(strings.NewReader("ERROR: unknown command\n")); err == nil {
		t.Fatal("expected an error for ERROR replies")
	}
}

func TestStateFromOpenVPN(t *testing.T) {
	cases := map[string]string{
		"CONNECTED":    StateConnected,
		"EXITING":      StateDisconnecting,
		"WAIT":         StateConnecting,
		"AUTH":         StateConnecting,
		"GET_CONFIG":   StateConnecting,
		"RECONNECTING": StateConnecting,
	}
	for in, want := range cases {
		if got := stateFromOpenVPN(in); got != want {
			t.Errorf("stateFromOpenVPN(%q) = %q, want %q", in, got, want)
		}
	}
}

// fakeOpenVPN mimics the management interface quirk that bit us: after "quit"
// the connection is closed WITHOUT flushing the answers still queued.
func fakeOpenVPN(t *testing.T) string {
	t.Helper()
	sock := filepath.Join(t.TempDir(), "m.sock")
	ln, err := net.Listen("unix", sock)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { ln.Close() })
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go func(c net.Conn) {
				defer c.Close()
				_, _ = io.WriteString(c, ">INFO:OpenVPN Management Interface Version 7 -- type 'help' for more info\r\n")
				sc := bufio.NewScanner(c)
				for sc.Scan() {
					switch sc.Text() {
					case "state":
						_, _ = io.WriteString(c, "1700000000,CONNECTED,SUCCESS,10.8.0.2,203.0.113.7,443,192.168.0.15,35258\r\nEND\r\n")
					case "load-stats":
						_, _ = io.WriteString(c, "SUCCESS: nclients=0,bytesin=3763902,bytesout=706746\r\n")
					case "signal SIGTERM":
						_, _ = io.WriteString(c, "SUCCESS: signal SIGTERM thrown\r\n")
					case "quit":
						return // drops whatever was not read yet
					}
				}
			}(c)
		}
	}()
	return sock
}

func TestQueryManagementAgainstQuittyServer(t *testing.T) {
	info, err := queryManagement(fakeOpenVPN(t))
	if err != nil {
		t.Fatal(err)
	}
	if info.Name != "CONNECTED" || info.LocalIP != "10.8.0.2" || info.BytesIn != 3763902 || info.BytesOut != 706746 {
		t.Fatalf("unexpected info: %+v", info)
	}
}

func TestSignalManagement(t *testing.T) {
	if err := signalManagement(fakeOpenVPN(t), "SIGTERM"); err != nil {
		t.Fatal(err)
	}
}

func TestParseManagementWithoutLoadStats(t *testing.T) {
	// Builds without load-stats answer ERROR; the state alone must still count.
	in := "1700000000,CONNECTED,SUCCESS,10.8.0.2,203.0.113.7,443,,\nEND\nERROR: unknown command\n"
	info, err := parseManagement(strings.NewReader(in))
	if err != nil || info.Name != "CONNECTED" {
		t.Fatalf("info=%+v err=%v", info, err)
	}
}

func TestCapLog(t *testing.T) {
	p := writeSession(t, sessionMeta{}, "", strings.Repeat("x", 2048))
	capLog(p.log, 4096)
	if fi, _ := os.Stat(p.log); fi.Size() != 2048 {
		t.Fatalf("a log under the cap must be kept, size = %d", fi.Size())
	}
	capLog(p.log, 1024)
	if fi, _ := os.Stat(p.log); fi.Size() != 0 {
		t.Fatalf("a log over the cap must be emptied, size = %d", fi.Size())
	}
}
