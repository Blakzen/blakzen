pragma Singleton

import Quickshell
import Quickshell.Services.Notifications
import QtQuick

// Servidor de notificaciones del escritorio (org.freedesktop.Notifications).
// Guarda el historial, decide qué sale como aviso emergente y lleva «No molestar».
Singleton {
    id: notifs

    // historial: lo más reciente primero
    readonly property var list: server.trackedNotifications.values.slice().reverse()
    // avisos emergentes en pantalla (los que siguen vivos)
    property var popups: []
    readonly property var shown: popups.filter(p => p && list.indexOf(p) >= 0)
    // sin ver desde la última vez que se abrió el panel rápido
    property int unread: 0
    // hora de llegada por id, para «hace 5 min»
    property var times: ({})
    // apps que han enviado algo en esta sesión, más las silenciadas (para Ajustes)
    property var seen: []
    readonly property var apps: seen.concat((Prefs.data.mutedApps || []).filter(a => seen.indexOf(a) < 0)).sort((a, b) => a.localeCompare(b))

    readonly property bool dnd: Prefs.data.dnd
    function setDnd(on) { Prefs.data.dnd = on; if (on) popups = []; }
    function muted(app) { return (Prefs.data.mutedApps || []).indexOf(app) >= 0; }
    function setMuted(app, on) {
        const m = (Prefs.data.mutedApps || []).filter(a => a !== app);
        if (on) m.push(app);
        Prefs.data.mutedApps = m;
    }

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
            if (critical || !notifs.dnd && !notifs.muted(app))
                notifs.popups = notifs.popups.filter(p => p && p !== n).concat([n]).slice(-4);
            else if (n.transient) n.expire();
        }
    }

    // el aviso emergente se va; la notificación se queda en el historial (salvo las pasajeras)
    function hide(n) {
        popups = popups.filter(p => p && p !== n);
        if (n && n.transient) n.expire();
    }
    function clear() { for (const n of list.slice()) n.dismiss(); unread = 0; }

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
