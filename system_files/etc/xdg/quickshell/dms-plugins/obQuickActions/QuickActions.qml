import QtQuick
import Quickshell

// Quick-action row for the launcher's main view (SPEC launcher mockup: Screenshot, Lock, Color Picker,
// Clipboard). Shown without a trigger word; while typing, an action stays only if its name matches.
QtObject {
    id: root

    property var pluginService: null
    property string trigger: ""

    signal itemsChanged

    readonly property var actions: [
        { name: "Screenshot", icon: "material:photo_camera", comment: "Select a region", cmd: ["dms", "screenshot", "region"] },
        { name: "Lock", icon: "material:lock", comment: "Lock the screen", cmd: ["dms", "ipc", "call", "lock", "lock"] },
        { name: "Color Picker", icon: "material:colorize", comment: "Pick a color on screen", cmd: ["dms", "ipc", "call", "color-picker", "open"] },
        { name: "Clipboard", icon: "material:content_paste", comment: "Clipboard history", cmd: ["dms", "ipc", "call", "clipboard", "open"] }
    ]

    function getItems(query) {
        const q = (query || "").toLowerCase().trim();
        return actions.filter(a => q.length === 0 || a.name.toLowerCase().includes(q)).map(a => ({
            name: a.name,
            icon: a.icon,
            comment: a.comment,
            categories: ["Quick actions"],
            action: "run:" + JSON.stringify(a.cmd)
        }));
    }

    function executeItem(item) {
        if (!item?.action || !item.action.startsWith("run:"))
            return;
        // Let the launcher close first so screenshots and the picker don't capture it
        const cmd = JSON.parse(item.action.slice(4));
        Quickshell.execDetached(["sh", "-c", "sleep 0.25; exec \"$0\" \"$@\""].concat(cmd));
    }

    function getContextMenuActions(item) {
        return [];
    }
}
