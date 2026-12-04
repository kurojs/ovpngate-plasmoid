.pragma library

// Pure helpers for the ovpngate widget (no QML types, no i18n).

function shellQuote(s) {
    return "'" + String(s).replace(/'/g, "'\\''") + "'"
}

function scaled(value, units) {
    let i = 0
    let v = Math.max(0, value || 0)
    while (v >= 1024 && i < units.length - 1) {
        v /= 1024
        i++
    }
    return (i === 0 || v >= 100 ? Math.round(v) : v.toFixed(1)) + " " + units[i]
}

function formatRate(bytesPerSecond) {
    return scaled(bytesPerSecond, ["B/s", "KB/s", "MB/s", "GB/s"])
}

function formatBytes(bytes) {
    return scaled(bytes, ["B", "KB", "MB", "GB", "TB"])
}

function formatDuration(seconds) {
    const t = Math.max(0, Math.floor(seconds || 0))
    const h = Math.floor(t / 3600)
    const m = Math.floor((t % 3600) / 60)
    const s = t % 60
    const two = n => (n < 10 ? "0" : "") + n
    if (h > 0) return h + "h " + two(m) + "m"
    if (m > 0) return m + "m " + two(s) + "s"
    return s + "s"
}

// Traffic intensity 0..1 on a log scale: ~2 KB/s is barely visible, ~2 MB/s is full.
function level(bytesPerSecond) {
    return Math.min(1, Math.log(1 + Math.max(0, bytesPerSecond) / 2048) / Math.LN10 / 3)
}

// The list the popup shows: "all" hides servers that dropped off
// the list, "fast" sorts by speed, "fav" shows favorites (offline ones last).
function visibleServers(servers, filter, country, query) {
    const q = String(query || "").trim().toLowerCase()
    const kept = []
    servers.forEach((s, i) => {
        if (filter === "fav" ? !s.fav : s.offline) {
            return
        }
        if (country && s.cc !== country) {
            return
        }
        if (q) {
            const hay = [s.host, s.country, s.cc, s.ip, s.operator, s.alias].join(" ").toLowerCase()
            if (hay.indexOf(q) < 0) {
                return
            }
        }
        kept.push({ s: s, i: i })
    })
    if (filter === "fast") {
        kept.sort((a, b) => (b.s.speed - a.s.speed) || (a.i - b.i))
    } else if (filter === "fav") {
        kept.sort((a, b) => ((a.s.offline ? 1 : 0) - (b.s.offline ? 1 : 0)) || (a.i - b.i))
    }
    return kept.map(x => x.s)
}

// Countries of the online servers as [{cc, name, count}], sorted by name.
function countryChoices(servers) {
    const by = {}
    servers.forEach(s => {
        if (s.offline || !s.cc) {
            return
        }
        if (!by[s.cc]) {
            by[s.cc] = { cc: s.cc, name: s.country || s.cc, count: 0 }
        }
        by[s.cc].count++
    })
    return Object.keys(by).map(k => by[k]).sort((a, b) => a.name.localeCompare(b.name))
}

function pingColor(ping, good, warn) {
    return ping < 30 ? good : warn
}
