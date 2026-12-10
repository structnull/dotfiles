pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../components/"
import qs.config
import qs.services

PanelWindow {
    id: root

    visible: PowerService.overlayLoaded

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "qs_modules"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: PowerService.overlayVisible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: PowerService.overlayVisible ? null : emptyRegion
    Region { id: emptyRegion }

    BackgroundEffect.blurRegion: PowerService.overlayVisible ? powerBlurRegion : null
    Region {
        id: powerBlurRegion
        x: powerWidget.x
        y: powerWidget.y
        width: powerWidget.width
        height: powerWidget.height
        radius: powerWidget.radius
    }

    color: "transparent"

    readonly property string currentUser: Quickshell.env("USER") || ""

    property int selectedIndex: 0
    property int armedIndex: -1
    readonly property var armedAction: (armedIndex >= 0 && armedIndex < actions.length)
        ? actions[armedIndex]
        : null

    readonly property var actions: [
        {
            id: "lock",
            icon: "󰌾",
            label: "Lock",
            destructive: false
        },
        {
            id: "suspend",
            icon: "󰒲",
            label: "Suspend",
            destructive: false
        },
        {
            id: "logout",
            icon: "󰍃",
            label: "Log Out",
            destructive: true
        },
        {
            id: "reboot",
            icon: "󰜉",
            label: "Reboot",
            destructive: true
        },
        {
            id: "shutdown",
            icon: "󰐥",
            label: "Shutdown",
            destructive: true
        }
    ]

    function disarm() {
        armedIndex = -1;
    }

    function navigate(delta: int) {
        if (PowerService.executing)
            return;
        armedIndex = -1;
        selectedIndex = (selectedIndex + delta + actions.length) % actions.length;
    }

    function activateIndex(idx: int) {
        if (!PowerService.overlayVisible || PowerService.executing)
            return;
        if (idx < 0 || idx >= actions.length)
            return;
        selectedIndex = idx;
        const action = actions[idx];
        if (action.destructive) {
            if (armedIndex === idx) {
                armedIndex = -1;
                PowerService.executeAction(action.id);
            } else {
                armedIndex = idx;
            }
        } else {
            armedIndex = -1;
            PowerService.executeAction(action.id);
        }
    }

    function confirmArmed() {
        if (!PowerService.overlayVisible || PowerService.executing)
            return;
        if (armedIndex >= 0 && armedIndex < actions.length) {
            const action = actions[armedIndex];
            armedIndex = -1;
            PowerService.executeAction(action.id);
        }
    }

    function handleEscape() {
        if (armedIndex !== -1) {
            armedIndex = -1;
        } else {
            PowerService.hideOverlay();
        }
    }

    // =========================================================================
    // CLICK-OUTSIDE DISMISS AREA (NO SCREEN DIM)
    // =========================================================================

    MouseArea {
        anchors.fill: parent
        onClicked: PowerService.hideOverlay()
    }

    // =========================================================================
    // SESSION CARD
    // =========================================================================

    Rectangle {
        id: powerWidget

        anchors.centerIn: parent

        width: Math.max(480, contentColumn.implicitWidth) + 40
        height: contentColumn.implicitHeight + 40

        radius: Config.radiusLarge
        color: Config.backgroundTransparentColor
        border.width: 1
        border.color: Qt.alpha(Config.textColor, 0.20)
        clip: true

        scale: PowerService.overlayVisible ? 1.0 : 0.94
        opacity: PowerService.overlayVisible ? 1.0 : 0.0

        Behavior on height {
            NumberAnimation {
                duration: Config.animDuration
                easing.type: Easing.OutQuad
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 280
                easing.type: Easing.OutQuint
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Config.animDuration
                easing.type: Easing.OutQuint
            }
        }

        // Prevent backdrop clicks from dismissing when clicking inside the card
        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            id: contentColumn

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 20
            }
            spacing: 14

            // ── Swiss-Grid Header ────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    textFormat: Text.PlainText
                    Layout.alignment: Qt.AlignVCenter
                    text: "󰐥"
                    font.family: Config.font
                    font.pixelSize: 16
                    color: Config.textColor
                }

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: "Session"
                    font.family: Config.font
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Config.textColor
                    elide: Text.ElideRight
                }

                Text {
                    textFormat: Text.PlainText
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.currentUser !== ""
                    text: root.currentUser
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Config.mutedColor
                }
            }

            // ── Header Hairline ──────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.alpha(Config.textColor, 0.10)
            }

            // ── 5-Key OP-XY Hardware Keycap Strip ────────────────────
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 10

                Repeater {
                    model: root.actions

                    delegate: Rectangle {
                        id: actionBtn

                        required property var modelData
                        required property int index

                        readonly property bool isSelected: index === root.selectedIndex
                        readonly property bool isArmed: index === root.armedIndex

                        Layout.preferredWidth: 88
                        Layout.preferredHeight: 86
                        radius: 4

                        color: {
                            if (isSelected)
                                return Config.activeIndicatorBg;
                            if (btnMouse.containsMouse && !PowerService.executing)
                                return Config.activeRowTint;
                            return "transparent";
                        }

                        border.width: 1
                        border.color: {
                            if (isArmed)
                                return Config.errorColor;
                            if (isSelected)
                                return Config.activeIndicatorBg;
                            return Qt.alpha(Config.textColor, 0.12);
                        }

                        opacity: PowerService.executing && !isSelected ? 0.45 : 1.0
                        scale: btnMouse.pressed && !PowerService.executing ? 0.97 : 1.0

                        Behavior on color {
                            ColorAnimation { duration: Config.animDurationShort }
                        }

                        Behavior on border.color {
                            ColorAnimation { duration: Config.animDurationShort }
                        }

                        Behavior on opacity {
                            NumberAnimation { duration: Config.animDurationShort }
                        }

                        Behavior on scale {
                            NumberAnimation { duration: 80 }
                        }

                        // Keycap index (1–5)
                        Text {
                            textFormat: Text.PlainText
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.topMargin: 6
                            anchors.rightMargin: 8
                            text: String(actionBtn.index + 1)
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            color: actionBtn.isSelected ? Config.activeIndicatorFg : Config.mutedColor
                            opacity: actionBtn.isSelected ? 0.72 : 0.85
                        }

                        // Bare icon + label
                        ColumnLayout {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: 4
                            spacing: 6

                            Text {
                                textFormat: Text.PlainText
                                Layout.alignment: Qt.AlignHCenter
                                text: actionBtn.modelData.icon
                                font.family: Config.font
                                font.pixelSize: 22
                                color: actionBtn.isSelected ? Config.activeIndicatorFg : Config.textColor
                            }

                            Text {
                                textFormat: Text.PlainText
                                Layout.alignment: Qt.AlignHCenter
                                text: actionBtn.modelData.label
                                font.family: Config.font
                                font.pixelSize: 12
                                font.weight: actionBtn.isSelected ? Font.DemiBold : Font.Normal
                                color: actionBtn.isSelected ? Config.activeIndicatorFg : Config.subtextColor
                            }
                        }

                        MouseArea {
                            id: btnMouse
                            anchors.fill: parent
                            enabled: !PowerService.executing
                            hoverEnabled: true
                            cursorShape: PowerService.executing ? Qt.ArrowCursor : Qt.PointingHandCursor

                            onClicked: root.activateIndex(actionBtn.index)
                        }
                    }
                }
            }

            // ── Inline Error Banner ──────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.maximumWidth: 480
                Layout.preferredHeight: errorBannerText.implicitHeight + 16
                visible: PowerService.error !== ""
                radius: 4
                color: Qt.alpha(Config.errorColor, 0.14)
                border.width: 1
                border.color: Qt.alpha(Config.errorColor, 0.30)

                Text {
                    id: errorBannerText
                    textFormat: Text.PlainText
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 10
                        rightMargin: 10
                    }
                    text: PowerService.error
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Config.errorColor
                    wrapMode: Text.WordWrap
                }
            }

            // ── Footer Hairline ──────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.armedAction !== null
                    ? Qt.alpha(Config.errorColor, 0.35)
                    : Qt.alpha(Config.textColor, 0.10)

                Behavior on color {
                    ColorAnimation { duration: Config.animDurationShort }
                }
            }

            // ── Footer Strip (Hints / Inline Confirmation / Busy) ────
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 30

                // Executing state
                RowLayout {
                    anchors.fill: parent
                    spacing: 8
                    visible: PowerService.executing

                    Spinner {
                        running: PowerService.executing
                        size: 14
                        color: Config.activeIndicatorBg
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: "Executing…"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        color: Config.subtextColor
                    }
                }

                // Inline destructive confirmation state
                RowLayout {
                    anchors.fill: parent
                    spacing: 8
                    visible: !PowerService.executing && root.armedAction !== null

                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: Config.errorColor
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: root.armedAction ? ("Confirm " + root.armedAction.label + "?") : ""
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Config.textColor
                        elide: Text.ElideRight
                    }

                    // Cancel button (Esc)
                    Rectangle {
                        Layout.preferredWidth: cancelRow.implicitWidth + 18
                        Layout.preferredHeight: 28
                        radius: 4
                        color: cancelMouse.containsMouse ? Config.activeRowTint : "transparent"
                        border.width: 1
                        border.color: Qt.alpha(Config.textColor, 0.14)

                        Behavior on color {
                            ColorAnimation { duration: Config.animDurationShort }
                        }

                        scale: cancelMouse.pressed ? 0.98 : 1.0
                        Behavior on scale {
                            NumberAnimation { duration: 80 }
                        }

                        Row {
                            id: cancelRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                textFormat: Text.PlainText
                                text: "Cancel"
                                font.family: Config.font
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: Config.textColor
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                textFormat: Text.PlainText
                                text: "Esc"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                color: Config.mutedColor
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: cancelMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.disarm()
                        }
                    }

                    // OP-XY Confirm button (Enter)
                    Rectangle {
                        Layout.preferredWidth: confirmRow.implicitWidth + 18
                        Layout.preferredHeight: 28
                        radius: 4
                        color: confirmMouse.containsMouse
                            ? Qt.lighter(Config.activeIndicatorBg, 1.08)
                            : Config.activeIndicatorBg
                        border.width: 1
                        border.color: Config.errorColor

                        Behavior on color {
                            ColorAnimation { duration: Config.animDurationShort }
                        }

                        scale: confirmMouse.pressed ? 0.98 : 1.0
                        Behavior on scale {
                            NumberAnimation { duration: 80 }
                        }

                        Row {
                            id: confirmRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                textFormat: Text.PlainText
                                text: "Confirm"
                                font.family: Config.font
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: Config.activeIndicatorFg
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                textFormat: Text.PlainText
                                text: "Enter"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                color: Config.activeIndicatorFg
                                opacity: 0.72
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: confirmMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.confirmArmed()
                        }
                    }
                }

                // Idle keyboard hints
                RowLayout {
                    anchors.fill: parent
                    visible: !PowerService.executing && root.armedAction === null

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: "← → select · Enter run · 1–5 quick · Esc close"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        color: Config.mutedColor
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    // =========================================================================
    // KEYBOARD & FOCUS GRAB
    // =========================================================================

    Item {
        id: keyHandler
        focus: true

        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Escape:
                root.handleEscape();
                event.accepted = true;
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
                root.activateIndex(root.selectedIndex);
                event.accepted = true;
                break;
            case Qt.Key_Left:
            case Qt.Key_H:
                root.navigate(-1);
                event.accepted = true;
                break;
            case Qt.Key_Right:
            case Qt.Key_L:
                root.navigate(1);
                event.accepted = true;
                break;
            case Qt.Key_Backtab:
                root.navigate(-1);
                event.accepted = true;
                break;
            case Qt.Key_Tab:
                root.navigate((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                event.accepted = true;
                break;
            case Qt.Key_1:
            case Qt.Key_2:
            case Qt.Key_3:
            case Qt.Key_4:
            case Qt.Key_5:
                root.activateIndex(event.key - Qt.Key_1);
                event.accepted = true;
                break;
            }
        }
    }

    HyprlandFocusGrab {
        id: focusGrab
        windows: [root]
        active: false
        onCleared: PowerService.hideOverlay()
    }

    Timer {
        id: focusTimer
        interval: 50
        onTriggered: {
            focusGrab.active = true;
            keyHandler.forceActiveFocus();
        }
    }

    Connections {
        target: PowerService
        function onOverlayVisibleChanged() { root.syncFocus(); }
    }

    Component.onCompleted: syncFocus()

    function syncFocus() {
        if (PowerService.overlayVisible) {
            selectedIndex = 0;
            armedIndex = -1;
            focusTimer.restart();
        } else {
            armedIndex = -1;
            focusTimer.stop();
            focusGrab.active = false;
        }
    }
}
