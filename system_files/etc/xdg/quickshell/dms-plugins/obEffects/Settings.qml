import QtQuick
import qs.Common
import qs.Modules.Plugins

// DMS Settings → Plugins → Effects: the same switches as the control-center tile.
PluginSettings {
    id: root
    pluginId: "obEffects"

    EffectsList { width: parent ? parent.width : 400 }
}
