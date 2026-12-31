pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import qs.config
import qs.services

Item {
    id: root

    visible: MprisService.hasPlayer
    Layout.fillWidth: true
    implicitHeight: mainCol.implicitHeight

    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property color hairline: Qt.alpha(Config.textColor, 0.14)
    readonly property color hairlineStrong: Qt.alpha(Config.textColor, 0.30)
    readonly property color keycapBg: Qt.alpha(Config.textColor, 0.045)
    readonly property color keycapBgHover: Qt.alpha(Config.textColor, 0.095)
    readonly property color keycapBgPressed: Qt.alpha(Config.textColor, 0.15)
    readonly property color keycapBorder: Qt.alpha(Config.textColor, 0.16)
    readonly property color keycapTopHighlight: Qt.alpha(Config.textColor, 0.09)

    readonly property bool canRaisePlayer: Boolean(MprisService.activePlayer?.canRaise)
    readonly property bool canQuickSkip: MprisService.canSeek && MprisService.length > 0

    readonly property bool progressVisible: visible && (QsWindow.window?.visible ?? false)
    property bool _progressRegistered: false

    // Prevent stale D-Bus position bounce-back immediately after committing a seek
    property double _seekHoldUntilMs: 0
    property real _lastCommittedProgress: -1

    function syncProgressConsumer() {
        if (_progressRegistered === progressVisible)
            return;
        if (progressVisible) {
            // Publish the hidden interval before enabling progress transitions,
            // so opening the popup starts at the current position immediately.
            MprisService.progressConsumers++;
            if (scrubber)
                scrubber.syncProgress();
            _progressRegistered = true;
        } else {
            _progressRegistered = false;
            MprisService.progressConsumers--;
        }
    }

    function commitSeek(progressValue: real) {
        if (!MprisService.canSeek)
            return;
        const clampedVal = scrubber.clamped(progressValue);
        _lastCommittedProgress = clampedVal;
        _seekHoldUntilMs = Date.now() + 450;
        MprisService.seekToProgress(clampedVal);
    }

    function formatSignedDelta(deltaSeconds: real): string {
        const sign = deltaSeconds >= 0 ? "+" : "-";
        return sign + MprisService.formatDuration(Math.abs(deltaSeconds));
    }

    onProgressVisibleChanged: {
        syncProgressConsumer();
        if (!progressVisible) {
            if (swapAnim && contentWrap) {
                swapAnim.stop();
                contentWrap.opacity = 1;
            }
            vinylShell.cancelJog();
        }
        vinylShell.syncPlatterSpin();
    }

    Component.onCompleted: {
        syncProgressConsumer();
        vinylShell.syncPlatterSpin();
    }

    Component.onDestruction: {
        platterSpinAnim.stop();
        jogSeekTimer.stop();
        wheelEndTimer.stop();
        if (_progressRegistered) {
            _progressRegistered = false;
            MprisService.progressConsumers--;
        }
    }

    property string transitionKey: MprisService.trackKey
    property bool sourceDropdownOpen: false

    onVisibleChanged: {
        if (!visible)
            sourceDropdownOpen = false;
    }

    Connections {
        target: MprisService
        function onOrderedPlayersCountChanged() {
            if (MprisService.orderedPlayersCount <= 1)
                root.sourceDropdownOpen = false;
        }
        function onIsPlayingChanged() {
            vinylShell.syncPlatterSpin();
        }
    }

    onTransitionKeyChanged: {
        vinylShell.cancelJog();
        _seekHoldUntilMs = 0;
        _lastCommittedProgress = -1;
        if (scrubber) {
            scrubber.isScrubbing = false;
            scrubber.visualProgress = MprisService.progress;
        }
        if (swapAnim.running)
            swapAnim.stop();
        if (progressVisible)
            swapAnim.start();
        else if (contentWrap)
            contentWrap.opacity = 1;
    }

    SequentialAnimation {
        id: swapAnim
        NumberAnimation {
            target: contentWrap
            property: "opacity"
            to: 0.55
            duration: 70
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: contentWrap
            property: "opacity"
            to: 1
            duration: 180
            easing.type: Easing.OutQuad
        }
    }

    // GPU Render-Thread continuous rotation (zero main-thread JS CPU while playing)
    RotationAnimator {
        id: platterSpinAnim
        target: vinylRotor
        from: vinylShell.spinBaseAngle
        to: vinylShell.spinBaseAngle + 360
        duration: vinylShell.spinPeriodMs
        loops: Animation.Infinite
        running: false
    }

    // Throttled live seek timer while spinning the vinyl jog wheel (~6 commits/sec max)
    Timer {
        id: jogSeekTimer
        interval: 160
        repeat: true
        running: (vinylShell.isJogging || vinylShell.isWheelJogging) && vinylShell.jogSeekDirty
        onTriggered: {
            if (vinylShell.jogSeekDirty) {
                vinylShell.jogSeekDirty = false;
                root.commitSeek(scrubber.scrubProgress);
            }
        }
    }

    // Ends wheel-scrub session cleanly shortly after scroll stops
    Timer {
        id: wheelEndTimer
        interval: 240
        repeat: false
        onTriggered: {
            if (vinylShell.jogSeekDirty) {
                vinylShell.jogSeekDirty = false;
                root.commitSeek(scrubber.scrubProgress);
            }
            vinylShell.isWheelJogging = false;
            if (!vinylShell.isJogging)
                scrubber.isScrubbing = false;
            vinylShell.syncPlatterSpin();
        }
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        Item {
            id: contentWrap
            Layout.fillWidth: true
            implicitHeight: deckCol.implicitHeight
            opacity: 1

            ColumnLayout {
                id: deckCol
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0

                // =============================================================
                // 1. TOP TRACK ROW: INTERACTIVE VINYL JOG PLATTER + TELEMETRY
                // =============================================================
                RowLayout {
                    id: topTrackRow
                    Layout.fillWidth: true
                    spacing: 14

                    // TP-7 Inspired Interactive Vinyl Platter / Jog Wheel
                    Item {
                        id: vinylShell

                        readonly property bool hasCoverArt: coverImage.status === Image.Ready
                        readonly property int spinPeriodMs: 8000
                        readonly property bool jogActive: isJogging || isWheelJogging
                        readonly property bool shouldSpin: root.progressVisible
                            && MprisService.isPlaying
                            && !isPressed
                            && !isJogging
                            && !isWheelJogging
                            && !scrubber.isScrubbing

                        property bool isPressed: false
                        property bool isJogging: false
                        property bool isWheelJogging: false
                        property bool jogSeekDirty: false
                        property real jogStartSeconds: 0
                        property real jogDeltaSeconds: 0

                        property real spinBaseAngle: 8
                        property double spinStartMs: 0
                        property bool spinActive: false

                        // Dynamic jog sensitivity: 1 full 360° turn scrubs 15–60s proportional to track length
                        readonly property real secondsPerRev: Math.min(60, Math.max(15, MprisService.length * 0.12))

                        onShouldSpinChanged: syncPlatterSpin()

                        function syncPlatterSpin() {
                            if (shouldSpin) {
                                if (spinActive)
                                    return;
                                const norm = ((vinylRotor.rotation % 360) + 360) % 360;
                                spinBaseAngle = norm;
                                vinylRotor.rotation = norm;
                                spinStartMs = Date.now();
                                spinActive = true;
                                platterSpinAnim.from = norm;
                                platterSpinAnim.to = norm + 360;
                                platterSpinAnim.restart();
                            } else {
                                if (!spinActive)
                                    return;
                                const elapsed = Math.max(0, Date.now() - spinStartMs);
                                const exactAngle = ((spinBaseAngle + (elapsed / spinPeriodMs) * 360) % 360 + 360) % 360;
                                spinActive = false;
                                platterSpinAnim.stop();
                                vinylRotor.rotation = exactAngle;
                            }
                        }

                        function cancelJog() {
                            jogSeekTimer.stop();
                            wheelEndTimer.stop();
                            isPressed = false;
                            isJogging = false;
                            isWheelJogging = false;
                            jogSeekDirty = false;
                            jogDeltaSeconds = 0;
                            syncPlatterSpin();
                        }

                        function applyJogDegrees(deltaDeg: real) {
                            if (!MprisService.canSeek || MprisService.length <= 0)
                                return;
                            const deltaSec = (deltaDeg / 360.0) * secondsPerRev;
                            const prevProg = scrubber.scrubProgress;
                            const nextProg = scrubber.clamped(prevProg + (deltaSec / MprisService.length));
                            if (Math.abs(nextProg - prevProg) <= 1e-6)
                                return;
                            vinylRotor.rotation = (vinylRotor.rotation + deltaDeg) % 360;
                            scrubber.scrubProgress = nextProg;
                            scrubber.visualProgress = nextProg;
                            jogDeltaSeconds = (nextProg * MprisService.length) - jogStartSeconds;
                            jogSeekDirty = true;
                        }

                        Layout.preferredWidth: 66
                        Layout.preferredHeight: 66
                        Layout.alignment: Qt.AlignVCenter

                        // Source image kept hidden; circular MultiEffect mask loads lazily only when Ready
                        Image {
                            id: coverImage
                            width: 64
                            height: 64
                            source: MprisService.artUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            smooth: true
                            sourceSize: Qt.size(132, 132)
                            mipmap: true
                            visible: false
                        }

                        // Rotating vinyl platter (pure GPU scene-graph nodes, zero Canvas FBOs)
                        Item {
                            id: vinylRotor
                            anchors.fill: parent
                            rotation: 8

                            // Matte translucent dark vinyl base (visible when no cover art)
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 1
                                radius: width / 2
                                visible: !vinylShell.hasCoverArt
                                antialiasing: true
                                gradient: Gradient {
                                    orientation: Gradient.Vertical
                                    GradientStop { position: 0.0; color: Qt.alpha(Config.surface1Color, 0.86) }
                                    GradientStop { position: 0.5; color: Qt.alpha(Config.backgroundColor, 0.90) }
                                    GradientStop { position: 1.0; color: Qt.alpha(Config.surface0Color, 0.88) }
                                }
                            }

                            // Concentric vinyl micro-grooves (GPU-batched rounded rings, zero Canvas memory)
                            Repeater {
                                model: [22, 27, 32, 38, 44, 50, 56, 61]

                                Rectangle {
                                    required property real modelData
                                    required property int index

                                    anchors.centerIn: parent
                                    width: modelData
                                    height: modelData
                                    radius: modelData / 2
                                    visible: !vinylShell.hasCoverArt
                                    color: "transparent"
                                    border.width: 1
                                    border.color: Qt.alpha(
                                        Config.textColor,
                                        (index % 2 === 0) ? 0.095 : 0.045
                                    )
                                    antialiasing: true
                                }
                            }

                            // Lazy-loaded circular album art picture-disc (zero VRAM when no art exists)
                            Loader {
                                id: coverMaskLoader
                                anchors.fill: parent
                                anchors.margins: 1
                                active: vinylShell.hasCoverArt

                                sourceComponent: Item {
                                    anchors.fill: parent

                                    Rectangle {
                                        id: coverCircleMask
                                        anchors.fill: parent
                                        radius: width / 2
                                        visible: false
                                        layer.enabled: true
                                    }

                                    MultiEffect {
                                        anchors.fill: parent
                                        source: coverImage
                                        maskEnabled: true
                                        maskSource: coverCircleMask
                                        maskThresholdMin: 0.5
                                        maskSpreadAtMin: 1.0
                                    }

                                    // Faint picture-disc groove texture over artwork
                                    Repeater {
                                        model: [30, 44, 56]

                                        Rectangle {
                                            required property real modelData
                                            anchors.centerIn: parent
                                            width: modelData
                                            height: modelData
                                            radius: modelData / 2
                                            color: "transparent"
                                            border.width: 1
                                            border.color: Qt.alpha(Config.textColor, 0.11)
                                            antialiasing: true
                                        }
                                    }
                                }
                            }

                            // Crisp radial spin index line (full bar on vinyl, compact rim tick over cover art)
                            Rectangle {
                                x: vinylShell.hasCoverArt
                                    ? Math.round(parent.width / 2) + 21
                                    : Math.round(parent.width / 2) + 11
                                anchors.verticalCenter: parent.verticalCenter
                                width: vinylShell.hasCoverArt ? 8 : 16
                                height: 2
                                radius: 1
                                color: vinylShell.jogActive ? Config.accentColor : Config.textColor
                                opacity: vinylShell.hasCoverArt ? 0.85 : 1.0
                                antialiasing: true

                                Behavior on color {
                                    ColorAnimation { duration: Config.animDurationShort }
                                }
                            }
                        }

                        // Stationary diagonal specular light sheen (GPU CurveRenderer, zero offscreen FBO)
                        Shape {
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            opacity: vinylShell.hasCoverArt ? 0.24 : 0.72

                            ShapePath {
                                strokeWidth: 0
                                strokeColor: "transparent"
                                fillGradient: RadialGradient {
                                    centerX: 33; centerY: 33; centerRadius: 32
                                    focalX: 33; focalY: 33
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 0.35; color: Qt.alpha(Config.textColor, 0.15) }
                                    GradientStop { position: 0.88; color: Qt.alpha(Config.textColor, 0.08) }
                                    GradientStop { position: 1.0; color: "transparent" }
                                }
                                PathMove { x: 33; y: 33 }
                                PathAngleArc {
                                    centerX: 33; centerY: 33
                                    radiusX: 31.5; radiusY: 31.5
                                    startAngle: -156
                                    sweepAngle: 52
                                    moveToStart: false
                                }
                                PathLine { x: 33; y: 33 }
                            }

                            ShapePath {
                                strokeWidth: 0
                                strokeColor: "transparent"
                                fillGradient: RadialGradient {
                                    centerX: 33; centerY: 33; centerRadius: 32
                                    focalX: 33; focalY: 33
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 0.35; color: Qt.alpha(Config.textColor, 0.14) }
                                    GradientStop { position: 0.88; color: Qt.alpha(Config.textColor, 0.08) }
                                    GradientStop { position: 1.0; color: "transparent" }
                                }
                                PathMove { x: 33; y: 33 }
                                PathAngleArc {
                                    centerX: 33; centerY: 33
                                    radiusX: 31.5; radiusY: 31.5
                                    startAngle: 24
                                    sweepAngle: 52
                                    moveToStart: false
                                }
                                PathLine { x: 33; y: 33 }
                            }
                        }

                        // Center spindle cutout + high-contrast ring (accents while jogging)
                        Rectangle {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            radius: 7
                            color: Qt.alpha(Config.backgroundColor, 0.94)
                            border.width: 2
                            border.color: vinylShell.jogActive ? Config.accentColor : Config.textColor
                            antialiasing: true

                            Behavior on border.color {
                                ColorAnimation { duration: Config.animDurationShort }
                            }
                        }

                        // Outer circular precision rim
                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            color: "transparent"
                            border.width: vinylShell.jogActive ? 1.5 : 1
                            border.color: {
                                if (vinylShell.jogActive)
                                    return Config.accentColor;
                                if (vinylMouse.containsMouse && (MprisService.canSeek || root.canRaisePlayer))
                                    return root.hairlineStrong;
                                return Qt.alpha(Config.textColor, 0.24);
                            }
                            antialiasing: true

                            Behavior on border.color {
                                ColorAnimation { duration: Config.animDurationShort }
                            }
                        }

                        // Interactive Jog-Wheel & Click-to-Raise Gesture Handler
                        MouseArea {
                            id: vinylMouse
                            anchors.fill: parent
                            enabled: MprisService.canSeek || root.canRaisePlayer
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: {
                                if (vinylShell.isJogging || (vinylShell.isPressed && MprisService.canSeek))
                                    return Qt.ClosedHandCursor;
                                if (MprisService.canSeek)
                                    return Qt.OpenHandCursor;
                                if (root.canRaisePlayer)
                                    return Qt.PointingHandCursor;
                                return Qt.ArrowCursor;
                            }

                            property real prevAngle: 0
                            property real prevX: 0
                            property real prevY: 0
                            property real totalDragPx: 0

                            onPressed: function(mouse) {
                                wheelEndTimer.stop();
                                vinylShell.isWheelJogging = false;
                                vinylShell.isPressed = true;
                                vinylShell.syncPlatterSpin();

                                const cx = width / 2;
                                const cy = height / 2;
                                prevAngle = Math.atan2(mouse.y - cy, mouse.x - cx);
                                prevX = mouse.x;
                                prevY = mouse.y;
                                totalDragPx = 0;

                                if (MprisService.canSeek) {
                                    vinylShell.jogStartSeconds = scrubber.visualProgress * MprisService.length;
                                    vinylShell.jogDeltaSeconds = 0;
                                    scrubber.scrubProgress = scrubber.visualProgress;
                                }
                            }

                            onPositionChanged: function(mouse) {
                                if (!pressed || !MprisService.canSeek || MprisService.length <= 0)
                                    return;

                                const cx = width / 2;
                                const cy = height / 2;
                                const dx = mouse.x - prevX;
                                const dy = mouse.y - prevY;
                                totalDragPx += Math.hypot(dx, dy);

                                const rx = mouse.x - cx;
                                const ry = mouse.y - cy;
                                const dist = Math.hypot(rx, ry);
                                const angle = Math.atan2(ry, rx);

                                let deltaDeg = 0;
                                if (dist >= 7) {
                                    let dRad = angle - prevAngle;
                                    if (dRad > Math.PI)
                                        dRad -= Math.PI * 2;
                                    else if (dRad < -Math.PI)
                                        dRad += Math.PI * 2;
                                    deltaDeg = dRad * (180.0 / Math.PI);
                                } else {
                                    // Smooth horizontal fallback if dragging right across the center spindle
                                    deltaDeg = dx * 2.4;
                                }

                                prevAngle = angle;
                                prevX = mouse.x;
                                prevY = mouse.y;

                                if (!vinylShell.isJogging && totalDragPx >= 4) {
                                    vinylShell.isJogging = true;
                                    scrubber.isScrubbing = true;
                                }

                                if (vinylShell.isJogging && Math.abs(deltaDeg) > 0.01) {
                                    // Guard against extreme single-event jumps
                                    const clampedDeg = Math.max(-90, Math.min(90, deltaDeg));
                                    vinylShell.applyJogDegrees(clampedDeg);
                                }
                            }

                            onReleased: {
                                const wasJogging = vinylShell.isJogging;
                                const wasDirty = vinylShell.jogSeekDirty;

                                jogSeekTimer.stop();
                                vinylShell.isPressed = false;
                                vinylShell.isJogging = false;
                                vinylShell.jogSeekDirty = false;
                                vinylShell.jogDeltaSeconds = 0;

                                if (wasJogging) {
                                    scrubber.isScrubbing = false;
                                    if (wasDirty)
                                        root.commitSeek(scrubber.scrubProgress);
                                } else if (root.canRaisePlayer) {
                                    if (MprisService.activePlayer?.canRaise && typeof MprisService.activePlayer.raise === "function")
                                        MprisService.activePlayer.raise();
                                }

                                vinylShell.syncPlatterSpin();
                            }

                            onCanceled: {
                                vinylShell.cancelJog();
                                scrubber.isScrubbing = false;
                                scrubber.syncProgress();
                            }

                            onWheel: function(wheel) {
                                if (!MprisService.canSeek || MprisService.length <= 0 || wheel.angleDelta.y === 0)
                                    return;
                                if (!vinylShell.isWheelJogging) {
                                    vinylShell.isWheelJogging = true;
                                    vinylShell.syncPlatterSpin();
                                    scrubber.isScrubbing = true;
                                    scrubber.scrubProgress = scrubber.visualProgress;
                                    vinylShell.jogStartSeconds = scrubber.visualProgress * MprisService.length;
                                    vinylShell.jogDeltaSeconds = 0;
                                }
                                // Each notch rotates platter ±24° and nudges track smoothly
                                const notch = wheel.angleDelta.y / 120.0;
                                const targetSec = notch * 5.0;
                                const deg = (targetSec / vinylShell.secondsPerRev) * 360.0;
                                vinylShell.applyJogDegrees(Math.max(-60, Math.min(60, deg)));
                                wheelEndTimer.restart();
                                wheel.accepted = true;
                            }
                        }
                    }

                    // Track Metadata & TE Hardware Telemetry Column
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 3

                        // Line 1: Micro-LED + Status / Jog Telemetry (left) + Translucent Source Tag (right)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 7

                            // Teenage Engineering hardware micro-LED
                            Rectangle {
                                Layout.preferredWidth: 5
                                Layout.preferredHeight: 5
                                Layout.alignment: Qt.AlignVCenter
                                radius: 2.5
                                color: (vinylShell.jogActive || MprisService.isPlaying)
                                    ? Config.accentColor
                                    : Qt.alpha(Config.textColor, 0.25)

                                Behavior on color {
                                    ColorAnimation { duration: Config.animDurationShort }
                                }
                            }

                            Text {
                                textFormat: Text.PlainText
                                text: {
                                    if (vinylShell.jogActive)
                                        return "JOG " + root.formatSignedDelta(vinylShell.jogDeltaSeconds);
                                    return MprisService.isPlaying ? "PLAYING" : "PAUSED";
                                }
                                font.family: root.monoFont
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                font.letterSpacing: 1.4
                                color: (vinylShell.jogActive || MprisService.isPlaying)
                                    ? Config.accentColor
                                    : Qt.alpha(Config.subtextColor, 0.78)
                                Layout.alignment: Qt.AlignVCenter

                                Behavior on color {
                                    ColorAnimation { duration: Config.animDurationShort }
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                            }

                            // Translucent hardware source selector badge
                            Rectangle {
                                id: sourcePill
                                readonly property bool canSwitch: MprisService.orderedPlayersCount > 1

                                Layout.preferredHeight: 22
                                Layout.preferredWidth: Math.min(136, sourcePillRow.implicitWidth + 14)
                                Layout.alignment: Qt.AlignVCenter
                                radius: 3
                                color: (canSwitch && (sourcePillMouse.containsMouse || root.sourceDropdownOpen))
                                    ? root.keycapBgHover
                                    : root.keycapBg
                                border.width: 1
                                border.color: (canSwitch && root.sourceDropdownOpen)
                                    ? Qt.alpha(Config.accentColor, 0.55)
                                    : ((canSwitch && sourcePillMouse.containsMouse)
                                        ? root.hairlineStrong
                                        : root.keycapBorder)

                                Behavior on border.color {
                                    ColorAnimation { duration: Config.animDurationShort }
                                }

                                Behavior on color {
                                    ColorAnimation { duration: Config.animDurationShort }
                                }

                                RowLayout {
                                    id: sourcePillRow
                                    anchors.fill: parent
                                    anchors.leftMargin: 7
                                    anchors.rightMargin: 7
                                    spacing: 4

                                    Text {
                                        textFormat: Text.PlainText
                                        Layout.fillWidth: true
                                        text: MprisService.playerIdentity || "Media"
                                        font.family: root.monoFont
                                        font.pixelSize: 11
                                        font.letterSpacing: 0.3
                                        color: (sourcePill.canSwitch && root.sourceDropdownOpen)
                                            ? Config.accentColor
                                            : Qt.alpha(Config.subtextColor, 0.88)
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        visible: sourcePill.canSwitch
                                        text: root.sourceDropdownOpen ? "▴" : "▾"
                                        font.family: root.monoFont
                                        font.pixelSize: 10
                                        color: root.sourceDropdownOpen ? Config.accentColor : Config.mutedColor
                                    }
                                }

                                MouseArea {
                                    id: sourcePillMouse
                                    anchors.fill: parent
                                    enabled: sourcePill.canSwitch
                                    hoverEnabled: sourcePill.canSwitch
                                    cursorShape: sourcePill.canSwitch ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: root.sourceDropdownOpen = !root.sourceDropdownOpen
                                }
                            }
                        }

                        // Line 2: Track title
                        Text {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            text: MprisService.title
                            color: Config.textColor
                            font.family: Config.font
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        // Line 3: Artist · Album
                        Text {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            text: MprisService.album !== ""
                                ? (MprisService.artist + " · " + MprisService.album)
                                : MprisService.artist
                            color: Qt.alpha(Config.subtextColor, 0.72)
                            font.family: Config.font
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                }

                // =============================================================
                // 2. FULL-WIDTH SEGMENTED TICK-BAR SCRUBBER (OPTIMIZED)
                //    Preserves exact segmented-tick visual; zero per-tick
                //    Behavior animations & discrete integer index updates.
                // =============================================================
                Item {
                    id: scrubber
                    Layout.fillWidth: true
                    Layout.topMargin: 14
                    Layout.preferredHeight: 24

                    property real visualProgress: MprisService.progress
                    property bool isScrubbing: false
                    property real scrubProgress: 0

                    readonly property real clampedProgress: clamped(visualProgress)
                    readonly property real needleCenterX: Math.max(
                        1.5,
                        Math.min(width - 1.5, width * clampedProgress)
                    )
                    readonly property int tickCount: Math.max(24, Math.floor((width + 5) / 7.4))
                    readonly property int activeTickIndex: MprisService.hasProgress
                        ? Math.round(clampedProgress * (tickCount - 1))
                        : -1
                    readonly property int hoverTickIndex: (MprisService.canSeek && seekArea.containsMouse && !isScrubbing)
                        ? Math.round(clamped(seekArea.mouseX / Math.max(1, width)) * (tickCount - 1))
                        : -1

                    readonly property color elapsedTickColor: MprisService.isPlaying
                        ? Config.accentColor
                        : Qt.alpha(Config.accentColor, 0.85)
                    readonly property color previewTickColor: Qt.alpha(Config.textColor, 0.40)
                    readonly property color idleTickColor: Qt.alpha(Config.textColor, 0.24)

                    function clamped(value) {
                        return Math.max(0, Math.min(1, value));
                    }

                    function syncProgress() {
                        if (isScrubbing)
                            return;
                        const incoming = clamped(MprisService.progress);
                        if (Date.now() < root._seekHoldUntilMs && root._lastCommittedProgress >= 0) {
                            // Ignore stale pre-seek ticks until player catches up
                            if (Math.abs(incoming - root._lastCommittedProgress) > 0.03)
                                return;
                            root._seekHoldUntilMs = 0;
                        }
                        visualProgress = incoming;
                    }

                    Behavior on visualProgress {
                        enabled: !scrubber.isScrubbing && root._progressRegistered
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }

                    Connections {
                        target: MprisService
                        function onProgressChanged() {
                            scrubber.syncProgress();
                        }
                    }

                    // Evenly distributed vertical ruler ticks (zero per-tick animations)
                    Repeater {
                        model: scrubber.tickCount

                        Rectangle {
                            required property int index

                            readonly property real tickRatio: (scrubber.tickCount > 1)
                                ? (index / (scrubber.tickCount - 1))
                                : 0

                            x: Math.round(tickRatio * Math.max(0, scrubber.width - width))
                            anchors.verticalCenter: parent.verticalCenter
                            width: 2
                            height: 10
                            radius: 1
                            visible: !(MprisService.hasProgress && index === scrubber.activeTickIndex)
                            color: {
                                if (MprisService.hasProgress && index < scrubber.activeTickIndex)
                                    return scrubber.elapsedTickColor;
                                if (scrubber.hoverTickIndex >= 0 && index <= scrubber.hoverTickIndex)
                                    return scrubber.previewTickColor;
                                return scrubber.idleTickColor;
                            }
                        }
                    }

                    // Tall crisp vertical playhead needle
                    Rectangle {
                        id: playheadNeedle

                        visible: MprisService.hasProgress
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(scrubber.width - width, scrubber.needleCenterX - (width / 2)))
                        width: 2.5
                        height: (seekArea.containsMouse || scrubber.isScrubbing) ? 26 : 24
                        radius: 1.25
                        color: Config.textColor

                        Behavior on height {
                            NumberAnimation {
                                duration: Config.animDurationShort
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    MouseArea {
                        id: seekArea
                        anchors.fill: parent
                        enabled: MprisService.canSeek
                        hoverEnabled: true
                        cursorShape: MprisService.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor

                        function progressFromX(mouseX) {
                            return scrubber.clamped(mouseX / Math.max(1, width));
                        }

                        onPressed: function(mouse) {
                            const p = progressFromX(mouse.x);
                            scrubber.isScrubbing = true;
                            vinylShell.syncPlatterSpin();
                            scrubber.scrubProgress = p;
                            scrubber.visualProgress = p;
                        }

                        onPositionChanged: function(mouse) {
                            if (pressed && scrubber.isScrubbing) {
                                const prev = scrubber.scrubProgress;
                                const p = progressFromX(mouse.x);
                                scrubber.scrubProgress = p;
                                scrubber.visualProgress = p;
                                // Couple turntable rotation visually while dragging the playhead
                                vinylRotor.rotation = (vinylRotor.rotation + (p - prev) * 540) % 360;
                            }
                        }

                        onReleased: function(mouse) {
                            if (scrubber.isScrubbing) {
                                const p = progressFromX(mouse.x);
                                scrubber.visualProgress = p;
                                scrubber.isScrubbing = false;
                                root.commitSeek(p);
                                vinylShell.syncPlatterSpin();
                            }
                        }

                        onCanceled: {
                            scrubber.isScrubbing = false;
                            scrubber.syncProgress();
                            vinylShell.syncPlatterSpin();
                        }
                    }
                }

                // =============================================================
                // 3. TEENAGE ENGINEERING TRANSLUCENT KEYCAP TRANSPORT + TIMES
                // =============================================================
                RowLayout {
                    id: transportRow
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    spacing: 6

                    // Left: Elapsed time (live scrub / jog preview)
                    Text {
                        textFormat: Text.PlainText
                        Layout.minimumWidth: 42
                        Layout.alignment: Qt.AlignVCenter
                        horizontalAlignment: Text.AlignLeft
                        text: scrubber.isScrubbing
                            ? MprisService.formatDuration(MprisService.length * scrubber.scrubProgress)
                            : MprisService.elapsedText
                        color: scrubber.isScrubbing
                            ? Config.accentColor
                            : Qt.alpha(Config.subtextColor, 0.78)
                        font.family: root.monoFont
                        font.pixelSize: 12

                        Behavior on color {
                            ColorAnimation { duration: Config.animDurationShort }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    // Center: OP-XY Translucent Hardware Keycaps (-10s, Prev, Play/Pause, Next, +10s)
                    RowLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 5

                        TransportKey {
                            visible: root.canQuickSkip
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 28
                            label: "-10s"
                            fontFamily: root.monoFont
                            fontSize: 11
                            letterSpacing: 0.3
                            textColor: Qt.alpha(Config.subtextColor, 0.90)
                            enabledState: root.canQuickSkip
                            onClicked: {
                                if (root.canQuickSkip)
                                    root.commitSeek(Math.max(0, (MprisService.position - 10) / MprisService.length));
                            }
                        }

                        TransportKey {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 28
                            label: "󰒮"
                            fontFamily: Config.font
                            fontSize: 13
                            enabledState: MprisService.canGoPrevious
                            onClicked: MprisService.previous()
                        }

                        // Primary OP-XY Play / Pause mechanical keycap (inverted polarity when active)
                        Rectangle {
                            id: playKey
                            Layout.preferredWidth: 46
                            Layout.preferredHeight: 28
                            radius: 4
                            clip: true
                            color: MprisService.isPlaying
                                ? Config.activeIndicatorBg
                                : (playMouse.pressed
                                    ? root.keycapBgPressed
                                    : (playMouse.containsMouse ? root.keycapBgHover : root.keycapBg))
                            border.width: 1
                            border.color: MprisService.isPlaying
                                ? Config.activeIndicatorBg
                                : (playMouse.containsMouse ? root.hairlineStrong : Qt.alpha(Config.textColor, 0.22))
                            enabled: MprisService.canControl
                            opacity: enabled ? 1.0 : 0.34
                            scale: playMouse.pressed && enabled ? 0.95 : 1.0

                            Behavior on color {
                                ColorAnimation { duration: Config.animDurationShort }
                            }

                            Behavior on border.color {
                                ColorAnimation { duration: Config.animDurationShort }
                            }

                            Behavior on scale {
                                NumberAnimation {
                                    duration: 80
                                    easing.type: Easing.OutCubic
                                }
                            }

                            // Subtle top translucent keycap edge glint when resting/paused
                            Rectangle {
                                visible: !MprisService.isPlaying
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    top: parent.top
                                    leftMargin: 3
                                    rightMargin: 3
                                    topMargin: 1
                                }
                                height: 1
                                color: root.keycapTopHighlight
                            }

                            Text {
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                text: MprisService.isPlaying ? "" : ""
                                font.family: Config.font
                                font.pixelSize: 12
                                color: MprisService.isPlaying ? Config.activeIndicatorFg : Config.textColor

                                Behavior on color {
                                    ColorAnimation { duration: Config.animDurationShort }
                                }
                            }

                            MouseArea {
                                id: playMouse
                                anchors.fill: parent
                                enabled: playKey.enabled
                                hoverEnabled: true
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: MprisService.playPause()
                            }
                        }

                        TransportKey {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 28
                            label: "󰒭"
                            fontFamily: Config.font
                            fontSize: 13
                            enabledState: MprisService.canGoNext
                            onClicked: MprisService.next()
                        }

                        TransportKey {
                            visible: root.canQuickSkip
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 28
                            label: "+10s"
                            fontFamily: root.monoFont
                            fontSize: 11
                            letterSpacing: 0.3
                            textColor: Qt.alpha(Config.subtextColor, 0.90)
                            enabledState: root.canQuickSkip
                            onClicked: {
                                if (root.canQuickSkip)
                                    root.commitSeek(Math.min(1, (MprisService.position + 10) / MprisService.length));
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    // Right: Remaining time (live scrub / jog preview)
                    Text {
                        textFormat: Text.PlainText
                        Layout.minimumWidth: 48
                        Layout.alignment: Qt.AlignVCenter
                        horizontalAlignment: Text.AlignRight
                        text: scrubber.isScrubbing
                            ? ("-" + MprisService.formatDuration(Math.max(0, MprisService.length * (1 - scrubber.scrubProgress))))
                            : MprisService.remainingText
                        color: scrubber.isScrubbing
                            ? Config.accentColor
                            : Qt.alpha(Config.subtextColor, 0.78)
                        font.family: root.monoFont
                        font.pixelSize: 12

                        Behavior on color {
                            ColorAnimation { duration: Config.animDurationShort }
                        }
                    }
                }
            }
        }

        // Lazy-loaded Translucent Hardware Source Switcher Drawer
        Loader {
            id: sourceDropdownLoader
            active: root.sourceDropdownOpen && MprisService.orderedPlayersCount > 1
            Layout.fillWidth: true
            Layout.topMargin: active ? 10 : 0
            Layout.preferredHeight: (item as Item)?.implicitHeight ?? 0

            sourceComponent: Rectangle {
                id: sourceDropdownPanel
                readonly property real listImplicitHeight: sourceListColumn.implicitHeight

                implicitHeight: sourceListColumn.implicitHeight + 8
                radius: 4
                color: Qt.alpha(Config.surface0Color, 0.56)
                border.width: 1
                border.color: root.hairline

                Column {
                    id: sourceListColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 4
                    spacing: 2

                    Repeater {
                        model: ScriptModel {
                            values: MprisService.orderedPlayers
                        }

                        Rectangle {
                            id: sourceItem
                            required property var modelData

                            readonly property string key: MprisService.playerKey(modelData)
                            readonly property string displayName: MprisService.playerDisplayName(modelData)
                            readonly property bool active: MprisService.activePlayerKey === key
                            readonly property bool playing: modelData?.isPlaying ?? false

                            width: sourceListColumn.width
                            height: 26
                            radius: 3
                            color: active
                                ? Config.activeRowTint
                                : (itemMouse.containsMouse ? Qt.alpha(Config.textColor, 0.06) : "transparent")

                            Behavior on color {
                                ColorAnimation { duration: Config.animDurationShort }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 7

                                Rectangle {
                                    implicitWidth: 5
                                    implicitHeight: 5
                                    radius: 2.5
                                    color: sourceItem.playing
                                        ? Config.accentColor
                                        : Qt.alpha(Config.mutedColor, 0.40)
                                }

                                Text {
                                    textFormat: Text.PlainText
                                    Layout.fillWidth: true
                                    text: sourceItem.displayName
                                    font.family: Config.font
                                    font.pixelSize: 12
                                    font.weight: sourceItem.active ? Font.DemiBold : Font.Normal
                                    color: sourceItem.active ? Config.textColor : Config.subtextColor
                                    elide: Text.ElideRight
                                }

                                Text {
                                    textFormat: Text.PlainText
                                    visible: sourceItem.playing || sourceItem.active
                                    text: sourceItem.playing ? "PLAY" : "ACTIVE"
                                    font.family: root.monoFont
                                    font.pixelSize: 10
                                    font.weight: sourceItem.active ? Font.DemiBold : Font.Medium
                                    font.letterSpacing: 0.9
                                    color: sourceItem.active ? Config.accentColor : Config.mutedColor
                                }
                            }

                            MouseArea {
                                id: itemMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    MprisService.setActivePlayer(sourceItem.modelData);
                                    root.sourceDropdownOpen = false;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Teenage Engineering OP-XY Translucent Sculpted Keycap
    component TransportKey: Rectangle {
        id: keyBtn

        property string label: ""
        property string fontFamily: Config.font
        property int fontSize: 12
        property real letterSpacing: 0
        property color textColor: Config.textColor
        property bool enabledState: true
        signal clicked

        radius: 4
        color: keyMouse.pressed && enabledState
            ? root.keycapBgPressed
            : (keyMouse.containsMouse && enabledState ? root.keycapBgHover : root.keycapBg)
        border.width: 1
        border.color: keyMouse.containsMouse && enabledState
            ? root.hairlineStrong
            : root.keycapBorder
        opacity: enabledState ? 1.0 : 0.34
        scale: keyMouse.pressed && enabledState ? 0.95 : 1.0

        Behavior on color {
            ColorAnimation { duration: Config.animDurationShort }
        }

        Behavior on border.color {
            ColorAnimation { duration: Config.animDurationShort }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 80
                easing.type: Easing.OutCubic
            }
        }

        // Subtle milled-keycap top inner specular highlight
        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                leftMargin: 3
                rightMargin: 3
                topMargin: 1
            }
            height: 1
            color: root.keycapTopHighlight
        }

        Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: keyBtn.label
            font.family: keyBtn.fontFamily
            font.pixelSize: keyBtn.fontSize
            font.letterSpacing: keyBtn.letterSpacing
            color: keyMouse.containsMouse && keyBtn.enabledState ? Config.textColor : keyBtn.textColor

            Behavior on color {
                ColorAnimation { duration: Config.animDurationShort }
            }
        }

        MouseArea {
            id: keyMouse
            anchors.fill: parent
            enabled: keyBtn.enabledState
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: keyBtn.clicked()
        }
    }
}
