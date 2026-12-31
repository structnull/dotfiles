pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.config
import qs.services

Singleton {
    id: root

    // ========================================================================
    // DND (DO NOT DISTURB)
    // ========================================================================

    property bool dndEnabled: false

    function clearActivePopups() {
        for (const wrapper of popups.slice())
            hidePopup(wrapper);
    }

    function _removeInternalWrapper(wrapper) {
        if (!wrapper)
            return;
        wrapper.popup = false;
        wrapper.expiresAtMs = 0;
        if (hoveredNotificationId === wrapper.notifId)
            hoveredNotificationId = -1;
        if (records.includes(wrapper))
            records = records.filter(item => item !== wrapper);
        _scheduleNextExpiry();
        wrapper.destroy();
    }

    function hidePopup(wrapper) {
        if (!wrapper || !wrapper.popup)
            return;
        wrapper.popup = false;
        wrapper.expiresAtMs = 0;
        if (hoveredNotificationId === wrapper.notifId)
            hoveredNotificationId = -1;
        if (wrapper.isInternal) {
            if (wrapper.internalTransient)
                _removeInternalWrapper(wrapper);
        } else if (wrapper.notification?.transient) {
            wrapper.notification.expire();
        }
        _scheduleNextExpiry();
    }

    function applyDndState(enabled: bool) {
        if (dndEnabled === enabled)
            return;

        dndEnabled = enabled;
        if (enabled)
            clearActivePopups();
    }

    function syncDndFromState() {
        const persisted = StateService.get("notifications.dnd", dndEnabled);
        applyDndState(persisted);
    }

    function toggleDnd() {
        setDnd(!dndEnabled);
    }

    function setDnd(enabled: bool) {
        applyDndState(enabled);
        StateService.set("notifications.dnd", dndEnabled);
    }

    Component.onCompleted: syncDndFromState()

    Connections {
        target: StateService

        function onStateLoaded() {
            root.syncDndFromState();
        }
    }

    // ========================================================================
    // NOTIFICATION LISTS & SHARED EXPIRY SCHEDULER
    // ========================================================================

    property list<NotifWrapper> records: []
    readonly property list<NotifWrapper> notifications: records.filter(
        n => n && (n.isInternal ? !n.internalTransient : (n.notification && !n.notification.transient))
    )
    readonly property list<NotifWrapper> popups: records.filter(n => n?.popup)
    readonly property int maxPopups: 5

    readonly property int count: notifications.length
    readonly property int activePopupCount: popups.length

    property int hoveredNotificationId: -1
    property int _nextInternalId: -100

    function _scheduleNextExpiry() {
        const now = Date.now();
        let nextDelay = -1;
        const activeList = popups.slice();
        for (let i = 0; i < activeList.length; ++i) {
            const w = activeList[i];
            if (!w || !w.popup || w.isPaused)
                continue;
            if (w.expiresAtMs <= 0) {
                if (w.remainingMs <= 0) {
                    hidePopup(w);
                    continue;
                }
                w.expiresAtMs = now + w.remainingMs;
            }
            const delay = w.expiresAtMs - now;
            if (delay <= 0) {
                w.remainingMs = 0;
                hidePopup(w);
                continue;
            }
            if (nextDelay < 0 || delay < nextDelay)
                nextDelay = delay;
        }

        if (nextDelay >= 0) {
            sharedExpiryTimer.interval = Math.max(16, Math.round(nextDelay));
            sharedExpiryTimer.restart();
        } else {
            sharedExpiryTimer.stop();
        }
    }

    function _pushWrapper(wrapper) {
        const now = Date.now();
        if (wrapper.popup && wrapper.remainingMs > 0)
            wrapper.expiresAtMs = now + wrapper.remainingMs;

        root.records.unshift(wrapper);
        while (root.popups.length > root.maxPopups)
            root.hidePopup(root.popups[root.popups.length - 1]);
        while (root.notifications.length > 100) {
            const oldest = root.notifications[root.notifications.length - 1];
            if (oldest.isInternal) {
                root._removeInternalWrapper(oldest);
            } else {
                const hadNotif = !!oldest.notification;
                oldest.notification?.dismiss();
                if (root.records.includes(oldest))
                    root.records = root.records.filter(item => item !== oldest);
                if (!hadNotif)
                    oldest.destroy();
            }
        }
        _scheduleNextExpiry();
    }

    // Single shared timer replaces up to 100 per-notification Timer QObjects
    Timer {
        id: sharedExpiryTimer
        repeat: false
        onTriggered: root._scheduleNextExpiry()
    }

    // ========================================================================
    // IN-PROCESS INTERNAL NOTIFICATIONS (ZERO notify-send SUBPROCESSES)
    // ========================================================================

    function postInternal(opts): int {
        const o = opts || ({});
        const transient = Boolean(o.transient);
        const showPopup = !root.dndEnabled;
        if (transient && !showPopup)
            return -1;

        const id = _nextInternalId--;
        const timeoutMs = (o.timeoutMs !== undefined && o.timeoutMs > 0)
            ? Math.round(o.timeoutMs)
            : Config.notifTimeout;

        const wrapper = notifComponent.createObject(root, {
            popup: showPopup,
            notification: null,
            internalId: id,
            internalSummary: String(o.summary || ""),
            internalBody: String(o.body || ""),
            internalAppName: String(o.appName || "Quickshell"),
            internalAppIcon: String(o.appIcon || ""),
            internalImage: String(o.image || ""),
            internalUrgency: (o.urgency !== undefined) ? o.urgency : 1,
            internalTimeoutMs: timeoutMs,
            internalTransient: transient
        });
        if (!wrapper)
            return -1;

        _pushWrapper(wrapper);
        return id;
    }

    // ========================================================================
    // NOTIFICATION SERVER
    // ========================================================================

    NotificationServer {
        id: server

        keepOnReload: true
        actionsSupported: true
        actionIconsSupported: false
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: notif => {
            const showPopup = !root.dndEnabled && !notif.lastGeneration;
            if (notif.transient && !showPopup)
                return;

            notif.tracked = true;
            const wrapper = notifComponent.createObject(root, {
                popup: showPopup,
                notification: notif
            });
            if (!wrapper) {
                notif.tracked = false;
                return;
            }

            root._pushWrapper(wrapper);
        }
    }

    // ========================================================================
    // WRAPPER COMPONENT
    // ========================================================================

    component NotifWrapper: QtObject {
        id: wrapper

        property bool popup: false
        property Notification notification: null
        readonly property bool isInternal: notification === null

        // Optional fields for zero-fork internal notifications
        property int internalId: -1
        property string internalSummary: ""
        property string internalBody: ""
        property string internalAppName: "Quickshell"
        property string internalAppIcon: ""
        property string internalImage: ""
        property int internalUrgency: 1
        property int internalTimeoutMs: Config.notifTimeout
        property bool internalTransient: false

        readonly property int totalTime: isInternal ? internalTimeoutMs : Config.notifTimeout
        property int remainingMs: totalTime
        property double expiresAtMs: 0
        readonly property bool isPaused: popup && root.hoveredNotificationId === notifId

        // Timestamp
        readonly property date time: new Date()
        function ageAt(now: date): string {
            const diff = now.getTime() - time.getTime();
            const minutes = Math.floor(diff / 60000);

            if (minutes < 1)
                return "now";
            if (minutes < 60)
                return minutes + "m ago";

            const hours = Math.floor(minutes / 60);
            if (hours < 24)
                return hours + "h ago";

            return Math.floor(hours / 24) + "d ago";
        }

        readonly property int notifId: isInternal ? internalId : (notification ? notification.id : -1)
        readonly property string summary: isInternal ? internalSummary : (notification ? (notification.summary || "") : "")
        readonly property string body: isInternal ? internalBody : (notification ? (notification.body || "") : "")
        readonly property string appIcon: isInternal ? internalAppIcon : (notification ? (notification.appIcon || "") : "")
        readonly property string appName: isInternal ? internalAppName : (notification ? (notification.appName || "System") : "System")
        readonly property string image: isInternal ? internalImage : (notification ? (notification.image || "") : "")
        readonly property int urgency: isInternal ? internalUrgency : (notification ? notification.urgency : 0)
        readonly property bool isUrgent: urgency === 2
        readonly property var actions: isInternal ? [] : (notification ? (notification.actions || []) : [])
        readonly property bool hasActions: actions && actions.length > 0

        readonly property Connections conn: Connections {
            target: wrapper.notification ? wrapper.notification.Retainable : null
            enabled: !wrapper.isInternal

            function onDropped(): void {
                wrapper.popup = false;
                wrapper.expiresAtMs = 0;
                if (root.hoveredNotificationId === wrapper.notifId)
                    root.hoveredNotificationId = -1;
                if (root.records.includes(wrapper))
                    root.records = root.records.filter(w => w !== wrapper);
                root._scheduleNextExpiry();
            }

            function onAboutToDestroy(): void {
                wrapper.destroy();
            }
        }
    }

    Component {
        id: notifComponent
        NotifWrapper {}
    }

    // ========================================================================
    // PUBLIC FUNCTIONS
    // ========================================================================

    function _updateHoverPause(prevId: int, nextId: int) {
        const now = Date.now();
        if (prevId !== -1 && prevId !== nextId) {
            const prev = popups.find(w => w.notifId === prevId);
            if (prev && prev.popup && prev.remainingMs > 0)
                prev.expiresAtMs = now + prev.remainingMs;
        }
        if (nextId !== -1 && nextId !== prevId) {
            const next = popups.find(w => w.notifId === nextId);
            if (next && next.popup && next.expiresAtMs > 0) {
                next.remainingMs = Math.max(0, Math.round(next.expiresAtMs - now));
                next.expiresAtMs = 0;
            }
        }
        _scheduleNextExpiry();
    }

    function setHovered(notifId) {
        const prev = hoveredNotificationId;
        hoveredNotificationId = notifId;
        _updateHoverPause(prev, notifId);
    }

    function clearHovered() {
        const prev = hoveredNotificationId;
        hoveredNotificationId = -1;
        _updateHoverPause(prev, -1);
    }

    function expireNotification(notifId) {
        hidePopup(popups.find(wrapper => wrapper.notifId === notifId));
    }

    function removeNotification(notifId) {
        const wrapper = records.find(item => item.notifId === notifId);
        if (!wrapper)
            return;
        if (wrapper.isInternal)
            _removeInternalWrapper(wrapper);
        else
            wrapper.notification?.dismiss();
    }

    function clearAll() {
        const toRemove = notifications.slice();
        for (const wrapper of toRemove) {
            if (!wrapper)
                continue;
            if (wrapper.isInternal)
                _removeInternalWrapper(wrapper);
            else if (wrapper.notification)
                wrapper.notification.dismiss();
        }
    }

    // ========================================================================
    // ICON HELPER
    // ========================================================================

    function getIconSource(appIcon, image) {
        if (image && image !== "") {
            if (image.startsWith("/"))
                return "file://" + image;
            if (image.startsWith("file://") || image.startsWith("image://"))
                return image;
            return image;
        }

        if (appIcon && appIcon !== "") {
            if (appIcon.startsWith("/"))
                return "file://" + appIcon;
            if (appIcon.startsWith("file://") || appIcon.startsWith("image://"))
                return appIcon;
            return Quickshell.iconPath(appIcon);
        }

        return "";
    }
}
