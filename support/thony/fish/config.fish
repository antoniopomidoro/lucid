source /usr/share/cachyos-fish-config/cachyos-config.fish

# overwrite greeting
# potentially disabling fastfetch
#function fish_greeting
#    # smth smth
#end

# added by Lucid
starship init fish | source

# added by Lucid: no greeting when a terminal opens
set -g fish_greeting

# thony: prompt transitorio. Quando premi Invio il prompt appena usato si riduce
# al solo simbolo; quello completo resta solo sull'ultima riga. Deve stare dopo
# "starship init", che definisce enable_transience.
function starship_transient_prompt_func
    starship module character
end
enable_transience
