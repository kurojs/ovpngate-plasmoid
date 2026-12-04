//go:build linux

// Package session runs one OpenVPN connection for a front end that has no
// terminal (the Plasma widget). The session lives on disk, so separate
// short-lived processes can start, query and stop it:
//
//   - OpenVPN is started through pkexec (graphical polkit prompt) instead of sudo.
//   - OpenVPN exposes a management socket owned by the current user, which gives
//     live state and traffic counters, and lets the user disconnect without a
//     second password prompt.
//   - Everything else (config, auth, log, pid, launcher exit code) lives in
//     $XDG_RUNTIME_DIR/ovpngate, which only the user can read.
package session

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"os/user"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/kurojs/ovpngate-plasmoid/internal/openvpn"
)

// Connection states reported by CurrentStatus.
const (
	StateDisconnected  = "disconnected"
	StateAuthorizing   = "authorizing" // waiting for the polkit dialog / OpenVPN to start
	StateConnecting    = "connecting"
	StateConnected     = "connected"
	StateDisconnecting = "disconnecting"
	StateError         = "error"
)

const (
	connectTimeout = 60 * time.Second // from OpenVPN coming up until the tunnel is up
	maxLogBytes    = 1 << 20          // OpenVPN logs every status poll; keep a long session's log bounded
	mgmtTimeout    = 2 * time.Second
)

// ErrActive is returned by StartSession when a tunnel is already up or starting.
var ErrActive = errors.New("a VPN connection is already active")

// Target identifies the relay a session connects to.
type Target struct {
	Hostname     string `json:"hostname"`
	IP           string `json:"ip"`
	CountryShort string `json:"countryShort"`
	CountryLong  string `json:"countryLong"`
}

// Status is a snapshot of the connection, ready to be serialised as JSON.
type Status struct {
	State      string  `json:"state"`
	Detail     string  `json:"detail,omitempty"` // raw OpenVPN state (WAIT, AUTH, ...)
	Error      string  `json:"error,omitempty"`
	External   bool    `json:"external,omitempty"` // a tunnel exists that this backend did not start
	Server     *Target `json:"server,omitempty"`
	LocalIP    string  `json:"ip,omitempty"`
	Remote     string  `json:"remote,omitempty"`
	Since      int64   `json:"since,omitempty"` // unix time the tunnel came up
	LaunchedAt int64   `json:"launchedAt,omitempty"`
	BytesIn    uint64  `json:"bytesIn"`
	BytesOut   uint64  `json:"bytesOut"`
}

type sessionMeta struct {
	Target
	LaunchedAt  int64  `json:"launchedAt"`
	LauncherPID int    `json:"launcherPid"`
	UpSince     int64  `json:"upSince,omitempty"` // first time the management socket answered
	Stopping    bool   `json:"stopping,omitempty"`
	FailReason  string `json:"failReason,omitempty"`
}

type sessionPaths struct {
	dir, meta, config, auth, log, pid, status, sock, exit string
}

func sessionDirPath() string {
	if rt := os.Getenv("XDG_RUNTIME_DIR"); rt != "" {
		return filepath.Join(rt, "ovpngate")
	}
	return filepath.Join(os.TempDir(), fmt.Sprintf("ovpngate-%d", os.Getuid()))
}

func pathsFor(dir string) sessionPaths {
	return sessionPaths{
		dir:    dir,
		meta:   filepath.Join(dir, "session.json"),
		config: filepath.Join(dir, "config.ovpn"),
		auth:   filepath.Join(dir, "openvpn.auth"),
		log:    filepath.Join(dir, "openvpn.log"),
		pid:    filepath.Join(dir, "openvpn.pid"),
		status: filepath.Join(dir, "openvpn.status"),
		sock:   filepath.Join(dir, "mgmt.sock"),
		exit:   filepath.Join(dir, "launcher.exit"),
	}
}

func loadMeta(p sessionPaths) *sessionMeta {
	data, err := os.ReadFile(p.meta)
	if err != nil {
		return nil
	}
	var m sessionMeta
	if json.Unmarshal(data, &m) != nil {
		return nil
	}
	return &m
}

func saveMeta(p sessionPaths, m *sessionMeta) error {
	data, err := json.Marshal(m)
	if err != nil {
		return err
	}
	tmp := p.meta + ".tmp"
	if err := os.WriteFile(tmp, data, 0600); err != nil {
		return err
	}
	return os.Rename(tmp, p.meta)
}

