-- hypr-user.lua: le mie impostazioni, caricate per ultime (vincono su quelle di Lucid)
-- (vuoto per ora: la sfocatura è disattivata solo su barra, dock e widget,
--  direttamente nei file QML di Lucid - vedi commenti "thony:")

-- JetBrains Toolbox: da flottante si sposta da solo in alto a destra, sotto la barra.
-- lo mettiamo nella griglia come una finestra normale: lì la posizione la decide
-- Hyprland, quindi sta sotto la barra con la stessa altezza delle altre.
hl.window_rule({
    name  = "toolbox-nella-griglia",
    match = { class = "^(jetbrains-toolbox)$" },

    tile = true,
})

-- App XWayland (Steam, giochi via Proton, Toolbox) nitide con la scala 1,25:
-- senza questo, XWayland le disegna più piccole e poi le ingrandisce (sgranate).
-- Con force_zero_scaling vengono disegnate a risoluzione piena: nitide ma più piccole,
-- quindi chi può si ingrandisce da solo (Steam con la variabile qui sotto).
hl.config({
    xwayland = { force_zero_scaling = true },
})

-- Steam ingrandisce da solo la sua interfaccia (stesso valore della scala dello schermo)
hl.env("STEAM_FORCE_DESKTOPUI_SCALING", "1.25")

-- Steam: notifiche, menu e popup sono finestre flottanti separate, e Hyprland
-- arrotonda anche quelle. Le lasciamo squadrate; la finestra principale
-- (nella griglia, quindi non flottante) resta arrotondata.
hl.window_rule({
    name  = "steam-popup-squadrati",
    match = { class = "^(steam)$", float = true },

    rounding = 0,
})

-- thony: 60 Hz a batteria, 240 Hz col caricatore (vedi ~/.local/bin/hz-eco.sh)
-- solo all'avvio: con un reload della config non parte una seconda copia
hl.on("hyprland.start", function()
    hl.exec_cmd(os.getenv("HOME") .. "/.local/bin/hz-eco.sh")
end)

-- thony: terminale a tendina di kitty su F12 (logica in modules/glass.lua).
-- Il primo F12 lo avvia, poi lo mostra e lo nasconde. F12 era la calcolatrice di
-- Lucid, che però è disattivata nelle scorciatoie.
hl.bind("F12", function() if LucidGlass then LucidGlass.dropdown() end end, { description = "Terminale a tendina" })
-- la sfocatura e la trasparenza si scelgono in Lucid → Impostazioni → Glass

-- thony: sfondo anche sui monitor collegati dopo (altrimenti restano neri).
-- lo script e' ~/.local/bin/sfondo-monitor
local sfondo = os.getenv("HOME") .. "/.local/bin/sfondo-monitor"
hl.on("monitor.added", function(m)
    if m and m.name and m.name:match("^[%w-]+$") then hl.exec_cmd(sfondo .. " " .. m.name) end
end)
hl.on("hyprland.start", function() hl.exec_cmd(sfondo) end)
hl.on("config.reloaded", function() hl.exec_cmd(sfondo) end)
