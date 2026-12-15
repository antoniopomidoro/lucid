#!/usr/bin/env bash
# thony: da lanciare UNA volta. Trasforma ~/lucid nel mio fork:
#   - il repo di Sn3akyy1 diventa il remote "upstream"
#   - il mio fork su GitHub diventa "origin"
#   - le mie modifiche finiscono sul branch "thony", sopra a Lucid 1.21.2
#
#   ~/lucid/support/thony/fork-setup.sh <utente-github>

set -euo pipefail

REPO="$HOME/lucid"
UPSTREAM="Sn3akyy1/lucid"
user="${1:-}"
[ -n "$user" ] || { echo "uso: $0 <utente-github>"; exit 1; }

ok()  { printf '  \033[32mok\033[0m   %s\n' "$1"; }
die() { printf '  \033[31mfail\033[0m %s\n' "$1" >&2; exit 1; }

cd "$REPO"

# 1. il fork su GitHub: con gh lo crea da solo, altrimenti va fatto dal sito
if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
    gh repo fork "$UPSTREAM" --clone=false --remote=false >/dev/null 2>&1 || true
    ok "fork su GitHub: $user/lucid"
else
    echo "  gh non c'è o non è collegato: crea il fork da https://github.com/$UPSTREAM/fork"
    read -rp "  Fatto? [Invio per continuare] " _
fi

# 2. i remote
if ! git remote get-url upstream >/dev/null 2>&1; then
    git remote rename origin upstream
    ok "origin -> upstream ($UPSTREAM)"
fi
# rilanciato con un altro utente, l'indirizzo si aggiorna
if git remote get-url origin >/dev/null 2>&1; then
    git remote set-url origin "git@github.com:$user/lucid.git"
else
    git remote add origin "git@github.com:$user/lucid.git"
fi
ok "origin = $(git remote get-url origin)"
git fetch -q upstream
if ! err=$(git ls-remote -q origin 2>&1 >/dev/null); then
    printf '%s\n' "$err" | sed 's/^/    /'
    die "non raggiungo $(git remote get-url origin): il fork esiste? la chiave SSH è su GitHub?"
fi

# 3. il branch con le modifiche (le modifiche non committate seguono lo switch)
git switch -q -c thony 2>/dev/null || git switch -q thony
ok "branch thony"

git add -A
if git diff --cached --quiet; then
    ok "niente da committare"
else
    git commit -q -m "thony: le mie modifiche a Lucid

- pill Claude Code (da Bloom) e AirPods (da harveywuk/airpods) nella barra
- pill nitide a scala 1.25 (BarPill: layer.smooth + textureSize doppia)
- pagina Glass: glass e sfocatura per barra, dock e Lumen; sfocatura per app;
  sfocatura spenta ovunque; app opache a schermo intero e sui siti di video
- glass.lua: opacità 'override', no_blur per app, blur_off come la game mode
- launcher sempre staccato, niente sfocatura su widget, Wi-Fi Enterprise
- Hyprland: tastiera it, hypr-user.lua, tema icone e cursori
- support/thony: script di Bloom, aggiornamento e questo setup"
    ok "commit: $(git log -1 --format='%h %s')"
fi

git push -q -u origin thony
ok "pushato su $(git remote get-url origin), branch thony"

echo
echo "  Da ora in poi aggiorna Lucid con:  ~/lucid/support/thony/lucid-update.sh"
echo "  (NON col pulsante Aggiorna nelle impostazioni: installa Lucid originale e cancella le modifiche)"
