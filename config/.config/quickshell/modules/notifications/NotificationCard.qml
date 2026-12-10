pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

import qs.config
import qs.services

Item {
    id: root

    // ========================================================================
    // PROPERTIES
    // ========================================================================

    // The notification wrapper (from NotificationService)
    required property var wrapper

    // Popup mode (true) or history mode (false)
    property bool popupMode: false

    // Internal state for exit animation
    property bool isExiting: false
    property bool isCollapsed: false

    // ========================================================================
    // PROPERTIES DERIVED FROM WRAPPER
    // ========================================================================

    readonly property int notifId: wrapper ? wrapper.notifId : -1
    readonly property string summary: wrapper ? wrapper.summary : ""
    readonly property string body: wrapper ? wrapper.body : ""
    readonly property string appName: wrapper ? wrapper.appName : "System"
    readonly property string appIcon: wrapper ? wrapper.appIcon : ""
    readonly property string image: wrapper ? wrapper.image : ""
    readonly property int urgency: wrapper ? wrapper.urgency : 0
    readonly property bool isUrgent: wrapper ? wrapper.isUrgent : false
    readonly property var actions: wrapper ? wrapper.actions : []
    readonly property bool hasActions: wrapper ? wrapper.hasActions : false
    readonly property bool showPopup: wrapper ? wrapper.popup : false
    readonly property string timeStr: !popupMode && wrapper ? wrapper.ageAt(TimeService.date) : ""

    // Check if paused (hover)
    readonly property bool isPaused: wrapper && wrapper.isPaused

    RetainableLock {
        object: root.wrapper?.notification ?? null
        locked: root.isExiting
    }

    readonly property var defaultAction: actions.find(action => action?.identifier === "default") ?? null
    readonly property var visibleActions: actions.filter(action => action && action.identifier !== "default")
    readonly property url iconSource: NotificationService.getIconSource(root.appIcon, root.image)
    readonly property bool hasVisual: (iconSource + "") !== "" && notifImage.status !== Image.Error

    HoverHandler {
        id: hover
        onHoveredChanged: {
            if (root.popupMode) {
                if (hovered)
                    NotificationService.setHovered(root.notifId);
                else if (NotificationService.hoveredNotificationId === root.notifId)
                    NotificationService.clearHovered();
            }
        }
    }

    MouseArea {
        width: parent.width
        height: root.visualHeight
        acceptedButtons: Qt.RightButton | Qt.LeftButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.startExitAnimation(true);
            else if (root.defaultAction)
                root.defaultAction.invoke();
            else if (root.popupMode)
                root.startExitAnimation(false);
        }
    }

    // ========================================================================
    // DIMENSIONS
    // ========================================================================

    readonly property int visualHeight: contentColumn.implicitHeight + (popupMode ? 24 : 20)
    implicitWidth: Config.notifWidth

    implicitHeight: {
        if (isCollapsed)
            return 0;
        if (popupMode && !showPopup)
            return 0;
        if (!wrapper)
            return 0;
        return popupMode ? visualHeight + Config.notifSpacing : visualHeight;
    }

    visible: !isCollapsed && (popupMode ? showPopup : true) && opacity > 0 && wrapper !== null

    // ========================================================================
    // VISUAL
    // ========================================================================

    Rectangle {
        id: clippedContainer
        width: parent.width
        height: root.visualHeight
        visible: root.wrapper !== null
        radius: root.popupMode ? 6 : 4
        clip: true
        color: {
            if (root.popupMode)
                return Config.backgroundTransparentColor;
            if (root.isUrgent)
                return hover.hovered ? Qt.alpha(Config.errorColor, 0.14) : Qt.alpha(Config.errorColor, 0.10);
            return hover.hovered ? Qt.alpha(Config.textColor, 0.06) : "transparent";
        }
        border.width: root.popupMode ? 1 : 0
        border.color: root.isUrgent ? Qt.alpha(Config.errorColor, 0.45) : Qt.alpha(Config.textColor, 0.18)

        Behavior on color {
            ColorAnimation {
                duration: Config.animDurationShort
            }
        }

        // Bottom hairline (history mode)
        Rectangle {
            visible: !root.popupMode
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 1
            color: Qt.alpha(Config.textColor, 0.08)
        }

        // Expiry progress hairline (popup mode)
        Rectangle {
            id: expiryBar
            visible: root.popupMode
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1.5
            color: Qt.alpha(Config.textColor, 0.35)
            transform: Scale {
                id: expiryScale
                origin.x: 0
                xScale: 1.0
            }

            NumberAnimation {
                id: expiryAnim
                target: expiryScale
                property: "xScale"
                from: 1.0
                to: 0.0
                duration: root.wrapper ? Math.max(1, root.wrapper.totalTime) : Config.notifTimeout
                running: root.popupMode && root.showPopup
                paused: root.isPaused
            }
        }

        // Content
        ColumnLayout {
            id: contentColumn
            anchors.fill: parent
            anchors.leftMargin: root.popupMode ? 12 : 8
            anchors.rightMargin: root.popupMode ? 12 : 8
            anchors.topMargin: root.popupMode ? 12 : 10
            anchors.bottomMargin: root.popupMode ? 12 : 10
            spacing: 8

            // Main row: Optional Icon/Image + Text
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                // 36x36 square icon/image (only when present)
                Rectangle {
                    visible: root.hasVisual
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    Layout.alignment: Qt.AlignTop
                    radius: 4
                    clip: true
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.alpha(Config.textColor, 0.12)

                    Image {
                        id: notifImage
                        anchors.fill: parent
                        anchors.margins: root.image !== "" ? 0 : 5
                        fillMode: Image.PreserveAspectCrop

                        asynchronous: true
                        cache: false
                        smooth: true
                        sourceSize: Qt.size(84, 84)

                        source: root.iconSource
                    }
                }

                // Text column
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    // Top meta row: APPNAME [· URGENT] + timeStr + dismiss ×
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            textFormat: Text.PlainText
                            text: root.isUrgent ? (root.appName.toUpperCase() + " · URGENT") : root.appName.toUpperCase()
                            color: root.isUrgent ? Config.errorColor : Config.mutedColor
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            font.letterSpacing: 0.8
                            font.weight: root.isUrgent ? Font.DemiBold : Font.Medium
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Text {
                            textFormat: Text.PlainText
                            visible: !root.popupMode && root.timeStr !== ""
                            text: root.timeStr
                            color: Config.mutedColor
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                        }

                        Rectangle {
                            id: closeButton
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            radius: 3
                            color: closeMouseArea.containsMouse ? Qt.alpha(Config.textColor, 0.10) : "transparent"
                            opacity: root.popupMode || hover.hovered || closeMouseArea.containsMouse ? 1.0 : 0.45

                            Behavior on color {
                                ColorAnimation {
                                    duration: Config.animDurationShort
                                }
                            }

                            Text {
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                text: "×"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                color: closeMouseArea.containsMouse ? Config.textColor : Config.mutedColor
                            }

                            MouseArea {
                                id: closeMouseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    mouse.accepted = true;
                                    root.startExitAnimation(true);
                                }
                            }
                        }
                    }

                    // Summary
                    Text {
                        text: root.summary
                        color: Config.textColor
                        font.family: Config.font
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        visible: text !== ""
                        textFormat: Text.PlainText
                    }

                    // Body
                    Text {
                        text: root.body
                        color: Config.subtextColor
                        font.family: Config.font
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        visible: text !== ""
                        textFormat: Text.StyledText
                        onLinkActivated: link => Qt.openUrlExternally(link)
                    }
                }
            }

            // Action buttons
            Flow {
                Layout.fillWidth: true
                visible: root.visibleActions.length > 0
                spacing: 6

                Repeater {
                    model: root.visibleActions
                    delegate: Rectangle {
                        id: actionBtn
                        required property NotificationAction modelData

                        height: 26
                        width: actionLabel.implicitWidth + 18
                        radius: 4
                        color: actionMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"
                        border.width: 1
                        border.color: Qt.alpha(Config.textColor, 0.14)

                        Behavior on color {
                            ColorAnimation {
                                duration: Config.animDurationShort
                            }
                        }

                        Text {
                            id: actionLabel
                            textFormat: Text.PlainText
                            anchors.centerIn: parent
                            text: actionBtn.modelData?.text || "Open"
                            font.family: Config.font
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: actionMouse.containsMouse ? Config.textColor : Config.subtextColor
                        }

                        MouseArea {
                            id: actionMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                mouse.accepted = true;
                                actionBtn.modelData?.invoke();
                            }
                        }
                    }
                }
            }
        }
    }

    // ========================================================================
    // EXIT ANIMATION
    // ========================================================================

    function startExitAnimation(removeCompletely) {
        if (isExiting)
            return;
        isExiting = true;
        exitAnim.removeCompletely = removeCompletely;
        exitAnim.start();
    }

    SequentialAnimation {
        id: exitAnim
        property bool removeCompletely: false

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "opacity"
                to: 0
                duration: Config.animDuration
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: root
                property: "x"
                to: 50
                duration: Config.animDuration
                easing.type: Easing.InQuad
            }
        }

        ScriptAction {
            script: root.isCollapsed = true
        }

        PauseAnimation {
            duration: Config.animDuration
        }

        ScriptAction {
            script: {
                const id = root.notifId;

                if (exitAnim.removeCompletely) {
                    NotificationService.removeNotification(id);
                } else {
                    NotificationService.expireNotification(id);
                }

                root.opacity = 1;
                root.x = 0;
                root.isCollapsed = false;
                root.isExiting = false;
            }
        }
    }
}
