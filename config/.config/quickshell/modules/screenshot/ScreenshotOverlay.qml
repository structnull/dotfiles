pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services

Scope {
    id: scopeRoot

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: panel

            required property var modelData
            screen: modelData

            readonly property string screenName: modelData ? modelData.name : ""
            readonly property var windowRects: ScreenshotService.screenWindows[screenName] || []
            readonly property bool isPrimaryHudScreen: (ScreenshotService.activeOutput !== ""
                ? screenName === ScreenshotService.activeOutput
                : (Quickshell.screens.length > 0 && modelData === Quickshell.screens[0]))

            visible: ScreenshotService.overlayLoaded
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            WlrLayershell.namespace: "qs_screenshot"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: ScreenshotService.overlayVisible
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.None

            // =================================================================
            // MATUGEN MODE TINTS (NORMAL SCREENSHOT VS OCR)
            // =================================================================

            readonly property string monoFont: "JetBrainsMono Nerd Font"
            readonly property bool isOcr: ScreenshotService.mode === "ocr"
            readonly property bool isSave: ScreenshotService.mode === "copysave"
            readonly property bool isShelf: ScreenshotService.mode === "shelf"

            function mixColor(a: color, b: color, t: real): color {
                const k = Math.max(0, Math.min(1, t));
                return Qt.rgba(
                    a.r + (b.r - a.r) * k,
                    a.g + (b.g - a.g) * k,
                    a.b + (b.b - a.b) * k,
                    1.0
                );
            }

            readonly property color matBg: ThemeService.colors.surfaceDim || Config.backgroundColor
            readonly property color matPrimary: ThemeService.colors.primary || Config.accentColor
            readonly property color matPrimaryCont: ThemeService.colors.primaryContainer || Config.surface2Color
            readonly property color matSecondary: ThemeService.colors.secondary || Config.accentColor
            readonly property color matSecondaryCont: ThemeService.colors.secondaryContainer || Config.surface2Color
            readonly property color matTertiary: ThemeService.colors.tertiary || Config.warningColor
            readonly property color matTertiaryCont: ThemeService.colors.tertiaryContainer || Config.surface2Color

            // Distinct Matugen-driven veil tint per mode:
            //   COPY  -> wallpaper's primary theme tint
            //   SAVE  -> secondary theme tint
            //   SHELF -> deep neutral monochrome veil
            //   OCR   -> complementary tertiary scanner tint
            readonly property color targetVeilColor: {
                if (isOcr)
                    return Qt.alpha(mixColor(mixColor(matBg, matTertiaryCont, 0.72), matTertiary, 0.24), 0.64);
                if (isSave)
                    return Qt.alpha(mixColor(mixColor(matBg, matSecondaryCont, 0.62), matSecondary, 0.16), 0.58);
                if (isShelf)
                    return Qt.alpha(matBg, 0.60);
                return Qt.alpha(mixColor(mixColor(matBg, matPrimaryCont, 0.58), matPrimary, 0.18), 0.56);
            }

            // Clear capture window for normal screenshots; subtle Matugen tertiary wash for OCR
            readonly property color targetSelectionTint: isOcr
                ? Qt.alpha(matTertiary, 0.10)
                : Qt.rgba(0, 0, 0, 0)

            readonly property color targetAccent: {
                if (isOcr) return matTertiary;
                if (isSave) return matSecondary;
                if (isShelf) return Config.textColor;
                return matPrimary;
            }

            property color veilColor: targetVeilColor
            property color selectionTint: targetSelectionTint
            property color modeAccent: targetAccent

            Behavior on veilColor {
                enabled: Config.screenshotAnimations
                ColorAnimation { duration: 120; easing.type: Easing.OutQuad }
            }
            Behavior on selectionTint {
                enabled: Config.screenshotAnimations
                ColorAnimation { duration: 120; easing.type: Easing.OutQuad }
            }
            Behavior on modeAccent {
                enabled: Config.screenshotAnimations
                ColorAnimation { duration: 100; easing.type: Easing.OutQuad }
            }

            readonly property color barBg: Qt.alpha(mixColor(Config.surface0Color, modeAccent, 0.07), 0.92)
            readonly property color barBorder: Qt.alpha(modeAccent, 0.34)

            // =================================================================
            // SELECTION & WINDOW-SNAP STATE
            // =================================================================

            property bool pointerInside: false
            property bool dragging: false
            property bool hasDragged: false
            property real startX: 0
            property real startY: 0
            property real curX: 0
            property real curY: 0
            property var hoveredWindow: null

            readonly property bool showDragBox: dragging && hasDragged
            readonly property bool showWindowBox: !dragging && hoveredWindow !== null
            readonly property bool hasActiveBox: showDragBox || showWindowBox

            readonly property real targetX: showDragBox
                ? Math.max(0, Math.min(startX, curX))
                : (showWindowBox ? hoveredWindow.x : 0)
            readonly property real targetY: showDragBox
                ? Math.max(0, Math.min(startY, curY))
                : (showWindowBox ? hoveredWindow.y : 0)
            readonly property real targetW: showDragBox
                ? Math.min(width - targetX, Math.abs(curX - startX))
                : (showWindowBox ? hoveredWindow.w : 0)
            readonly property real targetH: showDragBox
                ? Math.min(height - targetY, Math.abs(curY - startY))
                : (showWindowBox ? hoveredWindow.h : 0)

            readonly property bool animateBox: Config.screenshotAnimations && !dragging

            property real animX: targetX
            property real animY: targetY
            property real animW: targetW
            property real animH: targetH

            Behavior on animX {
                enabled: panel.animateBox
                NumberAnimation { duration: 100; easing.type: Easing.OutQuint }
            }
            Behavior on animY {
                enabled: panel.animateBox
                NumberAnimation { duration: 100; easing.type: Easing.OutQuint }
            }
            Behavior on animW {
                enabled: panel.animateBox
                NumberAnimation { duration: 100; easing.type: Easing.OutQuint }
            }
            Behavior on animH {
                enabled: panel.animateBox
                NumberAnimation { duration: 100; easing.type: Easing.OutQuint }
            }

            readonly property int boxX: Math.round(animX)
            readonly property int boxY: Math.round(animY)
            readonly property int boxW: Math.round(animW)
            readonly property int boxH: Math.round(animH)

            readonly property real scaleX: (frozenImage.sourceSize.width > 0 && width > 0)
                ? (frozenImage.sourceSize.width / width)
                : 1.0
            readonly property real scaleY: (frozenImage.sourceSize.height > 0 && height > 0)
                ? (frozenImage.sourceSize.height / height)
                : 1.0

            readonly property int pixelW: Math.max(0, Math.round(targetW * scaleX))
            readonly property int pixelH: Math.max(0, Math.round(targetH * scaleY))

            function findWindowAt(mx: real, my: real): var {
                const rects = panel.windowRects;
                for (let i = 0; i < rects.length; i++) {
                    const r = rects[i];
                    if (mx >= r.x && mx <= r.x + r.w && my >= r.y && my <= r.y + r.h)
                        return r;
                }
                return null;
            }

            function commitLogicalRect(rx: real, ry: real, rw: real, rh: real) {
                const imgW = frozenImage.sourceSize.width > 0 ? frozenImage.sourceSize.width : Math.round(panel.width);
                const imgH = frozenImage.sourceSize.height > 0 ? frozenImage.sourceSize.height : Math.round(panel.height);
                const sx = imgW / Math.max(1, panel.width);
                const sy = imgH / Math.max(1, panel.height);

                const px = Math.max(0, Math.min(imgW - 1, Math.round(rx * sx)));
                const py = Math.max(0, Math.min(imgH - 1, Math.round(ry * sy)));
                const pw = Math.max(1, Math.min(imgW - px, Math.round(rw * sx)));
                const ph = Math.max(1, Math.min(imgH - py, Math.round(rh * sy)));
                ScreenshotService.commitCrop(panel.screenName, px, py, pw, ph);
            }

            // =================================================================
            // FROZEN SCREEN CAPTURE
            // =================================================================

            Image {
                id: frozenImage
                anchors.fill: parent
                source: panel.screenName !== ""
                    ? ("file://" + ScreenshotService.capturePath(panel.screenName))
                    : ""
                cache: false
                asynchronous: false
                smooth: false
                fillMode: Image.Stretch
            }

            // =================================================================
            // 4-QUAD TINTED DIM VEIL
            // =================================================================

            Item {
                anchors.fill: parent
                opacity: ScreenshotService.overlayVisible ? 1.0 : 0.0

                Behavior on opacity {
                    enabled: Config.screenshotAnimations
                    NumberAnimation { duration: 90; easing.type: Easing.OutQuad }
                }

                Rectangle {
                    x: 0; y: 0
                    width: panel.width
                    height: panel.hasActiveBox ? Math.max(0, panel.boxY) : panel.height
                    color: panel.veilColor
                }

                Rectangle {
                    visible: panel.hasActiveBox
                    x: 0; y: panel.boxY + panel.boxH
                    width: panel.width
                    height: Math.max(0, panel.height - (panel.boxY + panel.boxH))
                    color: panel.veilColor
                }

                Rectangle {
                    visible: panel.hasActiveBox
                    x: 0; y: panel.boxY
                    width: Math.max(0, panel.boxX)
                    height: Math.max(0, panel.boxH)
                    color: panel.veilColor
                }

                Rectangle {
                    visible: panel.hasActiveBox
                    x: panel.boxX + panel.boxW; y: panel.boxY
                    width: Math.max(0, panel.width - (panel.boxX + panel.boxW))
                    height: Math.max(0, panel.boxH)
                    color: panel.veilColor
                }
            }

            // =================================================================
            // SELECTION FRAME
            // =================================================================

            Rectangle {
                visible: panel.hasActiveBox && panel.boxW > 1 && panel.boxH > 1
                x: panel.boxX
                y: panel.boxY
                width: panel.boxW
                height: panel.boxH
                color: panel.selectionTint
                border.width: 1
                border.color: Qt.alpha(panel.modeAccent, panel.showDragBox ? 0.95 : 0.80)
            }

            // =================================================================
            // MINIMAL SIZE READOUT
            // =================================================================

            Rectangle {
                visible: panel.hasActiveBox && panel.pixelW > 0 && panel.pixelH > 0
                width: sizeTxt.implicitWidth + 12
                height: 20
                radius: 2
                color: panel.barBg
                border.width: 1
                border.color: panel.barBorder

                x: Math.max(8, Math.min(panel.width - width - 8, panel.boxX))
                y: panel.boxY >= 28 ? (panel.boxY - height - 6) : Math.min(panel.height - height - 8, panel.boxY + 8)

                Text {
                    id: sizeTxt
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: panel.pixelW + "×" + panel.pixelH
                    font.family: panel.monoFont
                    font.pixelSize: 10
                    color: Config.textColor
                }
            }

            // =================================================================
            // INTERACTION SURFACE
            // =================================================================

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.CrossCursor

                onEntered: {
                    panel.pointerInside = true;
                    keyHandler.forceActiveFocus();
                }

                onExited: {
                    panel.pointerInside = false;
                    if (!panel.dragging)
                        panel.hoveredWindow = null;
                }

                onPressed: mouse => {
                    keyHandler.forceActiveFocus();
                    if (mouse.button === Qt.RightButton) {
                        ScreenshotService.cancel();
                        return;
                    }
                    if (mouse.button === Qt.LeftButton) {
                        panel.dragging = true;
                        panel.hasDragged = false;
                        panel.startX = mouse.x;
                        panel.startY = mouse.y;
                        panel.curX = mouse.x;
                        panel.curY = mouse.y;
                    }
                }

                onPositionChanged: mouse => {
                    if (panel.dragging) {
                        panel.curX = Math.max(0, Math.min(panel.width, mouse.x));
                        panel.curY = Math.max(0, Math.min(panel.height, mouse.y));
                        if (!panel.hasDragged) {
                            if (Math.abs(panel.curX - panel.startX) >= 4 || Math.abs(panel.curY - panel.startY) >= 4)
                                panel.hasDragged = true;
                        }
                    } else {
                        panel.hoveredWindow = panel.findWindowAt(mouse.x, mouse.y);
                    }
                }

                onReleased: mouse => {
                    if (mouse.button !== Qt.LeftButton || !panel.dragging)
                        return;

                    const didDrag = panel.hasDragged;
                    const rx = Math.max(0, Math.min(panel.startX, panel.curX));
                    const ry = Math.max(0, Math.min(panel.startY, panel.curY));
                    const rw = Math.min(panel.width - rx, Math.abs(panel.curX - panel.startX));
                    const rh = Math.min(panel.height - ry, Math.abs(panel.curY - panel.startY));
                    const snapped = panel.hoveredWindow;

                    panel.dragging = false;
                    panel.hasDragged = false;

                    if (didDrag && rw >= 4 && rh >= 4) {
                        panel.commitLogicalRect(rx, ry, rw, rh);
                    } else if (!didDrag && snapped !== null) {
                        panel.commitLogicalRect(snapped.x, snapped.y, snapped.w, snapped.h);
                    }
                }
            }

            // =================================================================
            // FLAT SEGMENTED MODE BAR (BOTTOM-CENTER)
            // =================================================================

            Rectangle {
                z: 10
                visible: panel.pointerInside || panel.isPrimaryHudScreen
                opacity: panel.showDragBox ? 0.0 : 1.0
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    bottom: parent.bottom
                    bottomMargin: 20
                }

                width: modeRow.implicitWidth + 6
                height: 30
                radius: 4
                color: panel.barBg
                border.width: 1
                border.color: panel.barBorder

                Behavior on opacity {
                    enabled: Config.screenshotAnimations
                    NumberAnimation { duration: 90; easing.type: Easing.OutQuad }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.ArrowCursor
                }

                RowLayout {
                    id: modeRow
                    anchors.centerIn: parent
                    spacing: 2

                    Repeater {
                        model: [
                            { id: "copy", label: "COPY", bg: panel.matPrimary, fg: ThemeService.colors.onPrimary || Config.textReverseColor },
                            { id: "copysave", label: "SAVE", bg: panel.matSecondary, fg: ThemeService.colors.onSecondary || Config.textReverseColor },
                            { id: "shelf", label: "SHELF", bg: Config.textColor, fg: Config.backgroundColor },
                            { id: "ocr", label: "OCR", bg: panel.matTertiary, fg: ThemeService.colors.onTertiary || Config.textReverseColor }
                        ]

                        delegate: Rectangle {
                            id: seg
                            required property var modelData
                            readonly property bool active: ScreenshotService.mode === modelData.id

                            Layout.preferredWidth: segText.implicitWidth + 18
                            Layout.preferredHeight: 24
                            radius: 2
                            color: active
                                ? modelData.bg
                                : (segMouse.containsMouse ? Config.activeRowTint : "transparent")

                            Behavior on color {
                                enabled: Config.screenshotAnimations
                                ColorAnimation { duration: 80 }
                            }

                            Text {
                                id: segText
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: seg.modelData.label
                                font.family: panel.monoFont
                                font.pixelSize: 10
                                font.weight: seg.active ? Font.Bold : Font.Medium
                                font.letterSpacing: 0.6
                                color: seg.active ? seg.modelData.fg : Config.subtextColor
                            }

                            MouseArea {
                                id: segMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    ScreenshotService.setMode(seg.modelData.id);
                                    keyHandler.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }

            // =================================================================
            // KEYBOARD HANDLER
            // =================================================================

            Item {
                id: keyHandler
                focus: true

                Keys.onPressed: event => {
                    switch (event.key) {
                    case Qt.Key_Escape:
                        ScreenshotService.cancel();
                        event.accepted = true;
                        break;
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                    case Qt.Key_Space:
                        panel.commitLogicalRect(0, 0, panel.width, panel.height);
                        event.accepted = true;
                        break;
                    case Qt.Key_1:
                        ScreenshotService.setMode("copy");
                        event.accepted = true;
                        break;
                    case Qt.Key_2:
                        ScreenshotService.setMode("copysave");
                        event.accepted = true;
                        break;
                    case Qt.Key_3:
                        ScreenshotService.setMode("shelf");
                        event.accepted = true;
                        break;
                    case Qt.Key_4:
                        ScreenshotService.setMode("ocr");
                        event.accepted = true;
                        break;
                    }
                }
            }

            Component.onCompleted: keyHandler.forceActiveFocus()
        }
    }
}
