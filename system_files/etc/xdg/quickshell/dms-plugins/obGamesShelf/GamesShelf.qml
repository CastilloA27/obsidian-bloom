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

    // Per-game switches (hypr/games.lua applies them the next time the game opens)
    property FileView profiles: FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/obsidian-bloom/games.conf"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    readonly property var switches: [
        { key: "monitor", on: "main", off: "keep", icon: "monitor", text: "Open on the gaming monitor" },
        { key: "vrr", on: "on", off: "off", icon: "sync", text: "Adaptive sync (VRR)" },
        { key: "tearing", on: "on", off: "off", icon: "bolt", text: "Tearing (less delay, not for HDR)" },
        { key: "game_mode", on: "on", off: "off", icon: "sports_esports", text: "Game Mode" },
        { key: "pause_downloads", on: "on", off: "off", icon: "downloading", text: "Pause downloads" }
    ]

    function setting(profile, key, fallback) {
        let section = "", own, general;
        for (const line of (profiles.text() || "").split("\n")) {
            const head = line.match(/^\s*\[(.+)\]\s*$/);
            const pair = line.match(/^\s*(\w+)\s*=\s*(\S+)\s*$/);
            if (head)
                section = head[1].toLowerCase();
            else if (pair && pair[1] === key && section === profile)
                own = pair[2];
            else if (pair && pair[1] === key && section === "default")
                general = pair[2];
        }
        return own ?? general ?? fallback;
    }

    signal itemsChanged

    // Fresh scan in the background; writes the cache, then asks the launcher to refresh. The first pass is quick; the
    // second also downloads cover art that isn't stored yet.
    property string pass: "--refresh"
    property Process scan: Process {
        command: ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && /usr/libexec/obsidian-bloom/list-games $2 | tee \"$1.tmp\" && mv \"$1.tmp\" \"$1\"", "sh", root.cachePath, root.pass]
        onExited: {
            const again = root.pass === "--refresh";
            root.pass = again ? "--covers" : "--refresh";
            if (again)
                Qt.callLater(() => root.scan.running = true);
        }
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
            comment: g.source + (g.anticheat === "blocked" ? " · needs Windows (" + g.anticheats + ")" : ""),
            categories: ["Games"],
            imageUrl: g.image || "",
            action: "launch:" + JSON.stringify(g.launch),
            profile: g.profile || "",
            // the tile's pill (dms-patches/tile-badge.py)
            obBadge: g.anticheat === "blocked" ? "Windows only" : g.anticheat === "ok" ? "Anti-cheat OK" : "",
            obBadgeGood: g.anticheat === "ok"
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

    // Right-click a game: its own switches (a tick means on)
    function getContextMenuActions(item) {
        if (!item?.profile)
            return [];
        const windows = item.obBadge && !item.obBadgeGood ? [{
            icon: "restart_alt",
            text: "Restart to Windows to play",   // asks first, then for the password; next boot only
            closeLauncher: true,
            action: () => Quickshell.execDetached(["/usr/bin/obsidian-bloom-boot-windows"])
        }] : [];
        return windows.concat(switches.map(o => {
            let value = setting(item.profile, o.key, o.key === "tearing" ? "auto" : o.on);
            if (value === "auto")  // the same choice as hypr/games.lua makes
                value = item.profile.toLowerCase().includes("fortnite") || setting(item.profile, "vrr", "on") === "off" ? "on" : "off";
            const on = value !== o.off;
            return {
                icon: on ? "check" : o.icon,
                text: o.text + (on ? ": on" : ": off"),
                closeLauncher: false,
                action: () => Quickshell.execDetached(["/usr/libexec/obsidian-bloom/game-profile", "set", item.profile, o.key, on ? o.off : o.on])
            };
        }));
    }
}
