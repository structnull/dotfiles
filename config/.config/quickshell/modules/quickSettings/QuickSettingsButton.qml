pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services
import "../../components/"

BarButton {
    id: root
    accessibleName: "Quick settings"

    readonly property var hostScreen: QsWindow.window?.screen ?? null
    readonly property var hostMonitor: hostScreen ? Hyprland.monitorFor(hostScreen) : null
    function syncOsdAnchor() {
        const focused = Hyprland.focusedMonitor;
        if (!hostScreen || (focused && focused !== hostMonitor))
            return;
        OsdService.offerAnchor(hostScreen, mapToGlobal(width / 2, height));
    }

    property bool popupLoaded: false
    property bool volumePopupLoaded: false
    property bool volumePopupVisible: false
    property real volumePopupX: 0
    property real volumePopupY: 0
    readonly property var popupWindow: quickSettingsLoader.active ? quickSettingsLoader.item : null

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

    function showVolumePopup() {
        const pos = outputIconCell.mapToGlobal(outputIconCell.width / 2, outputIconCell.height);
        volumePopupX = pos.x;
        volumePopupY = pos.y;
        volumePopupUnloadTimer.stop();
        volumePopupLoaded = true;
        volumePopupVisible = true;
        volumePopupTimer.restart();
    }

    function suppressVolumeOsdForWheel() {
        OsdService.suppress(root, true);
        volumeOsdSuppressTimer.restart();
    }

    function changeVolumeFromWheel(deltaY) {
        const direction = deltaY > 0 ? 1 : -1;
        const current = AudioService.volumeKnown ? AudioService.volume : 0;
        const next = Math.max(0, Math.min(1.5, current + (direction * 0.05)));
        suppressVolumeOsdForWheel();
        AudioService.setVolume(next);
        showVolumePopup();
    }

    active: popupWindow?.visible ?? false
    contentItem: iconsLayout
    onClicked: togglePopup()
    Component.onDestruction: OsdService.suppress(root, false)

    Connections {
        target: OsdService
        function onAnchorRequested() { root.syncOsdAnchor(); }
    }

    RowLayout {
        id: iconsLayout
        anchors.centerIn: parent
        spacing: Config.spacing + 1

        property color iconColor: root.active ? Config.accentColor : Config.textColor
        readonly property bool bluetoothOutput: AudioService.outputDeviceType === "bluetooth"
        readonly property bool headphoneOutput: AudioService.outputDeviceType === "headphones"
        readonly property bool speakerOutput: !bluetoothOutput && !headphoneOutput
        readonly property bool outputSilent: AudioService.outputSilent

        function outputIcon() {
            if (speakerOutput && outputSilent)
                return "󰖁";
            if (bluetoothOutput)
                return "";
            if (headphoneOutput)
                return "";
            return "󰕾";
        }

        function sourceIcon() {
            if (AudioService.sourceMuted)
                return "";
            return "";
        }

        Behavior on iconColor {
            ColorAnimation {
                duration: Config.animDuration
            }
        }

        RowLayout {
            spacing: 4
            Layout.alignment: Qt.AlignVCenter

            Text {
                textFormat: Text.PlainText
                id: outputIconCell
                text: iconsLayout.outputIcon()
                font.family: Config.font
                font.pixelSize: Config.fontSizeNormal + 1
                font.bold: true
                color: iconsLayout.outputSilent ? Config.mutedColor : iconsLayout.iconColor
                Layout.alignment: Qt.AlignVCenter
                z: 20

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDuration
                    }
                }

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.pixelDelta.y;
                        root.changeVolumeFromWheel(delta);
                        event.accepted = true;
                    }
                }
            }

            Text {
                textFormat: Text.PlainText
                text: "•"
                font.family: Config.font
                font.pixelSize: Config.fontSizeSmall
                color: Qt.alpha(Config.mutedColor, 0.7)
            }

            Text {
                textFormat: Text.PlainText
                text: iconsLayout.sourceIcon()
                font.family: Config.font
                font.pixelSize: Config.fontSizeNormal
                font.bold: true
                color: AudioService.sourceMuted ? Config.mutedColor : Qt.alpha(iconsLayout.iconColor, 0.9)

                Behavior on color {
                    ColorAnimation {
                        duration: Config.animDuration
                    }
                }
            }
        }

        Text {
            textFormat: Text.PlainText
            visible: CaffeineService.enabled
            text: ""
            font.family: Config.font
            font.pixelSize: Config.fontSizeNormal
            font.bold: true
            color: Qt.alpha(iconsLayout.iconColor, 0.92)
            Layout.alignment: Qt.AlignVCenter

            Behavior on color {
                ColorAnimation {
                    duration: Config.animDuration
                }
            }
        }

        Text {
            textFormat: Text.PlainText
            visible: GrayscaleService.enabled
            text: "󰹊"
            font.family: Config.font
            font.pixelSize: Config.fontSizeNormal
            font.bold: true
            color: Qt.alpha(iconsLayout.iconColor, 0.92)
            Layout.alignment: Qt.AlignVCenter

            Behavior on color {
                ColorAnimation {
                    duration: Config.animDuration
                }
            }
        }

        WifiIcon {
            color: iconsLayout.iconColor
        }
    }

    LazyLoader {
        id: quickSettingsLoader
        activeAsync: root.popupLoaded
        source: "./QuickSettingsWindow.qml"

        onActiveChanged: {
            if (!active) return;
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

    Timer {
        id: volumePopupTimer
        interval: 900
        repeat: false
        onTriggered: {
            root.volumePopupVisible = false;
            volumePopupUnloadTimer.restart();
        }
    }

    Timer {
        id: volumePopupUnloadTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (!root.volumePopupVisible)
                root.volumePopupLoaded = false;
        }
    }

    Timer {
        id: volumeOsdSuppressTimer
        interval: 180
        repeat: false
        onTriggered: OsdService.suppress(root, false)
    }

    LazyLoader {
        id: volumePopupLoader
        active: root.volumePopupLoaded

        PanelWindow {
            id: volumeHoverPopup
            readonly property real barVolumeValue: AudioService.volumeKnown ? AudioService.volume : 0
            readonly property int barVolumePercent: Math.round(Math.max(0, Math.min(1.5, barVolumeValue)) * 100)

            visible: root.volumePopupVisible || popupContent.popupProgress > 0.01
            implicitWidth: popupContent.width
            implicitHeight: popupContent.height
            color: "transparent"
            screen: root.hostScreen

            anchors {
                top: true
                left: true
            }

            margins.left: {
                const screenWidth = screen ? screen.width : 1920;
                const screenOffsetX = screen ? screen.x : 0;
                const localX = root.volumePopupX - screenOffsetX;
                return Math.max(8, Math.min(screenWidth - popupContent.width - 8, localX - (popupContent.width / 2)));
            }
            margins.top: {
                const screenOffsetY = screen ? screen.y : 0;
                return (root.volumePopupY - screenOffsetY) + 8;
            }

            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "qs_modules"

            BackgroundEffect.blurRegion: Region {
                x: 0
                y: 0
                width: popupContent.width
                height: popupContent.height
                radius: popupContent.radius
            }

            Rectangle {
                id: popupContent
                property real popupProgress: root.volumePopupVisible ? 1.0 : 0.0

                width: percentText.implicitWidth + 22
                height: 28
                radius: height / 2
                color: Config.backgroundTransparentColor
                border.width: 1
                border.color: Qt.alpha(Config.textColor, 0.15)
                opacity: popupProgress
                y: -4 + (4 * popupProgress)
                scale: 0.94 + (0.06 * popupProgress)
                transformOrigin: Item.Top

                Behavior on popupProgress {
                    NumberAnimation {
                        duration: root.volumePopupVisible ? 90 : 130
                        easing.type: root.volumePopupVisible ? Easing.OutCubic : Easing.InCubic
                    }
                }

                Text {
                    textFormat: Text.PlainText
                    id: percentText
                    anchors.centerIn: parent
                    text: "[" + volumeHoverPopup.barVolumePercent + "%]"
                    font.family: Config.font
                    font.pixelSize: 12
                    font.bold: true
                    color: AudioService.muted ? Config.mutedColor : Config.accentColor
                    opacity: popupContent.popupProgress
                }
            }
        }
    }
}
