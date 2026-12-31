pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.config
import "../../components/"

Scope {
    id: root

    property bool osdLoaded: false

    readonly property var icons: ({
            "volume_off": "󰖁",
            "volume_low": "󰕿",
            "volume_medium": "󰖀",
            "volume_high": "󰕾",
            "mute": "󰝟",
            "brightness_low": "󰃞",
            "brightness_medium": "󰃟",
            "brightness_high": "󰃠"
        })

    function updateValue(newValue) {
        if (OsdService.type === "brightness") {
            const brightnessValue = Math.max(0.05, Math.min(1.0, newValue));
            BrightnessService.setBrightness(brightnessValue);
            OsdService.showBrightness(brightnessValue);
            return;
        }

        const volumeValue = Math.max(0, Math.min(1.5, newValue));
        AudioService.setVolume(volumeValue);
        OsdService.showVolume(volumeValue, false);
    }

    function toggleCurrentType() {
        if (OsdService.type === "brightness") {
            BrightnessService.toggleBrightness();
            OsdService.showBrightness(Math.max(0.05, Math.min(1.0, BrightnessService.brightness)));
            return;
        }

        const nextMuted = !AudioService.muted;
        AudioService.toggleMute();
        OsdService.showVolume(Math.max(0, Math.min(1.5, AudioService.volume)), nextMuted);
    }

    Connections {
        target: OsdService

        function onVisibleChanged() {
            if (OsdService.visible) {
                unloadTimer.stop();
                root.osdLoaded = true;
            } else {
                unloadTimer.restart();
            }
        }
    }

    Timer {
        id: unloadTimer
        interval: Config.waterdropCloseDuration + 80
        repeat: false
        onTriggered: {
            if (!OsdService.visible)
                root.osdLoaded = false;
        }
    }

    LazyLoader {
        active: root.osdLoaded

        PanelWindow {
            id: osdWindow

            readonly property real normalizedValue: Math.max(0, Math.min(1, OsdService.value))

            readonly property real sliderValue: {
                if (OsdService.type === "brightness")
                    return Math.max(0.05, Math.min(1.0, BrightnessService.brightness));
                if (AudioService.muted)
                    return 0;
                return Math.max(0, Math.min(1.5, AudioService.volume));
            }

            readonly property real sliderTo: OsdService.type === "brightness" ? 1.0 : 1.5

            function getIcon() {
                if (OsdService.muted)
                    return root.icons.mute;

                if (OsdService.type === "brightness") {
                    if (normalizedValue < 0.3)
                        return root.icons.brightness_low;
                    if (normalizedValue < 0.6)
                        return root.icons.brightness_medium;
                    return root.icons.brightness_high;
                }

                if (normalizedValue < 0.01)
                    return root.icons.volume_off;
                if (normalizedValue < 0.33)
                    return root.icons.volume_low;
                if (normalizedValue < 0.66)
                    return root.icons.volume_medium;
                return root.icons.volume_high;
            }

            readonly property real cardTargetW: 360
            readonly property real cardTargetH: 62
            readonly property int surfacePadX: 6
            readonly property int surfacePadY: 14

            WaterdropMotion {
                id: osdMotion
                targetWidth: osdWindow.cardTargetW
                targetHeight: osdWindow.cardTargetH
                targetRadius: Config.radiusLarge
                seedWidth: 72
                seedHeight: 20
                startY: -10
                endY: 0

                onGeometryTick: {
                    if (osdMotion.settled && typeof osdInputRegion.changed === "function")
                        osdInputRegion.changed();
                    if (typeof osdBlurRegion.changed === "function")
                        osdBlurRegion.changed();
                }
                onSettledChanged: {
                    if (settled && typeof osdInputRegion.changed === "function")
                        osdInputRegion.changed();
                }
            }

            function _syncOsdAnim() {
                if (OsdService.visible)
                    osdMotion.open();
                else
                    osdMotion.close(false);
            }

            Connections {
                target: OsdService
                function onVisibleChanged() { osdWindow._syncOsdAnim(); }
            }

            Component.onCompleted: {
                if (OsdService.visible)
                    osdMotion.open();
            }

            visible: OsdService.visible || osdMotion.active
            screen: OsdService.anchorScreen ?? Quickshell.screens[0] ?? null

            anchors {
                top: true
                left: true
            }

            margins.left: {
                const screenWidth = screen ? screen.width : 1920;
                const screenOffsetX = screen ? screen.x : 0;
                const localAnchorX = OsdService.anchor.x - screenOffsetX;
                const targetX = OsdService.anchorScreen !== null
                    ? localAnchorX - (implicitWidth / 2)
                    : (screenWidth - cardTargetW - surfacePadX - 16);
                return Math.max(0, Math.min(screenWidth - implicitWidth, targetX));
            }
            margins.top: {
                const screenHeight = screen ? screen.height : 1080;
                const screenOffsetY = screen ? screen.y : 0;
                const localAnchorY = OsdService.anchor.y - screenOffsetY;
                const targetY = OsdService.anchorScreen !== null ? (localAnchorY + 8) : (Config.barHeight + 10);
                return Math.max(Config.barHeight + 4, Math.min(screenHeight - implicitHeight - 10, targetY));
            }

            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "qs_modules"

            mask: OsdService.visible ? osdInputRegion : osdEmptyRegion
            Region { id: osdEmptyRegion }
            Region {
                id: osdInputRegion
                item: content
            }

            BackgroundEffect.blurRegion: osdMotion.blurVisible ? osdBlurRegion : null
            Region {
                id: osdBlurRegion
                x: Math.max(0, Math.round(content.x))
                y: Math.max(0, Math.round(content.y))
                width: Math.max(1, Math.round(content.width))
                height: Math.max(1, Math.round(content.height))
                radius: Math.round(content.radius)
            }

            implicitWidth: cardTargetW + (surfacePadX * 2)
            implicitHeight: cardTargetH + surfacePadY
            color: "transparent"

            Rectangle {
                id: content
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, osdMotion.width)
                height: osdMotion.height
                y: osdMotion.y
                radius: osdMotion.radius
                color: Config.backgroundTransparentColor
                border.width: 1
                border.color: Qt.alpha(Config.textColor, 0.20)
                opacity: osdMotion.opacity
                clip: true

                RowLayout {
                    width: osdWindow.cardTargetW - 28
                    height: osdWindow.cardTargetH - 20
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 10 + osdMotion.contentOffsetY
                    spacing: 10
                    opacity: osdMotion.contentOpacity
                    scale: osdMotion.contentScale
                    transformOrigin: Item.Center

                    QsSlider {
                        id: osdSlider
                        accessibleName: OsdService.type === "brightness" ? "Brightness" : "Volume"
                        Layout.fillWidth: true
                        value: osdWindow.sliderValue
                        from: 0
                        to: osdWindow.sliderTo
                        icon: osdWindow.getIcon()
                        showPercentage: false
                        percentageFromRawValue: OsdService.type === "volume"
                        fillColor: (OsdService.type === "volume" && OsdService.muted)
                            ? Qt.alpha(Config.textColor, 0.28)
                            : Config.accentColor
                        onMoved: newValue => root.updateValue(newValue)
                        onIconClicked: root.toggleCurrentType()
                    }

                    // Tabular monospace bracketed readout
                    Text {
                        textFormat: Text.PlainText
                        Layout.preferredWidth: 58
                        Layout.alignment: Qt.AlignVCenter
                        horizontalAlignment: Text.AlignRight
                        text: {
                            if (OsdService.type === "volume" && OsdService.muted)
                                return "[MUTE]";
                            const pct = OsdService.type === "volume"
                                ? Math.round(osdSlider.visualValue * 100)
                                : Math.round((osdSlider.visualValue / osdWindow.sliderTo) * 100);
                            return "[" + pct + "%]";
                        }
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: (OsdService.type === "volume" && OsdService.muted)
                            ? Config.mutedColor
                            : Config.textColor

                        Behavior on color {
                            ColorAnimation { duration: Config.animDurationShort }
                        }
                    }
                }
            }
        }
    }
}
