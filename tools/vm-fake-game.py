#!/usr/bin/python3
"""vm-fake-game.py CLASS: a window that goes full screen after a second, standing in for a game."""
import sys

import gi
gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GLib, Gtk

GLib.set_prgname(sys.argv[1])        # window class on Wayland
Gdk.set_program_class(sys.argv[1])   # and on X11
w = Gtk.Window(title="game")
w.set_default_size(640, 400)
w.connect("destroy", Gtk.main_quit)
w.show_all()
GLib.timeout_add(1000, w.fullscreen)
Gtk.main()
