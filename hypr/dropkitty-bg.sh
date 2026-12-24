#!/usr/bin/env bash
# Draws the drop-down terminal's background: the theme colour with rounded bottom
# corners. Neither Hyprland nor kitty can round a layer surface, so kitty shows this
# image instead of its plain background (see kitty/quick-access-terminal.conf).
# Noctalia runs it with the new colour as a template hook; without one it reuses the last.
set -euo pipefail

radius=16 # logical pixels
dir="$HOME/.cache/dropkitty"
image="$dir/background.png"
color=$(<"$dir/color")

setting() { sed -n "s/^$1=//p" "$HOME/.local/state/dropkitty/settings" | head -n1; }
margin() { awk -v k="margin_$1" '$1 == k { print $2 }' "$HOME/.config/kitty/quick-access-terminal.conf"; }

# Same size as the terminal, so the corners aren't stretched.
read -r w h scale < <(hyprctl -j monitors | jq -r '(map(select(.focused)) + .)[0] | "\(.width) \(.height) \(.scale)"')
read -r w h r alpha < <(awk -v w="$w" -v h="$h" -v s="$scale" -v r="$radius" \
  -v m="$(($(margin left) + $(margin right)))" -v top="$(setting reserve_top)" \
  -v pct="$(setting normal_height)" -v o="$(setting opacity)" \
  'BEGIN { printf "%d %d %d %02x\n", w - m * s, (h / s - top) * pct / 100 * s, r * s, o * 255 + 0.5 }')

magick -size "${w}x$h" xc:none -fill "$color$alpha" \
  -draw "roundrectangle 0,-$((r * 3)) $((w - 1)),$((h - 1)) $r,$r" "PNG32:$image.tmp"
mv "$image.tmp" "$image"

# Update the terminal if it's already running.
for sock in "$XDG_RUNTIME_DIR"/dropkitty/kitty-*; do
  [ -S "$sock" ] && timeout 3 kitten @ --to "unix:$sock" set-background-image --all --configured "$image" >/dev/null 2>&1 || true
done
