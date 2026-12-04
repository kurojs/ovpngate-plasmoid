.pragma library

// Per-state look of the widget. The user's overrides live in one JSON string:
//   { "connected": { "bg": "#112233", "text": "...", "sub": "...", "icon": "...",
//                    "anim": "...", "animation": "bars", "label": "ON" }, ... }
// An empty/missing field means "use the default".

// Default palette: one color per state.
var PALETTE = {
    disconnected: "#9C9CD4",
    connecting: "#FCD34D",
    connected: "#86EFAC",
    error: "#FCA5A5"
}

var DEFAULT_ANIMATION = {
    disconnected: "none",
    connecting: "sweep",
    connected: "bars",
    error: "pulse"
}

var STATES = ["disconnected", "connecting", "connected", "error"]
var ANIMATIONS = ["none", "sweep", "bars", "pulse"]

// The widget has more states than the user styles: authorizing and
// disconnecting look like connecting.
function stateKey(displayState) {
    switch (displayState) {
    case "authorizing":
    case "connecting":
    case "disconnecting": return "connecting"
    case "connected": return "connected"
    case "error": return "error"
    default: return "disconnected"
    }
}

function parse(json) {
    try {
        const o = JSON.parse(json)
        return (o && typeof o === "object" && !Array.isArray(o)) ? o : {}
    } catch (e) {
        return {}
    }
}

function field(style, key, name) {
    const s = style[key]
    return (s && typeof s[name] === "string") ? s[name] : ""
}

function animation(style, key) {
    const a = field(style, key, "animation")
    return ANIMATIONS.indexOf(a) >= 0 ? a : DEFAULT_ANIMATION[key]
}

function withField(json, key, name, value) {
    const o = parse(json)
    if (!o[key]) {
        o[key] = {}
    }
    if (value === "" || value === undefined || value === null) {
        delete o[key][name]
        if (Object.keys(o[key]).length === 0) {
            delete o[key]
        }
    } else {
        o[key][name] = value
    }
    return JSON.stringify(o)
}
