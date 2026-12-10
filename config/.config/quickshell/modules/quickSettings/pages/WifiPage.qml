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
    signal connectRequested(var network)

    Layout.fillWidth: true
    implicitHeight: 350

    ColumnLayout {
        id: main
        anchors.fill: parent
        spacing: 12

        // Header
        PageHeader {
            icon: NetworkService.systemIcon
            title: "Wi-Fi"
            onBackClicked: root.backRequested()

            Spinner {
                running: NetworkService.wifiEnabled && NetworkService.scanning
                size: 16
                color: Config.textColor
            }

            // On/Off Switch
            QsSwitch {
                checked: NetworkService.wifiEnabled
                onToggled: NetworkService.toggleWifi()
            }
        }

        // Separator
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.alpha(Config.textColor, 0.10)
        }

        Text {
            Layout.fillWidth: true
            visible: text !== ""
            text: NetworkService.connectionError
            textFormat: Text.PlainText
            color: Config.errorColor
            font.family: Config.font
            font.pixelSize: Config.fontSizeSmall
            wrapMode: Text.Wrap
        }

        // Network List
        ListView {
            id: wifiList
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 0
            clip: true
            spacing: 2

            model: ScriptModel { comparisonMode: ObjectComparison.Structure; values: NetworkService.wifiEnabled ? NetworkService.accessPoints : [] }

            delegate: DeviceCard {
                required property var modelData

                property bool isConnectingThis: NetworkService.pendingNetwork === modelData.network && !NetworkService.awaitingPassword

                title: modelData.ssid || "Hidden Network"
                subtitle: Math.round(modelData.signal * 100) + "%"
                icon: NetworkService.getWifiIcon(modelData.signal)

                active: modelData.active
                connecting: isConnectingThis
                secured: modelData.secure && !active && !connecting

                statusText: {
                    if (connecting)
                        return "Connecting...";
                    if (active)
                        return "Connected";
                    if (modelData.saved)
                        return "Saved";
                    if (modelData.secure)
                        return "Secured";
                    return "Open";
                }

                showMenu: !connecting

                menuModel: {
                    var list = [];
                    if (active) {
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
                    if (active || modelData.saved) {
                        list.push({
                            text: "Forget",
                            action: "forget",
                            icon: "",
                            textColor: Config.errorColor,
                            iconColor: Config.errorColor
                        });
                    }
                    return list;
                }

                onMenuAction: actionId => {
                    if (actionId === "disconnect") {
                        NetworkService.disconnect();
                    } else if (actionId === "connect") {
                        wifiToggleConnect();
                    } else if (actionId === "forget") {
                        modelData.network?.forget();
                    }
                }

                onClicked: wifiToggleConnect()

                function wifiToggleConnect() {
                    if (active) {
                        NetworkService.disconnect();
                        return;
                    }
                    root.connectRequested(modelData.network);
                }
            }

            // Empty state
            Column {
                anchors.centerIn: parent
                spacing: 6
                visible: !NetworkService.wifiEnabled || (wifiList.count === 0)

                Spinner {
                    anchors.horizontalCenter: parent.horizontalCenter
                    running: NetworkService.wifiEnabled && NetworkService.scanning
                    size: 22
                    color: Config.textColor
                }

                Text {
                    textFormat: Text.PlainText
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !(NetworkService.wifiEnabled && NetworkService.scanning)
                    text: !NetworkService.wifiEnabled ? "󰤮" : "󰤫"
                    font.family: Config.font
                    font.pixelSize: 22
                    color: Config.mutedColor
                }

                Text {
                    textFormat: Text.PlainText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: {
                        if (!NetworkService.wifiEnabled)
                            return "WI-FI OFF";
                        if (NetworkService.scanning)
                            return "SCANNING...";
                        return "NO NETWORKS FOUND";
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
                        if (!NetworkService.wifiEnabled)
                            return "Turn on to see networks";
                        if (NetworkService.scanning)
                            return "Looking for networks";
                        return "Try scanning again";
                    }
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Config.mutedColor
                }
            }
        }
    }
}
