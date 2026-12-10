-- Blakzen OS · sesión Hyprland
local accent   = "rgba(7cf5c8cc)"
local terminal = "foot"
local browser  = "bzn-navegador abrir"   -- el navegador por defecto (Ajustes → Apps por defecto)
local files    = "nautilus"
local shell    = "qs -c blakzen"

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

hl.env("XCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("XCURSOR_THEME", "Adwaita")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
-- apps de la Tienda (Flatpak): sus lanzadores e iconos
hl.env("XDG_DATA_DIRS", os.getenv("HOME") .. "/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share:/usr/share")

hl.on("hyprland.start", function()
    hl.exec_cmd(shell)
    -- historial del portapapeles (texto e imágenes) para Super + Mayús + V
    hl.exec_cmd("wl-paste --type text --watch cliphist -max-items 200 store")
    hl.exec_cmd("wl-paste --type image --watch cliphist -max-items 200 store")
    -- aviso al conectar una memoria USB o una tarjeta
    hl.exec_cmd("bzn-usb")
end)

hl.config({
    general = {
        gaps_in     = 5,
        gaps_out    = 10,
        border_size = 2,
        col = {
            active_border   = accent,
            inactive_border = "rgba(ffffff1f)",
        },
        layout = "dwindle",
        -- ventanas manejables: se agarran por el borde y las libres se imantan entre sí
        resize_on_border        = true,
        extend_border_grab_area = 12,
        hover_icon_on_border    = true,
        snap = { enabled = true, window_gap = 14, monitor_gap = 18, respect_gaps = true },
    },
    decoration = {
        rounding       = 14,
        rounding_power = 2,
        shadow = { enabled = true, range = 30, render_power = 3, color = 0x99000000 },
        blur   = { enabled = true, size = 8, passes = 3, vibrancy = 0.17 },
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
hl.bind(mod .. " + space",  hl.dsp.exec_cmd(shell .. " ipc call launcher toggle"))
hl.bind(mod .. " + Q",      hl.dsp.window.close())
hl.bind(mod .. " + V",      function() blakzen.toggle_float() end)
hl.bind(mod .. " + F",      hl.dsp.window.fullscreen())
hl.bind(mod .. " + SHIFT + E", hl.dsp.exit())
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd(shell .. " ipc call monitor toggle"))
hl.bind(mod .. " + I",      hl.dsp.exec_cmd(shell .. " ipc call settings open"))
hl.bind(mod .. " + L",      hl.dsp.exec_cmd(shell .. " ipc call lock lock"))
-- capturas: Impr Pant elige un área; con Mayús, la pantalla; con Alt, la ventana activa
hl.bind("Print",               hl.dsp.exec_cmd("bzn-captura area"))
hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd("bzn-captura area"))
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
hl.bind(mod .. " + SHIFT + V", hl.dsp.exec_cmd(shell .. " ipc call launcher clipboard"))
hl.bind(mod .. " + period",    hl.dsp.exec_cmd(shell .. " ipc call launcher emoji"))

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
-- Los colores los pone bzn-style según el modo; si el plugin no carga (otra versión de Hyprland),
-- las ventanas siguen funcionando sin barra.
local bars = pcall(hl.plugin.load, "/usr/lib/blakzen/hyprbars.so") and hl.plugin and hl.plugin.hyprbars
if bars then
    hl.config({ plugin = { hyprbars = {
        bar_height = 30,
        bar_color = "rgb(0b0c11)",
        ["col.text"] = "rgb(c9cdd6)",
        bar_text_font = "Inter",
        bar_text_size = 10,
        bar_text_weight = "medium",
        bar_text_align = "center",
        bar_padding = 12,
        bar_button_padding = 9,
        bar_part_of_window = true,
        bar_precedence_over_border = true,
        icon_on_hover = true,
        on_double_click = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']],
        -- el mosaico de Blakzen (windows.lua) coloca la ventana al soltarla
        on_drag_start = [[hyprctl eval 'blakzen.bar_press()']],
        on_drag_end = [[hyprctl eval 'blakzen.bar_release()']],
    } } })
    -- (las apps que dibujan su propia barra la pierden solas; las de Blakzen, en windows.lua)
    -- de derecha a izquierda: cerrar y maximizar
    bars.add_button({ bg_color = "rgb(ff6b6b)", fg_color = "rgb(2a0d0d)", size = 13, icon = "×",
        action = [[hyprctl dispatch 'hl.dsp.window.close()']] })
    bars.add_button({ bg_color = "rgb(6f7686)", fg_color = "rgb(0b0d12)", size = 13, icon = "+",
        action = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']] })
end

-- manejo de ventanas (arrastre con zonas sugeridas, modo libre): /usr/share/blakzen/hypr/windows.lua
dofile("/usr/share/blakzen/hypr/windows.lua")

-- lo que se cambia en Ajustes (teclado, ratón, pantallas): lo genera la app en ~/.config/blakzen/hypr.lua
local ajustes = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/blakzen/hypr.lua"
local fh = io.open(ajustes)
if fh then
    fh:close()
    local ok, err = pcall(dofile, ajustes)
    if not ok then print("blakzen: error en " .. ajustes .. ": " .. tostring(err)) end
end
