#!/usr/bin/env bash
# Shows or hides Peek (shell.qml). SUPER + Y runs this.
export QT_SCALE_FACTOR=1 # hyprland.lua sets 1.5 for other Qt apps; this one follows the screen
qs ipc -c peek call peek toggle >/dev/null 2>&1 || exec qs -n -d -c peek >/dev/null 2>&1
