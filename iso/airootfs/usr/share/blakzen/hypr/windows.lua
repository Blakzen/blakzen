-- Blakzen · manejo de ventanas al estilo «Snap».
--
-- · Por defecto las ventanas se ordenan solas en mosaico.
-- · Arrastrar una ventana la suelta: mientras se arrastra, el shell dibuja zonas sugeridas (bordes de
--   la pantalla y una barra de distribuciones arriba). Soltar en una zona la coloca ahí; soltar en
--   otro sitio la deja libre donde cae. Con Alt pulsado no se sugiere nada.
-- · «Ordenar ventanas» (panel rápido) apaga el mosaico: todas las ventanas pasan a ser libres.
--
-- El estado del arrastre se manda al shell (qs ipc call snap update …), que dibuja las zonas.
-- Las medidas de la barra de distribuciones deben coincidir con SnapOverlay.qml.
--
-- Aquí va también el aspecto de las ventanas (marco, sombra, barra de título y sus botones) y las
-- reglas de las ventanas de Blakzen: este archivo es del paquete y se actualiza; el hyprland.lua de
-- cada usuario es una copia que las actualizaciones no tocan.

blakzen = blakzen or {}
local O = blakzen

local GAP_IN, GAP_OUT, BORDER, ROUND = 5, 10, 1, 14
local EDGE = 24                 -- distancia al borde de la pantalla que activa una zona de borde
local CORNER = 0.22             -- fracción del borde que cuenta como esquina
local TICK_MS = 16

-- Barra de distribuciones (igual que en SnapOverlay.qml)
-- split: hueco de más antes de «pantalla completa» y «mosaico»; label: renglón con el nombre de la elegida
local BAR = { top = 14, tileW = 84, tileH = 54, spacing = 10, pad = 10, split = 11, label = 24,
              deskH = 34, deskGap = 12, deskText = 92 }      -- fila de escritorios (si hay más de uno)
local SPLIT_AT = 5
local LAYOUTS = {
    { { "left", 0, 0, .5, 1 }, { "right", .5, 0, .5, 1 } },
    { { "l23", 0, 0, 2 / 3, 1 }, { "r13", 2 / 3, 0, 1 / 3, 1 } },
    { { "l13", 0, 0, 1 / 3, 1 }, { "r23", 1 / 3, 0, 2 / 3, 1 } },
    { { "tl", 0, 0, .5, .5 }, { "tr", .5, 0, .5, .5 }, { "bl", 0, .5, .5, .5 }, { "br", .5, .5, .5, .5 } },
    { { "max", 0, 0, 1, 1 } },
    { { "grid", 0, 0, 1, 1 } },
}
local CELLS = {}
for _, layout in ipairs(LAYOUTS) do
    for _, c in ipairs(layout) do CELLS[c[1]] = { c[2], c[3], c[4], c[5] } end
end

