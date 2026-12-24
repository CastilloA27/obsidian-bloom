#!/usr/bin/env python3
"""Obsidian Bloom: disk tiles show the PC's real drive. On this image "/" is a tiny read-only system image that is always
100% full, and the drive itself only shows up as /etc; so that one is shown as "/", and system-only mounts are left out.
Exact-text patch: fails the build if DMS changes."""
import pathlib, sys

f = pathlib.Path(sys.argv[1]) / "Services/DgopService.qml"
s = f.read_text()
for old, new in (
    ("    property var diskMounts: []\n", '''    property var diskMounts: []

    function obMounts(list) {   // Obsidian Bloom (disk-mounts.py)
        list = list || [];
        const image = list.find(m => m.mount === "/" && m.device === "composefs");
        const drive = list.find(m => m.mount === "/etc" && String(m.device).startsWith("/dev/"));
        if (!image || !drive)
            return list;
        return [Object.assign({}, drive, { "mount": "/" })].concat(list.filter(m => m !== image && m !== drive && String(m.device).startsWith("/dev/")));
    }
'''),
    ("            diskMounts = response.result.diskmounts;\n", "            diskMounts = obMounts(response.result.diskmounts);\n"),
    ("            diskMounts = data.diskmounts || [];\n", "            diskMounts = obMounts(data.diskmounts);\n"),
):
    if s.count(old) != 1:
        sys.exit("disk-mounts: DgopService.qml changed: " + old.strip())
    s = s.replace(old, new)
f.write_text(s)
print("disk mounts patch applied")
