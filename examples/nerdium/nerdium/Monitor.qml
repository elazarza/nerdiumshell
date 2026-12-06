pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Quickshell.Io
import waku
import waku.services as S

// The Nerdium monitor: CPU (history and every core), memory and swap, disks, network and the
// processes, in boxes like btop, in the theme's colours. Drag the title to move it; Escape or the
// close button closes it. Nothing is sampled while it is closed.
Window {
    id: root

    required property var icons
    required property string home

    property var procs: []
    property int procCount: 0
    property int uptime: 0
    property string sortKey: "cpu"
    property var rxHistory: []
    property var txHistory: []

    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"
    visible: false
    width: 1180
    height: 760
    title: "Nerdium Monitor"

    function open() {
        const s = Qt.application.screens.length > 0 ? Qt.application.screens[0] : null;
        if (s) {
            x = s.virtualX + Math.round((s.width - width) / 2);
            y = s.virtualY + Math.round((s.height - height) / 2);
        }
        visible = true;
        requestActivate();
        S.Wallpapers.focusWindow(root);
        keys.forceActiveFocus();
    }

    function toggle() {
        if (visible)
            visible = false;
        else
            open();
    }

    function bytes(n) {
        if (n === undefined || n === null || isNaN(n))
            return "—";
        const units = ["B", "KiB", "MiB", "GiB", "TiB"];
        let v = n;
        let u = 0;
        while (v >= 1024 && u < units.length - 1) {
            v /= 1024;
            ++u;
        }
        return (u === 0 ? Math.round(v) : v.toFixed(v < 10 ? 2 : 1)) + " " + units[u];
    }

    function rate(n) {
        return bytes(n) + "/s";
    }

    function duration(s) {
        const d = Math.floor(s / 86400);
        const h = Math.floor(s % 86400 / 3600);
        const m = Math.floor(s % 3600 / 60);
        return (d > 0 ? d + "d " : "") + String(h).padStart(2, "0") + ":" + String(m).padStart(2, "0");
    }

    function num(v) {
        return typeof v === "object" && v !== null ? (v.percent !== undefined ? v.percent : v.value) : v;
    }

    function sorted(list) {
        const copy = list.slice();
        if (sortKey === "mem")
            copy.sort((a, b) => b.mem - a.mem);
        else if (sortKey === "name")
            copy.sort((a, b) => a.name.localeCompare(b.name));
        else
            copy.sort((a, b) => b.cpu - a.cpu || b.mem - a.mem);
        return copy;
    }

    S.Cpu {
        id: cpu
        interval: 1000
        historySize: 90
        active: root.visible
    }

    S.Memory {
        id: mem
        interval: 2000
        active: root.visible
    }

    S.Disks {
        id: disks
        interval: 10000
        active: root.visible
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.visible
        onTriggered: {
            root.rxHistory = root.rxHistory.concat([S.Network.rxBytesPerSecond]).slice(-90);
            root.txHistory = root.txHistory.concat([S.Network.txBytesPerSecond]).slice(-90);
        }
    }

    Process {
        id: sampler
        running: root.visible
        command: ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-File", root.home + "\\bin\\sampler.ps1"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const d = JSON.parse(line);
                    root.uptime = d.uptime;
                    root.procCount = d.count;
                    root.procs = d.procs;
                } catch (e) {
                    console.warn("nerdium monitor:", e);
                }
            }
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onEscapePressed: root.visible = false
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Theme.popupSurface, 1)
        radius: Theme.popupRadius
        border.width: 1
        border.color: Theme.popupBorder

        // ------------------------------------------------------------ title bar
        Item {
            id: titleBar
            x: 0
            y: 0
            width: parent.width
            height: 36

            DragHandler {
                target: null
                onActiveChanged: if (active)
                    root.startSystemMove()
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                x: 16
                color: Theme.accent
                font.family: root.icons.font
                font.pixelSize: 15
                text: root.icons.g("monitor")
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                x: 42
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                text: "monitor   up " + root.duration(root.uptime) + "   " + root.procCount + " processes"
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Repeater {
                    model: [
                        {
                            "label": "–",
                            "act": "min"
                        },
                        {
                            "label": "✕",
                            "act": "close"
                        }
                    ]
                    Rectangle {
                        id: button
                        required property var modelData
                        width: 28
                        height: 24
                        radius: 4
                        color: hover.hovered ? Qt.alpha(Theme.text, 0.12) : "transparent"
                        Text {
                            anchors.centerIn: parent
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            text: button.modelData.label
                        }
                        HoverHandler {
                            id: hover
                        }
                        TapHandler {
                            onTapped: {
                                if (button.modelData.act === "min")
                                    root.showMinimized();
                                else
                                    root.visible = false;
                            }
                        }
                    }
                }
            }
        }

        // ------------------------------------------------------------ cpu
        Box {
            id: cpuBox
            x: 14
            y: titleBar.height
            width: parent.width - 28
            height: Math.round((parent.height - titleBar.height) * 0.38)
            title: "cpu"
            note: (cpu.ready ? Math.round(cpu.percent) : "…") + "%   " + (cpu.frequency > 0 ? (cpu.frequency / 1000).toFixed(2) + " GHz" : "") + "   " + cpu.cores + " threads"

            Graph {
                id: cpuGraph
                x: 0
                y: 0
                width: parent.width * 0.58
                height: parent.height
                values: cpu.history.map(v => root.num(v))
                lineColor: Theme.accent
            }

            Grid {
                id: cores
                x: cpuGraph.width + 18
                y: 2
                width: parent.width - x
                columns: cpu.perCore.length > 12 ? 2 : 1
                columnSpacing: 18
                rowSpacing: 3

                Repeater {
                    model: cpu.perCore

                    Item {
                        id: coreRow
                        required property var modelData
                        required property int index
                        readonly property real value: Math.max(0, Math.min(100, root.num(modelData)))
                        width: (cores.width - (cores.columns - 1) * cores.columnSpacing) / cores.columns
                        height: Math.max(12, Math.min(18, (cpuBox.height - 40) / Math.ceil(cpu.perCore.length / cores.columns) - 3))

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 34
                            color: Qt.alpha(Theme.text, 0.7)
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.smallFontSize
                            text: "C" + coreRow.index
                        }
                        Rectangle {
                            x: 36
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 36 - 44
                            height: 5
                            radius: 2
                            color: Qt.alpha(Theme.text, 0.1)
                            Rectangle {
                                width: parent.width * coreRow.value / 100
                                height: parent.height
                                radius: 2
                                color: coreRow.value > 85 ? Theme.warn : coreRow.value > 60 ? Theme.caution : Theme.accent
                            }
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.smallFontSize
                            text: Math.round(coreRow.value) + "%"
                        }
                    }
                }
            }
        }

        // ------------------------------------------------------------ memory, disks, network
        Column {
            id: leftCol
            x: 14
            y: cpuBox.y + cpuBox.height + 8
            width: Math.round((parent.width - 28) * 0.4)
            height: parent.height - y - 14
            spacing: 8

            Box {
                width: parent.width
                height: Math.round(leftCol.height * 0.36)
                title: "mem"
                note: root.bytes(mem.total)

                Column {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: [
                            {
                                "label": "Used",
                                "value": mem.used,
                                "total": mem.total
                            },
                            {
                                "label": "Available",
                                "value": mem.available,
                                "total": mem.total
                            },
                            {
                                "label": "Cached",
                                "value": mem.cached,
                                "total": mem.total
                            },
                            {
                                "label": "Swap",
                                "value": mem.swapUsed,
                                "total": mem.swapTotal
                            }
                        ]
                        Item {
                            id: memRow
                            required property var modelData
                            width: parent.width
                            height: 20
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.smallFontSize
                                text: memRow.modelData.label
                            }
                            Rectangle {
                                x: 80
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 80 - 90
                                height: 5
                                radius: 2
                                color: Qt.alpha(Theme.text, 0.1)
                                Rectangle {
                                    width: memRow.modelData.total > 0 ? parent.width * memRow.modelData.value / memRow.modelData.total : 0
                                    height: parent.height
                                    radius: 2
                                    color: Theme.accent
                                }
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.smallFontSize
                                text: root.bytes(memRow.modelData.value)
                            }
                        }
                    }
                }
            }

            Box {
                width: parent.width
                height: Math.round(leftCol.height * 0.28)
                title: "disks"

                Column {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: disks.disks

                        Item {
                            id: diskRow
                            required property var modelData
                            width: parent.width
                            height: 20
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 70
                                elide: Text.ElideRight
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.smallFontSize
                                text: diskRow.modelData.mount
                            }
                            Rectangle {
                                x: 80
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 80 - 140
                                height: 5
                                radius: 2
                                color: Qt.alpha(Theme.text, 0.1)
                                Rectangle {
                                    width: parent.width * Math.min(100, diskRow.modelData.percent) / 100
                                    height: parent.height
                                    radius: 2
                                    color: diskRow.modelData.percent > 90 ? Theme.warn : Theme.accent
                                }
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.smallFontSize
                                text: root.bytes(diskRow.modelData.used) + " / " + root.bytes(diskRow.modelData.total)
                            }
                        }
                    }
                }
            }

            Box {
                width: parent.width
                height: leftCol.height - Math.round(leftCol.height * 0.36) - Math.round(leftCol.height * 0.28) - 16
                title: "net"
                note: "▼ " + root.rate(S.Network.rxBytesPerSecond) + "   ▲ " + root.rate(S.Network.txBytesPerSecond)

                Graph {
                    width: parent.width
                    height: parent.height / 2 - 4
                    maximum: 0
                    values: root.rxHistory
                    lineColor: Theme.good
                }
                Graph {
                    y: parent.height / 2 + 4
                    width: parent.width
                    height: parent.height / 2 - 4
                    maximum: 0
                    values: root.txHistory
                    lineColor: Theme.caution
                }
            }
        }

        // ------------------------------------------------------------ processes
        Box {
            x: leftCol.x + leftCol.width + 8
            y: leftCol.y
            width: parent.width - x - 14
            height: leftCol.height
            title: "proc"
            note: "sort: " + root.sortKey

            Row {
                id: head
                width: parent.width
                height: 22

                Repeater {
                    model: [
                        {
                            "label": "Pid",
                            "key": "",
                            "w": 0.12
                        },
                        {
                            "label": "Program",
                            "key": "name",
                            "w": 0.52
                        },
                        {
                            "label": "Mem",
                            "key": "mem",
                            "w": 0.2
                        },
                        {
                            "label": "Cpu%",
                            "key": "cpu",
                            "w": 0.16
                        }
                    ]
                    Text {
                        id: headCell
                        required property var modelData
                        width: head.width * modelData.w
                        horizontalAlignment: modelData.key === "mem" || modelData.key === "cpu" ? Text.AlignRight : Text.AlignLeft
                        color: root.sortKey === modelData.key ? Theme.accent : Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.smallFontSize
                        font.bold: true
                        text: modelData.label
                        TapHandler {
                            onTapped: if (headCell.modelData.key !== "")
                                root.sortKey = headCell.modelData.key
                        }
                    }
                }
            }

            ListView {
                y: head.height + 2
                width: parent.width
                height: parent.height - y
                clip: true
                model: root.sorted(root.procs)
                boundsBehavior: Flickable.StopAtBounds

                delegate: Row {
                    id: proc
                    required property var modelData
                    width: ListView.view.width
                    height: 19

                    Text {
                        width: proc.width * 0.12
                        color: Qt.alpha(Theme.text, 0.6)
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.smallFontSize
                        text: proc.modelData.pid
                    }
                    Text {
                        width: proc.width * 0.52
                        elide: Text.ElideRight
                        color: proc.modelData.cpu > 5 ? Theme.accent : Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.smallFontSize
                        text: proc.modelData.name
                    }
                    Text {
                        width: proc.width * 0.2
                        horizontalAlignment: Text.AlignRight
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.smallFontSize
                        text: root.bytes(proc.modelData.mem)
                    }
                    Text {
                        width: proc.width * 0.16
                        horizontalAlignment: Text.AlignRight
                        color: proc.modelData.cpu > 50 ? Theme.warn : proc.modelData.cpu > 15 ? Theme.caution : Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.smallFontSize
                        text: proc.modelData.cpu.toFixed(1)
                    }
                }
            }
        }
    }
}
