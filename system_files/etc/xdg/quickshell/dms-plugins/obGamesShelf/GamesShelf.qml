import QtQuick
import Quickshell
import Quickshell.Io

// Games shelf for the DMS launcher. The game list comes from
// /usr/libexec/obsidian-bloom/list-games (read-only scan of Steam + Heroic).
QtObject {
    id: root

    property var pluginService: null
    property string trigger: ""
    // Last scan, read synchronously so the launcher's first view already has the shelf
    readonly property string cachePath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/obsidian-bloom/games.json"
    property FileView cache: FileView {
        path: root.cachePath
        blockLoading: true
        printErrors: false
    }
    property var games: {
        try {
            return JSON.parse(cache.text() || "[]");
        } catch (e) {
            return [];
        }
    }

    // Study Mode hides the shelf immediately (the scan also returns nothing while it is on)
    property FileView studyMode: FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/obsidian-bloom/studymode"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    signal itemsChanged

    // Fresh scan in the background; writes the cache, then asks the launcher to refresh
    property Process scan: Process {
        command: ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && /usr/libexec/obsidian-bloom/list-games | tee \"$1.tmp\" && mv \"$1.tmp\" \"$1\"", "sh", root.cachePath]
        stdout: StdioCollector {
            onStreamFinished: {
                let fresh;
                try {
                    fresh = JSON.parse(text);
                } catch (e) {
                    return;
                }
                if (JSON.stringify(fresh) === JSON.stringify(root.games))
                    return;
                root.games = fresh;
                root.itemsChanged();
                if (root.pluginService && root.pluginService.requestLauncherUpdate)
                    root.pluginService.requestLauncherUpdate("obGamesShelf");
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
        if ((studyMode.text() || "").trim() === "on")
            return [];
        const q = (query || "").toLowerCase().trim();
        if (q.length === 0)
            refresh();  // pick up games installed since the last open
        // "gam", "game", "games": the whole shelf (as in the launcher mockup); otherwise match by name
        const wholeShelf = q.length === 0 || (q.length >= 2 && "games".startsWith(q));
        return games.filter(g => wholeShelf || g.name.toLowerCase().includes(q)).map(toItem);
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
