-- Blakzen OS · sesión Hyprland
local terminal = "foot"
local browser  = "bzn-navegador abrir"   -- el navegador por defecto (Ajustes → Apps por defecto)
local files    = "nautilus"
local shell    = "qs -c blakzen"
-- el menú de inicio va en su propio proceso
local menu     = "qs -p /etc/xdg/quickshell/blakzen/menu.qml"
-- el escritorio lo abre bzn-escritorio, que lo vuelve a abrir si se cierra o se cuelga
local desktop  = "command -v bzn-escritorio >/dev/null && exec bzn-escritorio || exec qs -c blakzen"

-- El aspecto de las ventanas (marco, sombra, barra de título) y su manejo los pone el sistema en
-- /usr/share/blakzen/hypr/windows.lua, que se actualiza con él; esta marca le dice que este archivo
-- ya no fija nada de eso (2) y que el escritorio lo abre bzn-escritorio (3).
blakzen = { skel = 3 }

-- la resolución preferida de cada pantalla, a su frecuencia más alta
hl.monitor({ output = "", mode = "highrr", position = "auto", scale = "auto" })

hl.env("XCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("XCURSOR_THEME", "Adwaita")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
-- apps de la Tienda (Flatpak): sus lanzadores e iconos
hl.env("XDG_DATA_DIRS", os.getenv("HOME") .. "/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share:/usr/share")

hl.on("hyprland.start", function()
    hl.exec_cmd(desktop)
    -- historial del portapapeles (texto e imágenes) para Super + Mayús + V
    hl.exec_cmd("wl-paste --type text --watch cliphist -max-items 200 store")
    hl.exec_cmd("wl-paste --type image --watch cliphist -max-items 200 store")
    -- aviso al conectar una memoria USB o una tarjeta
    hl.exec_cmd("bzn-usb")
end)

hl.config({
    general = {
        layout = "dwindle",
        -- ventanas manejables: se agarran por el borde y las libres se imantan entre sí
        resize_on_border        = true,
        extend_border_grab_area = 12,
        hover_icon_on_border    = true,
        snap = { enabled = true, window_gap = 14, monitor_gap = 18, respect_gaps = true },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    -- sin la ventana de «Hyprland updated» ni la de donaciones: las versiones las lleva Blakzen
    ecosystem = { no_update_news = true, no_donation_nag = true },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo   = true,
        disable_splash_rendering = true,
        background_color        = 0xff07080b,
        -- si el shell se reinicia con la pantalla bloqueada, vuelve a ponerla en vez de dejarla en rojo
        allow_session_lock_restore = true,
    },
    input = {
        kb_layout    = "es",
        follow_mouse = 1,
        touchpad     = { natural_scroll = true },
    },
})

hl.curve("blakzen", { type = "bezier", points = { {0.2, 0.8}, {0.2, 1} } })
hl.animation({ leaf = "global",     enabled = true, speed = 3, bezier = "blakzen" })
hl.animation({ leaf = "windowsIn",  enabled = true, speed = 3, bezier = "blakzen", style = "popin 92%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2, bezier = "blakzen", style = "popin 92%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "blakzen", style = "fade" })

-- las superficies del shell (barra, lanzador) desenfocan lo que tienen detrás
hl.layer_rule({ name = "blakzen-blur", match = { namespace = "^blakzen-(bar|launcher|panel)$" }, blur = true, ignore_alpha = 0.5 })

local mod = "SUPER"
hl.bind(mod .. " + Return", hl.dsp.exec_cmd(terminal))
hl.bind(mod .. " + B",      hl.dsp.exec_cmd(browser))
hl.bind(mod .. " + E",      hl.dsp.exec_cmd(files))
hl.bind(mod .. " + space",  hl.dsp.exec_cmd(menu .. " ipc call launcher toggle || bzn-app open menu"))
hl.bind(mod .. " + Q",      hl.dsp.window.close())
hl.bind(mod .. " + V",      function() blakzen.toggle_float() end)
hl.bind(mod .. " + F",      hl.dsp.window.fullscreen())
hl.bind(mod .. " + SHIFT + E", hl.dsp.exit())
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd("bzn-app toggle monitor"))
hl.bind(mod .. " + I",      hl.dsp.exec_cmd("bzn-app open ajustes"))
hl.bind(mod .. " + L",      hl.dsp.exec_cmd("bzn-app open bloqueo"))
-- capturas: Impr Pant elige un área; con Mayús, la pantalla; con Alt, la ventana activa.
-- Super + Mayús + S abre la barra de captura y grabación (windows.lua)
hl.bind("Print",               hl.dsp.exec_cmd("bzn-captura area"))
hl.bind("SHIFT + Print",       hl.dsp.exec_cmd("bzn-captura pantalla"))
hl.bind("ALT + Print",         hl.dsp.exec_cmd("bzn-captura ventana"))
-- grabar la pantalla: un clic, la pantalla entera; arrastrar, un área. Otra vez, para
hl.bind(mod .. " + SHIFT + R", hl.dsp.exec_cmd("qs -c blakzen ipc call record toggle"))
-- accesibilidad: lupa (alrededor del puntero) y lector de pantalla
hl.bind(mod .. " + ALT + 8",           hl.dsp.exec_cmd("qs -c blakzen ipc call a11y zoomToggle"))
hl.bind(mod .. " + ALT + plus",        hl.dsp.exec_cmd("qs -c blakzen ipc call a11y zoomIn"))
hl.bind(mod .. " + ALT + equal",       hl.dsp.exec_cmd("qs -c blakzen ipc call a11y zoomIn"))
hl.bind(mod .. " + ALT + KP_Add",      hl.dsp.exec_cmd("qs -c blakzen ipc call a11y zoomIn"))
hl.bind(mod .. " + ALT + minus",       hl.dsp.exec_cmd("qs -c blakzen ipc call a11y zoomOut"))
hl.bind(mod .. " + ALT + KP_Subtract", hl.dsp.exec_cmd("qs -c blakzen ipc call a11y zoomOut"))
hl.bind(mod .. " + ALT + S",           hl.dsp.exec_cmd("qs -c blakzen ipc call a11y reader"))
-- portapapeles (historial) y emojis: modos del lanzador
hl.bind(mod .. " + SHIFT + V", hl.dsp.exec_cmd("bzn-app open menu clip"))
hl.bind(mod .. " + period",    hl.dsp.exec_cmd("bzn-app open menu emoji"))

