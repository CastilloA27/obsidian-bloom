import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins

// Control-center tile for the firewall (firewalld). Click = on/off. Turning it off only lasts until the next
// restart (the service stays enabled), so a forgotten "off" can't stick. Both directions ask for the password
// (polkit). The detail view shows the zone and opens the full firewall settings (firewall-config).
PluginComponent {
    id: root

    property bool on: true
    property bool busy: false
    property string zone: ""

    Process {
        id: check
        command: ["sh", "-c", "systemctl is-active firewalld; firewall-cmd --get-default-zone 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                root.on = lines[0] === "active";
                root.zone = lines.length > 1 ? lines[1] : "";
            }
        }
    }
    Process {
        id: toggle
        onExited: (code) => {
            root.busy = false;
            check.running = true;
            if (code !== 0)
                ToastService.showWarning("Firewall unchanged", "The password prompt was cancelled or failed.");
        }
    }
    Timer { interval: 15000; running: true; repeat: true; triggeredOnStart: true; onTriggered: check.running = true }

    ccWidgetIcon: root.on ? "shield" : "remove_moderator"
    ccWidgetPrimaryText: "Firewall"
    ccWidgetSecondaryText: root.busy ? "…" : (root.on ? (root.zone ? "On · " + root.zone : "On") : "Off until restart")
    ccWidgetIsActive: root.on

    onCcWidgetToggled: {
        if (root.busy)
            return;
        root.busy = true;
        toggle.command = ["systemctl", root.on ? "stop" : "start", "firewalld"];
        toggle.running = true;
    }

    ccDetailContent: Component {
        Rectangle {
            implicitHeight: col.implicitHeight + Theme.spacingM * 2
            radius: Theme.cornerRadius
            color: Theme.cardSurface

            Column {
                id: col
                anchors.fill: parent
                anchors.margins: Theme.spacingM
                spacing: Theme.spacingS

                StyledText {
                    text: root.on ? "Firewall is on" : "Firewall is off"
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Theme.fontWeightMedium
                    color: Theme.surfaceText
                }
                StyledText {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: root.on ? ("Zone: " + (root.zone || "unknown") + ". Incoming connections are blocked unless a rule allows them.")
                                  : "Off until you turn it on or restart. Turn it back on when you're done testing."
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                }
                Rectangle {
                    width: parent.width
                    height: 40
                    radius: Theme.cornerRadius
                    color: openArea.containsMouse ? Theme.chipSurface : Theme.withAlpha(Theme.chipSurface, 0.5)
                    StyledText {
                        anchors.centerIn: parent
                        text: "Open firewall settings"
                        color: Theme.surfaceText
                    }
                    MouseArea {
                        id: openArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(["firewall-config"])
                    }
                }
            }
        }
    }
}
