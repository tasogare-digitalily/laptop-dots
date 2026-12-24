#!/usr/bin/env bash
# Hides the drop-down terminal when you change workspace or open a scratchpad or
# Noctalia panel, like the hideDropkitty hooks in hyprland.lua.

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/dropkitty-autohide.lock"
flock -n 9 || exit 0

dropkitty="$HOME/.local/state/noctalia/plugins/materialized/community/dropkitty/bin/dropkitty"

# One line per event: its kind, then what counts as "where you are" for that kind.
filter='
  if .event == "workspaces" then "workspaces " + ([.data[] | select(.focused) | .id] | join(","))
  elif .event == "windows" then "windows " + ([.data[] | select(.visible and .scratchpad != "") | .scratchpad] | unique | join(","))
  else "layers " + (if any(.data[]; .namespace == "noctalia-attached-panel") then "panel" else "" end) end'

declare -A last
umbriel subscribe workspaces,windows,layers | jq --unbuffered -r "$filter" | while read -r kind now; do
  before=${last[$kind]-unset}
  last[$kind]=$now
  # Only react to something new appearing, not to a scratchpad or panel closing.
  [ "$before" != unset ] && [ -n "$now" ] && [ "$now" != "$before" ] || continue
  umbriel layers --json | grep -q '"kitty-quick-access"' && "$dropkitty" hide 9>&-
done