-- ── utilidades ────────────────────────────────────────────
local function log(msg)
    local f = io.open((os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/blakzen-windows.log", "a")
    if f then f:write(os.date("%H:%M:%S ") .. tostring(msg) .. "\n"); f:close() end
end

local function addr(w)
    local a = tostring(w.address)
    if a:sub(1, 2) ~= "0x" then a = "0x" .. a end
    return "address:" .. a
end

-- fullscreen puede llegar como número (0 = no) o booleano
local function isFull(w)
    local f = w.fullscreen
    return f == true or (type(f) == "number" and f > 0)
end

local function dispatch(d)
    local ok, err = pcall(hl.dispatch, d)
    if not ok then log(err) end
end

local function workarea(m)
    local r = m.reserved or {}
    return {
        x = m.x + (r.left or 0) + GAP_OUT,
        y = m.y + (r.top or 0) + GAP_OUT,
        w = m.width - (r.left or 0) - (r.right or 0) - 2 * GAP_OUT,
        h = m.height - (r.top or 0) - (r.bottom or 0) - 2 * GAP_OUT,
    }
end

-- Rectángulo de una celda (coordenadas normalizadas) dentro del área útil, con hueco entre ventanas.
local function cellRect(name, m)
    local c, wa = CELLS[name], workarea(m)
    if not c then return nil end
    local function axis(n, len, pos, size)
        local a = pos + n * size
        local b = pos + (n + len) * size
        if n > 0.001 then a = a + GAP_IN end
        if n + len < 0.999 then b = b - GAP_IN end
        return math.floor(a + 0.5), math.floor(b - a + 0.5)
    end
    local x, w = axis(c[1], c[3], wa.x, wa.w)
    local y, h = axis(c[2], c[4], wa.y, wa.h)
    return { x = x, y = y, w = w, h = h }
end

-- escritorios entre los que elegir al arrastrar (0: solo hay uno, no sale la fila)
local function deskCount()
    local n = math.floor(tonumber(O.desktops) or 4)
    return n > 1 and math.min(n, 9) or 0
end

-- geometría de la ventana sin el borde que Hyprland dibuja por fuera
local function inner(r)
    return { x = r.x + BORDER, y = r.y + BORDER, w = r.w - 2 * BORDER, h = r.h - 2 * BORDER }
end

local function barRect(m)
    local r = m.reserved or {}
    local n = #LAYOUTS
    local w = n * BAR.tileW + (n - 1) * BAR.spacing + BAR.split + 2 * BAR.pad
    local h = BAR.tileH + 2 * BAR.pad + BAR.label + (deskCount() > 0 and BAR.deskGap + BAR.deskH or 0)
    return { x = m.x + (m.width - w) / 2, y = m.y + (r.top or 0) + BAR.top, w = w, h = h }
end

-- Zona bajo el cursor: primero la barra de distribuciones (y sus escritorios: «d3» es el tercero), luego
-- los bordes de la pantalla. «here»: el escritorio en el que está la ventana, que no cuenta.
local function zoneAt(cx, cy, m, here)
    local b = barRect(m)
    if cx >= b.x - 6 and cx <= b.x + b.w + 6 and cy >= b.y - 6 and cy <= b.y + b.h + 6 then
        local n = deskCount()
        if n > 0 and cy >= b.y + BAR.pad + BAR.tileH + BAR.deskGap / 2 then
            local x0 = b.x + BAR.pad + BAR.deskText
            local step = (b.w - 2 * BAR.pad - BAR.deskText + BAR.spacing) / n
            local i = math.floor((cx - x0 + BAR.spacing / 2) / step) + 1
            if cx < x0 - BAR.spacing / 2 or i > n or i == here then return nil end
            return "d" .. i
        end
        for i, layout in ipairs(LAYOUTS) do
            local tx = b.x + BAR.pad + (i - 1) * (BAR.tileW + BAR.spacing) + (i >= SPLIT_AT and BAR.split or 0)
            local ty = b.y + BAR.pad
            if cx >= tx - BAR.spacing / 2 and cx <= tx + BAR.tileW + BAR.spacing / 2 then
                local nx = math.max(0, math.min(0.999, (cx - tx) / BAR.tileW))
                local ny = math.max(0, math.min(0.999, (cy - ty) / BAR.tileH))
                for _, c in ipairs(layout) do
                    if nx >= c[2] and nx < c[2] + c[4] and ny >= c[3] and ny < c[3] + c[5] then return c[1] end
                end
            end
        end
        return nil
    end
    local x0, y0, x1, y1 = m.x, m.y, m.x + m.width, m.y + m.height
    local left, right, top = cx <= x0 + EDGE, cx >= x1 - EDGE, cy <= y0 + EDGE
    local fy = (cy - y0) / m.height
    local fx = (cx - x0) / m.width
    if left then return fy < CORNER and "tl" or fy > 1 - CORNER and "bl" or "left" end
    if right then return fy < CORNER and "tr" or fy > 1 - CORNER and "br" or "right" end
    if top then return fx < CORNER and "tl" or fx > 1 - CORNER and "tr" or "max" end
    return nil
end

-- ── aspecto de las ventanas ───────────────────────────────
-- El marco ya no lleva el acento: borde fino claro y sombra; la ventana activa se distingue por la
-- sombra (más larga) y, en oscuro, porque las demás se apagan un poco. bzn-style llama a
-- blakzen.style(modo) al entrar y al cambiar de modo; al cargar se lee el modo guardado.
local CONFIG_DIR = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/blakzen"
local LOOK = {
    dark = {
        active = "rgba(ffffff3d)", inactive = "rgba(ffffff17)",
        shadow = 0x8c000000, shadowOff = 0x47000000, dim = true, bg = 0xff07080b,
        bar = "rgb(0b0c11)", title = "rgb(9ba1b1)", button = "rgb(1f2025)", sign = "rgb(c9cdd6)",
    },
    light = {
        active = "rgba(00000038)", inactive = "rgba(0000001a)",
        shadow = 0x4214171f, shadowOff = 0x2414171f, dim = false, bg = 0xffeef0f4,
        bar = "rgb(f7f8fa)", title = "rgb(5c6271)", button = "rgb(e6e7e9)", sign = "rgb(3b404c)",
    },
}
local BAR_H, BUTTON = 34, 26     -- barra de título y sus botones (los mismos círculos que WinChrome.qml)

local function readMode()
    local f = io.open(CONFIG_DIR .. "/mode", "r")
    if not f then return "dark" end
    local v = f:read("l"); f:close()
    return v == "light" and "light" or "dark"
end

-- Un hyprland.lua de antes (sin blakzen.skel) fijaba él el marco, la pantalla y la barra de título,
-- con sus botones (rojo y gris, de 13 px): lo que sigue lo corrige.
local legacy = not O.skel
local bars = hl.plugin and hl.plugin.hyprbars

function O.style(mode)
    local k = LOOK[mode] or LOOK[readMode()]
    hl.config({
        general = { border_size = BORDER, col = { active_border = k.active, inactive_border = k.inactive } },
        decoration = {
            dim_inactive = k.dim, dim_strength = 0.16,
            shadow = { enabled = true, range = 44, render_power = 3, offset = "0 10", color = k.shadow, color_inactive = k.shadowOff },
        },
        misc = { background_color = k.bg },
    })
    if O.glass then O.glass(mode) end
    if not bars then return end
    hl.config({ plugin = { hyprbars = { bar_color = k.bar, ["col.text"] = k.title } } })
    -- Los botones llevan el color puesto al crearlos: para cambiarlos hay que quitarlos y volver a
    -- ponerlos (clear_buttons, de blakzen-hyprbars). Con un plugin anterior se quedan los que haya.
    if bars.clear_buttons then bars.clear_buttons()
    elseif legacy or O.buttons then return end
    O.buttons = true
    -- de derecha a izquierda: cerrar, maximizar y minimizar (en el mismo orden que WinChrome.qml)
    bars.add_button({ bg_color = k.button, fg_color = k.sign, size = BUTTON, icon = "✕",
        action = [[hyprctl dispatch 'hl.dsp.window.close()']] })
    bars.add_button({ bg_color = k.button, fg_color = k.sign, size = BUTTON, icon = "□",
        action = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']] })
    bars.add_button({ bg_color = k.button, fg_color = k.sign, size = BUTTON, icon = "−",
        action = [[hyprctl dispatch 'hl.dsp.window.move({ workspace = "special:minimizadas", follow = false })']] })
end

-- ── cristal (Ajustes › Apariencia) ────────────────────────
-- «solido» (sin cristal), «esmerilado» (el desenfoque de Hyprland detrás de la barra, los paneles y los
-- avisos) o «liquido» (además, refracción en el canto con el plugin hyprglass, paquete
-- blakzen-hyprglass). El plugin solo se carga con «liquido»; si no está o es de otra versión de
-- Hyprland, queda el esmerilado. El shell pinta el tinte (Theme.qml, Glass.qml) y llama a
-- blakzen.set_glass al cambiarlo; lo elegido se guarda para el siguiente arranque.
local GLASS_FILE = CONFIG_DIR .. "/cristal"
local GLASS_SO = "/usr/lib/blakzen/hyprglass.so"
local GLASS_LAYERS = { "blakzen-bar", "blakzen-panel", "blakzen-agenda", "blakzen-launcher", "blakzen-notifs", "blakzen-osd" }

local function readGlass()
    local f = io.open(GLASS_FILE, "r")
    if not f then return "solido", false end
    local level, windows = (f:read("l") or ""):match("^(%a+)%s*(%a*)")
    f:close()
    if level ~= "esmerilado" and level ~= "liquido" then level = "solido" end
    return level, windows == "true"
end

local function exists(path)
    local f = io.open(path, "r")
    if f then f:close() end
    return f ~= nil
end

-- superficies del shell. El umbral deja fuera lo casi transparente (las sombras y los bordes suavizados)
O.glassRule = O.glassRule or hl.layer_rule({ name = "blakzen-glass",
    match = { namespace = "^blakzen-(bar|panel|agenda|launcher|notifs|osd)$" }, blur = true, blur_popups = true, ignore_alpha = 0.1 })

-- con cristal, estas ventanas dibujan su propio borde (WinGlass.qml): sin esto habría dos
O.glassBorderRule = O.glassBorderRule or hl.window_rule({ name = "blakzen-glass-border",
    match = { class = "^org\\.quickshell$", title = "^(Ajustes|Tienda|Monitor del sistema)$" }, border_size = 0 })

local function glassPlugin(on, mode)
    local hg = hl.plugin and hl.plugin.hyprglass
    if not hg then return end
    -- (sin default_preset: el plugin lo comprueba antes de tener los presets y avisa de que no existe)
    hg.preset("blakzen", {
        blur_strength = 0.9, blur_iterations = 3, noise_strength = 0,
        edge_thickness_px = 22, edge_height = 42, refraction_strength = 0.9, chromatic_aberration = 0.1,
        -- el brillo del borde lo dibuja el shell (GlassRim.qml): el del plugin haría un segundo borde
        fresnel_strength = 0, specular_strength = 0, bevel_strength = 0, lens_distortion = 0, tint_color = 0xffffff00,
        dark = { brightness = 0.95, contrast = 1, saturation = 1.3, vibrancy = 0.3, adaptive_dim = 0.1 },
        light = { brightness = 1.1, contrast = 1, saturation = 1.35, vibrancy = 0.3, adaptive_boost = 0.15 },
    })
    hg.config({
        -- en las ventanas no: el plugin procesa la ventana entera aunque solo sea transparente la barra
        -- lateral, y en una gráfica integrada baja a 30 fps. Ahí desenfoca Hyprland, como en «esmerilado»
        enabled = false,
        default_theme = mode,
        layers = { enabled = on, preset = "blakzen", mask_mode = "contour", mask_threshold = 0.1, popups = { enabled = on } },
    })
    if not on then return end
    for _, ns in ipairs(GLASS_LAYERS) do hg.layer(ns, { preset = "blakzen" }) end
end

-- las reglas del nivel guardado; mode: «dark» o «light»
function O.glass(mode)
    local level, windows = readGlass()
    local liquid = level == "liquido"
    O.glassRule:set_enabled(level ~= "solido")
    O.glassBorderRule:set_enabled(level ~= "solido" and windows)
    local ok, e = pcall(glassPlugin, liquid, mode or readMode())
    if not ok then log(e) end
end

function O.set_glass(level, windows)
    local was, wasWin = readGlass()
    if was == level and wasWin == windows then return end
    os.execute("mkdir -p '" .. CONFIG_DIR .. "'")
    local f = io.open(GLASS_FILE, "w")
    if f then f:write(level .. " " .. tostring(windows) .. "\n"); f:close() end
    -- el plugin se carga (o se deja de cargar) al leer la configuración
    if (was == "liquido") ~= (level == "liquido") then
        hl.exec_cmd("hyprctl reload")
    else
        O.glass()
    end
end

if readGlass() == "liquido" and exists(GLASS_SO) then pcall(hl.plugin.load, GLASS_SO) end

-- ── minimizar ─────────────────────────────────────────────
-- Hyprland no minimiza: la ventana pasa a un escritorio especial que nunca se enseña y vuelve al
-- escritorio de ahora al pulsar su app en la barra (Dock.qml). Así responde también el botón de
-- minimizar que dibujan las apps (GTK, Qt, Firefox, Chrome).
O.MIN_WS = "special:minimizadas"
hl.on("window.minimize", function(w, on)
    pcall(function()
        if on == false or on == 0 then return end
        w = w or hl.get_active_window()
        if w then dispatch(hl.dsp.window.move({ workspace = O.MIN_WS, follow = false, window = addr(w) })) end
    end)
end)

-- Bloq Num al empezar, de serie (Ajustes › Teclado y ratón lo cambia en hypr.lua): encendido en los equipos de sobremesa y apagado en los portátiles, que muchas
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

hl.config({ input = { numlock_by_default = sobremesa() } })
-- La pantalla la apaga y la enciende el escritorio (Idle.qml). Si no contesta, que se encienda igual al
-- mover el ratón o pulsar una tecla: si no, el equipo parece colgado
hl.config({ misc = { mouse_move_enables_dpms = true, key_press_enables_dpms = true } })

-- El puntero se queda donde está: al pulsar una app en la barra (o al cambiar de ventana o de escritorio
-- con el teclado) Hyprland lo llevaba al centro de la ventana
hl.config({ cursor = { no_warps = true } })

-- Sin HDR automático: Hyprland pasa el monitor a HDR con un vídeo HDR a pantalla completa y lo
-- devuelve a SDR al salir; con ese cambio de señal algunos monitores se quedan en negro (NVIDIA).
hl.config({ render = { cm_auto_hdr = 0 } })

hl.config({
    general = { gaps_in = GAP_IN, gaps_out = GAP_OUT },
    -- color.frag: un poco más de intensidad de color (+10 %); Ajustes › Pantalla lo cambia en hypr.lua
    decoration = { rounding = ROUND, rounding_power = 2, blur = { enabled = true, size = 8, passes = 3, vibrancy = 0.17 },
                   screen_shader = "/usr/share/blakzen/hypr/color.frag" },
})
if bars then
    hl.config({ plugin = { hyprbars = {
        bar_height = BAR_H,
        bar_text_font = "Inter",
        bar_text_size = 10,
        bar_text_weight = "medium",
        bar_text_align = "center",
        bar_padding = 9,
        bar_button_padding = 8,
        bar_part_of_window = true,
        bar_precedence_over_border = true,
        icon_on_hover = false,   -- el signo, siempre a la vista
        on_double_click = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']],
        -- el mosaico coloca la ventana al soltarla (bar_press / bar_release, más abajo)
        on_drag_start = [[hyprctl eval 'blakzen.bar_press()']],
        on_drag_end = [[hyprctl eval 'blakzen.bar_release()']],
    } } })
end
O.style()

-- Pantallas: los hyprland.lua de antes pedían «preferred», que deja a 60 Hz un monitor de 165; ahora
-- se pide la frecuencia más alta. Lo que se elige en Ajustes va con el nombre de cada pantalla y
-- manda sobre esto. (Dentro de una ventana, en pruebas, no se toca: la escala automática sale mal.)
local function nested()
    for _, m in ipairs(hl.get_monitors() or {}) do
        if tostring(m.name):match("^WAYLAND%-") or tostring(m.name):match("^X11%-") or tostring(m.name):match("^HEADLESS%-") then return true end
    end
    return false
end
if legacy and not nested() then
    hl.monitor({ output = "", mode = "highrr", position = "auto", scale = "auto" })
end

-- Las ventanas de Blakzen pequeñas o de un solo uso (Calculadora, Instalador, Primeros pasos,
-- Descomprimir) se abren libres, a su tamaño y centradas. Ajustes, Tienda y Monitor son apps como las
-- demás: entran en el mosaico si está puesto, y si no, salen libres como todo (blakzen-free).
O.ownRule = O.ownRule or hl.window_rule({ name = "blakzen-own",
    match = { class = "^org\\.quickshell$", title = "^(Calculadora|Instalar Blakzen|Primeros pasos|Descomprimir)$" },
    float = true, center = true })
-- y si van libres (mosaico apagado), salen centradas, no donde caiga
O.ownAppsRule = O.ownAppsRule or hl.window_rule({ name = "blakzen-own-apps",
    match = { class = "^org\\.quickshell$", title = "^(Ajustes|Tienda|Monitor del sistema)$" }, center = true })

-- La tecla Super sola (al soltarla, si no se ha pulsado nada con ella) abre el menú de inicio con el
-- estilo elegido en Ajustes › Barra y menú (de serie, «Buscar o abrir»; se puede desactivar allí).
-- Super + Espacio abre siempre «Buscar o abrir».
-- El menú va en su propio proceso (menu.qml): se le habla directamente y, si no está, se abre.
local menu = "qs -p /etc/xdg/quickshell/blakzen/menu.qml ipc call launcher "
hl.bind("SUPER + SUPER_L", hl.dsp.exec_cmd(menu .. "superKey || bzn-app open menu inicio"), { release = true })
-- Super + Mayús + S: la barra de captura y grabación (elegir captura o vídeo, y área, ventana o
-- pantalla). Un hyprland.lua de antes lo tenía como captura de área directa: se sustituye
pcall(hl.unbind, "SUPER + SHIFT + S")
hl.bind("SUPER + SHIFT + S", hl.dsp.exec_cmd("qs -c blakzen ipc call capture open"))

-- ── aviso al shell (solo cuando cambia algo) ──────────────
local lastState = nil
local function publish(active, zone, rect, alt)
    local s = string.format("%s %s %d %d %d %d %s", active and "true" or "false", zone or "none",
        rect and rect.x or 0, rect and rect.y or 0, rect and rect.w or 0, rect and rect.h or 0,
        alt and "true" or "false")
    if s == lastState then return end
    lastState = s
    hl.exec_cmd("qs -c blakzen ipc call snap update " .. s)
end

-- ── modo de mosaico (Ordenar ventanas) ────────────────────
local CONFIG = CONFIG_DIR .. "/tiling"
O.freed = O.freed or {}          -- ventanas que hemos soltado nosotros (para devolverlas al mosaico)
O.freeSize = O.freeSize or {}    -- último tamaño libre de cada ventana

local function readTiling()
    local f = io.open(CONFIG, "r")
    if not f then return true end
    local v = f:read("l"); f:close()
    return v ~= "off"
end

O.freeRule = O.freeRule or hl.window_rule({ name = "blakzen-free", match = { class = ".*" }, float = true })

function O.set_tiling(on)
    O.tiling = on
    O.freeRule:set_enabled(not on)
    os.execute("mkdir -p '" .. CONFIG:match("(.*)/") .. "'")
    local f = io.open(CONFIG, "w"); if f then f:write(on and "on\n" or "off\n"); f:close() end
    for _, w in ipairs(hl.get_windows() or {}) do
        if on and w.floating and O.freed[tostring(w.address)] then
            dispatch(hl.dsp.window.float({ action = "disable", window = addr(w) }))
            O.freed[tostring(w.address)] = nil
        elseif not on and not w.floating and not isFull(w) then
            -- conserva el sitio que ocupaba: pasa a libre sin moverse
            local at, size = w.at, w.size
            dispatch(hl.dsp.window.float({ action = "enable", window = addr(w) }))
            dispatch(hl.dsp.window.resize({ x = size.x, y = size.y, window = addr(w) }))
            dispatch(hl.dsp.window.move({ x = at.x, y = at.y, window = addr(w) }))
            O.freed[tostring(w.address)] = true
        end
    end
end

-- Qué ventanas están en el mosaico. Cuando llega el clic de un arrastre Hyprland ya la ha
-- levantado (flota), así que se apunta antes: al abrirse, al recibir el foco y al cambiarla nosotros.
O.tiled = O.tiled or {}
O.lifted = O.lifted or {}   -- pasaron de mosaico a flotar sin que lo pidiéramos (p. ej. al empezar a arrastrarlas)
local function remember(w)
    if not w then return end
    local k = tostring(w.address)
    if O.tiled[k] == true and w.floating then O.lifted[k] = true end
    if not w.floating then O.lifted[k] = nil end
    O.tiled[k] = not w.floating
end
local function forget(k) O.lifted[k] = nil end
-- apunta todas (salvo durante un arrastre, en el que la arrastrada flota de forma temporal)
local function rememberAll()
    if O.pressing then return end
    for _, w in ipairs(hl.get_windows() or {}) do remember(w) end
end
O.rememberAll = rememberAll

-- Una ventana de Blakzen más grande que la pantalla (portátiles pequeños) se encoge al área útil
-- y se vuelve a centrar. «area» solo se pasa en las pruebas.
function O.fit_own(w, area)
    if not w or w.class ~= "org.quickshell" or not w.floating or isFull(w) then return end
    local m = w.monitor or hl.get_active_monitor()
    local wa = area or (m and inner(workarea(m)))
    if not wa or (w.size.x <= wa.w and w.size.y <= wa.h) then return end
    local fw, fh = math.min(w.size.x, wa.w), math.min(w.size.y, wa.h)
    dispatch(hl.dsp.window.resize({ x = fw, y = fh, window = addr(w) }))
    dispatch(hl.dsp.window.move({ x = math.floor(wa.x + (wa.w - fw) / 2), y = math.floor(wa.y + (wa.h - fh) / 2), window = addr(w) }))
end

-- las que se abren en modo libre también vuelven al mosaico al reactivarlo
hl.on("window.open", function(w)
    pcall(function()
        w = w or hl.get_active_window()
        if O.tiling == false and w then O.freed[tostring(w.address)] = true end
        -- (un instante después: al abrirse aún no tiene su tamaño)
        if w and w.class == "org.quickshell" then
            local sel = addr(w)
            O.fitTimer = hl.timer(function() pcall(function() O.fit_own(hl.get_window(sel)) end) end, { timeout = 80, type = "oneshot" })
        end
    end)
    pcall(rememberAll)
end)
for _, ev in ipairs({ "window.active", "window.close", "window.move_to_workspace", "workspace.active" }) do
    hl.on(ev, function() pcall(rememberAll) end)
end

function O.toggle_float()
    local w = hl.get_active_window()
    if not w then return end
    dispatch(hl.dsp.window.float({ action = "toggle", window = addr(w) }))
    rememberAll()
    forget(tostring(w.address))
end

-- ── colocar una ventana en una zona ───────────────────────
local function place(w, zone, m)
    local key = tostring(w.address)
    if zone == "grid" then
        if w.floating and O.tiling ~= false then
            dispatch(hl.dsp.window.float({ action = "disable", window = addr(w) }))
            O.freed[key] = nil
            O.tiled[key] = true
        end
        return
    end
    local r = cellRect(zone, m)
    if not r then return end
    r = inner(r)
    if not w.floating then dispatch(hl.dsp.window.float({ action = "enable", window = addr(w) })) end
    dispatch(hl.dsp.window.resize({ x = r.w, y = r.h, window = addr(w) }))
    dispatch(hl.dsp.window.move({ x = r.x, y = r.y, window = addr(w) }))
    O.freed[key] = true
    O.tiled[key] = false
    forget(key)
end
O.place = place

-- ── zonas dentro del mosaico ─────────────────────────────
-- En modo mosaico, una ventana del mosaico soltada en una zona se coloca sin salir del mosaico:
-- mitades y tercios con un corte en la raíz de dwindle, cuartos partiendo la ventana de esa
-- esquina y maximizar con la pantalla completa «maximizada» (respeta la barra).
local HALVES = {   -- lado y fracción que ocupa la parte izquierda
    left = { "l", .5 }, right = { "r", .5 },
    l23 = { "l", 2 / 3 }, r13 = { "r", 2 / 3 },
    l13 = { "l", 1 / 3 }, r23 = { "r", 1 / 3 },
}
local QUARTERS = { tl = true, tr = true, bl = true, br = true }

local function tiledOthers(selKey)
    local ws = hl.get_active_workspace()
    local list = {}
    for _, o in ipairs(hl.get_windows() or {}) do
        if tostring(o.address) ~= selKey and not o.floating and not o.hidden
            and o.workspace and ws and o.workspace.id == ws.id then
            list[#list + 1] = o
        end
    end
    return list
end

local function outer(o)
    return { x = o.at.x - BORDER, y = o.at.y - BORDER, w = o.size.x + 2 * BORDER, h = o.size.y + 2 * BORDER }
end

-- vista previa de una zona en el mosaico
local function tileZoneRect(zone, selKey, m)
    if zone == "max" or zone == "grid" then return workarea(m) end
    if HALVES[zone] then return cellRect(zone, m) end
    if QUARTERS[zone] then
        local n = #tiledOthers(selKey)
        if n == 0 then return workarea(m) end
        if n == 1 then return cellRect(zone:sub(2, 2) == "l" and "left" or "right", m) end
        return cellRect(zone, m)
    end
end

local function layout(msg) dispatch(hl.dsp.layout(msg)) end

-- si las otras dos ventanas quedan partidas por el lado corto de su hueco, se gira su corte
local function tidyPair(sel)
    local w = hl.get_window(sel)
    if not w then return end
    local o = tiledOthers(tostring(w.address))
    if #o ~= 2 then return end
    local a, b = outer(o[1]), outer(o[2])
    local x0, y0 = math.min(a.x, b.x), math.min(a.y, b.y)
    local x1, y1 = math.max(a.x + a.w, b.x + b.w), math.max(a.y + a.h, b.y + b.h)
    local sideBySide = math.abs(a.y - b.y) < 4
    local tall = (y1 - y0) > (x1 - x0)
    if sideBySide == tall then
        dispatch(hl.dsp.focus({ window = addr(o[1]) }))
        layout("togglesplit")
        dispatch(hl.dsp.focus({ window = sel }))
    end
end

local function tilePlace(sel, zone, m, target)
    local w = hl.get_window(sel)
    if not w then return end
    -- el cambio de foco mueve el cursor: se devuelve a donde estaba
    local cur = hl.get_cursor_pos()
    local function restore()
        if cur then dispatch(hl.dsp.cursor.move({ x = math.floor(cur.x), y = math.floor(cur.y) })) end
    end
    if isFull(w) then dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = sel })) end
    if zone == "max" then
        if w.floating then dispatch(hl.dsp.window.float({ action = "disable", window = sel })) end
        dispatch(hl.dsp.focus({ window = sel }))
        dispatch(hl.dsp.window.fullscreen_state({ internal = 1, client = 0, window = sel }))
        return restore()
    end
    local wa = workarea(m)
    if w.floating then dispatch(hl.dsp.window.float({ action = "disable", window = sel })) end
    dispatch(hl.dsp.focus({ window = sel }))
    local n = #tiledOthers(tostring(w.address))
    if n == 0 then return restore() end

    -- la ventana pasa a ser una de las dos mitades de la raíz, del lado pedido y con su fracción
    local function rootSide(side, lf)
        layout("movetoroot")
        local cw = hl.get_window(sel)
        if cw.size.y < wa.h * 0.8 then layout("togglesplit"); cw = hl.get_window(sel) end
        local isLeft = cw.at.x < wa.x + wa.w * 0.25
        if isLeft ~= (side == "l") then layout("swapsplit") end
        layout(string.format("splitratio %.4f exact", 2 * lf))
    end

    if HALVES[zone] then
        rootSide(HALVES[zone][1], HALVES[zone][2])
        tidyPair(sel)
    elseif QUARTERS[zone] then
        local side, top = zone:sub(2, 2), zone:sub(1, 1) == "t"
        rootSide(side, .5)
        if n >= 2 then
            -- compañera: la ventana de la otra columna que está en la fila contraria
            local px = side == "l" and wa.x + wa.w - 30 or wa.x + 30
            local py = top and wa.y + wa.h - 30 or wa.y + 30
            local partner
            for _, o in ipairs(tiledOthers(tostring(w.address))) do
                local r = outer(o)
                if px >= r.x and px < r.x + r.w and py >= r.y and py < r.y + r.h then partner = o end
            end
            if partner then
                local ps = addr(partner)
                dispatch(hl.dsp.window.float({ action = "enable", window = ps }))
                dispatch(hl.dsp.focus({ window = sel }))
                dispatch(hl.dsp.window.float({ action = "disable", window = ps }))
                dispatch(hl.dsp.focus({ window = sel }))
                local cw, cp = hl.get_window(sel), hl.get_window(ps)
                if math.abs(cw.at.y - cp.at.y) < 4 then layout("togglesplit"); cw, cp = hl.get_window(sel), hl.get_window(ps) end
                if (cw.at.y < cp.at.y) ~= top then layout("swapsplit") end
                layout("splitratio 1 exact")
            end
        end
    end
    restore()
end

-- Hueco del mosaico donde caería la ventana: la mitad de la ventana bajo el cursor, partida como
-- lo hace dwindle (a lo ancho si es más ancha que alta) y del lado del cursor.
local function tileTarget(c, selKey, m)
    local ws = hl.get_active_workspace()
    local others = {}
    for _, o in ipairs(hl.get_windows() or {}) do
        if tostring(o.address) ~= selKey and not o.floating and not o.hidden
            and o.workspace and ws and o.workspace.id == ws.id then
            others[#others + 1] = o
        end
    end
    if #others == 0 then return workarea(m) end
    for _, o in ipairs(others) do
        local r = { x = o.at.x - BORDER, y = o.at.y - BORDER, w = o.size.x + 2 * BORDER, h = o.size.y + 2 * BORDER }
        if c.x >= r.x and c.x < r.x + r.w and c.y >= r.y and c.y < r.y + r.h then
            if r.w > r.h then
                local half = math.floor((r.w - 2 * GAP_IN) / 2)
                if c.x < r.x + r.w / 2 then return { x = r.x, y = r.y, w = half, h = r.h } end
                return { x = r.x + r.w - half, y = r.y, w = half, h = r.h }
            else
                local half = math.floor((r.h - 2 * GAP_IN) / 2)
                if c.y < r.y + r.h / 2 then return { x = r.x, y = r.y, w = r.w, h = half } end
                return { x = r.x, y = r.y + r.h - half, w = r.w, h = half }
            end
        end
    end
    return nil
end

-- ── arrastre ──────────────────────────────────────────────
local press, drag = nil, nil

local function finish()
    local d = drag
    drag = nil
    publish(false)
    if not d then return end
    local w = hl.get_window(d.sel)
    if not w then return end
    local m = hl.get_monitor_at(d.cur.x, d.cur.y) or hl.get_active_monitor()
    local desk = d.zone and not d.alt and tonumber(d.zone:match("^d(%d)$"))
    if desk then
        -- a otro escritorio, sin irse con ella: la del mosaico, a su mosaico; la libre, en el sitio que
        -- tenía antes de arrastrarla
        if d.wasTiled and O.tiling ~= false then
            if w.floating then dispatch(hl.dsp.window.float({ action = "disable", window = d.sel })) end
            O.freed[tostring(w.address)] = nil
            O.tiled[tostring(w.address)] = true
        else
            dispatch(hl.dsp.window.move({ x = d.from.x, y = d.from.y, window = d.sel }))
        end
        dispatch(hl.dsp.window.move({ workspace = desk, follow = false, window = d.sel }))
    elseif d.zone == "tile" and not d.alt then
        -- de vuelta al mosaico, en el hueco propuesto (Hyprland la inserta bajo el cursor)
        if w.floating then dispatch(hl.dsp.window.float({ action = "disable", window = d.sel })) end
        O.freed[tostring(w.address)] = nil
        O.tiled[tostring(w.address)] = true
    elseif d.zone and not d.alt and d.wasTiled and O.tiling ~= false then
        tilePlace(d.sel, d.zone, m, d.target)
        O.freed[tostring(w.address)] = nil
        O.tiled[tostring(w.address)] = true
    elseif d.zone and not d.alt then
        place(w, d.zone, m)
    elseif d.alt and not w.floating then
        -- con Alt, un mosaico queda libre donde cae, con su tamaño libre
        local wa = inner(workarea(m))
        local fw = math.min(d.freeW, wa.w)
        local fh = math.min(d.freeH, wa.h)
        local x = math.floor(d.cur.x - d.gx * fw)
        local y = math.floor(d.cur.y - d.gy * fh)
        x = math.max(wa.x, math.min(x, wa.x + wa.w - fw))
        y = math.max(wa.y, math.min(y, wa.y + wa.h - fh))
        dispatch(hl.dsp.window.float({ action = "enable", window = d.sel }))
        dispatch(hl.dsp.window.resize({ x = fw, y = fh, window = d.sel }))
        dispatch(hl.dsp.window.move({ x = x, y = y, window = d.sel }))
        O.freed[tostring(w.address)] = true
        O.tiled[tostring(w.address)] = false
        forget(tostring(w.address))
    end
    -- recuerda el tamaño libre (no el de una zona) para la próxima vez que se suelte
    if d.alt or not d.zone then
        local after = hl.get_window(d.sel)
        if after and after.floating then O.freeSize[tostring(after.address)] = { after.size.x, after.size.y } end
    end
    O.settleTimer = hl.timer(function() pcall(rememberAll) end, { timeout = 120, type = "oneshot" })
end

local function tick()
    if not press then return end
    local c = hl.get_cursor_pos()
    if not c then return end
    local w = hl.get_active_window()
    if not drag then
        if not w or tostring(w.address) ~= press.key then return end
        local moved = math.abs(c.x - press.cur.x) + math.abs(c.y - press.cur.y)
        local shifted = math.abs(w.at.x - press.at.x) + math.abs(w.at.y - press.at.y)
        local resized = math.abs(w.size.x - press.size.x) + math.abs(w.size.y - press.size.y)
        -- un mosaico arrastrado pasa a flotar; una libre se desplaza sin cambiar de tamaño (si cambia, es un redimensionado)
        local isDrag = (w.floating and not press.floating) or (shifted > 2 and resized < 2)
        if moved > 6 and isDrag and not isFull(w) then
            local m = hl.get_active_monitor()
            local wa = workarea(m)
            local saved = O.freeSize[press.key]
            local fw = saved and saved[1] or math.floor(math.min(press.size.x, wa.w * 0.62))
            local fh = saved and saved[2] or math.floor(math.min(press.size.y, wa.h * 0.72))
            drag = {
                sel = addr(w),
                gx = math.max(0.05, math.min(0.95, (press.cur.x - press.at.x) / press.size.x)),
                gy = math.max(0.02, math.min(0.5, (press.cur.y - press.at.y) / press.size.y)),
                freeW = fw, freeH = fh, cur = { x = c.x, y = c.y }, from = press.at,
                wasTiled = (press.floating == false) or O.tiled[press.key] == true or O.lifted[press.key] == true,
            }
        else
            return
        end
    end
    drag.cur = { x = c.x, y = c.y }
    drag.alt = hl.is_key_down("Alt_L") or hl.is_key_down("Alt_R")
    local m = hl.get_monitor_at(c.x, c.y) or hl.get_active_monitor()
    local zone = (not drag.alt) and zoneAt(c.x, c.y, m, w and w.workspace and w.workspace.id) or nil
    local rect = nil
    drag.target = nil
    local inTiling = drag.wasTiled and O.tiling ~= false
    if zone and zone:match("^d%d$") then
        rect = nil
    elseif zone and inTiling then
        rect, drag.target = tileZoneRect(zone, press.key, m)
    elseif zone == "grid" then rect = workarea(m) elseif zone then rect = cellRect(zone, m) end
    -- un mosaico arrastrado fuera de las zonas propone su hueco en el mosaico
    if not zone and not drag.alt and drag.wasTiled and O.tiling ~= false then
        rect = tileTarget(c, press.key, m)
        if rect then zone = "tile" end
    end
    drag.zone = zone
    publish(true, zone, rect, drag.alt)
end

-- se recrea en cada carga (al recargar la config, el anterior apuntaría a variables viejas)
if O.timer then pcall(function() O.timer:set_enabled(false) end) end
O.timer = hl.timer(function() local ok, e = pcall(tick); if not ok then log(e) end end, { timeout = TICK_MS, type = "repeat" })
O.timer:set_enabled(false)

local function onPress()
    local w = hl.get_active_window()
    local c = hl.get_cursor_pos()
    press = nil
    O.pressing = false
    if w and c then
        O.pressing = true
        press = {
            key = tostring(w.address), floating = w.floating,
            at = { x = w.at.x, y = w.at.y }, size = { x = w.size.x, y = w.size.y },
            cur = { x = c.x, y = c.y },
        }
        O.timer:set_enabled(true)
    end
end

local function onRelease()
    O.timer:set_enabled(false)
    press = nil
    O.pressing = false
    if drag then
        -- espera un instante a que Hyprland devuelva la ventana al mosaico antes de colocarla
        O.finishTimer = hl.timer(function() local ok, e = pcall(finish); if not ok then log(e) end end, { timeout = 40, type = "oneshot" })
    end
end

-- Las ventanas de Blakzen (Ajustes, Tienda...) dibujan sus propios botones y se arrastran solas
-- (WinChrome.qml): sin barra de título. Las apps que dibujan su barra (GTK 4, Firefox...) la
-- pierden solas en el plugin.
if hl.plugin and hl.plugin.hyprbars then
    O.ownChromeRule = O.ownChromeRule or hl.window_rule({ name = "blakzen-own-chrome", match = { class = "^org\\.quickshell$" }, ["hyprbars:no_bar"] = true })
    -- Apps que no piden decoración pero tampoco dibujan botones (el panel de TailRemote): el
    -- plugin creería que la barra es suya y la ventana se quedaría sin cerrar, maximizar ni
    -- minimizar. Un blakzen-hyprbars anterior a 0.57.2-7 no conoce la regla: pcall para que el
    -- resto del archivo siga cargando.
    if not O.forceBarRule then
        local ok, r = pcall(hl.window_rule, { name = "blakzen-force-bar", match = { class = "^tailremote$" }, ["hyprbars:force_bar"] = true })
        if ok then O.forceBarRule = r else log(r) end
    end
end

-- Arrastre por la barra de título (hyprbars): el plugin se queda el clic, así que avisa él
-- con on_drag_start / on_drag_end y el arrastre sigue el mismo camino que con Super.
function O.bar_press() local ok, e = pcall(onPress); if not ok then log(e) end end
function O.bar_release() local ok, e = pcall(onRelease); if not ok then log(e) end end

-- Super + Alt + arrastrar también mueve (y suelta libre, sin zonas)
hl.bind("SUPER + ALT + mouse:272", hl.dsp.window.drag(), { mouse = true })

-- Botón izquierdo sin consumir: las apps siguen recibiendo sus clics.
hl.bind("mouse:272", function() local ok, e = pcall(onPress); if not ok then log(e) end end, { non_consuming = true, ignore_mods = true })
hl.bind("mouse:272", function() local ok, e = pcall(onRelease); if not ok then log(e) end end, { release = true, non_consuming = true, ignore_mods = true })

-- ── teclado: Super + flechas ──────────────────────────────
-- En mosaico mueve la ventana por la cuadrícula; libre la encaja en mitades. Arriba maximiza,
-- abajo la devuelve al mosaico.
function O.key(dir)
    local w = hl.get_active_window()
    if not w then return end
    local m = hl.get_active_monitor()
    if dir == "up" then
        if w.floating then return place(w, "max", m) end
        return tilePlace(addr(w), "max", m)
    end
    if dir == "down" then
        if isFull(w) then
            return dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = addr(w) }))
        end
        return place(w, "grid", m)
    end
    if w.floating then
        place(w, dir == "left" and "left" or "right", m)
    else
        dispatch(hl.dsp.window.move({ direction = dir }))
    end
