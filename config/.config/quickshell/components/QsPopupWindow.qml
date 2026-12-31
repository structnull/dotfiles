pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services
import "."

PopupWindow {
    id: root

    property int popupWidth: 380
    property int popupMaxHeight: 700
    property Item anchorItem: null
    property string anchorSide: "left"
    property real contentImplicitHeight: 0
    readonly property var anchorWindow: anchorItem ? anchorItem.QsWindow.window : null
    readonly property var targetScreen: anchorWindow?.screen ?? Quickshell.screens[0] ?? null

    default property alias content: contentContainer.data

    signal closing

    readonly property int screenMargin: 5
    readonly property int maxAllowedHeight: Math.min(popupMaxHeight, Math.max(48, (targetScreen?.height ?? 1080) - Config.barHeight - 16))
    readonly property real targetCardWidth: Math.min(popupWidth, Math.max(120, (targetScreen?.width ?? 1920) - (screenMargin * 2)))
    readonly property real targetCardHeight: Math.min(
        maxAllowedHeight,
        Math.max(48, (_settledContentHeight > 0 ? _settledContentHeight : contentImplicitHeight) + 32)
    )

    readonly property bool isClosing: motion.isClosing
    property bool _closingEmitted: false
    property bool _morphEnabled: false
    property bool _pendingOpen: false
    property real _settledContentHeight: 0

    anchor {
        item: root.anchorItem
        edges: Edges.Bottom
        gravity: Edges.Bottom
        margins.bottom: -14
        adjustment: PopupAdjustment.Slide
    }

    grabFocus: true

    // Click-through mask: transparent canvas outside `background` passes clicks to desktop/windows
    mask: Region {
        id: inputMaskRegion
        item: background
    }

    BackgroundEffect.blurRegion: motion.blurVisible ? blurMaskRegion : null
    Region {
        id: blurMaskRegion
        x: Math.max(0, Math.round(background.x))
        y: Math.max(0, Math.round(background.y))
        width: Math.max(1, Math.round(background.width))
        height: Math.max(1, Math.round(background.height))
        radius: Math.round(background.radius)
    }

    // Exact original surface bounds preserve pixel-identical bar alignment
    implicitWidth: Math.max(1, Math.min((targetScreen?.width ?? 1920) - 10, popupWidth + (screenMargin * 2)))
    implicitHeight: maxAllowedHeight + 16
    visible: false
    color: "transparent"

    WaterdropMotion {
        id: motion
        targetWidth: root.targetCardWidth
        targetHeight: root.targetCardHeight
        targetRadius: Config.radiusLarge
        startY: -12
        endY: 0
        morphTargetEnabled: root._morphEnabled

        onGeometryTick: root._syncRegions(motion.settled)
        onSettledChanged: {
            if (settled)
                root._syncRegions(true);
        }
        onClosed: {
            root._closingEmitted = true;
            root.closing();
            root.visible = false;
        }
    }

    function _syncRegions(syncInput: bool) {
        if (syncInput && typeof inputMaskRegion.changed === "function")
            inputMaskRegion.changed();
        if (typeof blurMaskRegion.changed === "function")
            blurMaskRegion.changed();
    }

    function _startOpenAnimation() {
        _pendingOpen = false;
        motion.open();
        Qt.callLater(() => {
            if (root.visible && !motion.isClosing) {
                root._morphEnabled = true;
                background.forceActiveFocus();
                root._syncRegions(true);
            }
        });
    }

    function openWindow() {
        if (visible && motion.isClosing) {
            // Interruptible reopen mid-close: seamlessly reverse from current progress
            _closingEmitted = false;
            PopupService.registerOpen(root);
            motion.open();
            return;
        }
        visible = true;
    }

    function closeWindow() {
        if (!visible || motion.isClosing)
            return;
        _pendingOpen = false;
        motion.close(false);
    }

    function handoffClose() {
        if (!visible)
            return;
        _pendingOpen = false;
        motion.close(true);
    }

    onContentImplicitHeightChanged: {
        if (contentImplicitHeight > 0) {
            _settledContentHeight = contentImplicitHeight;
            if (_pendingOpen && visible && !motion.isClosing)
                _startOpenAnimation();
        }
    }

    onVisibleChanged: {
        if (visible) {
            _closingEmitted = false;
            _morphEnabled = false;
            motion.reset();
            PopupService.registerOpen(root);

            if (contentImplicitHeight > 0) {
                _settledContentHeight = contentImplicitHeight;
                _startOpenAnimation();
            } else {
                _pendingOpen = true;
                Qt.callLater(() => {
                    if (root._pendingOpen && root.visible && !motion.isClosing)
                        root._startOpenAnimation();
                });
            }
        } else {
            motion.reset();
            _pendingOpen = false;
            _morphEnabled = false;
            PopupService.unregister(root);
            if (!_closingEmitted) {
                _closingEmitted = true;
                root.closing();
            }
        }
    }

    Component.onDestruction: PopupService.unregister(root)

    Item {
        anchors.fill: parent

        Rectangle {
            id: background
            width: Math.min(parent.width, motion.width)
            height: motion.height
            anchors.horizontalCenter: parent.horizontalCenter
            y: motion.y
            color: Config.backgroundTransparentColor
            radius: motion.radius
            border.width: 1.0
            border.color: Qt.alpha(Config.textColor, 0.2)
            opacity: motion.opacity
            clip: true

            Keys.onEscapePressed: root.closeWindow()

            // Fixed to settled dimensions inside clipping card; fades in smoothly
            // once the glass droplet has bloomed wide (zero mid-bloom slicing).
            Item {
                id: contentContainer
                width: Math.max(1, motion.settledWidth - 32)
                height: Math.max(1, motion.settledHeight - 32)
                anchors.horizontalCenter: parent.horizontalCenter
                y: 16 + motion.contentOffsetY
                opacity: motion.contentOpacity
                scale: motion.contentScale
                transformOrigin: Item.Top
            }
        }
    }
}
