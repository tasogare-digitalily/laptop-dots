#!/usr/bin/env bash
# Started from hyprland.lua autostart.
# Rule: once the screen has been locked for LOCKED_MIN minutes, put the PC to
# sleep, but wait while media is actually playing on this PC.
#
# Why not noctalia's own idle timers: in noctalia 5.5.0 they don't fire while
# the screen is locked if anything (e.g. a YouTube video) blocked idle earlier.
# This doesn't depend on idle timers at all, just on "locked for how long".

LOCKED_MIN=${LOCKED_MIN:-15}

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/locked-sleep.lock"
flock -n 9 || exit 0   # one copy only (hyprctl reload re-runs autostart)

session_locked() {
    local s
    s=$(loginctl show-user "$USER" -p Display --value 2>/dev/null) || return 1
    [[ $(loginctl show-session "$s" -p LockedHint --value 2>/dev/null) == yes ]]
}

# Playing = a media player says Playing AND that app is sending audio on this
# PC. (Desktop Spotify says Playing while only mirroring your phone.)
playing_here() {
    local players streams p
    players=$(timeout 5 playerctl -a -f '{{playerName}} {{status}}' status 2>/dev/null \
              | awk '$2 == "Playing" { sub(/\..*/, "", $1); print tolower($1) }')
    [[ -n $players ]] || return 1
    streams=$(timeout 5 pw-dump 2>/dev/null | jq -r '
        .[] | select(.type == "PipeWire:Interface:Node") | .info
        | select(.state == "running")
        | select((.props."media.class" // "") == "Stream/Output/Audio")
        | (.props."application.process.binary" // "") | ascii_downcase')
    for p in $players; do
        grep -q "^$p" <<<"$streams" && return 0
    done
    return 1
}

locked_since=
last=$(date +%s)
while sleep 30; do
    now=$(date +%s)
    # A big jump in time means we just woke from sleep: start counting fresh.
    (( now - last > 120 )) && locked_since=
    last=$now

    if ! session_locked; then
        locked_since=
        continue
    fi
    [[ -n $locked_since ]] || locked_since=$now

    if (( now - locked_since >= LOCKED_MIN * 60 )) && ! playing_here; then
        noctalia msg session suspend
        locked_since=
    fi
done
