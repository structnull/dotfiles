pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    property var activePopup: null

    function registerOpen(popup) {
        if (!popup)
            return;
        if (activePopup && activePopup !== popup) {
            const prev = activePopup;
            activePopup = popup;
            if (typeof prev.handoffClose === "function")
                prev.handoffClose();
            else if (typeof prev.closeWindow === "function")
                prev.closeWindow();
            else if (typeof prev.close === "function")
                prev.close();
            else
                prev.visible = false;
            return;
        }
        activePopup = popup;
    }

    function unregister(popup) {
        if (activePopup === popup)
            activePopup = null;
    }
}
