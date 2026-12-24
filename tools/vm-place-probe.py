#!/usr/bin/python3
"""vm-place-probe.py ID WIDTH HEIGHT [dialog|fixed]: a window that asks for that size; "dialog" opens a child after 3 s."""
import sys

import gi
gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk

name, wide, high, mode = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), (sys.argv + [""])[4]
GLib.set_prgname(name)
w = Gtk.Window(title=name)
w.set_default_size(wide, high)
if mode == "fixed":
    w.set_size_request(wide, high)
    w.set_resizable(False)
w.connect("destroy", Gtk.main_quit)
w.show_all()


def child():
    d = Gtk.Dialog(title=name + "-dialog", transient_for=w)
    d.set_default_size(300, 200)
    d.show_all()


if mode == "dialog":
    GLib.timeout_add(3000, child)
Gtk.main()
