// Package servercache stores the last VPN Gate server list on disk so
// front ends that run as short-lived processes (the Plasma widget backend)
// don't download ~1 MB on every call and can connect to a server picked from
// an earlier listing.
package servercache

import (
	"encoding/json"
	"os"
	"path/filepath"
	"time"

	"github.com/kurojs/ovpngate-plasmoid/internal/vpngate"
)

type Cache struct {
	FetchedAt int64            `json:"fetchedAt"`
	Servers   []vpngate.Server `json:"servers"`
}

func DefaultPath() (string, error) {
	dir, err := os.UserCacheDir()
	if err != nil {
		return "", err
	}
	dir = filepath.Join(dir, "ovpngate")
	if err := os.MkdirAll(dir, 0700); err != nil {
		return "", err
	}
	return filepath.Join(dir, "servers.json"), nil
}

// Load returns the cache, or (nil, nil) when there is none yet.
func Load(path string) (*Cache, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		if os.IsNotExist(err) {
			return nil, nil
		}
		return nil, err
	}
	var c Cache
	if err := json.Unmarshal(data, &c); err != nil {
		return nil, err
	}
	return &c, nil
}

// Save writes the list atomically (the file embeds OpenVPN configs, so 0600).
func Save(path string, servers []vpngate.Server) (*Cache, error) {
	c := &Cache{FetchedAt: time.Now().Unix(), Servers: servers}
	data, err := json.Marshal(c)
	if err != nil {
		return nil, err
	}
	tmp := path + ".tmp"
	if err := os.WriteFile(tmp, data, 0600); err != nil {
		return nil, err
	}
	return c, os.Rename(tmp, path)
}

func (c *Cache) Fresh(ttl time.Duration) bool {
	return c != nil && time.Since(time.Unix(c.FetchedAt, 0)) < ttl
}

func (c *Cache) Find(ip string) (vpngate.Server, bool) {
	if c == nil {
		return vpngate.Server{}, false
	}
	for _, s := range c.Servers {
		if s.IP == ip {
			return s, true
		}
	}
	return vpngate.Server{}, false
}
