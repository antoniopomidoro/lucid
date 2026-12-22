-------------------
---- GLASS ----
-------------------

-- Per-app translucency. Lucid Settings > Glass picks the apps and writes them
-- to ~/.config/hypr/lucid-glass.lua, which is read on every apply, so a change
-- there needs no reload. Nothing here runs unless that file exists.

local M = {}

M.data = os.getenv("HOME") .. "/.config/hypr/lucid-glass.lua"

-- the file is data only, so it runs with an empty environment
local function config()
    local chunk = loadfile(M.data, "t", {})
    local ok, cfg = false, nil
    if chunk then ok, cfg = pcall(chunk) end
    if not ok or type(cfg) ~= "table" or type(cfg.apps) ~= "table" then
        return { apps = {} }
    end
    return cfg
end

local function lower(s)
    return string.lower(tostring(s or ""))
end

-- window rules take regex, so names are escaped and matched whole
local function pattern(list)
    local out = {}
    for _, s in ipairs(list) do
        out[#out + 1] = (tostring(s):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?%{%}|\\]", "\\%0"))
    end
    return "(?i)^(" .. table.concat(out, "|") .. ")$"
end

-- rules cannot be removed, only switched off, so each apply retires the last set
local rules = {}
-- what the last apply left on screen, so an app dropped from the list can be
-- put back rather than staying at whatever it was given
local touched = {}
-- thony: lo stesso per la sfocatura tolta app per app (blur = false nel file)
local touchedBlur = {}
-- thony: a schermo intero le app in glass tornano piene (opaque_fullscreen nel file)
local opaqueFs = false
-- thony: finestra piena se il titolo contiene un sito di video (video_titles nel file)
local videoTitles = {}
-- thony: le impostazioni del terminale a tendina, dall'ultimo apply
local dropdown = {}
local current = {}

local function isFullscreen(w)
    local f = w and w.fullscreen
    return f == true or (type(f) == "number" and f > 0)
end

-- l'opacità che spetta a una finestra adesso: nil se non è un'app in glass
local function opacityFor(w)
    local o = current[lower(w.class)]
    if o == nil then return nil end
    if opaqueFs and isFullscreen(w) then return 1.0 end
    local title = lower(w.title)
    for _, t in ipairs(videoTitles) do
        if string.find(title, t, 1, true) then return 1.0 end
    end
    return o
end

function M.apply()
    local cfg = config()
    -- thony: in pcall, così una regola senza set_enabled non blocca il resto
    for _, r in ipairs(rules) do pcall(function() r:set_enabled(false) end) end
    rules = {}

    local want = {}
    local noblur = {}
    for _, app in ipairs(cfg.apps or {}) do
        local opacity = tonumber(app.opacity)
        if opacity and type(app.class) == "table" and #app.class > 0 then
            -- thony: " override" = opacità assoluta invece di moltiplicatore, così regola
            -- e set_prop sulle finestre già aperte non si moltiplicano tra loro
            rules[#rules + 1] = hl.window_rule({
                match   = { class = pattern(app.class) },
                opacity = string.format("%.2f override", opacity),
            })
            for _, c in ipairs(app.class) do want[lower(c)] = opacity end
        end
        -- thony: niente sfocatura dietro questa app
        if app.blur == false and type(app.class) == "table" and #app.class > 0 then
            rules[#rules + 1] = hl.window_rule({
                match   = { class = pattern(app.class) },
                no_blur = true,
            })
            for _, c in ipairs(app.class) do noblur[lower(c)] = true end
        end
    end

    opaqueFs = cfg.opaque_fullscreen == true
    videoTitles = {}
    if type(cfg.video_titles) == "table" then
        for _, t in ipairs(cfg.video_titles) do videoTitles[#videoTitles + 1] = lower(t) end
    end
    current = want
    -- thony: chi dichiara di mostrare un video (content type) parte già pieno
    if opaqueFs then
        local all = {}
        for _, app in ipairs(cfg.apps or {}) do
            if tonumber(app.opacity) and type(app.class) == "table" then
                for _, c in ipairs(app.class) do all[#all + 1] = c end
            end
        end
        if #all > 0 then
            pcall(function()
                rules[#rules + 1] = hl.window_rule({
                    match   = { class = pattern(all), content = "video" },
                    opacity = "1.00 override",
                })
            end)
        end
    end

    -- a rule only meets a window as that window opens, so anything already up
    -- is set by hand; without this nothing moves until the app is restarted
    for _, w in ipairs(hl.get_windows() or {}) do
        local cls = lower(w.class)
        local opacity = opacityFor(w) or (touched[cls] and 1.0 or nil)
        if opacity then
            hl.dispatch(hl.dsp.window.set_prop({ window = w, prop = "opacity", value = string.format("%.2f override", opacity) }))
        end
        -- thony: anche la sfocatura sulle finestre già aperte. Il valore di set_prop
        -- è una stringa ("1"/"0", come nel wiki): un false Lua conta come mancante
        if noblur[cls] or touchedBlur[cls] then
            pcall(function()
                hl.dispatch(hl.dsp.window.set_prop({ window = w, prop = "no_blur", value = noblur[cls] and "1" or "0" }))
            end)
        end
    end
    touched = want
    touchedBlur = noblur

    -- thony: il terminale a tendina (F12): flottante, nel workspace speciale
    -- "dropdown", con posizione e misure scritte da Lucid
    dropdown = type(cfg.dropdown) == "table" and cfg.dropdown or {}
    if tonumber(dropdown.w) and tonumber(dropdown.h) then
        pcall(function()
            rules[#rules + 1] = hl.window_rule({
                match     = { class = "^(kitty-dropdown)$" },
                float     = true,
                workspace = "special:dropdown silent",
                size      = { tonumber(dropdown.w), tonumber(dropdown.h) },
                move      = { tonumber(dropdown.x) or 0, tonumber(dropdown.y) or 0 },
            })
        end)
    end
    if dropdown.blur == false then
        pcall(function()
            rules[#rules + 1] = hl.window_rule({ match = { class = "^(kitty-dropdown)$" }, no_blur = true })
        end)
    end

    -- thony: sfocatura spenta ovunque. Stesso metodo della game mode: hl.config
    -- vale subito per tutte le finestre aperte, e il valore di prima resta in un
    -- globale (LucidBlurOff) per rimetterlo. Se la game mode è attiva è lei a
    -- custodire il valore vero, quindi si lavora sulla sua copia.
    local key = "decoration.blur.enabled"
    local gm = type(LucidGameMode) == "table" and LucidGameMode[key] ~= nil
    if cfg.blur_off == true then
        if LucidBlurOff == nil then
            if gm then
                LucidBlurOff = LucidGameMode[key]
            else
                local ok, v = pcall(hl.get_config, key)
                if ok and v ~= nil then LucidBlurOff = v else LucidBlurOff = true end
            end
        end
        if gm then LucidGameMode[key] = false else pcall(hl.config, { [key] = false }) end
    elseif LucidBlurOff ~= nil then
        if gm then LucidGameMode[key] = LucidBlurOff else pcall(hl.config, { [key] = LucidBlurOff }) end
        LucidBlurOff = nil
    end
end

-- thony: quando cambia lo schermo intero, il titolo (la scheda) o si apre una
-- finestra, si rimette l'opacità giusta
local function refresh(w)
    if not w then return end
    local o = opacityFor(w)
    if o then
        hl.dispatch(hl.dsp.window.set_prop({ window = w, prop = "opacity", value = string.format("%.2f override", o) }))
    end
end
for _, ev in ipairs({ "window.fullscreen", "window.title", "window.open" }) do
    pcall(hl.on, ev, refresh)
end

-- thony: F12 la prima volta. Il workspace si mostra quando arriva kitty, non
-- prima: mostrato vuoto, Hyprland lo richiudeva e kitty finiva nascosto
local dropdownWaiting = 0
pcall(hl.on, "window.open", function(w)
    if not w or lower(w.class) ~= "kitty-dropdown" then return end
    if os.time() - dropdownWaiting > 20 then return end
    dropdownWaiting = 0
    local shown = hl.get_active_special_workspace()
    if not (shown and shown.name == "special:dropdown") then
        hl.dispatch(hl.dsp.workspace.toggle_special("dropdown"))
    end
    hl.dispatch(hl.dsp.focus({ window = w }))
end)

-- thony: F12. La prima volta apre kitty (la regola lo manda nel workspace
-- speciale), poi mostra e nasconde il workspace speciale "dropdown"
function M.dropdown()
    local open = false
    for _, w in ipairs(hl.get_windows() or {}) do
        if lower(w.class) == "kitty-dropdown" then open = true break end
    end
    if not open then
        local sock = dropdown.socket or "/tmp/kitty-dropdown"
        hl.exec_cmd(string.format("kitty --class kitty-dropdown -o background_opacity=%.2f"
            .. " -o dynamic_background_opacity=yes -o allow_remote_control=socket-only"
            .. " -o listen_on=unix:%s -o confirm_os_window_close=0",
            tonumber(dropdown.opacity) or 0.8, sock))
        dropdownWaiting = os.time() -- thony: lo mostra window.open (sopra)
        return
    end
    hl.dispatch(hl.dsp.workspace.toggle_special("dropdown"))
end

-- the settings page runs hyprctl eval 'LucidGlass.apply()' after a change
LucidGlass = M
pcall(M.apply)

return M
