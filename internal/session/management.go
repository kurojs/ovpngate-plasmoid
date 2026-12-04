//go:build linux

package session

import (
	"bufio"
	"errors"
	"io"
	"net"
	"strconv"
	"strings"
	"time"
)

// mgmtInfo is what OpenVPN's management interface reports.
type mgmtInfo struct {
	At       int64
	Name     string
	Desc     string
	LocalIP  string
	Remote   string
	BytesIn  uint64
	BytesOut uint64
}

func dialManagement(sock string) (net.Conn, error) {
	conn, err := net.DialTimeout("unix", sock, mgmtTimeout)
	if err != nil {
		return nil, err
	}
	_ = conn.SetDeadline(time.Now().Add(mgmtTimeout))
	return conn, nil
}

func queryManagement(sock string) (*mgmtInfo, error) {
	conn, err := dialManagement(sock)
	if err != nil {
		return nil, err
	}
	defer conn.Close()
	// No "quit": OpenVPN drops the answers still queued when it sees it. We read
	// until both answers arrived (parseManagement stops there) and close ourselves.
	if _, err := io.WriteString(conn, "state\nload-stats\n"); err != nil {
		return nil, err
	}
	return parseManagement(conn)
}

func signalManagement(sock, sig string) error {
	conn, err := dialManagement(sock)
	if err != nil {
		return err
	}
	defer conn.Close()
	if _, err := io.WriteString(conn, "signal "+sig+"\n"); err != nil {
		return err
	}
	// Wait for the acknowledgement ("SUCCESS: signal SIGTERM thrown") before closing.
	sc := bufio.NewScanner(conn)
	for sc.Scan() {
		if l := sc.Text(); strings.HasPrefix(l, "SUCCESS") || strings.HasPrefix(l, "ERROR") {
			break
		}
	}
	return nil
}

// parseManagement reads the answers to "state" and "load-stats".
//
//	>INFO:OpenVPN Management Interface Version 5 -- type 'help' for more info
//	1700000000,CONNECTED,SUCCESS,10.211.1.2,203.0.113.7,443,,
//	END
//	SUCCESS: nclients=0,bytesin=1234,bytesout=5678
func parseManagement(r io.Reader) (*mgmtInfo, error) {
	info := &mgmtInfo{Name: "CONNECTING"}
	gotStats, sawEnd, statsDone := false, false, false
	sc := bufio.NewScanner(r)
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		switch {
		case line == "END":
			sawEnd = true
		case line == "" || strings.HasPrefix(line, ">"):
		case strings.HasPrefix(line, "ERROR"):
			statsDone = true // e.g. load-stats not available: state alone is still useful
		case strings.HasPrefix(line, "SUCCESS: nclients="):
			statsDone = true
			for _, kv := range strings.Split(strings.TrimPrefix(line, "SUCCESS: "), ",") {
				k, v, ok := strings.Cut(kv, "=")
				if !ok {
					continue
				}
				n, _ := strconv.ParseUint(v, 10, 64)
				switch k {
				case "bytesin":
					info.BytesIn = n
				case "bytesout":
					info.BytesOut = n
				}
			}
			gotStats = true
		default:
			f := strings.Split(line, ",")
			at, err := strconv.ParseInt(f[0], 10, 64)
			if err != nil || len(f) < 2 {
				continue
			}
			info.At, info.Name = at, f[1]
			if len(f) > 2 {
				info.Desc = f[2]
			}
			if len(f) > 3 {
				info.LocalIP = f[3]
			}
			if len(f) > 4 && f[4] != "" {
				info.Remote = f[4]
				if len(f) > 5 && f[5] != "" {
					info.Remote += ":" + f[5]
				}
			}
		}
		if sawEnd && statsDone {
			break // both answers are in
		}
	}
	if err := sc.Err(); err != nil && !(sawEnd || gotStats) {
		return nil, err
	}
	if !gotStats && info.At == 0 && !sawEnd {
		return nil, errors.New("no data from management interface")
	}
	return info, nil
}
