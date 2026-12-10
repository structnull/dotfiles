pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.config
import qs.services
import "../../components/"

QsPopupWindow {
    id: root

    popupWidth: 420
    popupMaxHeight: 620
    anchorSide: "left"
    contentImplicitHeight: monitorContent.implicitHeight

    property string activeTab: "metrics" // "metrics" | "procs"

    property bool _monitorRegistered: false
    property bool _procsRegistered: false

    function syncMonitoring() {
        if (_monitorRegistered === visible)
            return;
        _monitorRegistered = visible;
        if (visible)
            SystemMonitorService.acquireWindow();
        else
            SystemMonitorService.releaseWindow();
    }

    function syncProcsConsumer() {
        const wantProcs = visible && activeTab === "procs";
        if (_procsRegistered === wantProcs)
            return;
        _procsRegistered = wantProcs;
        if (wantProcs)
            SystemMonitorService.acquireProcs();
        else
            SystemMonitorService.releaseProcs();
    }

    onVisibleChanged: {
        syncMonitoring();
        syncProcsConsumer();
    }

    onActiveTabChanged: {
        syncProcsConsumer();
    }

    Component.onCompleted: {
        syncMonitoring();
        syncProcsConsumer();
    }

    Component.onDestruction: {
        if (_procsRegistered) {
            _procsRegistered = false;
            SystemMonitorService.releaseProcs();
        }
        if (_monitorRegistered) {
            _monitorRegistered = false;
            SystemMonitorService.releaseWindow();
        }
    }

    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property bool hasGpu: SystemMonitorService.gpuType !== "unknown"

    // Minimalist hairline palette — 100% Matugen / Config tokens
    readonly property color hairline: Qt.alpha(Config.textColor, 0.10)
    readonly property color hairlineStrong: Qt.alpha(Config.textColor, 0.16)
    readonly property color rowDivider: Qt.alpha(Config.textColor, 0.07)

    readonly property int cpuHistoryPeak: {
        const hist = SystemMonitorService.cpuHistory;
        if (!hist || hist.length === 0)
            return 0;
        let peak = 0;
        for (let i = 0; i < hist.length; i++) {
            const v = Number(hist[i]) || 0;
            if (v > peak)
                peak = v;
        }
        return Math.round(peak);
    }

    readonly property int hottestCoreIndex: {
        const cores = SystemMonitorService.cpuCoreUsages;
        if (!cores || cores.length === 0)
            return -1;
        let maxIdx = -1;
        let maxVal = 15;
        for (let i = 0; i < cores.length; i++) {
            const v = Number(cores[i]) || 0;
            if (v > maxVal) {
                maxVal = v;
                maxIdx = i;
            }
        }
        return maxIdx;
    }

    function railColor(usage: int): color {
        if (usage >= 90)
            return Config.errorColor;
        if (usage >= 75)
            return Config.warningColor;
        return Qt.alpha(Config.textColor, 0.85);
    }

    function metricValueColor(usage: int): color {
        if (usage >= 90)
            return Config.errorColor;
        if (usage >= 75)
            return Config.warningColor;
        return Config.textColor;
    }

    function tempColor(temp: int): color {
        if (temp >= 85)
            return Config.errorColor;
        if (temp >= 70)
            return Config.warningColor;
        return Config.successColor;
    }

    ColumnLayout {
        id: monitorContent
        width: parent.width
        spacing: 14

        // ==================== HEADER ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: "System"
                font.family: Config.font
                font.pixelSize: 16
                font.weight: Font.DemiBold
                color: Config.textColor
            }

            // Flat hairline-bordered Metrics | Processes toggle with gliding pill
            Rectangle {
                Layout.preferredHeight: 28
                Layout.preferredWidth: tabRow.implicitWidth
                Layout.alignment: Qt.AlignVCenter
                radius: 5
                color: "transparent"
                border.width: 1
                border.color: root.hairlineStrong
                clip: true

                Rectangle {
                    id: headerTabPill
                    y: 0
                    height: parent.height
                    x: root.activeTab === "metrics" ? metricsTabBtn.x : procsTabBtn.x
                    width: root.activeTab === "metrics" ? metricsTabBtn.width : procsTabBtn.width
                    color: Config.activeIndicatorBg

                    Behavior on x {
                        NumberAnimation {
                            duration: Config.animPage
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Config.appleCurve
                        }
                    }
                    Behavior on width {
                        NumberAnimation {
                            duration: Config.animPage
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Config.appleCurve
                        }
                    }
                }

                RowLayout {
                    id: tabRow
                    anchors.fill: parent
                    spacing: 0

                    FlatToggleButton {
                        id: metricsTabBtn
                        label: "Metrics"
                        selected: root.activeTab === "metrics"
                        usePill: true
                        onActivated: root.activeTab = "metrics"
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        color: root.hairline
                    }

                    FlatToggleButton {
                        id: procsTabBtn
                        label: "Processes"
                        selected: root.activeTab === "procs"
                        usePill: true
                        onActivated: root.activeTab = "procs"
                    }
                }
            }
        }

        Hairline {}

        // ==================== TAB VIEWPORT (SMOOTH CROSSFADE + SLIDE) ====================
        Item {
            id: tabViewport
            Layout.fillWidth: true
            Layout.preferredHeight: root.activeTab === "metrics"
                ? metricsPane.implicitHeight
                : procsPane.implicitHeight
            clip: true

            // ==================== METRICS VIEW ====================
            ColumnLayout {
                id: metricsPane
                width: tabViewport.width
                readonly property bool active: root.activeTab === "metrics"
                x: active ? 0 : -14
                opacity: active ? 1.0 : 0.0
                visible: opacity > 0.01
                enabled: active
                spacing: 14

                Behavior on x {
                    NumberAnimation {
                        duration: Config.animPage - 20
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Config.appleCurve
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: Config.animPage - 40
                        easing.type: Easing.OutCubic
                    }
                }

            // ---- CPU SECTION ----
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12

                // Top row: CPU% on left, Temperature + Load average on right
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    ColumnLayout {
                        Layout.alignment: Qt.AlignLeft | Qt.AlignBottom
                        spacing: 1

                        Text {
                            textFormat: Text.PlainText
                            text: "CPU"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 1.4
                            color: Config.mutedColor
                        }

                        Row {
                            spacing: 2

                            Text {
                                id: cpuPctText
                                textFormat: Text.PlainText
                                text: String(SystemMonitorService.cpuUsage)
                                font.family: root.monoFont
                                font.pixelSize: 32
                                font.weight: Font.Bold
                                color: Config.textColor
                                Accessible.role: Accessible.StaticText
                                Accessible.name: SystemMonitorService.cpuUsage + " percent CPU usage"
                            }

                            Text {
                                anchors.baseline: cpuPctText.baseline
                                textFormat: Text.PlainText
                                text: "%"
                                font.family: root.monoFont
                                font.pixelSize: 15
                                font.weight: Font.Medium
                                color: Config.mutedColor
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignRight | Qt.AlignBottom
                        spacing: 3

                        Text {
                            Layout.alignment: Qt.AlignRight
                            textFormat: Text.PlainText
                            text: SystemMonitorService.cpuTemp > 0 ? SystemMonitorService.cpuTemp + "°C" : "—"
                            font.family: root.monoFont
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                            color: SystemMonitorService.cpuTemp > 0
                                ? root.tempColor(SystemMonitorService.cpuTemp)
                                : Config.mutedColor

                            Behavior on color {
                                ColorAnimation { duration: Config.animDuration }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignRight
                            textFormat: Text.PlainText
                            text: SystemMonitorService.loadAverage
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            font.letterSpacing: 0.2
                            color: Config.mutedColor
                        }
                    }
                }

                // CPU History — OP-1 / Tufte vector sparkline
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            textFormat: Text.PlainText
                            text: "24s"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Config.mutedColor
                        }

                        Item {
                            Layout.fillWidth: true
                        }

                        Text {
                            visible: root.cpuHistoryPeak > 0
                            textFormat: Text.PlainText
                            text: "peak " + root.cpuHistoryPeak + "%"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Config.mutedColor
                        }
                    }

                    Item {
                        id: sparklineArea
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36

                        readonly property var tracePoints: {
                            const hist = SystemMonitorService.cpuHistory;
                            const w = width;
                            const h = height;
                            if (!hist || hist.length === 0 || w <= 0 || h <= 0)
                                return [];
                            const maxSlots = Math.max(24, hist.length);
                            const topPad = 4;
                            const bottomPad = 4;
                            const usableH = Math.max(1, h - topPad - bottomPad);
                            const usableW = Math.max(1, w - 6);
                            const pts = [];
                            for (let i = 0; i < hist.length; i++) {
                                const slot = (maxSlots - hist.length) + i;
                                const x = 3 + (slot / (maxSlots - 1)) * usableW;
                                const clamped = Math.max(0, Math.min(100, Number(hist[i]) || 0));
                                const y = topPad + (1.0 - clamped / 100.0) * usableH;
                                pts.push(Qt.point(x, y));
                            }
                            return pts;
                        }

                        Shape {
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            visible: sparklineArea.tracePoints.length > 1

                            ShapePath {
                                strokeWidth: 1.5
                                strokeColor: Qt.alpha(Config.textColor, 0.78)
                                fillColor: "transparent"
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin

                                PathPolyline {
                                    path: sparklineArea.tracePoints
                                }
                            }
                        }

                        // Live rightmost sample anchor dot
                        Rectangle {
                            readonly property bool hasPoint: sparklineArea.tracePoints.length > 0
                            readonly property point lastPt: hasPoint
                                ? sparklineArea.tracePoints[sparklineArea.tracePoints.length - 1]
                                : Qt.point(0, 0)

                            visible: hasPoint
                            width: 5
                            height: 5
                            radius: 2.5
                            x: lastPt.x - width / 2
                            y: lastPt.y - height / 2
                            color: Config.accentColor
                        }

                        // Single 1px baseline
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: root.hairline
                        }
                    }
                }

                // Per-Core CPU — TX-6 / Braun hairline stems
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: SystemMonitorService.cpuCoreUsages.length > 0
                    spacing: 4

                    Text {
                        textFormat: Text.PlainText
                        text: SystemMonitorService.cpuCoreUsages.length + " cores"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: Config.mutedColor
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34

                        RowLayout {
                            anchors.fill: parent
                            anchors.bottomMargin: 1
                            spacing: 0

                            Repeater {
                                model: SystemMonitorService.cpuCoreUsages

                                delegate: Item {
                                    id: coreSlot
                                    required property int index
                                    required property int modelData

                                    readonly property bool isHottest: index === root.hottestCoreIndex
                                    readonly property real ratio: Math.max(0.0, Math.min(1.0, modelData / 100.0))

                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        width: SystemMonitorService.cpuCoreUsages.length > 16 ? 2 : 3
                                        height: Math.max(2, Math.round(parent.height * coreSlot.ratio))
                                        radius: 1
                                        color: {
                                            if (coreSlot.isHottest)
                                                return coreSlot.modelData >= 90 ? Config.errorColor : Config.accentColor;
                                            return Qt.alpha(Config.textColor, 0.72);
                                        }

                                        Behavior on height {
                                            NumberAnimation {
                                                duration: Config.animDuration
                                                easing.type: Easing.OutCubic
                                            }
                                        }
                                        Behavior on color {
                                            ColorAnimation { duration: Config.animDurationShort }
                                        }
                                    }
                                }
                            }
                        }

                        // Single 1px baseline
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: root.hairline
                        }
                    }
                }
            }

            Hairline {}

            // ---- MEMORY & STORAGE (PRECISION HAIRLINE RAILS) ----
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12

                // RAM
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: "RAM"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 1.3
                            color: Config.mutedColor
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: SystemMonitorService.ramUsed + " / " + SystemMonitorService.ramTotal + " GiB"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            color: Config.subtextColor
                        }

                        Text {
                            Layout.preferredWidth: 36
                            textFormat: Text.PlainText
                            text: SystemMonitorService.ramUsage + "%"
                            font.family: root.monoFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: root.metricValueColor(SystemMonitorService.ramUsage)
                            horizontalAlignment: Text.AlignRight

                            Behavior on color {
                                ColorAnimation { duration: Config.animDuration }
                            }
                        }
                    }

                    PrecisionRail {
                        value: SystemMonitorService.ramUsage
                        accessibleLabel: "RAM usage, " + SystemMonitorService.ramUsage + " percent"
                    }
                }

                // SWAP (shown only when swap is present)
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: SystemMonitorService.hasSwap
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: "SWAP"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 1.3
                            color: Config.mutedColor
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: SystemMonitorService.swapUsed + " / " + SystemMonitorService.swapTotal + " GiB"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            color: Config.subtextColor
                        }

                        Text {
                            Layout.preferredWidth: 36
                            textFormat: Text.PlainText
                            text: SystemMonitorService.swapUsage + "%"
                            font.family: root.monoFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: root.metricValueColor(SystemMonitorService.swapUsage)
                            horizontalAlignment: Text.AlignRight

                            Behavior on color {
                                ColorAnimation { duration: Config.animDuration }
                            }
                        }
                    }

                    PrecisionRail {
                        value: SystemMonitorService.swapUsage
                        accessibleLabel: "Swap usage, " + SystemMonitorService.swapUsage + " percent"
                    }
                }

                // DISK
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: "DISK"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 1.3
                            color: Config.mutedColor
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: SystemMonitorService.diskUsed + " / " + SystemMonitorService.diskTotal + " GiB"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            color: Config.subtextColor
                        }

                        Text {
                            Layout.preferredWidth: 36
                            textFormat: Text.PlainText
                            text: SystemMonitorService.diskUsage + "%"
                            font.family: root.monoFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: root.metricValueColor(SystemMonitorService.diskUsage)
                            horizontalAlignment: Text.AlignRight

                            Behavior on color {
                                ColorAnimation { duration: Config.animDuration }
                            }
                        }
                    }

                    PrecisionRail {
                        value: SystemMonitorService.diskUsage
                        accessibleLabel: "Disk usage, " + SystemMonitorService.diskUsage + " percent"
                    }
                }
            }

            // ---- GPU SECTION ----
            Hairline {
                visible: root.hasGpu
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: root.hasGpu
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        opacity: SystemMonitorService.gpuMonitorEnabled ? 1.0 : 0.6

                        Behavior on opacity {
                            NumberAnimation { duration: Config.animDuration }
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: "GPU"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.letterSpacing: 1.3
                            color: Config.mutedColor
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: (SystemMonitorService.gpuMonitorEnabled && SystemMonitorService.gpuTempKnown)
                                ? SystemMonitorService.gpuTemp + "°C" : "—"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: (SystemMonitorService.gpuMonitorEnabled && SystemMonitorService.gpuTempKnown)
                                ? root.tempColor(SystemMonitorService.gpuTemp) : Config.mutedColor

                            Behavior on color {
                                ColorAnimation { duration: Config.animDuration }
                            }
                        }

                        Text {
                            Layout.preferredWidth: 34
                            textFormat: Text.PlainText
                            text: (SystemMonitorService.gpuMonitorEnabled && SystemMonitorService.gpuUsageKnown)
                                ? SystemMonitorService.gpuUsage + "%" : "—"
                            font.family: root.monoFont
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: (SystemMonitorService.gpuMonitorEnabled && SystemMonitorService.gpuUsageKnown)
                                ? root.metricValueColor(SystemMonitorService.gpuUsage) : Config.mutedColor
                            horizontalAlignment: Text.AlignRight

                            Behavior on color {
                                ColorAnimation { duration: Config.animDuration }
                            }
                        }
                    }

                    QsSwitch {
                        scale: 0.78
                        checked: SystemMonitorService.gpuMonitorEnabled
                        onToggled: SystemMonitorService.toggleGpuMonitor()
                    }
                }

                PrecisionRail {
                    visible: SystemMonitorService.gpuMonitorEnabled
                    value: SystemMonitorService.gpuUsageKnown ? SystemMonitorService.gpuUsage : 0
                    accessibleLabel: "GPU usage, " + SystemMonitorService.gpuUsage + " percent"
                }
            }

            Hairline {}

            // ---- NETWORK STRIP ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 6

                    Text {
                        textFormat: Text.PlainText
                        text: "↓"
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Config.successColor
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: SystemMonitorService.networkDown
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Config.textColor
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 16
                    Layout.alignment: Qt.AlignVCenter
                    color: root.hairline
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 6

                    Text {
                        textFormat: Text.PlainText
                        text: "↑"
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Config.accentColor
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: SystemMonitorService.networkUp
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Config.textColor
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideRight
                    }
                }
            }
        }

        // ==================== PROCESSES VIEW ====================
        ColumnLayout {
            id: procsPane
            width: tabViewport.width
            readonly property bool active: root.activeTab === "procs"
            x: active ? 0 : 14
            opacity: active ? 1.0 : 0.0
            visible: opacity > 0.01
            enabled: active
            spacing: 10

            Behavior on x {
                NumberAnimation {
                    duration: Config.animPage - 20
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Config.appleCurve
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: Config.animPage - 40
                    easing.type: Easing.OutCubic
                }
            }

            // Sort bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: "TOP PROCESSES"
                    font.family: root.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.letterSpacing: 1.3
                    color: Config.mutedColor
                }

                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: sortRow.implicitWidth
                    radius: 4
                    color: "transparent"
                    border.width: 1
                    border.color: root.hairlineStrong
                    clip: true

                    RowLayout {
                        id: sortRow
                        anchors.fill: parent
                        spacing: 0

                        FlatToggleButton {
                            label: "CPU"
                            selected: SystemMonitorService.processSortBy === "cpu"
                            compact: true
                            onActivated: SystemMonitorService.setProcessSort("cpu")
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.fillHeight: true
                            color: root.hairline
                        }

                        FlatToggleButton {
                            label: "MEM"
                            selected: SystemMonitorService.processSortBy === "mem"
                            compact: true
                            onActivated: SystemMonitorService.setProcessSort("mem")
                        }
                    }
                }
            }

            // Box-free Swiss table
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                // Header row
                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 6
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: "Process"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: Config.mutedColor
                    }

                    Text {
                        Layout.preferredWidth: 50
                        textFormat: Text.PlainText
                        text: "PID"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: Config.mutedColor
                        horizontalAlignment: Text.AlignRight
                    }

                    Text {
                        Layout.preferredWidth: 52
                        textFormat: Text.PlainText
                        text: "CPU"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: SystemMonitorService.processSortBy === "cpu"
                            ? Config.accentColor : Config.mutedColor
                        horizontalAlignment: Text.AlignRight
                    }

                    Text {
                        Layout.preferredWidth: 72
                        textFormat: Text.PlainText
                        text: "MEM"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: SystemMonitorService.processSortBy === "mem"
                            ? Config.accentColor : Config.mutedColor
                        horizontalAlignment: Text.AlignRight
                    }
                }

                // 1px hairline header rule
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: root.hairlineStrong
                }

                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 16
                    Layout.bottomMargin: 12
                    visible: SystemMonitorService.topProcesses.length === 0
                    textFormat: Text.PlainText
                    text: "Sampling..."
                    font.family: root.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: Config.mutedColor
                    horizontalAlignment: Text.AlignHCenter
                }

                Repeater {
                    model: SystemMonitorService.topProcesses

                    delegate: ColumnLayout {
                        id: procRow
                        required property var modelData
                        required property int index

                        readonly property bool sortByMem: SystemMonitorService.processSortBy === "mem"

                        Layout.fillWidth: true
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 8
                            Layout.bottomMargin: 8
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: procRow.modelData.name
                                font.family: Config.font
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Config.textColor
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.preferredWidth: 50
                                textFormat: Text.PlainText
                                text: procRow.modelData.pid
                                font.family: root.monoFont
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: Config.mutedColor
                                horizontalAlignment: Text.AlignRight
                            }

                            Text {
                                Layout.preferredWidth: 52
                                textFormat: Text.PlainText
                                text: procRow.modelData.cpu.toFixed(1) + "%"
                                font.family: root.monoFont
                                font.pixelSize: 12
                                font.weight: !procRow.sortByMem ? Font.DemiBold : Font.Medium
                                color: !procRow.sortByMem
                                    ? root.metricValueColor(Math.round(procRow.modelData.cpu))
                                    : Config.subtextColor
                                horizontalAlignment: Text.AlignRight
                            }

                            Text {
                                Layout.preferredWidth: 72
                                textFormat: Text.PlainText
                                text: procRow.modelData.memLabel
                                font.family: root.monoFont
                                font.pixelSize: 12
                                font.weight: procRow.sortByMem ? Font.DemiBold : Font.Medium
                                color: procRow.sortByMem
                                    ? Config.accentColor
                                    : Config.textColor
                                horizontalAlignment: Text.AlignRight
                            }
                        }

                        // Subtle 1px row divider
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            visible: procRow.index < SystemMonitorService.topProcesses.length - 1
                            color: root.rowDivider
                        }
                    }
                }
            }
        }
        }
    }

    // ========================================================================
    // 1PX HORIZONTAL HAIRLINE RULE
    // ========================================================================
    component Hairline: Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: root.hairline
    }

    // ========================================================================
    // PRECISION HAIRLINE RAIL (BRAUN / DIETER RAMS)
    // ========================================================================
    component PrecisionRail: Item {
        id: rail

        required property int value
        property string accessibleLabel: ""

        readonly property real fillRatio: Math.max(0.0, Math.min(1.0, value / 100.0))
        readonly property color fillColor: root.railColor(value)

        Layout.fillWidth: true
        Layout.preferredHeight: 14

        Accessible.role: Accessible.ProgressBar
        Accessible.name: rail.accessibleLabel

        // Razor-thin 3px track
        Rectangle {
            id: railTrack
            anchors.left: parent.left
            anchors.right: parent.right
            y: 3
            height: 3
            radius: 1
            color: Qt.alpha(Config.textColor, 0.12)

            Rectangle {
                id: railFill
                width: railTrack.width * rail.fillRatio
                height: parent.height
                radius: 1
                color: rail.fillColor

                Behavior on width {
                    NumberAnimation {
                        duration: Config.animDuration
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on color {
                    ColorAnimation { duration: Config.animDuration }
                }
            }
        }

        // Crisp 9px tall 1.5px wide vertical needle cap at live fill endpoint
        Rectangle {
            width: 1.5
            height: 9
            radius: 0.75
            x: Math.max(0, Math.min(railTrack.width - width, railFill.width - width / 2))
            y: railTrack.y - 3
            color: rail.value >= 75 ? rail.fillColor : Config.textColor

            Behavior on color {
                ColorAnimation { duration: Config.animDuration }
            }
        }

        // Subtle 2px hairline ruler ticks at 25% / 50% / 75%
        Repeater {
            model: [0.25, 0.5, 0.75]

            delegate: Rectangle {
                required property real modelData
                width: 1
                height: 2
                x: Math.round(railTrack.width * modelData)
                y: railTrack.y + railTrack.height + 3
                color: Qt.alpha(Config.textColor, 0.18)
            }
        }
    }

    // ========================================================================
    // FLAT HAIRLINE SEGMENTED TOGGLE BUTTON
    // ========================================================================
    component FlatToggleButton: Rectangle {
        id: btn

        required property string label
        required property bool selected
        property bool compact: false
        property bool usePill: false
        signal activated()

        readonly property bool hovered: btnMouse.containsMouse

        Layout.fillHeight: true
        implicitWidth: btnLabel.implicitWidth + (compact ? 16 : 20)

        color: {
            if (selected)
                return usePill ? "transparent" : Config.activeIndicatorBg;
            if (hovered)
                return Qt.alpha(Config.textColor, 0.08);
            return "transparent";
        }

        Behavior on color {
            ColorAnimation { duration: Config.animMicro }
        }

        Accessible.role: Accessible.Button
        Accessible.name: btn.label

        Text {
            id: btnLabel
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: btn.label
            font.family: btn.compact ? root.monoFont : Config.font
            font.pixelSize: 11
            font.weight: btn.selected ? Font.DemiBold : Font.Medium
            color: {
                if (btn.selected)
                    return Config.activeIndicatorFg;
                if (btn.hovered)
                    return Config.textColor;
                return Config.mutedColor;
            }

            Behavior on color {
                ColorAnimation { duration: Config.animDurationShort }
            }
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.activated()
        }
    }
}
