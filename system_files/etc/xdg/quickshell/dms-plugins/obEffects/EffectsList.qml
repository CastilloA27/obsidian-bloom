import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets

// Every effect from effects.lua with its switch. The Lua side owns the state and writes
// ~/.local/state/obsidian-bloom/effects.json; flipping a switch asks Hyprland to change it.
Column {
    id: list
    spacing: Theme.spacingXS

    readonly property string catalog: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/obsidian-bloom/effects.json"
    property var effects: []
    readonly property int onCount: effects.filter(e => e.on).length

    function call(code) {
        Quickshell.execDetached(["hyprctl", "eval", code]);
    }

    FileView {
        path: list.catalog
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                list.effects = JSON.parse(text()).effects || [];
            } catch (e) {
                list.effects = [];
            }
        }
    }

    // Animation packs (hypr/motion.lua)
    property var motion: ({})
    FileView {
        path: list.catalog.replace("effects.json", "motion-pack.json")
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { list.motion = JSON.parse(text()); } catch (e) {} }
    }
    StyledText {
        visible: packs.visible
        text: "Animations"
        leftPadding: Theme.spacingM
        color: Theme.surfaceText
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.Medium
    }
    Row {
        id: packs
        width: parent.width
        spacing: Theme.spacingS
        bottomPadding: Theme.spacingS
        visible: (list.motion.packs || []).length > 0
        Repeater {
            model: list.motion.packs || []
            Rectangle {
                required property var modelData
                readonly property bool on: list.motion.id === modelData.id
                width: (packs.width - packs.spacing * 2) / 3
                height: packText.implicitHeight + Theme.spacingM * 2
                radius: Theme.cornerRadius
                color: on ? Theme.withAlpha(Theme.primary, 0.22) : Theme.withAlpha(Theme.chipSurface, packArea.containsMouse ? 1 : 0.5)
                border.width: on ? 1.5 : 0
                border.color: Theme.primary
                Column {
                    id: packText
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.spacingM }
                    spacing: 2
                    StyledText {
                        text: modelData.name
                        color: Theme.surfaceText
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.Medium
                    }
                    StyledText {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: modelData.desc
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
                MouseArea {
                    id: packArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: list.call("OB.set_motion('" + modelData.id + "')")
                }
            }
        }
    }

    StyledText {
        width: parent.width
        wrapMode: Text.WordWrap
        visible: list.effects.length === 0
        text: "Effects load with the Obsidian Bloom session."
        color: Theme.surfaceVariantText
        font.pixelSize: Theme.fontSizeSmall
    }

    Repeater {
        model: list.effects
        DToggle {
            required property var modelData
            width: list.width
            text: modelData.name
            description: modelData.desc
            checked: modelData.on
            onToggled: (on) => list.call("OB.set_effect('" + modelData.id + "', " + (on ? "true" : "false") + ")")
        }
    }

    Row {
        spacing: Theme.spacingS
        topPadding: Theme.spacingS
        visible: list.effects.length > 0
        Repeater {
            model: [
                { label: "All on", code: "OB.set_all_effects(true)" },
                { label: "All off", code: "OB.set_all_effects(false)" },
                { label: "Defaults", code: "OB.reset_effects()" }
            ]
            Rectangle {
                required property var modelData
                width: lbl.implicitWidth + Theme.spacingL * 2
                height: 34
                radius: height / 2
                color: area.containsMouse ? Theme.chipSurface : Theme.withAlpha(Theme.chipSurface, 0.5)
                StyledText {
                    id: lbl
                    anchors.centerIn: parent
                    text: modelData.label
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeSmall
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: list.call(modelData.code)
                }
            }
        }
    }

    StyledText {
        width: parent.width
        wrapMode: Text.WordWrap
        topPadding: Theme.spacingXS
        visible: list.effects.length > 0
        text: "All effects pause while Game Mode is on."
        color: Theme.surfaceVariantText
        font.pixelSize: Theme.fontSizeSmall
    }
}
