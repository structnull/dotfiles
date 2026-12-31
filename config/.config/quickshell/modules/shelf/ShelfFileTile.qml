pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import qs.config
import qs.services

Item {
    id: tile

    required property var entry

    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property bool isImage: !!(entry && entry.isImage)
    readonly property bool hovered: tileMouse.containsMouse || closeMouse.containsMouse
    readonly property bool dragging: tileMouse.drag.active

    width: 124
    height: 168

    // Organic droplet pop-in when a file lands on the shelf
    property real spawnScale: 0.76
    property real spawnOpacity: 0.0

    Component.onCompleted: {
        spawnScale = 1.0;
        spawnOpacity = 1.0;
    }

    scale: dragging ? 0.92 : (tileMouse.pressed ? 0.96 : spawnScale)
    opacity: dragging ? 0.55 : spawnOpacity

    Behavior on spawnScale {
        NumberAnimation {
            duration: 320
            easing.type: Easing.OutBack
            easing.overshoot: 1.35
        }
    }
    Behavior on spawnOpacity {
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }
    Behavior on scale {
        NumberAnimation {
            duration: 140
            easing.type: Easing.OutCubic
        }
    }
    Behavior on opacity {
        NumberAnimation {
            duration: 120
            easing.type: Easing.OutCubic
        }
    }

    // Invisible drag target bound to MouseArea.drag.active for native Wayland Drag.Automatic
    Item {
        id: dragHandle
        x: 0
        y: 0
        width: 1
        height: 1

        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.active: tileMouse.drag.active
        Drag.hotSpot.x: 56
        Drag.hotSpot.y: 54
        Drag.mimeData: tile.entry ? ({
            "text/uri-list": tile.entry.url + "\r\n",
            "text/plain": tile.entry.path
        }) : ({})

        Drag.onDragStarted: {
            ShelfService.draggingOut = true;
        }
        Drag.onDragFinished: {
            ShelfService.draggingOut = false;
            dragHandle.x = 0;
            dragHandle.y = 0;
        }
    }

    // Large rounded thumbnail well (exact ts.gif proportion, zero outer card box)
    Item {
        id: thumbWell
        anchors.top: parent.top
        anchors.topMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        width: 112
        height: 108

        // Frosted surface for non-images or while image decodes
        Rectangle {
            anchors.fill: parent
            radius: 16
            color: tile.isImage && thumbImage.status === Image.Ready
                ? "transparent"
                : Qt.alpha(Config.surface1Color, 0.52)
            border.width: 1
            border.color: tile.hovered
                ? Qt.alpha(Config.textColor, 0.34)
                : Qt.alpha(Config.textColor, 0.16)

            Behavior on border.color {
                ColorAnimation { duration: Config.animDurationShort }
            }
        }

        // Source thumbnail (2x retina for 112x108; cache:false releases RAM on close)
        Image {
            id: thumbImage
            anchors.fill: parent
            anchors.margins: 1
            source: tile.isImage && tile.entry ? tile.entry.url : ""
            sourceSize: Qt.size(224, 216)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            visible: false
        }

        // Lazy-loaded rounded artwork mask (zero FBO VRAM for non-image files/dirs)
        Loader {
            anchors.fill: parent
            anchors.margins: 1
            active: tile.isImage && thumbImage.status === Image.Ready

            sourceComponent: Item {
                anchors.fill: parent

                Rectangle {
                    id: imageMask
                    anchors.fill: parent
                    radius: 15
                    visible: false
                    layer.enabled: true
                }

                MultiEffect {
                    anchors.fill: parent
                    source: thumbImage
                    maskEnabled: true
                    maskSource: imageMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
            }
        }

        // Refined Teenage Engineering icon + type label for non-image files / directories
        Column {
            anchors.centerIn: parent
            spacing: 6
            visible: !tile.isImage || thumbImage.status !== Image.Ready

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: tile.entry ? tile.entry.icon : "󰈔"
                font.family: tile.monoFont
                font.pixelSize: 32
                color: (tile.entry && tile.entry.isDir) ? Config.accentColor : Config.textColor
                opacity: 0.92
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: tile.entry ? tile.entry.ext : ""
                font.family: tile.monoFont
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 1.0
                color: Config.mutedColor
            }
        }

        // Subtle glass rim over artwork
        Rectangle {
            anchors.fill: parent
            radius: 16
            color: "transparent"
            border.width: 1
            border.color: tile.hovered
                ? Qt.alpha(Config.textColor, 0.34)
                : Qt.alpha(Config.textColor, 0.14)

            Behavior on border.color {
                ColorAnimation { duration: Config.animDurationShort }
            }
        }
    }

    // Clean 2-line centered filename directly beneath thumbnail (matches ts.gif)
    Text {
        anchors.top: thumbWell.bottom
        anchors.topMargin: 8
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        textFormat: Text.PlainText
        text: tile.entry ? tile.entry.name : ""
        font.family: Config.font
        font.pixelSize: 12
        font.weight: tile.hovered ? Font.DemiBold : Font.Medium
        color: tile.hovered ? Config.textColor : Config.subtextColor
        horizontalAlignment: Text.AlignHCenter
        maximumLineCount: 2
        wrapMode: Text.WrapAnywhere
        elide: Text.ElideRight
        lineHeight: 1.15

        Behavior on color {
            ColorAnimation { duration: Config.animDurationShort }
        }
    }

    // Native drag-out, double-click open, right-click copy, middle-click remove
    MouseArea {
        id: tileMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: tile.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

        drag.target: dragHandle
        drag.threshold: 8
        preventStealing: true

        onPressed: mouse => {
            if (mouse.button !== Qt.LeftButton)
                return;
            thumbWell.grabToImage(result => {
                if (result)
                    dragHandle.Drag.imageSource = result.url;
            }, Qt.size(112, 108));
        }

        onClicked: mouse => {
            if (!tile.entry)
                return;
            if (mouse.button === Qt.RightButton)
                ShelfService.copyItem(tile.entry.path);
            else if (mouse.button === Qt.MiddleButton)
                ShelfService.removeItem(tile.entry.path);
        }

        onDoubleClicked: mouse => {
            if (mouse.button === Qt.LeftButton && tile.entry)
                ShelfService.openItem(tile.entry.path);
        }
    }

    // Floating circular "×" dismiss button on hover (exact ts.gif frame 0064 & 0192)
    Rectangle {
        id: closeBadge
        z: 6
        width: 24
        height: 24
        radius: 12
        anchors.top: thumbWell.top
        anchors.right: thumbWell.right
        anchors.topMargin: -6
        anchors.rightMargin: -6

        opacity: tile.hovered && !tile.dragging ? 1.0 : 0.0
        scale: tile.hovered && !tile.dragging ? (closeMouse.pressed ? 0.86 : 1.0) : 0.65
        visible: opacity > 0.01

        color: closeMouse.containsMouse
            ? Config.errorColor
            : Qt.alpha(Config.surface2Color, 0.92)
        border.width: 1
        border.color: closeMouse.containsMouse
            ? Qt.alpha(Config.errorColor, 0.9)
            : Qt.alpha(Config.textColor, 0.28)

        Behavior on opacity {
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
        }
        Behavior on color {
            ColorAnimation { duration: Config.animDurationShort }
        }

        Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "×"
            font.family: tile.monoFont
            font.pixelSize: 13
            font.weight: Font.Bold
            color: closeMouse.containsMouse ? "#ffffff" : Config.textColor
        }

        MouseArea {
            id: closeMouse
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (tile.entry)
                    ShelfService.removeItem(tile.entry.path);
            }
        }
    }
}
