import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Modules.Plugins

// Control-centre tile: click to cycle the bundled wallpaper style. The style comes from
// /usr/libexec/obsidian-bloom/wallpaper-style, which keeps the current day/night half.
PluginComponent {
    id: root

    readonly property var names: ({ fluid: "Fluid", ink: "Ink", lava: "Lava lamp", still: "Still", custom: "Your picture" })
    property string style: "fluid"

    Process {
        id: query
        command: ["/usr/libexec/obsidian-bloom/wallpaper-style"]
        stdout: StdioCollector { onStreamFinished: root.style = text.trim() || root.style }
    }
    Process {
        id: cycle
        command: ["/usr/libexec/obsidian-bloom/wallpaper-style", "next"]
        stdout: StdioCollector { onStreamFinished: root.style = text.trim() || root.style }
    }
    Component.onCompleted: query.running = true

    ccWidgetIcon: "wallpaper"
    ccWidgetPrimaryText: "Wallpaper"
    ccWidgetSecondaryText: root.names[root.style] || root.style
    ccWidgetIsActive: root.style !== "still" && root.style !== "custom"

    onCcWidgetToggled: { if (!cycle.running) cycle.running = true }
}
