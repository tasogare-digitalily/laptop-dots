#!/usr/bin/env bash
# Starts Spotify with Spicetify applied. spotify-launcher updates the client on
# launch, which silently wipes Spicetify's patch, so: fetch any update first,
# re-patch only if the installed build differs from Spicetify's backup, then
# hand off to `spicetify watch -s`, which launches Spotify itself (with the
# debug port it needs for live reload). Do NOT also start spotify-launcher
# here: two instances race and the watcher's copy crashes, leaving no Spotify
# and no live theme updates.

SPOTIFY_BIN="$HOME/.local/share/spotify-launcher/install/usr/share/spotify/spotify"
INI="$HOME/.config/spicetify/config-xpui.ini"

spotify-launcher --no-exec

installed=$("$SPOTIFY_BIN" --version 2>/dev/null | sed -n 's/^Spotify version \([^,]*\),.*/\1/p')
backed_up=$(sed -n '/^\[Backup\]/,/^\[/{s/^version *= *//p}' "$INI")

if [ -n "$installed" ] && [ "$installed" != "$backed_up" ]; then
  pkill -x spotify
  sleep 2
  # The old backup belongs to the previous build, so `spicetify backup` refuses
  # to run ("restore first"), and restoring would put old files on the new
  # client. Reinstall pristine files, drop the stale backup, and back up fresh.
  spotify-launcher --force-update --no-exec
  yes | spicetify clear
  spicetify backup apply
fi

exec spicetify watch -s
