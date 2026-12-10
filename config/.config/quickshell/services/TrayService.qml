pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

Singleton {
    id: root

    // Docs v0.2.1: SystemTray.items is ObjectModel<SystemTrayItem>.
    // Use .values for a reactive list in normal QML bindings/repeaters.
    readonly property var itemsModel: SystemTray.items
    // Keeps reference to the currently open menu to ensure only 1 exists in the entire system
    property var activeMenu: null

    // --- ICON LOGIC ---
    function getIconSource(iconString) {
        if (!iconString)
            return Quickshell.iconPath("image-missing");

        // Docs v0.2.1: SystemTrayItem.icon can be used directly as an Image source.
        return iconString;
    }

    // Resolves menu item icon source, returning empty string for missing icons
    function getMenuIconSource(iconString) {
        if (!iconString || iconString === "")
            return "";

        return getIconSource(iconString);
    }

    function registerActiveMenu(menuInstance) {
        if (activeMenu && activeMenu !== menuInstance) {
            // If there is already an open menu and we try to open another, close the previous one
            if (typeof activeMenu.close === "function")
                activeMenu.close();
            else
                activeMenu.visible = false;
        }
        activeMenu = menuInstance;
    }

    function unregisterActiveMenu(menuInstance) {
        if (activeMenu === menuInstance)
            activeMenu = null;
    }

}
