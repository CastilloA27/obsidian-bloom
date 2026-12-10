import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Modules.Plugins

// Control-center tile for Game Mode. The state lives in the Lua glue (~/.local/state/obsidian-bloom/gamemode);
// clicking asks Hyprland to switch it, the tile follows the state file.
PluginComponent {
    id: root

    readonly property string stateFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/obsidian-bloom/gamemode"
    property bool on: false

    FileView {
        id: state
        path: root.stateFile
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.on = text().trim() === "on"
        onLoadFailed: root.on = false
    }
    // The file may not exist before the first switch, so also re-read shortly after a click
    Timer { id: recheck; interval: 400; onTriggered: state.reload() }

    ccWidgetIcon: "sports_esports"
    ccWidgetPrimaryText: "Game Mode"
    ccWidgetSecondaryText: root.on ? "On" : "Off"
    ccWidgetIsActive: root.on

    onCcWidgetToggled: {
        Quickshell.execDetached(["hyprctl", "eval", "OB.toggle_game_mode()"]);
        recheck.restart();
    }
}
