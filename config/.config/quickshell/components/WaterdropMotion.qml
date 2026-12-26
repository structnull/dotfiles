pragma ComponentBehavior: Bound

import QtQuick
import qs.config

// =============================================================================
// WaterdropMotion
// Unified, reusable vsync-locked analytical waterdrop spring engine for all
// top-anchored bar popups and overlays.
//
// Single source of truth: tune timing/physics once in Config.qml (or override
// per-instance), bind card geometry to {width, height, y, radius, opacity},
// bind inner content to {contentOpacity, contentScale}, and connect
// onGeometryTick to sync Wayland input/blur regions once per frame.
// =============================================================================
QtObject {
    id: motion

    // =========================================================================
    // INPUT GEOMETRY & TUNING
    // =========================================================================

    property real targetWidth: 360
    property real targetHeight: 200
    property real targetRadius: Config.radiusLarge

    // Compact waterdrop seed dimensions (automatically clamped to target size)
    property real seedWidth: 88
    property real seedHeight: 24
    property real startY: -14
    property real endY: 10
    property real maxPillRadius: 44

    // Smoothly morph live size changes (e.g. page navigation / item count) while open
    property bool morphTargetEnabled: false
    property int morphDuration: Config.animMorph

    // Timing & harmonic spring parameters (globally driven by Config tokens)
    property int openDuration: Config.waterdropOpenDuration
    property int closeDuration: Config.waterdropCloseDuration
    property int handoffDuration: Config.waterdropHandoffDuration
    property real omegaY: Config.waterdropOmegaY
    property real zetaY: Config.waterdropZetaY
    property real omegaX: Config.waterdropOmegaX
    property real zetaX: Config.waterdropZetaX
    property real bloomLag: Config.waterdropBloomLag

    // Content staging: by default waits until the droplet blooms wide before fading
    // content in, and fades content out first on close (avoids clipped-content jank).
    property real contentRevealStart: 0.34
    property real contentRevealSpan: 0.28
    property real contentFadeOutStart: 0.58
    property real contentMinScale: 0.97

    // =========================================================================
    // INTERNAL STATE & SMOOTHED TARGET SIZE
    // =========================================================================

    property real progress: 0.0
    property bool isClosing: false
    property bool isHandoff: false
    property bool _regionDirty: false

    property real settledWidth: targetWidth
    property real settledHeight: targetHeight

    Behavior on settledWidth {
        enabled: motion.morphTargetEnabled && motion.progress > 0.5 && !motion.isClosing
        NumberAnimation {
            duration: motion.morphDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Config.appleCurve
        }
    }

    Behavior on settledHeight {
        enabled: motion.morphTargetEnabled && motion.progress > 0.5 && !motion.isClosing
        NumberAnimation {
            duration: motion.morphDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Config.appleCurve
        }
    }

    // =========================================================================
    // SIGNALS
    // =========================================================================

    signal closed
    signal geometryTick

    // =========================================================================
    // ANALYTICAL DAMPED HARMONIC SPRING MATH
    // =========================================================================

    function evalSpring(u: real, omega: real, zeta: real): real {
        if (u <= 0.0)
            return 0.0;
        if (u >= 1.0)
            return 1.0;
        const rootTerm = Math.sqrt(Math.max(0.0001, 1.0 - zeta * zeta));
        const wd = omega * rootTerm;
        const env = Math.exp(-zeta * omega * u);
        const val = 1.0 - env * (Math.cos(wd * u) + (zeta / rootTerm) * Math.sin(wd * u));
        // Eliminate tiny residual tail at u = 1 with C1 smoothness
        const tail = Math.exp(-zeta * omega) * (Math.cos(wd) + (zeta / rootTerm) * Math.sin(wd));
        return val + tail * u * u;
    }

    readonly property real _effSeedW: Math.min(seedWidth, Math.max(24, settledWidth * 0.38))
    readonly property real _effSeedH: Math.min(seedHeight, Math.max(18, settledHeight * 0.42))

    // Vertical drop & elongation (leads immediately from top edge)
    readonly property real dropCurveY: {
        if (isClosing)
            return Math.pow(Math.max(0.0, Math.min(1.0, progress)), 0.85);
        return evalSpring(progress, omegaY, zetaY);
    }

    // Horizontal liquid bloom (lags behind vertical pull -> teardrop -> card)
    readonly property real bloomCurveX: {
        if (isClosing)
            return Math.pow(Math.max(0.0, Math.min(1.0, progress)), 1.45);
        const lag = Math.max(0.0, Math.min(0.4, bloomLag));
        const shifted = Math.max(0.0, Math.min(1.0, (progress - lag) / Math.max(0.01, 1.0 - lag)));
        return evalSpring(shifted, omegaX, zetaX);
    }

    // =========================================================================
    // PUBLIC OUTPUT PROPERTIES (BIND DIRECTLY ON CARD + CONTENT)
    // =========================================================================

    readonly property bool settled: progress >= 0.999 && !isClosing
    readonly property bool active: progress > 0.001 || openAnim.running || closeAnim.running

    readonly property real width: Math.max(_effSeedW, _effSeedW + (settledWidth - _effSeedW) * bloomCurveX)
    readonly property real height: Math.max(_effSeedH, _effSeedH + (settledHeight - _effSeedH) * dropCurveY)
    readonly property real y: startY + (endY - startY) * dropCurveY

    readonly property real radius: {
        const pillR = Math.min(height * 0.5, maxPillRadius);
        const tR = Math.max(0.0, Math.min(1.0, bloomCurveX));
        return pillR + (targetRadius - pillR) * tR;
    }

    readonly property real opacity: {
        if (isClosing)
            return Math.max(0.0, Math.min(1.0, Math.pow(progress, 0.78)));
        return Math.max(0.0, Math.min(1.0, progress / 0.22));
    }

    readonly property real contentOpacity: {
        if (isClosing) {
            const span = Math.max(0.05, 1.0 - contentFadeOutStart);
            return Math.max(0.0, Math.min(1.0, (progress - contentFadeOutStart) / span));
        }
        const raw = Math.max(0.0, Math.min(1.0, (progress - contentRevealStart) / Math.max(0.05, contentRevealSpan)));
        return raw * raw * (3.0 - 2.0 * raw);
    }

    readonly property real contentScale: contentMinScale + (1.0 - contentMinScale) * contentOpacity
    readonly property real contentOffsetY: (1.0 - contentOpacity) * (isClosing ? -4.0 : -6.0)
    readonly property bool blurVisible: opacity > 0.05 && height > 18

    // Overshoot headroom (clamped cleanly to ~2-3% for crisp zeta ~0.78 popups)
    readonly property real overshootPadX: Math.ceil(Math.max(5, targetWidth * 0.025))
    readonly property real overshootPadY: Math.ceil(Math.max(12, Math.abs(endY) + targetHeight * 0.025))

    // =========================================================================
    // CONTROL API (INTERRUPTIBLE OPEN / CLOSE / RESET)
    // =========================================================================

    function open() {
        isClosing = false;
        isHandoff = false;
        closeAnim.stop();
        if (progress >= 0.999) {
            progress = 1.0;
            _scheduleTick();
            return;
        }
        openAnim.duration = Math.max(200, Math.round(openDuration * (1.0 - progress)));
        openAnim.restart();
    }

    function close(handoff: bool) {
        if (isClosing && !handoff && closeAnim.running)
            return;
        isClosing = true;
        isHandoff = !!handoff;
        openAnim.stop();
        if (progress <= 0.001) {
            progress = 0.0;
            isClosing = false;
            isHandoff = false;
            closed();
            return;
        }
        const baseDur = isHandoff ? handoffDuration : closeDuration;
        closeAnim.duration = Math.max(90, Math.round(baseDur * progress));
        closeAnim.restart();
    }

    function reset() {
        openAnim.stop();
        closeAnim.stop();
        progress = 0.0;
        isClosing = false;
        isHandoff = false;
    }

    // Coalesce region/blur notifications to at most once per frame
    function _scheduleTick() {
        if (_regionDirty)
            return;
        _regionDirty = true;
        Qt.callLater(() => {
            motion._regionDirty = false;
            motion.geometryTick();
        });
    }

    onProgressChanged: _scheduleTick()
    onSettledWidthChanged: _scheduleTick()
    onSettledHeightChanged: _scheduleTick()

    // =========================================================================
    // VSYNC-LOCKED ANIMATORS
    // =========================================================================

    property NumberAnimation openAnim: NumberAnimation {
        target: motion
        property: "progress"
        to: 1.0
        duration: motion.openDuration
        easing.type: Easing.Linear
    }

    property NumberAnimation closeAnim: NumberAnimation {
        target: motion
        property: "progress"
        to: 0.0
        duration: motion.closeDuration
        easing.type: Easing.InOutCubic
        onFinished: {
            if (!motion.isClosing)
                return;
            motion.isClosing = false;
            motion.isHandoff = false;
            motion.closed();
        }
    }
}
