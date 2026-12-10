pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import QtQuick.Layouts
import qs.config
import qs.services
import "../../../components/"

Item {
    id: root

    signal backRequested

    Layout.fillWidth: true
    implicitHeight: 480

    ColumnLayout {
        id: main
        anchors.fill: parent
        spacing: 12

        PageHeader {
            icon: "󰕾"
            title: "Audio"
            onBackClicked: root.backRequested()

            RefreshButton {
                loading: AudioService.refreshingDevices
                onClicked: AudioService.refreshDevices()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.alpha(Config.textColor, 0.10)
        }

        Flickable {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: contentColumn.implicitHeight + 16

            Column {
                id: contentColumn
                x: 0
                y: 4
                width: scroll.width
                spacing: 14

                Column {
                    width: parent.width
                    spacing: 6

                    RowLayout {
                        width: parent.width
                        spacing: 8

                        Text {
                            textFormat: Text.PlainText
                            text: "OUTPUT"
                            color: Config.mutedColor
                            font.family: "JetBrainsMono Nerd Font"
                            font.bold: true
                            font.pixelSize: 11
                            font.letterSpacing: 1.4
                        }

                        Text {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            text: AudioService.outputStatusText
                            color: Config.subtextColor
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        visible: AudioService.outputDevices.length === 0
                        width: parent.width
                        height: 44
                        radius: 4
                        color: "transparent"

                        Text {
                            textFormat: Text.PlainText
                            anchors.centerIn: parent
                            text: "No output devices found"
                            color: Config.mutedColor
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: Qt.alpha(Config.textColor, 0.08)
                        }
                    }

                    Column {
                        id: outputColumn
                        width: parent.width
                        spacing: 2

                        Repeater {
                            model: ScriptModel { comparisonMode: ObjectComparison.Structure; values: AudioService.outputDevices }

                            Rectangle {
                                id: outputRow
                                required property var modelData
                                readonly property bool active: Boolean(modelData.isDefault)
                                readonly property bool switching: AudioService.switchingOutputName === modelData.nodeName
                                readonly property string statusText: switching ? "SWITCHING..." : (active ? "ACTIVE" : "")

                                width: outputColumn.width
                                height: 44
                                radius: 4
                                color: outputRow.active
                                    ? Config.activeRowTint
                                    : (outputMouse.containsMouse ? Qt.alpha(Config.textColor, 0.06) : "transparent")

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Config.animDurationShort
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Item {
                                        Layout.preferredWidth: 22
                                        Layout.preferredHeight: 22

                                        Text {
                                            textFormat: Text.PlainText
                                            anchors.centerIn: parent
                                            visible: !outputRow.switching
                                            text: outputRow.modelData.icon || ""
                                            font.family: Config.font
                                            font.pixelSize: Config.fontSizeIconSmall
                                            color: outputRow.active ? Config.textColor : Config.subtextColor
                                        }

                                        Spinner {
                                            anchors.centerIn: parent
                                            running: outputRow.switching
                                            color: Config.warningColor
                                            size: 14
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            textFormat: Text.PlainText
                                            Layout.fillWidth: true
                                            text: outputRow.modelData.name || ""
                                            color: outputRow.active ? Config.textColor : Config.subtextColor
                                            font.family: Config.font
                                            font.weight: outputRow.active ? Font.DemiBold : Font.Normal
                                            font.pixelSize: Config.fontSizeSmall + 1
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            textFormat: Text.PlainText
                                            Layout.fillWidth: true
                                            visible: Boolean(outputRow.modelData.subtitle)
                                            text: outputRow.modelData.subtitle || ""
                                            color: Config.mutedColor
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        visible: outputRow.statusText !== ""
                                        text: outputRow.statusText
                                        color: outputRow.switching ? Config.warningColor : Config.textColor
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.weight: Font.DemiBold
                                        font.pixelSize: 11
                                        font.letterSpacing: 0.8
                                    }
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 1
                                    color: Qt.alpha(Config.textColor, 0.08)
                                }

                                MouseArea {
                                    id: outputMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: AudioService.setDefaultOutput(outputRow.modelData.nodeName)
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Qt.alpha(Config.textColor, 0.10)
                }

                Column {
                    width: parent.width
                    spacing: 6

                    RowLayout {
                        width: parent.width
                        spacing: 8

                        Text {
                            textFormat: Text.PlainText
                            text: "INPUT"
                            color: Config.mutedColor
                            font.family: "JetBrainsMono Nerd Font"
                            font.bold: true
                            font.pixelSize: 11
                            font.letterSpacing: 1.4
                        }

                        Text {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignRight
                            text: AudioService.inputStatusText
                            color: Config.subtextColor
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    Item {
                        id: micSlider
                        visible: AudioService.sourceReady
                        width: parent.width
                        height: 28

                        readonly property real from: 0
                        readonly property real to: 1.5
                        readonly property real sourceValue: Math.max(from, Math.min(to, AudioService.sourceVolume))
                        property real visualValue: sourceValue

                        onSourceValueChanged: {
                            if (!micMouse.pressed)
                                visualValue = sourceValue;
                        }

                        Behavior on visualValue {
                            NumberAnimation {
                                duration: Config.animDurationShort
                                easing.type: Easing.OutQuad
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            spacing: 8

                            Text {
                                textFormat: Text.PlainText
                                text: AudioService.sourceMuted ? "" : ""
                                color: AudioService.sourceMuted ? Config.mutedColor : Config.subtextColor
                                font.family: Config.font
                                font.pixelSize: Config.fontSizeSmall + 1
                                font.bold: true
                                Layout.alignment: Qt.AlignVCenter
                            }

                            Item {
                                id: micTrackArea
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                readonly property real valuePercent: Math.max(0, Math.min(1, (micSlider.visualValue - micSlider.from) / (micSlider.to - micSlider.from)))

                                Rectangle {
                                    id: micTrack
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: 4
                                    radius: 2
                                    color: Qt.alpha(Config.textColor, 0.12)
                                }

                                Rectangle {
                                    anchors.left: micTrack.left
                                    anchors.verticalCenter: micTrack.verticalCenter
                                    height: micTrack.height
                                    radius: micTrack.radius
                                    width: micTrack.width * micTrackArea.valuePercent
                                    color: AudioService.sourceMuted ? Config.mutedColor : Config.accentColor

                                    Behavior on width {
                                        NumberAnimation {
                                            duration: Config.animDurationShort
                                            easing.type: Easing.OutQuad
                                        }
                                    }
                                }

                                Rectangle {
                                    width: 10
                                    height: 10
                                    radius: 5
                                    y: micTrack.y + (micTrack.height - height) / 2
                                    x: Math.max(0, Math.min(micTrack.width - width, (micTrack.width * micTrackArea.valuePercent) - (width / 2)))
                                    color: AudioService.sourceMuted ? Config.mutedColor : Config.textColor
                                    border.width: 1
                                    border.color: Qt.alpha(Config.backgroundColor, 0.35)

                                    Behavior on x {
                                        NumberAnimation {
                                            duration: Config.animDurationShort
                                            easing.type: Easing.OutQuad
                                        }
                                    }
                                }

                                MouseArea {
                                    id: micMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    preventStealing: true
                                    cursorShape: Qt.PointingHandCursor

                                    function setFromMouse(mouseX) {
                                        const percent = Math.max(0, Math.min(1, mouseX / width));
                                        const next = micSlider.from + (micSlider.to - micSlider.from) * percent;
                                        micSlider.visualValue = next;
                                        AudioService.setSourceVolume(next);
                                    }

                                    onPressed: mouse => setFromMouse(mouse.x)
                                    onPositionChanged: mouse => {
                                        if (pressed)
                                            setFromMouse(mouse.x);
                                    }

                                    onWheel: wheel => {
                                        const step = (micSlider.to - micSlider.from) * 0.04;
                                        let next = micSlider.visualValue;
                                        if (wheel.angleDelta.y > 0)
                                            next = Math.min(micSlider.to, micSlider.visualValue + step);
                                        else
                                            next = Math.max(micSlider.from, micSlider.visualValue - step);

                                        micSlider.visualValue = next;
                                        AudioService.setSourceVolume(next);
                                    }
                                }
                            }

                            Text {
                                textFormat: Text.PlainText
                                Layout.preferredWidth: 42
                                horizontalAlignment: Text.AlignRight
                                text: AudioService.sourcePercentage + "%"
                                color: Config.subtextColor
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }
                    }

                    Rectangle {
                        visible: AudioService.inputDevices.length === 0
                        width: parent.width
                        height: 44
                        radius: 4
                        color: "transparent"

                        Text {
                            textFormat: Text.PlainText
                            anchors.centerIn: parent
                            text: "No input devices found"
                            color: Config.mutedColor
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 1
                            color: Qt.alpha(Config.textColor, 0.08)
                        }
                    }

                    Column {
                        id: inputColumn
                        width: parent.width
                        spacing: 2

                        Repeater {
                            model: ScriptModel { comparisonMode: ObjectComparison.Structure; values: AudioService.inputDevices }

                            Rectangle {
                                id: inputRow
                                required property var modelData
                                readonly property bool active: Boolean(modelData.isDefault)
                                readonly property bool switching: AudioService.switchingInputName === modelData.nodeName
                                readonly property string statusText: switching ? "SWITCHING..." : (active ? "ACTIVE" : "")

                                width: inputColumn.width
                                height: 44
                                radius: 4
                                color: inputRow.active
                                    ? Config.activeRowTint
                                    : (inputMouse.containsMouse ? Qt.alpha(Config.textColor, 0.06) : "transparent")

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Config.animDurationShort
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Item {
                                        Layout.preferredWidth: 22
                                        Layout.preferredHeight: 22

                                        Text {
                                            textFormat: Text.PlainText
                                            anchors.centerIn: parent
                                            visible: !inputRow.switching
                                            text: inputRow.modelData.icon || ""
                                            font.family: Config.font
                                            font.pixelSize: Config.fontSizeIconSmall
                                            color: inputRow.active ? Config.textColor : Config.subtextColor
                                        }

                                        Spinner {
                                            anchors.centerIn: parent
                                            running: inputRow.switching
                                            color: Config.warningColor
                                            size: 14
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            textFormat: Text.PlainText
                                            Layout.fillWidth: true
                                            text: inputRow.modelData.name || ""
                                            color: inputRow.active ? Config.textColor : Config.subtextColor
                                            font.family: Config.font
                                            font.weight: inputRow.active ? Font.DemiBold : Font.Normal
                                            font.pixelSize: Config.fontSizeSmall + 1
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            textFormat: Text.PlainText
                                            Layout.fillWidth: true
                                            visible: Boolean(inputRow.modelData.subtitle)
                                            text: inputRow.modelData.subtitle || ""
                                            color: Config.mutedColor
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        visible: inputRow.statusText !== ""
                                        text: inputRow.statusText
                                        color: inputRow.switching ? Config.warningColor : Config.textColor
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.weight: Font.DemiBold
                                        font.pixelSize: 11
                                        font.letterSpacing: 0.8
                                    }
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 1
                                    color: Qt.alpha(Config.textColor, 0.08)
                                }

                                MouseArea {
                                    id: inputMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: AudioService.setDefaultInput(inputRow.modelData.nodeName)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
