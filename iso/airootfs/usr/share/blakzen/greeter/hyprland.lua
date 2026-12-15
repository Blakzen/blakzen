-- Blakzen OS · Hyprland de la pantalla de inicio (lo lanza /usr/local/bin/bzn-greeter).
-- Solo muestra el greeter de Quickshell; cuando este termina (sesión iniciada), se cierra.
hl.monitor({ output = "", mode = "highrr", position = "auto", scale = "auto" })

hl.on("hyprland.start", function()
    hl.exec_cmd("sh -c 'qs -p /etc/xdg/quickshell/blakzen/greeter.qml >/tmp/bzn-greeter/qs.log 2>&1; hyprctl dispatch \"hl.dsp.exit()\"'")
end)

-- Bloq Num al empezar: encendido en los equipos de sobremesa y apagado en los portátiles, que muchas
-- veces llevan el teclado numérico dentro de las letras (con él encendido, la contraseña saldría con
-- números). El tipo de equipo, de la DMI: 3-7, 13, 15-17, 23, 24 y 35 son de sobremesa o torre.
local function sobremesa()
    local f = io.open("/sys/class/dmi/id/chassis_type", "r")
    if not f then return false end
    local t = tonumber(f:read("*l"))
    f:close()
    for _, d in ipairs({ 3, 4, 5, 6, 7, 13, 15, 16, 17, 23, 24, 35 }) do
        if t == d then return true end
    end
    return false
end

hl.config({
    general = { gaps_in = 0, gaps_out = 0, border_size = 0 },
    decoration = {
        rounding = 0,
        shadow = { enabled = false },
        blur = { enabled = true, size = 8, passes = 3, vibrancy = 0.17 },
    },
    animations = { enabled = true },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo   = true,
        disable_splash_rendering = true,
        background_color        = 0xff07080b,
    },
    input = { kb_layout = "es", follow_mouse = 1, numlock_by_default = sobremesa(), touchpad = { natural_scroll = true } },
})

hl.layer_rule({ name = "bzn-greeter-blur", match = { namespace = "^bzn-greeter$" }, blur = true, ignore_alpha = 0.5 })
