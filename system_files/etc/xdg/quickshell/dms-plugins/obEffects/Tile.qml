import QtQuick
import qs.Common
import qs.Modules.Plugins

// Control-center tile: "Effects · 5 on"; click opens the list of switches.
PluginComponent {
    id: root

    EffectsList { id: probe; visible: false; width: 0 }

    ccWidgetIcon: "auto_awesome"
    ccWidgetPrimaryText: "Effects"
    ccWidgetSecondaryText: probe.effects.length ? probe.onCount + " on" : ""
    ccWidgetIsActive: probe.onCount > 0
    ccWidgetIsToggle: false

    ccDetailHeight: 520
    ccDetailContent: Component {
        Rectangle {
            implicitHeight: inner.implicitHeight + Theme.spacingM * 2
            radius: Theme.cornerRadius
            color: Theme.cardSurface
            Flickable {
                anchors.fill: parent
                anchors.margins: Theme.spacingM
                contentHeight: inner.implicitHeight
                clip: true
                EffectsList { id: inner; width: parent.width }
            }
        }
    }
}
