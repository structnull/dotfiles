pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import qs.config
import qs.services
import "../../components/"

QsPopupWindow {
    id: root

    popupWidth: 416
    popupMaxHeight: 520
    anchorSide: "right"
    contentImplicitHeight: batteryContent.implicitHeight

    property bool _detailsRegistered: false

    function syncDetailsConsumer() {
        if (_detailsRegistered === visible)
            return;
        _detailsRegistered = visible;
        if (visible)
            BatteryService.acquireDetails();
        else
            BatteryService.releaseDetails();
    }

    onVisibleChanged: {
        if (visible)
            hoveredBarIndex = -1;
        syncDetailsConsumer();
    }
    Component.onCompleted: syncDetailsConsumer()
    Component.onDestruction: {
        if (_detailsRegistered)
            BatteryService.releaseDetails();
    }

    property int hoveredBarIndex: -1

    readonly property string monoFont: "JetBrainsMono Nerd Font"

    // Minimalist instrument tokens driven 100% by Matugen / Config
    readonly property color signalColor: Config.accentColor
    readonly property color hairline: Qt.alpha(Config.textColor, 0.10)
    readonly property color subtleLine: Qt.alpha(Config.textColor, 0.06)
    readonly property color trackColor: Qt.alpha(Config.textColor, 0.12)
    readonly property color rulerTickColor: Qt.alpha(Config.textColor, 0.20)

    readonly property color stateColor: {
        if (!BatteryService.hasBattery)
            return Config.accentColor;
        if (BatteryService.isLow)
            return Config.errorColor;
        if (BatteryService.isCharging || BatteryService.isFull || BatteryService.isChargeLimited)
            return Config.successColor;
        if (BatteryService.percentage <= 30)
            return Config.warningColor;
        return Config.textColor;
    }

    readonly property color stateLedColor: {
        if (!BatteryService.hasBattery)
            return Config.accentColor;
        if (BatteryService.isLow)
            return Config.errorColor;
        if (BatteryService.isCharging || BatteryService.isFull || BatteryService.isChargeLimited)
            return Config.successColor;
        return root.signalColor;
    }

    readonly property string statusSubtitle: {
        if (!BatteryService.hasBattery)
            return BatteryService.isPlugged ? "EXTERNAL POWER" : "NO BATTERY";
        if (BatteryService.isChargeLimited)
            return "CHARGE LIMIT · " + BatteryService.chargeEndThreshold + "%";
        if (BatteryService.isFull)
            return "FULLY CHARGED";
        if (BatteryService.isCharging)
            return "CHARGING";
        if (BatteryService.isLow)
            return "LOW BATTERY";
        if (BatteryService.isDischarging)
            return "DISCHARGING";
        return BatteryService.statusText.toUpperCase();
    }

    readonly property string batterySizeValue: {
        const full = BatteryService.energyFullWh;
        const design = BatteryService.energyFullDesignWh;
        if (full > 0 && design > 0)
            return Math.round(full) + "/" + Math.round(design) + "Wh";
        if (design > 0)
            return Math.round(design) + "Wh";
        if (full > 0)
            return Math.round(full) + "Wh";
        return "—";
    }

    readonly property color healthColor: {
        const h = BatteryService.healthPercent;
        if (h <= 0)
            return Config.mutedColor;
        if (h >= 80)
            return Config.successColor;
        if (h >= 60)
            return Config.warningColor;
        return Config.errorColor;
    }

    readonly property string timeMetricLabel: BatteryService.isDischarging ? "TIME LEFT" : "TIME TO FULL"

    readonly property string timeMetricValue: {
        if (!BatteryService.hasBattery)
            return "—";
        if (BatteryService.isCharging && BatteryService.timeToFullSeconds > 0)
            return BatteryService.formatDuration(BatteryService.timeToFullSeconds);
        if (BatteryService.isDischarging && BatteryService.timeToEmptySeconds > 0)
            return BatteryService.formatDuration(BatteryService.timeToEmptySeconds);
        return "—";
    }

    readonly property string powerMetricLabel: {
        if (BatteryService.isCharging)
            return "CHARGING";
        if (BatteryService.isDischarging)
            return "DRAW";
        return "POWER";
    }

    readonly property string powerMetricValue: {
        if (!BatteryService.hasBattery)
            return "—";
        if (BatteryService.powerRateKnown) {
            const prefix = BatteryService.isCharging ? "+" : "-";
            return prefix + BatteryService.powerRateW.toFixed(1) + "W";
        }
        if (BatteryService.isChargeLimited)
            return "HOLD";
        return "—";
    }

    // 24-hour buckets
    readonly property var hourlyBuckets: {
        const list = BatteryService.hourlyHistory;
        if (list && list.length === 24)
            return list;
        const placeholder = [];
        for (let i = 0; i < 24; ++i) {
            placeholder.push({
                hour: i,
                label: (i < 10 ? "0" : "") + i + ":00",
                percentage: i === 23 ? BatteryService.percentage : 0,
                active: i === 23,
                charging: i === 23 && (BatteryService.isCharging || BatteryService.isPlugged),
                state: i === 23 ? (BatteryService.isCharging ? "charging" : "plugged") : "empty",
                hasData: i === 23
            });
        }
        return placeholder;
    }

    readonly property var hoveredBucket: (hoveredBarIndex >= 0 && hoveredBarIndex < hourlyBuckets.length)
        ? hourlyBuckets[hoveredBarIndex] : null

    function bucketStateLabel(bucket) {
        if (!bucket || !bucket.hasData)
            return "NO DATA";
        if (!bucket.active)
            return "IDLE";
        if (bucket.state === "charging")
            return "CHARGING";
        if (bucket.state === "discharging")
            return "DISCHARGING";
        return "PLUGGED IN";
    }

    function profileForIndex(index: int): int {
        if (index === 0)
            return PowerProfile.PowerSaver;
        if (index === 2)
            return PowerProfile.Performance;
        return PowerProfile.Balanced;
    }

    function profileLabel(profile: int): string {
        if (profile === PowerProfile.PowerSaver)
            return "Power-saver";
        if (profile === PowerProfile.Performance)
            return "Performance";
        return "Balanced";
    }

    function profileIcon(profile: int): string {
        if (profile === PowerProfile.PowerSaver)
            return "󰌪";
        if (profile === PowerProfile.Performance)
            return "󰓅";
        return "󰾅";
    }

    ColumnLayout {
        id: batteryContent
        width: parent.width
        spacing: 14

        // ==================== HEADER ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                Layout.alignment: Qt.AlignVCenter
                textFormat: Text.PlainText
                text: BatteryService.getBatteryIcon()
                font.family: Config.font
                font.pixelSize: 22
                color: root.stateColor
                Accessible.ignored: true

                Behavior on color {
                    ColorAnimation { duration: Config.animDuration }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    textFormat: Text.PlainText
                    text: BatteryService.hasBattery ? "Battery" : "Power"
                    font.family: Config.font
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    color: Config.textColor
                }

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: root.statusSubtitle
                    font.family: root.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.letterSpacing: 1.2
                    color: (BatteryService.isLow || BatteryService.isCharging || BatteryService.isChargeLimited)
                        ? root.stateLedColor : Config.mutedColor
                    elide: Text.ElideRight

                    Behavior on color {
                        ColorAnimation { duration: Config.animDuration }
                    }
                }
            }

            Row {
                spacing: 1
                Layout.alignment: Qt.AlignVCenter

                Text {
                    id: pctValueText
                    textFormat: Text.PlainText
                    text: BatteryService.hasBattery ? String(BatteryService.percentage) : (BatteryService.isPlugged ? "AC" : "—")
                    font.family: root.monoFont
                    font.pixelSize: 32
                    font.weight: Font.Bold
                    color: Config.textColor
                    Accessible.role: Accessible.StaticText
                    Accessible.name: BatteryService.hasBattery
                        ? BatteryService.percentage + " percent battery" : text
                }

                Text {
                    visible: BatteryService.hasBattery
                    anchors.baseline: pctValueText.baseline
                    textFormat: Text.PlainText
                    text: "%"
                    font.family: root.monoFont
                    font.pixelSize: 16
                    font.weight: Font.Medium
                    color: Config.mutedColor
                }
            }
        }

        // ==================== PRECISION CHARGE RAIL ====================
        Item {
            id: chargeRail
            Layout.fillWidth: true
            Layout.preferredHeight: 16
            visible: BatteryService.hasBattery

            readonly property real ratio: Math.max(0, Math.min(1, BatteryService.percentage / 100))
            readonly property bool hasThreshold: BatteryService.chargeThresholdSupported
                && BatteryService.chargeEndThreshold > 0
                && BatteryService.chargeEndThreshold < 100
            readonly property real thresholdRatio: hasThreshold
                ? Math.max(0, Math.min(1, BatteryService.chargeEndThreshold / 100))
                : 0

            Accessible.role: Accessible.ProgressBar
            Accessible.name: "Battery charge, " + BatteryService.percentage + " percent"

            // Razor-thin 3px track
            Rectangle {
                id: railTrack
                anchors.left: parent.left
                anchors.right: parent.right
                y: 4
                height: 3
                radius: 1.5
                color: root.trackColor
            }

            // Animated fill
            Rectangle {
                id: railFill
                anchors.left: railTrack.left
                anchors.verticalCenter: railTrack.verticalCenter
                height: 3
                radius: 1.5
                width: railTrack.width * chargeRail.ratio
                color: root.stateColor

                Behavior on width {
                    NumberAnimation { duration: Config.animDuration; easing.type: Easing.OutCubic }
                }
                Behavior on color {
                    ColorAnimation { duration: Config.animDurationShort }
                }
            }

            // Charge limit threshold marker tick
            Rectangle {
                visible: chargeRail.hasThreshold
                anchors.verticalCenter: railTrack.verticalCenter
                x: Math.max(0, Math.min(railTrack.width - width, railTrack.width * chargeRail.thresholdRatio - width * 0.5))
                width: 1.5
                height: 9
                color: Config.accentColor
            }

            // Crisp vertical needle cap at current charge %
            Rectangle {
                anchors.verticalCenter: railTrack.verticalCenter
                x: Math.max(0, Math.min(railTrack.width - width, railFill.width - width * 0.5))
                width: 1.5
                height: 9
                color: root.stateColor

                Behavior on color {
                    ColorAnimation { duration: Config.animDurationShort }
                }
            }

            // Subtle 25% / 50% / 75% hairline ruler ticks underneath
            Repeater {
                model: [0.25, 0.5, 0.75]

                delegate: Rectangle {
                    required property real modelData
                    x: Math.round(railTrack.width * modelData)
                    y: railTrack.y + railTrack.height + 5
                    width: 1
                    height: 2
                    color: root.rulerTickColor
                }
            }
        }

        // ==================== DIVIDER ====================
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            visible: BatteryService.hasBattery
            color: root.hairline
        }

        // ==================== 2x2 TELEMETRY GRID ====================
        RowLayout {
            id: telemetryGrid
            Layout.fillWidth: true
            visible: BatteryService.hasBattery
            spacing: 16

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: "CAPACITY"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.letterSpacing: 0.8
                        color: Config.mutedColor
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: root.batterySizeValue
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Config.textColor
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: "HEALTH"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.letterSpacing: 0.8
                        color: Config.mutedColor
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: BatteryService.healthPercent > 0 ? BatteryService.healthPercent + "%" : "—"
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: root.healthColor
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: root.hairline
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: root.timeMetricLabel
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.letterSpacing: 0.8
                        color: Config.mutedColor
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: root.timeMetricValue
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: root.timeMetricValue === "—" ? Config.mutedColor : Config.textColor
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: root.powerMetricLabel
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.letterSpacing: 0.8
                        color: Config.mutedColor
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: root.powerMetricValue
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: {
                            if (root.powerMetricValue === "—")
                                return Config.mutedColor;
                            if (BatteryService.isCharging)
                                return Config.successColor;
                            if (BatteryService.isDischarging && BatteryService.powerRateKnown)
                                return Config.warningColor;
                            return Config.textColor;
                        }
                    }
                }
            }
        }

        // ==================== DIVIDER ====================
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            visible: BatteryService.hasBattery
            color: root.hairline
        }

        // ==================== 24H BATTERY HISTORY ====================
        ColumnLayout {
            Layout.fillWidth: true
            visible: BatteryService.hasBattery
            spacing: 10

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: {
                    if (root.hoveredBucket) {
                        const b = root.hoveredBucket;
                        const pctStr = b.hasData ? (b.percentage + "%") : "—";
                        return b.label + " · " + pctStr + " · " + root.bucketStateLabel(b);
                    }
                    return "BATTERY HISTORY";
                }
                font.family: root.monoFont
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: root.hoveredBucket ? 0.6 : 1.5
                color: root.hoveredBucket ? root.signalColor : Config.mutedColor
                elide: Text.ElideRight
            }

            // Box-free high data-ink 24-hour bar chart
            Item {
                id: historyChart
                Layout.fillWidth: true
                Layout.preferredHeight: 57

                readonly property int plotHeight: 56

                // Subtle 50% reference hairline
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: Math.round(historyChart.plotHeight * 0.5)
                    height: 1
                    color: root.subtleLine
                }

                // Single 1px hairline baseline
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: historyChart.plotHeight
                    height: 1
                    color: root.hairline
                }

                RowLayout {
                    anchors.fill: parent
                    spacing: 4

                    Repeater {
                        model: 24

                        delegate: Item {
                            id: barColumn
                            required property int index

                            readonly property var bucket: root.hourlyBuckets[index] ?? ({ hasData: false, percentage: 0, charging: false, active: false })
                            readonly property bool isHovered: root.hoveredBarIndex === index
                            readonly property bool anyHovered: root.hoveredBarIndex >= 0
                            readonly property real fillRatio: bucket.hasData
                                ? Math.max(0.06, Math.min(1.0, bucket.percentage / 100))
                                : 0

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            opacity: anyHovered && !isHovered ? 0.42 : 1.0

                            Behavior on opacity {
                                NumberAnimation { duration: Config.animDurationShort }
                            }

                            // Slim bar rising from baseline (zero background slot box)
                            Rectangle {
                                visible: barColumn.bucket.hasData
                                anchors.left: parent.left
                                anchors.right: parent.right
                                y: historyChart.plotHeight - height
                                height: Math.max(3, Math.round(historyChart.plotHeight * barColumn.fillRatio))
                                radius: 1
                                color: {
                                    if (barColumn.isHovered)
                                        return Config.accentColor;
                                    if (barColumn.bucket.charging)
                                        return Qt.alpha(Config.accentColor, 0.78);
                                    if (!barColumn.bucket.active)
                                        return Qt.alpha(Config.textColor, 0.22);
                                    return Qt.alpha(Config.textColor, 0.78);
                                }

                                Behavior on color {
                                    ColorAnimation { duration: Config.animDurationShort }
                                }
                                Behavior on height {
                                    NumberAnimation { duration: Config.animDuration; easing.type: Easing.OutCubic }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                onEntered: root.hoveredBarIndex = barColumn.index
                                onExited: {
                                    if (root.hoveredBarIndex === barColumn.index)
                                        root.hoveredBarIndex = -1;
                                }
                            }
                        }
                    }
                }
            }

            // 24h summary footer
            RowLayout {
                Layout.fillWidth: true
                spacing: 20

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: "SCREEN ON (24H)"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.letterSpacing: 0.7
                        color: Config.mutedColor
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: BatteryService.formatDuration(BatteryService.screenOn24hSeconds)
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Config.textColor
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: "USED (24H)"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.letterSpacing: 0.7
                        color: Config.mutedColor
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: BatteryService.hasHourlyHistory ? BatteryService.used24hPercent + "%" : "—"
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Config.textColor
                    }
                }
            }
        }

        // ==================== DIVIDER ====================
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: root.hairline
        }

        // ==================== POWER PROFILE STRIP ====================
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 9

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: "POWER PROFILE"
                font.family: root.monoFont
                font.pixelSize: 11
                font.weight: Font.Bold
                font.letterSpacing: 1.5
                color: Config.mutedColor
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                spacing: 6

                Repeater {
                    model: 3

                    delegate: Rectangle {
                        id: keycap
                        required property int index

                        readonly property int profile: root.profileForIndex(index)
                        readonly property bool selected: PowerProfiles.profile === profile
                        readonly property bool disabled: index === 2 && !PowerProfiles.hasPerformanceProfile
                        readonly property bool hovered: keyMouse.containsMouse

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 4
                        clip: true

                        color: {
                            if (disabled)
                                return "transparent";
                            if (selected)
                                return Config.activeIndicatorBg;
                            if (hovered)
                                return Qt.alpha(Config.textColor, 0.08);
                            return "transparent";
                        }

                        border.width: 1
                        border.color: {
                            if (disabled)
                                return Qt.alpha(Config.textColor, 0.05);
                            if (selected)
                                return Config.activeIndicatorBg;
                            return Qt.alpha(Config.textColor, 0.12);
                        }

                        scale: keyMouse.pressed && !disabled ? 0.98 : 1.0

                        Behavior on color {
                            ColorAnimation { duration: Config.animDurationShort }
                        }
                        Behavior on border.color {
                            ColorAnimation { duration: Config.animDurationShort }
                        }
                        Behavior on scale {
                            NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                        }

                        Accessible.role: Accessible.Button
                        Accessible.name: root.profileLabel(keycap.profile) + " power profile"

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                textFormat: Text.PlainText
                                text: root.profileIcon(keycap.profile)
                                font.family: Config.font
                                font.pixelSize: 13
                                color: {
                                    if (keycap.disabled)
                                        return Qt.alpha(Config.textColor, 0.6);
                                    if (keycap.selected)
                                        return Config.activeIndicatorFg;
                                    return Config.subtextColor;
                                }

                                Behavior on color {
                                    ColorAnimation { duration: Config.animDurationShort }
                                }
                            }

                            Text {
                                textFormat: Text.PlainText
                                text: root.profileLabel(keycap.profile)
                                font.family: Config.font
                                font.pixelSize: 11
                                font.weight: keycap.selected ? Font.DemiBold : Font.Medium
                                color: {
                                    if (keycap.disabled)
                                        return Qt.alpha(Config.textColor, 0.6);
                                    if (keycap.selected)
                                        return Config.activeIndicatorFg;
                                    return Config.subtextColor;
                                }

                                Behavior on color {
                                    ColorAnimation { duration: Config.animDurationShort }
                                }
                            }
                        }

                        MouseArea {
                            id: keyMouse
                            anchors.fill: parent
                            enabled: !keycap.disabled
                            hoverEnabled: true
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: PowerProfiles.profile = keycap.profile
                        }
                    }
                }
            }
        }
    }
}
