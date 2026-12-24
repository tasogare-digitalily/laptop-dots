#!/usr/bin/env bash
# Switches between the everyday bar and Float (float.toml). SUPER + B runs this.
#   bar-toggle.sh [current|float]   without a name it switches to the other one
# The choice is kept in zz-bar.toml, which Noctalia merges in after the others, so it
# survives a restart. Deleting that file brings back the everyday bar.
set -euo pipefail
state="${XDG_CONFIG_HOME:-$HOME/.config}/noctalia/zz-bar.toml"
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/bar-toggle.lock"
flock 9 # one switch at a time when the key is held

style=${1:-}
if [ -z "$style" ]; then grep -qs '^# bar: float$' "$state" && style=current || style=float; fi
case $style in
  current) default=true float=false title="Current" ;;
  float) default=false float=true title="Float" ;;
  *) echo "usage: bar-toggle.sh [current|float]" >&2; exit 1 ;;
esac
printf '# bar: %s\n# Written by bar-toggle.sh\n[bar.default]\nenabled = %s\n[bar.float]\nenabled = %s\n' "$style" "$default" "$float" >"$state.tmp"
mv "$state.tmp" "$state"
noctalia msg config-reload >/dev/null
noctalia msg osd-show layout-navbar "$title" >/dev/null || true
