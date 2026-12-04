#!/usr/bin/env bash
# Panic button for audio after a bad resume: power-cycles the Bluetooth
# adapter and restarts WirePlumber. Does not connect any device.

notify() { notify-send -a audio-fix -t 3000 "Audio" "$1"; }

notify "Resetting audio and Bluetooth..."

if bluetoothctl list | grep -q Controller; then
    timeout 5 bluetoothctl power off >/dev/null
    sleep 1
    timeout 5 bluetoothctl power on >/dev/null
else
    notify "No Bluetooth adapter found. Run: sudo systemctl start bt-resume"
fi

# Only the session manager: it owns device/Bluetooth handling, and restarting
# it keeps apps connected. Restarting pipewire itself orphans clients like
# Spotify, which never reconnect.
systemctl --user restart wireplumber

# Give WirePlumber a moment to re-enumerate sinks before reporting back.
sleep 2
sink=$(wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | sed -n 's/.*node.description = "\(.*\)"/\1/p')
notify "Ready. Output: ${sink:-none}"
