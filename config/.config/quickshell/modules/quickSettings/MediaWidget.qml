pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import QtQuick.Layouts
import qs.config
import qs.services

Item {
    id: root

    visible: MprisService.hasPlayer
    Layout.fillWidth: true
    implicitHeight: mainCol.implicitHeight

    readonly property string monoFont: "JetBrainsMono Nerd Font"
    readonly property color hairline: Qt.alpha(Config.textColor, 0.14)
    readonly property color hairlineStrong: Qt.alpha(Config.textColor, 0.28)
    readonly property bool canRaisePlayer: Boolean(MprisService.activePlayer?.canRaise)
    readonly property bool canQuickSkip: MprisService.canSeek && MprisService.length > 0

    readonly property bool progressVisible: visible && (QsWindow.window?.visible ?? false)
    property bool _progressRegistered: false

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

    onProgressVisibleChanged: {
        syncProgressConsumer();
        if (!progressVisible && swapAnim && contentWrap) {
            swapAnim.stop();
            contentWrap.opacity = 1;
        }
    }
    Component.onCompleted: syncProgressConsumer()
    Component.onDestruction: {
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
    }

    onTransitionKeyChanged: {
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
                spacing: 8

                // 1. Top Track Row: 64x64 Cover Art + State/Source, Title, Artist · Album
                RowLayout {
                    id: topTrackRow
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        id: coverShell
                        Layout.preferredWidth: 64
                        Layout.preferredHeight: 64
                        Layout.alignment: Qt.AlignVCenter
                        radius: 4
                        color: Qt.alpha(Config.surface1Color, 0.45)
                        border.width: 1
                        border.color: (root.canRaisePlayer && coverMouse.containsMouse)
                            ? root.hairlineStrong
                            : root.hairline
                        clip: true

                        Behavior on border.color {
                            ColorAnimation {
                                duration: Config.animDurationShort
                            }
                        }

                        Image {
                            id: coverImage
                            anchors.fill: parent
                            anchors.margins: 1
                            source: MprisService.artUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            smooth: true
                            sourceSize: Qt.size(160, 160)
                            mipmap: false
                            visible: status === Image.Ready
                        }

                        Text {
                            textFormat: Text.PlainText
                            anchors.centerIn: parent
                            visible: !coverImage.visible
                            text: ""
                            font.family: Config.font
                            font.pixelSize: Config.fontSizeIcon
                            color: Qt.alpha(Config.mutedColor, 0.55)
                        }

                        MouseArea {
                            id: coverMouse
                            anchors.fill: parent
                            enabled: root.canRaisePlayer
                            hoverEnabled: true
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (MprisService.activePlayer?.canRaise && typeof MprisService.activePlayer.raise === "function")
                                    MprisService.activePlayer.raise();
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2

                        // Line 1: State label (left) + Player/Source pill (right)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                textFormat: Text.PlainText
                                text: MprisService.isPlaying ? "PLAYING" : "PAUSED"
                                font.family: root.monoFont
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                font.letterSpacing: 1.2
                                color: MprisService.isPlaying ? Config.accentColor : Config.mutedColor
                                Layout.alignment: Qt.AlignVCenter

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Config.animDurationShort
                                    }
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                id: sourcePill
                                readonly property bool canSwitch: MprisService.orderedPlayersCount > 1

                                Layout.preferredHeight: 20
                                Layout.preferredWidth: Math.min(136, sourcePillRow.implicitWidth + 12)
                                Layout.alignment: Qt.AlignVCenter
                                radius: 3
                                color: (canSwitch && (sourcePillMouse.containsMouse || root.sourceDropdownOpen))
                                    ? Qt.alpha(Config.textColor, 0.08)
                                    : "transparent"
                                border.width: 1
                                border.color: (canSwitch && root.sourceDropdownOpen)
                                    ? Qt.alpha(Config.accentColor, 0.55)
                                    : ((canSwitch && sourcePillMouse.containsMouse) ? root.hairlineStrong : root.hairline)

                                Behavior on border.color {
                                    ColorAnimation {
                                        duration: Config.animDurationShort
                                    }
                                }

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Config.animDurationShort
                                    }
                                }

                                RowLayout {
                                    id: sourcePillRow
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    spacing: 4

                                    Text {
                                        textFormat: Text.PlainText
                                        Layout.fillWidth: true
                                        text: MprisService.playerIdentity || "Media"
                                        font.family: root.monoFont
                                        font.pixelSize: 11
                                        color: (sourcePill.canSwitch && root.sourceDropdownOpen)
                                            ? Config.accentColor
                                            : Config.mutedColor
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        visible: sourcePill.canSwitch
                                        text: root.sourceDropdownOpen ? "▴" : "▾"
                                        font.family: root.monoFont
                                        font.pixelSize: 11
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
                            font.pixelSize: 14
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
                            color: Config.mutedColor
                            font.family: Config.font
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                }

                // 2. Full-Width Precision Scrubber Rail
                Item {
                    id: scrubber
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16

                    property real visualProgress: MprisService.progress
                    property bool isScrubbing: false
                    property real scrubProgress: 0

                    function clamped(value) {
                        return Math.max(0, Math.min(1, value));
                    }

                    function syncProgress() {
                        if (!isScrubbing)
                            visualProgress = clamped(MprisService.progress);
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

                    // 3px precision rail
                    Rectangle {
                        id: progressTrack
                        anchors.left: parent.left
                        anchors.right: parent.right
                        y: 5
                        height: 3
                        radius: 1.5
                        color: root.hairline

                        Rectangle {
                            width: parent.width * scrubber.clamped(scrubber.visualProgress)
                            height: parent.height
                            radius: 1.5
                            color: MprisService.isPlaying
                                ? Config.accentColor
                                : Qt.alpha(Config.textColor, 0.45)

                            Behavior on color {
                                ColorAnimation {
                                    duration: Config.animDuration
                                }
                            }
                        }
                    }

                    // 25 / 50 / 75% 2px hairline ruler ticks underneath
                    Repeater {
                        model: [0.25, 0.5, 0.75]

                        Rectangle {
                            required property real modelData
                            x: Math.round(scrubber.width * modelData)
                            y: progressTrack.y + progressTrack.height + 3
                            width: 1
                            height: 2
                            color: Qt.alpha(Config.textColor, 0.2)
                        }
                    }

                    // Crisp 9x2px vertical playhead needle (expands to 11px on hover/drag)
                    Rectangle {
                        id: playheadNeedle
                        readonly property real progressX: scrubber.width * scrubber.clamped(scrubber.visualProgress)

                        visible: MprisService.hasProgress
                        anchors.verticalCenter: progressTrack.verticalCenter
                        x: Math.max(0, Math.min(scrubber.width - width, progressX - (width / 2)))
                        width: 2
                        height: (seekArea.containsMouse || scrubber.isScrubbing) ? 11 : 9
                        radius: 1
                        color: (MprisService.isPlaying || scrubber.isScrubbing)
                            ? Config.accentColor
                            : Config.textColor

                        Behavior on height {
                            NumberAnimation {
                                duration: Config.animDurationShort
                                easing.type: Easing.OutCubic
                            }
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: Config.animDurationShort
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
                            scrubber.scrubProgress = p;
                            scrubber.visualProgress = p;
                        }

                        onPositionChanged: function(mouse) {
                            if (pressed && scrubber.isScrubbing) {
                                const p = progressFromX(mouse.x);
                                scrubber.scrubProgress = p;
                                scrubber.visualProgress = p;
                            }
                        }

                        onReleased: function(mouse) {
                            if (scrubber.isScrubbing) {
                                const p = progressFromX(mouse.x);
                                scrubber.visualProgress = p;
                                scrubber.isScrubbing = false;
                                MprisService.seekToProgress(p);
                            }
                        }

                        onCanceled: {
                            scrubber.isScrubbing = false;
                            scrubber.syncProgress();
                        }
                    }
                }

                // 3. Full-Width Transport & Dual Timestamps Row
                RowLayout {
                    id: transportRow
                    Layout.fillWidth: true
                    spacing: 6

                    // Left: Elapsed time (or live scrub preview)
                    Text {
                        textFormat: Text.PlainText
                        Layout.minimumWidth: 44
                        Layout.alignment: Qt.AlignVCenter
                        horizontalAlignment: Text.AlignLeft
                        text: scrubber.isScrubbing
                            ? MprisService.formatDuration(MprisService.length * scrubber.scrubProgress)
                            : MprisService.elapsedText
                        color: scrubber.isScrubbing ? Config.accentColor : Config.mutedColor
                        font.family: root.monoFont
                        font.pixelSize: 11

                        Behavior on color {
                            ColorAnimation {
                                duration: Config.animDurationShort
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    // Center: Transport Cluster (-10s, Prev, Play/Pause, Next, +10s)
                    RowLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 6

                        TransportKey {
                            visible: root.canQuickSkip
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 24
                            label: "-10s"
                            fontFamily: root.monoFont
                            fontSize: 11
                            textColor: Config.subtextColor
                            enabledState: root.canQuickSkip
                            onClicked: {
                                if (root.canQuickSkip)
                                    MprisService.seekToProgress(Math.max(0, (MprisService.position - 10) / MprisService.length));
                            }
                        }

                        TransportKey {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 24
                            label: "󰒮"
                            fontFamily: Config.font
                            fontSize: 13
                            enabledState: MprisService.canGoPrevious
                            onClicked: MprisService.previous()
                        }

                        // OP-XY inverted polarity Play / Pause key
                        Rectangle {
                            id: playKey
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 24
                            radius: 3
                            clip: true
                            color: MprisService.isPlaying
                                ? Config.activeIndicatorBg
                                : (playMouse.pressed
                                    ? Qt.alpha(Config.textColor, 0.12)
                                    : (playMouse.containsMouse ? Qt.alpha(Config.textColor, 0.08) : "transparent"))
                            border.width: 1
                            border.color: MprisService.isPlaying
                                ? Config.activeIndicatorBg
                                : (playMouse.containsMouse ? root.hairlineStrong : root.hairline)
                            enabled: MprisService.canControl
                            opacity: enabled ? 1 : 0.35

                            Behavior on color {
                                ColorAnimation {
                                    duration: Config.animDurationShort
                                }
                            }

                            Behavior on border.color {
                                ColorAnimation {
                                    duration: Config.animDurationShort
                                }
                            }

                            Text {
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                text: MprisService.isPlaying ? "" : ""
                                font.family: Config.font
                                font.pixelSize: 12
                                color: MprisService.isPlaying ? Config.activeIndicatorFg : Config.textColor

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Config.animDurationShort
                                    }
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
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 24
                            label: "󰒭"
                            fontFamily: Config.font
                            fontSize: 13
                            enabledState: MprisService.canGoNext
                            onClicked: MprisService.next()
                        }

                        TransportKey {
                            visible: root.canQuickSkip
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 24
                            label: "+10s"
                            fontFamily: root.monoFont
                            fontSize: 11
                            textColor: Config.subtextColor
                            enabledState: root.canQuickSkip
                            onClicked: {
                                if (root.canQuickSkip)
                                    MprisService.seekToProgress(Math.min(1, (MprisService.position + 10) / MprisService.length));
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    // Right: Remaining time (or live scrub remaining)
                    Text {
                        textFormat: Text.PlainText
                        Layout.minimumWidth: 44
                        Layout.alignment: Qt.AlignVCenter
                        horizontalAlignment: Text.AlignRight
                        text: scrubber.isScrubbing
                            ? ("-" + MprisService.formatDuration(Math.max(0, MprisService.length * (1 - scrubber.scrubProgress))))
                            : MprisService.remainingText
                        color: scrubber.isScrubbing ? Config.accentColor : Config.mutedColor
                        font.family: root.monoFont
                        font.pixelSize: 11

                        Behavior on color {
                            ColorAnimation {
                                duration: Config.animDurationShort
                            }
                        }
                    }
                }
            }
        }

        // Lazy-loaded Player Switcher Drawer
        Loader {
            id: sourceDropdownLoader
            active: root.sourceDropdownOpen && MprisService.orderedPlayersCount > 1
            Layout.fillWidth: true
            Layout.topMargin: active ? 8 : 0
            Layout.preferredHeight: (item as Item)?.implicitHeight ?? 0

            sourceComponent: Rectangle {
                id: sourceDropdownPanel
                readonly property real listImplicitHeight: sourceListColumn.implicitHeight

                implicitHeight: sourceListColumn.implicitHeight + 8
                radius: 4
                color: Qt.alpha(Config.surface0Color, 0.72)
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
                            radius: 4
                            color: active
                                ? Config.activeRowTint
                                : (itemMouse.containsMouse ? Qt.alpha(Config.textColor, 0.06) : "transparent")

                            Behavior on color {
                                ColorAnimation {
                                    duration: Config.animDurationShort
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 7

                                Rectangle {
                                    implicitWidth: 4
                                    implicitHeight: 4
                                    radius: 2
                                    color: sourceItem.playing
                                        ? Config.textColor
                                        : Qt.alpha(Config.mutedColor, 0.45)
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
                                    text: sourceItem.playing ? "PLAYING" : "✓"
                                    font.family: root.monoFont
                                    font.pixelSize: 11
                                    font.weight: sourceItem.active ? Font.DemiBold : Font.Medium
                                    font.letterSpacing: 0.8
                                    color: sourceItem.active ? Config.textColor : Config.mutedColor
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

    component TransportKey: Rectangle {
        id: keyBtn

        property string label: ""
        property string fontFamily: Config.font
        property int fontSize: 12
        property color textColor: Config.textColor
        property bool enabledState: true
        signal clicked

        radius: 3
        color: keyMouse.pressed
            ? Qt.alpha(Config.textColor, 0.12)
            : (keyMouse.containsMouse ? Qt.alpha(Config.textColor, 0.07) : "transparent")
        border.width: 1
        border.color: keyMouse.containsMouse ? root.hairlineStrong : root.hairline
        opacity: enabledState ? 1 : 0.3

        Behavior on color {
            ColorAnimation {
                duration: Config.animDurationShort
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Config.animDurationShort
            }
        }

        Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: keyBtn.label
            font.family: keyBtn.fontFamily
            font.pixelSize: keyBtn.fontSize
            color: keyBtn.textColor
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
