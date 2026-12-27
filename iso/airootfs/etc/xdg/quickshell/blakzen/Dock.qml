pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

// Apps de la barra: las ancladas (Prefs.data.pinned, en su orden) y, detrás, las abiertas que no lo están.
// Cada app agrupa sus ventanas. Las de Blakzen (Ajustes, Monitor, instalador) son ventanas de Quickshell, cada una en su proceso
// («org.quickshell»): se reconocen por el título.
Singleton {
    id: dock

    // apps de Blakzen o que Blakzen abre a su manera: nombre y cómo se abren. El icono es siempre el de
    // la app (tema Blakzen o el de la marca), igual en la barra, el lanzador y los avisos
    readonly property var known: ({
        "foot": { name: "Terminal", icon: "terminal", command: ["foot"] },
        "org.gnome.Nautilus": { name: "Archivos", icon: "folder", command: ["nautilus", "--new-window"] },
        "firefox": { name: "Firefox", icon: "browser", command: ["firefox"] },
        "blakzen-settings": { name: "Ajustes", icon: "gear", open: () => Ui.settingsOpen = true, close: () => Ui.closeApp("ajustes") },
        "blakzen-monitor": { name: "Monitor del sistema", icon: "activity", open: () => Ui.monitorOpen = true, close: () => Ui.closeApp("monitor") },
        "blakzen-installer": { name: "Instalar Blakzen", icon: "install", open: () => Ui.installerOpen = true, close: () => Ui.closeApp("instalador") },
        "blakzen-store": { name: "Tienda", icon: "store", open: () => Ui.storeOpen = true, close: () => Ui.closeApp("tienda") },
        "blakzen-calculator": { name: "Calculadora", icon: "calculator", open: () => Ui.calcOpen = true, close: () => Ui.closeApp("calculadora") },
        "bzn-extraer": { name: "Descomprimir", icon: "archive" }
    })
    readonly property var blakzenTitles: ({ "Ajustes": "blakzen-settings", "Monitor del sistema": "blakzen-monitor", "Instalar Blakzen": "blakzen-installer",
                                         "Tienda": "blakzen-store", "Calculadora": "blakzen-calculator", "Descomprimir": "bzn-extraer" })

    function appOf(t) {
        if (t.appId === "org.quickshell") return blakzenTitles[t.title] || "";
        // la vista rápida (Espacio en Archivos) es parte de Archivos, no una app aparte
        if (t.appId === "org.gnome.NautilusPreviewer") return "org.gnome.Nautilus";
        return t.appId || "";
    }
    // ventanas abiertas, por app
    readonly property var windows: {
        const w = {};
        for (const t of ToplevelManager.toplevels.values) {
            const id = appOf(t);
            if (!id) continue;
            (w[id] = w[id] || []).push(t);
        }
        return w;
    }
    readonly property var pinned: Prefs.data.pinned || []
    readonly property var items: {
        const out = pinned.slice();
        for (const id in windows) if (out.indexOf(id) < 0) out.push(id);
        return out;
    }

    // leer la lista hace que el icono y el nombre se recalculen cuando se carga (tarda un poco al
    // arrancar) o cambia: sin eso, una app cuya ventana no se llama como su icono (Chrome:
    // google-chrome / com.google.Chrome) se quedaba con el icono genérico
    function entry(id) {
        if (DesktopEntries.applications.values.length === 0) return null;
        return DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id);
    }
    function name(id) {
        if (known[id]) return known[id].name;
        const e = entry(id);
        return e ? e.name : id;
    }
    function themeIcon(id) {
        const e = entry(id);
        return appIcon(e && e.icon ? e.icon : id);
    }

    // Icono de una app por su nombre en el tema. Qt lee los temas de iconos una vez, al arrancar el shell:
    // las apps que se instalan después (Tienda, Flatpak) salían con el icono genérico hasta volver a
    // entrar. Si el tema no lo da, se busca el archivo en las carpetas de iconos (iconFinder) y se usa
    // tal cual.
    property var iconFiles: ({})        // nombre → ruta del archivo («» si no está en ninguna parte)
    property var iconQueue: []
    function appIcon(name) {
        if (!name) return Quickshell.iconPath("application-x-executable");
        if (name.startsWith("/")) return "file://" + name;
        const p = Quickshell.iconPath(name, true);
        if (p) return p;
        const f = iconFiles[name];
        if (f) return "file://" + f;
        if (f === undefined && iconQueue.indexOf(name) < 0 && /^[A-Za-z0-9._+-]+$/.test(name)) {
            iconQueue.push(name);
            iconTimer.restart();
        }
        return Quickshell.iconPath(name, "application-x-executable");
    }
    Timer {
        id: iconTimer
        interval: 300
        onTriggered: if (!iconFinder.running && dock.iconQueue.length) {
            iconFinder.names = dock.iconQueue;
            dock.iconQueue = [];
            iconFinder.running = true;
        }
    }
    Process {
        id: iconFinder
        property var names: []
        // de mayor a menor tamaño, en las carpetas de datos de XDG (las de Flatpak van en XDG_DATA_DIRS)
        command: ["sh", "-c", "dirs=\"${XDG_DATA_HOME:-$HOME/.local/share}:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}\"\n"
            + "for n in \"$@\"; do f=''\n"
            + "  IFS=:; for d in $dirs; do unset IFS\n"
            + "    for s in scalable 512x512 256x256 192x192 128x128 96x96 64x64 48x48 32x32; do\n"
            + "      for x in svg png; do [ -z \"$f\" ] && [ -f \"$d/icons/hicolor/$s/apps/$n.$x\" ] && f=\"$d/icons/hicolor/$s/apps/$n.$x\"; done\n"
            + "    done\n"
            + "  done; unset IFS\n"
            + "  for x in svg png; do [ -z \"$f\" ] && [ -f \"/usr/share/pixmaps/$n.$x\" ] && f=\"/usr/share/pixmaps/$n.$x\"; done\n"
            + "  printf '%s\\t%s\\n' \"$n\" \"$f\"\n"
            + "done", "sh"].concat(names)
        stdout: StdioCollector {
            onStreamFinished: {
                const m = Object.assign({}, dock.iconFiles);
                for (const l of text.split("\n")) {
                    const t = l.indexOf("\t");
                    if (t > 0) m[l.slice(0, t)] = l.slice(t + 1);
                }
                for (const n of iconFinder.names) if (m[n] === undefined) m[n] = "";
                dock.iconFiles = m;
            }
        }
        onExited: if (dock.iconQueue.length) iconTimer.restart()
    }

    // cuántas veces se ha abierto cada app, para las «Sugeridas» del lanzador (uso.json, junto a los ajustes)
    property var uses: ({})
    // (lo escriben el escritorio y el menú, cada uno en su proceso: se sigue lo que escriba el otro)
    FileView {
        id: usesFile
        path: Prefs.dir + "/uso.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { dock.uses = JSON.parse(text()) || {}; } catch (e) {} }
    }
    function used(id) {
        if (!id) return;
        const u = Object.assign({}, uses);
        u[id] = (u[id] || 0) + 1;
        uses = u;
        usesFile.setText(JSON.stringify(u));
        // cuándo se abrió por última vez (Ajustes › Apps y almacenamiento; no sale del equipo)
        let l = {};
        try { l = JSON.parse(lastFile.text()) || {}; } catch (e) {}
        l[id] = Math.round(Date.now() / 1000);
        lastFile.setText(JSON.stringify(l));
    }
    // y las apps con ventana abierta, una vez por minuto (solo el escritorio): así cuenta también
    // lo que se abre desde un enlace, la terminal o Archivos
    Timer {
        running: Proc.core; interval: 60000; repeat: true; triggeredOnStart: true
        onTriggered: {
            const ids = Object.keys(dock.windows).filter(id => !/^(blakzen-|bzn-)/.test(id));
            if (!ids.length) return;
            let l = {};
            try { l = JSON.parse(lastFile.text()) || {}; } catch (e) {}
            const t = Math.round(Date.now() / 1000);
            for (const id of ids) { const e = dock.entry(id); l[e ? e.id : id] = t; }
            lastFile.setText(JSON.stringify(l));
        }
    }
    FileView {
        id: lastFile
        path: Prefs.dir + "/ultimo-uso.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        blockLoading: true
    }
    // las seis que más se abren; hasta que haya costumbre, las ancladas y las de casa
    readonly property var suggested: {
        const u = uses, out = [];
        const add = id => { if (out.length < 6 && out.indexOf(id) < 0 && (known[id] ? known[id].command || known[id].open : entry(id))) out.push(id); };
        Object.keys(u).sort((a, b) => u[b] - u[a]).forEach(add);
        pinned.forEach(add);
        ["firefox", "org.gnome.Nautilus", "foot", "blakzen-settings", "blakzen-store", "blakzen-monitor", "blakzen-calculator"].forEach(add);
        return out;
    }

    function launch(id) {
        used(id);
        const k = known[id];
        if (k && k.open) k.open();
        else if (k) Quickshell.execDetached(k.command);
        else { const e = entry(id); if (e) e.execute(); }
    }
    // ── minimizar ──
    // Hyprland no minimiza: la ventana se guarda en un escritorio especial que no se enseña
    // («special:minimizadas») y vuelve al escritorio de ahora al pulsar su app en la barra.
    readonly property string minWorkspace: "special:minimizadas"
    // Quickshell no pide a Hyprland la lista de ventanas hasta que se le dice; después la siguen los
    // eventos. Tras mover una, se vuelve a pedir por si el evento llega tarde.
    Component.onCompleted: Hyprland.refreshToplevels()
    Timer { id: refreshLater; interval: 250; onTriggered: Hyprland.refreshToplevels() }
    function hyprOf(t) { return Hyprland.toplevels.values.find(h => h.wayland === t) ?? null; }
    function isMinimized(t) { const h = hyprOf(t); return !!h && h.workspace?.name === minWorkspace; }
    function addressOf(h) { const a = String(h.address); return "address:" + (a.startsWith("0x") ? a : "0x" + a); }
    // la ventana activa (la de los botones que se pulsan) o una concreta
    function minimize(t) {
        const h = t ? hyprOf(t) : null;
        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.move({ workspace = \"" + minWorkspace + "\", follow = false"
            + (h ? ", window = \"" + addressOf(h) + "\"" : "") + " })"]);
        refreshLater.restart();
    }
    // al escritorio de ahora («e+0»), y con el foco
    function restore(t) {
        const h = hyprOf(t);
        if (h) Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.move({ workspace = \"e+0\", window = \"" + addressOf(h) + "\" })"]);
        refreshLater.restart();
    }

    // ventanas de una app que enseña una barra: todas o, si así se elige (Ajustes › Barra y menú), solo
    // las del escritorio que tiene delante. Las minimizadas no son de ninguno: salen siempre
    readonly property bool onlyHere: Prefs.data.barWindows === "este"
    function windowsAt(id, desktop) {
        const w = windows[id] || [];
        if (!onlyHere || !desktop) return w;
        return w.filter(t => { const h = hyprOf(t); return !h || !h.workspace || h.workspace.id === desktop || h.workspace.name === minWorkspace; });
    }
    function itemsAt(desktop) { return onlyHere ? items.filter(id => isPinned(id) || windowsAt(id, desktop).length > 0) : items; }

    // la ventana de una app que se mueve de escritorio: la activa o, si no es ninguna, la primera
    function movable(id, desktop) { const w = windowsAt(id, desktop); return w.find(t => t.activated) ?? w[0] ?? null; }
    function desktopOf(id, desktop) { const h = hyprOf(movable(id, desktop)); return h && h.workspace ? h.workspace.id : 0; }
    function moveToDesktop(id, n, desktop) {
        const h = hyprOf(movable(id, desktop));
        if (h) Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.move({ workspace = " + n + ", follow = false, window = \"" + addressOf(h) + "\" })"]);
        refreshLater.restart();
    }

    // clic: si no hay ventanas, abre; si las hay, las va trayendo al frente por turnos (las
    // minimizadas vuelven al escritorio de ahora). «desktop»: el que tiene delante esa barra
    function activate(id, desktop) {
        const w = windowsAt(id, desktop);
        if (w.length === 0) { launch(id); return; }
        const k = known[id];
        if (k && k.open) { k.open(); }
        const i = w.findIndex(t => t.activated);
        const next = w[(i + 1) % w.length];
        if (isMinimized(next)) restore(next);
        else next.activate();
    }
    function closeAll(id, desktop) {
        const k = known[id];
        if (k && k.close) { k.close(); return; }
        for (const t of windowsAt(id, desktop).slice()) t.close();
    }
    function isPinned(id) { return pinned.indexOf(id) >= 0; }
    function setPinned(id, on) {
        const p = pinned.filter(x => x !== id);
        if (on) p.push(id);
        Prefs.data.pinned = p;
    }
}
