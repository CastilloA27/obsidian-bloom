#!/usr/bin/python3
"""vm-click-probe.py NAME WIDTH HEIGHT: a plain window that appends "NAME click" to /tmp/clicks for every click it gets."""
import sys

import gi
gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GLib, Gtk

name = sys.argv[1]
GLib.set_prgname("ob-click-" + name)  # its own app id, so remembered positions of other windows don't apply
w = Gtk.Window(title=name)
w.set_size_request(int(sys.argv[2]), int(sys.argv[3]))
w.set_resizable(False)  # fixed-size windows keep their size (positions.lua gives the others the normal one)
w.add_events(Gdk.EventMask.BUTTON_PRESS_MASK)
w.connect("button-press-event", lambda *_: open("/tmp/clicks", "a").write(name + " click\n"))
w.connect("destroy", Gtk.main_quit)
w.show_all()
Gtk.main()
