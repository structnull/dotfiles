pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.config
import qs.services
import "../../components/"

BarButton {
    id: root
    accessibleName: TimeService.timerRunning
        ? "Calendar, timer " + TimeService.timerFormatted
        : "Calendar"

    readonly property string monoFont: "JetBrainsMono Nerd Font"

    property bool popupLoaded: false
    readonly property var popupWindow: calendarLoader.active ? calendarLoader.item : null

    function togglePopup() {
        if (popupWindow) {
            if (popupWindow.visible && !popupWindow.isClosing)
                popupWindow.closeWindow();
            else
                popupWindow.openWindow();
            return;
        }

        popupLoaded = true;
    }

    active: popupWindow?.visible ?? false
    contentItem: clockRow
    onClicked: togglePopup()

    Row {
        id: clockRow
        anchors.centerIn: parent
        spacing: 0

        Text {
            id: clockText
            textFormat: Text.PlainText
            text: TimeService.format("hh:mm AP")
            font.family: root.monoFont
            font.pixelSize: Config.fontSizeNormal
            font.weight: Font.Bold
            color: root.active ? Config.accentColor : Config.textColor

            Behavior on color {
                ColorAnimation { duration: Config.animDuration }
            }
        }

        Text {
            id: timerInlineText
            visible: TimeService.timerRunning
            textFormat: Text.PlainText
            text: " · " + TimeService.timerFormatted
            font.family: root.monoFont
            font.pixelSize: Config.fontSizeNormal
            font.weight: Font.DemiBold
            color: Config.accentColor
        }
    }

    LazyLoader {
        id: calendarLoader
        activeAsync: root.popupLoaded
        source: "./CalendarWindow.qml"

        onActiveChanged: {
            if (!active)
                return;
            item.anchorItem = root;
            item.visible = true;
        }
    }

    Connections {
        target: root.popupWindow

        function onVisibleChanged() {
            if (root.popupWindow && !root.popupWindow.visible)
                root.popupLoaded = false;
        }
    }
}
