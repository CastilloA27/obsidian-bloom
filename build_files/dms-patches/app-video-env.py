#!/usr/bin/env python3
"""Obsidian Bloom: the shell decodes its video wallpaper on the processor (dms-launch); apps started from the shell must not
inherit that, they keep using the graphics card. Exact-text patch: fails the build if DMS changes."""
import pathlib, sys

f = pathlib.Path(sys.argv[1]) / "Services/SessionService.qml"
s = f.read_text()
old = '''        restore("QT_PLUGIN_PATH", "DMS_ORIG_QT_PLUGIN_PATH");
        return env;
'''
new = '''        restore("QT_PLUGIN_PATH", "DMS_ORIG_QT_PLUGIN_PATH");
        if (Quickshell.env("OB_SHELL_VIDEO") === "cpu") {   // Obsidian Bloom (app-video-env.py)
            env["QT_FFMPEG_DECODING_HW_DEVICE_TYPES"] = null;
            env["OB_SHELL_VIDEO"] = null;
        }
        return env;
'''
if s.count(old) != 1:
    sys.exit("app-video-env: SessionService.qml changed")
f.write_text(s.replace(old, new))
print("app video environment patch applied")
