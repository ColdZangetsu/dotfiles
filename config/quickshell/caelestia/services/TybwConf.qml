pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// 11-22 Zangetsu TYBW (Lyra; diseno-fable/barra-evolucion/final-tybw/ESPEC.md §9): qué espada lleva cada monitor
// y lo que la barra alterna necesita del fondo (velo de la ranura). Ver modules/tybw/LEEME.md.
//
// ~/.config/caelestia/tsuka.json (el mismo de Tsuka; se vigila en vivo vía TsukaConf):
//   "barra": "tsuka" | "tybw"          fija una de las dos
//   "barra": "turno", "turno": "fondo" cada fondo recuerda su espada ("espadaPorFondo": {"zangetsu-fable": "tybw"})
//                      "turno": "dia"   alterna cada día
//                      "turno": "mano"  solo con el mango / el pomo / ipc
//   "espada": "tsuka"                   la de los fondos sin entrada (y la del modo "mano")
//   "tybwLunas": "fases" | "eclipse"    lunas de escritorio (por omisión fases = llenas)
//   "tybwFilo": false                   bisel siempre en acero (sin el color del estado de Nero)
//   "tybwCampanada": false              sin el Getsuga de la hora en punto
//   "tybwDestello": "todos"             destello de trabajo en todos los monitores (por omisión solo en el del foco)
// Sin "barra" = Tsuka, como antes. Con "activa": false manda la barra de siempre (BarWrapper).
Singleton {
    id: root

    readonly property var conf: TsukaConf.conf
    readonly property string barra: ["tsuka", "tybw", "turno"].includes(conf.barra) ? conf.barra : "tsuka"
    readonly property string turno: ["fondo", "dia", "mano"].includes(conf.turno) ? conf.turno : "fondo"
    readonly property var porFondo: conf.espadaPorFondo && typeof conf.espadaPorFondo === "object" ? conf.espadaPorFondo : ({})
    readonly property string base: conf.espada === "tybw" ? "tybw" : "tsuka"
    readonly property string lunas: conf.tybwLunas === "eclipse" ? "eclipse" : "fases"
    readonly property bool filo: conf.tybwFilo !== false
    readonly property bool campanada: conf.tybwCampanada !== false
    readonly property bool destelloTodos: conf.tybwDestello === "todos"

    // ── fondo de cada monitor (wallmux) ──
    readonly property string rutaWallmux: Quickshell.env("HOME") + "/.local/state/wallmux/state.json"
    property var archivos: ({})   // monitor -> archivo del fondo
    readonly property var fondos: {
        const r = {};
        for (const m in archivos) {
            const f = String(archivos[m] || "");
            const n = f.split("/").pop().replace(/\.[^.]+$/, "");
            if (n)
                r[m] = n;
        }
        return r;
    }
    function leeWallmux(t: string): void {
        let d = null;
        try {
            d = JSON.parse(t || "{}");
        } catch (e) {
            d = null;
        }
        const r = {};
        const ms = d?.monitors ?? {};
        for (const m in ms)
            if (ms[m]?.file)
                r[m] = ms[m].file;
        if (JSON.stringify(r) !== JSON.stringify(archivos))
            archivos = r;
    }
    FileView {
        path: root.rutaWallmux
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.leeWallmux(text())
        onLoadFailed: root.leeWallmux("")
    }

    // ── turno ──
    property int dia: Math.floor((Date.now() - new Date().getTimezoneOffset() * 60000) / 86400000)
    Timer {
        // el turno "dia" cambia a medianoche (revisa cada 10 min; no cuesta nada)
        running: root.barra === "turno" && root.turno === "dia"
        interval: 600000
        repeat: true
        onTriggered: root.dia = Math.floor((Date.now() - new Date().getTimezoneOffset() * 60000) / 86400000)
    }

    function espadaDe(mon: string): string {
        if (barra !== "turno")
            return barra;
        if (turno === "dia")
            return ((dia + (conf.diaDesfase === 1 ? 1 : 0)) % 2) ? "tybw" : "tsuka";
        if (turno === "fondo") {
            const k = fondos[mon];
            const e = k ? porFondo[k] : undefined;
            if (e === "tybw" || e === "tsuka")
                return e;
        }
        return base;
    }

    // turnar a mano en un monitor (mango de Zangetsu, clic medio en el pomo de Tsuka, ipc)
    function turnar(mon: string): void {
        const nueva = espadaDe(mon) === "tybw" ? "tsuka" : "tybw";
        if (barra !== "turno") {
            TsukaConf.guardarConf({ barra: nueva });
            return;
        }
        if (turno === "dia") {
            TsukaConf.guardarConf({ diaDesfase: conf.diaDesfase === 1 ? 0 : 1 });
            return;
        }
        if (turno === "fondo" && fondos[mon]) {
            // los demás monitores con fondo sin entrada se quedan con la que tienen: cada fondo recuerda la suya
            const pf = Object.assign({}, porFondo);
            for (const m of Hyprland.monitors.values.map(x => x.name))
                if (m !== mon && fondos[m] && !(fondos[m] in pf))
                    pf[fondos[m]] = espadaDe(m);
            pf[fondos[mon]] = nueva;
            TsukaConf.guardarConf({ espadaPorFondo: pf });
            return;
        }
        // "mano" o un monitor sin fondo conocido (STREAM): cambia la de todos los que no tienen entrada
        TsukaConf.guardarConf({ espada: nueva });
    }

    // ── luz bajo la barra: L = luminancia media de la franja izquierda del fondo (0–1), una vez por cambio de fondo ──
    // velo = 0.60 + 0.5·L, entre 0.60 y 0.88 (ESPEC §4). Sin medida: 0.70.
    property var luces: ({})
    function velo(mon: string): real {
        const L = luces[fondos[mon] ?? ""];
        return typeof L === "number" ? Math.max(0.6, Math.min(0.88, 0.6 + 0.5 * L)) : 0.7;
    }
    property var pendientes: []
    onFondosChanged: {
        const p = pendientes.slice();
        for (const m in archivos) {
            const k = fondos[m];
            if (k && !(k in luces) && !p.some(x => x[0] === k))
                p.push([k, archivos[m]]);
        }
        pendientes = p;
        medirSiguiente();
    }
    function medirSiguiente(): void {
        if (medidor.running || !pendientes.length)
            return;
        medidor.clave = pendientes[0][0];
        // un cuadro a los 2 s (video) o el único (imagen), franja izquierda de 56/2560 del ancho, promediada a 1 pixel gris
        medidor.command = ["sh", "-c", 'm(){ ffmpeg -v error $2 -i "$1" -frames:v 1 -vf "crop=max(2\\,iw*56/2560):ih:0:0,scale=1:1:flags=area,format=gray" -f rawvideo - 2>/dev/null | od -An -tu1; }; v=$(m "$1" "-ss 2"); [ -n "$v" ] || v=$(m "$1" ""); echo $v', "tybw-luz", pendientes[0][1]];
        pendientes = pendientes.slice(1);
        medidor.running = true;
    }
    Process {
        id: medidor
        property string clave: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const n = parseInt(String(text).trim());
                const l = Object.assign({}, root.luces);
                l[medidor.clave] = isNaN(n) ? 0.4 : n / 255;
                root.luces = l;
            }
        }
        onExited: Qt.callLater(root.medirSiguiente)
    }

    IpcHandler {
        target: "tybw"

        // turna la espada del monitor con foco (atajo sugerido: Super+Alt+Z)
        function turnar(): void {
            const m = Hyprland.focusedMonitor?.name ?? "";
            if (m)
                root.turnar(m);
        }
        function estado(): string {
            const ms = Hyprland.monitors.values.map(x => x.name);
            return `barra=${root.barra}${root.barra === "turno" ? " turno=" + root.turno : ""} · ` + ms.map(m => `${m}:${root.espadaDe(m)}${root.fondos[m] ? "(" + root.fondos[m] + ", velo " + root.velo(m).toFixed(2) + ")" : ""}`).join(" · ");
        }
    }
}
