# thony: le mie aggiunte a fish (15/12). I colori sono in matugen-colors.fish,
# rigenerato da Matugen a ogni cambio di sfondo.

# ---- zoxide: "z parola" salta alla cartella più usata che la contiene ----
if type -q zoxide
    zoxide init fish | source
end

# ---- cat con colori e numeri di riga (bat) ----
if type -q bat
    alias cat 'bat --paging=never --style=numbers'
end

# ---- abbreviazioni: si espandono quando premi spazio ----
# git
abbr -a gs  git status
abbr -a ga  git add
abbr -a gaa git add -A
abbr -a gc  git commit -m
abbr -a gca git commit --amend
abbr -a gp  git push
abbr -a gpl git pull
abbr -a gd  git diff
abbr -a gl  git log --oneline --graph --decorate -20
abbr -a gsw git switch
abbr -a gb  git branch
# pacchetti
abbr -a pi  sudo pacman -S
abbr -a pr  sudo pacman -Rns
abbr -a pq  pacman -Qs
abbr -a pss pacman -Ss
# servizi e log
abbr -a ssc sudo systemctl
abbr -a usc systemctl --user
abbr -a jf  journalctl -f
abbr -a jb  journalctl -b -p warning
# Lucid e Hyprland
abbr -a hr  hyprctl reload
abbr -a qsr 'pkill -x quickshell; setsid -f ~/.config/lucid/launch-shell.sh'
abbr -a lu  ~/lucid/support/thony/lucid-update.sh
