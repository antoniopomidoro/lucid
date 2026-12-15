import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.lucidui

// thony: AirPods sulla barra, riscritto per Lucid dal plugin harveywuk/airpods di
// noctalia (MIT, a sua volta da thisisgm/omarchy-pods). La pill non parla col
// Bluetooth: legge lo stato che il demone librepods (fork harveywuk/librepods)
// scrive in ~/.local/state/librepods/status.json e lo comanda con librepods-ctl.
BarPill {
    id: root

    // modalità d'ascolto, come le numera librepods
    readonly property int modeOff: 0
    readonly property int modeAnc: 1
    readonly property int modeTransparency: 2
    readonly property int modeAdaptive: 3

    readonly property string statusPath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/librepods/status.json"

    // ---- stato letto dal demone ----
    property bool daemonUp: false
    property string lastError: ""
    property var st: ({})
    property string lastRaw: ""

    readonly property bool connected: root.daemonUp && root.st.connected === true
    readonly property bool isHeadset: root.st.is_headset === true
    readonly property bool isPro: root.st.is_pro_series === true
    readonly property bool supportsNoiseControl: root.st.supports_noise_control !== false
    readonly property bool supportsNoiseOff: root.st.supports_noise_off !== false
    readonly property bool supportsAdaptive: root.st.supports_adaptive === undefined ? root.isPro : root.st.supports_adaptive === true
    readonly property bool supportsCA: root.st.supports_conversational_awareness === undefined ? root.isPro : root.st.supports_conversational_awareness === true
    readonly property bool supportsOneBud: root.st.supports_one_bud_anc === undefined ? root.isPro : root.st.supports_one_bud_anc === true

    readonly property var podL: root.pod(root.st.left)
    readonly property var podR: root.pod(root.st.right)
    readonly property var caseBat: root.pod(root.st["case"])
    readonly property var headset: root.pod(root.st.headset)

    // ---- valori "ottimisti": un clic si vede subito, il demone poi conferma ----
    property var pending: ({})
    readonly property int noiseMode: root.pick("noise_mode", -1)
    readonly property int adaptiveLevel: root.pick("adaptive_noise_level", 0)
    readonly property bool conversational: root.pick("conversational_awareness", false) === true
    readonly property bool oneBud: root.pick("one_bud_anc_mode", false) === true
    readonly property int earBehaviour: root.pick("ear_detection_behavior", 0)
    property string actionError: ""

    // il valore in attesa di conferma, se c'è, altrimenti quello del demone
    function pick(key, fallback) {
        if (root.pending[key] !== undefined)
            return root.pending[key];
        const v = root.st[key];
        return v === undefined || v === null ? fallback : v;
    }

    // available:false vuol dire che il demone non sente più quel lato: anche
    // carica e in_ear sono vecchi, quindi si buttano
    function pod(raw) {
        if (!raw || raw.available !== true)
            return { "level": -1, "charging": false, "inEar": false };
        return { "level": Number(raw.level), "charging": raw.charging === true, "inEar": raw.in_ear === true };
    }

    function levelText(l) {
        return l < 0 ? "--" : Math.round(l) + "%";
    }

    // in barra va il lato più scarico (o la custodia, se dei due non si sa niente)
    readonly property var primary: {
        if (root.isHeadset)
            return root.headset;
        const l = root.podL, r = root.podR;
        if (l.level < 0 && r.level < 0)
            return root.caseBat;
        if (l.level < 0)
            return r;
        if (r.level < 0)
            return l;
        return l.level <= r.level ? l : r;
    }
    readonly property color primaryColour: root.primary.charging ? Theme.success : (root.primary.level >= 0 && root.primary.level <= 20 ? Theme.error : Theme.text)

    readonly property var modes: {
        if (!root.supportsNoiseControl)
            return [];
        const out = [];
        if (root.supportsNoiseOff)
            out.push({ "key": root.modeOff, "label": "Off", "icon": "do_not_disturb_on" });
        out.push({ "key": root.modeTransparency, "label": "Trasparenza", "icon": "air" });
        if (root.supportsAdaptive)
            out.push({ "key": root.modeAdaptive, "label": "Adattiva", "icon": "blur_on" });
        out.push({ "key": root.modeAnc, "label": "ANC", "icon": "shield" });
        return out;
    }
    readonly property var earOptions: root.isHeadset ? [
        { "key": 0, "label": "Attivo" },
        { "key": 2, "label": "Spento" }
    ] : [
        { "key": 0, "label": "Uno fuori" },
        { "key": 1, "label": "Tutti e due" },
        { "key": 2, "label": "Spento" }
    ]

    function modeVerb(m) {
        return m === root.modeOff ? "noise:off" : (m === root.modeAnc ? "noise:anc" : (m === root.modeTransparency ? "noise:transparency" : (m === root.modeAdaptive ? "noise:adaptive" : "")));
    }

    function earVerb(b) {
        return b === 0 ? "ear:one" : (b === 1 ? "ear:both" : (b === 2 ? "ear:off" : ""));
    }

    // ---- comandi a librepods-ctl ----
    // un posto solo in coda: un comando mentre un altro è in volo prende il
    // posto di quello in attesa (è quello che produce il trascinamento dello slider)
    property var queued: null

    function send(verb, key, value) {
        if (verb === "")
            return;
        const p = Object.assign({}, root.pending);
        p[key] = value;
        root.pending = p;
        settle.restart();
        if (ctl.running) {
            root.queued = verb;
            return;
        }
        root.run(verb);
    }

    function run(verb) {
        root.actionError = "";
        // librepods-ctl dal PATH, o da ~/.local/bin se la shell non ce l'ha nel PATH
        ctl.command = ["sh", "-c", "c=$(command -v librepods-ctl || echo \"$HOME/.local/bin/librepods-ctl\"); exec \"$c\" \"$1\"", "sh", verb];
        ctl.running = true;
    }

    function setMode(m) {
        root.send(root.modeVerb(m), "noise_mode", m);
    }

    function cycleMode() {
        if (!root.connected || root.modes.length === 0)
            return;
        let at = -1;
        for (let i = 0; i < root.modes.length; i++) {
            if (root.modes[i].key === root.noiseMode)
                at = i;
        }
        root.setMode(root.modes[(at + 1) % root.modes.length].key);
    }

    Process {
        id: ctl

        stderr: StdioCollector {
            id: ctlErr
        }

        onExited: (code) => {
            if (code !== 0) {
                // rifiutato: si torna subito al valore del demone
                root.pending = ({});
                const msg = ctlErr.text.trim();
                root.actionError = msg !== "" ? msg.slice(0, 140) : "librepods ha rifiutato il comando";
                errorClear.restart();
                statusFile.reload();
            }
            if (root.queued !== null) {
                const next = root.queued;
                root.queued = null;
                root.run(next);
            }
        }
    }

    // dopo qualche secondo senza conferma si smette di fidarsi del clic
    Timer {
        id: settle

        interval: 4000
        onTriggered: root.pending = ({})
    }

    Timer {
        id: errorClear

        interval: 3000
        onTriggered: root.actionError = ""
    }

    // ---- lettura dello stato ----
    function applyRaw(raw) {
        if (raw === root.lastRaw)
            return;
        root.lastRaw = raw;
        let parsed = null;
        try {
            parsed = JSON.parse(raw);
        } catch (e) {
        }
        root.daemonUp = true;
        if (!parsed || parsed.schema_version === undefined) {
            root.lastError = "Non riesco a leggere lo stato di librepods";
            root.st = ({});
            return;
        }
        if (Number(parsed.schema_version) > 1) {
            root.lastError = "librepods usa lo schema " + parsed.schema_version + ", questa pill legge l'1";
            root.st = ({});
            return;
        }
        root.lastError = "";
        root.st = parsed;
        // i valori confermati dal demone non sono più in attesa
        const p = Object.assign({}, root.pending);
        let changed = false;
        for (const k in p) {
            if (parsed[k] === p[k]) {
                delete p[k];
                changed = true;
            }
        }
        if (changed)
            root.pending = p;
    }

    Timer {
        running: Prefs.showAirpods
        interval: 2000
        repeat: true
        triggeredOnStart: true
        onTriggered: statusFile.reload()
    }

    FileView {
        id: statusFile

        path: root.statusPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.applyRaw(text())
        // il demone cancella il file quando si ferma
        onLoadFailed: {
            root.daemonUp = false;
            root.lastRaw = "";
            root.st = ({});
            root.pending = ({});
        }
    }

    // senza AirPods connesse la pill esce dalla barra
    shown: Prefs.showAirpods && root.connected
    onShownChanged: {
        if (!root.shown)
            root.expanded = false;
    }
    compactWidth: compactRow.implicitWidth + Theme.barDp(10) * 2
    panelWidth: Theme.dp(340)
    panelHeight: panelColumn.implicitHeight + Theme.dp(32)
    expandedRadius: Theme.shapeXl

    compactContent: [
        Row {
            id: compactRow

            anchors.centerIn: parent
            spacing: Theme.barDp(5)

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: "headphones"
                size: Theme.barDp(17)
                color: Theme.text
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.levelText(root.primary.level)
                color: root.primaryColour
                font.family: Theme.fontFamily
                font.pixelSize: Theme.barFs(12)
            }

            Icon {
                visible: root.primary.charging
                anchors.verticalCenter: parent.verticalCenter
                name: "bolt"
                size: Theme.barDp(13)
                color: Theme.success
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
            spacing: Theme.dp(14)

            // ---- intestazione ----
            Column {
                width: parent.width
                spacing: Theme.dp(2)

                Text {
                    width: parent.width
                    text: root.st.device_name || "AirPods"
                    color: Theme.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontLabelLg
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: root.lastError !== "" ? root.lastError : (root.st.model_name || "")
                    color: root.lastError !== "" ? Theme.error : Theme.subtext
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontBodyMd
                    wrapMode: Text.WordWrap
                }
            }

            // ---- batterie ----
            Row {
                id: batteries

                readonly property var tiles: root.isHeadset ? [
                    { "name": "Cuffie", "pod": root.headset, "meta": "" }
                ] : [
                    { "name": "Sinistra", "pod": root.podL, "meta": root.podL.inEar ? "In ear" : "" },
                    { "name": "Destra", "pod": root.podR, "meta": root.podR.inEar ? "In ear" : "" },
                    { "name": "Custodia", "pod": root.caseBat, "meta": root.st.lid_state === 0 ? "Aperta" : (root.st.lid_state === 1 ? "Chiusa" : "") }
                ]

                width: parent.width
                spacing: Theme.dp(8)

                Repeater {
                    model: batteries.tiles

                    Rectangle {
                        id: tile

                        required property var modelData

                        width: (batteries.width - batteries.spacing * (batteries.tiles.length - 1)) / batteries.tiles.length
                        height: Theme.dp(72)
                        radius: Theme.radiusMd
                        color: Theme.withBlur(Theme.bgActive)

                        Column {
                            anchors.centerIn: parent
                            spacing: Theme.dp(2)

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tile.modelData.name
                                color: Theme.subtext
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontLabelMd
                            }

                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: Theme.dp(2)

                                Text {
                                    text: root.levelText(tile.modelData.pod.level)
                                    color: tile.modelData.pod.level >= 0 && tile.modelData.pod.level <= 20 && !tile.modelData.pod.charging ? Theme.error : Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontTitleMd
                                    font.weight: Font.Medium
                                }

                                Icon {
                                    visible: tile.modelData.pod.charging
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "bolt"
                                    size: Theme.dp(14)
                                    color: Theme.success
                                }
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: text !== ""
                                text: tile.modelData.meta
                                color: Theme.subtextDim
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontLabelSm
                            }
                        }
                    }
                }
            }

            // ---- modalità d'ascolto ----
            Column {
                visible: root.modes.length > 0
                width: parent.width
                spacing: Theme.dp(8)

                Text {
                    text: "MODALITÀ"
                    color: Theme.subtextDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontLabelMd
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1
                }

                // due righe da due blocchi: in fila non ci stavano
                Grid {
                    id: modeGrid

                    width: parent.width
                    columns: 2
                    spacing: Theme.dp(8)

                    Repeater {
                        model: root.modes

                        Rectangle {
                            id: modeTile

                            required property var modelData
                            readonly property bool on: root.noiseMode === modeTile.modelData.key

                            width: (modeGrid.width - modeGrid.spacing) / 2
                            height: Theme.dp(52)
                            radius: modeTile.on ? Theme.dp(26) : Theme.radiusMd
                            color: modeTile.on ? Theme.accent : (modeArea.containsMouse ? Theme.withBlur(Theme.bgHover) : Theme.withBlur(Theme.bgActive))

                            Behavior on radius {
                                NumberAnimation {
                                    duration: 180
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Behavior on color {
                                ColorAnimation {
                                    duration: 150
                                }
                            }

                            Row {
                                anchors.centerIn: parent
                                spacing: Theme.dp(8)

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: modeTile.modelData.icon
                                    size: Theme.dp(18)
                                    fill: modeTile.on ? 1 : 0
                                    color: modeTile.on ? Theme.fgAccent : Theme.text
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modeTile.modelData.label
                                    color: modeTile.on ? Theme.fgAccent : Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontBodyMd
                                    font.weight: modeTile.on ? Font.DemiBold : Font.Normal
                                }
                            }

                            MouseArea {
                                id: modeArea

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.setMode(modeTile.modelData.key)
                            }
                        }
                    }
                }

                // il livello della modalità adattiva
                Slider {
                    visible: root.supportsAdaptive && root.noiseMode === root.modeAdaptive
                    width: parent.width
                    from: 0
                    to: 100
                    stepSize: 1
                    value: root.adaptiveLevel
                    valueText: (v) => {
                        return Math.round(v) + "%";
                    }
                    onReleased: (v) => {
                        const level = Math.max(0, Math.min(100, Math.round(v)));
                        root.send("adaptive:" + level, "adaptive_noise_level", level);
                    }
                }
            }

            // ---- interruttori ----
            Repeater {
                model: [
                    { "id": "ca", "label": "Conversation Awareness", "hint": "Abbassa il volume quando parli", "on": root.conversational, "show": root.supportsCA },
                    { "id": "onebud", "label": "ANC con un solo auricolare", "hint": "Cancellazione del rumore anche con un auricolare fuori", "on": root.oneBud, "show": root.supportsOneBud }
                ].filter((t) => {
                    return t.show;
                })

                Item {
                    id: toggleRow

                    required property var modelData

                    width: panelColumn.width
                    height: Math.max(toggleText.implicitHeight, sw.implicitHeight)

                    Column {
                        id: toggleText

                        anchors.left: parent.left
                        anchors.right: sw.left
                        anchors.rightMargin: Theme.dp(12)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.dp(1)

                        Text {
                            width: parent.width
                            text: toggleRow.modelData.label
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontBodyMd
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: toggleRow.modelData.hint
                            color: Theme.subtextDim
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontLabelMd
                            wrapMode: Text.WordWrap
                        }
                    }

                    Switch {
                        id: sw

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        checked: toggleRow.modelData.on
                        onToggled: (v) => {
                            if (toggleRow.modelData.id === "ca")
                                root.send(v ? "ca:on" : "ca:off", "conversational_awareness", v);
                            else
                                root.send(v ? "onebud:on" : "onebud:off", "one_bud_anc_mode", v);
                        }
                    }
                }
            }

            // ---- rilevamento in-ear: quando mettere in pausa ----
            Column {
                width: parent.width
                spacing: Theme.dp(8)

                Text {
                    text: "PAUSA AUTOMATICA"
                    color: Theme.subtextDim
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontLabelMd
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1
                }

                ButtonGroup {
                    width: parent.width
                    size: "xs"
                    options: root.earOptions
                    current: root.earBehaviour
                    onPicked: (k) => {
                        root.send(root.earVerb(k), "ear_detection_behavior", k);
                    }
                }
            }

            Text {
                visible: root.actionError !== ""
                width: parent.width
                text: root.actionError
                color: Theme.error
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontLabelLg
                wrapMode: Text.WordWrap
            }
        }
    ]
}
