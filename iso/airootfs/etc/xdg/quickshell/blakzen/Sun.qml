pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Salida y puesta del sol de hoy donde está el equipo, para el modo claro u oscuro automático.
// La ubicación sale de la zona horaria (las coordenadas de su ciudad en zone1970.tab): no se pide
// la posición ni se consulta nada en internet. Basta para saber cuándo anochece con unos minutos
// de margen (más cuanto más lejos se esté de esa ciudad dentro de la misma zona).
Singleton {
    id: sun

    property string zone: ""
    property real lat: NaN
    property real lon: NaN
    readonly property bool ready: !isNaN(lat) && !isNaN(lon)
    // ciudad de la zona, para explicarlo en Ajustes («Madrid»)
    readonly property string city: zone.split("/").pop().replace(/_/g, " ")

    // minutos desde las 0:00 (hora local); -1 = no sale / no se pone hoy (cerca de los polos)
    property int rise: -1
    property int set: -1
    property bool polarDay: false
    property int now: minutes(new Date())
    readonly property bool day: !ready ? true
        : rise < 0 || set < 0 ? polarDay
        : rise <= set ? now >= rise && now < set : now >= rise || now < set

    function minutes(d) { return d.getHours() * 60 + d.getMinutes(); }
    function clock(m) { return m < 0 ? "—" : Math.floor(m / 60) + ":" + String(m % 60).padStart(2, "0"); }

    // ±DDMM[SS] de zone1970.tab
    function coord(s, degDigits) {
        const sign = s[0] === "-" ? -1 : 1, d = s.slice(1);
        const deg = parseInt(d.slice(0, degDigits)), min = parseInt(d.slice(degDigits, degDigits + 2));
        const sec = d.length > degDigits + 2 ? parseInt(d.slice(degDigits + 2, degDigits + 4)) : 0;
        return sign * (deg + min / 60 + sec / 3600);
    }

    // algoritmo del Almanac for Computers (1990), el habitual del NOAA; cenit oficial 90° 50'
    function compute() {
        if (!ready) return;
        const date = new Date();
        const start = new Date(date.getFullYear(), 0, 0);
        const n = Math.floor((date - start) / 86400000);
        const rad = Math.PI / 180, lngHour = lon / 15;
        const offset = -date.getTimezoneOffset() / 60;
        function at(rising) {
            const t = n + ((rising ? 6 : 18) - lngHour) / 24;
            const M = 0.9856 * t - 3.289;
            let L = M + 1.916 * Math.sin(M * rad) + 0.020 * Math.sin(2 * M * rad) + 282.634;
            L = ((L % 360) + 360) % 360;
            let RA = Math.atan(0.91764 * Math.tan(L * rad)) / rad;
            RA = ((RA % 360) + 360) % 360;
            RA = (RA + Math.floor(L / 90) * 90 - Math.floor(RA / 90) * 90) / 15;
            const sinDec = 0.39782 * Math.sin(L * rad), cosDec = Math.cos(Math.asin(sinDec));
            const cosH = (Math.cos(90.833 * rad) - sinDec * Math.sin(lat * rad)) / (cosDec * Math.cos(lat * rad));
            if (cosH > 1) return { m: -1, polarDay: false };   // no sale
            if (cosH < -1) return { m: -1, polarDay: true };   // no se pone
            const H = (rising ? 360 - Math.acos(cosH) / rad : Math.acos(cosH) / rad) / 15;
            const T = H + RA - 0.06571 * t - 6.622;
            const local = ((T - lngHour + offset) % 24 + 24) % 24;
            return { m: Math.round(local * 60) % 1440 };
        }
        const r = at(true), s = at(false);
        rise = r.m; set = s.m;
        polarDay = r.polarDay === true || s.polarDay === true;
    }

    // la zona horaria puede cambiar en Ajustes › Fecha y hora: se vuelve a leer cada cierto tiempo
    Process {
        id: locate
        running: true
        command: ["sh", "-c", "tz=$(timedatectl show -p Timezone --value 2>/dev/null); echo \"$tz\"; "
            + "awk -F'\\t' -v z=\"$tz\" '$3 == z { print $2; exit }' /usr/share/zoneinfo/zone1970.tab /usr/share/zoneinfo/zone.tab 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [tz, c] = text.trim().split("\n");
                const m = /^([+-]\d+)([+-]\d+)$/.exec((c || "").trim());
                if (tz === sun.zone && m) return;
                sun.zone = tz || "";
                if (m) {
                    sun.lat = sun.coord(m[1], 2);
                    sun.lon = sun.coord(m[2], 3);
                } else {
                    sun.lat = NaN; sun.lon = NaN;
                }
                sun.compute();
            }
        }
    }
    property int lastDay: new Date().getDate()
    Timer {
        interval: 30000; running: true; repeat: true
        onTriggered: {
            const d = new Date();
            sun.now = sun.minutes(d);
            if (d.getDate() !== sun.lastDay) { sun.lastDay = d.getDate(); sun.compute(); }
            if (d.getMinutes() % 10 === 0) locate.running = true;
        }
    }
}
