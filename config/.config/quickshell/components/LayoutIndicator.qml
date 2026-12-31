pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import "."

Item {
    id: root

    property bool externalHover: false
    property bool slideFromLeft: true

    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property var layoutSpecs: [
        { id: "dwindle", label: "Dwindle", shortLabel: "DWINDLE" },
        { id: "master", label: "Master", shortLabel: "MASTER" },
        { id: "scrolling", label: "Scrolling", shortLabel: "SCROLL" },
        { id: "monocle", label: "Monocle", shortLabel: "MONOCLE" }
    ]

    readonly property var currentSpec: {
        for (let i = 0; i < layoutSpecs.length; i++) {
            if (layoutSpecs[i].id === LayoutService.currentLayout)
                return layoutSpecs[i];
        }
        return layoutSpecs[0];
    }

    property bool pickerLoaded: false
    property bool hoverLatched: false
    readonly property var pickerPopup: pickerLoader.active ? pickerLoader.item : null
    readonly property bool pickerOpen: !!(pickerPopup && pickerPopup.visible && !pickerPopup.isClosing)
    readonly property bool pointerActive: externalHover || barMouse.containsMouse
    readonly property bool shouldReveal: hoverLatched || LayoutService.visible || pickerOpen
    readonly property bool inverted: LayoutService.visible || pickerOpen

    property real revealProgress: shouldReveal ? 1.0 : 0.0

    Behavior on revealProgress {
        NumberAnimation {
            duration: root.shouldReveal ? 220 : 180
            easing.type: root.shouldReveal ? Easing.OutQuart : Easing.InOutCubic
        }
    }

    onPointerActiveChanged: {
        if (pointerActive) {
            leaveTimer.stop();
            hoverLatched = true;
        } else {
            leaveTimer.restart();
        }
    }

    Timer {
        id: leaveTimer
        interval: 160
        repeat: false
        onTriggered: {
            if (!root.pointerActive)
                root.hoverLatched = false;
        }
    }

    function togglePicker() {
        if (pickerPopup) {
            if (pickerPopup.visible && !pickerPopup.isClosing)
                pickerPopup.close();
            else
                pickerPopup.open();
            return;
        }
        pickerLoaded = true;
    }

    // Fixed width prevents any width-reflow jitter while sliding or cycling modes
    implicitWidth: 92
    implicitHeight: Config.barHeight - 10
    width: implicitWidth
    height: implicitHeight
    visible: revealProgress > 0.001
    clip: true

    // =========================================================================
    // SLIDE-OUT CAPSULE (EMERGES SMOOTHLY FROM ADJACENT EDGE)
    // =========================================================================
    Rectangle {
        id: pill
        width: root.width
        height: root.height
        x: root.slideFromLeft
            ? -Math.round((1.0 - root.revealProgress) * 24)
            : Math.round((1.0 - root.revealProgress) * 24)
        y: 0
        radius: 6
        transformOrigin: root.slideFromLeft ? Item.Left : Item.Right
        scale: 0.96 + (0.04 * root.revealProgress)
        opacity: root.revealProgress

        color: root.inverted
            ? Config.activeIndicatorBg
            : (barMouse.pressed
                ? Qt.alpha(Config.textColor, 0.16)
                : (barMouse.containsMouse ? Qt.alpha(Config.textColor, 0.12) : Config.activeRowTint))
        border.width: 1
        border.color: root.inverted
            ? Config.activeIndicatorBg
            : (barMouse.containsMouse ? Qt.alpha(Config.textColor, 0.26) : Qt.alpha(Config.textColor, 0.18))

        Behavior on color {
            ColorAnimation { duration: 140; easing.type: Easing.OutCubic }
        }
        Behavior on border.color {
            ColorAnimation { duration: 140; easing.type: Easing.OutCubic }
        }

        Row {
            id: barRow
            anchors.centerIn: parent
            spacing: 6

            LayoutSchematic {
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 10
                layoutId: LayoutService.currentLayout
                paneColor: root.inverted ? Config.activeIndicatorFg : Config.textColor
                secondaryOpacity: root.inverted ? 0.55 : 0.45
            }

            Text {
                id: labelText
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: root.currentSpec.shortLabel
                font.family: root.monoFont
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: root.inverted ? Config.activeIndicatorFg : Config.textColor

                Behavior on color {
                    ColorAnimation { duration: 140; easing.type: Easing.OutCubic }
                }
            }
        }

        MouseArea {
            id: barMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: root.revealProgress > 0.25
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor

            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    if (root.pickerOpen)
                        root.pickerPopup.close();
                    LayoutService.togglePrevious();
                } else {
                    root.togglePicker();
                }
            }

            onWheel: wheel => {
                if (wheel.angleDelta.y !== 0) {
                    LayoutService.cycleLayout(wheel.angleDelta.y > 0 ? -1 : 1);
                    wheel.accepted = true;
                }
            }
        }
    }

    // =========================================================================
    // LAZY SWISS LAYOUT PICKER POPUP
    // =========================================================================
    LazyLoader {
        id: pickerLoader
        active: root.pickerLoaded

        onActiveChanged: {
            if (active && item)
                item.open();
        }

        component: Component {
            PopupWindow {
                id: popup

                readonly property var anchorWindow: root.QsWindow.window
                readonly property var targetScreen: anchorWindow?.screen ?? Quickshell.screens[0] ?? null

                readonly property bool isClosing: popupMotion.isClosing
                property int selectedIndex: 0
                readonly property real cardTargetW: Math.min(352, Math.max(240, (targetScreen?.width ?? 1920) - 16))
                readonly property real cardTargetH: Math.max(80, cardContent.implicitHeight + 28)

                color: "transparent"
                visible: false
                grabFocus: true

                mask: Region {
                    id: layoutInputRegion
                    item: card
                }

                BackgroundEffect.blurRegion: popupMotion.blurVisible ? layoutBlurRegion : null
                Region {
                    id: layoutBlurRegion
                    x: Math.max(0, Math.round(card.x))
                    y: Math.max(0, Math.round(card.y))
                    width: Math.max(1, Math.round(card.width))
                    height: Math.max(1, Math.round(card.height))
                    radius: Math.round(card.radius)
                }

                anchor {
                    item: pill
                    edges: Edges.Bottom
                    gravity: Edges.Bottom
                    margins.bottom: -14
                    adjustment: PopupAdjustment.Slide
                }

                implicitWidth: Math.ceil(cardTargetW + 10)
                implicitHeight: Math.ceil(cardTargetH + 14)

                WaterdropMotion {
                    id: popupMotion
                    targetWidth: popup.cardTargetW
                    targetHeight: popup.cardTargetH
                    targetRadius: Config.radiusLarge
                    startY: -10
                    endY: 0

                    onGeometryTick: {
                        if (popupMotion.settled && typeof layoutInputRegion.changed === "function")
                            layoutInputRegion.changed();
                        if (typeof layoutBlurRegion.changed === "function")
                            layoutBlurRegion.changed();
                    }
                    onSettledChanged: {
                        if (settled && typeof layoutInputRegion.changed === "function")
                            layoutInputRegion.changed();
                    }
                    onClosed: {
                        popup.visible = false;
                    }
                }

                function syncSelectedToCurrent() {
                    const idx = LayoutService.supportedLayouts.indexOf(LayoutService.currentLayout);
                    selectedIndex = idx >= 0 ? idx : 0;
                }

                function open() {
                    syncSelectedToCurrent();
                    popupMotion.reset();
                    visible = true;
                    popupMotion.open();
                    Qt.callLater(() => {
                        if (popup.visible && !popupMotion.isClosing)
                            card.forceActiveFocus();
                    });
                }

                function close() {
                    if (!visible || popupMotion.isClosing)
                        return;
                    popupMotion.close(false);
                }

                function choose(index: int) {
                    if (index < 0 || index >= root.layoutSpecs.length)
                        return;
                    LayoutService.setLayout(root.layoutSpecs[index].id);
                    close();
                }

                onVisibleChanged: {
                    if (!visible) {
                        popupMotion.reset();
                        root.pickerLoaded = false;
                    }
                }

                Rectangle {
                    id: card
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(parent.width, popupMotion.width)
                    height: popupMotion.height
                    y: popupMotion.y
                    color: Config.backgroundTransparentColor
                    radius: popupMotion.radius
                    border.width: 1
                    border.color: Qt.alpha(Config.textColor, 0.20)
                    opacity: popupMotion.opacity
                    clip: true

                    focus: true
                    Keys.onPressed: event => {
                        switch (event.key) {
                        case Qt.Key_Escape:
                            popup.close();
                            break;
                        case Qt.Key_Left:
                        case Qt.Key_H:
                            popup.selectedIndex = (popup.selectedIndex - 1 + root.layoutSpecs.length) % root.layoutSpecs.length;
                            break;
                        case Qt.Key_Right:
                        case Qt.Key_L:
                        case Qt.Key_Tab:
                            popup.selectedIndex = (popup.selectedIndex + 1) % root.layoutSpecs.length;
                            break;
                        case Qt.Key_Return:
                        case Qt.Key_Enter:
                        case Qt.Key_Space:
                            popup.choose(popup.selectedIndex);
                            break;
                        case Qt.Key_1:
                        case Qt.Key_2:
                        case Qt.Key_3:
                        case Qt.Key_4:
                            popup.choose(event.key - Qt.Key_1);
                            break;
                        default:
                            return;
                        }
                        event.accepted = true;
                    }

                    ColumnLayout {
                        id: cardContent
                        width: Math.max(1, popup.cardTargetW - 28)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 14 + popupMotion.contentOffsetY
                        opacity: popupMotion.contentOpacity
                        scale: popupMotion.contentScale
                        transformOrigin: Item.Top
                        spacing: 10

                        // Swiss header
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: "Tiling Layout"
                                font.family: Config.font
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Config.textColor
                            }

                            Text {
                                textFormat: Text.PlainText
                                text: root.currentSpec.shortLabel
                                font.family: root.monoFont
                                font.pixelSize: 11
                                color: Config.mutedColor
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: Qt.alpha(Config.textColor, 0.10)
                        }

                        // 4-key OP-XY layout strip
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: root.layoutSpecs

                                delegate: Rectangle {
                                    id: keyDelegate
                                    required property var modelData
                                    required property int index

                                    readonly property bool isCurrent: modelData.id === LayoutService.currentLayout
                                    readonly property bool isFocused: index === popup.selectedIndex

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 68
                                    radius: 4

                                    color: isCurrent
                                        ? Config.activeIndicatorBg
                                        : ((keyMouse.containsMouse || isFocused) ? Config.activeRowTint : "transparent")
                                    border.width: 1
                                    border.color: isCurrent
                                        ? Config.activeIndicatorBg
                                        : (isFocused ? Qt.alpha(Config.textColor, 0.30) : Qt.alpha(Config.textColor, 0.12))

                                    scale: keyMouse.pressed ? 0.98 : 1.0

                                    Behavior on color {
                                        ColorAnimation { duration: 120; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on border.color {
                                        ColorAnimation { duration: 120; easing.type: Easing.OutCubic }
                                    }
                                    Behavior on scale {
                                        NumberAnimation { duration: 80; easing.type: Easing.OutCubic }
                                    }

                                    // Keycap index
                                    Text {
                                        textFormat: Text.PlainText
                                        anchors.top: parent.top
                                        anchors.right: parent.right
                                        anchors.topMargin: 4
                                        anchors.rightMargin: 6
                                        text: String(keyDelegate.index + 1)
                                        font.family: root.monoFont
                                        font.pixelSize: 11
                                        color: keyDelegate.isCurrent
                                            ? Qt.alpha(Config.activeIndicatorFg, 0.65)
                                            : Config.mutedColor
                                    }

                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: 2
                                        spacing: 7

                                        LayoutSchematic {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 16
                                            layoutId: keyDelegate.modelData.id
                                            paneColor: keyDelegate.isCurrent
                                                ? Config.activeIndicatorFg
                                                : Config.textColor
                                            secondaryOpacity: keyDelegate.isCurrent ? 0.55 : 0.40
                                        }

                                        Text {
                                            textFormat: Text.PlainText
                                            Layout.alignment: Qt.AlignHCenter
                                            text: keyDelegate.modelData.label
                                            font.family: Config.font
                                            font.pixelSize: 11
                                            font.weight: keyDelegate.isCurrent ? Font.DemiBold : Font.Medium
                                            color: keyDelegate.isCurrent
                                                ? Config.activeIndicatorFg
                                                : Config.subtextColor
                                        }
                                    }

                                    MouseArea {
                                        id: keyMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: popup.selectedIndex = keyDelegate.index
                                        onClicked: popup.choose(keyDelegate.index)
                                    }
                                }
                            }
                        }

                        // Compact footer hint
                        Text {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            text: "1–4 switch · scroll to cycle · right-click previous"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            color: Config.mutedColor
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
