//go:build linux

// ovpngate-ctl is the backend of the ovpngate Plasma widget. The widget calls
// it for everything that is not drawing: it lists the VPN Gate relays, starts
// and stops OpenVPN and reports the connection state. Every call prints one
// JSON document.
//
//	ovpngate-ctl servers [--refresh|--cached]
//	ovpngate-ctl status
//	ovpngate-ctl connect <ip>
//	ovpngate-ctl disconnect
//	ovpngate-ctl fav add|remove <ip>
package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"sort"
	"time"

	"github.com/kurojs/ovpngate-plasmoid/internal/favstore"
	"github.com/kurojs/ovpngate-plasmoid/internal/servercache"
	"github.com/kurojs/ovpngate-plasmoid/internal/session"
	"github.com/kurojs/ovpngate-plasmoid/internal/vpngate"
)

var Version = "dev"

const cacheTTL = 10 * time.Minute

type serverView struct {
	IP       string `json:"ip"`
	Host     string `json:"host"`
	Country  string `json:"country"`
	CC       string `json:"cc"`
	Ping     int    `json:"ping"`
	Speed    int    `json:"speed"`
	Sessions int    `json:"sessions"`
	Operator string `json:"operator,omitempty"`
	Message  string `json:"message,omitempty"`
	Fav      bool   `json:"fav"`
	Alias    string `json:"alias,omitempty"`
	Offline  bool   `json:"offline,omitempty"`
}

type serversResponse struct {
	OK        bool         `json:"ok"`
	FetchedAt int64        `json:"fetchedAt"`
	Stale     bool         `json:"stale,omitempty"`
	Warning   string       `json:"warning,omitempty"`
	Servers   []serverView `json:"servers"`
}

type statusResponse struct {
	OK bool `json:"ok"`
	session.Status
	Log []string `json:"log,omitempty"`
}

func main() { os.Exit(run(os.Args[1:])) }

func run(args []string) int {
	if len(args) == 0 {
		fmt.Fprintln(os.Stderr, "usage: ovpngate-ctl servers|status|connect <ip>|disconnect|fav add|remove <ip>|version")
		return 2
	}
	switch args[0] {
	case "servers":
		return cmdServers(args[1:])
	case "status":
		return cmdStatus()
	case "connect":
		if len(args) != 2 {
			return fail(errors.New("usage: connect <ip>"))
		}
		return cmdConnect(args[1])
	case "disconnect":
		if err := session.StopSession(); err != nil {
			return fail(err)
		}
		return ok()
	case "fav":
		if len(args) != 3 || (args[1] != "add" && args[1] != "remove") {
			return fail(errors.New("usage: fav add|remove <ip>"))
		}
		return cmdFav(args[1], args[2])
	case "version", "--version":
		fmt.Println(Version)
		return 0
	}
	return fail(fmt.Errorf("unknown command %q", args[0]))
}

func emit(v any) {
	_ = json.NewEncoder(os.Stdout).Encode(v)
}

func ok() int {
	emit(map[string]any{"ok": true})
	return 0
}

func fail(err error) int {
	emit(map[string]any{"ok": false, "error": err.Error()})
	return 1
}

func loadFavorites() (*favstore.Store, error) {
	path, err := favstore.DefaultPath()
	if err != nil {
		return nil, err
	}
	store := favstore.New(path)
	return store, store.Load()
}

// loadServers returns the cached list, downloading it when it is missing or
// older than cacheTTL (or when force is set). If the download fails and an
// older list exists, that one is returned with a warning.
func loadServers(force, cachedOnly bool) (c *servercache.Cache, stale bool, warning string, err error) {
	path, err := servercache.DefaultPath()
	if err != nil {
		return nil, false, "", err
	}
	cache, _ := servercache.Load(path) // an unreadable cache is just a miss

	if cachedOnly {
		if cache == nil {
			return nil, false, "", errors.New("no cached server list yet")
		}
		return cache, false, "", nil
	}
	if !force && cache.Fresh(cacheTTL) {
		return cache, false, "", nil
	}

	servers, ferr := vpngate.Fetch()
	if ferr != nil {
		if cache == nil {
			return nil, false, "", ferr
		}
		return cache, true, ferr.Error(), nil
	}
	saved, serr := servercache.Save(path, servers)
	if serr != nil {
		saved = &servercache.Cache{FetchedAt: time.Now().Unix(), Servers: servers}
		warning = "cannot write cache: " + serr.Error()
	}
	return saved, false, warning, nil
}

