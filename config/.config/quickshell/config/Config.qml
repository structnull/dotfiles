pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import qs.services

Singleton {
    id: root

    // Helper function to shorten the service call
    function getState(path, fallback) {
        return StateService.get(path, fallback);
    }

    // ========================================================================
    // PALETTE (driven by ThemeService / Matugen)
    // ========================================================================
    readonly property color backgroundColor: ThemeService.colors.background || "#0c1118"
    readonly property real backgroundOpacity: getState("opacity.background", 0.48)
    readonly property color backgroundTransparentColor: Qt.alpha(backgroundColor, backgroundOpacity)
    readonly property color surface0Color: ThemeService.colors.surfaceDim || "#121923"
    readonly property color surface1Color: ThemeService.colors.surfaceContainerLow || "#1a2430"
    readonly property color surface2Color: ThemeService.colors.surfaceContainer || "#273447"
    readonly property color surface3Color: ThemeService.colors.surfaceContainerHigh || "#33465e"

    readonly property color textColor: ThemeService.colors.onSurface || "#ffffff"
    readonly property color textReverseColor: ThemeService.colors.onPrimary || "#000000"
    readonly property color subtextColor: ThemeService.colors.onSurfaceVariant || "#d7dfeb"
    readonly property color subtextReverseColor: ThemeService.colors.outline || "#7b8798"

    readonly property color accentColor: ThemeService.colors.primary || "#7eb8e8"
    readonly property color successColor: "#7ee2a8"
    readonly property color warningColor: "#ffcc66"
    readonly property color errorColor: ThemeService.colors.error || "#ff5f57"

    readonly property color mutedColor: ThemeService.colors.onSurfaceVariant || "#c2c6d2"
    // Pure monochrome surface for inverted active indicators & lifted rows
    readonly property color activeIndicatorBg: textColor
    readonly property color activeIndicatorFg: backgroundColor
    readonly property color activeRowTint: Qt.alpha(textColor, 0.11)
    readonly property color greyBlueColor: ThemeService.colors.surfaceContainerLow || "#243141"
    readonly property color blueDarkColor: ThemeService.colors.surfaceDim || "#0d141d"

    // ========================================================================
    // GEOMETRY & LAYOUT
    // ========================================================================
    readonly property int barHeight: getState("bar.height", 32)
    readonly property bool barAutoHide: getState("bar.autoHide", true)

    readonly property int radiusSmall: getState("geometry.radiusSmall", 5)
    readonly property int radius: getState("geometry.radius", 10)
    readonly property int radiusLarge: getState("geometry.radiusLarge", 15)
    readonly property int spacing: getState("geometry.spacing", 8)
    readonly property int padding: getState("geometry.padding", 6)

    // ========================================================================
    // TYPOGRAPHY
    // ========================================================================
    readonly property string font: getState("typography.font", "Product Sans")

    readonly property int fontSizeSmall: getState("typography.sizeSmall", 12)
    readonly property int fontSizeNormal: getState("typography.sizeNormal", 14)
    readonly property int fontSizeLarge: getState("typography.sizeLarge", 16)
    readonly property int fontSizeIconSmall: getState("typography.iconSmall", 18)
    readonly property int fontSizeIcon: getState("typography.icon", 22)
    readonly property int fontSizeIconLarge: getState("typography.iconLarge", 28)

    // ========================================================================
    // ANIMATIONS (Apple Fluid Motion Tokens)
    // ========================================================================
    readonly property int animDurationShort: getState("animations.short", 100)
    readonly property int animDuration: getState("animations.normal", 200)
    readonly property int animDurationLong: getState("animations.long", 400)

    readonly property int animMicro: getState("animations.micro", 110)
    readonly property int animHandoff: getState("animations.handoff", 110)
    readonly property int animClose: getState("animations.close", 160)
    readonly property int animPage: getState("animations.page", 230)
    readonly property int animOpen: getState("animations.open", 260)
    readonly property int animMorph: getState("animations.morph", 260)
    readonly property var appleCurve: [0.22, 1.0, 0.36, 1.0, 1.0, 1.0]

    // Waterdrop Liquid Motion Tokens (shared by all bar popups & drop overlays)
    readonly property int waterdropOpenDuration: getState("animations.waterdrop.open", 400)
    readonly property int waterdropCloseDuration: getState("animations.waterdrop.close", 220)
    readonly property int waterdropHandoffDuration: getState("animations.waterdrop.handoff", 140)
    readonly property real waterdropOmegaY: getState("animations.waterdrop.omegaY", 10.4)
    readonly property real waterdropZetaY: getState("animations.waterdrop.zetaY", 0.78)
    readonly property real waterdropOmegaX: getState("animations.waterdrop.omegaX", 9.6)
    readonly property real waterdropZetaX: getState("animations.waterdrop.zetaX", 0.78)
    readonly property real waterdropBloomLag: getState("animations.waterdrop.bloomLag", 0.07)

    // Lush slower waterdrop cadence reserved for the headerless Drop Shelf
    readonly property int waterdropShelfOpenDuration: getState("animations.waterdrop.shelfOpen", 620)
    readonly property int waterdropShelfCloseDuration: getState("animations.waterdrop.shelfClose", 320)
    readonly property real waterdropShelfOmegaY: getState("animations.waterdrop.shelfOmegaY", 9.2)
    readonly property real waterdropShelfZetaY: getState("animations.waterdrop.shelfZetaY", 0.74)
    readonly property real waterdropShelfOmegaX: getState("animations.waterdrop.shelfOmegaX", 8.4)
    readonly property real waterdropShelfZetaX: getState("animations.waterdrop.shelfZetaX", 0.71)
    readonly property real waterdropShelfBloomLag: getState("animations.waterdrop.shelfBloomLag", 0.09)

    readonly property bool screenshotAnimations: getState("animations.screenshot", true)

    // ========================================================================
    // NOTIFICATIONS
    // ========================================================================
    readonly property int notifWidth: getState("notifications.width", 350)
    readonly property int notifImageSize: getState("notifications.imageSize", 40)
    readonly property int notifTimeout: getState("notifications.timeout", 5000)
    readonly property int notifSpacing: getState("notifications.spacing", 10)
}
