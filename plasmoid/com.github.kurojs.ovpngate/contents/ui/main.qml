import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.notification
import "../code/logic.js" as Logic
import "../code/style.js" as Style

PlasmoidItem {
    id: root

    // Default palette.
    readonly property color colorAccent: "#9C9CD4"
    readonly property color colorGood: "#86EFAC"
    readonly property color colorWarn: "#FCD34D"
    readonly property color colorBad: "#FCA5A5"

    // ---- connection, from `ovpngate-ctl status`
    property string vpnState: "disconnected"   // disconnected|authorizing|connecting|connected|disconnecting|error
    property var status: ({})
    property bool statusLoaded: false
    property bool backendMissing: false
    property string backendError: ""
    property string lastError: ""              // kept after a failed attempt until the next one
    property string actionError: ""
    property string pendingConnectIp: ""       // switching: connect here once the old tunnel is gone
    property real rateIn: 0
    property real rateOut: 0
    property real prevBytesIn: -1
    property real prevBytesOut: -1
    property real prevAt: 0
    property real nowMs: Date.now()

    // ---- relays, from `ovpngate-ctl servers`
    property var servers: []
    property bool serversLoading: false
    property bool serversLoaded: false
    property real serversFetchedAt: 0
    property string serversWarning: ""
    property string serversError: ""
    property string query: ""

    readonly property string filter: Plasmoid.configuration.filter
    readonly property string country: Plasmoid.configuration.country

    readonly property string displayState: (vpnState === "disconnected" && lastError !== "") ? "error" : vpnState
    readonly property bool isActive: vpnState === "connected" || vpnState === "connecting"
                                     || vpnState === "authorizing" || vpnState === "disconnecting"
    readonly property bool isConnected: vpnState === "connected"
    readonly property bool isBusy: isActive && !isConnected
    readonly property bool isExternal: status.external === true
    readonly property var activeServer: status.server ? status.server : null
    readonly property string activeIp: activeServer ? activeServer.ip : ""
    readonly property real level: Logic.level(rateIn + rateOut)
    readonly property int uptimeSeconds: isConnected && status.since ? Math.max(0, Math.floor(nowMs / 1000 - status.since)) : 0

    // ---- look: per-state overrides from the settings, falling back to the default palette
    readonly property var styleObj: Style.parse(Plasmoid.configuration.style)
    readonly property string styleKey: Style.stateKey(displayState)
    readonly property color paletteColor: Style.PALETTE[styleKey]

    function styled(name, fallback) {
        const v = Style.field(styleObj, styleKey, name)
        return v !== "" ? v : fallback
    }

    readonly property color colorBg: styled("bg", paletteColor)
    readonly property color colorText: styled("text", styleKey === "disconnected" ? Kirigami.Theme.disabledTextColor : paletteColor)
    readonly property color colorSub: styled("sub", Kirigami.Theme.disabledTextColor)
    readonly property color colorAnim: styled("anim", paletteColor)
    readonly property string colorIconOverride: Style.field(styleObj, styleKey, "icon")
    readonly property string animationKind: Style.animation(styleObj, styleKey)
    readonly property color tint: colorAnim

    readonly property string fontFamilyEff: Plasmoid.configuration.fontFamily !== ""
        ? Plasmoid.configuration.fontFamily : Kirigami.Theme.defaultFont.family
    readonly property real fontSizeEff: Plasmoid.configuration.fontSize > 0
        ? Plasmoid.configuration.fontSize : Kirigami.Theme.defaultFont.pointSize
    readonly property real subSizeEff: Plasmoid.configuration.secondaryFontSize > 0
        ? Plasmoid.configuration.secondaryFontSize : fontSizeEff
    readonly property font panelFont: Qt.font({ family: fontFamilyEff, pointSize: fontSizeEff, bold: Plasmoid.configuration.fontBold })
    readonly property font subFont: Qt.font({ family: fontFamilyEff, pointSize: subSizeEff, bold: false })

    readonly property var visibleServers: Logic.visibleServers(servers, filter, country, query)
    readonly property var countries: Logic.countryChoices(servers)
    readonly property int onlineCount: servers.filter(s => !s.offline).length
    readonly property int favCount: servers.filter(s => s.fav).length

    readonly property string installCommand:
        "curl -fsSL https://raw.githubusercontent.com/kurojs/ovpngate-plasmoid/main/install-backend.sh | sh"

    // `c` is resolved by the shell: the configured path, else ~/.local/bin, else PATH.
    readonly property string ctlPrefix: Plasmoid.configuration.backendPath.trim() !== ""
        ? Logic.shellQuote(Plasmoid.configuration.backendPath.trim())
        : 'c="$HOME/.local/bin/ovpngate-ctl"; [ -x "$c" ] || c=ovpngate-ctl; "$c"'

    function ctl(args) {
        return ctlPrefix + " " + args
    }

    function esc(s) {
        return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    }

    // ---- backend plumbing

    // Normalises a DataSource answer to {ok, value} / {ok:false, error, missing}.
    function parseReply(data) {
        const out = String(data["stdout"] || "").trim()
        if (out !== "") {
            try {
                const o = JSON.parse(out)
                return o.ok === false ? { ok: false, error: o.error || i18n("Unknown error") } : { ok: true, value: o }
            } catch (e) {
                // fall through to the exit code
            }
        }
        if (data["exit code"] === 127) {
            return { ok: false, missing: true, error: i18n("ovpngate-ctl was not found") }
        }
        return { ok: false, error: String(data["stderr"] || "").trim()
                 || i18n("The backend exited with code %1", data["exit code"]) }
    }

    function pollStatus() {
        statusSource.connectSource(ctl("status"))
    }

    function loadServers(force, cachedOnly) {
        if (serversLoading) {
            return
        }
        serversLoading = true
        serversSource.connectSource(ctl("servers" + (cachedOnly ? " --cached" : force ? " --refresh" : "")))
    }

    function runAction(args) {
        actionSource.connectSource(ctl(args))
    }

    function connectTo(srv) {
        if (srv.offline) {
            return
        }
        actionError = ""
        lastError = ""
        if (isActive) {
            // Switching: take the current tunnel down first, then connect (see applyStatus).
            pendingConnectIp = srv.ip
            runAction("disconnect")
        } else {
            runAction("connect " + Logic.shellQuote(srv.ip))
        }
    }

    function disconnectVpn() {
        pendingConnectIp = ""
        actionError = ""
        runAction("disconnect")
    }

    function toggleFavorite(srv) {
        const add = !srv.fav
        // Optimistic: an offline favorite that is removed leaves the list altogether.
        servers = servers
            .map(s => s.ip === srv.ip ? Object.assign({}, s, { fav: add }) : s)
            .filter(s => add || !(s.ip === srv.ip && s.offline))
        runAction("fav " + (add ? "add " : "remove ") + Logic.shellQuote(srv.ip))
    }

    function serverTitle(s) {
        return s && s.server ? s.server.countryLong + " (" + s.server.hostname + ")" : ""
    }

    function notify(title, text, urgent) {
        if (!Plasmoid.configuration.notifyOnChange) {
            return
        }
        note.title = title
        note.text = text
        note.urgency = urgent ? Notification.HighUrgency : Notification.NormalUrgency
        note.sendEvent()
    }

    function applyStatus(s) {
        const prev = vpnState
        const now = Date.now()

        // Throughput from the byte counters (smoothed so the bars don't jump).
        if (s.state === "connected" && prevAt > 0 && s.bytesIn >= prevBytesIn && s.bytesOut >= prevBytesOut) {
            const dt = Math.max(0.2, (now - prevAt) / 1000)
            rateIn = rateIn * 0.4 + ((s.bytesIn - prevBytesIn) / dt) * 0.6
            rateOut = rateOut * 0.4 + ((s.bytesOut - prevBytesOut) / dt) * 0.6
        } else {
            rateIn = 0
            rateOut = 0
        }
        prevBytesIn = s.bytesIn || 0
        prevBytesOut = s.bytesOut || 0
        prevAt = now

        status = s
        vpnState = s.state
        nowMs = now
        if (s.state === "error") {
            lastError = s.error || i18n("The connection failed")
        } else if (s.state !== "disconnected") {
            lastError = ""
        }

        const switching = pendingConnectIp !== ""
        if (statusLoaded) {
            if (s.state === "connected" && prev !== "connected") {
                notify(i18n("VPN connected"), serverTitle(s) + (s.ip ? "\n" + s.ip : ""), false)
            } else if (s.state === "error") {
                notify(i18n("VPN connection failed"), s.error || "", true)
            } else if (s.state === "disconnected" && !switching && (prev === "connected" || prev === "disconnecting")) {
                notify(i18n("VPN disconnected"), "", false)
            }
        }
        statusLoaded = true

        if (switching && (s.state === "disconnected" || s.state === "error")) {
            const ip = pendingConnectIp
            pendingConnectIp = ""
            runAction("connect " + Logic.shellQuote(ip))
        }
    }

    function detailText(d) {
        switch (d) {
        case "RESOLVE": return i18n("Resolving server")
        case "TCP_CONNECT": return i18n("Connecting (TCP)")
        case "WAIT": return i18n("Waiting for the server")
        case "AUTH": return i18n("Authenticating")
        case "GET_CONFIG": return i18n("Getting configuration")
        case "ASSIGN_IP": return i18n("Assigning an address")
        case "ADD_ROUTES": return i18n("Adding routes")
        case "RECONNECTING": return i18n("Reconnecting")
        default: return i18n("Connecting")
        }
    }

    readonly property string stateText: {
        switch (displayState) {
        case "authorizing": return i18n("Waiting for authorization…")
        case "connecting": return detailText(status.detail) + "…"
        case "connected": return isExternal ? i18n("Connected (started elsewhere)") : i18n("Connected")
        case "disconnecting": return i18n("Disconnecting…")
        case "error": return lastError
        default: return i18n("Not connected")
        }
    }

    // ---- data sources

    P5Support.DataSource {
        id: statusSource
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName)
            const r = root.parseReply(data)
            if (!r.ok) {
                root.backendMissing = r.missing === true
                root.backendError = r.error
                return
            }
            root.backendMissing = false
            root.backendError = ""
            root.applyStatus(r.value)
        }
    }

    P5Support.DataSource {
        id: serversSource
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName)
            root.serversLoading = false
            const r = root.parseReply(data)
            if (r.ok) {
                const v = r.value
                root.servers = v.servers || []
                root.serversFetchedAt = (v.fetchedAt || 0) * 1000
                root.serversLoaded = true
                root.serversError = ""
                root.serversWarning = v.warning
                    ? (v.stale ? i18n("Showing a saved list: %1", v.warning) : v.warning) : ""
            } else if (r.missing) {
                root.backendMissing = true
            } else if (!sourceName.endsWith("--cached")) {
                // A missing cache at startup is expected; anything else is worth showing.
                root.serversError = r.error
            }
        }
    }

    P5Support.DataSource {
        id: actionSource
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName)
            const r = root.parseReply(data)
            if (!r.ok) {
                root.actionError = r.error
                root.pendingConnectIp = ""
                if (sourceName.indexOf(" fav ") >= 0) {
                    root.loadServers(false, true)   // undo the optimistic star
                }
            }
            root.pollStatus()
        }
    }

    Notification {
        id: note
        componentName: "plasma_workspace"
        eventId: "notification"
        iconName: "network-vpn"
    }

    Timer {
        interval: (root.isActive ? Plasmoid.configuration.activePollSeconds
                                 : Plasmoid.configuration.idlePollSeconds) * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.pollStatus()
    }

    // Keeps the uptime in the popup ticking between polls.
    Timer {
        interval: 1000
        running: root.expanded && root.isConnected
        repeat: true
        onTriggered: root.nowMs = Date.now()
    }

    Component.onCompleted: loadServers(false, true)

    onExpandedChanged: {
        if (expanded) {
            loadServers(false, false)
            pollStatus()
        }
    }

    // ---- plasmoid surface

    Plasmoid.icon: "network-vpn"
    Plasmoid.status: displayState === "error" ? PlasmaCore.Types.NeedsAttentionStatus : PlasmaCore.Types.ActiveStatus
    switchWidth: Kirigami.Units.gridUnit * 14
    switchHeight: Kirigami.Units.gridUnit * 14

    toolTipMainText: "ovpngate"
    toolTipSubText: {
        if (backendMissing || backendError) return backendError
        const where = activeServer ? serverTitle(status) : ""
        switch (displayState) {
        case "connected":
            return [where, status.ip, "↓ " + Logic.formatRate(rateIn) + "  ↑ " + Logic.formatRate(rateOut)]
                .filter(t => t).join("\n")
        case "authorizing":
        case "connecting":
        case "disconnecting": return [where, stateText].filter(t => t).join("\n")
        default: return stateText
        }
    }

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18n("Refresh servers")
            icon.name: "view-refresh"
            onTriggered: root.loadServers(true, false)
        },
        PlasmaCore.Action {
            text: i18n("Disconnect")
            icon.name: "network-disconnect"
            visible: root.isActive && !root.isExternal
            onTriggered: root.disconnectVpn()
        }
    ]

    compactRepresentation: MouseArea {
        id: compact

        readonly property var cfg: Plasmoid.configuration
        readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        readonly property int pad: Kirigami.Units.largeSpacing
        readonly property int iconPx: cfg.iconSize
        readonly property string animKind: cfg.animateInPanel ? root.animationKind : "none"

        readonly property var srv: root.activeServer
        readonly property bool hasCountry: srv !== null && !!srv.countryShort
        readonly property bool flagShown: hasCountry && (cfg.countryDisplay === "flag" || cfg.countryDisplay === "flagCode")
        readonly property string countryText: !hasCountry ? ""
            : (cfg.countryDisplay === "code" || cfg.countryDisplay === "flagCode") ? srv.countryShort
            : cfg.countryDisplay === "name" ? srv.countryLong : ""
        readonly property bool iconShown: cfg.iconMode === "always" || (cfg.iconMode === "auto" && !flagShown)
        readonly property string iconSource: {
            const n = cfg.iconName.trim()
            return n === "" ? "network-vpn-symbolic" : (n.charAt(0) === "/" ? "file://" + n : n)
        }
        readonly property string stateLabel: {
            const custom = Style.field(root.styleObj, root.styleKey, "label")
            if (custom !== "") {
                return custom
            }
            switch (root.displayState) {
            case "authorizing": return i18n("Authorize…")
            case "connecting": return i18n("Connecting")
            case "disconnecting": return i18n("Disconnecting")
            case "error": return i18n("VPN error")
            case "disconnected": return i18n("VPN off")
            default: return ""   // connected: the country already says it
            }
        }
        readonly property string rateText: !(cfg.showTrafficInPanel && root.isConnected) ? ""
            : "↓ " + Logic.formatRate(root.rateIn) + (cfg.showUploadInPanel ? "  ↑ " + Logic.formatRate(root.rateOut) : "")

        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: mouse => {
            if (mouse.button === Qt.MiddleButton) {
                if (root.isActive && !root.isExternal) root.disconnectVpn()
            } else {
                root.expanded = !root.expanded
            }
        }

        Layout.minimumWidth: vertical ? 0 : Math.max(row.implicitWidth, iconPx) + 2 * pad
        Layout.preferredWidth: vertical ? -1 : Math.max(row.implicitWidth, iconPx) + 2 * pad
        Layout.minimumHeight: vertical ? iconPx + 2 * pad : 0

        // Tinted container, like the agent-status widget; off in minimal mode.
        Rectangle {
            anchors.fill: parent
            anchors.topMargin: compact.cfg.backgroundMargin
            anchors.bottomMargin: compact.cfg.backgroundMargin
            radius: compact.cfg.cornerRadius
            visible: compact.cfg.showBackground && !compact.vertical
            color: Qt.rgba(root.colorBg.r, root.colorBg.g, root.colorBg.b,
                           Math.min(1, compact.cfg.backgroundOpacity / 100 + (compact.containsMouse ? 0.08 : 0)))
            Behavior on color { ColorAnimation { duration: 250 } }
        }

        RowLayout {
            id: row
            anchors.centerIn: parent
            visible: !compact.vertical
            spacing: Kirigami.Units.largeSpacing
            // Without a background, hovering is the only feedback.
            opacity: compact.cfg.showBackground || compact.containsMouse ? 1 : 0.85

            Kirigami.Icon {
                visible: compact.iconShown
                source: compact.iconSource
                isMask: root.colorIconOverride !== ""
                color: root.colorIconOverride !== "" ? root.colorIconOverride : "transparent"
                active: compact.containsMouse
                Layout.preferredWidth: compact.iconPx
                Layout.preferredHeight: compact.iconPx
                Layout.alignment: Qt.AlignVCenter
            }
            Flag {
                visible: compact.flagShown
                cc: compact.srv ? compact.srv.countryShort : ""
                size: compact.iconPx
                Layout.alignment: Qt.AlignVCenter
            }
            PlasmaComponents.Label {
                visible: text !== ""
                textFormat: Text.PlainText
                text: compact.countryText
                font: root.panelFont
                color: root.colorText
            }
            PlasmaComponents.Label {
                visible: compact.cfg.showStateText && text !== ""
                textFormat: Text.PlainText
                text: compact.stateLabel
                font: root.panelFont
                color: root.colorText
            }
            PlasmaComponents.Label {
                visible: compact.cfg.showTunnelIpInPanel && root.isConnected && text !== ""
                textFormat: Text.PlainText
                text: root.status.ip ? root.status.ip : ""
                font: root.subFont
                color: root.colorSub
            }
            PlasmaComponents.Label {
                visible: text !== ""
                textFormat: Text.PlainText
                text: compact.rateText
                font: root.subFont
                color: root.colorSub
                // Keep the width steady so the panel doesn't jitter with the speed.
                Layout.preferredWidth: rateMetrics.advanceWidth
                TextMetrics {
                    id: rateMetrics
                    font: root.subFont
                    text: "↓ 999.9 MB/s" + (compact.cfg.showUploadInPanel ? "  ↑ 999.9 MB/s" : "")
                }
            }
            SweepBar {
                visible: compact.animKind === "sweep"
                color: root.colorAnim
                columns: 12
                Layout.alignment: Qt.AlignVCenter
            }
            LevelBars {
                visible: compact.animKind === "bars"
                color: root.colorAnim
                columns: 10
                level: root.isConnected ? root.level : 0
                animated: visible
                Layout.alignment: Qt.AlignVCenter
            }
            PulseDot {
                visible: compact.animKind === "pulse"
                color: root.colorAnim
                size: Math.max(6, compact.iconPx / 2)
                Layout.alignment: Qt.AlignVCenter
            }
        }

        // Vertical panels: the flag or icon with a state dot.
        Item {
            anchors.fill: parent
            visible: compact.vertical

            Flag {
                anchors.centerIn: parent
                visible: compact.flagShown
                cc: compact.srv ? compact.srv.countryShort : ""
                size: compact.iconPx
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                width: compact.iconPx
                height: width
                visible: !compact.flagShown && compact.cfg.iconMode !== "never"
                source: compact.iconSource
                isMask: root.colorIconOverride !== ""
                color: root.colorIconOverride !== "" ? root.colorIconOverride : "transparent"
                active: compact.containsMouse
            }
            Rectangle {
                width: Kirigami.Units.smallSpacing * 2
                height: width
                radius: width / 2
                color: root.colorAnim
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Kirigami.Units.smallSpacing
                visible: compact.animKind !== "none"
                SequentialAnimation on opacity {
                    running: compact.animKind !== "none" && root.isBusy && compact.vertical
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.25; duration: 500 }
                    NumberAnimation { to: 1.0; duration: 500 }
                    onStopped: parent.opacity = 1
                }
            }
        }
    }

    fullRepresentation: PlasmaExtras.Representation {
        id: popup

        Layout.minimumWidth: Kirigami.Units.gridUnit * 22
        Layout.minimumHeight: Kirigami.Units.gridUnit * 16
        Layout.preferredWidth: Kirigami.Units.gridUnit * 27
        Layout.preferredHeight: Kirigami.Units.gridUnit * 32

        collapseMarginsHint: true

        header: PlasmaExtras.PlasmoidHeading {
            RowLayout {
                anchors.fill: parent
                spacing: Kirigami.Units.smallSpacing

                Kirigami.Icon {
                    source: "network-vpn"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                }
                PlasmaExtras.Heading {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    level: 3
                    text: "ovpngate"
                    elide: Text.ElideRight
                }
                PlasmaComponents.BusyIndicator {
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                    visible: root.serversLoading
                    running: visible
                }
                PlasmaComponents.ToolButton {
                    icon.name: "view-refresh"
                    display: PlasmaComponents.AbstractButton.IconOnly
                    enabled: !root.serversLoading
                    text: i18n("Refresh servers")
                    onClicked: root.loadServers(true, false)
                    PlasmaComponents.ToolTip.text: text
                    PlasmaComponents.ToolTip.visible: hovered
                }
            }
        }

        footer: PlasmaComponents.Label {
            textFormat: Text.PlainText
            padding: Kirigami.Units.smallSpacing
            opacity: 0.7
            font: Kirigami.Theme.smallFont
            elide: Text.ElideRight
            visible: root.serversLoaded
            text: i18np("%1 server", "%1 servers", root.onlineCount) + " · "
                  + i18np("%1 favorite", "%1 favorites", root.favCount) + " · "
                  + i18n("updated %1", new Date(root.serversFetchedAt).toLocaleTimeString(Qt.locale(), Locale.ShortFormat))
        }

        // Lets the placeholder's button copy the install command.
        TextEdit {
            id: clipboardHelper
            visible: false
        }

        PlasmaExtras.PlaceholderMessage {
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 2
            visible: root.backendMissing
            iconName: "dialog-information"
            text: i18n("One more step: install the helper")
            explanation: i18n("ovpngate needs a small helper program (ovpngate-ctl) to talk to OpenVPN. Run this in a terminal, then this message goes away on its own:\n\n%1\n\nOr set its path in the widget settings.", root.installCommand)
            helpfulAction: Kirigami.Action {
                icon.name: "edit-copy"
                text: i18n("Copy the command")
                onTriggered: {
                    clipboardHelper.text = root.installCommand
                    clipboardHelper.selectAll()
                    clipboardHelper.copy()
                }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            visible: !root.backendMissing
            spacing: Kirigami.Units.smallSpacing

            ConnectionCard {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.smallSpacing
                Layout.bottomMargin: 0
                visible: root.displayState !== "disconnected"
                tint: root.tint
                cc: root.activeServer ? root.activeServer.countryShort : ""
                showFlag: Plasmoid.configuration.showFlagsInPopup
                iconName: root.displayState === "error" ? "dialog-warning" : "network-vpn"
                title: root.activeServer ? root.activeServer.countryLong + " · " + root.activeServer.hostname
                       : (root.isExternal ? i18n("Tunnel") : i18n("VPN"))
                subtitle: root.status.ip ? i18n("Tunnel address %1", root.status.ip) : (root.activeServer ? root.activeServer.ip : "")
                statusText: root.stateText
                uptimeText: root.isConnected && !root.isExternal ? Logic.formatDuration(root.uptimeSeconds) : ""
                connected: root.isConnected
                busy: root.isBusy
                canStop: root.isActive && !root.isExternal && root.vpnState !== "disconnecting"
                stopText: root.isConnected ? i18n("Disconnect") : i18n("Cancel")
                rateIn: root.rateIn
                rateOut: root.rateOut
                totalIn: root.status.bytesIn || 0
                totalOut: root.status.bytesOut || 0
                level: root.level
                onStopClicked: root.disconnectVpn()
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.smallSpacing
                Layout.rightMargin: Kirigami.Units.smallSpacing
                visible: root.actionError !== "" || root.serversError !== "" || root.serversWarning !== "" || root.backendError !== ""
                type: root.actionError || root.serversError || root.backendError ? Kirigami.MessageType.Error : Kirigami.MessageType.Warning
                text: root.actionError || root.serversError || root.backendError || root.serversWarning
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.smallSpacing
                Layout.rightMargin: Kirigami.Units.smallSpacing
                spacing: Kirigami.Units.smallSpacing

                PlasmaExtras.SearchField {
                    Layout.fillWidth: true
                    placeholderText: i18n("Search servers…")
                    onTextChanged: root.query = text
                }
                PlasmaComponents.ComboBox {
                    id: countryBox
                    readonly property var choices: [{ cc: "", label: i18n("All countries") }].concat(
                        root.countries.map(c => ({ cc: c.cc, label: c.name + " (" + c.count + ")" })))
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                    model: choices.map(c => c.label)
                    currentIndex: Math.max(0, choices.findIndex(c => c.cc === root.country))
                    onActivated: index => Plasmoid.configuration.country = choices[index].cc
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.smallSpacing
                Layout.rightMargin: Kirigami.Units.smallSpacing
                spacing: Kirigami.Units.smallSpacing

                Repeater {
                    model: [
                        { key: "all", label: i18n("All") },
                        { key: "fast", label: i18n("Fastest") },
                        { key: "fav", label: i18n("★ Favorites (%1)", root.favCount) }
                    ]
                    PlasmaComponents.ToolButton {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        checkable: true
                        autoExclusive: true
                        checked: root.filter === modelData.key
                        text: modelData.label
                        onClicked: Plasmoid.configuration.filter = modelData.key
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                PlasmaComponents.ScrollView {
                    anchors.fill: parent
                    contentWidth: availableWidth
                    PlasmaComponents.ScrollBar.horizontal.policy: PlasmaComponents.ScrollBar.AlwaysOff

                    ListView {
                        id: list
                        clip: true
                        model: root.visibleServers
                        delegate: ServerRow {
                            required property var modelData
                            width: ListView.view.width
                            server: modelData
                            goodColor: root.colorGood
                            warnColor: root.colorWarn
                            showFlag: Plasmoid.configuration.showFlagsInPopup
                            isActive: root.activeIp === modelData.ip && root.isActive
                            canConnect: !root.isExternal && root.vpnState !== "disconnecting"
                            onConnectClicked: root.connectTo(modelData)
                            onDisconnectClicked: root.disconnectVpn()
                            onFavClicked: root.toggleFavorite(modelData)
                        }
                    }
                }

                PlasmaComponents.BusyIndicator {
                    anchors.centerIn: parent
                    visible: root.serversLoading && !root.serversLoaded
                    running: visible
                }
                PlasmaExtras.PlaceholderMessage {
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.gridUnit * 2
                    visible: root.serversLoaded && root.visibleServers.length === 0
                    iconName: root.filter === "fav" ? "starred-symbolic" : "edit-find"
                    text: root.filter === "fav" && root.query === "" && root.country === ""
                          ? i18n("No favorites yet") : i18n("No servers found")
                    explanation: root.filter === "fav" && root.query === "" && root.country === ""
                          ? i18n("Star a server to keep it here.") : ""
                }
            }
        }
    }
}