end

-- ── escritorios ───────────────────────────────────────────
-- Super + Mayús + ← →: lleva la ventana al escritorio de al lado (y se va con ella).
-- Super + Ctrl + ← →: solo cambia de escritorio. Cuántos hay lo dice Ajustes (hypr.lua, blakzen.desktops)
function O.desktop_step(d, carry)
    local ws = hl.get_active_workspace()
    if not ws or not ws.id or ws.id < 1 then return end
    local n = ws.id + d
    if n < 1 or (d > 0 and n > (O.desktops or 4)) then return end
    local w = carry and hl.get_active_window()
    if carry and not w then return end
    dispatch(w and hl.dsp.window.move({ workspace = n, window = addr(w) }) or hl.dsp.focus({ workspace = n }))
end
for key, d in pairs({ left = -1, right = 1 }) do
    hl.bind("SUPER + SHIFT + " .. key, function() O.desktop_step(d, true) end)
    hl.bind("SUPER + CTRL + " .. key, function() O.desktop_step(d, false) end)
end

-- ── el escritorio ─────────────────────────────────────────
-- El shell (qs -c blakzen) lo abre y lo vigila bzn-escritorio: si se cierra o se cuelga lo vuelve a
-- abrir, en vez de dejar la pantalla en negro, y guarda un informe. Un hyprland.lua de antes
-- (skel < 3) abre el shell él mismo con hl.exec_cmd("qs -c blakzen"): esa orden pasa a ser esta.
O.desktop = "command -v bzn-escritorio >/dev/null && exec bzn-escritorio || exec qs -c blakzen"
if (O.skel or 0) < 3 and not hl._bzn_exec then
    hl._bzn_exec = hl.exec_cmd
    hl.exec_cmd = function(cmd, ...)
        if cmd == "qs -c blakzen" then cmd = O.desktop end
        return hl._bzn_exec(cmd, ...)
    end
end

-- ── arranque ──────────────────────────────────────────────
lastState = "false none 0 0 0 0 false"
O.pressing = false
O.set_tiling(readTiling())
rememberAll()