func cmdServers(args []string) int {
	force, cachedOnly := false, false
	for _, a := range args {
		switch a {
		case "--refresh":
			force = true
		case "--cached":
			cachedOnly = true
		default:
			return fail(fmt.Errorf("unknown flag %q", a))
		}
	}

	cache, stale, warning, err := loadServers(force, cachedOnly)
	if err != nil {
		return fail(err)
	}
	store, ferr := loadFavorites()
	if store == nil {
		store = favstore.New("")
	}
	if ferr != nil && warning == "" {
		warning = "cannot read favorites: " + ferr.Error()
	}

	views := make([]serverView, 0, len(cache.Servers))
	online := make(map[string]bool, len(cache.Servers))
	for _, s := range cache.Servers {
		online[s.IP] = true
		v := serverView{
			IP: s.IP, Host: s.HostName, Country: s.CountryLong, CC: s.CountryShort,
			Ping: s.Ping, Speed: s.Speed, Sessions: s.Sessions,
			Operator: s.Operator, Message: s.Message,
			Fav: store.IsFavorite(s.IP),
		}
		if f := store.Get(s.IP); f != nil {
			v.Alias = f.Alias
		}
		views = append(views, v)
	}

	// Favorites that dropped off the list stay visible (greyed out).
	favs := store.GetAll()
	sort.Slice(favs, func(i, j int) bool { return favs[i].IP < favs[j].IP })
	for _, f := range favs {
		if !online[f.IP] {
			views = append(views, serverView{
				IP: f.IP, Host: f.HostName, Country: f.CountryLong, CC: f.CountryShort,
				Fav: true, Alias: f.Alias, Offline: true,
			})
		}
	}

	emit(serversResponse{OK: true, FetchedAt: cache.FetchedAt, Stale: stale, Warning: warning, Servers: views})
	return 0
}

func cmdStatus() int {
	st := session.CurrentStatus()
	resp := statusResponse{OK: true, Status: st}
	if st.State == session.StateConnecting || st.State == session.StateAuthorizing {
		resp.Log = session.LogTail(3)
	}
	emit(resp)
	return 0
}

func cmdConnect(ip string) int {
	cache, _, _, err := loadServers(false, false)
	if err != nil {
		return fail(err)
	}
	srv, found := cache.Find(ip)
	if !found {
		// The cached list may predate this relay: look once more on a fresh one.
		if cache, _, _, err = loadServers(true, false); err != nil {
			return fail(err)
		}
		if srv, found = cache.Find(ip); !found {
			return fail(errors.New("server is no longer in the VPN Gate list (offline?)"))
		}
	}
	target := session.Target{
		Hostname: srv.HostName, IP: srv.IP,
		CountryShort: srv.CountryShort, CountryLong: srv.CountryLong,
	}
	if err := session.StartSession(target, srv.OvpnConfig); err != nil {
		return fail(err)
	}
	return ok()
}

func cmdFav(action, ip string) int {
	store, err := loadFavorites()
	if err != nil {
		return fail(fmt.Errorf("cannot read favorites: %w", err))
	}
	if action == "remove" {
		store.Remove(ip)
	} else {
		var srv vpngate.Server
		if cache, _ := servercache.Load(cachePathOrEmpty()); cache != nil {
			srv, _ = cache.Find(ip)
		}
		if srv.IP == "" {
			if f := store.Get(ip); f != nil { // already a favorite: nothing to learn
				return ok()
			}
			return fail(errors.New("unknown server: refresh the list first"))
		}
		store.Add(srv.IP, srv.HostName, srv.CountryShort, srv.CountryLong)
	}
	if err := store.Save(); err != nil {
		return fail(fmt.Errorf("cannot save favorites: %w", err))
	}
	return ok()
}

func cachePathOrEmpty() string {
	p, err := servercache.DefaultPath()
	if err != nil {
		return ""
	}
	return p
}
