pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick

// Servidor de notificaciones del escritorio (org.freedesktop.Notifications).
// Guarda el historial (también entre sesiones), decide qué sale como aviso emergente, suena y lleva «No molestar».
// El servidor vive solo en el escritorio (Proc.core). En otro proceso (Ajustes) esto solo sirve para «No
// molestar» y las apps silenciadas (en Prefs) y para ver qué apps han mandado algo (blakzen-avisos-apps.json).
Singleton {
    id: notifs

    // historial: lo más reciente primero. «live» son las de esta sesión (con acciones);
    // «old», las que quedaron en el panel de avisos la última vez (solo texto, de notificaciones.json)
    readonly property var live: serverLoader.item ? serverLoader.item.trackedNotifications.values.slice().reverse() : []
    property var old: []
    readonly property var list: live.concat(old)
    // agrupadas por app, en el orden de su notificación más reciente
    readonly property var groups: {
        const g = [], at = {};
        for (const n of list) {
            const app = n.appName || "Notificación";
            if (!(app in at)) { at[app] = g.length; g.push({ app: app, items: [] }); }
            g[at[app]].items.push(n);
        }
        return g;
    }
    // avisos emergentes en pantalla (los que siguen vivos)
    property var popups: []
    readonly property var shown: popups.filter(p => p && list.indexOf(p) >= 0)
    // sin ver desde la última vez que se abrió el panel de avisos y calendario (Agenda)
    property int unread: 0
    // para la pantalla de bloqueo, que va en otro proceso (LockScreen)
    onUnreadChanged: if (Proc.core) unreadFile.setText(String(unread))
    FileView { id: unreadFile; path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/blakzen-avisos-sin-ver"; printErrors: false }
    // hora de llegada por id, para «hace 5 min»
    property var times: ({})
    // apps que han enviado algo en esta sesión, más las silenciadas (para Ajustes)
    property var seen: []
    // las apps que han mandado algo, para Ajustes en su proceso
    onSeenChanged: if (Proc.core) seenFile.setText(JSON.stringify(seen))
    FileView {
        id: seenFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/blakzen-avisos-apps.json"
        printErrors: false
        watchChanges: !Proc.core
        onFileChanged: reload()
        onLoaded: if (!Proc.core) { try { notifs.seen = JSON.parse(text()) || []; } catch (e) {} }
    }
    readonly property var apps: seen.concat((Prefs.data.mutedApps || []).filter(a => seen.indexOf(a) < 0)).sort((a, b) => a.localeCompare(b))

    readonly property bool dnd: Prefs.data.dnd
    readonly property bool sound: Prefs.data.notifSound
    function setDnd(on) { Prefs.data.dnd = on; }
    onDndChanged: if (dnd) popups = []
    function muted(app) { return (Prefs.data.mutedApps || []).indexOf(app) >= 0; }
    function setMuted(app, on) {
        const m = (Prefs.data.mutedApps || []).filter(a => a !== app);
        if (on) m.push(app);
        Prefs.data.mutedApps = m;
    }

    LazyLoader {
    id: serverLoader
    active: Proc.core
    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: false
        bodyImagesSupported: false
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: true

        onNotification: n => {
            n.tracked = true;
            const t = Object.assign({}, notifs.times); t[n.id] = Date.now(); notifs.times = t;
            const app = n.appName || "";
            if (app && notifs.seen.indexOf(app) < 0) notifs.seen = notifs.seen.concat([app]);
            const critical = n.urgency === NotificationUrgency.Critical;
            if (!n.transient) notifs.unread++;
            // las urgentes salen siempre; las demás, salvo «No molestar» o la app silenciada
            if (critical || !notifs.dnd && !notifs.muted(app)) {
                notifs.popups = notifs.popups.filter(p => p && p !== n).concat([n]).slice(-4);
                // sin sonido si la app lo pide (hint «suppress-sound») o trae el suyo
                const h = n.hints || {};
                if (notifs.sound && !h["suppress-sound"] && !h["sound-file"] && !h["sound-name"]) chime.running = true;
            } else if (n.transient) n.expire();
        }
    }
    }

    // el aviso emergente se va; la notificación se queda en el historial (salvo las pasajeras)
    function hide(n) {
        popups = popups.filter(p => p && p !== n);
        if (n && n.transient) n.expire();
    }
    function clear() { for (const n of live.slice()) n.dismiss(); old = []; unread = 0; }
    function clearGroup(g) { for (const n of g.items.slice()) n.dismiss(); }
    // retira los avisos de una app que ya no valen (p. ej. «Hay 3 actualizaciones» una vez instaladas)
    function clearApp(app) {
        if (!Proc.core) { Proc.call("notifs", "clearApp", [app]); return; }
        for (const n of live.slice()) if ((n.appName || "") === app) n.dismiss();
        old = old.filter(o => o.appName !== app);
        popups = popups.filter(p => p && (p.appName || "") !== app);
    }

    Process {
        id: chime
        command: ["pw-play", "--volume", "0.6", Quickshell.shellDir + "/sounds/aviso.wav"]
    }

    // ── historial entre sesiones ──
    readonly property string store: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/blakzen/notificaciones.json"
    property bool loaded: false
    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", store.replace(/\/[^/]*$/, "")])
    FileView {
        id: storeFile
        path: notifs.store
        blockLoading: true
        printErrors: false
        onLoaded: notifs.restore(text())
        onLoadFailed: notifs.loaded = true
    }
    function record(r) {           // registro guardado → objeto con la forma de una notificación
        const o = { id: "old-" + r.t + "-" + Math.random().toString(36).slice(2, 7), appName: r.app || "", summary: r.summary || "",
                    body: r.body || "", appIcon: r.icon || "", desktopEntry: r.entry || "", image: "", actions: [],
                    urgency: NotificationUrgency.Normal, expireTimeout: 0, transient: false, old: true };
        o.dismiss = () => { notifs.old = notifs.old.filter(x => x !== o); };
        const t = Object.assign({}, times); t[o.id] = r.t; times = t;
        return o;
    }
    function restore(text) {
        let saved = [];
        try { saved = JSON.parse(text); } catch (e) {}
        // con «keepOnReload» las de esta sesión siguen vivas tras recargar el shell: no se duplican
        const liveKeys = live.map(n => (n.appName || "") + "\u0001" + n.summary);
        old = (Array.isArray(saved) ? saved : []).filter(r => r && (!r.live || liveKeys.indexOf((r.app || "") + "\u0001" + r.summary) < 0)).map(record);
        loaded = true;
    }
    function snapshot() {
        return list.filter(n => !n.transient).slice(0, 100).map(n => ({
            app: n.appName || "", summary: n.summary || "", body: n.body || "", entry: n.desktopEntry || "",
            icon: (n.appIcon || "").startsWith("image://") ? "" : (n.appIcon || ""),
            t: times[n.id] || Date.now(), live: !n.old
        }));
    }
    onListChanged: if (loaded && Proc.core) saveTimer.restart()
    Timer {
        id: saveTimer
        interval: 800
        onTriggered: {
            storeFile.setText(JSON.stringify(notifs.snapshot()));
        }
    }

    function ago(n, now) {
        const t = times[n.id];
        if (!t) return "";
        const min = Math.floor((now - t) / 60000);
        if (min < 1) return "ahora";
        if (min < 60) return "hace " + min + " min";
        return Qt.formatTime(new Date(t), "HH:mm");
    }

    // icono de la app: nombre de tema, ruta o el de su entrada de escritorio
    function icon(n) {
        const i = n.appIcon || "";
        if (i.startsWith("/")) return "file://" + i;
        if (i.startsWith("file://") || i.startsWith("image://")) return i;
        const name = i || n.desktopEntry || "";
        return name ? Quickshell.iconPath(name, true) : "";
    }
    function image(n) {
        const i = n.image || "";
        return i.startsWith("/") ? "file://" + i : i;
    }
}
