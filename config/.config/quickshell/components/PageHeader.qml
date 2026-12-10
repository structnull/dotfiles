pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.config

RowLayout {
    id: root

    property string title: ""
    property string icon: ""
    property color iconColor: Config.accentColor

    signal backClicked

    Layout.fillWidth: true
    Layout.margins: 0
    Layout.topMargin: 2
    Layout.bottomMargin: 2
    spacing: 8

    BackButton {
        onClicked: root.backClicked()
    }

    Text {
        visible: root.icon !== ""
        textFormat: Text.PlainText
        text: root.icon
        font.family: Config.font
        font.pixelSize: 16
        color: root.iconColor
        Layout.alignment: Qt.AlignVCenter
    }

    Text {
        textFormat: Text.PlainText
        text: root.title
        color: Config.textColor
        font.family: Config.font
        font.weight: Font.DemiBold
        font.pixelSize: 15
        elide: Text.ElideRight
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
    }
}
