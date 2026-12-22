pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../components/"
import qs.config
import qs.services

PanelWindow {
    id: root

    visible: PolkitService.isActive

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    WlrLayershell.namespace: "qs_polkit"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    BackgroundEffect.blurRegion: root.visible ? polkitBlurRegion : null
    Region {
        id: polkitBlurRegion
        x: dialogCard.x
        y: dialogCard.y
        width: dialogCard.width
        height: dialogCard.height
        radius: dialogCard.radius
    }

    color: "transparent"

    // =========================================================================
    // STATE
    // =========================================================================

    readonly property var flow: PolkitService.flow
    readonly property string currentUser: Quickshell.env("USER") || ""
    readonly property string actionId: root.flow ? (root.flow.actionId ?? "") : ""
    readonly property string supplementaryText: root.flow ? (root.flow.supplementaryMessage ?? "") : ""
    readonly property bool isVerifying: !!(root.flow && !root.flow.isResponseRequired && !root.flow.isCompleted)
    readonly property bool canSubmit: !!(root.flow?.isResponseRequired && root.password !== "")

    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property color hairline: Qt.alpha(Config.textColor, 0.10)

    property string password: ""
    property bool showPassword: false
    property bool detailsExpanded: false
    property bool recentFailure: false
    property string authError: ""

    readonly property bool hasStatusBanner: supplementaryText !== "" || authError !== ""
    readonly property bool statusIsError: supplementaryText !== ""
        ? !!(root.flow && root.flow.supplementaryIsError)
        : authError !== ""
    readonly property string statusText: supplementaryText !== "" ? supplementaryText : authError

    // Shake animation state
    property real shakeOffset: 0

    // =========================================================================
    // FLOW WATCHERS
    // =========================================================================

    Connections {
        target: root.flow ?? null
        enabled: root.flow !== null

        function onFailedChanged() {
            if (root.flow && root.flow.failed) {
                root.password = "";
                root.showPassword = false;
                root.recentFailure = true;
                root.authError = "Authentication failed. Please try again.";
                failureTimer.restart();
                shakeAnim.restart();
                if (root.visible && root.flow?.isResponseRequired)
                    Qt.callLater(passwordInput.forceActiveFocus);
            }
        }

        function onInputPromptChanged() {
            root.resetResponse();
        }

        function onIsResponseRequiredChanged() {
            root.resetResponse();
        }
    }

    onFlowChanged: {
        detailsExpanded = false;
        recentFailure = false;
        authError = "";
        failureTimer.stop();
        resetResponse();
    }

    onWindowConnected: resetResponse()

    onVisibleChanged: {
        if (!visible) {
            detailsExpanded = false;
            recentFailure = false;
            authError = "";
            failureTimer.stop();
        }
        resetResponse();
    }

    function resetResponse() {
        password = "";
        showPassword = false;
        if (!visible)
            return;
        if (flow?.isResponseRequired)
            Qt.callLater(passwordInput.forceActiveFocus);
        else
            Qt.callLater(dialogCard.forceActiveFocus);
    }

    function submitPassword() {
        if (!canSubmit)
            return;
        const response = password;
        password = "";
        showPassword = false;
        authError = "";
        recentFailure = false;
        failureTimer.stop();
        flow.submit(response);
    }

    function cancelAuth() {
        if (flow)
            flow.cancelAuthenticationRequest();
    }

    Timer {
        id: failureTimer
        interval: 1400
        onTriggered: root.recentFailure = false
    }

    // Damped horizontal shake animation on auth failure
    SequentialAnimation {
        id: shakeAnim

        NumberAnimation {
            target: root
            property: "shakeOffset"
            to: -12
            duration: 50
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "shakeOffset"
            to: 12
            duration: 50
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "shakeOffset"
            to: -8
            duration: 50
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "shakeOffset"
            to: 8
            duration: 50
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "shakeOffset"
            to: 0
            duration: 60
            easing.type: Easing.OutQuad
        }
    }

    // =========================================================================
    // BACKDROP OVERLAY
    // =========================================================================

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Config.backgroundColor, 0.22)

        opacity: root.visible ? 1.0 : 0.0
        Behavior on opacity {
            NumberAnimation {
                duration: Config.animOpen
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.cancelAuth()
        }
    }

    // =========================================================================
    // DIALOG CARD
    // =========================================================================

    Rectangle {
        id: dialogCard

        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.shakeOffset

        width: 520
        height: dialogContent.implicitHeight + 56

        radius: Config.radiusLarge
        color: Config.backgroundTransparentColor
        border.width: 1
        border.color: root.recentFailure ? Config.errorColor : Qt.alpha(Config.textColor, 0.20)
        clip: true

        focus: true
        Keys.onEscapePressed: root.cancelAuth()

        scale: root.visible ? 1.0 : 0.96
        opacity: root.visible ? 1.0 : 0.0

        Behavior on height {
            NumberAnimation {
                duration: Config.animMorph
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Config.appleCurve
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Config.animOpen
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Config.appleCurve
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Config.animOpen - 40
                easing.type: Easing.OutCubic
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Config.animDuration
            }
        }

        // Prevent backdrop clicks from cancelling when clicking inside the card
        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            id: dialogContent

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 28
            }
            spacing: 18

            // ── Swiss-Grid Header ────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 14

                // Framed status/lock badge
                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    Layout.alignment: Qt.AlignVCenter
                    radius: 8
                    color: root.recentFailure
                        ? Qt.alpha(Config.errorColor, 0.14)
                        : Config.activeRowTint
                    border.width: 1
                    border.color: root.recentFailure
                        ? Qt.alpha(Config.errorColor, 0.35)
                        : Qt.alpha(Config.textColor, 0.14)

                    Behavior on color {
                        ColorAnimation { duration: Config.animDuration }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Config.animDuration }
                    }

                    Text {
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        visible: !root.isVerifying
                        text: "󰌾"
                        font.family: Config.font
                        font.pixelSize: 18
                        color: root.recentFailure ? Config.errorColor : Config.textColor

                        Behavior on color {
                            ColorAnimation { duration: Config.animDuration }
                        }
                    }

                    Spinner {
                        anchors.centerIn: parent
                        running: root.isVerifying
                        size: 18
                        color: Config.activeIndicatorBg
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 3

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: "Authentication Required"
                        font.family: Config.font
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                        color: Config.textColor
                        elide: Text.ElideRight
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        visible: root.currentUser !== ""
                        text: "USER · " + root.currentUser
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.letterSpacing: 0.6
                        color: Config.mutedColor
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    visible: root.actionId !== ""
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: detailsLabel.implicitWidth + 18
                    implicitHeight: 28
                    radius: 5
                    color: detailsMouse.containsMouse || root.detailsExpanded
                        ? Qt.alpha(Config.textColor, 0.08)
                        : "transparent"
                    border.width: 1
                    border.color: root.detailsExpanded
                        ? Qt.alpha(Config.textColor, 0.24)
                        : Qt.alpha(Config.textColor, 0.12)

                    scale: detailsMouse.pressed ? 0.97 : 1.0

                    Behavior on color {
                        ColorAnimation { duration: Config.animMicro }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Config.animMicro }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Config.animMicro; easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: detailsLabel
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: root.detailsExpanded ? "Details ▴" : "Details ▾"
                        font.family: root.monoFont
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: root.detailsExpanded ? Config.textColor : Config.mutedColor
                    }

                    MouseArea {
                        id: detailsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.detailsExpanded = !root.detailsExpanded
                    }
                }
            }

            // ── Header Hairline ──────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.hairline
            }

            // ── Collapsible Action ID Telemetry Readout ──────────────
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: (root.detailsExpanded && root.actionId !== "")
                    ? detailsCard.implicitHeight
                    : 0
                visible: height > 0 || (root.detailsExpanded && root.actionId !== "")
                clip: true

                Behavior on Layout.preferredHeight {
                    NumberAnimation {
                        duration: Config.animMorph
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Config.appleCurve
                    }
                }

                Rectangle {
                    id: detailsCard
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                    }
                    implicitHeight: detailsRow.implicitHeight + 20
                    radius: 6
                    color: Qt.alpha(Config.textColor, 0.04)
                    border.width: 1
                    border.color: root.hairline

                    RowLayout {
                        id: detailsRow
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: 12
                            rightMargin: 12
                        }
                        spacing: 12

                        Text {
                            textFormat: Text.PlainText
                            text: "ACTION"
                            font.family: root.monoFont
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.8
                            color: Config.mutedColor
                            Layout.alignment: Qt.AlignTop
                        }

                        Text {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            text: root.actionId
                            font.family: root.monoFont
                            font.pixelSize: 11
                            color: Config.subtextColor
                            wrapMode: Text.WrapAnywhere
                        }
                    }
                }
            }

            // ── Message ──────────────────────────────────────────────
            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: root.flow ? (root.flow.message ?? "") : ""
                font.family: Config.font
                font.pixelSize: 14
                lineHeight: 1.35
                color: Config.textColor
                wrapMode: Text.WordWrap
                visible: text !== ""
            }

            // ── Inline Reactive Status Banner ────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: statusBannerRow.implicitHeight + 20
                visible: root.hasStatusBanner
                radius: 6
                color: root.statusIsError
                    ? Qt.alpha(Config.errorColor, 0.14)
                    : Config.activeRowTint
                border.width: 1
                border.color: root.statusIsError
                    ? Qt.alpha(Config.errorColor, 0.32)
                    : Qt.alpha(Config.textColor, 0.12)

                Behavior on color {
                    ColorAnimation { duration: Config.animMicro }
                }

                RowLayout {
                    id: statusBannerRow
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 14
                        rightMargin: 14
                    }
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        Layout.alignment: Qt.AlignVCenter
                        radius: 3
                        color: root.statusIsError ? Config.errorColor : Config.accentColor
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: root.statusText
                        font.family: root.monoFont
                        font.pixelSize: 12
                        color: root.statusIsError ? Config.errorColor : Config.textColor
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // ── Verifying State ──────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                visible: root.isVerifying
                radius: 6
                color: Config.activeRowTint
                border.width: 1
                border.color: Qt.alpha(Config.textColor, 0.12)

                RowLayout {
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 14
                        rightMargin: 14
                    }
                    spacing: 12

                    Spinner {
                        running: root.isVerifying
                        size: 16
                        color: Config.activeIndicatorBg
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: "Verifying credentials…"
                        font.family: root.monoFont
                        font.pixelSize: 12
                        color: Config.subtextColor
                    }
                }
            }

            // ── Interactive Password Field ───────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                visible: !!(root.flow?.isResponseRequired)

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: ((root.flow && root.flow.inputPrompt) ? root.flow.inputPrompt : "Password").replace(/:?\s*$/, "").toUpperCase()
                    font.family: root.monoFont
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.0
                    color: Config.mutedColor
                    elide: Text.ElideRight
                }

                Rectangle {
                    id: inputContainer

                    Layout.fillWidth: true
                    Layout.preferredHeight: 46
                    radius: 6
                    color: Qt.alpha(Config.backgroundColor, 0.40)
                    border.width: 1
                    border.color: root.recentFailure
                        ? Config.errorColor
                        : (passwordInput.activeFocus
                            ? Qt.alpha(Config.activeIndicatorBg, 0.70)
                            : Qt.alpha(Config.textColor, 0.14))

                    Behavior on border.color {
                        ColorAnimation { duration: Config.animMicro }
                    }

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 14
                            rightMargin: 8
                        }
                        spacing: 6

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            TextInput {
                                id: passwordInput

                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter

                                text: root.password
                                onTextChanged: {
                                    root.password = text;
                                    if (text.length > 0) {
                                        if (root.authError !== "")
                                            root.authError = "";
                                        if (root.recentFailure) {
                                            root.recentFailure = false;
                                            failureTimer.stop();
                                        }
                                    }
                                }

                                echoMode: (root.flow?.responseVisible || root.showPassword)
                                    ? TextInput.Normal
                                    : TextInput.Password
                                font.family: Config.font
                                font.pixelSize: 14
                                color: Config.textColor
                                selectionColor: Config.activeIndicatorBg
                                selectedTextColor: Config.activeIndicatorFg
                                clip: true

                                Keys.onReturnPressed: root.submitPassword()
                                Keys.onEnterPressed: root.submitPassword()
                                Keys.onEscapePressed: root.cancelAuth()
                            }

                            Text {
                                textFormat: Text.PlainText
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                }
                                text: "Enter password…"
                                font.family: Config.font
                                font.pixelSize: 14
                                color: Qt.alpha(Config.mutedColor, 0.50)
                                visible: passwordInput.text === ""
                                elide: Text.ElideRight
                            }
                        }

                        // Clear button
                        Rectangle {
                            visible: root.password.length > 0
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            Layout.alignment: Qt.AlignVCenter
                            radius: 5
                            color: clearMouse.containsMouse ? Qt.alpha(Config.textColor, 0.10) : "transparent"

                            Behavior on color {
                                ColorAnimation { duration: Config.animMicro }
                            }

                            Text {
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                text: "×"
                                font.family: root.monoFont
                                font.pixelSize: 15
                                color: clearMouse.containsMouse ? Config.textColor : Config.mutedColor
                            }

                            MouseArea {
                                id: clearMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.password = "";
                                    passwordInput.forceActiveFocus();
                                }
                            }
                        }

                        // Password visibility toggle
                        Rectangle {
                            visible: !(root.flow?.responseVisible)
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            Layout.alignment: Qt.AlignVCenter
                            radius: 5
                            color: revealMouse.containsMouse ? Qt.alpha(Config.textColor, 0.10) : "transparent"

                            Behavior on color {
                                ColorAnimation { duration: Config.animMicro }
                            }

                            Text {
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                text: root.showPassword ? "󰈈" : "󰈉"
                                font.family: Config.font
                                font.pixelSize: 15
                                color: root.showPassword || revealMouse.containsMouse
                                    ? Config.textColor
                                    : Config.mutedColor
                            }

                            MouseArea {
                                id: revealMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.showPassword = !root.showPassword;
                                    passwordInput.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }

            // ── Action Bar Hairline ──────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.hairline
            }

            // ── Tactile Action Bar ───────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: "Enter submit · Esc cancel"
                    font.family: root.monoFont
                    font.pixelSize: 11
                    color: Config.mutedColor
                    elide: Text.ElideRight
                }

                // Cancel button
                Rectangle {
                    Layout.preferredWidth: Math.max(104, cancelLabel.implicitWidth + 32)
                    Layout.preferredHeight: 40
                    radius: 6
                    color: cancelMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"
                    border.width: 1
                    border.color: cancelMouse.containsMouse
                        ? Qt.alpha(Config.textColor, 0.24)
                        : Qt.alpha(Config.textColor, 0.14)

                    Behavior on color {
                        ColorAnimation { duration: Config.animMicro }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Config.animMicro }
                    }

                    scale: cancelMouse.pressed ? 0.97 : 1.0
                    Behavior on scale {
                        NumberAnimation { duration: Config.animMicro; easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: cancelLabel
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: "Cancel"
                        font.family: Config.font
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Config.textColor
                    }

                    MouseArea {
                        id: cancelMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.cancelAuth()
                    }
                }

                // Authenticate button (OP-XY inverted polarity)
                Rectangle {
                    Layout.preferredWidth: Math.max(144, authLabel.implicitWidth + 34)
                    Layout.preferredHeight: 40
                    radius: 6
                    color: authMouse.containsMouse && root.canSubmit
                        ? Qt.lighter(Config.activeIndicatorBg, 1.08)
                        : Config.activeIndicatorBg
                    border.width: 1
                    border.color: Config.activeIndicatorBg
                    opacity: root.canSubmit ? 1.0 : 0.45

                    Behavior on color {
                        ColorAnimation { duration: Config.animMicro }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: Config.animMicro }
                    }

                    scale: authMouse.pressed && root.canSubmit ? 0.97 : 1.0
                    Behavior on scale {
                        NumberAnimation { duration: Config.animMicro; easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: authLabel
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: root.isVerifying ? "Verifying…" : "Authenticate"
                        font.family: Config.font
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Config.activeIndicatorFg
                    }

                    MouseArea {
                        id: authMouse
                        enabled: root.canSubmit
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: root.canSubmit ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.submitPassword()
                    }
                }
            }
        }
    }
}
