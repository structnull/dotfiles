pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services
import "../../quickSettings/"
import "../../../components/"

Item {
    id: root

    signal closeWindow
    signal closeImmediate

    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property color hairline: Qt.alpha(Config.textColor, 0.10)
    readonly property color hairlineSubtle: Qt.alpha(Config.textColor, 0.08)
    readonly property color hairlineControl: Qt.alpha(Config.textColor, 0.12)

    Layout.fillWidth: true
    implicitHeight: main.implicitHeight

    ColumnLayout {
        id: main
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 10

        // ==================== MINIMAL HEADER ====================
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: "Control"
                font.family: Config.font
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: Config.textColor
            }

            HeaderActionButton {
                icon: "󰸉"
                accessibleLabel: "Switch wallpaper"
                onClicked: {
                    root.closeImmediate();
                    WallpaperService.show();
                }
            }

            HeaderActionButton {
                icon: "⏻"
                accessibleLabel: "Power menu"
                onClicked: {
                    root.closeImmediate();
                    PowerService.showOverlay();
                }
            }
        }

        Hairline {}

        // ==================== MEDIA DECK ====================
        MediaWidget {
            Layout.fillWidth: true
        }

        Hairline {
            visible: MprisService.hasPlayer
        }

        // ==================== CONNECTIVITY PATCHBAY ====================
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            PatchbayRow {
                icon: NetworkService.systemIcon
                label: "Wi-Fi"
                statusText: NetworkService.statusText
                checked: NetworkService.wifiEnabled
                onToggled: NetworkService.toggleWifi()
                onOpenDetails: pageStack.currentIndex = 1
            }

            Rectangle {
                visible: BluetoothService.adapter !== null
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.hairlineSubtle
            }

            PatchbayRow {
                visible: BluetoothService.adapter !== null
                icon: BluetoothService.systemIcon
                label: "Bluetooth"
                statusText: BluetoothService.statusText
                checked: BluetoothService.isPowered
                onToggled: BluetoothService.togglePower()
                onOpenDetails: pageStack.currentIndex = 3
            }
        }

        Hairline {}

        // ==================== INLINE DESKTOP MODES STRIP ====================
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 6

            ModeToggleSwitch {
                icon: ""
                label: "Caffeine"
                active: CaffeineService.enabled
                onToggled: CaffeineService.toggle()
            }

            ModeToggleSwitch {
                icon: NotificationService.dndEnabled ? "󰂛" : "󰂚"
                label: "DND"
                active: NotificationService.dndEnabled
                onToggled: NotificationService.toggleDnd()
            }

            ModeToggleSwitch {
                icon: "󰹊"
                label: "Grayscale"
                active: GrayscaleService.enabled
                onToggled: GrayscaleService.toggle()
            }
        }

        Hairline {}

        // ==================== INTEGRATED PRECISION FADERS ====================
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            QsSlider {
                Layout.topMargin: 14
                accessibleName: "Volume"
                icon: AudioService.systemIcon
                value: AudioService.volume
                alwaysShowPercentage: true
                hasDetails: true
                onMoved: val => AudioService.setVolume(val)
                onIconClicked: AudioService.toggleMute()
                onOpenDetails: {
                    AudioService.refreshDevices();
                    pageStack.currentIndex = 4;
                }
            }

            QsSlider {
                Layout.topMargin: 10
                visible: BrightnessService.available
                accessibleName: "Brightness"
                icon: BrightnessService.icon
                value: BrightnessService.brightness
                alwaysShowPercentage: true
                onMoved: val => BrightnessService.setBrightness(val)
                onIconClicked: BrightnessService.toggleBrightness()
            }
        }
    }

    component Hairline: Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: root.hairline
    }

    component HeaderActionButton: Rectangle {
        id: actionBtn

        property string icon: ""
        property string accessibleLabel: ""
        signal clicked

        Layout.preferredWidth: 28
        Layout.preferredHeight: 28
        Layout.alignment: Qt.AlignVCenter
        radius: 4
        color: actionMouse.pressed
            ? Qt.alpha(Config.textColor, 0.10)
            : (actionMouse.containsMouse ? Qt.alpha(Config.textColor, 0.06) : "transparent")
        border.width: 1
        border.color: actionMouse.containsMouse ? Qt.alpha(Config.textColor, 0.24) : root.hairlineControl

        scale: actionMouse.pressed ? 0.95 : 1.0

        Accessible.role: Accessible.Button
        Accessible.name: actionBtn.accessibleLabel

        Behavior on color {
            ColorAnimation {
                duration: Config.animDurationShort
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Config.animDurationShort
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 90
                easing.type: Easing.OutCubic
            }
        }

        Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: actionBtn.icon
            font.family: Config.font
            font.pixelSize: 14
            color: actionMouse.containsMouse ? Config.textColor : Config.subtextColor
            Accessible.ignored: true

            Behavior on color {
                ColorAnimation {
                    duration: Config.animDurationShort
                }
            }
        }

        MouseArea {
            id: actionMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: actionBtn.clicked()
        }
    }

    component PatchbayRow: Rectangle {
        id: row

        property string icon: ""
        property string label: ""
        property string statusText: ""
        property bool checked: false

        signal toggled
        signal openDetails

        Layout.fillWidth: true
        Layout.preferredHeight: 40
        radius: 4
        color: rowMouse.pressed
            ? Qt.alpha(Config.textColor, 0.08)
            : (rowMouse.containsMouse ? Qt.alpha(Config.textColor, 0.05) : "transparent")

        Accessible.role: Accessible.Button
        Accessible.name: row.label + (row.statusText !== "" ? ", " + row.statusText : "")

        Behavior on color {
            ColorAnimation {
                duration: Config.animDurationShort
            }
        }

        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.openDetails()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 8

            Text {
                Layout.preferredWidth: 18
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: row.icon
                font.family: Config.font
                font.pixelSize: 15
                color: row.checked ? Config.accentColor : Config.mutedColor
                Accessible.ignored: true

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }
            }

            Text {
                textFormat: Text.PlainText
                text: row.label
                font.family: Config.font
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Config.textColor
                Accessible.ignored: true
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: row.statusText
                font.family: root.monoFont
                font.pixelSize: 11
                color: Config.mutedColor
                elide: Text.ElideRight
                Accessible.ignored: true
            }

            QsSwitch {
                Layout.alignment: Qt.AlignVCenter
                checked: row.checked
                onToggled: row.toggled()
            }

            Text {
                textFormat: Text.PlainText
                text: "›"
                font.family: Config.font
                font.pixelSize: 16
                color: rowMouse.containsMouse ? Config.textColor : Config.mutedColor
                Accessible.ignored: true

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }
            }
        }
    }

    component ModeToggleSwitch: Rectangle {
        id: modeBtn

        property string icon: ""
        property string label: ""
        property bool active: false

        signal toggled

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 32
        radius: 4
        clip: true
        color: modeBtn.active
            ? Config.activeIndicatorBg
            : (modeMouse.pressed
                ? Qt.alpha(Config.textColor, 0.12)
                : (modeMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"))
        border.width: 1
        border.color: modeBtn.active
            ? Config.activeIndicatorBg
            : (modeMouse.containsMouse ? Qt.alpha(Config.textColor, 0.22) : root.hairlineControl)

        scale: modeMouse.pressed ? 0.97 : 1.0

        Accessible.role: Accessible.CheckBox
        Accessible.name: modeBtn.label
        Accessible.checked: modeBtn.active

        Behavior on color {
            ColorAnimation {
                duration: Config.animDurationShort
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Config.animDurationShort
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 90
                easing.type: Easing.OutCubic
            }
        }

        RowLayout {
            anchors.centerIn: parent
            spacing: 6

            Text {
                textFormat: Text.PlainText
                text: modeBtn.icon
                font.family: Config.font
                font.pixelSize: 12
                color: modeBtn.active
                    ? Config.activeIndicatorFg
                    : (modeMouse.containsMouse ? Config.textColor : Config.subtextColor)
                Accessible.ignored: true

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }
            }

            Text {
                textFormat: Text.PlainText
                text: modeBtn.label
                font.family: Config.font
                font.pixelSize: 11
                font.weight: modeBtn.active ? Font.DemiBold : Font.Medium
                color: modeBtn.active
                    ? Config.activeIndicatorFg
                    : (modeMouse.containsMouse ? Config.textColor : Config.subtextColor)
                Accessible.ignored: true

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }
            }
        }

        MouseArea {
            id: modeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: modeBtn.toggled()
        }
    }
}
