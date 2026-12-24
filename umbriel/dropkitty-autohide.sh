#!/usr/bin/env bash
# Hides the drop-down terminal when you change workspace or open a scratchpad or
# Noctalia panel, like the hideDropkitty hooks in hyprland.lua. Also closes any
# open scratchpad when you pick a workspace in the bar, even the current one, as
# Hyprland did with hide_special_on_workspace_change. (Umbriel closes them itself
# for its own keybinds, but not for bar clicks.)

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/dropkitty-autohide.lock"
flock -n 9 || exit 0

dropkitty="$HOME/.local/state/noctalia/plugins/materialized/community/dropkitty/bin/dropkitty"

# One line per event: its kind, then what counts as "where you are" for that kind.
filter='
  if .event == "workspaces" then "workspaces " + ([.data[] | select(.focused) | .id] | join(","))
  elif .event == "windows" then "windows " + ([.data[] | select(.visible and .scratchpad != "") | .scratchpad] | unique | join(","))
  else "layers " + (if any(.data[]; .namespace == "noctalia-attached-panel") then "panel" else "" end) end'

hide_scratchpads() {
  umbriel windows --json |
    jq -r '[.[] | select(.visible and .scratchpad != "") | .scratchpad] | unique[]' |
    while read -r name; do umbriel msg scratchpad-toggle "$name" >/dev/null; done
}

# Umbriel sends no event for a click on the current workspace, but Noctalia logs
# every click. --pid ends the tail, and so this script, along with Umbriel.
events() {
  umbriel subscribe workspaces,windows,layers > >(exec jq --unbuffered -r "$filter") &
  tail --pid=$! -n 0 -F "$HOME/.cache/noctalia/noctalia.log" 2>/dev/null |
    sed -un 's/.*\[workspace_ext\] activating .*/click/p'
}

declare -A last
events | while read -r kind now; do
  [ "$kind" = click ] && { hide_scratchpads; continue; }
  before=${last[$kind]-unset}
  last[$kind]=$now
  # Only react to something new appearing, not to a scratchpad or panel closing.
  [ "$before" != unset ] && [ -n "$now" ] && [ "$now" != "$before" ] || continue
  [ "$kind" = workspaces ] && hide_scratchpads
  umbriel layers --json | grep -q '"kitty-quick-access"' && "$dropkitty" hide 9>&-
done
