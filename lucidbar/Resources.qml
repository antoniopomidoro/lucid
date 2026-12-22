import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.lucidui

// thony: CPU, GPU e RAM sempre visibili. La RTX si legge solo se è già accesa,
// per non svegliarla (per questo non usa Sys.qml, che chiama nvidia-smi e lspci).
// thony (15/12): nvidia-smi solo col caricatore. A batteria, chiamarlo ogni 3 s
// teneva la RTX sveglia per sempre una volta accesa (36 °C fissi): ora a batteria
// la pill dice solo "on"/"off" leggendo runtime_status, che non la sveglia.
BarPill {
    id: root

    property real cpu: 0
    property real ram: 0
    property real ramUsedGb: 0
    property real ramTotalGb: 0
    property real gpu: -1
    property real gpuTemp: -1
    property string gpuState: ""
    property real _prevTotal: -1
    property real _prevIdle: -1

    function tone(v) {
        return v >= 95 ? Theme.error : (v >= 80 ? Theme.warning : Theme.text);
    }

    function parse(text) {
        const lines = text.split("\n");
        let memTotal = 0, memAvail = 0;
        for (const l of lines) {
            const p = l.trim().split(/\s+/);
            if (p[0] === "cpu") {
                const n = p.slice(1, 9).map(Number);
                const idle = n[3] + n[4];
                const total = n.reduce((a, b) => a + b, 0);
                if (root._prevTotal >= 0 && total > root._prevTotal)
                    root.cpu = Math.max(0, Math.min(100, 100 * (1 - (idle - root._prevIdle) / (total - root._prevTotal))));
                root._prevTotal = total;
                root._prevIdle = idle;
            } else if (p[0] === "MemTotal:") {
                memTotal = Number(p[1]);
            } else if (p[0] === "MemAvailable:") {
                memAvail = Number(p[1]);
            } else if (p[0] === "gpu") {
                root.gpuState = p[1] || "";
                if (root.gpuState === "active" && p.length >= 4 && p[2] !== "") {
                    root.gpu = Number(p[2].replace(",", ""));
                    root.gpuTemp = Number(p[3]);
                } else {
                    root.gpu = -1;
                    root.gpuTemp = -1;
                }
            }
        }
        if (memTotal > 0) {
            root.ram = 100 * (1 - memAvail / memTotal);
            root.ramTotalGb = memTotal / 1048576;
            root.ramUsedGb = (memTotal - memAvail) / 1048576;
        }
    }

    Process {
        id: poll

        command: ["sh", "-c", "head -1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo; " + "for d in /sys/bus/pci/devices/*; do [ \"$(cat $d/vendor 2>/dev/null)\" = 0x10de ] || continue; case \"$(cat $d/class 2>/dev/null)\" in 0x03*) " + "s=$(cat $d/power/runtime_status 2>/dev/null); u=''; " + "ac=0; for m in /sys/class/power_supply/*; do [ \"$(cat $m/type 2>/dev/null)\" = Mains ] && [ \"$(cat $m/online 2>/dev/null)\" = 1 ] && ac=1; done; " + "[ \"$s\" = active ] && [ $ac = 1 ] && u=$(nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -1 | tr -d ' ' | tr ',' ' '); " + "echo \"gpu $s $u\"; break;; esac; done"]

        stdout: StdioCollector {
            onStreamFinished: root.parse(this.text)
        }
    }

    Timer {
        interval: 3000
        repeat: true
        triggeredOnStart: true
        running: Prefs.showResources
        onTriggered: {
            if (!poll.running)
                poll.running = true;
        }
    }

    shown: Prefs.showResources
    onShownChanged: {
        if (!root.shown)
            root.expanded = false;
    }
    compactWidth: compactRow.implicitWidth + Theme.barDp(10) * 2
    panelWidth: Theme.dp(260)
    panelHeight: panelColumn.implicitHeight + Theme.dp(32)
    expandedRadius: Theme.shapeXl

    compactContent: [
        Row {
            id: compactRow

            anchors.centerIn: parent
            spacing: Theme.barDp(10)

            Repeater {
                model: [
                    { "label": "CPU", "value": root.cpu, "off": false },
                    { "label": "GPU", "value": root.gpu, "off": root.gpu < 0, "on": root.gpuState === "active" },
                    { "label": "RAM", "value": root.ram, "off": false }
                ]

                Row {
                    id: item

                    required property var modelData

                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.barDp(4)

                    LText {
                        role: "labelSmall"
                        anchors.baseline: value.baseline
                        text: item.modelData.label
                        color: Theme.subtextDim
                        size: Theme.barType("labelSmall")
                        weight: 600
                        font.letterSpacing: 0.5
                    }

                    LText {
                        role: "labelLarge"
                        id: value

                        width: Math.max(implicitWidth, widest.advanceWidth)
                        text: item.modelData.off ? (item.modelData.on ? "on" : "off") : Math.round(item.modelData.value) + "%"
                        color: item.modelData.off ? (item.modelData.on ? Theme.warning : Theme.subtextDim) : root.tone(item.modelData.value)
                        size: Theme.barType("labelLarge")
                        tabular: true

                        TextMetrics {
                            id: widest

                            font: value.font
                            text: "100%"
                        }
                    }
                }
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
            spacing: Theme.dp(8)

            LText {
                role: "labelLarge"
                text: "Risorse"
                color: Theme.accent
                weight: 600
            }

            Repeater {
                model: [
                    { "k": "CPU", "v": Math.round(root.cpu) + "%" },
                    { "k": "RAM", "v": root.ramUsedGb.toFixed(1) + " / " + root.ramTotalGb.toFixed(1) + " GB" },
                    { "k": "RTX", "v": root.gpu >= 0 ? Math.round(root.gpu) + "% · " + Math.round(root.gpuTemp) + " °C" : (root.gpuState === "" ? "non trovata" : root.gpuState === "active" ? "accesa (a batteria non la interrogo)" : "spenta (" + root.gpuState + ")") }
                ]

                Item {
                    required property var modelData

                    width: panelColumn.width
                    height: Theme.dp(22)

                    LText {
                        role: "bodyMedium"
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.k
                        color: Theme.subtext
                    }

                    LText {
                        role: "bodyMedium"
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.v
                        color: Theme.text
                    }
                }
            }
        }
    ]
}
