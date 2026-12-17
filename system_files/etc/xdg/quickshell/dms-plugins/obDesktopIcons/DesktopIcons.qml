import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Modules.Plugins

// Icons for everything in ~/Desktop, laid out top-to-bottom then left-to-right like a classic
// desktop, straight on the wallpaper. Resize the widget in DMS edit mode.
//   click: select   Ctrl+click: add/remove from selection   double-click: open
//   right-click an icon: Open / Open with / Rename / Move to Trash / Copy path
//   right-click empty space: New Folder / Open Desktop in Dolphin
//   drag icons onto an app window (or the dock) to hand them over (text/uri-list)
//   keys (after clicking the desktop): Enter open, F2 rename, Delete trash, Ctrl+A select all
//   rest the pointer on an icon ~1 s: a preview card (picture / video or PDF frame / first lines / folder contents)
DesktopPluginComponent {
    id: root

    minWidth: 110
    minHeight: 110
    // Read by DMS: OnDemand keyboard focus on click (rename, Delete, F2). Only while the pointer is on the icons
    // (or a rename / the menu is open): Hyprland keeps showing the previous window as active while a layer holds
    // the keyboard, and clicking that window again did NOT take the keyboard back (typing went nowhere until
    // Alt-Tab). Dropping the request as the pointer leaves makes Hyprland return focus to the window at once.
    readonly property bool acceptsKeyboardFocus: obPointer.hovered || renaming !== "" || pendingRename !== "" || menu.visible
    HoverHandler { id: obPointer }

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

    // Folders follow the accent / song colour (song-folders writes "<theme> <base> <rrggbb>"; same theme name,
    // rewritten in place, so the colour goes into the url to make the image load again)
    readonly property string obHome: Quickshell.env("HOME")
    property string songFolders: ""
    property string songFoldersRgb: ""
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || root.obHome + "/.local/state") + "/obsidian-bloom/folders-live"   // written halfway through the accent glide (apply-mode --reload)
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const f = (text() || "").trim().split(/\s+/);
            root.songFolders = f[0] || "";
            root.songFoldersRgb = f[2] || "";
        }
        onLoadFailed: root.songFolders = ""
    }
    function iconSource(entryIcon, name, isDir) {
        if (isDir && !entryIcon && songFolders)
            return "file://" + (Quickshell.env("XDG_DATA_HOME") || obHome + "/.local/share") + "/icons/" + songFolders + "/48x48@2x/places/folder.svg?" + songFoldersRgb;
        return Quickshell.iconPath(entryIcon || iconFor(name, isDir), "text-x-generic");
    }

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

    // ---- Hover preview: rest the pointer on an icon for 1 s ----
    // Costs nothing until then: one timer; thumbnails are made once (ffmpeg / pdftoppm) and cached.
    readonly property string previewCache: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/obsidian-bloom/previews"
    property Item previewTile: null       // tile under the pointer (armed or shown)
    property bool previewShown: false
    function armPreview(t) { previewTile = t; previewShown = false; previewTimer.restart(); }
    function disarmPreview(t) { if (!t || previewTile === t) { previewTimer.stop(); previewShown = false; } }
    function kindOf(name, isDir) {
        if (isDir) return "folder";
        const ext = name.includes(".") ? name.split(".").pop().toLowerCase() : "";
        if (["png", "jpg", "jpeg", "gif", "webp", "svg", "bmp", "avif"].includes(ext)) return "image";
        if (["mp4", "mkv", "webm", "mov", "avi", "m4v"].includes(ext)) return "video";
        if (ext === "pdf") return "pdf";
        if (["txt", "md", "log", "csv", "json", "sh", "py", "conf", "ini", "toml", "yaml", "yml", "js", "ts", "qml", "lua", "c", "cpp", "h", "rs", "html", "css", "xml", "desktop"].includes(ext)) return "text";
        return "other";
    }
    function humanSize(b) {
        if (b < 1024) return b + " B";
        const u = ["KB", "MB", "GB", "TB"]; let i = -1;
        do { b /= 1024; i++; } while (b >= 1024 && i < u.length - 1);
        return (b < 10 ? b.toFixed(1) : Math.round(b)) + " " + u[i];
    }
    Timer {
        id: previewTimer
        interval: 1000
        onTriggered: {
            const t = root.previewTile;
            if (!t || !t.hovered || root.editMode || root.renaming !== "" || menu.visible || t.dragging)
                return;
            previewCard.load(t);
            root.previewShown = true;
        }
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
            required property var fileSize
            required property var fileModified
            readonly property bool hovered: hover.hovered
            readonly property bool dragging: drag.active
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
                source: root.iconSource(tile.entry?.icon, tile.fileName, tile.fileIsDir)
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

            HoverHandler {
                id: hover
                enabled: !root.editMode
                onHoveredChanged: hovered ? root.armPreview(tile) : root.disarmPreview(tile)
            }
            DragHandler {
                id: drag
                enabled: !root.editMode && root.renaming !== tile.filePath
                target: null
                onActiveChanged: if (active) root.disarmPreview(null)
            }

            TapHandler {
                enabled: !root.editMode
                acceptedButtons: Qt.LeftButton
                onTapped: (eventPoint, button) => {
                    root.disarmPreview(null);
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
                    root.disarmPreview(null);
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

    // The preview card is its own surface on the Top layer, beside the icon: above windows (the desktop
    // widget itself sits below them) and not cut off by the widget's edges. Flips left near the screen
    // edge. Input passes straight through it; it only exists while shown.
    PanelWindow {
        id: previewCard
        property string path: ""
        property string name: ""
        property string kind: "other"
        property string meta: ""
        property string thumb: ""          // image file to show (picture itself, or a cached frame)
        property string body: ""           // text excerpt or folder listing
        property bool failed: false
        readonly property bool shown: root.previewShown && root.previewTile !== null

        function load(t) {
            path = t.filePath; name = t.entry?.name || t.fileName;
            kind = root.kindOf(t.fileName, t.fileIsDir);
            const when = t.fileModified ? Qt.formatDateTime(t.fileModified, "MMM d, yyyy  h:mm AP") : "";
            meta = (t.fileIsDir ? "Folder" : root.humanSize(Number(t.fileSize) || 0)) + (when ? "  ·  " + when : "");
            thumb = ""; body = ""; failed = false;
            // screen position: the widget window's layer margins + the tile's place inside it
            const win = t.QsWindow.window;
            const p = t.mapToItem(null, 0, 0);
            const ox = (win?.margins?.left ?? 0) + p.x, oy = (win?.margins?.top ?? 0) + p.y;
            screen = win?.screen ?? screen;
            const sw = screen?.width ?? 1920, sh = screen?.height ?? 1080;
            const w = card.width + 16;
            placeX = (ox + t.width + w <= sw) ? ox + t.width - 4 : Math.max(0, ox - w + 4);
            placeY = Math.max(0, Math.min(oy - 8, sh - Math.max(card.height + 16, 120) - 8));
            if (kind === "image") thumb = "file://" + encodeURI(path);
            else if (kind === "video" || kind === "pdf") {
                const out = root.previewCache + "/" + Qt.md5(path + "|" + (t.fileModified ? t.fileModified.getTime() : 0)) + ".jpg";
                thumbJob.command = ["sh", "-c", 'f=$1 out=$2 k=$3; [ -s "$out" ] || { mkdir -p "${out%/*}"; tmp="$out.$$.jpg";\n'
                    + 'if [ "$k" = pdf ]; then timeout 8 pdftoppm -jpeg -r 50 -f 1 -l 1 -singlefile -- "$f" "${tmp%.jpg}" ;\n'
                    + 'else timeout 8 ffmpeg -nostdin -loglevel error -ss 3 -i "$f" -frames:v 1 -vf scale=560:-2 -y "$tmp" </dev/null;\n'
                    + ' [ -s "$tmp" ] || timeout 8 ffmpeg -nostdin -loglevel error -i "$f" -frames:v 1 -vf scale=560:-2 -y "$tmp" </dev/null; fi;\n'
                    + '[ -s "$tmp" ] && mv -f "$tmp" "$out"; rm -f "$tmp"; }; [ -s "$out" ] && echo "$out"', "sh", path, out, kind];
                thumbJob.running = true;
            } else if (kind === "text" && Number(t.fileSize) < 4 * 1024 * 1024) {
                textJob.command = ["head", "-c", "2400", "--", path];
                textJob.running = true;
            } else if (kind === "folder") {
                textJob.command = ["sh", "-c", 'n=$(ls -A -- "$1" | wc -l); if [ "$n" = 0 ]; then echo "Empty folder"; else echo "$n item$([ "$n" = 1 ] || echo s)"; fi; ls -A1p --group-directories-first -- "$1" | head -8', "sh", path];
                textJob.running = true;
            }
        }

        Process {
            id: thumbJob
            stdout: StdioCollector {
                onStreamFinished: {
                    const p = text.trim();
                    if (p) previewCard.thumb = "file://" + encodeURI(p); else previewCard.failed = true;
                }
            }
        }
        Process {
            id: textJob
            stdout: StdioCollector { onStreamFinished: previewCard.body = text.replace(/\uFFFD/g, "").replace(/\s+$/, "") }
        }

        property real placeX: 0
        property real placeY: 0
        visible: shown || card.opacity > 0
        color: "transparent"
        mask: Region {}
        WlrLayershell.namespace: "dms:desktop-icon-preview"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors { left: true; top: true }
        margins { left: placeX; top: placeY }
        implicitWidth: card.width + 16
        implicitHeight: card.height + 16
        BackgroundEffect.blurRegion: shown ? blurArea : null
        Region { id: blurArea; x: card.x; y: card.y; width: card.width; height: card.height; radius: card.radius }

        Rectangle {
            id: card
            x: 8; y: 8
            width: 300
            height: content.implicitHeight + 28
            radius: 16
            color: Qt.rgba(Theme.surfaceContainer.r, Theme.surfaceContainer.g, Theme.surfaceContainer.b, 0.86)
            border.color: Qt.rgba(1, 1, 1, 0.09)
            opacity: previewCard.shown ? 1 : 0
            scale: previewCard.shown ? 1 : 0.96
            transformOrigin: Item.TopLeft
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

            Column {
                id: content
                x: 14; y: 14
                width: card.width - 28
                spacing: 10

                // picture / video frame / first PDF page
                Rectangle {
                    visible: previewCard.kind === "image" || previewCard.kind === "video" || previewCard.kind === "pdf"
                    width: parent.width
                    height: visible ? (pic.status === Image.Ready ? Math.min(220, Math.max(60, width * pic.implicitHeight / Math.max(1, pic.implicitWidth))) : 150) : 0
                    radius: 10
                    color: Qt.rgba(0, 0, 0, 0.35)
                    clip: true
                    Image {
                        id: pic
                        anchors.fill: parent
                        source: previewCard.thumb
                        sourceSize: Qt.size(560, 440)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 140 } }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: pic.status !== Image.Ready
                        text: previewCard.failed || pic.status === Image.Error ? "No preview" : "…"
                        color: Theme.surfaceVariantText
                        font.family: "Inter"; font.pixelSize: 13
                    }
                    Rectangle {   // play badge on videos
                        visible: previewCard.kind === "video" && pic.status === Image.Ready
                        anchors.centerIn: parent
                        width: 40; height: 40; radius: 20
                        color: Qt.rgba(0, 0, 0, 0.5)
                        Text { anchors.centerIn: parent; anchors.horizontalCenterOffset: 2; text: "▶"; color: "white"; font.pixelSize: 16 }
                    }
                }

                // first lines of a text file, or a folder's contents
                Text {
                    visible: (previewCard.kind === "text" || previewCard.kind === "folder") && previewCard.body !== ""
                    width: parent.width
                    text: previewCard.body
                    textFormat: Text.PlainText
                    color: Theme.surfaceText
                    opacity: 0.86
                    font.family: previewCard.kind === "text" ? "JetBrains Mono" : "Inter"
                    font.pixelSize: previewCard.kind === "text" ? 11 : 12
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 12
                    elide: Text.ElideRight
                    lineHeight: 1.15
                }

                Column {
                    width: parent.width
                    spacing: 2
                    Text {
                        width: parent.width
                        text: previewCard.name
                        color: Theme.surfaceText
                        font.family: "Inter"; font.pixelSize: 13; font.weight: Font.DemiBold
                        elide: Text.ElideMiddle
                    }
                    Text {
                        width: parent.width
                        text: previewCard.meta
                        color: Theme.surfaceVariantText
                        font.family: "Inter"; font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
