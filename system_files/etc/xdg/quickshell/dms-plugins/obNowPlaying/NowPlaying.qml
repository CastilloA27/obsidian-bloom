import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins

// Spec mockup (lock screen, bottom left): art, title, artist, prev / play / next, thin accent progress.
// Hidden when nothing is playing, so the lock screen stays clean.
DesktopPluginComponent {
    id: root
    widgetWidth: 360
    widgetHeight: 96
    minWidth: 260
    minHeight: 80

    readonly property var player: MprisController.activePlayer
    readonly property bool playing: player?.playbackState === MprisPlaybackState.Playing
    readonly property real length: MprisController.activePlayerStableLength > 0 ? MprisController.activePlayerStableLength : (player?.length ?? 0)
    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, (player?.position ?? 0) / length)) : 0
    readonly property string art: TrackArtService.resolvedArtUrl || player?.trackArtUrl || ""

    Component.onCompleted: MprisController.addPositionRef()
    Component.onDestruction: MprisController.removePositionRef()

    Timer {
        interval: 1000
        repeat: true
        running: root.playing && root.visible
        onTriggered: MprisController.refreshPosition(root.player)
    }

    Item {
        id: card
        anchors.fill: parent
        opacity: root.player ? 1 : 0
        scale: root.player ? 1 : 0.96
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }

        RectangularShadow {
            anchors.fill: bg
            radius: bg.radius
            blur: 30
            spread: 0
            color: Qt.rgba(0, 0, 0, 0.45)
        }

        Rectangle {
            id: bg
            anchors.fill: parent
            radius: 18
            color: Theme.withAlpha(Theme.surfaceContainer, 0.72)
            border.width: 1
            border.color: Theme.withAlpha(Theme.outline, 0.35)
        }

        Rectangle {
            id: artBox
            width: parent.height - 24
            height: width
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            radius: 12
            color: Theme.primaryContainer
            clip: true

            Image {
                id: artImg
                anchors.fill: parent
                source: root.art
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }
            Rectangle { id: artMask; anchors.fill: parent; radius: 12; visible: false; layer.enabled: true }
            MultiEffect {
                anchors.fill: parent
                source: artImg
                maskEnabled: true
                maskSource: artMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
                visible: artImg.status === Image.Ready
            }
            DIcon {
                anchors.centerIn: parent
                name: "music_note"
                size: parent.width * 0.45
                color: Theme.primary
                visible: artImg.status !== Image.Ready
            }
        }

        Column {
            anchors.left: artBox.right
            anchors.leftMargin: 14
            anchors.right: controls.left
            anchors.rightMargin: 10
            anchors.top: artBox.top
            anchors.topMargin: 6
            spacing: 2

            Text {
                width: parent.width
                text: MprisController.stableTitle || root.player?.trackTitle || I18n.tr("Unknown")
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: 15
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: MprisController.stableArtist || root.player?.trackArtist || (root.player?.identity ?? "")
                color: Theme.surfaceVariantText
                font.family: Theme.fontFamily
                font.pixelSize: 13
                elide: Text.ElideRight
            }
        }

        Row {
            id: controls
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.top: artBox.top
            anchors.topMargin: 4
            spacing: 6

            Repeater {
                model: [
                    { icon: "skip_previous", act: "prev" },
                    { icon: root.playing ? "pause" : "play_arrow", act: "play" },
                    { icon: "skip_next", act: "next" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    width: 32
                    height: 32
                    radius: 16
                    color: hover.hovered ? Theme.withAlpha(Theme.primary, 0.18) : "transparent"
                    Behavior on color { ColorAnimation { duration: 140 } }
                    DIcon {
                        anchors.centerIn: parent
                        name: parent.modelData.icon
                        size: parent.modelData.act === "play" ? 26 : 22
                        color: Theme.surfaceText
                    }
                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            const p = root.player;
                            if (!p) return;
                            if (parent.modelData.act === "prev") MprisController.previousOrRewind();
                            else if (parent.modelData.act === "next") p.next();
                            else p.togglePlaying();
                        }
                    }
                }
            }
        }

        Rectangle {
            id: track
            anchors.left: artBox.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.bottom: artBox.bottom
            anchors.bottomMargin: 6
            height: 4
            radius: 2
            color: Theme.withAlpha(Theme.surfaceText, 0.15)

            Rectangle {
                width: parent.width * root.progress
                height: parent.height
                radius: 2
                color: Theme.primary
                Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.Linear } }
            }
        }
    }
}
