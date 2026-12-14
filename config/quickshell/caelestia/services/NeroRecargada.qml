pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// 11-19 «Nero recargada» (diseño final de Lyra: /mnt/Compartido/Nero/diseno-fable/nero-juega-recargada/final/,
// final.html + nero-juega.js). Este singleton es la «Directora» del prototipo:
//  - decide qué toca en cada monitor (situacion) con juego.json / stream.json / estado de Nero;
//  - lleva la cadena de asomadas de las chismosas (LG -> ASUS -> XENEON, 0.7-1.3 s entre una y otra, ciclo cada
//    4.5-8.5 s), la cachada al azar cada 1-6 asomadas (se vuelve a sortear tras cada una, por turnos entre monitores)
//    y el reloj de 6-12 min del cambio de pose del ASUS.
// Cada placa (modules/tsuka/Recargada.qml) se registra aquí; todo son Timer de un disparo (nada corre si no hay chismosas).
Singleton {
    id: root

    property var neros: []
    property int faltan: sorteo()
    property int turno: 0
    property real toca: Date.now() + azar(360000, 720000)   // cambio de pose del ASUS
    property real ultimoGestoVeo: 0                          // 11-22: último gesto de un sprite de Veo con tramos (desfase entre placas)

    // ── 11-21 «Nero música» (Lyra, diseno-fable/nero-musica/boceto): Cider sonando (MPRIS del flatpak, sin sondeo) ──
    // con música: sin juego las tres animadas (sprites de Veo a 12 cuadros/s); cliente/ventana -> LG y ASUS chismosas,
    // XENEON = DJ animada; pantalla completa -> LG y ASUS su fija de juego, XENEON = DJ fija; stream -> LG/ASUS desprecio,
    // XENEON DJ. En pausa se quedan quietas 20 s y luego vuelve lo normal. Interruptor: tsuka.json "neroMusica".
    readonly property var ciders: Mpris.players.values.filter(p => ((p.dbusName ?? "") + " " + (p.identity ?? "")).toLowerCase().indexOf("cider") >= 0)
    readonly property bool suena: ciders.some(p => p.isPlaying)
    property bool hayMusica: false        // suena, o en pausa hace menos de 20 s
    readonly property bool musicaQuieta: hayMusica && !suena
    onSuenaChanged: {
        if (suena) {
            tPausaMusica.stop();
            hayMusica = true;
        } else if (hayMusica) {
            tPausaMusica.restart();
        }
    }
    Component.onCompleted: hayMusica = suena
    Timer {
        id: tPausaMusica
        interval: 20000
        onTriggered: root.hayMusica = root.suena
    }

    // ── 11-22 sprites de Veo registrados: assets/nero/veo/veo.json (lo escribe boceto/registrar-veo.py; se lee en vivo) ──
    // clave -> { n, cols, w, h, escalas: [1, 2, …], fija, cada? }. Claves: chismosa-<lg|asus|asus2|asus3|xe>, desprecio-<lg|asus>,
    // rendija-<estado>. Sin entrada (o "neroVeo": false) = el arte de antes.
    property var veo: ({})
    FileView {
        path: Quickshell.shellPath("assets/nero/veo/veo.json")
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.veo = JSON.parse(text()) || {};
            } catch (e) {
                root.veo = {};
            }
        }
        onLoadFailed: root.veo = {}
    }
    function hojaVeo(clave: string): var {
        return TsukaConf.neroVeo && clave && veo[clave] ? veo[clave] : null;
    }
    // la escala más chica que alcance (o la más grande que haya)
    function rutaVeo(clave: string, esc: real, fija: bool): string {
        const h = veo[clave];
        if (!h)
            return "";
        const es = (h.escalas || [1]).slice().sort((a, b) => a - b);
        const k = es.find(x => x >= esc - 0.05) ?? es[es.length - 1];
        return Qt.resolvedUrl(Quickshell.shellPath(`assets/nero/veo/${clave}${fija ? "-fija" : ""}@${k}x.webp`));
    }

    function azar(a: real, b: real): real {
        return a + Math.random() * (b - a);
    }
    function sorteo(): int {
        return 1 + Math.floor(Math.random() * 6);
    }

    // ── qué sale en este monitor ──
    //   base: "lg" | "asus" | "xe" ; mon: nombre de la salida (DP-1…)
    //   -> "rendija" (lo de siempre) | "chismosa" (animada) | "fija" (imagen fija) | "desprecio" (stream)
    function situacion(base: string, mon: string): string {
        if (!TsukaConf.neroRecargada || !base)
            return "rendija";
        const e = TsukaConf.estado;
        if (e === "escribio" || e === "escucha")      // como hoy: un mensaje o la voz le ganan a todo
            return "rendija";
        const J = TsukaConf.juego;
        const S = TsukaConf.stream;
        const hayJuego = J.juego === "cliente" || J.juego === "ventana" || J.juego === "completa";
        const hayStream = S.discord === true && (TsukaConf.gemas.stream?.v ?? 0) > 0;
        const mons = Array.isArray(S.monitores) ? S.monitores : [];
        const seComparte = base !== "xe" && (mons.length === 0 || mons.indexOf(mon) >= 0);
        const mu = TsukaConf.neroMusica && hayMusica;
        // regla de Ovi: stream + juego -> si el juego tiene el foco gana el juego; si no, gana el stream
        if (hayStream && seComparte && !(hayJuego && J.foco === true))
            return "desprecio";
        if (!hayJuego)
            return mu ? "musica" : "rendija";
        if (J.juego === "completa")
            return base === "xe" ? (mu ? "musicaFija" : "rendija") : "fija";
        return base === "xe" && mu ? "musica" : "chismosa";
    }

    // ── registro ──
    function registra(n: var): void {
        if (neros.indexOf(n) < 0)
            neros = neros.concat([n]);
    }
    function quita(n: var): void {
        neros = neros.filter(x => x !== n);
    }

    // una chismosa recién salida avisa: si la cadena está parada, arranca
    function despierta(): void {
        if (!cadena.running) {
            cadena.interval = azar(4500, 8500);
            cadena.restart();
        }
    }

    Timer {
        id: cadena
        repeat: false
        onTriggered: root.paso()
    }

    function paso(): void {
        const orden = { lg: 0, asus: 1, xe: 2 };
        const T = neros.filter(n => n.listaParaAsomar()).sort((a, b) => orden[a.base] - orden[b.base]);
        if (!T.length) {
            // nadie lista: si sigue habiendo chismosas (a media salida) se vuelve a mirar; si no, la cadena se para
            if (neros.some(n => n.modoActual === "chismosa" && !n.pausa)) {
                cadena.interval = 1500;
                cadena.restart();
            }
            return;
        }
        const asus = T.find(n => n.base === "asus");
        if (asus && Date.now() > toca) {
            const d = asus.cambiaPose();
            toca = Date.now() + azar(360000, 720000);
            cadena.interval = d + azar(4500, 8500);
            cadena.restart();
            return;
        }
        let quien = null;
        if (--faltan <= 0) {
            quien = T[turno++ % T.length];
            faltan = sorteo();      // tras cada cachada se vuelve a sortear (1 a 6)
        }
        let t = 0, fin = 0;
        for (const n of T) {
            fin = Math.max(fin, t + n.asomarse(n === quien, t));
            t += azar(700, 1300);    // en cadena, nunca al mismo tiempo
        }
        cadena.interval = Math.max(fin, t) + azar(4500, 8500);
        cadena.restart();
    }
    // al salir el ASUS de la rendija se sortea su pose y el reloj vuelve a empezar
    // 11-22 tres poses: asus (brazos cruzados), asus2 (la asomada), asus3 (cara entre las manos; solo con su sprite de Veo)
    function posesAsus(): var {
        return hojaVeo("chismosa-asus3") ? ["asus", "asus2", "asus3"] : ["asus", "asus2"];
    }
    function esPoseAsus(v: string): bool {
        return v === "asus" || v === "asus2" || v === "asus3";
    }
    function otraPose(actual: string): string {
        const p = posesAsus().filter(x => x !== actual);
        return p[Math.floor(Math.random() * p.length)];
    }
    function poseNueva(): string {
        toca = Date.now() + azar(360000, 720000);
        const p = posesAsus();
        return p[Math.floor(Math.random() * p.length)];
    }

    IpcHandler {
        target: "recargada"

        // qs -c caelestia ipc call recargada estado
        function estado(): string {
            const m = root.neros.map(n => `${n.base}=${n.modoActual}${n.pausa ? "(pausa)" : ""}${n.modoActual === "musica" && root.musicaQuieta ? "(quieta)" : ""}`).join(" ");
            return `música=${root.suena ? "suena" : root.hayMusica ? "pausa<20s" : "no"} (cider: ${root.ciders.length}, neroMusica=${TsukaConf.neroMusica}) · ${m} · veo(${TsukaConf.neroVeo ? "sí" : "no"}): ${Object.keys(root.veo).join(" ")}`;
        }
    }
}
