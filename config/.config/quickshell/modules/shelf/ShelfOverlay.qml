pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.config
import qs.services
import "../../components/"
import "."

PanelWindow {
    id: root

    readonly property string monoFont: "JetBrainsMono Nerd Font"

    // Follow active Hyprland monitor, falling back to primary screen
    screen: {
        const focused = Hyprland.focusedMonitor;
        if (focused && focused.name) {
            for (let i = 0; i < Quickshell.screens.length; i++) {
                if (Quickshell.screens[i].name === focused.name)
                    return Quickshell.screens[i];
            }
        }
        return Quickshell.screens[0] ?? null;
    }

    readonly property int screenW: screen ? screen.width : 1920
    readonly property int maxCardWidth: Math.min(880, Math.max(520, screenW - 96))
    readonly property int maxSurfaceWidth: maxCardWidth + 72
    readonly property int maxSurfaceHeight: 300

    readonly property bool isEmpty: ShelfService.count === 0

    // Target settled dimensions (generous GIF-matched proportions)
    readonly property real targetWidth: {
        if (isEmpty)
            return 520;
        const needed = ShelfService.count * 138 + 44;
        return Math.max(520, Math.min(maxCardWidth, needed));
    }
    readonly property real targetHeight: isEmpty ? 196 : 244

    // Shared WaterdropMotion engine (uses the lush slower Drop Shelf tokens)
    WaterdropMotion {
        id: motion
        targetWidth: root.targetWidth
        targetHeight: root.targetHeight
        targetRadius: 22
        startY: -14
        endY: 10
        openDuration: Config.waterdropShelfOpenDuration
        closeDuration: Config.waterdropShelfCloseDuration
        omegaY: Config.waterdropShelfOmegaY
        zetaY: Config.waterdropShelfZetaY
        omegaX: Config.waterdropShelfOmegaX
        zetaX: Config.waterdropShelfZetaX
        bloomLag: Config.waterdropShelfBloomLag
        contentRevealStart: 0.16
        contentRevealSpan: 0.40
        contentFadeOutStart: 0.35
        contentMinScale: 0.93
        morphTargetEnabled: true
        morphDuration: 300

        onGeometryTick: {
            if (typeof cardInputRegion.changed === "function")
                cardInputRegion.changed();
            if (typeof cardBlurRegion.changed === "function")
                cardBlurRegion.changed();
        }
    }

    function _syncDropState() {
        if (ShelfService.overlayVisible)
            motion.open();
        else
            motion.close(false);
    }

    Connections {
        target: ShelfService
        function onOverlayVisibleChanged() { root._syncDropState(); }
    }

    Component.onCompleted: {
        if (ShelfService.overlayVisible)
            _syncDropState();
    }

    visible: ShelfService.overlayLoaded
    anchors {
        top: true
    }
    margins.top: Config.barHeight + 2

    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0

    WlrLayershell.namespace: "qs_modules"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: ShelfService.overlayVisible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: maxSurfaceWidth
    implicitHeight: maxSurfaceHeight
    color: "transparent"

    // Click-through mask: only the morphing glass card catches input/drops
    mask: ShelfService.overlayVisible ? cardInputRegion : emptyRegion

    Region { id: emptyRegion }
    Region {
        id: cardInputRegion
        item: shelfCard
    }

    // Real-time Hyprland frosted blur region synced once per frame to the droplet
    BackgroundEffect.blurRegion: (ShelfService.overlayLoaded && motion.blurVisible)
        ? cardBlurRegion
        : null
    Region {
        id: cardBlurRegion
        x: Math.max(0, Math.round(shelfCard.x))
        y: Math.max(0, Math.round(shelfCard.y))
        width: Math.max(1, Math.round(shelfCard.width))
        height: Math.max(1, Math.round(shelfCard.height))
        radius: Math.round(shelfCard.radius)
    }

    // Invisible drag handle for dragging ALL staged files at once from the count label
    Item {
        id: dragAllHandle
        x: 0
        y: 0
        width: 1
        height: 1

        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.active: countDragMouse.drag.active
        Drag.hotSpot.x: 34
        Drag.hotSpot.y: 14
        Drag.mimeData: ShelfService.count > 0 ? ({
            "text/uri-list": ShelfService.buildAllUriPayload(),
            "text/plain": ShelfService.items.map(it => it.path).join("\n")
        }) : ({})

        Drag.onDragStarted: ShelfService.draggingOut = true
        Drag.onDragFinished: {
            ShelfService.draggingOut = false;
            dragAllHandle.x = 0;
            dragAllHandle.y = 0;
        }
    }

    // =========================================================================
    // LIQUID GLASS WATERDROP CONTAINER (TEENAGE ENGINEERING × MACOS GLASS)
    // =========================================================================

    Rectangle {
        id: shelfCard

        anchors.horizontalCenter: parent.horizontalCenter
        width: motion.width
        height: motion.height
        y: motion.y
        radius: motion.radius
        opacity: motion.opacity

        // Translucent frosted glass driven by Matugen ThemeService + Hyprland blur
        color: Qt.alpha(Config.backgroundColor, Math.max(0.24, Config.backgroundOpacity - 0.16))
        border.width: 1
        border.color: ShelfService.isDropActive
            ? Qt.alpha(Config.accentColor, 0.85)
            : Qt.alpha(Config.textColor, 0.24)
        clip: true

        Behavior on border.color {
            ColorAnimation { duration: 140 }
        }

        focus: true
        Keys.onEscapePressed: ShelfService.hide()

        // Delicate liquid-glass top inner highlight rim
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 1
            anchors.leftMargin: shelfCard.radius
            anchors.rightMargin: shelfCard.radius
            height: 1
            color: Qt.alpha(Config.textColor, 0.16)
        }

        // Subtle bottom refractive sheen
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottomMargin: 1
            anchors.leftMargin: shelfCard.radius
            anchors.rightMargin: shelfCard.radius
            height: 1
            color: Qt.alpha(Config.textColor, 0.07)
        }

        // Translucent accent glass tint while dragging a file over the card (matches GIF frame 0150)
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Qt.alpha(Config.accentColor, ShelfService.isDropActive ? 0.18 : 0.0)

            Behavior on color {
                ColorAnimation { duration: 160; easing.type: Easing.OutCubic }
            }
        }

        // =====================================================================
        // 1) EMPTY DROP STATE (EXACT TS.GIF FRAME 0021 — NO HEADER, NO CLUTTER)
        // =====================================================================
        Item {
            id: emptyView
            width: motion.settledWidth
            height: motion.settledHeight
            anchors.centerIn: parent
            visible: root.isEmpty
            opacity: motion.contentOpacity
            scale: motion.contentScale
            transformOrigin: Item.Center

            Column {
                anchors.centerIn: parent
                spacing: 14

                // Crisp vector tray-drop glyph matching ts.gif's exact rounded inbox icon
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 40
                    height: 40
                    scale: ShelfService.isDropActive ? 1.10 : 1.0
                    y: ShelfService.isDropActive ? 3 : 0

                    Behavior on scale {
                        NumberAnimation {
                            duration: 240
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.4
                        }
                    }
                    Behavior on y {
                        NumberAnimation {
                            duration: 220
                            easing.type: Easing.OutCubic
                        }
                    }

                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true

                        // Outer rounded square tray
                        ShapePath {
                            strokeWidth: 2.2
                            strokeColor: ShelfService.isDropActive ? Config.accentColor : Config.textColor
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin

                            PathMove { x: 11; y: 5 }
                            PathLine { x: 29; y: 5 }
                            PathArc { x: 35; y: 11; radiusX: 6; radiusY: 6 }
                            PathLine { x: 35; y: 29 }
                            PathArc { x: 29; y: 35; radiusX: 6; radiusY: 6 }
                            PathLine { x: 11; y: 35 }
                            PathArc { x: 5; y: 29; radiusX: 6; radiusY: 6 }
                            PathLine { x: 5; y: 11 }
                            PathArc { x: 11; y: 5; radiusX: 6; radiusY: 6 }
                        }

                        // Tray lip notch inside bottom half
                        ShapePath {
                            strokeWidth: 2.2
                            strokeColor: ShelfService.isDropActive ? Config.accentColor : Config.textColor
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin

                            PathMove { x: 6; y: 24 }
                            PathLine { x: 14; y: 24 }
                            PathLine { x: 16.5; y: 27.5 }
                            PathLine { x: 23.5; y: 27.5 }
                            PathLine { x: 26; y: 24 }
                            PathLine { x: 34; y: 24 }
                        }

                        // Downward arrow
                        ShapePath {
                            strokeWidth: 2.2
                            strokeColor: ShelfService.isDropActive ? Config.accentColor : Config.textColor
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin

                            PathMove { x: 20; y: 11 }
                            PathLine { x: 20; y: 22 }
                        }

                        ShapePath {
                            strokeWidth: 2.2
                            strokeColor: ShelfService.isDropActive ? Config.accentColor : Config.textColor
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin

                            PathMove { x: 15.5; y: 18 }
                            PathLine { x: 20; y: 22.5 }
                            PathLine { x: 24.5; y: 18 }
                        }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    textFormat: Text.PlainText
                    text: ShelfService.isDropActive
                        ? "Release to drop"
                        : "Drop here, pick it up later"
                    font.family: Config.font
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    color: Config.textColor
                    opacity: ShelfService.isDropActive ? 1.0 : 0.92
                }
            }
        }

        // =====================================================================
        // 2) POPULATED SHELF VIEW (EXACT TS.GIF FRAMES 0043–0192)
        // =====================================================================
        ColumnLayout {
            id: populatedView
            width: Math.max(1, motion.settledWidth - 40)
            height: Math.max(1, motion.settledHeight - 27)
            anchors.horizontalCenter: parent.horizontalCenter
            y: 15
            spacing: 12
            visible: !root.isEmpty
            opacity: motion.contentOpacity
            scale: motion.contentScale
            transformOrigin: Item.Top

            // Minimal header row: "1 item" / "2 items" on left · Copy / Clear / Collapse on right
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                spacing: 10

                // Count label (draggable to drag ALL staged files at once!)
                Item {
                    id: countLabelHost
                    Layout.preferredWidth: countRow.implicitWidth + 8
                    Layout.preferredHeight: 26

                    Row {
                        id: countRow
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        spacing: 10

                        Text {
                            id: countText
                            textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                            text: ShelfService.count === 1 ? "1 item" : (ShelfService.count + " items")
                            font.family: root.monoFont
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: countDragMouse.containsMouse ? Config.textColor : Config.subtextColor

                            Behavior on color {
                                ColorAnimation { duration: Config.animDurationShort }
                            }
                        }

                        Text {
                            visible: ShelfService.statusToast !== ""
                            textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                            text: "· " + ShelfService.statusToast
                            font.family: root.monoFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Config.accentColor
                        }
                    }

                    MouseArea {
                        id: countDragMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        drag.target: dragAllHandle
                        drag.threshold: 6

                        onPressed: {
                            countLabelHost.grabToImage(result => {
                                if (result)
                                    dragAllHandle.Drag.imageSource = result.url;
                            });
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // Bare minimalist icon trio matching ts.gif: Copy · Clear · Collapse
                BareIconAction {
                    icon: "󰆏"
                    accessibleLabel: "Copy all files"
                    onActivated: ShelfService.copyAll()
                }

                BareIconAction {
                    icon: "󰆴"
                    destructive: true
                    accessibleLabel: "Clear shelf"
                    onActivated: ShelfService.clearAll()
                }

                BareIconAction {
                    icon: "󰅃"
                    accessibleLabel: "Hide shelf"
                    onActivated: ShelfService.hide()
                }
            }

            // Generous horizontal thumbnail strip
            ListView {
                id: fileList
                Layout.fillWidth: true
                Layout.fillHeight: true
                orientation: ListView.Horizontal
                spacing: 14
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickDeceleration: 2400
                model: ShelfService.items

                add: Transition {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 180; easing.type: Easing.OutCubic }
                }

                displaced: Transition {
                    NumberAnimation {
                        properties: "x"
                        duration: 280
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Config.appleCurve
                    }
                }

                delegate: ShelfFileTile {
                    id: fileTileDelegate
                    required property var modelData
                    entry: fileTileDelegate.modelData
                }

                // Vertical mouse wheel scrolls horizontally when 4+ files are staged
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        const delta = event.angleDelta.x !== 0 ? event.angleDelta.x : event.angleDelta.y;
                        if (delta === 0)
                            return;
                        const maxX = Math.max(0, fileList.contentWidth - fileList.width);
                        fileList.contentX = Math.max(0, Math.min(maxX, fileList.contentX - delta * 0.8));
                        event.accepted = true;
                    }
                }
            }
        }

        // =====================================================================
        // EXTERNAL FILE DROP ZONE
        // =====================================================================
        DropArea {
            id: cardDropArea
            anchors.fill: parent
            z: 20

            function acceptsDrag(drag): bool {
                if (ShelfService.draggingOut)
                    return false;
                if (drag.hasUrls || drag.hasText)
                    return true;
                const fmts = drag.formats || [];
                for (let i = 0; i < fmts.length; i++) {
                    if (fmts[i].indexOf("uri-list") !== -1 || fmts[i].indexOf("file") !== -1 || fmts[i].indexOf("text/plain") !== -1)
                        return true;
                }
                return false;
            }

            onEntered: drag => {
                if (acceptsDrag(drag)) {
                    ShelfService.setCardDragHover(true);
                    drag.acceptProposedAction();
                } else {
                    drag.accepted = false;
                }
            }

            onPositionChanged: drag => {
                if (acceptsDrag(drag)) {
                    ShelfService.setCardDragHover(true);
                    drag.acceptProposedAction();
                }
            }

            onExited: {
                ShelfService.setCardDragHover(false);
            }

            onDropped: drop => {
                if (ShelfService.draggingOut) {
                    drop.accepted = false;
                    return;
                }
                if (drop.hasUrls && drop.urls.length > 0) {
                    ShelfService.addDroppedUrls(drop.urls);
                    drop.acceptProposedAction();
                    return;
                }
                const uriList = typeof drop.getDataAsString === "function"
                    ? drop.getDataAsString("text/uri-list")
                    : "";
                if (uriList && uriList.trim().length > 0) {
                    ShelfService.addDroppedText(uriList);
                    drop.acceptProposedAction();
                    return;
                }
                if (drop.hasText) {
                    ShelfService.addDroppedText(drop.text);
                    drop.acceptProposedAction();
                    return;
                }
                ShelfService.setCardDragHover(false);
            }
        }
    }

    // =========================================================================
    // BARE MINIMAL HEADER ICON ACTION (ZERO BOX CLUTTER)
    // =========================================================================
    component BareIconAction: Rectangle {
        id: btn
        required property string icon
        property string accessibleLabel: ""
        property bool destructive: false
        signal activated

        Layout.preferredWidth: 28
        Layout.preferredHeight: 28
        radius: 14
        color: {
            if (btnMouse.pressed)
                return destructive ? Qt.alpha(Config.errorColor, 0.24) : Qt.alpha(Config.textColor, 0.16);
            if (btnMouse.containsMouse)
                return destructive ? Qt.alpha(Config.errorColor, 0.14) : Qt.alpha(Config.textColor, 0.10);
            return "transparent";
        }
        scale: btnMouse.pressed ? 0.88 : 1.0

        Behavior on color {
            ColorAnimation { duration: 120 }
        }
        Behavior on scale {
            NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
        }

        Accessible.role: Accessible.Button
        Accessible.name: accessibleLabel

        Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: btn.icon
            font.family: root.monoFont
            font.pixelSize: 15
            color: (btn.destructive && btnMouse.containsMouse)
                ? Config.errorColor
                : (btnMouse.containsMouse ? Config.textColor : Config.subtextColor)

            Behavior on color {
                ColorAnimation { duration: 120 }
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
