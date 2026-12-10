import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.Modules.Plugins

// Control-center tile: restart into Windows for one boot. First click arms it, a second click
// within 4 s confirms. DMS's BootEntryService then sets UEFI BootNext through pkexec (password
// prompt) and reboots; cancelling the prompt cancels everything.
PluginComponent {
    id: root

    property bool armed: false
    readonly property var windowsEntry: (BootEntryService.entries || []).find(e => /windows boot manager/i.test(e.label)) || null

    Component.onCompleted: BootEntryService.refresh()
    Timer { id: disarm; interval: 4000; onTriggered: root.armed = false }

    ccWidgetIcon: "restart_alt"
    ccWidgetPrimaryText: "Restart to Windows"
    ccWidgetSecondaryText: armed ? "Click again to restart" : (windowsEntry ? "One boot only" : "Windows not found")
    ccWidgetIsActive: armed
    ccWidgetIsToggle: false

    onCcWidgetToggled: {
        if (!windowsEntry) {
            BootEntryService.refresh();
            ToastService.showError("Restart to Windows", "No 'Windows Boot Manager' entry in UEFI. Is the Windows SSD connected?");
            return;
        }
        if (!armed) {
            armed = true;
            disarm.restart();
            return;
        }
        armed = false;
        BootEntryService.rebootTo({ id: windowsEntry.id, label: windowsEntry.label });
    }
}
