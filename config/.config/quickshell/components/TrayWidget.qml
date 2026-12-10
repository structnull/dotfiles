pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets
import qs.config
import qs.services

RowLayout {
    id: root
    spacing: 5

    readonly property var trayItems: TrayService.itemsModel?.values ?? []
    readonly property bool hasItems: trayItems.length > 0
    readonly property bool hasAttention: {
        const items = root.trayItems;
        for (let i = 0; i < items.length; i++) {
            const item = items[i];
            if (item && item.status === Status.NeedsAttention)
                return true;
        }
        return false;
    }

    visible: hasItems

    // Drawer & menu state
    property bool isOpen: false
    property bool menuLoaded: false
    property Item menuAnchor: null
    property var menuItem: null
    readonly property var sharedMenu: menuLoader.active ? menuLoader.item : null

    // Hover tooltip state
    property Item hoveredAnchor: null
    property var hoveredItem: null
    property bool tooltipVisible: false

    onHasItemsChanged: {
        if (!hasItems) {
            hideTooltip();
            isOpen = false;
            sharedMenu?.close();
        }
    }

    onIsOpenChanged: {
        if (!isOpen) {
            hideTooltip();
            sharedMenu?.close();
        }
    }

    function openMenu(anchor, trayItem) {
        hideTooltip();
        menuAnchor = anchor;
        menuItem = trayItem;
        if (sharedMenu)
            sharedMenu.open();
        else
            menuLoaded = true;
    }

    function toggleMenu(anchor, trayItem) {
        if (root.menuItem === trayItem && root.sharedMenu?.visible) {
            root.sharedMenu.close();
            return;
        }
        if (trayItem && trayItem.hasMenu)
            openMenu(anchor, trayItem);
    }

    function scheduleTooltip(anchor, trayItem) {
        if (!anchor || !trayItem || !root.isOpen || root.sharedMenu?.visible)
            return;
        const title = trayItem.tooltipTitle || trayItem.title || "";
        if (title === "")
            return;
        hoveredAnchor = anchor;
        hoveredItem = trayItem;
        tooltipVisible = false;
        tooltipTimer.restart();
    }

    function cancelTooltip(anchor) {
        if (anchor === null || hoveredAnchor === anchor)
            hideTooltip();
    }

    function hideTooltip() {
        tooltipTimer.stop();
        tooltipVisible = false;
        hoveredAnchor = null;
        hoveredItem = null;
    }

    Timer {
        id: tooltipTimer
        interval: 400
        repeat: false
        onTriggered: {
            if (root.hoveredAnchor && root.hoveredItem && root.isOpen && !(root.sharedMenu?.visible))
                root.tooltipVisible = true;
        }
    }

    LazyLoader {
        id: menuLoader
        active: root.menuLoaded
        onActiveChanged: {
            if (active)
                item.open();
        }
        component: Component {
            TrayMenu {
                anchorItem: root.menuAnchor
                rootMenuHandle: root.menuItem?.menu ?? null
                menuTitle: root.menuItem ? (root.menuItem.title || root.menuItem.tooltipTitle || "") : ""
            }
        }
    }

    Connections {
        target: root.sharedMenu

        function onVisibleChanged() {
            if (!root.sharedMenu)
                return;
            if (root.sharedMenu.visible) {
                root.hideTooltip();
            } else {
                root.menuLoaded = false;
                root.menuItem = null;
                root.menuAnchor = null;
            }
        }
    }

    LazyLoader {
        id: tooltipLoader
        active: root.tooltipVisible
            && root.hoveredAnchor !== null
            && root.hoveredItem !== null
            && root.isOpen
            && !(root.sharedMenu?.visible)

        component: Component {
            PopupWindow {
                id: tooltipPopup

                readonly property string titleText: root.hoveredItem
                    ? (root.hoveredItem.tooltipTitle || root.hoveredItem.title || "")
                    : ""
                readonly property string descText: root.hoveredItem
                    ? (root.hoveredItem.tooltipDescription || "").replace(/\s+/g, " ").trim()
                    : ""

                visible: true
                color: "transparent"

                anchor {
                    item: root.hoveredAnchor
                    edges: Edges.Bottom
                    gravity: Edges.Bottom
                    margins.bottom: -10
                    adjustment: PopupAdjustment.Slide
                }

                BackgroundEffect.blurRegion: Region {
                    x: tooltipBg.x
                    y: tooltipBg.y
                    width: tooltipBg.width
                    height: tooltipBg.height
                    radius: tooltipBg.radius
                }

                implicitWidth: Math.min(260, Math.max(48, tooltipColumn.implicitWidth + 18))
                implicitHeight: Math.max(24, tooltipColumn.implicitHeight + 12)

                Rectangle {
                    id: tooltipBg
                    anchors.fill: parent
                    color: Config.backgroundTransparentColor
                    radius: 6
                    border.width: 1
                    border.color: Qt.alpha(Config.textColor, 0.20)

                    ColumnLayout {
                        id: tooltipColumn
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 9
                        anchors.topMargin: 6
                        anchors.bottomMargin: 6
                        spacing: 2

                        Text {
                            textFormat: Text.PlainText
                            text: tooltipPopup.titleText
                            color: Config.textColor
                            font.family: Config.font
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            Layout.fillWidth: true
                        }

                        Text {
                            textFormat: Text.PlainText
                            visible: tooltipPopup.descText !== ""
                            text: tooltipPopup.descText
                            color: Config.mutedColor
                            font.family: Config.font
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            Layout.fillWidth: true
                        }
                    }
                }
            }
        }
    }

    // Toggle button
    Rectangle {
        id: toggleBtn

        readonly property bool showAttentionCue: !root.isOpen && root.hasAttention

        Layout.preferredWidth: 24
        Layout.preferredHeight: 24
        radius: 6

        color: (toggleMouse.containsMouse || root.isOpen) ? Config.activeRowTint : "transparent"
        border.width: 1
        border.color: showAttentionCue
            ? Qt.alpha(Config.errorColor, 0.72)
            : ((toggleMouse.containsMouse || root.isOpen) ? Qt.alpha(Config.textColor, 0.24) : "transparent")

        Behavior on color {
            ColorAnimation {
                duration: Config.animDuration
            }
        }
        Behavior on border.color {
            ColorAnimation {
                duration: Config.animDuration
            }
        }

        // Chevron Icon
        Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: "󰅁"
            font.family: Config.font
            font.pixelSize: Config.fontSizeIconSmall
            color: Config.textColor

            scale: root.isOpen ? -1 : 1

            Behavior on scale {
                NumberAnimation {
                    duration: Config.animDuration
                    easing.type: Easing.OutBack
                }
            }
        }

        // Subtle NeedsAttention dot when collapsed
        Rectangle {
            visible: toggleBtn.showAttentionCue
            width: 4
            height: 4
            radius: 2
            color: Config.errorColor
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 3
            anchors.rightMargin: 3
        }

        MouseArea {
            id: toggleMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.isOpen = !root.isOpen
        }
    }

    Item {
        id: drawer

        clip: true

        Layout.preferredHeight: 30
        Layout.preferredWidth: root.isOpen && iconsLoader.item ? (iconsLoader.item.implicitWidth + 5) : 0

        Behavior on Layout.preferredWidth {
            NumberAnimation {
                duration: Config.animDurationLong
                easing.type: Easing.OutExpo
            }
        }

        opacity: root.isOpen ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: Config.animDuration
            }
        }

        // Drawer content (lazily loaded while open or fading out)
        Loader {
            id: iconsLoader
            active: root.isOpen || drawer.opacity > 0.01
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: root.isOpen ? 5 : -(item ? item.implicitWidth : 0)

            Behavior on anchors.leftMargin {
                NumberAnimation {
                    duration: Config.animDurationLong
                    easing.type: Easing.OutExpo
                }
            }

            sourceComponent: Row {
                id: iconsRow
                spacing: 3

                Repeater {
                    id: trayRepeater
                    model: TrayService.itemsModel

                    delegate: Rectangle {
                        id: trayDelegate
                        required property var modelData
                        readonly property var trayItem: modelData
                        readonly property bool isMenuOwner: root.menuItem === trayItem && !!(root.sharedMenu?.visible)
                        readonly property bool needsAttention: !!(trayItem && trayItem.status === Status.NeedsAttention)

                        implicitWidth: 24
                        implicitHeight: 24
                        radius: 6
                        color: (isMenuOwner || mouseArea.containsMouse) ? Config.activeRowTint : "transparent"
                        border.width: 1
                        border.color: isMenuOwner
                            ? Qt.alpha(Config.textColor, 0.24)
                            : (needsAttention
                                ? Qt.alpha(Config.errorColor, 0.65)
                                : (mouseArea.containsMouse ? Qt.alpha(Config.textColor, 0.20) : "transparent"))
                        visible: !!trayItem

                        Behavior on color {
                            ColorAnimation {
                                duration: Config.animDuration
                            }
                        }
                        Behavior on border.color {
                            ColorAnimation {
                                duration: Config.animDuration
                            }
                        }

                        // Native IconImage for 1:1 system tray icons
                        IconImage {
                            id: trayIcon
                            anchors.centerIn: parent
                            implicitSize: 18
                            readonly property string primarySource: TrayService.getIconSource(trayDelegate.trayItem ? trayDelegate.trayItem.icon : "")
                            property bool useFallback: false
                            onPrimarySourceChanged: useFallback = false
                            onStatusChanged: {
                                if (status === Image.Error && !useFallback)
                                    useFallback = true;
                            }
                            source: useFallback ? Quickshell.iconPath("application-default-icon") : primarySource
                            asynchronous: true
                            mipmap: true
                        }

                        MouseArea {
                            id: mouseArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor

                            onEntered: root.scheduleTooltip(trayDelegate, trayDelegate.trayItem)
                            onExited: root.cancelTooltip(trayDelegate)

                            onClicked: mouse => {
                                root.hideTooltip();
                                if (!trayDelegate.trayItem)
                                    return;
                                const trayItem = trayDelegate.trayItem;
                                if (mouse.button === Qt.RightButton) {
                                    root.toggleMenu(trayDelegate, trayItem);
                                } else if (mouse.button === Qt.MiddleButton) {
                                    trayItem.secondaryActivate();
                                    root.sharedMenu?.close();
                                } else if (trayItem.onlyMenu) {
                                    root.toggleMenu(trayDelegate, trayItem);
                                } else {
                                    trayItem.activate();
                                    root.sharedMenu?.close();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