// StartSession launches OpenVPN for the target and returns immediately. The
// polkit prompt and the tunnel coming up are observed through CurrentStatus.
func StartSession(t Target, ovpnConfig []byte) error {
	if err := openvpn.CheckInstalled(); err != nil {
		return err
	}
	openvpnPath, err := exec.LookPath("openvpn")
	if err != nil {
		return err
	}

	var elevate []string
	if os.Getuid() != 0 {
		pk, err := exec.LookPath("pkexec")
		if err != nil {
			return errors.New("pkexec not found: install polkit to authorize OpenVPN graphically")
		}
		elevate = []string{pk}
	}

	if st := CurrentStatus(); st.State != StateDisconnected && st.State != StateError {
		return ErrActive
	}

	cur, err := user.Current()
	if err != nil || cur.Username == "" {
		return fmt.Errorf("cannot determine current user: %v", err)
	}

	p := pathsFor(sessionDirPath())
	_ = os.RemoveAll(p.dir)
	if err := os.MkdirAll(p.dir, 0700); err != nil {
		return fmt.Errorf("cannot create session directory: %w", err)
	}

	if err := os.WriteFile(p.config, openvpn.SanitizeConfig(ovpnConfig), 0600); err != nil {
		return fmt.Errorf("failed to write OVPN config: %w", err)
	}
	args := openvpn.BaseArgs(ovpnConfig, p.config, p.status)
	if openvpn.NeedsAuth(ovpnConfig) {
		if err := os.WriteFile(p.auth, []byte("vpn\nvpn\n"), 0600); err != nil {
			return fmt.Errorf("failed to write auth file: %w", err)
		}
		args = append(args, "--auth-user-pass", p.auth)
	}
	args = append(args,
		// verb 3: at verb 4 every status poll would log three MANAGEMENT lines.
		"--verb", "3",
		"--management", p.sock, "unix",
		"--management-client-user", cur.Username,
		"--writepid", p.pid,
	)

	logFile, err := os.OpenFile(p.log, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0600)
	if err != nil {
		return fmt.Errorf("failed to open log file: %w", err)
	}
	defer logFile.Close()

	// The shell records the exit code of pkexec/openvpn so a later, separate
	// process can tell "authorization dismissed" from "OpenVPN failed".
	shArgs := []string{"-c", `"$@"; echo $? > "$0"`, p.exit}
	shArgs = append(shArgs, elevate...)
	shArgs = append(shArgs, openvpnPath)
	shArgs = append(shArgs, args...)

	cmd := exec.Command("sh", shArgs...)
	cmd.Stdout = logFile
	cmd.Stderr = logFile
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	if err := cmd.Start(); err != nil {
		_ = os.RemoveAll(p.dir)
		return fmt.Errorf("failed to start OpenVPN: %w", err)
	}

	meta := &sessionMeta{Target: t, LaunchedAt: time.Now().Unix(), LauncherPID: cmd.Process.Pid}
	if err := saveMeta(p, meta); err != nil {
		return fmt.Errorf("failed to save session: %w", err)
	}
	_ = cmd.Process.Release()
	return nil
}

// StopSession asks the running session to terminate. The cleanup happens in
// CurrentStatus once the OpenVPN process is gone.
func StopSession() error {
	p := pathsFor(sessionDirPath())
	meta := loadMeta(p)
	if meta == nil {
		if _, ok := openvpn.FindTunnelIP(); ok {
			return errors.New("the active tunnel was not started by the widget (disconnect it from where it was started)")
		}
		return nil
	}
	meta.Stopping = true
	if err := saveMeta(p, meta); err != nil {
		return err
	}
	// Not an error if the socket is not up yet: CurrentStatus signals it as
	// soon as OpenVPN appears.
	_ = signalManagement(p.sock, "SIGTERM")
	return nil
}

