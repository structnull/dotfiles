pragma ComponentBehavior: Bound
import QtQuick
import qs.config

Rectangle {
    id: root

    property bool active: false
    property string accessibleName: ""
    property Item contentItem: null
    readonly property bool hovered: mouseArea.containsMouse
    readonly property bool highlighted: active || hovered || activeFocus

    activeFocusOnTab: accessibleName !== ""
    Accessible.role: Accessible.Button
    Accessible.name: accessibleName
    Accessible.onPressAction: root.clicked()
    Keys.onReturnPressed: root.clicked()
    Keys.onEnterPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    signal clicked
    signal rightClicked

    implicitWidth: (contentItem?.implicitWidth ?? 0) + (Config.padding * 2)
    implicitHeight: Config.barHeight - 10
    radius: 8

    color: {
        if (!highlighted)
            return "transparent";
        return Qt.rgba(1, 1, 1, active ? 0.14 : 0.09);
    }
    border.width: 1
    border.color: activeFocus ? Config.accentColor : highlighted ? Qt.rgba(1, 1, 1, 0.26) : "transparent"
    scale: mouseArea.pressed ? 0.96 : 1.0

    Behavior on color {
        ColorAnimation {
            duration: Config.animMicro
        }
    }

    Behavior on border.color {
        ColorAnimation {
            duration: Config.animMicro
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: Config.animMicro
            easing.type: Easing.OutCubic
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.rightClicked();
            else
                root.clicked();
        }
    }
}
