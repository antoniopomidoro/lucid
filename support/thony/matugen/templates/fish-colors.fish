# generato da Matugen (template in ~/.config/matugen/templates/fish-colors.fish):
# i colori dell'evidenziazione di fish e di fzf, presi dallo sfondo come kitty

# riga di comando
set -g fish_color_normal         {{colors.on_surface.default.hex_stripped}}
set -g fish_color_command        {{colors.primary.default.hex_stripped}} --bold
set -g fish_color_keyword        {{colors.tertiary.default.hex_stripped}} --bold
set -g fish_color_param          {{colors.on_surface.default.hex_stripped}}
set -g fish_color_option         {{colors.secondary.default.hex_stripped}}
set -g fish_color_quote          {{colors.secondary.default.hex_stripped}}
set -g fish_color_redirection    {{colors.tertiary.default.hex_stripped}}
set -g fish_color_operator       {{colors.tertiary.default.hex_stripped}}
set -g fish_color_escape         {{colors.tertiary.default.hex_stripped}}
set -g fish_color_end            {{colors.primary.default.hex_stripped}}
set -g fish_color_error          {{colors.error.default.hex_stripped}}
set -g fish_color_comment        {{colors.outline.default.hex_stripped}} --italics
set -g fish_color_autosuggestion {{colors.outline.default.hex_stripped}}
set -g fish_color_valid_path     --underline
set -g fish_color_search_match   --background={{colors.secondary_container.default.hex_stripped}}
set -g fish_color_selection      --background={{colors.secondary_container.default.hex_stripped}}

# il menu dei completamenti (Tab)
set -g fish_pager_color_prefix      {{colors.primary.default.hex_stripped}} --bold
set -g fish_pager_color_completion  {{colors.on_surface.default.hex_stripped}}
set -g fish_pager_color_description {{colors.outline.default.hex_stripped}}
set -g fish_pager_color_progress    {{colors.on_primary.default.hex_stripped}} --background={{colors.primary.default.hex_stripped}}
set -g fish_pager_color_selected_background --background={{colors.secondary_container.default.hex_stripped}}

# fzf (Ctrl+R, Ctrl+Alt+F...)
set -gx FZF_DEFAULT_OPTS "--color=fg:{{colors.on_surface.default.hex}},hl:{{colors.primary.default.hex}},fg+:{{colors.on_surface.default.hex}},bg+:{{colors.secondary_container.default.hex}},hl+:{{colors.primary.default.hex}},prompt:{{colors.primary.default.hex}},pointer:{{colors.primary.default.hex}},marker:{{colors.tertiary.default.hex}},info:{{colors.outline.default.hex}},border:{{colors.outline.default.hex}},header:{{colors.secondary.default.hex}} --border=rounded --layout=reverse --height=50%"