// CurrentStatus inspects the session on disk and OpenVPN's management socket.
// It also finalises sessions: once OpenVPN has exited the session files are
// removed, and the failure (if any) is reported exactly once.
func CurrentStatus() Status {
	p := pathsFor(sessionDirPath())
	meta := loadMeta(p)
	if meta == nil {
		if ip, ok := openvpn.FindTunnelIP(); ok {
			return Status{State: StateConnected, External: true, LocalIP: ip}
		}
		return Status{State: StateDisconnected}
	}

	st := Status{Server: &meta.Target, LaunchedAt: meta.LaunchedAt}

	if info, err := queryManagement(p.sock); err == nil {
		if meta.UpSince == 0 {
			meta.UpSince = time.Now().Unix()
			_ = saveMeta(p, meta)
		}
		capLog(p.log, maxLogBytes)
		st.Detail = info.Name
		st.LocalIP = info.LocalIP
		st.Remote = info.Remote
		st.BytesIn, st.BytesOut = info.BytesIn, info.BytesOut

		if meta.Stopping {
			_ = signalManagement(p.sock, "SIGTERM")
			st.State = StateDisconnecting
			return st
		}
		st.State = stateFromOpenVPN(info.Name)
		switch st.State {
		case StateConnected:
			st.Since = info.At
		case StateConnecting:
			if reason := fatalLogReason(p.log); reason != "" {
				failSession(p, meta, reason)
				st.State = StateDisconnecting
			} else if time.Since(time.Unix(meta.UpSince, 0)) > connectTimeout {
				failSession(p, meta, "timeout: tunnel did not come up within "+connectTimeout.String()+lastLogSuffix(p.log))
				st.State = StateDisconnecting
			}
		}
		return st
	}

	code, exited := launcherExit(p, meta)
	if !exited {
		// pkexec is waiting for the user, or OpenVPN is still starting.
		st.State = StateAuthorizing
		if meta.Stopping {
			st.State = StateDisconnecting
		}
		return st
	}

	// Read the log before the cleanup removes it: it explains the failure.
	logLines := readLines(p.log)
	_ = os.RemoveAll(p.dir)
	switch {
	case meta.FailReason != "":
		st.State, st.Error = StateError, meta.FailReason
	case meta.Stopping || code == 0:
		st.State = StateDisconnected
	case code == 126:
		st.State, st.Error = StateError, "authorization dismissed"
	case code == 127:
		st.State, st.Error = StateError, "authorization failed (not allowed to run OpenVPN as administrator)"
	default:
		st.State = StateError
		if err := openvpn.ClassifyLog(logLines); err != nil {
			st.Error = err.Error()
		} else if last := lastNonEmpty(logLines); last != "" {
			st.Error = fmt.Sprintf("openvpn exited with code %d: %s", code, last)
		} else {
			st.Error = fmt.Sprintf("openvpn exited with code %d", code)
		}
	}
	return st
}

// capLog empties the log once it grows past max. OpenVPN appends through a
// descriptor opened with O_APPEND, so truncating the file is safe.
func capLog(path string, max int64) {
	if fi, err := os.Stat(path); err == nil && fi.Size() > max {
		_ = os.Truncate(path, 0)
	}
}

func failSession(p sessionPaths, meta *sessionMeta, reason string) {
	meta.FailReason = reason
	meta.Stopping = true
	_ = saveMeta(p, meta)
	_ = signalManagement(p.sock, "SIGTERM")
}

func stateFromOpenVPN(name string) string {
	switch name {
	case "CONNECTED":
		return StateConnected
	case "EXITING":
		return StateDisconnecting
	default: // CONNECTING, WAIT, AUTH, GET_CONFIG, ASSIGN_IP, ADD_ROUTES, RECONNECTING...
		return StateConnecting
	}
}

// fatalLogReason returns a reason for the failures that retrying cannot fix.
// TLS and connection-reset errors are left to the connect timeout, because
// OpenVPN retries them on its own and public relays are flaky.
func fatalLogReason(logPath string) string {
	err := openvpn.ClassifyLog(readLines(logPath))
	if err == nil {
		return ""
	}
	msg := err.Error()
	if strings.HasPrefix(msg, "tls error") || strings.HasPrefix(msg, "connection reset") {
		return ""
	}
	return msg
}

func lastLogSuffix(logPath string) string {
	if l := lastNonEmpty(readLines(logPath)); l != "" {
		return " (last log: " + l + ")"
	}
	return ""
}

// usefulLine reports whether a log line is worth showing to the user: blank
// lines and our own management polling are not.
func usefulLine(l string) bool {
	return l != "" && !strings.Contains(l, "MANAGEMENT:")
}

func lastNonEmpty(lines []string) string {
	for i := len(lines) - 1; i >= 0; i-- {
		if l := strings.TrimSpace(lines[i]); usefulLine(l) {
			return l
		}
	}
	return ""
}

func readLines(path string) []string {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil
	}
	return strings.Split(strings.ReplaceAll(string(data), "\x00", "\n"), "\n")
}

// LogTail returns the last n non-empty lines of the session's OpenVPN log.
func LogTail(n int) []string {
	lines := readLines(pathsFor(sessionDirPath()).log)
	var out []string
	for i := len(lines) - 1; i >= 0 && len(out) < n; i-- {
		if l := strings.TrimSpace(lines[i]); usefulLine(l) {
			out = append([]string{l}, out...)
		}
	}
	return out
}

// launcherExit reports the exit code of the shell that wraps pkexec/OpenVPN.
func launcherExit(p sessionPaths, meta *sessionMeta) (int, bool) {
	if data, err := os.ReadFile(p.exit); err == nil {
		if code, err := strconv.Atoi(strings.TrimSpace(string(data))); err == nil {
			return code, true
		}
	}
	// The wrapper died without leaving an exit code (e.g. it was killed).
	if meta.LauncherPID > 0 {
		if _, err := os.Stat("/proc/" + strconv.Itoa(meta.LauncherPID)); err != nil {
			return -1, true
		}
	}
	return 0, false
}
