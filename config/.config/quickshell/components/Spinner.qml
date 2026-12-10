pragma ComponentBehavior: Bound
import QtQuick
import qs.config

Item {
    id: root

    property bool running: true
    property int size: Config.fontSizeIcon
    property color color: Config.textColor

    readonly property int spokeCount: 12

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size
    visible: running

    Item {
        id: spinnerRotor
        anchors.fill: parent

        RotationAnimator on rotation {
            from: 0
            to: 360
            duration: 900
            loops: Animation.Infinite
            running: root.running && root.visible
        }

        Repeater {
            model: root.spokeCount

            delegate: Item {
                id: spokeHost
                required property int index

                anchors.fill: parent
                rotation: index * (360 / root.spokeCount)

                readonly property real spokeOpacity: Math.max(0.14, 1.0 - ((root.spokeCount - 1 - index) / root.spokeCount) * 0.86)

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    width: Math.max(1.5, root.size * 0.095)
                    height: Math.max(3, root.size * 0.27)
                    radius: width / 2
                    color: root.color
                    opacity: spokeHost.spokeOpacity
                    antialiasing: true
                }
            }
        }
    }
}
