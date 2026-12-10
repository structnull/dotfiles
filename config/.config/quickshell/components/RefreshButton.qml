pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.config

Rectangle {
    id: root

    property bool loading: false
    property int size: 36

    signal clicked

    implicitWidth: size
    implicitHeight: size
    Layout.preferredWidth: size
    Layout.preferredHeight: size
    radius: 4
    border.width: 1
    border.color: Qt.alpha(Config.textColor, 0.14)

    color: mouseArea.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"

    Behavior on color {
        ColorAnimation { duration: Config.animDurationShort }
    }

    // Refresh Icon (visible when NOT loading)
    Text {
        textFormat: Text.PlainText
        anchors.centerIn: parent
        text: "󰑐"
        font.family: Config.font
        font.pixelSize: Config.fontSizeNormal
        color: Config.textColor
        visible: !root.loading
    }

    // Spinner (visible when loading)
    Spinner {
        anchors.centerIn: parent
        running: root.loading
        size: 16
        color: Config.textColor
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
