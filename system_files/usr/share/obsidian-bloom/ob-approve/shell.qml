// ob-approve: the approval dialog for ob-mcp's root-level tools (desktop root_command, phone su).
// Shows every field in full; Allow stays disabled for 5 s so the owner has to read; Deny after 60 s.
// Exit code: 0 = Allow, 1 = Deny / closed / timed out. Fields come in as environment variables
// (OB_APPROVE_TITLE, _COMMAND, _WHY, _EFFECTS, _RISKS, _UNDO), never parsed as code.
// Run: qs -p /usr/share/obsidian-bloom/ob-approve
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

ShellRoot {
    id: root
    readonly property string title: Quickshell.env("OB_APPROVE_TITLE") || "Claude asks to run a command as root"
    readonly property var fields: [
        { label: "Command (exactly what runs)", value: Quickshell.env("OB_APPROVE_COMMAND") || "", mono: true },
        { label: "Why", value: Quickshell.env("OB_APPROVE_WHY") || "" },
        { label: "What it changes", value: Quickshell.env("OB_APPROVE_EFFECTS") || "" },
        { label: "Worst case", value: Quickshell.env("OB_APPROVE_RISKS") || "" },
        { label: "How to undo", value: Quickshell.env("OB_APPROVE_UNDO") || "" }
    ]
    property int readLeft: 5
    property int denyLeft: 60
    property bool decided: false

    function decide(allow) {
        if (decided) return;
        decided = true;
        if (allow) console.info("OB_APPROVE_ALLOW");   // ob-mcp checks this token AND the exit code
        Qt.callLater(() => Qt.exit(allow ? 0 : 1));
    }

    Timer {
        interval: 1000; repeat: true; running: true
        onTriggered: {
            if (root.readLeft > 0) root.readLeft--;
            if (--root.denyLeft <= 0) root.decide(false);
        }
    }

    FloatingWindow {
        id: win
        visible: true
        title: "Claude: approval needed"
        color: "#0e0b14"
        implicitWidth: 760
        implicitHeight: Math.min(820, body.implicitHeight + 40)
        onVisibleChanged: if (!visible) root.decide(false)

        ColumnLayout {
            id: body
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            Text {
                text: root.title
                textFormat: Text.PlainText
                color: "#f1e9ff"; font.pixelSize: 20; font.weight: Font.DemiBold; font.family: "Inter"
                wrapMode: Text.Wrap; Layout.fillWidth: true
            }
            Text {
                text: "Read all five fields. Nothing runs unless you press Allow" + (Quickshell.env("OB_APPROVE_PKEXEC") === "1"
                      ? " and then type your password." : ".")
                color: "#b9a8d4"; font.pixelSize: 13; font.family: "Inter"; wrapMode: Text.Wrap; Layout.fillWidth: true
            }

            ScrollView {
                Layout.fillWidth: true; Layout.fillHeight: true
                Layout.preferredHeight: col.implicitHeight
                clip: true
                ColumnLayout {
                    id: col
                    width: win.width - 40
                    spacing: 10
                    Repeater {
                        model: root.fields
                        delegate: ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 3
                            Text { text: modelData.label; color: "#c07cff"; font.pixelSize: 12; font.weight: Font.DemiBold; font.family: "Inter" }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: v.implicitHeight + 16
                                radius: 8; color: "#1a1424"; border.color: modelData.mono ? "#A020F0" : "#2c2338"; border.width: 1
                                TextEdit {
                                    id: v
                                    anchors.fill: parent; anchors.margins: 8
                                    text: modelData.value || "(missing)"
                                    readOnly: true; selectByMouse: true
                                    textFormat: TextEdit.PlainText   // never render a command as rich text
                                    wrapMode: TextEdit.WrapAnywhere
                                    color: modelData.value ? "#ece6f5" : "#ff6b6b"
                                    font.pixelSize: modelData.mono ? 13 : 14
                                    font.family: modelData.mono ? "JetBrains Mono" : "Inter"
                                }
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Item { Layout.fillWidth: true }
                Button {
                    text: "Deny (" + root.denyLeft + " s)"
                    onClicked: root.decide(false)
                    focus: true
                    Keys.onEscapePressed: root.decide(false)
                }
                Button {
                    text: root.readLeft > 0 ? "Allow (read first: " + root.readLeft + ")" : "Allow"
                    enabled: root.readLeft === 0
                    onClicked: root.decide(true)
                }
            }
        }
    }
}
