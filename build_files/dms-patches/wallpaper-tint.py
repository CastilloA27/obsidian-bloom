#!/usr/bin/env python3
"""Obsidian Bloom: the wallpaper follows the accent ("Colours follow the music").

The bundled wallpapers are purple (#A020F0, the brand accent). One ShaderEffect on the whole
wallpaper item (still image, transitions, parallax and video together) rotates their hue to
Theme.primary and scales saturation, so when ob-song-colors swaps the DMS theme to a song colour
the wallpaper glides to it too. Brand theme = no shift = layer off (zero cost). The window only
redraws while something animates, so the glide counts as rendering.
Needs Shaders/qsb/ob_wallpaper_tint.frag.qsb (compiled in build.sh).
Exact-text patch: fails the build if DMS changes."""
import sys, pathlib

root = pathlib.Path(sys.argv[1])
f = root / "Modules/WallpaperBackground.qml"
s = f.read_text()

def sub(old, new):
    global s
    assert s.count(old) == 1, f"wallpaper-tint: expected exactly one match for {old[:60]!r}"
    s = s.replace(old, new)

sub("        updatesEnabled: root.renderActive || root._settleFrames > 0\n",
    "        updatesEnabled: root.renderActive || root._settleFrames > 0 || root.obTintGliding\n")

sub("        Item {\n            id: root\n            anchors.fill: parent\n",
    "        Item {\n            id: root\n            anchors.fill: parent\n"
    "\n"
    "            // ---- Obsidian Bloom: wallpaper follows the accent ----\n"
    "            readonly property color obBrand: \"#A020F0\"\n"
    "            readonly property real obTargetShift: {\n"
    "                const d = Theme.primary.hsvHue - obBrand.hsvHue;\n"
    "                return Theme.primary.hsvSaturation < 0.08 ? 0 : d - Math.round(d);   // shortest way round\n"
    "            }\n"
    "            readonly property real obTargetSat: Math.max(0, Math.min(1.25, Theme.primary.hsvSaturation / obBrand.hsvSaturation))\n"
    "            // Theme.primary itself glides (accent-glide.py), so this follows it frame by frame: one clock for all\n"
    "            readonly property real obShift: obTargetShift\n"
    "            readonly property real obSat: obTargetSat\n"
    "            onObTargetShiftChanged: obGlide.restart()\n"
    "            onObTargetSatChanged: obGlide.restart()\n"
    "            Timer { id: obGlide; interval: Theme.obAccentGlideMs + 300 }   // keep drawing while it glides\n"
    "            readonly property bool obTintGliding: obGlide.running\n"
    "            // only our own (purple) wallpapers: a picture the owner picked keeps its colours\n"
    "            readonly property bool obTinted: root.wallpaperSource.startsWith(\"/usr/share/obsidian-bloom/wallpapers/\")\n"
    "                                             && (Math.abs(obShift) > 0.002 || Math.abs(obSat - 1) > 0.01)\n"
    "            layer.enabled: obTinted\n"
    "            layer.effect: ShaderEffect {\n"
    "                property real hueShift: root.obShift\n"
    "                property real satScale: root.obSat\n"
    "                fragmentShader: Qt.resolvedUrl(\"../Shaders/qsb/ob_wallpaper_tint.frag.qsb\")\n"
    "            }\n")

f.write_text(s)

# The lock screen draws the wallpaper itself: same tint there.
f = root / "Modules/Lock/LockScreenBackground.qml"
s = f.read_text()
sub("Item {\n    id: root\n    property string screenName: \"\"\n",
    "Item {\n    id: root\n    property string screenName: \"\"\n"
    "\n"
    "    // ---- Obsidian Bloom: lock wallpaper follows the accent (see WallpaperBackground) ----\n"
    "    readonly property color obBrand: \"#A020F0\"\n"
    "    readonly property real obShift: {\n"
    "        const d = Theme.primary.hsvHue - obBrand.hsvHue;\n"
    "        return Theme.primary.hsvSaturation < 0.08 ? 0 : d - Math.round(d);\n"
    "    }\n"
    "    readonly property real obSat: Math.max(0, Math.min(1.25, Theme.primary.hsvSaturation / obBrand.hsvSaturation))\n"
    "    layer.enabled: (wallpaperBackground.wallpaperSource || \"\").toString().indexOf(\"/usr/share/obsidian-bloom/wallpapers/\") >= 0\n"
    "                   && (Math.abs(obShift) > 0.002 || Math.abs(obSat - 1) > 0.01)\n"
    "    layer.effect: ShaderEffect {\n"
    "        property real hueShift: root.obShift\n"
    "        property real satScale: root.obSat\n"
    "        fragmentShader: Qt.resolvedUrl(\"../../Shaders/qsb/ob_wallpaper_tint.frag.qsb\")\n"
    "    }\n")
f.write_text(s)
print("wallpaper-tint: ok")
