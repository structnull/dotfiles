pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import qs.config
import qs.services
import "../../components/"

QsPopupWindow {
    id: root

    popupWidth: 360
    popupMaxHeight: 540
    anchorSide: "left"
    contentImplicitHeight: calendarContent.implicitHeight

    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property color hairline: Qt.alpha(Config.textColor, 0.10)
    readonly property color subtleLine: Qt.alpha(Config.textColor, 0.08)
    readonly property color trackColor: Qt.alpha(Config.textColor, 0.12)
    readonly property color rulerTickColor: Qt.alpha(Config.textColor, 0.20)

    property string activeTab: "calendar"
    readonly property date today: TimeService.date
    property int displayMonth: today.getMonth()
    property int displayYear: today.getFullYear()
    property date selectedDate: new Date(today.getFullYear(), today.getMonth(), today.getDate())

    readonly property bool isCurrentMonthView: displayMonth === today.getMonth() && displayYear === today.getFullYear()

    function twoDigits(n: int): string {
        return (n < 10 ? "0" : "") + n;
    }

    function isSameDay(a: date, b: date): bool {
        return a.getFullYear() === b.getFullYear()
            && a.getMonth() === b.getMonth()
            && a.getDate() === b.getDate();
    }

    function isoWeek(d: date): int {
        const utc = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        const dayNum = utc.getUTCDay() || 7;
        utc.setUTCDate(utc.getUTCDate() + 4 - dayNum);
        const yearStart = new Date(Date.UTC(utc.getUTCFullYear(), 0, 1));
        return Math.ceil((((utc.getTime() - yearStart.getTime()) / 86400000) + 1) / 7);
    }

    function dayOfYear(d: date): int {
        const start = Date.UTC(d.getFullYear(), 0, 0);
        const current = Date.UTC(d.getFullYear(), d.getMonth(), d.getDate());
        return Math.floor((current - start) / 86400000);
    }

    function daysInYear(d: date): int {
        const y = d.getFullYear();
        return ((y % 4 === 0 && y % 100 !== 0) || (y % 400 === 0)) ? 366 : 365;
    }

    function relativeDayLabel(d: date): string {
        const a = Date.UTC(today.getFullYear(), today.getMonth(), today.getDate());
        const b = Date.UTC(d.getFullYear(), d.getMonth(), d.getDate());
        const diff = Math.round((b - a) / 86400000);
        if (diff === 0)
            return "Today";
        if (diff === 1)
            return "Tomorrow";
        if (diff === -1)
            return "Yesterday";
        if (diff > 1)
            return "in " + diff + " days";
        return Math.abs(diff) + " days ago";
    }

    function resetToToday(): void {
        displayMonth = today.getMonth();
        displayYear = today.getFullYear();
        selectedDate = new Date(today.getFullYear(), today.getMonth(), today.getDate());
    }

    function selectDate(d: date): void {
        selectedDate = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        Quickshell.clipboardText = Qt.formatDate(selectedDate, "dd-MM-yyyy");
        if (d.getMonth() !== displayMonth || d.getFullYear() !== displayYear) {
            displayMonth = d.getMonth();
            displayYear = d.getFullYear();
        }
    }

    function previousMonth(): void {
        if (displayMonth === 0) {
            displayMonth = 11;
            displayYear--;
        } else {
            displayMonth--;
        }
    }

    function nextMonth(): void {
        if (displayMonth === 11) {
            displayMonth = 0;
            displayYear++;
        } else {
            displayMonth++;
        }
    }

    function copyTime(): void {
        Quickshell.clipboardText = TimeService.format("HH:mm");
    }

    onVisibleChanged: {
        if (visible)
            resetToToday();
    }

    SystemClock {
        id: gaugeClock
        enabled: root.visible
        precision: SystemClock.Seconds
    }

    ColumnLayout {
        id: calendarContent
        width: parent.width
        spacing: 12

        // ==================== HEADER: SWISS ASYMMETRIC CLOCK + DATE TELEMETRY ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Item {
                id: clockReadout
                implicitWidth: clockRow.implicitWidth
                implicitHeight: clockRow.implicitHeight
                Layout.alignment: Qt.AlignVCenter

                Accessible.role: Accessible.Button
                Accessible.name: "Copy current time " + TimeService.format("HH:mm")

                Row {
                    id: clockRow
                    spacing: 2

                    Text {
                        id: clockMainText
                        textFormat: Text.PlainText
                        text: TimeService.format("hh:mm")
                        font.family: root.monoFont
                        font.pixelSize: 36
                        font.weight: Font.Bold
                        color: clockMouse.containsMouse ? Config.accentColor : Config.textColor

                        Behavior on color {
                            ColorAnimation { duration: Config.animDurationShort }
                        }
                    }

                    Text {
                        anchors.baseline: clockMainText.baseline
                        textFormat: Text.PlainText
                        text: ":" + root.twoDigits(gaugeClock.seconds) + " " + TimeService.format("AP")
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Config.mutedColor
                    }
                }

                MouseArea {
                    id: clockMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.copyTime()
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 3

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    textFormat: Text.PlainText
                    text: Qt.formatDate(root.today, "ddd, dd MMM yyyy")
                    font.family: Config.font
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Config.textColor
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    textFormat: Text.PlainText
                    text: "W" + root.twoDigits(root.isoWeek(root.today))
                        + " · D" + root.dayOfYear(root.today)
                        + "/" + root.daysInYear(root.today)
                    font.family: root.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.letterSpacing: 0.4
                    color: Config.mutedColor
                    elide: Text.ElideRight
                }
            }
        }

        // ==================== MODE SWITCHER (CALENDAR | TIMER) ====================
        Rectangle {
            id: modeSwitcher
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            radius: 5
            color: "transparent"
            border.width: 1
            border.color: root.hairline

            // Gliding segmented control pill
            Rectangle {
                id: modePill
                y: 2
                height: parent.height - 4
                width: Math.max(0, (parent.width - 6) / 2)
                x: root.activeTab === "calendar" ? 2 : (parent.width - width - 2)
                radius: 3
                color: Config.activeIndicatorBg

                Behavior on x {
                    NumberAnimation {
                        duration: Config.animPage
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Config.appleCurve
                    }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 2
                spacing: 2

                Repeater {
                    model: [
                        { key: "calendar", label: "Calendar" },
                        { key: "timer", label: "Timer" }
                    ]

                    delegate: Rectangle {
                        id: modeTab
                        required property var modelData
                        readonly property bool isActive: root.activeTab === modelData.key
                        readonly property bool showRunningTime: modelData.key === "timer"
                            && !isActive
                            && TimeService.timerRunning

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 3
                        color: (!isActive && modeMouse.containsMouse)
                            ? Qt.alpha(Config.textColor, 0.08)
                            : "transparent"

                        Behavior on color {
                            ColorAnimation { duration: Config.animMicro }
                        }

                        Accessible.role: Accessible.PageTab
                        Accessible.name: modelData.label

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: modeTab.showRunningTime
                                ? ("Timer · " + TimeService.timerFormatted)
                                : modeTab.modelData.label
                            font.family: modeTab.showRunningTime ? root.monoFont : Config.font
                            font.pixelSize: 11
                            font.weight: modeTab.isActive ? Font.DemiBold : Font.Medium
                            color: {
                                if (modeTab.isActive)
                                    return Config.activeIndicatorFg;
                                if (modeTab.showRunningTime)
                                    return Config.accentColor;
                                return Config.subtextColor;
                            }

                            Behavior on color {
                                ColorAnimation { duration: Config.animMicro }
                            }
                        }

                        MouseArea {
                            id: modeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.activeTab = modeTab.modelData.key
                        }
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

        // ==================== TAB VIEWPORT (SMOOTH CROSSFADE + SLIDE) ====================
        Item {
            id: tabViewport
            Layout.fillWidth: true
            Layout.preferredHeight: root.activeTab === "calendar"
                ? calendarPane.implicitHeight
                : timerPane.implicitHeight
            clip: true

            // ==================== TAB 1: CALENDAR ====================
            ColumnLayout {
                id: calendarPane
                width: tabViewport.width
                readonly property bool active: root.activeTab === "calendar"
                x: active ? 0 : -14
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

            // Month Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    textFormat: Text.PlainText
                    text: Qt.formatDate(new Date(root.displayYear, root.displayMonth, 1), "MMMM yyyy")
                    font.family: Config.font
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Config.textColor
                }

                Rectangle {
                    visible: !root.isCurrentMonthView
                    Layout.preferredHeight: 22
                    Layout.preferredWidth: todayJumpText.implicitWidth + 14
                    radius: 4
                    color: todayJumpMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"
                    border.width: 1
                    border.color: todayJumpMouse.containsMouse ? Qt.alpha(Config.textColor, 0.28) : root.hairline

                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }

                    Accessible.role: Accessible.Button
                    Accessible.name: "Jump to today"

                    Text {
                        id: todayJumpText
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "Today"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: Config.textColor
                    }

                    MouseArea {
                        id: todayJumpMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.resetToToday()
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // Previous Month Button
                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 4
                    color: prevMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"
                    border.width: 1
                    border.color: prevMouse.containsMouse ? Qt.alpha(Config.textColor, 0.28) : root.hairline

                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }

                    Accessible.role: Accessible.Button
                    Accessible.name: "Previous month"

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "‹"
                        font.family: root.monoFont
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        color: Config.textColor
                    }

                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.previousMonth()
                    }
                }

                // Next Month Button
                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 4
                    color: nextMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"
                    border.width: 1
                    border.color: nextMouse.containsMouse ? Qt.alpha(Config.textColor, 0.28) : root.hairline

                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }

                    Accessible.role: Accessible.Button
                    Accessible.name: "Next month"

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "›"
                        font.family: root.monoFont
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        color: Config.textColor
                    }

                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.nextMonth()
                    }
                }
            }

            // Box-free Architectural Swiss Calendar Grid
            Item {
                Layout.fillWidth: true
                implicitHeight: gridColumn.implicitHeight

                ColumnLayout {
                    id: gridColumn
                    width: parent.width
                    spacing: 8

                    DayOfWeekRow {
                        Layout.fillWidth: true
                        locale: grid.locale

                        delegate: Text {
                            required property var model
                            textFormat: Text.PlainText
                            horizontalAlignment: Text.AlignHCenter
                            text: model.shortName.toUpperCase()
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.0
                            color: Config.mutedColor
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: root.subtleLine
                    }

                    MonthGrid {
                        id: grid
                        Layout.fillWidth: true
                        month: root.displayMonth
                        year: root.displayYear
                        spacing: 4
                        locale: Qt.locale()

                        delegate: Item {
                            id: dayCell
                            required property var model

                            readonly property bool isToday: model.today
                            readonly property bool isSelected: root.isSameDay(model.date, root.selectedDate)
                            readonly property bool isCurrentMonth: model.month === grid.month
                            readonly property bool isWeekend: {
                                const dow = model.date.getDay();
                                return dow === 0 || dow === 6;
                            }

                            implicitWidth: 32
                            implicitHeight: 32

                            Accessible.role: Accessible.Button
                            Accessible.name: Qt.formatDate(dayCell.model.date, "dddd, dd MMMM yyyy")

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 1
                                radius: 4
                                color: {
                                    if (dayCell.isToday)
                                        return Config.activeIndicatorBg;
                                    if (dayCell.isSelected)
                                        return Config.activeRowTint;
                                    if (dayMouse.containsMouse)
                                        return Qt.alpha(Config.textColor, 0.06);
                                    return "transparent";
                                }
                                border.width: (!dayCell.isToday && dayCell.isSelected) ? 1 : 0
                                border.color: Qt.alpha(Config.activeIndicatorBg, 0.30)

                                Behavior on color {
                                    ColorAnimation { duration: Config.animDurationShort }
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                horizontalAlignment: Text.AlignHCenter
                                text: root.twoDigits(dayCell.model.day)
                                font.family: root.monoFont
                                font.pixelSize: 12
                                font.weight: dayCell.isToday
                                    ? Font.Bold
                                    : (dayCell.isSelected ? Font.DemiBold : Font.Normal)
                                color: {
                                    if (dayCell.isToday)
                                        return Config.activeIndicatorFg;
                                    if (dayCell.isSelected)
                                        return Config.textColor;
                                    if (dayCell.isWeekend)
                                        return Config.mutedColor;
                                    return Config.textColor;
                                }
                                opacity: (dayCell.isCurrentMonth || dayCell.isToday) ? 1.0 : 0.32
                            }

                            MouseArea {
                                id: dayMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectDate(dayCell.model.date)
                            }
                        }
                    }
                }

                WheelHandler {
                    onWheel: event => {
                        if (event.angleDelta.y > 0)
                            root.previousMonth();
                        else if (event.angleDelta.y < 0)
                            root.nextMonth();
                    }
                }
            }

            // Footer Divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.hairline
            }

            // Selected Date Telemetry Footer
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: Qt.formatDate(root.selectedDate, "ddd, dd MMM yyyy")
                    font.family: root.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: Config.textColor
                    elide: Text.ElideRight
                }

                Text {
                    textFormat: Text.PlainText
                    text: root.relativeDayLabel(root.selectedDate)
                        + " · W" + root.twoDigits(root.isoWeek(root.selectedDate))
                    font.family: root.monoFont
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: Config.mutedColor
                }
            }
        }

        // ==================== TAB 2: TIMER (BRAUN / OP-XY FOCUS COUNTDOWN) ====================
        ColumnLayout {
            id: timerPane
            width: tabViewport.width
            readonly property bool active: root.activeTab === "timer"
            x: active ? 0 : 14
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

            // Preset Row (5m, 15m, 25m, 45m)
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [5, 15, 25, 45]

                    delegate: Rectangle {
                        id: presetBtn
                        required property int modelData
                        readonly property bool isActive: TimeService.timerDurationSeconds === modelData * 60

                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        radius: 4
                        color: {
                            if (isActive)
                                return Config.activeIndicatorBg;
                            if (presetMouse.containsMouse)
                                return Qt.alpha(Config.textColor, 0.08);
                            return "transparent";
                        }
                        border.width: 1
                        border.color: {
                            if (isActive)
                                return Config.activeIndicatorBg;
                            if (presetMouse.containsMouse)
                                return Qt.alpha(Config.textColor, 0.28);
                            return root.hairline;
                        }
                        scale: presetMouse.pressed ? 0.97 : 1.0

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
                        Accessible.name: presetBtn.modelData + " minute timer preset"

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: presetBtn.modelData + "m"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: presetBtn.isActive ? Font.Bold : Font.Medium
                            color: presetBtn.isActive ? Config.activeIndicatorFg : Config.textColor

                            Behavior on color {
                                ColorAnimation { duration: Config.animDurationShort }
                            }
                        }

                        MouseArea {
                            id: presetMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: TimeService.setTimerMinutes(presetBtn.modelData)
                        }
                    }
                }
            }

            // Large Centered Tabular Countdown + -1m / +1m Step Controls
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.bottomMargin: 2
                spacing: 10

                // -1m Step Button
                Rectangle {
                    id: minusBtn
                    readonly property bool stepEnabled: !TimeService.timerRunning
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 30
                    radius: 4
                    opacity: stepEnabled ? 1.0 : 0.6
                    color: (stepEnabled && minusMouse.containsMouse) ? Qt.alpha(Config.textColor, 0.08) : "transparent"
                    border.width: 1
                    border.color: (stepEnabled && minusMouse.containsMouse) ? Qt.alpha(Config.textColor, 0.28) : root.hairline

                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: Config.animDurationShort }
                    }

                    Accessible.role: Accessible.Button
                    Accessible.name: "Subtract one minute"

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "-1m"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: Config.textColor
                    }

                    MouseArea {
                        id: minusMouse
                        anchors.fill: parent
                        enabled: minusBtn.stepEnabled
                        hoverEnabled: true
                        cursorShape: minusBtn.stepEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: TimeService.adjustTimerSeconds(-60)
                    }
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    textFormat: Text.PlainText
                    text: TimeService.timerFormatted
                    font.family: root.monoFont
                    font.pixelSize: 42
                    font.weight: Font.Bold
                    color: TimeService.timerRemainingSeconds === 0 ? Config.accentColor : Config.textColor

                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }
                }

                // +1m Step Button
                Rectangle {
                    id: plusBtn
                    readonly property bool stepEnabled: !TimeService.timerRunning
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 30
                    radius: 4
                    opacity: stepEnabled ? 1.0 : 0.6
                    color: (stepEnabled && plusMouse.containsMouse) ? Qt.alpha(Config.textColor, 0.08) : "transparent"
                    border.width: 1
                    border.color: (stepEnabled && plusMouse.containsMouse) ? Qt.alpha(Config.textColor, 0.28) : root.hairline

                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: Config.animDurationShort }
                    }

                    Accessible.role: Accessible.Button
                    Accessible.name: "Add one minute"

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "+1m"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: Config.textColor
                    }

                    MouseArea {
                        id: plusMouse
                        anchors.fill: parent
                        enabled: plusBtn.stepEnabled
                        hoverEnabled: true
                        cursorShape: plusBtn.stepEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: TimeService.adjustTimerSeconds(60)
                    }
                }
            }

            // Precision 3px Progress Rail with Vertical 9x1.5px Needle Cap + 25/50/75% Ticks
            Item {
                id: timerRail
                Layout.fillWidth: true
                Layout.preferredHeight: 16

                readonly property color railColor: TimeService.timerRunning ? Config.accentColor : Config.textColor

                Accessible.role: Accessible.ProgressBar
                Accessible.name: "Timer remaining " + TimeService.timerFormatted

                Rectangle {
                    id: timerRailTrack
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: 4
                    height: 3
                    radius: 1.5
                    color: root.trackColor
                }

                Rectangle {
                    id: timerRailFill
                    anchors.left: timerRailTrack.left
                    anchors.verticalCenter: timerRailTrack.verticalCenter
                    height: 3
                    radius: 1.5
                    width: timerRailTrack.width * TimeService.timerProgress
                    color: timerRail.railColor

                    Behavior on width {
                        NumberAnimation { duration: Config.animDuration; easing.type: Easing.OutCubic }
                    }
                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }
                }

                // Vertical 9x1.5px needle cap
                Rectangle {
                    anchors.verticalCenter: timerRailTrack.verticalCenter
                    x: Math.max(0, Math.min(timerRailTrack.width - width, timerRailFill.width - width * 0.5))
                    width: 1.5
                    height: 9
                    color: timerRail.railColor

                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }
                }

                // 25% / 50% / 75% hairline ruler ticks
                Repeater {
                    model: [0.25, 0.5, 0.75]

                    delegate: Rectangle {
                        required property real modelData
                        x: Math.round(timerRailTrack.width * modelData)
                        y: timerRailTrack.y + timerRailTrack.height + 5
                        width: 1
                        height: 2
                        color: root.rulerTickColor
                    }
                }
            }

            // Bottom Action Row (Start/Pause OP-XY + Reset Hairline)
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 4
                    color: startPauseMouse.containsMouse ? Qt.alpha(Config.activeIndicatorBg, 0.90) : Config.activeIndicatorBg
                    border.width: 1
                    border.color: Config.activeIndicatorBg
                    scale: startPauseMouse.pressed ? 0.98 : 1.0

                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                    }

                    Accessible.role: Accessible.Button
                    Accessible.name: TimeService.timerRunning ? "Pause timer" : "Start timer"

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: TimeService.timerRunning ? "Pause" : (TimeService.timerActive ? "Resume" : "Start")
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        font.letterSpacing: 0.6
                        color: Config.activeIndicatorFg
                    }

                    MouseArea {
                        id: startPauseMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: TimeService.toggleTimer()
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 88
                    Layout.preferredHeight: 36
                    radius: 4
                    color: resetMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"
                    border.width: 1
                    border.color: resetMouse.containsMouse ? Qt.alpha(Config.textColor, 0.28) : root.hairline
                    scale: resetMouse.pressed ? 0.98 : 1.0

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
                    Accessible.name: "Reset timer"

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "Reset"
                        font.family: root.monoFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Config.textColor
                    }

                    MouseArea {
                        id: resetMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: TimeService.resetTimer()
                    }
                }
            }
        }
        }
    }
}
