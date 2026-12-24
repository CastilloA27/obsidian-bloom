import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Services

// Study Mode's detail panel: start a focus timer, or pause / extend / stop the running one (hypr/focus.lua).
Column {
    id: panel
    spacing: Theme.spacingM
    property int minutes: 25
    readonly property int rest: minutes >= 45 ? 10 : (minutes >= 15 ? 5 : 0)   // break after the sprint; 5 matches the tracker
    property bool studyOn: false

    component Chip: Rectangle {
        id: chip
        property string label: ""
        property string icon: ""
        property bool strong: false
        property bool chosen: false
        signal clicked
        height: 40
        radius: Theme.cornerRadius
        color: strong ? Theme.primary : (chosen ? Theme.withAlpha(Theme.primary, 0.22) : Theme.withAlpha(Theme.chipSurface, area.containsMouse ? 1 : 0.5))
        border.width: chosen ? 1.5 : 0
        border.color: Theme.primary
        scale: area.pressed ? 0.96 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Row {
            anchors.centerIn: parent
            spacing: Theme.spacingXS
            DIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: chip.icon !== ""
                name: chip.icon
                size: 18
                filled: true
                color: chip.strong ? Theme.primaryText : Theme.surfaceText
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: chip.label !== ""
                text: chip.label
                color: chip.strong ? Theme.primaryText : Theme.surfaceText
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.Medium
            }
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.clicked() }
    }

    // The small tile opens this panel instead of switching, so the plain on/off switch lives here
    DToggle {
        width: parent.width
        text: "Study Mode"
        description: "Notifications muted, games blocked, instant replay paused"
        checked: panel.studyOn
        onToggled: on => ObFocusTimer.call("OB.set_study_mode(" + on + ")")
    }

    // Pick a length
    Row {
        id: presets
        width: parent.width
        spacing: Theme.spacingS
        visible: !ObFocusTimer.active
        Repeater {
            model: [15, 25, 45, 60]
            Chip {
                required property int modelData
                width: (presets.width - presets.spacing * 3) / 4
                label: modelData + " min"
                chosen: panel.minutes === modelData
                onClicked: panel.minutes = modelData
            }
        }
    }
    Row {
        id: startRow
        width: parent.width
        spacing: Theme.spacingS
        visible: !ObFocusTimer.active
        Chip { width: 48; icon: "remove"; onClicked: panel.minutes = Math.max(5, panel.minutes - 5) }
        Chip {
            width: startRow.width - 96 - startRow.spacing * 2
            strong: true
            icon: "play_arrow"
            label: "Start " + panel.minutes + " min"
            onClicked: ObFocusTimer.call("OB.focus_start(" + panel.minutes + "," + panel.rest + ")")
        }
        Chip { width: 48; icon: "add"; onClicked: panel.minutes = Math.min(180, panel.minutes + 5) }
    }

    // Running
    StyledText {
        visible: ObFocusTimer.active
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: ObFocusTimer.done ? "Done" : ObFocusTimer.label
        color: ObFocusTimer.paused ? Theme.surfaceVariantText : Theme.surfaceText
        font.pixelSize: 44
        font.weight: Font.Light
        font.features: ({ "tnum": 1 })
    }
    Rectangle {
        visible: ObFocusTimer.active
        width: parent.width
        height: 6
        radius: 3
        color: Theme.withAlpha(Theme.primary, 0.22)
        Rectangle {
            width: Math.max(height, parent.width * ObFocusTimer.fraction)
            height: parent.height
            radius: 3
            color: Theme.primary
            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        }
    }
    Row {
        id: runRow
        width: parent.width
        spacing: Theme.spacingS
        visible: ObFocusTimer.running || ObFocusTimer.paused
        readonly property real w: (width - spacing * 2) / 3
        Chip { width: runRow.w; strong: true; icon: ObFocusTimer.paused ? "play_arrow" : "pause"; label: ObFocusTimer.paused ? "Continue" : "Pause"; onClicked: ObFocusTimer.call("OB.focus_pause()") }
        Chip { width: runRow.w; icon: "add"; label: "5 min"; onClicked: ObFocusTimer.call("OB.focus_add(5)") }
        Chip { width: runRow.w; icon: "stop"; label: "Stop"; onClicked: ObFocusTimer.call("OB.focus_stop()") }
    }

    StyledText {
        width: parent.width
        wrapMode: Text.WordWrap
        text: ObFocusTimer.active ? "Click the countdown in the island to pause it, middle-click to stop." : (panel.rest > 0 ? "A " + panel.rest + " minute break follows by itself. " : "") + "The timer counts down in the island. Study Mode comes on with it and goes off when it ends."
        color: Theme.surfaceVariantText
        font.pixelSize: Theme.fontSizeSmall
    }
}
