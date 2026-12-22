#!/bin/bash
# thony (22/12): HDMI nero in Hyprland. Da lanciare con sudo.
#  1. /dev/dri/nvidia-dgpu: la regola udev cercava la RTX a 0000:01:00.0, ma sta a
#     0000:02:00.0. Senza quel link Hyprland (AQ_DRM_DEVICES) non apre la RTX, a cui
#     e' collegata l'HDMI. Ora la riconosce dal produttore, non dal numero PCI.
#  2. login SDDM: campo password su ogni schermo.
# Rilanciabile. Non tocca kernel, MUX ne' dgpu_disable.
set -euo pipefail
[ "$EUID" -eq 0 ] || { echo "Lancialo con sudo"; exit 1; }

R=/etc/udev/rules.d/90-gpu-names.rules
[ -e "$R.bak-hdmi" ] || cp -p "$R" "$R.bak-hdmi"
NEW='KERNEL=="card[0-9]", SUBSYSTEM=="drm", ATTRS{vendor}=="0x10de", SYMLINK+="dri/nvidia-dgpu"'
sed -i '/dri\/nvidia-dgpu/d' "$R"
echo "$NEW" >> "$R"
udevadm control --reload
for c in /sys/class/drm/card[0-9]; do
  if [ "$(cat "$c/device/vendor")" = 0x10de ]; then udevadm trigger --action=change "$c"; fi
done
udevadm settle
echo "== regole:"; cat "$R"
echo "== link:"; ls -l /dev/dri/intel-igpu /dev/dri/nvidia-dgpu

M=/usr/share/sddm/themes/lucid/Main.qml
if grep -q 'readonly property bool primary: true' "$M"; then
  echo "== SDDM: gia' a posto"
elif grep -q 'readonly property bool primary: (typeof primaryScreen' "$M" && grep -q 'Lock.driver = surface.primary;' "$M"; then
  cp -p "$M" "$M.bak-hdmi"
  sed -i -e 's|readonly property bool primary: (typeof primaryScreen.*|readonly property bool primary: true // thony: campo password su ogni schermo|' \
         -e 's|Lock.driver = surface.primary;|Lock.driver = (typeof primaryScreen === "undefined") ? true : primaryScreen;|' "$M"
  echo "== SDDM: campo password su ogni schermo"
else
  echo "== SDDM: Main.qml diverso dal previsto, non l'ho toccato"
fi
