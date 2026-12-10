pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.services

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

    BackgroundEffect.blurRegion: Region {
        id: blurMaskRegion
        x: background.x
        y: background.y
        width: background.width
        height: background.height
        radius: background.radius
    }

    // Fixed-bounds transparent Wayland surface prevents buffer reallocation flicker during resizes
    readonly property int maxAllowedHeight: Math.min(popupMaxHeight, Math.max(48, (targetScreen?.height ?? 1080) - Config.barHeight - 16))
    implicitWidth: Math.max(1, Math.min((targetScreen?.width ?? 1920) - 10, popupWidth + (screenMargin * 2)))
    implicitHeight: maxAllowedHeight
    visible: false
    color: "transparent"

    property bool isClosing: false
    property bool _isHandoff: false
    property bool _closingEmitted: false
    property bool _morphEnabled: false
    property bool _pendingOpen: false
    property real _settledContentHeight: 0
    property real openProgress: 0.0

    readonly property real targetCardHeight: Math.min(
        maxAllowedHeight,
        Math.max(48, (_settledContentHeight > 0 ? _settledContentHeight : contentImplicitHeight) + 32)
    )

    readonly property real cardOpacity: isClosing
        ? openProgress
        : Math.min(1.0, openProgress * 1.45)

    readonly property real contentOpacity: isClosing
        ? Math.max(0, Math.min(1, (openProgress - 0.10) / 0.90))
        : Math.max(0, Math.min(1, (openProgress - 0.08) / 0.72))

    function _syncRegions() {
        if (typeof inputMaskRegion.changed === "function")
            inputMaskRegion.changed();
        if (typeof blurMaskRegion.changed === "function")
            blurMaskRegion.changed();
    }

    function _startOpenAnimation() {
        _pendingOpen = false;
        isClosing = false;
        _isHandoff = false;
        closeAnimation.stop();
        openAnimation.restart();
        Qt.callLater(() => {
            if (root.visible && !root.isClosing) {
                root._morphEnabled = true;
                background.forceActiveFocus();
                root._syncRegions();
            }
        });
    }

    function openWindow() {
        if (visible && isClosing) {
            // Interruptible reopen mid-close: seamlessly reverse from current openProgress
            isClosing = false;
            _isHandoff = false;
            _closingEmitted = false;
            closeAnimation.stop();
            PopupService.registerOpen(root);
            openAnimation.restart();
            return;
        }
        visible = true;
    }

    function closeWindow() {
        if (!visible || isClosing)
            return;
        _pendingOpen = false;
        isClosing = true;
        _isHandoff = false;
        openAnimation.stop();
        closeAnimation.restart();
    }

    function handoffClose() {
        if (!visible)
            return;
        _pendingOpen = false;
        isClosing = true;
        _isHandoff = true;
        openAnimation.stop();
        closeAnimation.restart();
    }

    onContentImplicitHeightChanged: {
        if (contentImplicitHeight > 0) {
            _settledContentHeight = contentImplicitHeight;
            if (_pendingOpen && visible && !isClosing)
                _startOpenAnimation();
        }
    }

    // -- Open: Apple critically-damped deceleration (interruptible from current openProgress) --
    NumberAnimation {
        id: openAnimation
        target: root
        property: "openProgress"
        to: 1.0
        duration: Config.animOpen
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Config.appleCurve
    }

    // -- Close: crisp immediate deceleration (faster on popup-to-popup handoff) --
    NumberAnimation {
        id: closeAnimation
        target: root
        property: "openProgress"
        to: 0.0
        duration: root._isHandoff ? Config.animHandoff : Config.animClose
        easing.type: Easing.OutCubic
        onFinished: {
            if (!root.isClosing)
                return;

            root._closingEmitted = true;
            root.closing();
            root.visible = false;
            root.isClosing = false;
            root._isHandoff = false;
        }
    }

    onVisibleChanged: {
        if (visible) {
            isClosing = false;
            _isHandoff = false;
            _closingEmitted = false;
            _morphEnabled = false;
            closeAnimation.stop();
            openProgress = 0;
            PopupService.registerOpen(root);

            if (contentImplicitHeight > 0) {
                _settledContentHeight = contentImplicitHeight;
                _startOpenAnimation();
            } else {
                _pendingOpen = true;
                Qt.callLater(() => {
                    if (root._pendingOpen && root.visible && !root.isClosing)
                        root._startOpenAnimation();
                });
            }
        } else {
            openAnimation.stop();
            closeAnimation.stop();
            _pendingOpen = false;
            _morphEnabled = false;
            PopupService.unregister(root);
            if (!_closingEmitted) {
                _closingEmitted = true;
                root.closing();
            }
            openProgress = 0;
            isClosing = false;
            _isHandoff = false;
        }
    }

    Component.onDestruction: PopupService.unregister(root)

    Item {
        anchors.fill: parent

        Rectangle {
            id: background
            width: Math.min(root.popupWidth, parent.width)
            height: root.targetCardHeight
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round((1.0 - root.openProgress) * -8)
            color: Config.backgroundTransparentColor
            radius: Config.radiusLarge
            border.width: 1.0
            border.color: Qt.alpha(Config.textColor, 0.2)
            clip: true

            transformOrigin: Item.Top
            scale: 0.965 + (root.openProgress * 0.035)
            opacity: root.cardOpacity

            onHeightChanged: root._syncRegions()
            onYChanged: root._syncRegions()

            Behavior on height {
                enabled: root._morphEnabled && !root.isClosing
                NumberAnimation {
                    duration: Config.animMorph
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Config.appleCurve
                }
            }

            Keys.onEscapePressed: root.closeWindow()

            Item {
                id: contentContainer
                anchors.fill: parent
                anchors.margins: 16
                opacity: root.contentOpacity
            }
        }
    }
}
