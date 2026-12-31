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
    Component.onCompleted: BluetoothService.acquireView()
    Component.onDestruction: {
        BluetoothService.stopScan(root);
        BluetoothService.releaseView();
    }

    Layout.fillWidth: true
    implicitHeight: 350

    ColumnLayout {
        id: main
        anchors.fill: parent
        spacing: 12

        // Header
        PageHeader {
            icon: BluetoothService.systemIcon
            title: "Bluetooth"
            onBackClicked: root.backRequested()

            // Scan Button
            RefreshButton {
                visible: BluetoothService.isPowered
                loading: BluetoothService.isDiscovering
                onClicked: BluetoothService.toggleScan(root)
            }

            // Visibility Button
            ActionButton {
                visible: BluetoothService.isPowered
                icon: BluetoothService.isDiscoverable ? "󰈈" : "󰈉"
                baseColor: BluetoothService.isDiscoverable ? Config.accentColor : Config.surface1Color
                hoverColor: BluetoothService.isDiscoverable ? Config.accentColor : Config.surface2Color
                textColor: BluetoothService.isDiscoverable ? Config.textReverseColor : Config.textColor
                onClicked: BluetoothService.toggleDiscoverable()
            }

            // On/Off Switch
            QsSwitch {
                checked: BluetoothService.isPowered
                onToggled: {
                    if (!BluetoothService.isPowered)
                        BluetoothService.startScan(root);
                    else
                        BluetoothService.stopScan(root);
                    BluetoothService.togglePower();
                }
            }
        }

        // Separator
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.alpha(Config.textColor, 0.10)
        }

        // Device List
        ListView {
            id: deviceList
            clip: true
            spacing: 2

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 0

            model: ScriptModel { values: BluetoothService.isPowered ? BluetoothService.devicesList : [] }

            delegate: DeviceCard {
                required property var modelData

                title: modelData.name || modelData.deviceName || "Unknown"
                subtitle: modelData.address || ""
                icon: BluetoothService.getDeviceIcon(modelData)

                active: modelData.connected
                connecting: BluetoothService.getIsConnecting(modelData)

                statusText: {
                    if (modelData.pairing)
                        return "Pairing…";
                    if (connecting)
                        return "Connecting…";
                    if (active)
                        return "Connected";
                    if (modelData.paired)
                        return "Paired";
                    return "";
                }

                showMenu: modelData.paired || modelData.trusted || modelData.connected

                menuModel: {
                    var list = [];
                    if (modelData.connected) {
                        list.push({
                            text: "Disconnect",
                            action: "disconnect",
                            icon: "",
                            textColor: Config.warningColor,
                            iconColor: Config.warningColor
                        });
                    } else {
                        list.push({
                            text: "Connect",
                            action: "connect",
                            icon: "",
                            textColor: Config.successColor,
                            iconColor: Config.successColor
                        });
                    }
                    list.push({
                        text: "Forget",
                        action: "forget",
                        icon: "",
                        textColor: Config.errorColor,
                        iconColor: Config.errorColor
                    });
                    return list;
                }

                onMenuAction: actionId => {
                    if (actionId === "forget") {
                        BluetoothService.forgetDevice(modelData);
                    } else if (actionId === "disconnect") {
                        BluetoothService.toggleConnection(modelData);
                    } else if (actionId === "connect") {
                        BluetoothService.toggleConnection(modelData);
                    }
                }

                onClicked: BluetoothService.toggleConnection(modelData)
            }

            // Empty state
            Column {
                anchors.centerIn: parent
                spacing: 6
                visible: !BluetoothService.isPowered || (deviceList.count === 0)

                Spinner {
                    anchors.horizontalCenter: parent.horizontalCenter
                    running: BluetoothService.isPowered && BluetoothService.isDiscovering
                    size: 22
                    color: Config.textColor
                }

                Text {
                    textFormat: Text.PlainText
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !(BluetoothService.isPowered && BluetoothService.isDiscovering)
                    text: !BluetoothService.isPowered ? "󰂲" : "󰂳"
                    font.family: Config.font
                    font.pixelSize: 22
                    color: Config.mutedColor
                }

                Text {
                    textFormat: Text.PlainText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: {
                        if (!BluetoothService.isPowered)
                            return "BLUETOOTH OFF";
                        if (BluetoothService.isDiscovering)
                            return "SEARCHING...";
                        return "NO DEVICES FOUND";
                    }
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 1.2
                    color: Config.subtextColor
                }

                Text {
                    textFormat: Text.PlainText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: {
                        if (!BluetoothService.isPowered)
                            return "Turn on to connect";
                        if (BluetoothService.isDiscovering)
                            return "Looking for devices";
                        return "Make sure devices are discoverable";
                    }
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Config.mutedColor
                }
            }
        }
    }
}
