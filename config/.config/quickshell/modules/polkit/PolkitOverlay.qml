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
    // MATUGEN PALETTE & TYPOGRAPHY TOKENS
    // =========================================================================

    readonly property string monoFont: "JetBrainsMono Nerd Font"

    // Complementary Matugen accent for status indicator, target privilege & spinner
    readonly property color accentHighlight: ThemeService.colors.tertiary || Config.accentColor
    readonly property color primaryAccent: ThemeService.colors.primary || Config.accentColor
    readonly property color secondaryTextColor: Qt.alpha(Config.subtextColor, 0.82)
    readonly property color dimTextColor: Qt.alpha(Config.subtextColor, 0.48)
    readonly property color hairline: Qt.alpha(Config.textColor, 0.14)
    readonly property color statusColor: root.recentFailure ? Config.errorColor : root.accentHighlight

    // =========================================================================
    // POLKIT FLOW STATE
    // =========================================================================

    readonly property var flow: PolkitService.flow
    readonly property string currentUser: Quickshell.env("USER") || ""
    readonly property string actionId: root.flow ? (root.flow.actionId ?? "") : ""
    readonly property string rawMessage: root.flow ? (root.flow.message ?? "").trim() : ""
    readonly property string supplementaryText: root.flow ? (root.flow.supplementaryMessage ?? "").trim() : ""
    readonly property bool isVerifying: !!(root.flow && !root.flow.isResponseRequired && !root.flow.isCompleted)
    readonly property bool canSubmit: !!(root.flow?.isResponseRequired && root.password !== "" && !root.isVerifying)

    readonly property var identities: root.flow && root.flow.identities ? root.flow.identities : []
    readonly property bool canCycleIdentity: root.identities.length > 1
    readonly property string activeUserName: {
        const selected = root.flow ? root.flow.selectedIdentity : null;
        if (selected && selected.displayName)
            return selected.displayName;
        return root.currentUser || "user";
    }
    readonly property string selectedIdentityString: {
        const selected = root.flow ? root.flow.selectedIdentity : null;
        return selected && selected.string ? selected.string : "";
    }

    readonly property string promptLabel: {
        const raw = (root.flow && root.flow.inputPrompt) ? root.flow.inputPrompt : "password";
        const cleaned = raw.replace(/:?\s*$/, "").trim().toLowerCase();
        return cleaned !== "" ? cleaned : "password";
    }

    // Parse standard polkit exec messages:
    // e.g. "Authentication is needed to run `/bin/bash -c ...` as the super user"
    readonly property var parsedRequest: {
        const msg = root.rawMessage;
        if (!msg)
            return ({ structured: false, program: "", target: "", command: "", fallback: "" });

        const execMatch = msg.match(
            /^Authentication is (?:needed|required) to run\s+[`'"]?(.+?)[`'"]?\s+as\s+(?:the\s+)?(?:user\s+)?(.+?)\.?\s*$/i
        );
        if (execMatch) {
            const fullCmd = execMatch[1].trim();
            const rawTarget = execMatch[2].trim();
            const target = /^super\s*user$/i.test(rawTarget) ? "root" : rawTarget;

            const firstToken = fullCmd.split(/\s+/)[0] || "";
            const baseName = firstToken.split("/").pop() || firstToken || "process";

            return ({
                structured: true,
                program: baseName,
                target: target,
                command: fullCmd,
                fallback: msg
            });
        }

        return ({
            structured: false,
            program: "",
            target: "",
            command: "",
            fallback: msg
        });
    }

    readonly property bool hasCommand: root.parsedRequest.structured && root.parsedRequest.command !== ""
    readonly property string copyableText: root.hasCommand ? root.parsedRequest.command : root.actionId
    readonly property string copyButtonLabel: root.copiedRecently
        ? "copied"
        : (root.hasCommand ? "copy command" : "copy action")
    readonly property bool hasDetails: root.actionId !== "" || root.selectedIdentityString !== "" || (root.hasCommand && root.rawMessage !== "")

    property string password: ""
    property bool showPassword: false
    property bool detailsExpanded: false
    property bool recentFailure: false
    property bool copiedRecently: false
    property bool hasRequestedResponse: false
    property string authError: ""

    readonly property bool showInputSection: !!(root.flow?.isResponseRequired) || (root.isVerifying && root.hasRequestedResponse)
    readonly property bool hasStatusBanner: supplementaryText !== "" || authError !== ""
    readonly property bool statusIsError: supplementaryText !== ""
        ? !!(root.flow && root.flow.supplementaryIsError)
        : authError !== ""
    readonly property string statusText: supplementaryText !== "" ? supplementaryText : authError

    readonly property string topStatusLabel: {
        if (root.isVerifying)
            return "verifying";
        if (root.recentFailure)
            return "failed";
        return "waiting";
    }

    // Shake animation state
    property real shakeOffset: 0

    // =========================================================================
    // HELPERS
    // =========================================================================

    readonly property string headlineHtml: {
        const req = root.parsedRequest;
        const accent = root.accentHighlight.toString();
        if (req.structured) {
            return root.escapeHtml(req.program)
                + " wants to run as "
                + "<span style=\"color:" + accent + ";\">"
                + root.escapeHtml(req.target)
                + "</span>";
        }

        // Highlight "super user" or "root" if present in generic polkit messages
        const escaped = root.escapeHtml(req.fallback || "authentication is required to continue");
        return escaped.replace(
            /\b(super\s*user|root)\b/gi,
            "<span style=\"color:" + accent + ";\">$1</span>"
        );
    }

    function escapeHtml(str: string): string {
        return String(str)
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/"/g, "&quot;")
            .replace(/'/g, "&#39;");
    }

    function focusDefault() {
        if (!visible)
            return;
        if (flow?.isResponseRequired)
            Qt.callLater(passwordInput.forceActiveFocus);
        else
            Qt.callLater(dialogCard.forceActiveFocus);
    }

    function resetResponse() {
        password = "";
        showPassword = false;
        if (flow?.isResponseRequired)
            hasRequestedResponse = true;
        focusDefault();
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

    function toggleDetails() {
        if (!hasDetails)
            return;
        detailsExpanded = !detailsExpanded;
        focusDefault();
    }

    function copyCommand() {
        if (!copyableText)
            return;
        Quickshell.clipboardText = copyableText;
        copiedRecently = true;
        copiedTimer.restart();
        focusDefault();
    }

    function cycleIdentity() {
        if (!canCycleIdentity || !flow || isVerifying)
            return;
        const list = root.identities;
        const current = flow.selectedIdentity;
        let idx = -1;
        for (let i = 0; i < list.length; i++) {
            if (list[i] === current || (current && list[i]?.string === current.string)) {
                idx = i;
                break;
            }
        }
        const next = list[(idx + 1) % list.length];
        if (next) {
            password = "";
            showPassword = false;
            authError = "";
            recentFailure = false;
            failureTimer.stop();
            flow.selectedIdentity = next;
        }
        focusDefault();
    }

    function handleGlobalKey(event) {
        if (event.key === Qt.Key_Escape) {
            cancelAuth();
            event.accepted = true;
            return;
        }
        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_D) {
            toggleDetails();
            event.accepted = true;
            return;
        }
    }

    // =========================================================================
    // FLOW WATCHERS & TIMERS
    // =========================================================================

    function triggerFailure() {
        if (shakeAnim.running)
            return;
        password = "";
        showPassword = false;
        recentFailure = true;
        authError = "authentication failed · try again";
        failureTimer.restart();
        shakeAnim.restart();
        focusDefault();
    }

    Connections {
        target: root.flow ?? null
        enabled: root.flow !== null

        function onAuthenticationFailed() {
            root.triggerFailure();
        }

        function onFailedChanged() {
            if (root.flow && root.flow.failed)
                root.triggerFailure();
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
        copiedRecently = false;
        hasRequestedResponse = !!(flow?.isResponseRequired);
        authError = "";
        failureTimer.stop();
        copiedTimer.stop();
        resetResponse();
    }

    onWindowConnected: resetResponse()

    onVisibleChanged: {
        if (!visible) {
            detailsExpanded = false;
            recentFailure = false;
            copiedRecently = false;
            hasRequestedResponse = false;
            authError = "";
            failureTimer.stop();
            copiedTimer.stop();
        }
        resetResponse();
    }

    Timer {
        id: failureTimer
        interval: 1800
        onTriggered: root.recentFailure = false
    }

    Timer {
        id: copiedTimer
        interval: 1500
        onTriggered: root.copiedRecently = false
    }

    // Damped horizontal shake animation on auth failure
    SequentialAnimation {
        id: shakeAnim

        NumberAnimation {
            target: root
            property: "shakeOffset"
            to: -10
            duration: 48
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "shakeOffset"
            to: 10
            duration: 48
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "shakeOffset"
            to: -7
            duration: 48
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "shakeOffset"
            to: 7
            duration: 48
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: root
            property: "shakeOffset"
            to: 0
            duration: 58
            easing.type: Easing.OutQuad
        }
    }

    // =========================================================================
    // BACKDROP OVERLAY (kept below Hyprland ignore_alpha=0.25 so only card blurs)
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
    // TRANSLUCENT DIALOG CARD
    // =========================================================================

    Rectangle {
        id: dialogCard

        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.shakeOffset

        width: 484
        height: dialogContent.implicitHeight + 64

        radius: Config.radiusLarge
        color: Config.backgroundTransparentColor
        border.width: 1
        border.color: root.recentFailure ? Config.errorColor : Qt.alpha(Config.textColor, 0.16)
        clip: true

        focus: true
        Keys.onPressed: event => root.handleGlobalKey(event)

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
            onClicked: root.focusDefault()
        }

        ColumnLayout {
            id: dialogContent

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 32
            }
            spacing: 0

            // ── Top Bar: authorise / [lock|spinner] status ───────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: "authorise"
                    font.family: root.monoFont
                    font.pixelSize: 14
                    color: root.secondaryTextColor
                }

                RowLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 7

                    // Outline padlock (idle / failure) & spinning circle (verifying)
                    Item {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            visible: !root.isVerifying
                            text: "󰍁"
                            font.family: root.monoFont
                            font.pixelSize: 15
                            color: root.statusColor

                            Behavior on color {
                                ColorAnimation { duration: Config.animDuration }
                            }
                        }

                        Spinner {
                            anchors.centerIn: parent
                            running: root.isVerifying
                            size: 14
                            color: root.accentHighlight
                        }
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.alignment: Qt.AlignVCenter
                        text: root.topStatusLabel
                        font.family: root.monoFont
                        font.pixelSize: 14
                        color: root.statusColor

                        Behavior on color {
                            ColorAnimation { duration: Config.animDuration }
                        }
                    }
                }
            }

            // ── Request Summary & Command ────────────────────────────
            Text {
                Layout.fillWidth: true
                Layout.topMargin: 28
                textFormat: Text.RichText
                text: root.headlineHtml
                font.family: root.monoFont
                font.pixelSize: 14
                lineHeight: 1.45
                color: Config.textColor
                wrapMode: Text.Wrap
            }

            Text {
                visible: root.hasCommand
                Layout.fillWidth: true
                Layout.topMargin: 14
                textFormat: Text.PlainText
                text: root.parsedRequest.command
                font.family: root.monoFont
                font.pixelSize: 14
                lineHeight: 1.48
                color: Qt.alpha(Config.textColor, 0.90)
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            }

            // ── Controls Row: + details ^d  /  copy command ──────────
            RowLayout {
                visible: root.hasDetails || root.copyableText !== ""
                Layout.fillWidth: true
                Layout.topMargin: 22
                spacing: 12

                // + details ^d
                Item {
                    visible: root.hasDetails
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: detailsToggleRow.implicitWidth
                    implicitHeight: Math.max(24, detailsToggleRow.implicitHeight)

                    Row {
                        id: detailsToggleRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        Text {
                            textFormat: Text.PlainText
                            text: root.detailsExpanded ? "- details" : "+ details"
                            font.family: root.monoFont
                            font.pixelSize: 13
                            color: detailsMouse.containsMouse || root.detailsExpanded
                                ? Config.textColor
                                : root.secondaryTextColor

                            Behavior on color {
                                ColorAnimation { duration: Config.animMicro }
                            }
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: "^d"
                            font.family: root.monoFont
                            font.pixelSize: 13
                            color: root.dimTextColor
                        }
                    }

                    MouseArea {
                        id: detailsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleDetails()
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // copy command / copy action
                Item {
                    visible: root.copyableText !== ""
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: copyLabel.implicitWidth
                    implicitHeight: Math.max(24, copyLabel.implicitHeight)

                    Text {
                        id: copyLabel
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: root.copyButtonLabel
                        font.family: root.monoFont
                        font.pixelSize: 13
                        color: root.copiedRecently
                            ? root.accentHighlight
                            : (copyMouse.containsMouse ? Config.textColor : root.secondaryTextColor)

                        Behavior on color {
                            ColorAnimation { duration: Config.animMicro }
                        }
                    }

                    MouseArea {
                        id: copyMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copyCommand()
                    }
                }
            }

            // ── Collapsible Details Drawer ───────────────────────────
            Item {
                Layout.fillWidth: true
                Layout.topMargin: (root.detailsExpanded && root.hasDetails) ? 14 : 0
                Layout.preferredHeight: (root.detailsExpanded && root.hasDetails)
                    ? detailsCard.implicitHeight
                    : 0
                visible: height > 0 || (root.detailsExpanded && root.hasDetails)
                clip: true

                Behavior on Layout.preferredHeight {
                    NumberAnimation {
                        duration: Config.animMorph
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Config.appleCurve
                    }
                }

                Behavior on Layout.topMargin {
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
                    implicitHeight: detailsCol.implicitHeight + 24
                    radius: 8
                    color: Qt.alpha(Config.textColor, 0.04)
                    border.width: 1
                    border.color: Qt.alpha(Config.textColor, 0.10)

                    ColumnLayout {
                        id: detailsCol
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: 12
                        }
                        spacing: 8

                        RowLayout {
                            visible: root.actionId !== ""
                            Layout.fillWidth: true
                            spacing: 12

                            Text {
                                textFormat: Text.PlainText
                                text: "action"
                                font.family: root.monoFont
                                font.pixelSize: 12
                                color: root.dimTextColor
                                Layout.preferredWidth: 68
                                Layout.alignment: Qt.AlignTop
                            }

                            Text {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: root.actionId
                                font.family: root.monoFont
                                font.pixelSize: 12
                                color: root.secondaryTextColor
                                wrapMode: Text.WrapAnywhere
                            }
                        }

                        RowLayout {
                            visible: root.selectedIdentityString !== ""
                            Layout.fillWidth: true
                            spacing: 12

                            Text {
                                textFormat: Text.PlainText
                                text: "identity"
                                font.family: root.monoFont
                                font.pixelSize: 12
                                color: root.dimTextColor
                                Layout.preferredWidth: 68
                                Layout.alignment: Qt.AlignTop
                            }

                            Text {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: root.selectedIdentityString
                                font.family: root.monoFont
                                font.pixelSize: 12
                                color: root.secondaryTextColor
                                wrapMode: Text.WrapAnywhere
                            }
                        }

                        RowLayout {
                            visible: root.hasCommand && root.rawMessage !== ""
                            Layout.fillWidth: true
                            spacing: 12

                            Text {
                                textFormat: Text.PlainText
                                text: "message"
                                font.family: root.monoFont
                                font.pixelSize: 12
                                color: root.dimTextColor
                                Layout.preferredWidth: 68
                                Layout.alignment: Qt.AlignTop
                            }

                            Text {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: root.rawMessage
                                font.family: root.monoFont
                                font.pixelSize: 12
                                color: root.secondaryTextColor
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }

            // ── Inline Reactive Status / Error Notice ────────────────
            RowLayout {
                visible: root.hasStatusBanner
                Layout.fillWidth: true
                Layout.topMargin: 18
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 5
                    Layout.preferredHeight: 5
                    Layout.alignment: Qt.AlignVCenter
                    radius: 2.5
                    color: root.statusIsError ? Config.errorColor : root.accentHighlight
                }

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: root.statusText
                    font.family: root.monoFont
                    font.pixelSize: 12
                    color: root.statusIsError ? Config.errorColor : root.accentHighlight
                    wrapMode: Text.WordWrap
                }
            }

            // ── Password & Identity Section ──────────────────────────
            ColumnLayout {
                visible: root.showInputSection
                Layout.fillWidth: true
                Layout.topMargin: root.hasStatusBanner ? 22 : 36
                spacing: 0

                // password · adharsh 󰓡
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        textFormat: Text.PlainText
                        Layout.alignment: Qt.AlignVCenter
                        text: root.promptLabel
                        font.family: root.monoFont
                        font.pixelSize: 14
                        color: root.secondaryTextColor
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.alignment: Qt.AlignVCenter
                        text: "·"
                        font.family: root.monoFont
                        font.pixelSize: 14
                        color: root.dimTextColor
                    }

                    // Active identity (clickable to cycle when multiple identities exist)
                    Item {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: identityRow.implicitWidth
                        implicitHeight: Math.max(22, identityRow.implicitHeight)

                        Row {
                            id: identityRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Text {
                                textFormat: Text.PlainText
                                text: root.activeUserName
                                font.family: root.monoFont
                                font.pixelSize: 14
                                color: identityMouse.containsMouse && root.canCycleIdentity
                                    ? root.accentHighlight
                                    : Config.textColor

                                Behavior on color {
                                    ColorAnimation { duration: Config.animMicro }
                                }
                            }

                            Text {
                                textFormat: Text.PlainText
                                text: "󰓡"
                                font.family: root.monoFont
                                font.pixelSize: 13
                                anchors.verticalCenter: parent.verticalCenter
                                color: identityMouse.containsMouse && root.canCycleIdentity
                                    ? root.accentHighlight
                                    : (root.canCycleIdentity ? root.secondaryTextColor : root.dimTextColor)

                                Behavior on color {
                                    ColorAnimation { duration: Config.animMicro }
                                }
                            }
                        }

                        MouseArea {
                            id: identityMouse
                            anchors.fill: parent
                            enabled: root.canCycleIdentity && !root.isVerifying
                            hoverEnabled: true
                            cursorShape: root.canCycleIdentity && !root.isVerifying
                                ? Qt.PointingHandCursor
                                : Qt.ArrowCursor
                            onClicked: root.cycleIdentity()
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }
                }

                // Minimal underline input row
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 18
                    spacing: 12

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30

                        TextInput {
                            id: passwordInput

                            anchors.fill: parent
                            verticalAlignment: TextInput.AlignVCenter
                            enabled: !root.isVerifying
                            opacity: root.isVerifying ? 0.45 : 1.0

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
                            font.family: root.monoFont
                            font.pixelSize: 18
                            font.letterSpacing: echoMode === TextInput.Password ? 5 : 0
                            color: Config.textColor
                            selectionColor: root.primaryAccent
                            selectedTextColor: Config.textReverseColor
                            clip: true

                            Behavior on opacity {
                                NumberAnimation { duration: Config.animMicro }
                            }

                            Keys.onReturnPressed: root.submitPassword()
                            Keys.onEnterPressed: root.submitPassword()
                            Keys.onPressed: event => root.handleGlobalKey(event)
                        }

                        Text {
                            textFormat: Text.PlainText
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                            }
                            text: root.isVerifying ? "verifying…" : "type to unlock"
                            font.family: root.monoFont
                            font.pixelSize: 18
                            color: root.dimTextColor
                            visible: passwordInput.text === ""
                            elide: Text.ElideRight
                        }
                    }

                    // show / hide toggle
                    Item {
                        visible: !(root.flow?.responseVisible)
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: showToggleLabel.implicitWidth
                        implicitHeight: 28

                        Text {
                            id: showToggleLabel
                            anchors.verticalCenter: parent.verticalCenter
                            textFormat: Text.PlainText
                            text: root.showPassword ? "hide" : "show"
                            font.family: root.monoFont
                            font.pixelSize: 14
                            color: root.showPassword || showToggleMouse.containsMouse
                                ? Config.textColor
                                : root.secondaryTextColor
                            opacity: root.isVerifying ? 0.45 : 1.0

                            Behavior on color {
                                ColorAnimation { duration: Config.animMicro }
                            }
                        }

                        MouseArea {
                            id: showToggleMouse
                            anchors.fill: parent
                            enabled: !root.isVerifying
                            hoverEnabled: true
                            cursorShape: root.isVerifying ? Qt.ArrowCursor : Qt.PointingHandCursor
                            onClicked: {
                                root.showPassword = !root.showPassword;
                                passwordInput.forceActiveFocus();
                            }
                        }
                    }
                }

                // Underline hairline
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    Layout.preferredHeight: 1
                    color: root.recentFailure
                        ? Config.errorColor
                        : (passwordInput.activeFocus
                            ? Qt.alpha(Config.textColor, 0.42)
                            : Qt.alpha(Config.textColor, 0.20))

                    Behavior on color {
                        ColorAnimation { duration: Config.animMicro }
                    }
                }
            }

            // ── Non-password Verifying Row (e.g. biometric / PAM wait) ──
            RowLayout {
                visible: root.isVerifying && !root.showInputSection
                Layout.fillWidth: true
                Layout.topMargin: 28
                spacing: 10

                Spinner {
                    running: root.isVerifying && !root.showInputSection
                    size: 16
                    color: root.accentHighlight
                }

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: "verifying credentials…"
                    font.family: root.monoFont
                    font.pixelSize: 14
                    color: root.secondaryTextColor
                }
            }

            // ── Footer Bar: esc cancel  /  ( authenticate ⏎ ) ────────
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 34
                spacing: 16

                // esc cancel
                Item {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: cancelRow.implicitWidth
                    implicitHeight: 36

                    Row {
                        id: cancelRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12

                        Text {
                            textFormat: Text.PlainText
                            text: "esc"
                            font.family: root.monoFont
                            font.pixelSize: 14
                            color: cancelMouse.containsMouse
                                ? root.secondaryTextColor
                                : root.dimTextColor

                            Behavior on color {
                                ColorAnimation { duration: Config.animMicro }
                            }
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: "cancel"
                            font.family: root.monoFont
                            font.pixelSize: 14
                            color: cancelMouse.containsMouse
                                ? Config.textColor
                                : root.secondaryTextColor

                            Behavior on color {
                                ColorAnimation { duration: Config.animMicro }
                            }
                        }
                    }

                    MouseArea {
                        id: cancelMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.cancelAuth()
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // Outlined pill authenticate button (with spinner while verifying)
                Rectangle {
                    id: authButton

                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: authBtnRow.implicitWidth + 46
                    Layout.preferredHeight: 44
                    radius: height / 2

                    color: {
                        if (root.isVerifying)
                            return Qt.alpha(root.accentHighlight, 0.10);
                        if (authMouse.pressed && root.canSubmit)
                            return Qt.alpha(Config.textColor, 0.14);
                        if (authMouse.containsMouse && root.canSubmit)
                            return Qt.alpha(Config.textColor, 0.08);
                        return "transparent";
                    }

                    border.width: 1
                    border.color: {
                        if (root.isVerifying)
                            return Qt.alpha(root.accentHighlight, 0.55);
                        if (authMouse.containsMouse && root.canSubmit)
                            return Qt.alpha(Config.textColor, 0.48);
                        return Qt.alpha(Config.textColor, 0.24);
                    }

                    opacity: (root.canSubmit || root.isVerifying) ? 1.0 : 0.62
                    scale: (authMouse.pressed && root.canSubmit) ? 0.97 : 1.0

                    Behavior on color {
                        ColorAnimation { duration: Config.animMicro }
                    }
                    Behavior on border.color {
                        ColorAnimation { duration: Config.animMicro }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: Config.animMicro }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Config.animMicro; easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        id: authBtnRow
                        anchors.centerIn: parent
                        spacing: 9

                        Spinner {
                            running: root.isVerifying
                            size: 14
                            color: root.accentHighlight
                        }

                        Text {
                            textFormat: Text.PlainText
                            Layout.alignment: Qt.AlignVCenter
                            text: root.isVerifying ? "verifying" : "authenticate"
                            font.family: root.monoFont
                            font.pixelSize: 14
                            color: Config.textColor
                        }

                        Text {
                            visible: !root.isVerifying
                            textFormat: Text.PlainText
                            Layout.alignment: Qt.AlignVCenter
                            text: "⏎"
                            font.family: root.monoFont
                            font.pixelSize: 14
                            color: root.secondaryTextColor
                        }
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
