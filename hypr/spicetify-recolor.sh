#!/usr/bin/env bash
# Noctalia post_hook: recolour Spotify in the background. `spicetify apply` takes
# about 5s, and Noctalia won't recolour anything else until its hooks return, so
# detach straight away. Runs never overlap; ones queued behind a wallpaper change
# that already picked up the newest colours exit without doing anything.

INI="${XDG_CONFIG_HOME:-$HOME/.config}/spicetify/Themes/Colorful/color.ini"
RUN="${XDG_RUNTIME_DIR:-/tmp}/spicetify-recolor"

if [ "$1" != "--worker" ]; then
  exec setsid -f bash "$0" --worker </dev/null >/dev/null 2>&1
fi

exec 9>"$RUN.lock"
flock 9

want=$(sha256sum <"$INI") || exit 1
[ "$want" = "$(cat "$RUN.applied" 2>/dev/null)" ] && exit 0

# 9>&- so nothing spicetify starts can keep holding the lock
if spicetify -q apply --no-restart >"$RUN.log" 2>&1 9>&-; then
  echo "$want" >"$RUN.applied"
else
  notify-send "Spotify recolour failed" "See $RUN.log"
fi
