pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services
import "../../components/"
import "../quickSettings/"
import "../notifications/"
import "../systemMonitor/"
import "../calendar/"
import "../battery/"

Scope {
    id: root

    readonly property int gapIn: 4
    readonly property int gapOut: 10
    readonly property int floatPadX: 8
    readonly property int floatPadY: 2

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: panelWindow
            required property var modelData

            IdleInhibitor {
                window: panelWindow
                enabled: CaffeineService.enabled && panelWindow.screen === Quickshell.screens[0]
            }

            property bool enableAutoHide: StateService.get("bar.autoHide", false)

            // NameSpace
            WlrLayershell.namespace: "qs_modules"

            BackgroundEffect.blurRegion: Region {
                item: barContent
                radius: barContent.radius
            }

            // --- BAR CONFIGURATION ---
            implicitHeight: StateService.get("bar.height", 30) + (root.floatPadY * 2)
            color: "transparent"
            screen: modelData

            // Overlay ensures it stays above games/fullscreen
            // WlrLayershell.layer: WlrLayer.Overlay

            // Set the exclusion mode
            exclusionMode: enableAutoHide ? ExclusionMode.Ignore : ExclusionMode.Normal

            // Ensure reserved area size when in Normal mode
            exclusiveZone: enableAutoHide ? 0 : height

            anchors {
                top: true
                left: true
                right: true
            }

            // --- AUTOHIDE LOGIC ---
            // If mouse is hovering, margin is 0 (show everything).
            // Otherwise, margin is -29 (hide, leaving 1px at the top to catch the mouse).
            margins.top: {
                if (!enableAutoHide || mouseSensor.hovered || ShelfService.isDropActive)
                    return 0;

                return (-1 * (height - 1));
            }

            // Smooth window movement animation
            Behavior on margins.top {
                NumberAnimation {
                    duration: Config.animDuration
                    easing.type: Easing.OutExpo
                }
            }

            // --- MOUSE SENSOR ---
            // Covers the entire window. Since the window never "disappears" (only moves off-screen),
            // the remaining 1px still detects the mouse.
            HoverHandler {
                id: mouseSensor
            }

            Rectangle {
                id: barContent
                anchors {
                    fill: parent
                    leftMargin: root.floatPadX
                    rightMargin: root.floatPadX
                    topMargin: root.floatPadY
                    bottomMargin: root.floatPadY
                }
                color: Config.backgroundTransparentColor
                radius: 8
                border.width: 1
                border.color: Qt.alpha(Config.textColor, 0.15)

                // --- LEFT ---
                RowLayout {
                    id: leftRow
                    anchors.left: parent.left
                    anchors.leftMargin: root.gapOut
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.gapIn

                    Workspaces {
                        id: workspaceIndicator
                        Layout.alignment: Qt.AlignVCenter
                    }
                    Item {
                        Layout.preferredWidth: 6 + Math.round(layoutIndicator.revealProgress * (layoutIndicator.implicitWidth + 6))
                        Layout.alignment: Qt.AlignVCenter
                    }
                    ActiveWindow {
                        maxWidth: Math.max(0, Math.min(400, centerRow.x - leftRow.x - workspaceIndicator.implicitWidth - 6
                            - Math.round(layoutIndicator.revealProgress * (layoutIndicator.implicitWidth + 6))
                            - leftRow.spacing * 2 - root.gapOut - 12))
                        Layout.alignment: Qt.AlignVCenter
                    }
                }

                LayoutIndicator {
                    id: layoutIndicator
                    x: leftRow.x + workspaceIndicator.implicitWidth + 8
                    anchors.verticalCenter: parent.verticalCenter
                    slideFromLeft: true
                    externalHover: workspaceRightHover.hovered
                    z: 2
                }

                // Tight hover trigger strictly to the right of Workspaces (0px overlap on Workspaces)
                Item {
                    id: workspaceRightHoverZone
                    x: leftRow.x + workspaceIndicator.implicitWidth
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 24
                    z: 1

                    HoverHandler {
                        id: workspaceRightHover
                    }
                }

                // --- CENTER ---
                RowLayout {
                    id: centerRow
                    anchors.centerIn: parent
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.gapIn

                    CalendarButton {
                        Layout.alignment: Qt.AlignVCenter
                    }
                }

                // --- RIGHT ---
                RowLayout {
                    anchors.right: parent.right
                    anchors.rightMargin: root.gapOut
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: root.gapIn

                    TrayWidget {
                        Layout.alignment: Qt.AlignVCenter
                    }
                    SystemMonitorButton {
                        Layout.alignment: Qt.AlignVCenter
                    }
                    QuickSettingsButton {
                        Layout.alignment: Qt.AlignVCenter
                    }
                    BatteryStatusButton {
                        Layout.alignment: Qt.AlignVCenter
                    }
                    NotificationButton {
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
            }

            // Full top-edge external file drag sensor (includes y=0 screen edge):
            // auto-reveals File Shelf without blocking normal bar clicks or hovers.
            DropArea {
                anchors.fill: parent
                z: 20

                function acceptsDrag(drag): bool {
                    if (ShelfService.draggingOut)
                        return false;
                    if (drag.hasUrls || drag.hasText)
                        return true;
                    const fmts = drag.formats || [];
                    for (let i = 0; i < fmts.length; i++) {
                        if (fmts[i].indexOf("uri-list") !== -1 || fmts[i].indexOf("file") !== -1 || fmts[i].indexOf("text/plain") !== -1)
                            return true;
                    }
                    return false;
                }

                onEntered: drag => {
                    if (acceptsDrag(drag)) {
                        ShelfService.setBarDragHover(true);
                        drag.acceptProposedAction();
                    } else {
                        drag.accepted = false;
                    }
                }

                onPositionChanged: drag => {
                    if (acceptsDrag(drag)) {
                        ShelfService.setBarDragHover(true);
                        drag.acceptProposedAction();
                    }
                }

                onExited: {
                    ShelfService.setBarDragHover(false);
                }

                onDropped: drop => {
                    if (ShelfService.draggingOut) {
                        drop.accepted = false;
                        return;
                    }
                    if (drop.hasUrls && drop.urls.length > 0) {
                        ShelfService.addDroppedUrls(drop.urls);
                        drop.acceptProposedAction();
                        return;
                    }
                    const uriList = typeof drop.getDataAsString === "function"
                        ? drop.getDataAsString("text/uri-list")
                        : "";
                    if (uriList && uriList.trim().length > 0) {
                        ShelfService.addDroppedText(uriList);
                        drop.acceptProposedAction();
                        return;
                    }
                    if (drop.hasText) {
                        ShelfService.addDroppedText(drop.text);
                        drop.acceptProposedAction();
                        return;
                    }
                    ShelfService.setBarDragHover(false);
                }
            }
        }
    }
}
