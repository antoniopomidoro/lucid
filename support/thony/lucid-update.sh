#!/usr/bin/env bash
# thony: aggiorna Lucid tenendo le mie modifiche. Al posto del pulsante Aggiorna.
#   1. salva nel fork quello che ho cambiato sul PC (shell e Hyprland)
#   2. unisce l'ultima versione di Sn3akyy1/lucid (merge di upstream/main)
#   3. reinstalla la shell dal fork e rimette i miei file di Hyprland
#   4. pusha il branch thony
#
#   lucid-update.sh            tutto
#   lucid-update.sh --save     solo il punto 1 + push (per salvare le modifiche)

set -euo pipefail

REPO="$HOME/lucid"
SHELL_DIR="$HOME/.config/quickshell"
HYPR="$HOME/.config/hypr"
# i file di Hyprland che ho cambiato io (gli altri restano quelli di Lucid)
HYPR_FILES=(hyprland.lua modules/autostart.lua modules/env.lua modules/glass.lua modules/input.lua)

ok()  { printf '  \033[32mok\033[0m   %s\n' "$1"; }
die() { printf '  \033[31mfail\033[0m %s\n' "$1" >&2; exit 1; }

cd "$REPO"
[ "$(git branch --show-current)" = thony ] || die "~/lucid non è sul branch thony"

# ---- 1. dal PC al fork ----
# i file della shell già nel repo e cambiati sul PC, più i .qml/.js nuovi
# (stato, backup e roba generata restano fuori)
changed=0
while IFS= read -r -d '' live; do
    rel="${live#"$SHELL_DIR"/}"
    case "$rel" in
        *.bak*|*.json|*.qsb|*/__pycache__/*|*.pyc) continue ;;
    esac
    tracked=$(git ls-files --error-unmatch -- "$rel" >/dev/null 2>&1 && echo 1 || echo 0)
    if [ "$tracked" = 1 ]; then
        cmp -s "$live" "$rel" && continue
    else
        case "$rel" in *.qml|*.js) ;; *) continue ;; esac
    fi
    mkdir -p "$(dirname "$rel")"
    cp "$live" "$rel"
    echo "    shell: $rel"
    changed=1
done < <(find "$SHELL_DIR" -type f -print0)

for f in "${HYPR_FILES[@]}"; do
    if ! cmp -s "$HYPR/$f" "support/hypr/$f"; then
        cp "$HYPR/$f" "support/hypr/$f"; echo "    hypr: $f"; changed=1
    fi
done
if ! cmp -s "$HYPR/hypr-user.lua" support/thony/hypr-user.lua; then
    cp "$HYPR/hypr-user.lua" support/thony/hypr-user.lua; echo "    hypr: hypr-user.lua"; changed=1
fi

# kitty, fish e Matugen: solo come copia di sicurezza nel fork (non vengono reinstallati)
for f in kitty/kitty.conf kitty/thony.conf kitty/quick-access-terminal.conf \
         fish/config.fish fish/conf.d/thony.fish matugen/config.toml matugen/templates/fish-colors.fish \
         starship.toml fastfetch/config.jsonc; do
    src="$HOME/.config/$f"; dst="support/thony/$f"
    if [ -f "$src" ] && ! cmp -s "$src" "$dst"; then
        mkdir -p "$(dirname "$dst")"; cp "$src" "$dst"; echo "    copia: $f"; changed=1
    fi
done

# hz-eco.sh (60 Hz a batteria) vive in ~/.local/bin: copia di sicurezza nel fork
if [ -f "$HOME/.local/bin/hz-eco.sh" ] && ! cmp -s "$HOME/.local/bin/hz-eco.sh" support/thony/hz-eco.sh; then
    cp "$HOME/.local/bin/hz-eco.sh" support/thony/hz-eco.sh; echo "    copia: hz-eco.sh"; changed=1
fi

git add -A
if ! git diff --cached --quiet; then
    git commit -q -m "thony: modifiche dal PC ($(date +%F))"
    ok "salvate le modifiche dal PC: $(git log -1 --format=%h)"
else
    ok "niente di nuovo sul PC"
fi

if [ "${1:-}" = "--save" ]; then
    git push -q origin thony && ok "pushato"
    exit 0
fi

# ---- 2. ultima versione di Lucid ----
git fetch -q upstream
before=$(cat VERSION)
if git merge-base --is-ancestor upstream/main HEAD; then
    ok "Lucid è già aggiornato (v$before)"
else
    if ! git merge -q --no-edit upstream/main; then
        echo
        echo "  Conflitti tra le mie modifiche e il nuovo Lucid in:"
        git diff --name-only --diff-filter=U | sed 's/^/    /'
        echo "  Sistemali (cerca <<<<<<<), poi:  git add -A && git commit --no-edit"
        echo "  e rilancia questo script. Per annullare:  git merge --abort"
        exit 1
    fi
    ok "Lucid v$before -> v$(cat VERSION)"
fi

# ---- 3. reinstalla dal fork ----
./install.sh --terminal -y --skip-deps --no-look --no-apps --no-wallpapers --no-sddm --no-plugins --no-hypr
for f in "${HYPR_FILES[@]}"; do install -m 644 "support/hypr/$f" "$HYPR/$f"; done
install -m 644 support/thony/hypr-user.lua "$HYPR/hypr-user.lua"
ok "shell e Hyprland aggiornati"

# ---- 4. push ----
git push -q origin thony && ok "pushato su $(git remote get-url origin)"

hyprctl reload >/dev/null 2>&1 || true
pkill -x quickshell || true
setsid -f "$HOME/.config/lucid/launch-shell.sh" >/dev/null 2>&1
ok "shell riavviata"
