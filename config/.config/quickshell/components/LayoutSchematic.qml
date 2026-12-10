pragma ComponentBehavior: Bound

import QtQuick
import qs.config

Item {
    id: schematic

    property string layoutId: "dwindle"
    property color paneColor: Config.textColor
    property real secondaryOpacity: 0.45

    readonly property real gap: Math.max(1, Math.round(width * 0.08))
    readonly property real r: width >= 20 ? 1.5 : 1

    // DWINDLE: recursive BSP (left 50%, right-top 50%x50%, right-bottom split in two)
    Item {
        id: dwindleGroup
        anchors.fill: parent
        visible: schematic.layoutId === "dwindle"

        readonly property real halfW: (width - schematic.gap) / 2
        readonly property real halfH: (height - schematic.gap) / 2
        readonly property real quarterW: (halfW - schematic.gap) / 2

        Rectangle {
            x: 0
            y: 0
            width: dwindleGroup.halfW
            height: dwindleGroup.height
            radius: schematic.r
            color: schematic.paneColor
        }
        Rectangle {
            x: dwindleGroup.halfW + schematic.gap
            y: 0
            width: dwindleGroup.halfW
            height: dwindleGroup.halfH
            radius: schematic.r
            color: schematic.paneColor
            opacity: schematic.secondaryOpacity + 0.15
        }
        Rectangle {
            x: dwindleGroup.halfW + schematic.gap
            y: dwindleGroup.halfH + schematic.gap
            width: dwindleGroup.quarterW
            height: dwindleGroup.halfH
            radius: schematic.r
            color: schematic.paneColor
            opacity: schematic.secondaryOpacity
        }
        Rectangle {
            x: dwindleGroup.halfW + schematic.gap + dwindleGroup.quarterW + schematic.gap
            y: dwindleGroup.halfH + schematic.gap
            width: dwindleGroup.quarterW
            height: dwindleGroup.halfH
            radius: schematic.r
            color: schematic.paneColor
            opacity: schematic.secondaryOpacity * 0.75
        }
    }

    // MASTER: 58% master pane left + 2 equal stacked panes right
    Item {
        id: masterGroup
        anchors.fill: parent
        visible: schematic.layoutId === "master"

        readonly property real masterW: Math.round((width - schematic.gap) * 0.58)
        readonly property real stackW: width - masterW - schematic.gap
        readonly property real stackH: (height - schematic.gap) / 2

        Rectangle {
            x: 0
            y: 0
            width: masterGroup.masterW
            height: masterGroup.height
            radius: schematic.r
            color: schematic.paneColor
        }
        Rectangle {
            x: masterGroup.masterW + schematic.gap
            y: 0
            width: masterGroup.stackW
            height: masterGroup.stackH
            radius: schematic.r
            color: schematic.paneColor
            opacity: schematic.secondaryOpacity + 0.10
        }
        Rectangle {
            x: masterGroup.masterW + schematic.gap
            y: masterGroup.stackH + schematic.gap
            width: masterGroup.stackW
            height: masterGroup.stackH
            radius: schematic.r
            color: schematic.paneColor
            opacity: schematic.secondaryOpacity + 0.10
        }
    }

    // SCROLLING: horizontal tape strip (peeking side columns + active center column)
    Item {
        id: scrollingGroup
        anchors.fill: parent
        visible: schematic.layoutId === "scrolling"

        readonly property real sideW: Math.max(2, Math.round(width * 0.18))
        readonly property real centerW: width - (sideW * 2) - (schematic.gap * 2)

        Rectangle {
            x: 0
            y: 0
            width: scrollingGroup.sideW
            height: scrollingGroup.height
            radius: schematic.r
            color: schematic.paneColor
            opacity: schematic.secondaryOpacity
        }
        Rectangle {
            x: scrollingGroup.sideW + schematic.gap
            y: 0
            width: scrollingGroup.centerW
            height: scrollingGroup.height
            radius: schematic.r
            color: schematic.paneColor
        }
        Rectangle {
            x: scrollingGroup.sideW + schematic.gap + scrollingGroup.centerW + schematic.gap
            y: 0
            width: scrollingGroup.sideW
            height: scrollingGroup.height
            radius: schematic.r
            color: schematic.paneColor
            opacity: schematic.secondaryOpacity
        }
    }

    // MONOCLE: single full-frame focused window with subtle inner frame
    Item {
        id: monocleGroup
        anchors.fill: parent
        visible: schematic.layoutId === "monocle"

        Rectangle {
            anchors.fill: parent
            radius: schematic.r
            color: "transparent"
            border.width: 1
            border.color: schematic.paneColor
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: Math.max(0.5, schematic.r - 0.5)
            color: schematic.paneColor
            opacity: schematic.secondaryOpacity + 0.25
        }
    }
}
