import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Modules.Plugins

// Icons for everything in ~/Desktop, laid out top-to-bottom then left-to-right like a classic
// desktop, straight on the wallpaper. Resize the widget in DMS edit mode.
//   click: select   Ctrl+click: add/remove from selection   double-click: open
//   right-click an icon: Open / Open with / Rename / Move to Trash / Copy path
//   right-click empty space: New Folder / Open Desktop in Dolphin
//   drag icons onto an app window (or the dock) to hand them over (text/uri-list)
//   keys (after clicking the desktop): Enter open, F2 rename, Delete trash, Ctrl+A select all
DesktopPluginComponent {
    id: root

    minWidth: 110
    minHeight: 110
    property bool acceptsKeyboardFocus: true   // read by DMS: gives the widget keyboard focus on click (rename, Delete, F2)

    readonly property string desktopDir: (Quickshell.env("XDG_DESKTOP_DIR") || (Quickshell.env("HOME") + "/Desktop"))
    readonly property int cell: 96
    property var selection: ({})          // filePath -> true
    property string renaming: ""          // filePath being renamed inline
    property string pendingRename: ""     // folder created by "New Folder", renamed once it appears

    function isSelected(path) { return selection[path] === true; }
    function select(path, add) {
        const s = add ? Object.assign({}, selection) : {};
        if (add && s[path]) delete s[path]; else s[path] = true;
        selection = s;
    }
    function selectedPaths() { return Object.keys(selection); }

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
    function trash(paths) {
        if (paths.length)
            Quickshell.execDetached(["gio", "trash", "--"].concat(paths));
        selection = {};
    }
    function rename(path, newName) {
        renaming = "";
        newName = newName.trim();
        const old = path.split("/").pop();
        if (!newName || newName === old || newName.includes("/"))
            return;
        // gio rename never overwrites an existing name
        Quickshell.execDetached(["gio", "rename", path, newName]);
    }
    function newFolder() {
        let name = "New Folder", n = 2;
        const names = [];
        for (let i = 0; i < files.count; i++) names.push(files.get(i, "fileName"));
        while (names.includes(name)) name = "New Folder " + (n++);
        pendingRename = root.desktopDir + "/" + name;
        Quickshell.execDetached(["mkdir", "--", pendingRename]);
    }

    function newTextFile() {
        let name = "New Text File.txt", n = 2;
        const names = [];
        for (let i = 0; i < files.count; i++) names.push(files.get(i, "fileName"));
        while (names.includes(name)) name = "New Text File " + (n++) + ".txt";
        pendingRename = root.desktopDir + "/" + name;
        Quickshell.execDetached(["touch", "--", pendingRename]);
    }

    FolderListModel {
        id: files
        folder: "file://" + root.desktopDir
        showDirsFirst: true
        showHidden: false
        sortField: FolderListModel.Name
        onCountChanged: {
            // start renaming a folder made by "New Folder" as soon as it shows up
            for (let i = 0; root.pendingRename && i < count; i++) {
                if (get(i, "filePath") === root.pendingRename) {
                    root.selection = ({ [root.pendingRename]: true });
                    root.renaming = root.pendingRename;
                    root.pendingRename = "";
                }
            }
        }
    }

    // "Open with": apps registered for the file's type, from gio
    Process {
        id: openWithQuery
        property string target: ""
        command: ["sh", "-c", "t=$(xdg-mime query filetype \"$1\") && gio mime \"$t\" | sed -n '/^Registered applications:/,/^[A-Z]/p' | grep -E '^\\s+.*\\.desktop$' | tr -d '\\t '", "sh", target]
        stdout: StdioCollector {
            onStreamFinished: {
                menu.apps = text.split("\n").filter(id => id).map(id => DesktopEntries.byId(id.replace(/\.desktop$/, "")) ? { id: id.replace(/\.desktop$/, ""), name: DesktopEntries.byId(id.replace(/\.desktop$/, "")).name } : null).filter(a => a);
            }
        }
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            const sel = root.selectedPaths();
            if (root.renaming !== "")
                return;
            if (event.key === Qt.Key_Delete && sel.length) { root.trash(sel); event.accepted = true; }
            else if (event.key === Qt.Key_F2 && sel.length === 1) { root.renaming = sel[0]; event.accepted = true; }
            else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && sel.length) { sel.forEach(p => root.open(p, p.split("/").pop())); event.accepted = true; }
            else if (event.key === Qt.Key_A && (event.modifiers & Qt.ControlModifier)) {
                const s = {};
                for (let i = 0; i < files.count; i++) s[files.get(i, "filePath")] = true;
                root.selection = s; event.accepted = true;
            } else if (event.key === Qt.Key_Escape) { root.selection = {}; menu.visible = false; event.accepted = true; }
        }
    }

    // Background: click clears the selection, right-click opens the desktop menu
    MouseArea {
        anchors.fill: parent
        enabled: !root.editMode
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            keys.forceActiveFocus();
            root.selection = {};
            root.renaming = "";
            if (mouse.button === Qt.RightButton)
                menu.openAt(mouse.x, mouse.y, "", "");
            else
                menu.visible = false;
        }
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
            readonly property bool isSelected: root.isSelected(filePath)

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

                // Drag out to an app: carries every selected file (or just this one)
                Drag.active: drag.active
                Drag.dragType: Drag.Automatic
                Drag.supportedActions: Qt.CopyAction | Qt.LinkAction
                Drag.mimeData: ({ "text/uri-list": (tile.isSelected ? root.selectedPaths() : [tile.filePath]).map(p => "file://" + encodeURI(p)).join("\r\n") })
                Drag.imageSource: source
            }

            Text {
                id: label
                visible: root.renaming !== tile.filePath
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

            // Inline rename: Enter saves, Escape or clicking elsewhere cancels
            Rectangle {
                visible: root.renaming === tile.filePath
                anchors.top: icon.bottom
                anchors.topMargin: 4
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 6
                height: 22
                radius: 6
                color: Qt.rgba(0, 0, 0, 0.55)
                border.color: Theme.primary
                TextInput {
                    id: editor
                    anchors.fill: parent
                    anchors.margins: 3
                    horizontalAlignment: TextInput.AlignHCenter
                    color: "white"
                    font.family: "Inter"
                    font.pixelSize: 12
                    clip: true
                    selectByMouse: true
                    onVisibleChanged: if (visible) {
                        text = tile.fileName;
                        const dot = tile.fileIsDir ? -1 : text.lastIndexOf(".");
                        select(0, dot > 0 ? dot : text.length);
                        forceActiveFocus();
                    }
                    Keys.onReturnPressed: root.rename(tile.filePath, text)
                    Keys.onEnterPressed: root.rename(tile.filePath, text)
                    Keys.onEscapePressed: root.renaming = ""
                    onActiveFocusChanged: if (!activeFocus && root.renaming === tile.filePath) root.renaming = ""
                }
            }

            HoverHandler { id: hover; enabled: !root.editMode }
            DragHandler { id: drag; enabled: !root.editMode && root.renaming !== tile.filePath; target: null }

            TapHandler {
                enabled: !root.editMode
                acceptedButtons: Qt.LeftButton
                onTapped: (eventPoint, button) => {
                    keys.forceActiveFocus();
                    menu.visible = false;
                    root.select(tile.filePath, (eventPoint.modifiers & Qt.ControlModifier) !== 0);
                }
                onDoubleTapped: root.open(tile.filePath, tile.fileName)
            }
            TapHandler {
                enabled: !root.editMode
                acceptedButtons: Qt.RightButton
                onTapped: (eventPoint, button) => {
                    keys.forceActiveFocus();
                    if (!tile.isSelected)
                        root.select(tile.filePath, false);
                    const p = tile.mapToItem(root, eventPoint.position.x, eventPoint.position.y);
                    menu.openAt(p.x, p.y, tile.filePath, tile.fileName);
                }
            }
        }
    }

    // Context menu, drawn inside the widget (kept within its bounds)
    Rectangle {
        id: menu
        property string path: ""
        property string name: ""
        property var apps: []
        property bool showApps: false
        readonly property var items: path === "" ? [
            { text: "New Folder", act: () => root.newFolder() },
            { text: "New Text File", act: () => root.newTextFile() },
            { text: "Open Terminal Here", act: () => Quickshell.execDetached(["kitty", "--directory", root.desktopDir]) },
            { text: "Open Desktop in Dolphin", act: () => Quickshell.execDetached(["dolphin", root.desktopDir]) },
            { text: "Change Wallpaper…", act: () => Quickshell.execDetached(["dms", "ipc", "call", "settings", "focusOrToggleWith", "personalization"]) },
            { text: "Display Settings…", act: () => Quickshell.execDetached(["dms", "ipc", "call", "settings", "focusOrToggleWith", "displays"]) },
            { text: "Switch Day / Night", act: () => Quickshell.execDetached(["hyprctl", "eval", "OB.toggle_mode()"]) },
            { text: "Settings…", act: () => Quickshell.execDetached(["dms", "ipc", "call", "settings", "focusOrToggle"]) }
        ] : (showApps ? apps.map(a => ({ text: a.name, act: () => Quickshell.execDetached(["gtk-launch", a.id].concat(root.selectedPaths())) }))
                          .concat(apps.length ? [] : [{ text: "No other apps", act: () => {} }])
          : [
            { text: "Open", act: () => root.selectedPaths().forEach(p => root.open(p, p.split("/").pop())) },
            { text: "Open with…", keep: true, act: () => { openWithQuery.target = menu.path; openWithQuery.running = true; menu.showApps = true; } },
            { text: "Rename", act: () => root.renaming = menu.path, hidden: root.selectedPaths().length > 1 },
            { text: root.selectedPaths().length > 1 ? "Move " + root.selectedPaths().length + " items to Trash" : "Move to Trash", act: () => root.trash(root.selectedPaths()) },
            { text: "Copy path", act: () => Quickshell.execDetached(["wl-copy", "--", root.selectedPaths().join("\n")]) },
            { text: "Show in Dolphin", act: () => Quickshell.execDetached(["dolphin", "--select", menu.path]) }
        ].filter(i => !i.hidden))

        function openAt(x, y, path, name) {
            menu.path = path; menu.name = name; menu.apps = []; menu.showApps = false;
            menu.x = Math.max(0, Math.min(x, root.width - width));
            menu.y = Math.max(0, Math.min(y, root.height - height));
            visible = true;
        }

        visible: false
        z: 100
        width: 210
        height: column.implicitHeight + 12
        radius: 14
        color: Theme.surfaceContainer
        border.color: Qt.rgba(1, 1, 1, 0.08)

        Column {
            id: column
            anchors.fill: parent
            anchors.margins: 6
            Repeater {
                model: menu.items
                delegate: Rectangle {
                    required property var modelData
                    width: column.width
                    height: 32
                    radius: 9
                    color: itemHover.hovered ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22) : "transparent"
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 12
                        width: parent.width - 24
                        elide: Text.ElideRight
                        text: modelData.text
                        color: Theme.surfaceText
                        font.family: "Inter"
                        font.pixelSize: 13
                    }
                    HoverHandler { id: itemHover }
                    TapHandler {
                        onTapped: {
                            modelData.act();
                            if (!modelData.keep)
                                menu.visible = false;
                        }
                    }
                }
            }
        }
    }
}