-- teclas especiales: las atiende el shell (volumen, brillo y música, con su indicador en pantalla)
-- «locked»: funcionan también con la pantalla bloqueada
local function key(name) return hl.dsp.exec_cmd(shell .. " ipc call keys press " .. name) end
hl.bind("XF86AudioRaiseVolume",  key("volume-up"),       { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  key("volume-down"),     { locked = true, repeating = true })
hl.bind("XF86AudioMute",         key("mute"),            { locked = true })
hl.bind("XF86AudioMicMute",      key("mic-mute"),        { locked = true })
hl.bind("XF86MonBrightnessUp",   key("brightness-up"),   { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", key("brightness-down"), { locked = true, repeating = true })
hl.bind("XF86AudioPlay",         key("play"),            { locked = true })
hl.bind("XF86AudioPause",        key("play"),            { locked = true })
hl.bind("XF86AudioNext",         key("next"),            { locked = true })
hl.bind("XF86AudioPrev",         key("previous"),        { locked = true })
-- botón de encendido y tapa (logind los deja al shell según Ajustes → Energía)
hl.bind("XF86PowerOff",          key("power"),           { locked = true })
hl.bind("switch:on:Lid Switch",  key("lid-close"),       { locked = true })
hl.bind("switch:off:Lid Switch", key("lid-open"),        { locked = true })

-- Super + flechas coloca la ventana; Super + Alt + flechas cambia el foco
for _, dir in ipairs({ "left", "right", "up", "down" }) do
    hl.bind(mod .. " + " .. dir,         function() blakzen.key(dir) end)
    hl.bind(mod .. " + ALT + " .. dir,   hl.dsp.focus({ direction = dir }))
end

for i = 1, 9 do
    hl.bind(mod .. " + " .. i,           hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. " + SHIFT + " .. i,   hl.dsp.window.move({ workspace = i }))
end

hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- barras de título de Blakzen (plugin hyprbars, paquete blakzen-hyprbars): cerrar, maximizar y arrastrar.
-- Su aspecto y sus botones los pone windows.lua; si el plugin no carga (otra versión de Hyprland),
-- las ventanas siguen funcionando sin barra.
pcall(hl.plugin.load, "/usr/lib/blakzen/hyprbars.so")

-- aspecto y manejo de las ventanas (arrastre con zonas sugeridas, modo libre): /usr/share/blakzen/hypr/windows.lua
dofile("/usr/share/blakzen/hypr/windows.lua")

-- lo que se cambia en Ajustes (teclado, ratón, pantallas): lo genera la app en ~/.config/blakzen/hypr.lua
local ajustes = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/blakzen/hypr.lua"
local fh = io.open(ajustes)
if fh then
    fh:close()
    local ok, err = pcall(dofile, ajustes)
    if not ok then print("blakzen: error en " .. ajustes .. ": " .. tostring(err)) end
end
