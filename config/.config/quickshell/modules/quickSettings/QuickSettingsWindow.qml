pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import QtQuick.Layouts
import qs.config
import qs.services
import "../../components/"
import "./pages/"

QsPopupWindow {
    id: root

    popupWidth: 400
    popupMaxHeight: 700
    anchorSide: "right"
    contentImplicitHeight: pageStack.activeContentHeight
    readonly property bool wifiView: visible && (pageStack.currentIndex === 1 || pageStack.currentIndex === 2)
    property bool wifiRegistered: false
    readonly property bool audioView: visible && pageStack.currentIndex === 4
    property bool audioRegistered: false

    onWifiViewChanged: {
        if (wifiRegistered === wifiView)
            return;
        wifiRegistered = wifiView;
        if (wifiView)
            NetworkService.acquireWifiView();
        else
            NetworkService.releaseWifiView(root);
    }
    onAudioViewChanged: {
        if (audioRegistered === audioView)
            return;
        audioRegistered = audioView;
        if (audioView) {
            AudioService.audioPageConsumers++;
            AudioService.refreshDevices();
        } else {
            AudioService.audioPageConsumers--;
        }
    }
    onVisibleChanged: {
        OsdService.suppress(root, visible);
        if (!visible) {
            pageTransition.stop();
            pageStack.exitingIndex = -1;
            pageStack.transitionProgress = 1.0;
            pageStack._previousIndex = 0;
            pageStack.currentIndex = 0;
        }
    }
    Component.onDestruction: {
        OsdService.suppress(root, false);
        if (wifiRegistered)
            NetworkService.releaseWifiView(root);
        if (audioRegistered)
            AudioService.audioPageConsumers--;
    }

    Connections {
        target: NetworkService

        function onPasswordRequired(owner) {
            if (owner === root && root.wifiView)
                pageStack.currentIndex = 2;
        }

        function onPendingNetworkChanged() {
            if (!NetworkService.pendingNetwork && pageStack.currentIndex === 2)
                pageStack.currentIndex = 1;
        }
    }

    Item {
        id: pageStack
        anchors.fill: parent
        clip: true

        property int currentIndex: 0
        property int _previousIndex: 0
        property int exitingIndex: -1
        property int navDirection: 1 // +1 push deeper, -1 pop back
        property real transitionProgress: 1.0
        property real _lastValidHeight: 0

        readonly property real _rawCurrentHeight: {
            if (currentIndex === 0) return page0Host.implicitHeight;
            if (currentIndex === 1) return page1Host.implicitHeight;
            if (currentIndex === 2) return page2Host.implicitHeight;
            if (currentIndex === 3) return page3Host.implicitHeight;
            if (currentIndex === 4) return page4Host.implicitHeight;
            return 0;
        }

        readonly property real activeContentHeight: _rawCurrentHeight > 0 ? _rawCurrentHeight : _lastValidHeight

        on_RawCurrentHeightChanged: {
            if (_rawCurrentHeight > 0)
                _lastValidHeight = _rawCurrentHeight;
        }

        onCurrentIndexChanged: {
            if (currentIndex === _previousIndex)
                return;
            const goingBack = (currentIndex === 0) || (_previousIndex === 2 && currentIndex === 1);
            navDirection = goingBack ? -1 : 1;
            exitingIndex = _previousIndex;
            _previousIndex = currentIndex;
            pageTransition.stop();
            transitionProgress = 0.0;
            pageTransition.restart();
        }

        NumberAnimation {
            id: pageTransition
            target: pageStack
            property: "transitionProgress"
            from: 0.0
            to: 1.0
            duration: Config.animPage
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Config.appleCurve
            onFinished: {
                pageStack.exitingIndex = -1;
            }
        }

        // ==========================
        // PAGE 0: DASHBOARD
        // ==========================
        Item {
            id: page0Host
            readonly property bool isCurrent: pageStack.currentIndex === 0
            readonly property bool isExiting: pageStack.exitingIndex === 0
            width: pageStack.width
            height: pageStack.height
            implicitHeight: page0Loader.active && page0Loader.item ? page0Loader.item.implicitHeight : 0
            visible: isCurrent || isExiting
            enabled: isCurrent
            z: isCurrent ? 2 : 1
            x: isCurrent
                ? Math.round((1.0 - pageStack.transitionProgress) * 26 * pageStack.navDirection)
                : (isExiting ? Math.round(pageStack.transitionProgress * -22 * pageStack.navDirection) : 0)
            opacity: isCurrent
                ? Math.min(1.0, pageStack.transitionProgress * 1.25)
                : (isExiting ? Math.max(0.0, 1.0 - pageStack.transitionProgress * 1.5) : 0.0)

            LazyLoader {
                id: page0Loader
                active: root.visible && (page0Host.isCurrent || page0Host.isExiting)

                component: Component {
                    DashboardPage {
                        parent: page0Host
                        width: page0Host.width
                        height: page0Host.height
                        onCloseWindow: root.closeWindow()
                        onCloseImmediate: root.visible = false
                    }
                }
            }
        }

        // ==========================
        // PAGE 1: WI-FI
        // ==========================
        Item {
            id: page1Host
            readonly property bool isCurrent: pageStack.currentIndex === 1
            readonly property bool isExiting: pageStack.exitingIndex === 1
            width: pageStack.width
            height: pageStack.height
            implicitHeight: page1Loader.active && page1Loader.item ? page1Loader.item.implicitHeight : 0
            visible: isCurrent || isExiting
            enabled: isCurrent
            z: isCurrent ? 2 : 1
            x: isCurrent
                ? Math.round((1.0 - pageStack.transitionProgress) * 26 * pageStack.navDirection)
                : (isExiting ? Math.round(pageStack.transitionProgress * -22 * pageStack.navDirection) : 0)
            opacity: isCurrent
                ? Math.min(1.0, pageStack.transitionProgress * 1.25)
                : (isExiting ? Math.max(0.0, 1.0 - pageStack.transitionProgress * 1.5) : 0.0)

            LazyLoader {
                id: page1Loader
                active: root.visible && (page1Host.isCurrent || page1Host.isExiting)

                component: Component {
                    WifiPage {
                        parent: page1Host
                        width: page1Host.width
                        height: page1Host.height
                        onBackRequested: pageStack.currentIndex = 0
                        onConnectRequested: network => NetworkService.connectNetwork(network, root)
                    }
                }
            }
        }

        // ==========================
        // PAGE 2: WI-FI PASSWORD
        // ==========================
        Item {
            id: page2Host
            readonly property bool isCurrent: pageStack.currentIndex === 2
            readonly property bool isExiting: pageStack.exitingIndex === 2
            width: pageStack.width
            height: pageStack.height
            implicitHeight: page2Loader.active && page2Loader.item ? page2Loader.item.implicitHeight : 0
            visible: isCurrent || isExiting
            enabled: isCurrent
            z: isCurrent ? 2 : 1
            x: isCurrent
                ? Math.round((1.0 - pageStack.transitionProgress) * 26 * pageStack.navDirection)
                : (isExiting ? Math.round(pageStack.transitionProgress * -22 * pageStack.navDirection) : 0)
            opacity: isCurrent
                ? Math.min(1.0, pageStack.transitionProgress * 1.25)
                : (isExiting ? Math.max(0.0, 1.0 - pageStack.transitionProgress * 1.5) : 0.0)

            LazyLoader {
                id: page2Loader
                active: root.visible && (page2Host.isCurrent || page2Host.isExiting)

                component: Component {
                    WifiPasswordPage {
                        parent: page2Host
                        width: page2Host.width
                        height: page2Host.height
                        targetSsid: NetworkService.pendingNetwork?.name ?? ""
                        errorText: NetworkService.connectionError
                        onCancelled: NetworkService.cancelPassword(root)
                        onConnectClicked: password => {
                            pageStack.currentIndex = 1;
                            NetworkService.submitPassword(root, password);
                        }
                    }
                }
            }
        }

        // ==========================
        // PAGE 3: BLUETOOTH
        // ==========================
        Item {
            id: page3Host
            readonly property bool isCurrent: pageStack.currentIndex === 3
            readonly property bool isExiting: pageStack.exitingIndex === 3
            width: pageStack.width
            height: pageStack.height
            implicitHeight: page3Loader.active && page3Loader.item ? page3Loader.item.implicitHeight : 0
            visible: isCurrent || isExiting
            enabled: isCurrent
            z: isCurrent ? 2 : 1
            x: isCurrent
                ? Math.round((1.0 - pageStack.transitionProgress) * 26 * pageStack.navDirection)
                : (isExiting ? Math.round(pageStack.transitionProgress * -22 * pageStack.navDirection) : 0)
            opacity: isCurrent
                ? Math.min(1.0, pageStack.transitionProgress * 1.25)
                : (isExiting ? Math.max(0.0, 1.0 - pageStack.transitionProgress * 1.5) : 0.0)

            LazyLoader {
                id: page3Loader
                active: root.visible && (page3Host.isCurrent || page3Host.isExiting)

                component: Component {
                    BluetoothPage {
                        parent: page3Host
                        width: page3Host.width
                        height: page3Host.height
                        onBackRequested: pageStack.currentIndex = 0
                    }
                }
            }
        }

        // ==========================
        // PAGE 4: AUDIO
        // ==========================
        Item {
            id: page4Host
            readonly property bool isCurrent: pageStack.currentIndex === 4
            readonly property bool isExiting: pageStack.exitingIndex === 4
            width: pageStack.width
            height: pageStack.height
            implicitHeight: page4Loader.active && page4Loader.item ? page4Loader.item.implicitHeight : 0
            visible: isCurrent || isExiting
            enabled: isCurrent
            z: isCurrent ? 2 : 1
            x: isCurrent
                ? Math.round((1.0 - pageStack.transitionProgress) * 26 * pageStack.navDirection)
                : (isExiting ? Math.round(pageStack.transitionProgress * -22 * pageStack.navDirection) : 0)
            opacity: isCurrent
                ? Math.min(1.0, pageStack.transitionProgress * 1.25)
                : (isExiting ? Math.max(0.0, 1.0 - pageStack.transitionProgress * 1.5) : 0.0)

            LazyLoader {
                id: page4Loader
                active: root.visible && (page4Host.isCurrent || page4Host.isExiting)

                component: Component {
                    AudioPage {
                        parent: page4Host
                        width: page4Host.width
                        height: page4Host.height
                        onBackRequested: pageStack.currentIndex = 0
                    }
                }
            }
        }
    }
}
