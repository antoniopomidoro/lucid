#!/usr/bin/env bash
# thony: installa (o toglie) solo il backend di Bloom (teslaoruz/bloom-bar) per la
# pill ClaudeCode di Lucid. L'install.sh originale vuole caelestia o noctalia;
# qui si fanno solo i passi che servono davvero:
#   1. copia hook, daemon e focus.sh in ~/.local/share/claude-tray
#   2. aggiunge gli hook a ~/.claude/settings.json e mette lo shim davanti alla
#      tua statusline (la tua resta com'è: lo shim la richiama con lo stesso input)
#   3. avvia il servizio utente claude-tray
#
#   bloom-lucid.sh            installa / aggiorna
#   bloom-lucid.sh --remove   toglie tutto e rimette la statusline di prima

set -euo pipefail

REPO="$HOME/.local/src/bloom-bar"
INSTALL="$HOME/.local/share/claude-tray"
UNITS="$HOME/.config/systemd/user"

ok()  { printf '  \033[32mok\033[0m   %s\n' "$1"; }
die() { printf '  \033[31mfail\033[0m %s\n' "$1" >&2; exit 1; }

# le sole funzioni di configure.py che toccano Claude Code, senza la parte di caelestia
wire() {
    python3 - "$REPO/tools" "$1" <<'EOF'
import sys
sys.path.insert(0, sys.argv[1])
import configure as c
s = c.load(c.SETTINGS)
if sys.argv[2] == "install":
    print("  hook aggiunti:", ", ".join(c.wire_hooks(s)) or "nessuno (c'erano già)")
    print("  statusline:", c.wrap_statusline(s))
    c.save(c.SETTINGS, s)          # la prima volta salva settings.json.bak-caelestia-claude-code
else:
    print("  hook tolti da:", ", ".join(c.unwire_hooks(s)) or "niente")
    print("  statusline:", c.unwrap_statusline(s))
    c.save(c.SETTINGS, s, backup=False)
EOF
}

if [ "${1:-}" = "--remove" ]; then
    systemctl --user disable --now claude-tray.service >/dev/null 2>&1 || true
    rm -f "$UNITS/claude-tray.service"
    systemctl --user daemon-reload
    ok "servizio tolto"
    [ -d "$REPO" ] && wire remove
    rm -rf "$INSTALL"
    ok "$INSTALL tolto"
    exit 0
fi

command -v python3 >/dev/null || die "manca python3"
python3 -c 'import gi; gi.require_version("GLib", "2.0")' 2>/dev/null ||
    die "manca python-gobject:  sudo pacman -S python-gobject"
[ -d "$HOME/.claude" ] || die "~/.claude non c'è: apri Claude Code una volta e rilancia"

if [ -d "$REPO/.git" ]; then
    git -C "$REPO" pull -q --ff-only && ok "bloom-bar aggiornato"
else
    mkdir -p "$(dirname "$REPO")"
    git clone -q https://github.com/teslaoruz/bloom-bar "$REPO" && ok "bloom-bar scaricato in $REPO"
fi

mkdir -p "$INSTALL/icons" "$UNITS"
install -m 755 "$REPO"/src/*.py "$REPO"/src/focus.sh "$INSTALL/"
install -m 644 "$REPO"/src/icons/* "$INSTALL/icons/"
install -m 644 "$REPO"/systemd/claude-tray.service "$UNITS/"
ok "file in $INSTALL"

wire install

systemctl --user daemon-reload
systemctl --user enable --now claude-tray.service >/dev/null 2>&1
systemctl --user restart claude-tray.service
ok "servizio claude-tray: $(systemctl --user is-active claude-tray.service)"

echo
echo "  Fatto. I limiti compaiono appena una sessione di Claude Code disegna la statusline."
