pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 11-22 Zangetsu TYBW: QUIÉN trabaja (PALETA-TRABAJO.md §3). Lee el MISMO archivo que las neritos del Rollo
// ($XDG_RUNTIME_DIR/rollo/neritos.jsonl, lo escribe nero-terminal/rollo/app/linux/gancho «solo-n»). No cambia nada del
// Rollo ni de los ganchos: un `tail -F` (cero CPU sin eventos; sigue al archivo cuando el gancho lo vacía) y la misma
// regla que ui/neritos.js para saber qué subagente sigue vivo (nace en PreToolUse de Agent/Task, se va con su
// SubagentStop / PostToolUse completed / PostToolUseFailure; un «paso» de un agente ya acabado = reanudado; el Stop
// trae la lista de vivas). Lyra = su modelo dice Fable; nerito = cualquier otro. Nero (la sesión principal) NO sale de
// aquí: es TsukaConf.estado === "trabaja".
// Banco: TYBW_NERITOS=<archivo> apunta a otro jsonl.
Singleton {
    id: root

    readonly property string ruta: Quickshell.env("TYBW_NERITOS") || ((Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/rollo/neritos.jsonl")

    // salida: ["lyra", "nerito"] en orden fijo, solo las que hay (varias neritos = una presencia azul)
    property var quienes: []
    property int vivas: 0

    // ── estado interno (mismo modelo que ui/neritos.js, sin la parte de dibujo) ──
    property var porTool: ({})
    property var porAgente: ({})
    property var conocidos: ({})
    property var acabados: ({})
    property var finPend: ({})
    property real ultimo: 0      // hora (ms) del último evento leído

    readonly property int caduca: 3 * 60 * 60 * 1000   // una que lleva más de 3 h sin dar señal ya no cuenta

    function kind(a: var): string {
        return /fable/i.test((a.modelo || "") + " " + (a.resuelto || "")) ? "lyra" : "nerito";
    }
    function nace(e: var): var {
        if (!e.id)
            return null;
        if (porTool[e.id])
            return porTool[e.id];
        const a = { id: e.id, modelo: e.modelo || "", resuelto: e.resuelto || "", tipo: e.tipo || "", padre: e.padre || "", t0: e.t, ult: e.t, vivo: true, agente: "" };
        porTool[e.id] = a;
        return a;
    }
    function termina(a: var): void {
        if (a)
            a.vivo = false;
    }
    function liga(a: var, ag: string): void {
        if (!ag || a.agente === ag)
            return;
        a.agente = ag;
        porAgente[ag] = a;
        conocidos[ag] = { modelo: a.modelo, resuelto: a.resuelto, tipo: a.tipo, padre: a.padre };
        if (finPend[ag]) {
            delete finPend[ag];
            termina(a);
        }
    }
    function uno(e: var): void {
        let a;
        const t = e.t || Date.now();
        ultimo = t;
        switch (e.ev) {
        case "PreToolUse":
            nace(e);
            break;
        case "PostToolUse":
            a = porTool[e.id] || nace(e);
            if (!a)
                break;
            a.ult = t;
            if (e.resuelto)
                a.resuelto = e.resuelto;
            if (e.agente)
                liga(a, e.agente);
            if (e.status === "completed")
                termina(a);
            else if (e.status && e.status !== "async_launched" && !e.agente)
                termina(a);
            break;
        case "PostToolUseFailure":
            termina(porTool[e.id]);
            break;
        case "SubagentStop":
            a = porAgente[e.agente];
            if (e.agente)
                acabados[e.agente] = t;
            if (a)
                termina(a);
            else if (e.agente)
                finPend[e.agente] = t;
            break;
        case "paso":
            {
                const ag = e.agente;
                if (!ag)
                    break;
                a = porAgente[ag];
                if (a && !a.vivo)
                    a = null;
                if (!a && !conocidos[ag] && !acabados[ag]) {
                    const sin = Object.values(porTool).filter(b => b.vivo && !b.agente);
                    if (sin.length === 1) {
                        a = sin[0];
                        liga(a, ag);
                    }
                }
                if (!a) {
                    // reanudada (SendMessage): revive con lo de su nacimiento; la entrega y los pasos tardíos no cuentan
                    const fin = acabados[ag];
                    if (e.herramienta === "SubagentHandback" || (fin && t - fin < 4000))
                        break;
                    let c = conocidos[ag];
                    if (!c && Object.values(porTool).some(b => b.vivo && !b.agente))
                        break;
                    c = c || {};
                    delete finPend[ag];
                    delete acabados[ag];
                    a = nace({ id: "reanuda:" + ag + ":" + t, modelo: c.modelo, resuelto: c.resuelto, tipo: c.tipo, padre: c.padre, t: t });
                    liga(a, ag);
                }
                a.ult = t;
            }
            break;
        case "Stop":
            if (Array.isArray(e.vivas))
                for (const k in porTool) {
                    const b = porTool[k];
                    if (!b.vivo || b.padre)
                        continue;
                    if (b.agente ? e.vivas.indexOf(b.agente) < 0 : t - b.t0 > 5000)
                        termina(b);
                }
            break;
        case "SessionStart":
            if (/startup|resume|clear/.test(e.fuente || ""))
                limpia();
            break;
        }
    }
    function limpia(): void {
        porTool = {};
        porAgente = {};
        conocidos = {};
        acabados = {};
        finPend = {};
    }
    function publica(): void {
        const ahora = Date.now();
        // las muertas se olvidan (conocidos se queda para las reanudadas)
        for (const k in porTool)
            if (!porTool[k].vivo)
                delete porTool[k];
        const v = Object.values(porTool).filter(a => a.vivo && ahora - a.ult < caduca);
        const ks = [];
        if (v.some(a => kind(a) === "lyra"))
            ks.push("lyra");
        if (v.some(a => kind(a) === "nerito"))
            ks.push("nerito");
        if (ks.join() !== quienes.join())
            quienes = ks;
        vivas = v.length;
    }

    Timer {
        // junta una ráfaga de líneas (al arrancar se lee el archivo entero) en una sola publicación
        id: junta
        interval: 120
        onTriggered: root.publica()
    }
    Timer {
        // las que se quedan colgadas sin señal caducan solas (revisa cada 10 min, solo si hay alguna)
        running: root.vivas > 0
        interval: 600000
        repeat: true
        onTriggered: root.publica()
    }

    Process {
        id: cola
        running: true
        command: ["tail", "-n", "+1", "-F", root.ruta]
        stdout: SplitParser {
            onRead: l => {
                if (!l || l[0] !== "{")
                    return;
                let e;
                try {
                    e = JSON.parse(l);
                } catch (x) {
                    return;
                }
                root.uno(e);
                junta.restart();
            }
        }
        stderr: SplitParser {
            // tail avisa «truncated» cuando el gancho vacía el archivo: se empieza de cero
            onRead: l => {
                if (/truncad|truncated|reemplaz|replaced/i.test(l)) {
                    root.limpia();
                    junta.restart();
                }
            }
        }
        onExited: revive.restart()
    }
    Timer {
        id: revive
        interval: 5000
        onTriggered: cola.running = true
    }
}
