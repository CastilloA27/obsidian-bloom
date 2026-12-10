import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import qs.Common
import qs.Modules.Plugins

// Icons for everything in ~/Desktop, laid out top-to-bottom then left-to-right
// like a classic desktop. Click selects, double-click opens. No background:
// the icons sit straight on the wallpaper. Resize the widget in DMS edit mode.
DesktopPluginComponent {
    id: root

    minWidth: 110
    minHeight: 110

    readonly property string desktopDir: (Quickshell.env("XDG_DESKTOP_DIR") || (Quickshell.env("HOME") + "/Desktop"))
    readonly property int cell: 96
    property string selected: ""

    function iconFor(name, isDir) {
        if (isDir)
            return "folder";
        const ext = name.includes(".") ? name.split(".").pop().toLowerCase() : "";
        const map = {
            "png": "image-x-generic", "jpg": "image-x-generic", "jpeg": "image-x-generic", "gif": "image-x-generic", "webp": "image-x-generic", "svg": "image-x-generic",
            "mp4": "video-x-generic", "mkv": "video-x-generic", "webm": "video-x-generic", "mov": "video-x-generic",
            "mp3": "audio-x-generic", "flac": "audio-x-generic", "ogg": "audio-x-generic", "wav": "audio-x-generic",
            "pdf": "application-pdf", "zip": "package-x-generic", "7z": "package-x-generic", "tar": "package-x-generic", "gz": "package-x-generic", "xz": "package-x-generic",
            "sh": "text-x-script", "py": "text-x-script", "txt": "text-x-generic", "md": "text-x-generic", "log": "text-x-generic", "csv": "x-office-spreadsheet",
            "doc": "x-office-document", "docx": "x-office-document", "odt": "x-office-document", "xlsx": "x-office-spreadsheet", "ods": "x-office-spreadsheet",
            "iso": "media-optical", "appimage": "application-x-executable"
        };
        return map[ext] || "text-x-generic";
    }

    // .desktop launchers use their own icon and name
    function entryFor(fileName) {
        if (!fileName.endsWith(".desktop"))
            return null;
        return DesktopEntries.byId(fileName.slice(0, -8)) || DesktopEntries.heuristicLookup(fileName.slice(0, -8));
    }

    function open(path, fileName) {
        if (fileName.endsWith(".desktop"))
            Quickshell.execDetached(["gio", "launch", path]);
        else
            Quickshell.execDetached(["xdg-open", path]);
    }

    FolderListModel {
        id: files
        folder: "file://" + root.desktopDir
        showDirsFirst: true
        showHidden: false
        sortField: FolderListModel.Name
    }

    MouseArea {
        anchors.fill: parent
        enabled: !root.editMode
        onClicked: root.selected = ""
    }

    GridView {
        id: grid
        anchors.fill: parent
        flow: GridView.FlowTopToBottom
        cellWidth: root.cell
        cellHeight: root.cell + 8
        interactive: false
        model: files

        delegate: Item {
            id: tile
            required property string fileName
            required property string filePath
            required property bool fileIsDir
            readonly property var entry: root.entryFor(fileName)
            readonly property bool isSelected: root.selected === filePath

            width: root.cell
            height: root.cell + 8

            Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                radius: 12
                color: Theme.primary
                opacity: tile.isSelected ? 0.28 : (hover.hovered ? 0.12 : 0)
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }

            Image {
                id: icon
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: 10
                width: 48
                height: 48
                sourceSize: Qt.size(96, 96)
                source: Quickshell.iconPath(tile.entry?.icon || root.iconFor(tile.fileName, tile.fileIsDir), "text-x-generic")
                smooth: true
                scale: hover.hovered ? 1.06 : 1
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            }

            Text {
                anchors.top: icon.bottom
                anchors.topMargin: 6
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 10
                horizontalAlignment: Text.AlignHCenter
                text: tile.entry?.name || tile.fileName
                color: "white"
                font.family: "Inter"
                font.pixelSize: 12
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                style: Text.Raised   // readable on light and dark wallpapers
                styleColor: Qt.rgba(0, 0, 0, 0.6)
            }

            HoverHandler { id: hover; enabled: !root.editMode }

            TapHandler {
                enabled: !root.editMode
                onTapped: root.selected = tile.filePath
                onDoubleTapped: root.open(tile.filePath, tile.fileName)
            }
        }
    }
}
