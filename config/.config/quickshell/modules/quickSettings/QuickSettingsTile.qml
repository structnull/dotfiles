pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.config

Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property string subLabel: ""

    property bool active: false
    property bool hasDetails: false
    property bool wide: false

    signal toggled
    signal openDetails

    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property bool isHovered: root.wide
        ? (primaryMouse.containsMouse || detailsMouse.containsMouse)
        : compactMouse.containsMouse
    readonly property bool isPressed: root.wide
        ? (primaryMouse.pressed || detailsMouse.pressed)
        : compactMouse.pressed

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: root.wide ? 54 : 44
    radius: 4
    clip: true

    color: root.active ? Config.activeIndicatorBg : "transparent"

    border.width: 1
    border.color: {
        if (root.active)
            return Config.activeIndicatorBg;
        if (root.isHovered)
            return Qt.alpha(Config.textColor, 0.22);
        return Qt.alpha(Config.textColor, 0.12);
    }

    scale: root.isPressed ? 0.98 : 1.0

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

    Behavior on scale {
        NumberAnimation {
            duration: 90
            easing.type: Easing.OutCubic
        }
    }

    // ==================== WIDE SPLIT-ACTION MODE ====================
    RowLayout {
        visible: root.wide
        anchors.fill: parent
        spacing: 0

        // Primary toggle tap target (left)
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Accessible.role: Accessible.Button
            Accessible.name: root.label + (root.subLabel !== "" ? ", " + root.subLabel : "")

            Rectangle {
                anchors.fill: parent
                color: {
                    if (!primaryMouse.containsMouse)
                        return "transparent";
                    return root.active
                        ? Qt.alpha(Config.activeIndicatorFg, 0.08)
                        : Qt.alpha(Config.textColor, 0.06);
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 9

                Text {
                    textFormat: Text.PlainText
                    text: root.icon
                    font.family: Config.font
                    font.pixelSize: 16
                    color: root.active
                        ? Config.activeIndicatorFg
                        : (primaryMouse.containsMouse ? Config.textColor : Config.subtextColor)
                    Layout.alignment: Qt.AlignVCenter
                    Accessible.ignored: true

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.animDurationShort
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: root.label
                        font.family: Config.font
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: root.active
                            ? Config.activeIndicatorFg
                            : (primaryMouse.containsMouse ? Config.textColor : Config.subtextColor)
                        elide: Text.ElideRight

                        Behavior on color {
                            ColorAnimation {
                                duration: Config.animDurationShort
                            }
                        }
                    }

                    Text {
                        visible: root.subLabel !== ""
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: root.subLabel
                        font.family: root.monoFont
                        font.pixelSize: 10
                        color: root.active ? Qt.alpha(Config.activeIndicatorFg, 0.72) : Config.mutedColor
                        elide: Text.ElideRight

                        Behavior on color {
                            ColorAnimation {
                                duration: Config.animDurationShort
                            }
                        }
                    }
                }
            }

            MouseArea {
                id: primaryMouse
                anchors.fill: parent
                enabled: root.wide
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                pressAndHoldInterval: 350

                property bool holdTriggered: false

                onPressed: holdTriggered = false

                onPressAndHold: mouse => {
                    if (mouse.button === Qt.LeftButton && root.hasDetails) {
                        holdTriggered = true;
                        root.openDetails();
                    }
                }

                onClicked: mouse => {
                    if (holdTriggered) {
                        holdTriggered = false;
                        return;
                    }

                    if (mouse.button === Qt.RightButton && root.hasDetails)
                        root.openDetails();
                    else
                        root.toggled();
                }
            }
        }

        // 1px vertical hairline separator
        Rectangle {
            visible: root.hasDetails
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            color: root.active
                ? Qt.alpha(Config.activeIndicatorFg, 0.22)
                : Qt.alpha(Config.textColor, 0.10)

            Behavior on color {
                ColorAnimation {
                    duration: Config.animDurationShort
                }
            }
        }

        // Details chevron tap target (right)
        Item {
            visible: root.hasDetails
            Layout.preferredWidth: 28
            Layout.fillHeight: true

            Accessible.role: Accessible.Button
            Accessible.name: root.label + " settings"

            Rectangle {
                anchors.fill: parent
                color: {
                    if (!detailsMouse.containsMouse)
                        return "transparent";
                    return root.active
                        ? Qt.alpha(Config.activeIndicatorFg, 0.12)
                        : Qt.alpha(Config.textColor, 0.06);
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "›"
                font.family: Config.font
                font.pixelSize: 16
                font.weight: Font.Medium
                color: root.active
                    ? Config.activeIndicatorFg
                    : (detailsMouse.containsMouse ? Config.textColor : Config.mutedColor)
                Accessible.ignored: true

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }
            }

            MouseArea {
                id: detailsMouse
                anchors.fill: parent
                enabled: root.wide && root.hasDetails
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openDetails()
            }
        }
    }

    // ==================== COMPACT SWITCH MODE ====================
    Item {
        visible: !root.wide
        anchors.fill: parent

        Accessible.role: Accessible.Button
        Accessible.name: root.label

        Rectangle {
            anchors.fill: parent
            color: {
                if (!compactMouse.containsMouse)
                    return "transparent";
                return root.active
                    ? Qt.alpha(Config.activeIndicatorFg, 0.08)
                    : Qt.alpha(Config.textColor, 0.06);
            }

            Behavior on color {
                ColorAnimation {
                    duration: Config.animDurationShort
                }
            }
        }

        RowLayout {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 14)
            spacing: 6

            Text {
                textFormat: Text.PlainText
                text: root.icon
                font.family: Config.font
                font.pixelSize: 14
                color: root.active
                    ? Config.activeIndicatorFg
                    : (compactMouse.containsMouse ? Config.textColor : Config.subtextColor)
                Layout.alignment: Qt.AlignVCenter
                Accessible.ignored: true

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: root.label
                font.family: Config.font
                font.pixelSize: 11
                font.weight: root.active ? Font.DemiBold : Font.Medium
                color: root.active
                    ? Config.activeIndicatorFg
                    : (compactMouse.containsMouse ? Config.textColor : Config.subtextColor)
                elide: Text.ElideRight
                Layout.alignment: Qt.AlignVCenter

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }
            }
        }

        MouseArea {
            id: compactMouse
            anchors.fill: parent
            enabled: !root.wide
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            pressAndHoldInterval: 350

            property bool holdTriggered: false

            onPressed: holdTriggered = false

            onPressAndHold: mouse => {
                if (mouse.button === Qt.LeftButton && root.hasDetails) {
                    holdTriggered = true;
                    root.openDetails();
                }
            }

            onClicked: mouse => {
                if (holdTriggered) {
                    holdTriggered = false;
                    return;
                }

                if (mouse.button === Qt.RightButton && root.hasDetails)
                    root.openDetails();
                else
                    root.toggled();
            }
        }
    }
}
