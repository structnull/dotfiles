pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.config

Item {
    id: root

    property real value: 0
    property real from: 0
    property real to: 1
    property string icon: ""
    property string accessibleName: ""
    property bool showPercentage: true
    property bool alwaysShowPercentage: false
    property bool percentageFromRawValue: false
    property color fillColor: Config.accentColor
    property bool hasDetails: false
    property string detailsIcon: ""
    property real visualValue: 0
    readonly property real clampedValue: clampValue(value)

    activeFocusOnTab: accessibleName !== ""
    Accessible.role: Accessible.Slider
    Accessible.name: accessibleName
    Accessible.onIncreaseAction: stepBy(1)
    Accessible.onDecreaseAction: stepBy(-1)
    Keys.onLeftPressed: stepBy(-1)
    Keys.onRightPressed: stepBy(1)
    Keys.onDownPressed: stepBy(-1)
    Keys.onUpPressed: stepBy(1)
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Home)
            moveTo(from);
        else if (event.key === Qt.Key_End)
            moveTo(to);
        else
            return;
        event.accepted = true;
    }

    function moveTo(nextValue: real) {
        visualValue = clampValue(nextValue);
        moved(visualValue);
    }

    function stepBy(direction: int) {
        moveTo(visualValue + direction * (to - from) * 0.05);
    }

    Behavior on visualValue {
        enabled: !sliderMouse.pressed
        NumberAnimation {
            duration: Config.animDuration
            easing.type: Easing.OutCubic
        }
    }

    signal moved(real newValue)
    signal iconClicked
    signal openDetails

    implicitHeight: 34
    Layout.fillWidth: true

    function clampValue(rawValue: real): real {
        return Math.max(from, Math.min(to, rawValue));
    }

    Component.onCompleted: {
        visualValue = clampedValue;
    }

    onClampedValueChanged: {
        if (!sliderMouse.pressed)
            visualValue = clampedValue;
    }

    RowLayout {
        anchors.fill: parent
        spacing: 8

        // Flat bare icon button
        Rectangle {
            id: iconBtn
            visible: root.icon !== ""
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            Layout.alignment: Qt.AlignVCenter
            radius: 4
            color: iconMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"

            Behavior on color {
                ColorAnimation {
                    duration: Config.animDurationShort
                }
            }

            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: root.icon
                font.family: Config.font
                font.pixelSize: 15
                color: iconMouse.containsMouse ? Config.textColor : Config.subtextColor

                scale: iconMouse.pressed ? 0.88 : 1.0
                Behavior on scale {
                    NumberAnimation {
                        duration: Config.animDurationShort
                    }
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }
            }

            MouseArea {
                id: iconMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: root.iconClicked()
            }
        }

        // Precision rail slider area
        Item {
            id: sliderContainer
            Layout.fillWidth: true
            Layout.fillHeight: true

            readonly property real percent: {
                const span = root.to - root.from;
                if (span === 0)
                    return 0;
                const p = (root.visualValue - root.from) / span;
                return Math.max(0, Math.min(1, p));
            }

            // Razor-thin 3px precision track
            Rectangle {
                id: track
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -1
                height: 3
                radius: 1.5
                color: Qt.alpha(Config.textColor, 0.14)
            }

            // Solid active fill
            Rectangle {
                id: fill
                anchors.left: track.left
                anchors.verticalCenter: track.verticalCenter
                height: track.height
                radius: track.radius
                width: track.width * sliderContainer.percent
                color: root.fillColor
            }

            // 25% / 50% / 75% hairline ruler ticks underneath
            Repeater {
                model: 3

                Rectangle {
                    required property int index

                    readonly property real tickPos: (index + 1) / 4
                    readonly property bool active: tickPos <= sliderContainer.percent

                    x: Math.round(track.x + track.width * tickPos)
                    y: track.y + track.height + 3
                    width: 1
                    height: 2
                    color: active ? Qt.alpha(root.fillColor, 0.55) : Qt.alpha(Config.textColor, 0.22)
                }
            }

            // Precision vertical needle cap
            Rectangle {
                id: needle
                x: Math.max(0, Math.min(track.width - width, track.width * sliderContainer.percent - width / 2))
                y: track.y + (track.height - height) / 2
                width: 2
                height: (sliderMouse.pressed || sliderMouse.containsMouse) ? 12 : 10
                radius: 1
                color: root.activeFocus ? Config.textColor : root.fillColor

                Behavior on height {
                    NumberAnimation {
                        duration: Config.animDurationShort
                        easing.type: Easing.OutCubic
                    }
                }
            }

            MouseArea {
                id: sliderMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                preventStealing: true

                function updateFromMouse(mouseX: real) {
                    if (width <= 0)
                        return;
                    const pct = Math.max(0, Math.min(1, mouseX / width));
                    root.moveTo(root.from + (root.to - root.from) * pct);
                }

                onPressed: mouse => updateFromMouse(mouse.x)
                onPositionChanged: mouse => {
                    if (pressed)
                        updateFromMouse(mouse.x);
                }
                onWheel: wheel => {
                    if (wheel.angleDelta.y !== 0) {
                        root.stepBy(wheel.angleDelta.y > 0 ? 1 : -1);
                        wheel.accepted = true;
                    }
                }
            }
        }

        // Fixed-width tabular monospace percentage readout
        Text {
            id: percentReadout
            visible: root.showPercentage
            opacity: (root.alwaysShowPercentage || sliderMouse.containsMouse || sliderMouse.pressed) ? 1.0 : 0.0
            Layout.preferredWidth: 34
            Layout.alignment: Qt.AlignVCenter
            horizontalAlignment: Text.AlignRight
            textFormat: Text.PlainText
            text: {
                if (root.percentageFromRawValue)
                    return Math.round(root.visualValue * 100) + "%";
                const span = root.to - root.from;
                if (span === 0)
                    return "0%";
                return Math.round(((root.visualValue - root.from) / span) * 100) + "%";
            }
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 11
            font.weight: Font.Medium
            color: (sliderMouse.containsMouse || sliderMouse.pressed) ? Config.textColor : Config.mutedColor

            Behavior on opacity {
                NumberAnimation {
                    duration: Config.animDurationShort
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: Config.animDurationShort
                }
            }
        }

        // Flat details button
        Rectangle {
            id: detailsBtn
            visible: root.hasDetails
            Layout.preferredWidth: 26
            Layout.preferredHeight: 26
            Layout.alignment: Qt.AlignVCenter
            radius: 4
            color: detailsMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"

            Behavior on color {
                ColorAnimation {
                    duration: Config.animDurationShort
                }
            }

            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: root.detailsIcon
                font.family: Config.font
                font.pixelSize: 14
                color: detailsMouse.containsMouse ? Config.textColor : Config.mutedColor

                scale: detailsMouse.pressed ? 0.88 : 1.0
                Behavior on scale {
                    NumberAnimation {
                        duration: Config.animDurationShort
                    }
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }
            }

            MouseArea {
                id: detailsMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openDetails()
            }
        }
    }
}
