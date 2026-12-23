import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Modules.Plugins
import qs.Services

// Control-center tile for Study Mode. The state lives in the Lua glue (~/.local/state/obsidian-bloom/studymode);
// clicking asks Hyprland to switch it, the tile follows the state file. Its detail panel is the focus timer.
PluginComponent {
    id: root

    readonly property string stateFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/obsidian-bloom/studymode"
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

    ccWidgetIcon: "school"
    ccWidgetPrimaryText: "Study Mode"
    ccWidgetSecondaryText: ObFocusTimer.running || ObFocusTimer.paused ? ObFocusTimer.label + (ObFocusTimer.paused ? " paused" : " left") : (root.on ? "On" : "Off")
    ccWidgetIsActive: root.on

    onCcWidgetToggled: {
        Quickshell.execDetached(["hyprctl", "eval", "OB.toggle_study_mode()"]);
        recheck.restart();
    }

    ccDetailHeight: 262
    ccDetailContent: Component {
        Rectangle {
            implicitHeight: inner.implicitHeight + Theme.spacingM * 2
            radius: Theme.cornerRadius
            color: Theme.cardSurface
            FocusPanel { id: inner; studyOn: root.on; anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.spacingM } }
        }
    }
}
