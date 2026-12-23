#!/usr/bin/python3
"""Virtual keyboard and mouse for vm-test.sh. Runs as root inside the VM only: holds both devices
open and reads one command per line from /run/ob-input:
  key super+up [combo...] | type some text | move X Y W H | click [X Y W H] | rclick [X Y W H] | drag X1 Y1 X2 Y2 W H"""
import os
import time
from evdev import AbsInfo, UInput, ecodes as e

FIFO = "/run/ob-input"
NAMES = {"super": "LEFTMETA", "ctrl": "LEFTCTRL", "alt": "LEFTALT", "shift": "LEFTSHIFT", "return": "ENTER",
         "print": "SYSRQ", " ": "SPACE", ".": "DOT", "/": "SLASH", "-": "MINUS"}
kb = UInput({e.EV_KEY: list(range(1, 128))}, name="ob-vm-keyboard")
top = AbsInfo(0, 0, 65535, 0, 0, 0)
ms = UInput({e.EV_KEY: [e.BTN_LEFT, e.BTN_RIGHT], e.EV_ABS: [(e.ABS_X, top), (e.ABS_Y, top)]}, name="ob-vm-pointer")


def chord(names):
    codes = [e.ecodes["KEY_" + NAMES.get(n, n).upper()] for n in names]
    for v, order in ((1, codes), (0, codes[::-1])):
        for c in order:
            kb.write(e.EV_KEY, c, v); kb.syn(); time.sleep(0.03)


def move(x, y, w, h):
    ms.write(e.EV_ABS, e.ABS_X, int(x / w * 65535)); ms.write(e.EV_ABS, e.ABS_Y, int(y / h * 65535)); ms.syn()
    time.sleep(0.03)


def button(v, b=e.BTN_LEFT):
    ms.write(e.EV_KEY, b, v); ms.syn(); time.sleep(0.08)


def run(line):
    cmd, _, rest = line.rstrip("\n").partition(" ")
    if cmd == "key":
        for combo in rest.split():
            chord(combo.split("+")); time.sleep(0.2)
    elif cmd == "type":
        for ch in rest:
            chord([ch])
    else:
        a = [float(v) for v in rest.split()]
        if cmd == "drag":
            x1, y1, x2, y2, w, h = a
            move(x1 - 2, y1, w, h); move(x1, y1, w, h); time.sleep(0.2); button(1)
            for i in range(1, 31):
                move(x1 + (x2 - x1) * i / 30, y1 + (y2 - y1) * i / 30, w, h)
            time.sleep(0.5); button(0)
        else:
            if a:
                move(a[0] + 3, a[1], a[2], a[3]); move(*a)
            if cmd == "click":
                time.sleep(0.1); button(1); button(0)
            elif cmd == "rclick":
                time.sleep(0.1); button(1, e.BTN_RIGHT); button(0, e.BTN_RIGHT)


if not os.path.exists(FIFO):
    os.mkfifo(FIFO)
while True:
    with open(FIFO) as f:
        for line in f:
            try:
                run(line)
            except Exception as err:
                print("bad command", line, err, flush=True)
