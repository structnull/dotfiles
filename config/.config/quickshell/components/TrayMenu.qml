pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.config
import qs.services
import "."

PopupWindow {
    id: root

    // Properties received when opening
    property QsMenuHandle rootMenuHandle: null
    property Item anchorItem: null
    property string menuTitle: ""

    readonly property var anchorWindow: anchorItem ? anchorItem.QsWindow.window : null
    readonly property var targetScreen: anchorWindow?.screen ?? Quickshell.screens[0] ?? null
    readonly property bool isClosing: motion.isClosing
    property bool _morphEnabled: false
    property real submenuSlideX: 0
    property real submenuOpacity: 1.0
    property int focusedIndex: -1
    property int desiredWidth: 210

    readonly property int frameInset: 6
    readonly property int minMenuWidth: 210
    readonly property int maxMenuWidth: 290
    readonly property int maxAllowedHeight: Math.min(460, Math.max(36, (targetScreen?.height ?? 1080) - Config.barHeight - 24))
    readonly property real targetCardHeight: Math.min(maxAllowedHeight, Math.max(36, mainColumn.implicitHeight + 2 * frameInset))
    readonly property real targetCardWidth: Math.max(minMenuWidth, Math.min(maxMenuWidth, desiredWidth))

    property list<QsMenuEntry> menuStack: []
    readonly property QsMenuHandle currentMenuHandle: menuStack.length > 0
        ? menuStack[menuStack.length - 1] : rootMenuHandle
    readonly property var currentEntries: menuOpener.children?.values ?? []

    readonly property bool showSubmenuHeader: menuStack.length > 0
    readonly property bool showRootHeader: menuStack.length === 0 && root.menuTitle.trim() !== ""
    readonly property string currentSubmenuTitle: menuStack.length > 0
        ? cleanLabel(menuStack[menuStack.length - 1]?.text ?? "")
        : ""

    readonly property bool hasLeadingColumn: {
        const items = root.currentEntries;
        for (let i = 0; i < items.length; i++) {
            const entry = items[i];
            if (!entry || entry.isSeparator)
                continue;
            if ((entry.icon && entry.icon !== "") || entry.buttonType !== QsMenuButtonType.None)
                return true;
        }
        return false;
    }

    // --- WINDOW CONFIGURATION ---
    color: "transparent"
    visible: false
    grabFocus: true

    // Click-through mask: transparent canvas outside `background` passes clicks through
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

    anchor {
        item: root.anchorItem
        edges: Edges.Bottom
        gravity: Edges.Bottom
        margins.bottom: -12
        adjustment: PopupAdjustment.Slide
    }

    // Exact original surface width preserves pixel-identical tray menu alignment
    implicitWidth: Math.max(1, Math.min(root.maxMenuWidth + 10, (targetScreen?.width ?? 1920) - 10))
    implicitHeight: root.maxAllowedHeight + 12

    WaterdropMotion {
        id: motion
        targetWidth: Math.min(root.targetCardWidth, root.implicitWidth - 10)
        targetHeight: root.targetCardHeight
        targetRadius: Config.radiusLarge
        seedWidth: 68
        seedHeight: 22
        startY: -10
        endY: 0
        morphTargetEnabled: root._morphEnabled
        morphDuration: Config.animMorph - 40

        onGeometryTick: root._syncRegions(motion.settled)
        onSettledChanged: {
            if (settled)
                root._syncRegions(true);
        }
        onClosed: {
            root.visible = false;
            root.menuStack = [];
            root.focusedIndex = -1;
        }
    }

    function _syncRegions(syncInput: bool) {
        if (syncInput && typeof inputMaskRegion.changed === "function")
            inputMaskRegion.changed();
        if (typeof blurMaskRegion.changed === "function")
            blurMaskRegion.changed();
    }

    function cleanLabel(text) {
        return (text ?? "").replace(/&&|&/g, marker => marker === "&&" ? "&" : "");
    }

    function recalculateWidth() {
        let maxContentW = 0;

        if (root.showRootHeader) {
            headerMetrics.text = root.menuTitle.trim().toUpperCase();
            maxContentW = Math.max(maxContentW, Math.ceil(headerMetrics.advanceWidth) + 20);
        }

        if (root.showSubmenuHeader) {
            submenuMetrics.text = root.currentSubmenuTitle || "Back";
            maxContentW = Math.max(maxContentW, Math.ceil(submenuMetrics.advanceWidth) + 38);
        }

        const items = root.currentEntries;
        const leadingW = root.hasLeadingColumn ? 24 : 0;
        for (let i = 0; i < items.length; i++) {
            const entry = items[i];
            if (!entry || entry.isSeparator)
                continue;
            labelMetrics.text = cleanLabel(entry.text);
            const arrowW = entry.hasChildren ? 20 : 0;
            const rowW = Math.ceil(labelMetrics.advanceWidth) + 20 + leadingW + arrowW;
            if (rowW > maxContentW)
                maxContentW = rowW;
        }

        const totalW = maxContentW + 2 * root.frameInset;
        root.desiredWidth = Math.max(root.minMenuWidth, Math.min(root.maxMenuWidth, totalW));
    }

    function isSelectable(index) {
        const items = root.currentEntries;
        if (index < 0 || index >= items.length)
            return false;
        const entry = items[index];
        return !!(entry && !entry.isSeparator && entry.enabled);
    }

    function ensureFocusedVisible() {
        if (root.focusedIndex < 0)
            return;
        const item = itemsRepeater.itemAt(root.focusedIndex);
        if (!item)
            return;
        const itemTop = item.y;
        const itemBottom = item.y + item.height;
        if (itemTop < menuViewport.contentY)
            menuViewport.contentY = itemTop;
        else if (itemBottom > menuViewport.contentY + menuViewport.height)
            menuViewport.contentY = Math.max(0, itemBottom - menuViewport.height);
    }

    function moveFocus(delta) {
        const items = root.currentEntries;
        const count = items.length;
        if (count === 0)
            return;

        if (root.focusedIndex < 0 || root.focusedIndex >= count) {
            const start = delta > 0 ? 0 : count - 1;
            for (let step = 0; step < count; step++) {
                const idx = (start + step * delta + count) % count;
                if (isSelectable(idx)) {
                    root.focusedIndex = idx;
                    ensureFocusedVisible();
                    return;
                }
            }
            return;
        }

        for (let step = 1; step <= count; step++) {
            const idx = (root.focusedIndex + step * delta + count) % count;
            if (isSelectable(idx)) {
                root.focusedIndex = idx;
                ensureFocusedVisible();
                return;
            }
        }
    }

    function _playSubmenuTransition(direction) {
        submenuAnim.stop();
        submenuSlideX = direction * 16;
        submenuOpacity = 0.0;
        submenuAnim.restart();
    }

    function pushSubMenu(entry) {
        if (!entry || !entry.hasChildren)
            return;
        menuStack.push(entry);
        focusedIndex = -1;
        menuViewport.contentY = 0;
        recalculateWidth();
        _playSubmenuTransition(1);
    }

    function popSubMenu() {
        if (menuStack.length > 0) {
            menuStack.pop();
            focusedIndex = -1;
            menuViewport.contentY = 0;
            recalculateWidth();
            _playSubmenuTransition(-1);
        }
    }

    function activateEntry(entry) {
        if (!entry || entry.isSeparator || !entry.enabled)
            return;
        if (entry.hasChildren) {
            pushSubMenu(entry);
        } else {
            entry.triggered();
            root.close();
        }
    }

    function activateFocused() {
        if (!isSelectable(root.focusedIndex))
            return;
        activateEntry(root.currentEntries[root.focusedIndex]);
    }

    function open() {
        if (!rootMenuHandle || !anchorItem)
            return;
        menuViewport.contentY = 0;
        menuStack = [];
        focusedIndex = -1;
        _morphEnabled = false;
        if (!root.visible)
            motion.reset();
        recalculateWidth();
        PopupService.registerOpen(root);
        root.visible = true;
        motion.open();
        Qt.callLater(() => {
            if (root.visible && !motion.isClosing) {
                root._morphEnabled = true;
                root._syncRegions();
            }
        });
    }

    function close() {
        if (!root.visible || motion.isClosing)
            return;
        motion.close(false);
    }

    function handoffClose() {
        if (!root.visible)
            return;
        motion.close(true);
    }

    onAnchorItemChanged: {
        if (!anchorItem)
            close();
    }
    onRootMenuHandleChanged: {
        if (!rootMenuHandle)
            close();
    }
    onCurrentEntriesChanged: {
        if (focusedIndex >= currentEntries.length)
            focusedIndex = -1;
        recalculateWidth();
    }
    onMenuTitleChanged: recalculateWidth()
    onMenuStackChanged: recalculateWidth()

    onVisibleChanged: {
        if (visible) {
            TrayService.registerActiveMenu(root);
            recalculateWidth();
            Qt.callLater(() => {
                if (root.visible && !root.isClosing)
                    background.forceActiveFocus();
            });
        } else {
            motion.reset();
            submenuAnim.stop();
            menuStack = [];
            focusedIndex = -1;
            _morphEnabled = false;
            PopupService.unregister(root);
            TrayService.unregisterActiveMenu(root);
        }
    }

    Component.onDestruction: PopupService.unregister(root)

    TextMetrics {
        id: labelMetrics
        font.family: Config.font
        font.pixelSize: Config.fontSizeSmall
    }

    TextMetrics {
        id: headerMetrics
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 11
    }

    TextMetrics {
        id: submenuMetrics
        font.family: Config.font
        font.pixelSize: 12
        font.weight: Font.DemiBold
    }

    ParallelAnimation {
        id: submenuAnim
        NumberAnimation {
            target: root
            property: "submenuSlideX"
            to: 0
            duration: Config.animPage - 30
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Config.appleCurve
        }
        NumberAnimation {
            target: root
            property: "submenuOpacity"
            to: 1.0
            duration: Config.animPage - 50
            easing.type: Easing.OutCubic
        }
    }

    // Reads the items of the current menu level
    QsMenuOpener {
        id: menuOpener
        menu: root.currentMenuHandle
    }

    // --- VISUALS ---
    Rectangle {
        id: background
        width: Math.min(parent.width, motion.width)
        height: motion.height
        anchors.horizontalCenter: parent.horizontalCenter
        y: motion.y
        color: Config.backgroundTransparentColor
        border.color: Qt.alpha(Config.textColor, 0.20)
        border.width: 1
        radius: motion.radius
        opacity: motion.opacity
        clip: true

        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                root.moveFocus(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                root.moveFocus(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Right) {
                if (root.isSelectable(root.focusedIndex)) {
                    const entry = root.currentEntries[root.focusedIndex];
                    if (entry && entry.hasChildren)
                        root.pushSubMenu(entry);
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                root.activateFocused();
                event.accepted = true;
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backspace) {
                if (root.menuStack.length > 0)
                    root.popSubMenu();
                event.accepted = true;
            } else if (event.key === Qt.Key_Escape) {
                if (root.menuStack.length > 0)
                    root.popSubMenu();
                else
                    root.close();
                event.accepted = true;
            }
        }

        Flickable {
            id: menuViewport
            width: Math.max(1, motion.settledWidth - (root.frameInset * 2))
            height: Math.max(1, motion.settledHeight - (root.frameInset * 2))
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.frameInset + motion.contentOffsetY
            opacity: motion.contentOpacity
            scale: motion.contentScale
            transformOrigin: Item.Top
            contentWidth: width
            contentHeight: mainColumn.implicitHeight
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            ColumnLayout {
                id: mainColumn
                x: root.submenuSlideX
                width: parent.width
                opacity: root.submenuOpacity
                spacing: 0

                // --- ROOT ORIENTATION HEADER ---
                Item {
                    visible: root.showRootHeader
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26

                    Text {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        text: root.menuTitle.trim().toUpperCase()
                        color: Config.mutedColor
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        font.letterSpacing: 0.5
                        elide: Text.ElideRight
                    }
                }

                // --- SUBMENU BACK BAR ---
                Rectangle {
                    visible: root.showSubmenuHeader
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: 4
                    color: backMouse.containsMouse ? Config.activeRowTint : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        Text {
                            textFormat: Text.PlainText
                            text: "‹"
                            color: Config.textColor
                            font.family: Config.font
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: root.currentSubmenuTitle || "Back"
                            color: Config.textColor
                            font.family: Config.font
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        id: backMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.popSubMenu()
                    }
                }

                // --- HEADER HAIRLINE DIVIDER ---
                Rectangle {
                    visible: root.showRootHeader || root.showSubmenuHeader
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    Layout.topMargin: 2
                    Layout.bottomMargin: 3
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                    color: Qt.alpha(Config.textColor, 0.10)
                }

                // --- ITEMS LIST ---
                Repeater {
                    id: itemsRepeater
                    model: menuOpener.children

                    delegate: Rectangle {
                        id: itemDelegate

                        required property QsMenuEntry modelData
                        required property int index

                        readonly property bool isSeparator: modelData?.isSeparator ?? false
                        readonly property bool isEnabled: modelData?.enabled ?? false
                        readonly property bool hasSubMenu: modelData?.hasChildren ?? false
                        readonly property bool hasButton: (modelData?.buttonType ?? QsMenuButtonType.None) !== QsMenuButtonType.None
                        readonly property bool isRadio: modelData?.buttonType === QsMenuButtonType.RadioButton
                        readonly property bool isChecked: modelData?.checkState === Qt.Checked
                        readonly property bool isPartial: modelData?.checkState === Qt.PartiallyChecked
                        readonly property bool isActiveCheck: isChecked || isPartial
                        readonly property bool isFocused: !isSeparator && isEnabled && root.focusedIndex === index

                        Layout.fillWidth: true
                        Layout.preferredHeight: isSeparator ? 9 : 30

                        color: isFocused ? Config.activeRowTint : "transparent"
                        radius: 4
                        opacity: isSeparator ? 1.0 : (isEnabled ? 1.0 : 0.42)

                        // Centered 1px separator inset 8px from edges
                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.max(0, parent.width - 16)
                            height: 1
                            color: Qt.alpha(Config.textColor, 0.10)
                            visible: itemDelegate.isSeparator
                        }

                        // Item Content
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8
                            visible: !itemDelegate.isSeparator

                            // Aligned leading gutter (16px) when any item in this level has an icon or check/radio
                            Item {
                                visible: root.hasLeadingColumn
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16

                                // Native IconImage
                                IconImage {
                                    anchors.centerIn: parent
                                    implicitSize: 16
                                    width: 16
                                    height: 16
                                    source: itemDelegate.modelData ? itemDelegate.modelData.icon : ""
                                    visible: !itemDelegate.hasButton && source !== "" && status === Image.Ready
                                    asynchronous: true
                                }

                                // Monochrome OP-XY Checkbox / Radio (12x12)
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 12
                                    height: 12
                                    radius: itemDelegate.isRadio ? 6 : 2
                                    visible: itemDelegate.hasButton
                                    color: itemDelegate.isActiveCheck ? Config.activeIndicatorBg : "transparent"
                                    border.width: 1
                                    border.color: itemDelegate.isActiveCheck
                                        ? Config.activeIndicatorBg
                                        : Qt.alpha(Config.textColor, 0.45)

                                    // Radio inner dot
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: Config.activeIndicatorFg
                                        visible: itemDelegate.isRadio && itemDelegate.isChecked
                                    }

                                    // Checkbox checkmark or partial dash
                                    Text {
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        visible: !itemDelegate.isRadio && itemDelegate.isActiveCheck
                                        text: itemDelegate.isPartial ? "−" : "✓"
                                        color: Config.activeIndicatorFg
                                        font.family: Config.font
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                    }
                                }
                            }

                            // Label
                            Text {
                                textFormat: Text.PlainText
                                text: root.cleanLabel(itemDelegate.modelData?.text ?? "")
                                color: Config.textColor
                                font.family: Config.font
                                font.pixelSize: Config.fontSizeSmall
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            // Submenu Arrow
                            Text {
                                textFormat: Text.PlainText
                                visible: itemDelegate.hasSubMenu
                                text: "›"
                                color: Config.mutedColor
                                font.family: Config.font
                                font.pixelSize: 14
                            }
                        }

                        MouseArea {
                            id: itemMouse
                            anchors.fill: parent
                            hoverEnabled: !itemDelegate.isSeparator && itemDelegate.isEnabled
                            enabled: hoverEnabled
                            cursorShape: Qt.PointingHandCursor

                            onEntered: {
                                if (!itemDelegate.isSeparator && itemDelegate.isEnabled)
                                    root.focusedIndex = itemDelegate.index;
                            }
                            onExited: {
                                if (root.focusedIndex === itemDelegate.index)
                                    root.focusedIndex = -1;
                            }
                            onClicked: root.activateEntry(itemDelegate.modelData)
                        }
                    }
                }
            }
        }
    }
}
