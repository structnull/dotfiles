pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import qs.config

Switch {
    id: root

    implicitWidth: 44
    implicitHeight: 24

    indicator: Rectangle {
        implicitWidth: root.implicitWidth
        implicitHeight: root.implicitHeight
        radius: height / 2

        // Subtle tint fill when on for contrast
        color: root.checked ? Qt.alpha(Config.accentColor, 0.12) : "transparent"
        border.width: 1.5
        border.color: root.checked ? Config.accentColor : Qt.alpha(Config.textColor, 0.3)

        Behavior on color {
            ColorAnimation {
                duration: Config.animDuration
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Config.animDuration
            }
        }

        // Sliding dot (iOS-inspired tight spring curve + subtle press stretch)
        Rectangle {
            readonly property real baseWidth: 13
            readonly property real thumbWidth: root.down ? baseWidth + 3 : baseWidth
            x: root.checked ? (parent.width - width - 5) : 3.5
            anchors.verticalCenter: parent.verticalCenter
            width: thumbWidth
            height: 13
            radius: height / 2
            scale: root.checked ? 1.0 : (10 / 13)

            color: root.checked ? Config.accentColor : "transparent"
            border.width: root.checked ? 0 : 1.5
            border.color: Qt.alpha(Config.textColor, 0.25)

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

            Behavior on width {
                NumberAnimation {
                    duration: Config.animMicro
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on x {
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Config.appleCurve
                }
            }

            Behavior on scale {
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Config.appleCurve
                }
            }
        }
    }

    contentItem: Item {}
}
