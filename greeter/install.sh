#!/usr/bin/env bash
# Installs the login screen settings from this folder: noctalia-greeter's look and fonts,
# and a Hyprland session entry that logs to the journal. Restart afterwards.
# Expects greetd to be set up to start noctalia-greeter-session already.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ "$(id -u)" = 0 ] || exec sudo bash "$here/install.sh"

live=/var/lib/noctalia-greeter/greeter.toml
if [ -e "$live" ]; then cp -a "$live" "$live.previous"; fi
install -o greeter -g greeter -m 644 "$here/greeter.toml" "$live"
install -o root -g root -m 644 "$here/fonts.conf" /etc/greetd/fonts.conf

# Japanese dates and the fonts above, for the greeter only
conf=/etc/greetd/config.toml
new='command = "env LC_TIME=ja_JP.UTF-8 FONTCONFIG_FILE=/etc/greetd/fonts.conf /usr/bin/noctalia-greeter-session"'
if ! grep -qxF "$new" "$conf"; then
  cp -a "$conf" "$conf.previous"
  sed -i "s|^command = \".*/usr/bin/noctalia-greeter-session\"\$|$new|" "$conf"
  grep -qxF "$new" "$conf" || { echo "Couldn't set the start command in $conf"; exit 1; }
fi

# greetd starts sessions on the bare console, where Hyprland's messages would flash up
dir=/usr/local/share/wayland-sessions
mkdir -p "$dir"
sed 's|^Exec=.*|Exec=/usr/bin/systemd-cat --identifier=hyprland /usr/bin/start-hyprland|' \
  /usr/share/wayland-sessions/hyprland.desktop > "$dir/hyprland.desktop"
chmod 644 "$dir/hyprland.desktop"
echo "Done. Restart to see it."
