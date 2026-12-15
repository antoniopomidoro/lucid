import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.lucidui

// thony: Claude Code sulla barra, riscritto per Lucid dal plugin Bloom di noctalia
// (teslaoruz/bloom-bar, MIT). Il lavoro vero lo fa il backend di bloom-bar
// (~/.local/share/claude-tray): gli hook di Claude Code e il daemon scrivono
// ~/.local/state/claude-tray/status.json, questa pill lo legge e basta.
BarPill {
    id: root

    // ---- dati, da status.json ----
    readonly property string statusPath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/claude-tray/status.json"
    readonly property string focusScript: Quickshell.env("HOME") + "/.local/share/claude-tray/focus.sh"

    property bool backendUp: false
    property string status: "idle"
    property var sessions: []
    property var session: ({ "tokens": 0, "requests": 0, "remaining": 0 })
    property var week: ({ "tokens": 0, "requests": 0, "daily": [] })
    property var limits: ({})

    readonly property int count: root.sessions.length
    readonly property bool busy: root.status === "working"
    readonly property bool waiting: root.status === "waiting"
    readonly property real fiveHour: root.limits.five_hour ? Number(root.limits.five_hour.used) : -1
    readonly property real sevenDay: root.limits.seven_day ? Number(root.limits.seven_day.used) : -1
    readonly property bool hasLimits: root.fiveHour >= 0
    readonly property string modelName: root.limits.model || ""

    // ---- il fiore: gli stessi fotogrammi dello spinner della CLI ----
    readonly property var frames: ["·", "✢", "✳", "∗", "✻", "✽", "✻", "∗", "✳", "✢"]
    property int frame: 0

    function stateColour(s) {
        if (s === "waiting")
            return Theme.error;
        if (s === "working" || s === "done")
            return Theme.accent;
        return Theme.subtextDim;
    }

    function stateLabel(s) {
        if (s === "working")
            return "Al lavoro";
        if (s === "waiting")
            return "Serve un permesso";
        if (s === "done")
            return "Finito";
        return "In attesa";
    }

    // verde finché c'è margine, giallo quando si avvicina, rosso al limite
    function limitColour(pct) {
        if (pct >= 90)
            return Theme.error;
        if (pct >= 70)
            return Theme.warning;
        return Theme.accent;
    }

    function fmtTokens(n) {
        if (n >= 1e9)
            return (n / 1e9).toFixed(1) + "B";
        if (n >= 1e6)
            return (n / 1e6).toFixed(1) + "M";
        if (n >= 1e3)
            return (n / 1e3).toFixed(1) + "K";
        return String(Math.round(n));
    }

    function fmtAgo(ts) {
        const d = Math.max(0, Math.floor(Date.now() / 1000 - ts));
        if (d < 60)
            return d + "s";
        if (d < 3600)
            return Math.floor(d / 60) + "m";
        return Math.floor(d / 3600) + "h";
    }

    // "si azzera alle 20:40", oppure "lun 09:00" se è più lontano
    function fmtReset(ts) {
        if (!ts)
            return "";
        const when = new Date(ts * 1000);
        const soon = ts * 1000 - Date.now() < 20 * 3600 * 1000;
        return "si azzera " + Qt.formatDateTime(when, soon ? "HH:mm" : "ddd HH:mm");
    }

    function folderOf(cwd) {
        const parts = String(cwd || "").split("/").filter((p) => {
            return p !== "";
        });
        return parts.length > 0 ? parts[parts.length - 1] : "~";
    }

    function homeShort(cwd) {
        const home = Quickshell.env("HOME");
        const s = String(cwd || "");
        return s.indexOf(home) === 0 ? "~" + s.slice(home.length) : s;
    }

    // focus.sh porta in primo piano il terminale della sessione e rimette il
    // puntatore dov'era; prova sia la sintassi Lua di Hyprland sia quella classica
    function focusSession(address) {
        if (!address)
            return;
        focusProc.command = [root.focusScript, String(address)];
        focusProc.running = true;
        root.expanded = false;
    }

    Process {
        id: focusProc
    }

    Timer {
        running: root.busy && root.shown
        interval: 120
        repeat: true
        onTriggered: root.frame = (root.frame + 1) % root.frames.length
        onRunningChanged: {
            if (!running)
                root.frame = 0;
        }
    }

    // Il daemon pubblica con un rename atomico, che cambia l'inode sotto al
    // watcher e lo lascia muto: per questo si rilegge anche a tempo, come Bloom.
    Timer {
        running: Prefs.showClaude
        interval: 1000
        repeat: true
        onTriggered: statusFile.reload()
    }

    FileView {
        id: statusFile

        path: root.statusPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: root.backendUp = false
        onLoaded: {
            try {
                const data = JSON.parse(text());
                root.status = data.state || "idle";
                root.sessions = data.sessions || [];
                root.session = (data.usage && data.usage.session) || root.session;
                root.week = (data.usage && data.usage.week) || root.week;
                root.limits = data.limits || ({});
                root.backendUp = true;
            } catch (e) {
                // un file scritto a metà: vince la lettura successiva
            }
        }
    }

    shown: Prefs.showClaude
    onShownChanged: {
        if (!root.shown)
            root.expanded = false;
    }
    compactWidth: compactRow.implicitWidth + Theme.barDp(10) * 2
    panelWidth: Theme.dp(360)
    panelHeight: panelColumn.implicitHeight + Theme.dp(32)
    expandedRadius: Theme.shapeXl

    compactContent: [
        Row {
            id: compactRow

            anchors.centerIn: parent
            spacing: Theme.barDp(5)

            // gli spicchi hanno larghezze diverse: il glifo sta in una scatola
            // larga quanto il più largo, così la pill non balla mentre gira
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: widest.advanceWidth
                height: glyph.implicitHeight

                TextMetrics {
                    id: widest

                    font: glyph.font
                    text: "✽"
                }

                Text {
                    id: glyph

                    anchors.centerIn: parent
                    text: root.busy ? root.frames[root.frame] : (root.waiting ? "✳" : "✽")
                    color: root.stateColour(root.status)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.barFs(16)

                    Behavior on color {
                        ColorAnimation {
                            duration: 200
                        }
                    }

                    // in attesa di un permesso: respira, come i segni della privacy
                    SequentialAnimation on opacity {
                        loops: Animation.Infinite
                        running: root.waiting

                        NumberAnimation {
                            to: 0.45
                            duration: 900
                            easing.type: Easing.InOutSine
                        }

                        NumberAnimation {
                            to: 1
                            duration: 900
                            easing.type: Easing.InOutSine
                        }
                    }
                }
            }

            // quante sessioni, solo da due in su
            Text {
                visible: root.count > 1
                anchors.verticalCenter: parent.verticalCenter
                text: root.count
                color: root.stateColour(root.status)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.barFs(11)
                font.weight: Font.DemiBold
            }

            // il limite delle cinque ore, sempre accanto al fiore ("--" finché non arriva)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.hasLimits ? Math.round(root.fiveHour) + "%" : "--%"
                color: !root.hasLimits ? Theme.subtextDim : (root.fiveHour >= 70 ? root.limitColour(root.fiveHour) : Theme.text)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.barFs(12)
            }
        }
    ]

    panelContent: [
        Column {
            id: panelColumn

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Theme.dp(16)
            spacing: Theme.dp(12)

            // ---- intestazione ----
            Column {
                width: parent.width
                spacing: Theme.dp(2)

                Text {
                    text: "Claude Code"
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontLabelLg
                    font.weight: Font.DemiBold
                }

                Text {
                    width: parent.width
                    text: !root.backendUp ? "Il backend di Bloom non è attivo" : [root.stateLabel(root.status), root.count === 1 ? "1 sessione" : root.count + " sessioni", root.modelName].filter((s) => {
                        return s !== "";
                    }).join(" · ")
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontBodyMd
                    elide: Text.ElideRight
                }
            }

            Text {
                visible: !root.backendUp
                width: parent.width
                text: "Controlla con:  systemctl --user status claude-tray"
                color: Theme.subtextDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontLabelLg
                wrapMode: Text.WordWrap
            }

            // ---- limiti veri di /status ----
            Column {
                visible: root.backendUp
                width: parent.width
                spacing: Theme.dp(10)

                Text {
                    visible: !root.hasLimits
                    width: parent.width
                    text: "I limiti arrivano quando una sessione di Claude Code disegna la sua statusline."
                    color: Theme.subtextDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontLabelLg
                    wrapMode: Text.WordWrap
                }

                Repeater {
                    model: [
                        { "name": "Sessione (5 h)", "block": root.limits.five_hour },
                        { "name": "Settimana", "block": root.limits.seven_day }
                    ].filter((r) => {
                        return !!r.block;
                    })

                    Column {
                        id: limitRow

                        required property var modelData
                        readonly property real pct: Number(limitRow.modelData.block.used) || 0

                        width: panelColumn.width
                        spacing: Theme.dp(6)

                        Item {
                            width: parent.width
                            height: limitName.implicitHeight

                            Text {
                                id: limitName

                                text: limitRow.modelData.name
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontBodyMd
                            }

                            Text {
                                anchors.right: parent.right
                                text: Math.round(limitRow.pct) + "%   " + root.fmtReset(limitRow.modelData.block.resets_at)
                                color: Theme.subtext
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontLabelLg
                            }
                        }

                        LinearProgress {
                            width: parent.width
                            value: limitRow.pct / 100
                            color: root.limitColour(limitRow.pct)
                            trackColor: Theme.bgTrack
                        }
                    }
                }
            }

            // ---- sessioni: un clic porta in primo piano il terminale ----
            Text {
                visible: root.count > 0
                text: "SESSIONI"
                color: Theme.subtextDim
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontLabelMd
                font.weight: Font.DemiBold
                font.letterSpacing: 1
            }

            Repeater {
                model: root.sessions

                Rectangle {
                    id: sessionRow

                    required property var modelData

                    width: panelColumn.width
                    height: Theme.dp(48)
                    radius: Theme.radiusMd
                    color: rowArea.containsMouse && sessionRow.modelData.window ? Theme.withBlur(Theme.bgHover) : Theme.withBlur(Theme.bgActive)

                    Rectangle {
                        id: stateDot

                        anchors.left: parent.left
                        anchors.leftMargin: Theme.dp(14)
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.dp(8)
                        height: Theme.dp(8)
                        radius: Theme.dp(4)
                        color: root.stateColour(sessionRow.modelData.state)
                    }

                    Column {
                        anchors.left: stateDot.right
                        anchors.leftMargin: Theme.dp(12)
                        anchors.right: sessionState.left
                        anchors.rightMargin: Theme.dp(10)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.dp(1)

                        Text {
                            width: parent.width
                            text: root.folderOf(sessionRow.modelData.cwd)
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontBodyMd
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: root.homeShort(sessionRow.modelData.cwd)
                            color: Theme.subtextDim
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontLabelMd
                            elide: Text.ElideMiddle
                        }
                    }

                    Text {
                        id: sessionState

                        anchors.right: parent.right
                        anchors.rightMargin: Theme.dp(14)
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.stateLabel(sessionRow.modelData.state) + "  " + root.fmtAgo(sessionRow.modelData.ts || 0)
                        color: root.stateColour(sessionRow.modelData.state)
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontLabelLg
                    }

                    MouseArea {
                        id: rowArea

                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !!sessionRow.modelData.window
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.focusSession(sessionRow.modelData.window)
                    }
                }
            }

            // ---- ultimi 7 giorni ----
            Item {
                visible: root.backendUp
                width: parent.width
                height: weekTitle.implicitHeight

                Text {
                    id: weekTitle

                    text: "ULTIMI 7 GIORNI"
                    color: Theme.subtextDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontLabelMd
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: weekTitle.verticalCenter
                    text: root.fmtTokens(root.week.tokens || 0) + " token · " + (root.week.requests || 0) + " richieste"
                    color: Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontLabelLg
                }
            }

            Row {
                id: weekBars

                readonly property var days: root.week.daily || []
                readonly property real peak: {
                    let m = 1;
                    for (const d of weekBars.days)
                        m = Math.max(m, d.tokens || 0);
                    return m;
                }
                readonly property real barWidth: weekBars.days.length > 0 ? (width - spacing * (weekBars.days.length - 1)) / weekBars.days.length : 0

                visible: root.backendUp && weekBars.days.length > 0
                width: parent.width
                height: Theme.dp(64)
                spacing: Theme.dp(6)

                Repeater {
                    model: weekBars.days

                    Item {
                        id: dayCol

                        required property var modelData
                        required property int index
                        readonly property bool today: dayCol.index === weekBars.days.length - 1

                        width: weekBars.barWidth
                        height: weekBars.height

                        Rectangle {
                            anchors.bottom: dayLabel.top
                            anchors.bottomMargin: Theme.dp(4)
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: parent.width
                            height: Math.max(Theme.dp(3), (parent.height - dayLabel.height - Theme.dp(4)) * (dayCol.modelData.tokens || 0) / weekBars.peak)
                            radius: Theme.dp(3)
                            color: dayCol.today ? Theme.accent : Theme.alpha(Theme.accent, 0.45)
                        }

                        Text {
                            id: dayLabel

                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            // "2026-12-15" -> iniziale del giorno della settimana
                            text: Qt.formatDate(new Date(dayCol.modelData.date + "T12:00:00"), "ddd").charAt(0).toUpperCase()
                            color: dayCol.today ? Theme.text : Theme.subtextDim
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontLabelMd
                        }
                    }
                }
            }
        }
    ]
}
