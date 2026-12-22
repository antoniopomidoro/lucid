#!/bin/bash
# thony: 60 Hz a batteria, 240 Hz (impostazioni di Lucid) col caricatore.
# Avviato da ~/.config/hypr/hypr-user.lua all'avvio di Hyprland.
#
# Perché il vecchio script (hz-eco.sh.bak) faceva freezare: usava output "eDP-1"
# con scale 1, mentre Lucid configura lo schermo come "desc:BOE NE160QD2-MZ2" con
# scale 1.25. Due regole diverse per lo stesso schermo + cambio di scala ogni volta
# = relayout completo. Qui si usano lo stesso nome e la stessa scala di Lucid, e
# per tornare a 240 Hz si richiama direttamente Lucid.
# Inoltre ora segue il caricatore (batteria sì/no), non il profilo energetico.

# stesso identico comando provato a mano l'11/12, che non ha bloccato niente
OUTPUT="eDP-1"
POSITION="0x0"
SCALE="1.25" # di riserva: la scala vera si legge da lucid-monitors.lua (vedi lucid_scale)
MODE_BATTERY="2560x1600@60"

# una sola istanza: se ne gira già una, questa esce
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/hz-eco.lock"
flock -n 9 || exit 0

# vero se un alimentatore (type = Mains) è collegato
on_ac() {
  for s in /sys/class/power_supply/*; do
    if [ "$(cat "$s/type" 2>/dev/null)" = "Mains" ] && [ "$(cat "$s/online" 2>/dev/null)" = "1" ]; then
      return 0
    fi
  done
  return 1
}

# thony: la scala scelta nelle impostazioni di Lucid (es. 1.25 o 4/3)
lucid_scale() {
  # solo la riga dello schermo interno: con un monitor esterno nel file ce n'e' piu' d'una
  s=$(grep -E "desc:BOE NE160QD2-MZ2|\"$OUTPUT\"" "$HOME/.config/hypr/lucid-monitors.lua" 2>/dev/null | grep -o "scale = \"[0-9.]*\"" | head -1 | grep -o "[0-9.]*")
  echo "${s:-$SCALE}"
}

apply() {
  if on_ac; then state=ac; else state=battery; fi
  [ "$state" = "$last" ] && return
  last=$state
  if [ "$state" = battery ]; then
    hyprctl eval "hl.monitor({ output = \"$OUTPUT\", mode = \"$MODE_BATTERY\", position = \"$POSITION\", scale = \"$(lucid_scale)\", vrr = 0 })" > /dev/null
  else
    hyprctl eval 'LucidMonitors.apply()' > /dev/null
  fi
}

apply
# udevadm stampa una riga a ogni evento del sottosistema power_supply
# (caricatore collegato/scollegato, ma anche aggiornamenti della batteria:
# per questo apply() non fa niente se lo stato non è cambiato).
# 9>&- chiude il lock per udevadm: altrimenti, uccidendo lo script, udevadm
# resta vivo col lock in mano e la copia nuova esce subito senza fare niente
udevadm monitor --udev --subsystem-match=power_supply 9>&- |
  while read -r _; do apply; done
