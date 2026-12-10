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
                duration: Config.animDuration
                easing.type: Easing.OutQuad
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

        width: 420
        height: dialogContent.implicitHeight + 40

        radius: Config.radiusLarge
        color: Config.backgroundTransparentColor
        border.width: 1
        border.color: root.recentFailure ? Config.errorColor : Qt.alpha(Config.textColor, 0.20)
        clip: true

        focus: true
        Keys.onEscapePressed: root.cancelAuth()

        scale: root.visible ? 1.0 : 0.94
        opacity: root.visible ? 1.0 : 0.0

        Behavior on height {
            NumberAnimation {
                duration: Config.animDuration
                easing.type: Easing.OutQuad
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 280
                easing.type: Easing.OutQuint
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Config.animDuration
                easing.type: Easing.OutQuint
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
                margins: 20
            }
            spacing: 14

            // ── Swiss-Grid Header ────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Item {
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    Layout.alignment: Qt.AlignVCenter

                    Text {
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        visible: !root.isVerifying
                        text: "󰌾"
                        font.family: Config.font
                        font.pixelSize: 16
                        color: root.recentFailure ? Config.errorColor : Config.textColor

                        Behavior on color {
                            ColorAnimation { duration: Config.animDuration }
                        }
                    }

                    Spinner {
                        anchors.centerIn: parent
                        running: root.isVerifying
                        size: 16
                        color: Config.activeIndicatorBg
                    }
                }

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: "Authentication"
                    font.family: Config.font
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Config.textColor
                    elide: Text.ElideRight
                }

                Text {
                    textFormat: Text.PlainText
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.currentUser !== ""
                    text: root.currentUser
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Config.mutedColor
                }

                Rectangle {
                    visible: root.actionId !== ""
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: detailsLabel.implicitWidth + 14
                    implicitHeight: 24
                    radius: 4
                    color: detailsMouse.containsMouse || root.detailsExpanded
                        ? Qt.alpha(Config.textColor, 0.08)
                        : "transparent"
                    border.width: 1
                    border.color: root.detailsExpanded
                        ? Qt.alpha(Config.textColor, 0.22)
                        : Qt.alpha(Config.textColor, 0.12)

                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }

                    Behavior on border.color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }

                    Text {
                        id: detailsLabel
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: root.detailsExpanded ? "Details ▴" : "Details ▾"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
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

            // ── Collapsible Action ID Readout ────────────────────────
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: (root.detailsExpanded && root.actionId !== "")
                    ? detailsContent.implicitHeight
                    : 0
                visible: height > 0 || (root.detailsExpanded && root.actionId !== "")
                clip: true

                Behavior on Layout.preferredHeight {
                    NumberAnimation {
                        duration: Config.animDuration
                        easing.type: Easing.OutQuad
                    }
                }

                ColumnLayout {
                    id: detailsContent
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                    }
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Qt.alpha(Config.textColor, 0.10)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            textFormat: Text.PlainText
                            text: "ACTION"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: Config.mutedColor
                            Layout.alignment: Qt.AlignTop
                        }

                        Text {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            text: root.actionId
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            color: Config.subtextColor
                            wrapMode: Text.WrapAnywhere
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Qt.alpha(Config.textColor, 0.10)
                    }
                }
            }

            // ── Message ──────────────────────────────────────────────
            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: root.flow ? (root.flow.message ?? "") : ""
                font.family: Config.font
                font.pixelSize: 13
                color: Config.subtextColor
                wrapMode: Text.WordWrap
                visible: text !== ""
            }

            // ── Inline Reactive Status Banner ────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: statusBannerText.implicitHeight + 16
                visible: root.hasStatusBanner
                radius: 4
                color: root.statusIsError
                    ? Qt.alpha(Config.errorColor, 0.14)
                    : Config.activeRowTint
                border.width: 1
                border.color: root.statusIsError
                    ? Qt.alpha(Config.errorColor, 0.30)
                    : Qt.alpha(Config.textColor, 0.10)

                Behavior on color {
                    ColorAnimation { duration: Config.animDurationShort }
                }

                Text {
                    id: statusBannerText
                    textFormat: Text.PlainText
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 10
                        rightMargin: 10
                    }
                    text: root.statusText
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: root.statusIsError ? Config.errorColor : Config.textColor
                    wrapMode: Text.WordWrap
                }
            }

            // ── Verifying State ──────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                visible: root.isVerifying
                radius: 4
                color: Config.activeRowTint
                border.width: 1
                border.color: Qt.alpha(Config.textColor, 0.10)

                RowLayout {
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 10

                    Spinner {
                        running: root.isVerifying
                        size: 14
                        color: Config.activeIndicatorBg
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: "Verifying…"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                        color: Config.subtextColor
                    }
                }
            }

            // ── Interactive Password Field ───────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: !!(root.flow?.isResponseRequired)

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: (root.flow && root.flow.inputPrompt) ? root.flow.inputPrompt : "Password"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Config.mutedColor
                    elide: Text.ElideRight
                }

                Rectangle {
                    id: inputContainer

                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: 4
                    color: Qt.alpha(Config.backgroundColor, 0.35)
                    border.width: 1
                    border.color: root.recentFailure
                        ? Config.errorColor
                        : (passwordInput.activeFocus
                            ? Qt.alpha(Config.activeIndicatorBg, 0.65)
                            : Qt.alpha(Config.textColor, 0.14))

                    Behavior on border.color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 12
                            rightMargin: 6
                        }
                        spacing: 4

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
                                font.pixelSize: 13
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
                                font.pixelSize: 13
                                color: Qt.alpha(Config.mutedColor, 0.50)
                                visible: passwordInput.text === ""
                                elide: Text.ElideRight
                            }
                        }

                        // Clear button
                        Rectangle {
                            visible: root.password.length > 0
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            Layout.alignment: Qt.AlignVCenter
                            radius: 4
                            color: clearMouse.containsMouse ? Qt.alpha(Config.textColor, 0.10) : "transparent"

                            Behavior on color {
                                ColorAnimation { duration: Config.animDurationShort }
                            }

                            Text {
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                text: "×"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 14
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
                            Layout.preferredWidth: 26
                            Layout.preferredHeight: 26
                            Layout.alignment: Qt.AlignVCenter
                            radius: 4
                            color: revealMouse.containsMouse ? Qt.alpha(Config.textColor, 0.10) : "transparent"

                            Behavior on color {
                                ColorAnimation { duration: Config.animDurationShort }
                            }

                            Text {
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                text: root.showPassword ? "󰈈" : "󰈉"
                                font.family: Config.font
                                font.pixelSize: 14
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
                Layout.topMargin: 2
                color: Qt.alpha(Config.textColor, 0.10)
            }

            // ── Tactile Action Bar ───────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item {
                    Layout.fillWidth: true
                }

                // Cancel button
                Rectangle {
                    Layout.preferredWidth: Math.max(92, cancelLabel.implicitWidth + 28)
                    Layout.preferredHeight: 36
                    radius: 4
                    color: cancelMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"
                    border.width: 1
                    border.color: Qt.alpha(Config.textColor, 0.14)

                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }

                    scale: cancelMouse.pressed ? 0.98 : 1.0
                    Behavior on scale {
                        NumberAnimation { duration: 80 }
                    }

                    Text {
                        id: cancelLabel
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: "Cancel"
                        font.family: Config.font
                        font.pixelSize: 12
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
                    Layout.preferredWidth: Math.max(122, authLabel.implicitWidth + 28)
                    Layout.preferredHeight: 36
                    radius: 4
                    color: authMouse.containsMouse && root.canSubmit
                        ? Qt.lighter(Config.activeIndicatorBg, 1.08)
                        : Config.activeIndicatorBg
                    border.width: 1
                    border.color: Config.activeIndicatorBg
                    opacity: root.canSubmit ? 1.0 : 0.45

                    Behavior on color {
                        ColorAnimation { duration: Config.animDurationShort }
                    }

                    Behavior on opacity {
                        NumberAnimation { duration: Config.animDurationShort }
                    }

                    scale: authMouse.pressed && root.canSubmit ? 0.98 : 1.0
                    Behavior on scale {
                        NumberAnimation { duration: 80 }
                    }

                    Text {
                        id: authLabel
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: root.isVerifying ? "Verifying…" : "Authenticate"
                        font.family: Config.font
                        font.pixelSize: 12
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
