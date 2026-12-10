import QtQuick
import Quickshell
import Quickshell.Io

// Games shelf for the DMS launcher. The game list comes from
// /usr/libexec/obsidian-bloom/list-games (read-only scan of Steam + Heroic).
QtObject {
    id: root

    property var pluginService: null
    property string trigger: "games"
    property var games: []

    signal itemsChanged

    property Process scan: Process {
        command: ["/usr/libexec/obsidian-bloom/list-games"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.games = JSON.parse(text);
                } catch (e) {
                    root.games = [];
                }
                root.itemsChanged();
            }
        }
    }

    function refresh() {
        if (!scan.running)
            scan.running = true;
    }

    Component.onCompleted: refresh()

    function toItem(g) {
        return {
            name: g.name,
            icon: "material:sports_esports",
            comment: g.source,
            categories: ["Games"],
            imageUrl: g.image || "",
            action: "launch:" + JSON.stringify(g.launch)
        };
    }

    function getItems(query) {
        const q = (query || "").toLowerCase().trim();
        if (q.length === 0)
            refresh();  // pick up games installed since the last open
        return games.filter(g => q.length === 0 || g.name.toLowerCase().includes(q)).map(toItem);
    }

    function executeItem(item) {
        if (!item?.action || !item.action.startsWith("launch:"))
            return;
        try {
            Quickshell.execDetached(JSON.parse(item.action.slice(7)));
        } catch (e) {
            console.warn("obGamesShelf: bad launch command", e);
        }
    }

    function getContextMenuActions(item) {
        return [];
    }
}
