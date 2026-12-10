pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import QtQuick.Layouts
import QtQuick.Controls.Basic
import qs.config
import qs.services
import "../../components/"

QsPopupWindow {
    id: root

    popupWidth: 400
    popupMaxHeight: 600
    anchorSide: "right"
    contentImplicitHeight: popupMaxHeight - 32

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ========== HEADER ==========
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Title and mono subtitle
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    textFormat: Text.PlainText
                    text: "Notifications"
                    font.family: Config.font
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Config.textColor
                }

                Text {
                    textFormat: Text.PlainText
                    visible: NotificationService.count > 0 || NotificationService.dndEnabled
                    text: NotificationService.dndEnabled ? "DND ACTIVE" : (NotificationService.count + " UNREAD")
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.letterSpacing: 0.6
                    color: NotificationService.dndEnabled ? Config.textColor : Config.mutedColor
                }
            }

            // DND Toggle Button (OP-XY inverted polarity)
            Rectangle {
                Layout.preferredHeight: 28
                Layout.preferredWidth: dndContent.implicitWidth + 16
                radius: 4
                color: NotificationService.dndEnabled
                    ? Config.activeIndicatorBg
                    : (dndMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent")
                border.width: 1
                border.color: NotificationService.dndEnabled
                    ? Config.activeIndicatorBg
                    : Qt.alpha(Config.textColor, 0.12)

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }

                Behavior on border.color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }

                Row {
                    id: dndContent
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        text: NotificationService.dndEnabled ? "󰂛" : "󰂚"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                        color: NotificationService.dndEnabled ? Config.activeIndicatorFg : Config.subtextColor
                    }

                    Text {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        text: "DND"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6
                        color: NotificationService.dndEnabled ? Config.activeIndicatorFg : Config.textColor
                    }
                }

                MouseArea {
                    id: dndMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotificationService.toggleDnd()
                }
            }

            // Clear All Button
            Rectangle {
                visible: NotificationService.count > 0
                Layout.preferredHeight: 28
                Layout.preferredWidth: clearLabel.implicitWidth + 16
                radius: 4
                color: clearMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"
                border.width: 1
                border.color: Qt.alpha(Config.textColor, 0.12)

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }

                Text {
                    id: clearLabel
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    text: "Clear"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.letterSpacing: 0.4
                    color: clearMouse.containsMouse ? Config.textColor : Config.subtextColor
                }

                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotificationService.clearAll()
                }
            }
        }

        // ========== SEPARATOR ==========
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.alpha(Config.textColor, 0.10)
        }

        // ========== NOTIFICATION LIST ==========
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: listView
                anchors.fill: parent
                clip: true
                spacing: 2
                visible: NotificationService.count > 0

                model: ScriptModel {
                    comparisonMode: ObjectComparison.Identity
                    values: Array.from(NotificationService.notifications)
                }

                add: Transition {
                    NumberAnimation {
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: Config.animPage - 30
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        property: "x"
                        from: 24
                        to: 0
                        duration: Config.animPage
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Config.appleCurve
                    }
                }

                remove: Transition {
                    NumberAnimation {
                        property: "opacity"
                        to: 0
                        duration: Config.animClose
                        easing.type: Easing.OutCubic
                    }
                }

                displaced: Transition {
                    NumberAnimation {
                        properties: "y"
                        duration: Config.animPage
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Config.appleCurve
                    }
                }

                delegate: NotificationCard {
                    required property var modelData

                    wrapper: modelData
                    popupMode: false
                    width: listView.width
                }

                ScrollBar.vertical: ScrollBar {
                    id: scrollBar
                    active: listView.moving || listView.contentHeight > listView.height
                    policy: ScrollBar.AsNeeded

                    contentItem: Rectangle {
                        implicitWidth: 3
                        implicitHeight: 100
                        radius: 1.5
                        color: Qt.alpha(Config.textColor, 0.22)
                        opacity: scrollBar.active ? 1.0 : 0.0
                    }

                    background: Rectangle {
                        implicitWidth: 3
                        color: "transparent"
                    }
                }
            }

            // Quiet empty state
            Text {
                anchors.centerIn: parent
                visible: NotificationService.count === 0
                textFormat: Text.PlainText
                text: "No notifications"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                font.letterSpacing: 0.4
                color: Config.mutedColor
            }
        }
    }
}
