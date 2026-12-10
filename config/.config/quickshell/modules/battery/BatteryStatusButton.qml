pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import QtQuick.Layouts
import qs.config
import qs.services
import "../../components/"

BarButton {
    id: root

    property bool popupLoaded: false
    readonly property var popupWindow: detailsLoader.active ? detailsLoader.item : null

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
    visible: BatteryService.hasBattery || BatteryService.isPlugged
    contentItem: content
    onClicked: togglePopup()
    onRightClicked: BatteryService.cyclePowerProfile()
    accessibleName: "Battery, " + (BatteryService.hasBattery ? BatteryService.percentage + " percent, " : "")
        + BatteryService.statusText + ". Right click to cycle power profile."

    RowLayout {
        id: content
        anchors.centerIn: parent
        spacing: 5

        Text {
            textFormat: Text.PlainText
            text: BatteryService.getBatteryIcon()
            font.family: Config.font
            font.pixelSize: Config.fontSizeNormal + 1
            font.bold: true
            color: {
                if (BatteryService.isLow)
                    return Config.errorColor;
                if (BatteryService.isCharging || BatteryService.isFull || BatteryService.isChargeLimited)
                    return Config.successColor;
                if (BatteryService.percentage <= 30)
                    return Config.warningColor;
                if (BatteryService.isPlugged)
                    return Config.accentColor;
                return Config.textColor;
            }

            Behavior on color {
                ColorAnimation { duration: Config.animDuration }
            }
        }

        Text {
            textFormat: Text.PlainText
            visible: BatteryService.hasBattery
            text: BatteryService.percentage + "%"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: Config.fontSizeSmall - 1
            font.bold: true
            color: Config.textColor
        }
    }

    LazyLoader {
        id: detailsLoader
        activeAsync: root.popupLoaded
        source: "./BatteryStatusWindow.qml"

        onActiveChanged: {
            const popup = item as BatteryStatusWindow;
            if (!active || !popup) return;
            popup.anchorItem = root;
            popup.visible = true;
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
