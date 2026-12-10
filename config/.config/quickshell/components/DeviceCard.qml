pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import QtQuick.Layouts
import QtQuick.Controls.Basic
import qs.config

Rectangle {
    id: root

    // --- Required Properties ---
    property string title: ""
    property string subtitle: ""
    property string icon: ""
    property string statusText: ""

    // --- States ---
    property bool active: false
    property bool connecting: false
    property bool secured: false

    // --- Menu ---
    property bool showMenu: false
    property var menuModel: []

    // --- Signals ---
    signal clicked
    signal menuAction(string actionId)

    // --- Layout ---
    width: ListView.view ? ListView.view.width : 300
    height: 46
    implicitHeight: 46
    radius: 4
    color: root.active
        ? Config.activeRowTint
        : (mouseArea.containsMouse ? Qt.alpha(Config.textColor, 0.06) : "transparent")

    Behavior on color {
        ColorAnimation {
            duration: Config.animDurationShort
        }
    }

    // Subtle bottom hairline
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Qt.alpha(Config.textColor, 0.08)
    }

    // Main click surface
    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 8
        spacing: 10

        // Bare icon or connecting spinner
        Item {
            Layout.preferredWidth: 22
            Layout.preferredHeight: 22
            Layout.alignment: Qt.AlignVCenter

            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                visible: !root.connecting
                text: root.icon
                font.family: Config.font
                font.pixelSize: 16
                color: root.active ? Config.textColor : Config.subtextColor
            }

            Spinner {
                anchors.centerIn: parent
                running: root.connecting
                color: Config.warningColor
                size: 16
            }
        }

        // Primary device title
        Text {
            textFormat: Text.PlainText
            text: root.title
            color: root.active ? Config.textColor : Config.subtextColor
            font.family: Config.font
            font.weight: root.active ? Font.DemiBold : Font.Medium
            font.pixelSize: 13
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
        }

        // Right-aligned tabular monospace metadata (subtitle / status)
        RowLayout {
            visible: root.subtitle !== "" || root.statusText !== ""
            Layout.alignment: Qt.AlignVCenter
            spacing: 6

            Text {
                textFormat: Text.PlainText
                visible: root.subtitle !== ""
                text: root.subtitle
                color: Config.mutedColor
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                horizontalAlignment: Text.AlignRight
            }

            Text {
                textFormat: Text.PlainText
                visible: root.subtitle !== "" && root.statusText !== ""
                text: "·"
                color: Config.mutedColor
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
            }

            Text {
                textFormat: Text.PlainText
                visible: root.statusText !== ""
                text: root.statusText
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                font.weight: root.active ? Font.DemiBold : Font.Medium
                horizontalAlignment: Text.AlignRight
                color: {
                    if (root.connecting)
                        return Config.warningColor;
                    if (root.active)
                        return Config.textColor;
                    return Config.mutedColor;
                }
            }
        }

        // Lock icon (secured Wi-Fi)
        Text {
            textFormat: Text.PlainText
            visible: root.secured && !root.active && !root.connecting
            text: ""
            font.family: Config.font
            color: Config.mutedColor
            font.pixelSize: 11
            Layout.alignment: Qt.AlignVCenter
        }

        // Overflow menu button
        Rectangle {
            id: menuButton
            visible: root.showMenu && !root.connecting
            Layout.preferredWidth: 26
            Layout.preferredHeight: 26
            Layout.alignment: Qt.AlignVCenter
            radius: 4
            color: menuMouse.containsMouse || (menuPopupLoader.item?.opened ?? false) ? Qt.alpha(Config.textColor, 0.08) : "transparent"

            Behavior on color {
                ColorAnimation {
                    duration: Config.animDurationShort
                }
            }

            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: ""
                font.family: Config.font
                color: menuMouse.containsMouse ? Config.textColor : Config.mutedColor
                font.pixelSize: 13
            }

            MouseArea {
                id: menuMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (menuPopupLoader.active && menuPopupLoader.item)
                        menuPopupLoader.item.open();
                    else
                        menuPopupLoader.active = true;
                }
            }

            // --- Menu popup (lazily instantiated on click) ---
            Loader {
                id: menuPopupLoader
                active: false

                onLoaded: {
                    if (item)
                        item.open();
                }

                sourceComponent: Popup {
                    id: menuPopup
                    parent: menuButton
                    x: -width + menuButton.width
                    y: menuButton.height + 4
                    width: 140
                    height: menuColumn.implicitHeight + 8

                    padding: 0
                    onClosed: Qt.callLater(() => {
                        if (!menuPopupLoader.item || !menuPopupLoader.item.opened)
                            menuPopupLoader.active = false;
                    })

                    background: Rectangle {
                        color: Config.surface0Color
                        border.color: Qt.alpha(Config.textColor, 0.14)
                        border.width: 1
                        radius: 4
                    }

                    ColumnLayout {
                        id: menuColumn
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 2

                        Repeater {
                            model: ScriptModel {
                                comparisonMode: ObjectComparison.Structure
                                values: root.menuModel
                            }
                            delegate: Rectangle {
                                id: menuItem

                                required property var modelData

                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: 3
                                color: itemMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Text {
                                        textFormat: Text.PlainText
                                        visible: menuItem.modelData.icon !== undefined
                                        text: menuItem.modelData.icon || ""
                                        font.family: Config.font
                                        font.pixelSize: 12
                                        color: menuItem.modelData.iconColor ?? Config.textColor
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        text: menuItem.modelData.text
                                        color: menuItem.modelData.textColor ?? Config.textColor
                                        font.family: Config.font
                                        font.pixelSize: Config.fontSizeSmall
                                        Layout.fillWidth: true
                                    }
                                }

                                MouseArea {
                                    id: itemMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        menuPopup.close();
                                        root.menuAction(menuItem.modelData.action);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
