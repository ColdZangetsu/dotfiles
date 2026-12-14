pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import qs.services

// ════════ «Nero suelta» (Opus 2026-11-22): mascota de escritorio estilo Shimeji ════════
// Nero de cuerpo completo camina por el piso de la pantalla y por el borde de arriba de las ventanas, se sienta en ellas,
// se cae si se las mueven o cierran, se deja arrastrar con el mouse y reacciona al estado de Nero / lo que hace Ovi.
// Sprites: videos de Gemini (nero-persona/gemini-video/suelta) -> diseno-fable/nero-musica/boceto/hacer-suelta.py ->
//          assets/nero/suelta/<anim>@{1,2}x.webp + suelta.json. Una animación que falte = no se usa (cae a «parada»).
// Ventana layer-shell CHIQUITA (del tamaño del cuadro) que se mueve con márgenes; solo mientras la arrastras se vuelve
// del tamaño del monitor (para que el mouse no se le escape). Clics pasan a través salvo sobre ella (mask).
// Costo: un Timer al fps de la animación (8–12) mientras se ve; escondida / pantalla completa / bloqueada = 0 Timers.
// Interruptor: ~/.config/caelestia/tsuka.json "neroSuelta": false (en vivo). Tamaño: "neroSueltaTam": 1.0 (0.5–2).
// Atajo: Super+Ctrl+N (la esconde/muestra; se registra en vivo si no está). IPC: qs -c caelestia ipc call nerosuelta <...>
// Sprites nuevos / regenerar: hacer-suelta.py (ver su cabecera). Gancho del Grimorio: ipc call nerosuelta grimorio gano|perdio|historial.
Scope {
    id: root

    // ── interruptor y tamaño ──
    readonly property var conf: TsukaConf.conf
    readonly property bool encendida: conf.neroSuelta !== false
    readonly property real tam: typeof conf.neroSueltaTam === "number" ? Math.max(0.5, Math.min(2, conf.neroSueltaTam)) : 1.3   // 11-23: 1.3 = ~170 px (Ovi: «chiquita»)
    property bool escondida: false          // atajo / IPC
    readonly property bool depura: Quickshell.env("NERO_SUELTA_LOG") === "1"
    // banco: NERO_SUELTA_TRAZA=1 = una línea JSON por cuadro (verificar-suelta.py --traza mide la posición real en pantalla)
    readonly property bool traza: Quickshell.env("NERO_SUELTA_TRAZA") === "1"
    function trz(ev: string): void {
        if (traza)
            console.log("TRAZA " + JSON.stringify({ t: Date.now(), ev: ev, a: anim, c: cuadro, ac: accion, px: Math.round(px * 10) / 10, py: Math.round(py * 10) / 10, d: dir, e: espejo, p: animPrev, cp: cuadroPrev, ep: espejoPrev, m: Math.round(mezcla * 100) / 100, wx: winX, wy: winY, ww: winW, wh: winH, ax: ancX, ay: ancY, v: seMuestra, z: z, mon: mon, r: ritmo, ropa: vestuario, bx: biomboX, bh: biomboHoja, bo: Math.round(biomboOp * 100) / 100, cf: closetFase }));
    }
    function log(t: string): void {
        if (depura)
            console.log("nerosuelta: " + t);
    }

    // ── sprites ──
    readonly property string dirAssets: `${Quickshell.shellDir}/assets/nero/suelta`
    property var hojas: ({})
    readonly property bool listo: !!hojas.parada
    FileView {
        path: root.dirAssets + "/suelta.json"
        printErrors: false
        onLoaded: {
            try {
                root.hojas = JSON.parse(text()) || {};
            } catch (e) {
                root.hojas = {};
            }
        }
    }
    // ═══ VESTUARIOS (11-22 noche; Ovi: «a veces le aparece una capa y a veces desaparece», le gustan las dos, más la larga) ═══
    // suelta.json «vest»: larga (capa larga + falda) | corta (capita + vestido a la rodilla) | ambos | mixta (el clip cambia
    // de ropa a medio camino: nunca). Solo usa las de su vestuario; cambia de ropa únicamente cuando nadie la ve: al
    // esconderse / salir de pantalla, al pasarse a otro monitor, o (situación que pide una pose que solo existe en la otra
    // ropa) desapareciendo un instante.
    // 11-23: + «vestido» (azul cielo) y «casual» (sudadera crema): sus hojas se llaman «<pose>-vestido» / «<pose>-casual»
    // (como «parada-corta»). Lo que no tengan (duerme, trabaja, dj…) = se cambia a la capa larga (la que tiene todo).
    // Y el clóset: a veces se cambia a la vista detrás de un biombo (hojas «closet-<ropa>», ver closet()).
    readonly property var ropas: ["larga", "corta", "vestido", "casual"]
    property string vestuario: "larga"
    property bool cambiandose: false        // está «tras bambalinas» (no se pinta) mientras se cambia de ropa
    // nombre de la pose sin el sufijo de la ropa («camina-vestido» → «camina»)
    function base(n: string): string {
        return n.replace(/-(corta|vestido|casual)$/, "");
    }
    function vestDe(n: string): string {
        return hojas[n]?.vest ?? "ambos";
    }
    function tiene(n: string): bool {
        const v = vestDe(n);
        return !!hojas[n] && (v === "ambos" || v === vestuario);
    }
    // existe en alguna ropa (no «mixta»)
    function existe(n: string): bool {
        return !!hojas[n] && vestDe(n) !== "mixta";
    }
    // el nombre de la hoja en la ropa actual: «parada» de la corta = «parada-corta», del vestido «parada-vestido»; "" si no hay
    function cual(n: string): string {
        const b = base(n);
        // primero la de su ropa (11-23: «agarrada-casual» antes que la «agarrada» de las dos capas)
        if (tiene(b + "-" + vestuario))
            return b + "-" + vestuario;
        if (tiene(n))
            return n;
        if (tiene(b))
            return b;
        return "";
    }
    // ropas que de verdad tiene (al menos su parada)
    function hayRopa(v: string): bool {
        return v === "larga" ? !!hojas.parada : ropas.includes(v) && !!hojas["parada-" + v];
    }
    // más la larga (Ovi); «sinEsta» = otra distinta de la actual
    // 11-23 (Ovi: «se cambia demasiado seguido»): un cambio de ropa por gusto cada 10–20 min (al azar); lo que la situación
    // obligue (una pose que su ropa no tiene) o el IPC no espera
    property real proximaRopa: Date.now() + 600000 + Math.random() * 600000
    function ropaLibre(): bool {
        return Date.now() >= proximaRopa;
    }
    onVestuarioChanged: proximaRopa = Date.now() + 600000 + Math.random() * 600000
    function sorteaVestuario(sinEsta: bool): string {
        const pesos = { larga: 0.45, corta: 0.15, vestido: 0.2, casual: 0.2 };
        const ops = ropas.filter(v => hayRopa(v) && !(sinEsta && v === vestuario));
        let t = Math.random() * ops.reduce((a, v) => a + pesos[v], 0);
        for (const v of ops) {
            t -= pesos[v];
            if (t <= 0)
                return v;
        }
        return ops[0] ?? "larga";
    }
    // la situación pide una pose que su ropa no tiene: se va un instante y vuelve con la ropa que sí (la larga si es de varias)
    function necesita(n: string): void {
        if (!hojas.parada || cual(n) || !existe(n))
            return;
        const v = vestDe(n);
        cambiaVestuario(v === "ambos" ? "larga" : v, true);
    }
    function cambiaVestuario(v: string, desaparece: bool): void {
        if (v === vestuario || !hayRopa(v))
            return;
        if (desaparece && seMuestra) {
            cambiandose = true;
            bambalinas.restart();
        }
        log(`se cambia de ropa: ${vestuario} → ${v}`);
        vestuario = v;
        meta = null;
        claseFin = "";
        // lo que trae puesto ya no es de esta ropa: su equivalente, sin fundido (nunca mezclar las dos ropas)
        if (hoja && !tiene(anim)) {
            const camina = accion === "camina" && caminatas.length;
            ponYa(camina ? caminatas[0] : (accion !== "trans" && cual(base(anim)) || cual("parada") || "parada"), camina ? "camina" : (accion === "trans" ? "quieta" : accion));
            fundido.stop();
            animPrev = "";
            mezcla = 1;
        }
    }
    Timer {
        id: bambalinas
        interval: 900
        onTriggered: root.cambiandose = false
    }
    // velocidad de cada caminata en px/s a tamaño 1 (medida en la hoja: lo que retrocede el pie apoyado)
    readonly property var vel: ({ camina: 42, paseo: 32, prisa: 130 })   // las demás: «vel» medida en suelta.json
    readonly property var caminatas: ["camina", "paseo", "saltitos", "prisa", "puntitas"].map(n => cual(n)).filter((n, i, a) => n && a.indexOf(n) === i)

    // ── monitor donde anda ──
    // 11-23 (Ovi): solo vive en estos monitores (tsuka.json «neroSueltaMonitores»; por omisión LG y ASUS, nunca la XENEON)
    readonly property var permitidos: Array.isArray(conf.neroSueltaMonitores) ? conf.neroSueltaMonitores : ["DP-1", "DP-2"]
    readonly property var pantallas: Quickshell.screens.filter(s => s.name !== "STREAM" && permitidos.includes(s.name))
    property string mon: ""
    readonly property var scr: pantallas.find(s => s.name === mon) ?? null
    readonly property var hm: Hyprland.monitors.values.find(m => m.name === mon) ?? null
    readonly property var res: hm?.lastIpcObject?.reserved ?? [0, 0, 0, 0]
    readonly property real anchoM: scr?.width ?? 0
    readonly property real altoM: scr?.height ?? 0
    readonly property real piso: altoM - (res[3] ?? 0)
    readonly property real izq: res[0] ?? 0
    readonly property real der: anchoM - (res[2] ?? 0)
    readonly property real dpr: hm?.scale ?? 1
    function hmDe(nombre: string): var {
        return Hyprland.monitors.values.find(m => m.name === nombre) ?? null;
    }
    // pantalla completa de verdad (fullscreen >= 2; maximizada = 1 no cuenta) en el espacio visible de ese monitor
    function ocupado(nombre: string): bool {
        tic;
        const ws = hmDe(nombre)?.activeWorkspace;
        if (!ws?.hasFullscreen)
            return false;
        return ws.toplevels.values.some(t => (t.lastIpcObject?.fullscreen ?? 0) >= 2);
    }

    // ── estado físico ──
    property string anim: "parada"
    property int cuadro: 0
    property string accion: "quieta"        // quieta | camina | cae | salta | arrastre | una | pose
    property string sobre: ""               // dirección de la ventana donde está parada ("" = el piso)
    property var apoyo: null                // {x0, x1, y} de esa ventana al subirse (para notar si se movió)
    property real px: 400                   // punto de apoyo (pies) en coordenadas del monitor
    property real py: 400
    property int dir: 1                     // 1 = mira/va a la derecha
    property real vy: 0
    property bool fuerte: false             // la caída fue «de verdad» (la soltaste / le quitaste la ventana): aterriza de sentón
    property real metaX: -1                 // a dónde camina (para subirse a una ventana)
    property string orilla: ""             // 11-23: qué decidió al ver venir la orilla («cruza» | «baja»; 11-24 «bajando» = pasándola para caer)
    property var alLlegar: null             // 11-23: qué hacer al llegar a metaX (irA: ir caminando en vez de aparecer ahí)
    property var metaVentana: null
    property string trasUna: ""             // qué hacer al terminar una animación de una vez
    property real finAccion: 0              // ms: cuándo termina la acción actual (caminata/descanso/pose una)
    property var salto: null                // {x0, y0, x1, y1, t0, dur, alto, win}
    property bool grande: false             // ventana del tamaño del monitor (arrastre)
    property real agarreX: 0
    property real agarreY: 0
    property real tAgarre: 0

    readonly property var hoja: hojas[anim] ?? hojas.parada ?? null
    readonly property real z: tam
    readonly property string archivo: hoja ? `${dirAssets}/${hojas[anim] ? anim : "parada"}@${z * dpr > 1.15 ? 2 : 1}x.webp` : ""
    // espejo: la hoja mira a la derecha («der»), a la izquierda («izq», S26/S27) o de frente (no se voltea)
    readonly property bool espejo: hoja ? (hoja.mira === "der" ? dir < 0 : hoja.mira === "izq" ? dir > 0 : false) : false
    readonly property real cw: hoja ? hoja.w * z : 0
    readonly property real ch: hoja ? hoja.h * z : 0
    readonly property real axE: hoja ? (espejo ? hoja.w - hoja.ax : hoja.ax) * z : 0
    // globo de «te estoy hablando» encima de la cabeza
    readonly property bool conGlobo: situacion === "hablando" && accion === "pose"
    // 11-23 control de calidad (Ovi: «saltos y teletransportes», «como un blink»): la ventanita ya NO cambia de tamaño al
    // cambiar de hoja ni durante el fundido (antes era la caja de la hoja / la unión de las dos: cada cambio = un configure
    // de layer-shell con margen y tamaño nuevos, y el cuadro intermedio salía corrido o vacío). Ahora mide lo que mide la
    // hoja más grande alrededor del punto de apoyo (marco) y SOLO se mueven los márgenes con (px, py); la figura se coloca
    // adentro respecto al ancla fija (ancX, ancY). Lugar arriba para el globo siempre reservado.
    readonly property var marco: {
        let L = 40, T = 140, B = 10;
        for (const k in hojas) {
            const h = hojas[k];
            L = Math.max(L, h.ax, h.w - h.ax);
            T = Math.max(T, h.ay);
            B = Math.max(B, h.h - h.ay);
        }
        return { L: L, T: T, B: B };
    }
    readonly property real globoW: 168
    readonly property real globoH: 46
    readonly property int winW: 2 * Math.ceil(Math.max((marco.L + 30) * z + 2, globoW / 2))   // +30: la que se mete al biombo
    readonly property int winH: Math.ceil((marco.T + marco.B) * z + globoH + 2)
    readonly property int ancX: winW / 2
    readonly property int ancY: Math.ceil(globoH + marco.T * z + 1)
    readonly property real winX: Math.round(px) - ancX
    readonly property real winY: Math.round(py) - ancY
    // caja de la figura respecto al punto de apoyo (px, py)
    readonly property real cajaL: -axE
    readonly property real cajaT: hoja ? -hoja.ay * z : 0
    readonly property var hojaPrev: animPrev ? (hojas[animPrev] ?? null) : null
    readonly property real prevAxE: hojaPrev ? (espejoPrev ? hojaPrev.w - hojaPrev.ax : hojaPrev.ax) * z : 0
    readonly property real prevL: -prevAxE
    readonly property real prevT: hojaPrev ? -hojaPrev.ay * z : 0

    // ── fundido cruzado entre animaciones (~200 ms; pedido de Ovi: sin saltos al cambiar) ──
    property string animPrev: ""
    property int cuadroPrev: 0
    property bool espejoPrev: false
    property real mezcla: 1
    NumberAnimation {
        id: fundido
        target: root
        property: "mezcla"
        from: 0
        to: 1
        duration: 200
        easing.type: Easing.InOutQuad
        onFinished: {
            root.animPrev = "";
            root.prevDX = 0;
        }
    }

    // ── lo que pasa en la PC ──
    readonly property string juego: TsukaConf.juego?.juego ?? "nada"
    readonly property bool stream: !!TsukaConf.stream?.discord
    readonly property bool apagandose: (TsukaConf.gemas.apagado?.v ?? 0) === 2
    readonly property bool pausada: TsukaConf.inactivo || TsukaConf.enTrabajo
    property bool hablando: false           // charla.py: la última respuesta de Nero lleva 2.5 min sin contestar
    property bool hablandoPrueba: false
    // 11-23 (Ovi): si ya vio la respuesta (el Rollo/terminal tuvo el foco después de que llegó), deja de avisar y sigue
    // con lo suyo; nunca vuelve a avisar la misma respuesta (hablaT = hora de la respuesta, de charla.py)
    property real hablaT: 0
    readonly property bool focoTerm: { tic; return /^(rollo|foot|kitty|alacritty|com\.mitchellh\.ghostty|org\.wezfurlong\.wezterm|konsole)$/i.test(Hyprland.activeToplevel?.lastIpcObject?.class ?? ""); }
    property real focoTermFin: 0            // hora (s) en que el foco dejó la terminal la última vez
    onFocoTermChanged: if (!focoTerm) focoTermFin = Date.now() / 1000
    readonly property bool yaLoVio: hablaT > 0 && (focoTerm || focoTermFin >= hablaT)
    readonly property bool hablandoYa: hablando && !yaLoVio || hablandoPrueba
    property string evento: ""              // grimorio: gano | perdio | historial (IPC; dura unos segundos)
    readonly property bool grimorioAbierto: /grimorio/i.test(Hyprland.activeToplevel?.lastIpcObject?.class ?? "")
    // video: ventana de reproductor (o navegador con YouTube/Netflix/… en el título) mientras algún reproductor MPRIS
    // que NO es Cider está sonando. «max» = pantalla completa / maximizada / ocupa >= 80 % del monitor.
    property bool videoPrueba: false        // IPC «video true» (banco: sin reproductor MPRIS)
    readonly property bool mprisVideo: videoPrueba || Mpris.players.values.some(p => p.isPlaying && !/cider/i.test((p.identity ?? "") + " " + (p.dbusName ?? "")))
    property int tic: 0                     // sube con cada evento de ventanas (recalcula lo que depende de lastIpcObject)
    // 11-23 (Ovi: «se sentó a ver el video y a los ½ s se paró y se fue»): la señal parpadea (MPRIS pausa/búfer, anuncios,
    // foco que cambia). «video» ya no es la lectura cruda: entra al instante, pero solo se suelta si NO hay video 45 s
    // (pausa larga) o si la ventana del reproductor ya no está 4 s (se cerró).
    readonly property var video: videoFijo
    property var videoFijo: null
    readonly property var videoCrudo: mprisVideo ? ventanaVideo : null
    onVideoCrudoChanged: {
        if (videoCrudo) {
            // misma ventana: no se reemplaza el objeto (si no, cambiaría la situación por cada evento de ventanas)
            if (!videoFijo || videoFijo.mon !== videoCrudo.mon || videoFijo.max !== videoCrudo.max || Math.abs(videoFijo.x0 - videoCrudo.x0) > 40 || Math.abs(videoFijo.x1 - videoCrudo.x1) > 40)
                videoFijo = videoCrudo;
            sueltaVideo.stop();
        } else if (videoFijo) {
            sueltaVideo.interval = ventanaVideo ? 45000 : 4000;
            sueltaVideo.restart();
        }
    }
    onVentanaVideoChanged: if (!ventanaVideo && videoFijo && sueltaVideo.interval > 4000) {
        sueltaVideo.interval = 4000;
        sueltaVideo.restart();
    }
    Timer {
        id: sueltaVideo
        onTriggered: root.videoFijo = null
    }
    readonly property var ventanaVideo: {
        tic;
        const reps = /^(mpv|vlc|celluloid|io\.github\.celluloid_player\.celluloid|org\.kde\.haruna|haruna|jellyfin.*|com\.github\.iwalton3\.jellyfin-media-player|totem|org\.gnome\.totem|smplayer|stremio.*|com\.stremio\.stremio)$/i;
        const navs = /(brave|firefox|chrom|zen|librewolf|vivaldi|floorp)/i;
        const sitios = /(youtube|netflix|crunchyroll|prime video|disney|twitch|jellyfin|plex|max\b|hbo|animeflv|vimeo)/i;
        let mejor = null;
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject;
            if (!o || !o.mapped || o.hidden || !seVe(t))
                continue;
            const cls = o.class ?? "";
            if (!(reps.test(cls) || navs.test(cls) && sitios.test(o.title ?? t.title ?? "")))
                continue;
            const m = monDePunto(o.at[0] + o.size[0] / 2, o.at[1] + o.size[1] / 2);
            if (!m)
                continue;
            const area = (o.size[0] * o.size[1]) / (m.width * m.height);
            const v = { mon: m.name, max: (o.fullscreen ?? 0) > 0 || area >= 0.8, x0: o.at[0] - m.x, x1: o.at[0] + o.size[0] - m.x, y0: o.at[1] - m.y, y1: o.at[1] + o.size[1] - m.y, foco: t.activated };
            if (!mejor || v.foco)
                mejor = v;
        }
        return mejor;
    }
    function seVe(t: var): bool {
        const ws = t.workspace;
        if (!ws)
            return false;
        for (const m of Hyprland.monitors.values) {
            if (m.activeWorkspace?.id === ws.id || (m.lastIpcObject?.specialWorkspace?.name ?? "") === ws.name && ws.name)
                return true;
        }
        return false;
    }
    function monDePunto(x: real, y: real): var {
        return pantallas.find(s => x >= s.x && x < s.x + s.width && y >= s.y && y < s.y + s.height) ?? null;
    }
    // el otro monitor más grande que no tenga pantalla completa (para irse a ver la película desde ahí)
    function otroMonitor(menos: string): var {
        const c = pantallas.filter(s => s.name !== menos && !ocupado(s.name)).sort((a, b) => b.width * b.height - a.width * a.height);
        return c[0] ?? null;
    }

    // qué le toca hacer (de más a menos importante)
    readonly property string situacion: {
        if (!encendida || escondida || TsukaConf.bloqueada || !listo || juego === "completa")
            return "oculta";
        if (video && video.max)
            return otroMonitor(video.mon) ? "pelicula" : "oculta";
        if (!otroMonitor("") && ocupado(mon))
            return "oculta";
        if (stream)
            return "enojada";
        if (juego === "cliente" || juego === "ventana")
            return "chismosa";
        if (hablandoYa)
            return "hablando";
        if (apagandose)
            return "despedida";
        // 11-23 (Ovi): la laptop cuando trabaja Nero; si solo trabajan neritos/Lyra (subagentes vivos, la misma señal que
        // la barra TYBW), solo mientras Ovi no está (inactivo); con él presente, lo normal
        if (TsukaConf.inactivo && !TsukaConf.enTrabajo && TybwObra.vivas > 0)
            return "trabaja";
        if (pausada || TsukaConf.estado === "duerme")
            return "duerme";
        if (TsukaConf.estado === "trabaja")
            return "trabaja";
        if (evento)
            return evento;
        if (grimorioAbierto)
            return "historial";
        if (video)
            return "viendo";
        if (NeroRecargada.suena)
            return "musica";
        return "libre";
    }
    readonly property bool seMuestra: situacion !== "oculta" && !!scr && !cambiandose
    property real ultimaSituacion: Date.now()
    onSituacionChanged: {
        ultimaSituacion = Date.now();
        log(`situación ${situacion}`);
        if (situacion !== "musica")
            audifonosListo = false;
        aplica();
    }
    onSeMuestraChanged: {
        if (!seMuestra && accion === "arrastre")
            suelta(px, py);
        // se escondió / salió de pantalla: al volver puede traer otra ropa
        if (!seMuestra && !cambiandose && accion !== "trans")
            if (ropaLibre())
                cambiaVestuario(sorteaVestuario(false), false);
    }

    // ═══════════ acciones ═══════════
    // ═══ transiciones (pedido de Ovi): levantarse/sentarse (clips «levanta-<pose>», al revés = sentarse) y voltear
    // perfil↔frente («voltea», al revés = de frente a perfil). pon() arma la ruta paso a paso desde la clase actual. ═══
    readonly property var perfiles: ["camina", "paseo", "saltitos", "prisa", "puntitas", "tropieza", "tropieza-perfil"]
    function clase(n: string): string {
        const b = base(n);
        if (perfiles.includes(b))
            return "perfil";
        if (cual("levanta-" + b))
            return "sent:" + b;
        return "pie";
    }
    property var meta: null                 // {n, a, vuelta}: a dónde va cuando terminen las transiciones
    property string claseFin: ""            // clase en la que dejó a Nero la última transición
    property bool reves: false
    function claseActual(): string {
        return claseFin || clase(anim);
    }
    function pon(n: string, a: string): void {
        const nuevo = cual(n) || cual("parada") || "parada";
        const brusco = ["arrastre", "cae", "salta"].includes(a) || ["arrastre", "cae", "salta"].includes(accion);
        if (brusco || !seMuestra || !hoja) {
            meta = null;
            claseFin = "";
            ponYa(nuevo, a);
            return;
        }
        meta = { n: nuevo, a: a, vuelta: false };
        // 11-24 QA (traza casual: camina#6 → voltea con los pies separados = brinco de ~10 px): caminando, deja de caminar
        // en el próximo cuadro de pies juntos (≤ medio paso), como al pararse
        if (accion === "camina" && a !== "camina" && hoja?.juntos?.length && !hoja.juntos.includes(cuadro)) {
            esperaJuntos = true;
            tEspera = ahora() + 900;
            return;
        }
        if (accion !== "trans")
            siguePaso();
    }
    property bool esperaJuntos: false
    property real tEspera: 0
    // media vuelta (orillas y cambios de dirección caminando). 11-23: clip «media-vuelta» (perfil pies juntos → el mismo en
    // espejo, gira en su lugar con la capa larga); sin él: perfil → frente («voltea») → (espejo) perfil
    function mediaVuelta(): void {
        if (esperaJuntos) {
            // iba a dejar de caminar (pon): ya no da la vuelta, pasa a lo que sigue desde aquí
            esperaJuntos = false;
            siguePaso();
            return;
        }
        if (accion === "camina" && clase(anim) === "perfil" && cual("media-vuelta")) {
            meta = { n: anim, a: "camina", vuelta: false };
            reves = false;
            ponYa("media-vuelta", "trans");
            const h = hojas[cual("media-vuelta")];
            finAccion += h ? h.n / h.fps * 1000 : 4000;
            return;
        }
        if (!cual("voltea") || accion !== "camina") {
            // 11-23 (Ovi: «no se le ve girar, solo cambia de lado»): sin clip de vuelta (ropa corta) ya no se voltea en
            // espejo de golpe: se para de frente un momento (fundido a su parada) y arranca hacia el otro lado (fundido)
            if (accion === "camina" && clase(anim) === "perfil" && seMuestra && cual("parada")) {
                giroSig = anim;
                ponYa(cual("parada"), "gira");
                giro.restart();
                return;
            }
            cambiaDir(-dir);
            return;
        }
        meta = { n: anim, a: "camina", vuelta: true };
        const fa = finAccion;
        siguePaso();
        finAccion = fa + 4000;
    }
    property string giroSig: ""
    Timer {
        id: giro
        interval: 420
        onTriggered: {
            if (root.accion !== "gira")
                return;
            root.dir = -root.dir;
            const fa = root.finAccion;
            root.ponYa(root.giroSig || root.caminatas[0] || "parada", "camina");
            root.ritmoA(0.6, 1, 600, Easing.InOutQuad);
            root.finAccion = Math.max(fa, root.ahora() + 2000);
        }
    }
    // ═══ 11-23 (Ovi: «a veces da la vuelta sin animación, solo se voltea»): NINGÚN cambio de dirección es un espejo de
    // golpe. De frente (mira «frente») o escondida: directo. Caminando de perfil: media vuelta. En una transición: se
    // guarda (dirPend) y se aplica cuando pase por «de frente» (siguePaso) o al terminar. En una pose de perfil (viendo,
    // chismosa…): fundido de 300 ms de la pose a su espejo. ═══
    property int dirPend: 0
    function cambiaDir(nd: int): void {
        if (nd === dir) {
            dirPend = 0;
            return;
        }
        const h = hoja;
        if (!seMuestra || !h || h.mira === "frente" || ["arrastre", "cae", "salta"].includes(accion)) {
            dir = nd;
            dirPend = 0;
            return;
        }
        if (accion === "camina" && clase(anim) === "perfil" && (cual("media-vuelta") || cual("voltea") || cual("parada"))) {
            mediaVuelta();
            return;
        }
        if (accion === "trans" || accion === "gira") {
            dirPend = nd;
            return;
        }
        animPrev = anim;
        cuadroPrev = cuadro;
        espejoPrev = espejo;
        fundido.duration = 300;
        fundido.restart();
        dir = nd;
        trz("giroFundido");
    }
    property var espejoFijo: null           // cómo se veía la hoja que se va (el fundido sale de ahí, no de su espejo)
    function aplicaDirPend(): void {
        if (dirPend && dirPend !== dir) {
            espejoFijo = espejo;
            dir = dirPend;
            trz("giroPend");
        }
        dirPend = 0;
    }
    function siguePaso(): void {
        const m = meta;
        if (!m)
            return;
        if (dirPend && (hoja?.mira === "frente" || claseActual() === "pie"))
            aplicaDirPend();     // de frente o sentada: el espejo no se nota (la hoja que sigue ya entra hacia allá)
        const c = claseActual(), cn = clase(m.n);
        let t = "", rv = false;
        if (c.startsWith("sent:") && c !== cn)
            t = "levanta-" + c.slice(5);
        else if (c === "perfil" && (cn !== "perfil" || m.vuelta))
            t = "voltea";
        else if (c === "pie" && m.vuelta) {
            dir = -dir;
            m.vuelta = false;
            t = "voltea";
            rv = true;
        } else if (c === "pie" && cn === "perfil") {
            t = "voltea";
            rv = true;
        } else if (c === "pie" && cn.startsWith("sent:")) {
            t = "levanta-" + cn.slice(5);
            rv = true;
        }
        if (t && !cual(t)) {
            // falta el clip: se salta ese paso (como antes: cambio directo con fundido)
            claseFin = t === "voltea" ? (rv ? "perfil" : "pie") : (rv ? "sent:" + t.slice(8) : "pie");
            siguePaso();
            return;
        }
        if (!t) {
            meta = null;
            claseFin = "";
            const deTrans = accion === "trans" && base(anim) !== "media-vuelta";
            if (dirPend && dirPend !== dir && claseActual() === "perfil" && clase(m.n) === "perfil" && m.a === "camina") {
                // sigue de perfil pero hacia el otro lado: camina y da la media vuelta completa
                dirPend = 0;
                ponYa(m.n, m.a);
                mediaVuelta();
                return;
            }
            if (dirPend)
                aplicaDirPend();
            // 11-23 (Ovi: «de parada a correr no se ve natural»): no arranca corriendo: camina un paso (acelerando) y en un
            // cuadro de pies juntos pasa a la carrera con el ritmo de la caminata, que sube hasta el suyo
            if (m.a === "camina" && deTrans && base(m.n) === "prisa" && cual("camina")) {
                ponYa(cual("camina"), "camina");
                aCorrer = m.n;
                tCorrer = ahora() + 800;
                ritmoA(0.55, 1.15, 900, Easing.InQuad);
                if (finAccion < ahora() + 2000)
                    finAccion = ahora() + azar(4000, 8000);
                return;
            }
            ponYa(m.n, m.a);
            if (m.a === "camina" && finAccion < ahora())
                finAccion = ahora() + azar(4000, 10000);
            // arranca despacio (11-23): el ritmo sube de 0.55 a 1 en los primeros pasos (no tras la media vuelta: ya iba)
            if (m.a === "camina" && deTrans && !m.sinArranque)
                ritmoA(0.55, 1, 750, Easing.InOutQuad);
            return;
        }
        reves = rv;
        ponYa(t, "trans");
    }
    function finTrans(): void {
        const t = base(anim) === "voltea-izq" ? "voltea" : base(anim);   // 11-26: la vuelta propia a la izquierda = voltea
        if (anim.startsWith("entra-closet-")) {
            // ya está detrás del biombo: sale con la otra ropa (closet-<nueva>, cuadro 0 = el mismo biombo solo)
            if (!ropaNueva) {
                ponYa("parada", "quieta");
                return;
            }
            vestuario = ropaNueva;
            ropaNueva = "";
            reves = false;
            ponYa("closet-" + vestuario, "trans");
            return;
        }
        if (anim.startsWith("closet-")) {   // (base() de «closet-vestido» = «closet»)
            finCloset();
            return;
        }
        if (t === "media-vuelta") {
            // terminó mirando al otro lado: el último cuadro = el primero en espejo (piesX = ax: no se mueven los pies)
            const ev = espejo;
            dir = -dir;
            claseFin = "perfil";
            if (!meta)
                meta = { n: caminatas[0] ?? "parada", a: "camina", vuelta: false };
            siguePaso();
            espejoPrev = ev;    // el fundido sale del giro tal como se veía
            return;
        }
        claseFin = t === "voltea" ? (reves ? "perfil" : "pie") : (reves ? "sent:" + t.slice(8) : "pie");
        if (!meta)
            meta = { n: claseFin === "perfil" ? (caminatas[0] ?? "parada") : claseFin.startsWith("sent:") ? claseFin.slice(5) : "parada", a: claseFin === "perfil" ? "camina" : "quieta", vuelta: false };
        siguePaso();
    }
    // ═══ clóset (11-23, pedido de Ovi): cambiarse a la vista detrás de un biombo. Hoja «closet-<ropa>» = el biombo solo →
    // sale de detrás con esa ropa y queda parada junto a él (vest «ambos»). Al revés = se mete. Se cambia: closet-<actual>
    // al revés, closet-<nueva> al derecho y fundido a su parada (el biombo se desvanece). Solo en el piso y ya parada. ═══
    property string ropaNueva: ""
    property string closetPend: ""        // IPC: cambiarse en el clóset en cuanto se pueda
    function puedeCloset(v: string): bool {
        return v !== vestuario && hayRopa(v) && !!hojas["closet-" + v] && !!hojas["closet-" + vestuario];
    }
    function closet(v: string): bool {
        if (!v) {
            const ops = ropas.filter(r => puedeCloset(r));
            v = ops.length ? ops[Math.floor(Math.random() * ops.length)] : "";
        }
        if (!v || !puedeCloset(v) || sobre || !seMuestra || closetFase !== "" || ["trans", "cae", "salta", "arrastre", "una"].includes(accion))
            return false;
        decide.stop();
        log(`clóset: ${vestuario} → ${v}`);
        ropaNueva = v;
        meta = null;
        claseFin = "";
        // 11-26 clóset v2 (Ovi): se mete caminando DETRÁS del biombo (el biombo la tapa) y sale caminando con la otra ropa.
        // tsuka.json «neroSueltaCloset»: "v1" (o NERO_CLOSET_V1=1) = el de antes (clips entra-closet / fundido)
        if (closetV2 && closetCamina(v))
            return true;
        // 11-23 (Ovi: «se mete DE ESPALDAS»: era el clip de salir al revés): aparece el biombo a un lado (fundido), camina
        // hacia él y se mete detrás (fundido debajo del biombo); luego sale con la otra ropa (closet-<nueva> al derecho).
        // Con clip propio «entra-closet-<ropa actual>» (11-23): el biombo aparece a su izquierda (fundido), ella se mete detrás
        // con el clip y sale con la otra ropa. Sin el clip (aún no generado): camina hacia el biombo y se mete con fundido.
        const hb = hojas["closet-" + v];
        const he = hojas["entra-closet-" + vestuario];
        if (he && hb && px + (hb.biombo?.[0] ?? -75) * z > izq + 10 && px + 35 * z < der - 10) {
            biomboHoja = "closet-" + v;
            // donde quedará el ancla del clip al empalmar sus pies con los de ella (el biombo de afuera, en ese mismo lugar)
            biomboX = px - ((he.piesX?.[0] ?? he.ax) - he.ax) * z;
            biomboY = py;
            aBiombo.stop();
            aBiombo.from = 0;
            aBiombo.to = 1;
            aBiombo.start();
            entraClip.restart();
            return true;
        }
        const bc = (hb?.biombo ? (hb.biombo[0] + hb.biombo[1]) / 2 : -58) * z;   // centro del biombo respecto a sus pies al salir
        const lejos = 75 * z;
        const cabe = x => x + (hb ? (bc / z - (hb.ax - 2)) * z : -80 * z) > izq + 10 && x + 35 * z < der - 10;
        let pxB = px + lejos - bc;                 // biombo a su derecha
        if (Math.random() < 0.5 || !cabe(pxB))
            pxB = cabe(px - lejos - bc) ? px - lejos - bc : pxB;
        biomboHoja = "closet-" + v;
        biomboX = pxB;
        biomboY = py;
        aBiombo.stop();
        aBiombo.from = 0;
        aBiombo.to = 1;
        aBiombo.start();
        irA(pxB + bc, () => root.entraCloset());
        return true;
    }
    // ir caminando hasta x (en el piso o la orilla donde está) y luego «fin»
    function irA(x: real, fin: var): void {
        decide.stop();
        metaVentana = null;
        alLlegar = fin;
        metaX = x;
        const n = caminatas.find(c => base(c) === "camina") ?? caminatas[0] ?? "parada";
        voltearA(x > px ? 1 : -1, n);
        finAccion = ahora() + 60000;
    }
    Timer {
        id: entraClip
        interval: 320
        onTriggered: {
            if (!root.ropaNueva)
                return;
            root.reves = false;
            root.ponYa("entra-closet-" + root.vestuario, "trans");   // (empalma sus pies; el biombo de afuera ya está ahí)
            quitaBiombo.restart();
        }
    }
    function entraCloset(): void {
        if (!ropaNueva) {
            quieta("parada", 2000);
            return;
        }
        const pxViejo = px;
        vestuario = ropaNueva;
        ropaNueva = "";
        reves = false;
        ponYa("closet-" + vestuario, "trans");
        px = biomboX;
        prevDX = pxViejo - px;        // la que se va (caminando) se queda donde estaba mientras se desvanece
        quitaBiombo.restart();        // el biombo de la hoja ya está en el cuadro 0 (mismo lugar): se quita el de afuera
    }
    // ═══ clóset v2 (11-26, pedido de Ovi: «que se meta detrás del biombo de verdad», sin clips de Veo) ═══
    // El biombo (cuadro 0 de closet-<ropa>, ventanita aparte) aparece a su IZQUIERDA; ella camina hacia él con su caminata
    // normal y la figura se dibuja con una máscara invertida = la silueta del biombo rellena hasta el piso («tapa»,
    // biombo-tapa@Nx.png de hacer-biombo-tapa.py): el biombo la tapa donde se traslapan y entre las patas tampoco se le ven
    // los pies. Cuando toda la figura quedó dentro (biombo-tapa.json «ext» = cuánto sale cada cuadro a cada lado), se cambia
    // de ropa ahí atrás (de frente, quieta 1.4–2.2 s) y sale caminando a la derecha con la ropa nueva; ya afuera se para
    // (cuadro de pies juntos, como siempre), y el biombo se desvanece. Fases: entra → oculta → sale → fin.
    readonly property bool closetV2: conf.neroSueltaCloset !== "v1" && Quickshell.env("NERO_CLOSET_V1") !== "1" && !!tapa?.tapa
    property var tapa: null
    FileView {
        path: root.dirAssets + "/biombo-tapa.json"
        printErrors: false
        onLoaded: {
            try {
                root.tapa = JSON.parse(text()) || null;
            } catch (e) {
                root.tapa = null;
            }
        }
    }
    property string closetFase: ""
    property bool biomboV2: false          // el biombo que se ve es el de v2 (limpio) hasta que se quita
    // el biombo LIMPIO (biombo-solo@Nx.webp: el cuadro 0 de closet-<ropa> trae horneados los pies asomando) como hoja de 1 cuadro
    readonly property var biomboSolo: tapa?.tapa ? { w: tapa.tapa.w, h: tapa.tapa.h, ax: tapa.tapa.ax, ay: tapa.tapa.ay, cols: 1, n: 1 } : null
    readonly property bool tapando: closetFase !== "" && biomboHoja !== "" && !!tapa?.tapa && !grande
    function bx0(): real {
        return biomboX + tapa.tapa.b0 * z;
    }
    function bx1(): real {
        return biomboX + tapa.tapa.b1 * z;
    }
    // cuánto sale la figura a [izquierda, derecha] de su ancla (px a @1x), ya con el espejo; null si no se sabe
    function extDe(n: string, c: int, esp: bool): var {
        const e = tapa?.ext?.[n]?.[c];
        return e ? (esp ? [e[1], e[0]] : e) : null;
    }
    function extMax(n: string, lado: int): real {
        const ee = tapa?.ext?.[n];
        return ee ? Math.max(...ee.map(e => e[lado])) : 35;
    }
    function ocultaEn(x: real): bool {
        const e = extDe(anim, cuadro, espejo);
        return !!e && x - e[0] * z >= bx0() + 0.5 && x + e[1] * z <= bx1() - 0.5;
    }
    function closetCamina(v: string): bool {
        const T = tapa?.tapa, n = caminatas.find(c => base(c) === "camina") ?? caminatas[0];
        if (!T || !n || !hojas["closet-" + v])
            return false;
        const ancho = (T.b1 - T.b0) * z, sep = 48 * z;   // sep: de sus pies a la orilla del biombo
        // biombo a su izquierda (se mete caminando a la izq, sale a la der); 11-26 (Ovi: el ir y venir se veía raro) si ahí no
        // cabe, ESPEJO: el biombo a su derecha, se mete caminando a la der y sale por la orilla izquierda caminando a la izq
        const lado = px - sep - ancho >= izq + 10 * z ? -1 : px + sep + ancho <= der - 10 * z ? 1 : 0;
        if (lado === 0) {
            // no cabe de ningún lado: primero camina a la derecha lo que haga falta (y de ahí, se mete)
            const x2 = izq + 14 * z + ancho + sep;
            if (x2 > der - 50 * z)
                return false;
            closetFase = "va";
            irA(x2, () => {
                root.closetFase = "";
                if (!root.closetCamina(v)) {
                    root.ropaNueva = "";
                    root.quieta("parada", 2000);
                }
            });
            return true;
        }
        closetLado = lado;
        log(`clóset v2: biombo a la ${lado < 0 ? "izquierda" : "derecha"} (${Math.round(px + lado * sep)})`);
        biomboHoja = "closet-" + v;
        biomboV2 = true;
        biomboX = lado < 0 ? px - sep - T.b1 * z : px + sep - T.b0 * z;
        biomboY = py;
        quitaBiombo.stop();
        closetDesvanece.stop();
        aBiombo.stop();
        aBiombo.from = 0;
        aBiombo.to = 1;
        aBiombo.start();
        closetFase = "entra";
        // camina hasta el centro del biombo; normalmente queda oculta antes (tictac → ocultaEn) y ahí se cambia
        irA((bx0() + bx1()) / 2, () => root.closetOculta());
        return true;
    }
    property int closetLado: -1             // -1 = biombo a su izquierda (sale a la der); 1 = a su derecha (sale a la izq)
    function closetOculta(): void {
        if (closetFase !== "entra")
            return;
        closetFase = "oculta";
        metaX = -1;
        alLlegar = null;
        const px0 = px;
        vestuario = ropaNueva;
        ropaNueva = "";
        // de frente, en medio del biombo (toda adentro: el cambio de ropa no se ve)
        ponYa(cual("parada") || "parada", "quieta");
        reposa = false;
        const e = extDe(anim, cuadro, espejo) ?? [26, 26];
        px = (bx0() + e[0] * z + bx1() - e[1] * z) / 2;
        prevDX = px0 - px;     // (si había un cachito afuera, se desvanece donde estaba)
        decide.stop();
        closetPausa.interval = azar(1400, 2200);
        closetPausa.restart();
        trz("closet-oculta");
    }
    // vigía: ninguna fase dura más de 30 s (si algo la dejó a medias, sin esto se quedaría parada para siempre: aplica/elige
    // esperan a que termine el clóset)
    onClosetFaseChanged: closetFase ? closetVigia.restart() : closetVigia.stop()
    Timer {
        id: closetVigia
        interval: 30000
        onTriggered: {
            root.log(`clóset v2: vigía (fase «${root.closetFase}» atorada)`);
            root.closetLimpia();
            root.metaX = -1;
            root.alLlegar = null;
            root.quieta("parada", 2000);
        }
    }
    Timer {
        id: closetPausa
        onTriggered: root.closetSale()
    }
    function closetSale(): void {
        if (closetFase !== "oculta")
            return;
        closetFase = "sale";
        const n = caminatas.find(c => base(c) === "camina") ?? caminatas[0] ?? "parada";
        metaX = -1;
        alLlegar = null;
        metaVentana = null;
        orilla = "";
        dir = -closetLado;
        ponYa(n, "camina");
        // (atrás del biombo: sin fundido, y empieza toda adentro, lo más cerca posible de la orilla por donde sale)
        fundido.stop();
        animPrev = "";
        mezcla = 1;
        const e = extDe(anim, cuadro, espejo) ?? [30, 30];
        px = dir > 0 ? Math.max(bx0() + e[0] * z + 1, bx1() - e[1] * z - 3 * z) : Math.min(bx1() - e[1] * z - 1, bx0() + e[0] * z + 3 * z);
        finAccion = ahora() + 60000;
        ritmoA(0.55, 1, 750, Easing.InOutQuad);
        trz("closet-sale");
    }
    // ya afuera: se para (en un cuadro de pies juntos) y el biombo se va
    function closetAfuera(): void {
        const fuera = dir > 0 ? px - extMax(anim, espejo ? 1 : 0) * z > bx1() + 10 * z : px + extMax(anim, espejo ? 0 : 1) * z < bx0() - 10 * z;
        if (closetFase === "sale" && fuera) {
            closetFase = "fin";
            finAccion = ahora();
            parar = true;
        }
    }
    function closetCierra(): void {
        closetFase = "";
        closetDesvanece.restart();
        trz("closet-fin");
        if (situacion !== "libre")
            aplica();
    }
    // interrumpido (la agarraste, se cayó…): sin biombo ni tapa; si aún no se cambiaba, sigue con su ropa
    function closetLimpia(): void {
        if (closetFase === "")
            return;
        log(`clóset v2 interrumpido en «${closetFase}»`);
        closetFase = "";
        ropaNueva = "";
        closetPausa.stop();
        closetDesvanece.stop();
        biomboHoja = "";
        biomboV2 = false;
        biomboOp = 0;
    }
    Timer {
        id: closetDesvanece
        interval: 700
        onTriggered: {
            aBiombo.stop();
            aBiombo.from = root.biomboOp;
            aBiombo.to = 0;
            aBiombo.start();
            quitaBiombo.restart();
        }
    }
    // biombo «de afuera» (ventanita aparte) mientras camina hacia él
    property string biomboHoja: ""
    property real biomboX: -1
    property real biomboY: 0
    property real biomboOp: 0
    property real prevDX: 0
    NumberAnimation {
        id: aBiombo
        target: root
        property: "biomboOp"
        duration: 300
        easing.type: Easing.InOutQuad
    }
    Timer {
        id: quitaBiombo
        interval: 320
        onTriggered: {
            root.biomboHoja = "";
            root.biomboV2 = false;
            root.biomboOp = 0;
        }
    }
    function finCloset(): void {
        if (reves && ropaNueva) {
            // ya está detrás del biombo: sale con la otra ropa
            vestuario = ropaNueva;
            ropaNueva = "";
            reves = false;
            ponYa("closet-" + vestuario, "trans");
            return;
        }
        ropaNueva = "";
        claseFin = "pie";
        if (meta) {
            siguePaso();
            return;
        }
        claseFin = "";
        ponYa("parada", "quieta");
        if (situacion === "libre")
            programa(azar(3000, 8000));
        else
            aplica();
    }
    property bool audifonosListo: false     // ya se acomodó los audífonos en esta racha de música

    // 11-26 (Ovi, GIF del clóset con el suéter: «se para, vuelve a caminar y luego se voltea»): voltea-casual trae 0–8 parada
    // de perfil + 9–18 un paso EN SU LUGAR antes de girar (19 = pies juntos otra vez, de perfil). Se usa desde el 19 (y al
    // revés termina en el 19): de caminar a de frente en un solo movimiento. Con la hoja rehecha sin ese tramo, quitarla de aquí.
    readonly property var inicioTrans: ({ "voltea-casual": 19 })
    function transIni(n: string): int {
        const i = inicioTrans[n] ?? 0;
        return i < (hojas[n]?.n ?? 0) ? i : 0;
    }
    function ponYa(n: string, a: string): void {
        let nuevo = cual(n) || cual("parada") || "parada";
        // 11-26 (Ovi: la vuelta del suéter a la izquierda salía del ESPEJO de voltea-casual y la coleta cambiaba de lado):
        // si la ropa trae vuelta PROPIA hacia la izquierda («voltea-izq-<ropa>», mira izq) y va hacia la izquierda, se usa
        // esa sin espejo; hacia la derecha sigue la de siempre. Sin la hoja, nada cambia.
        if (base(nuevo) === "voltea" && dir < 0 && cual("voltea-izq"))
            nuevo = cual("voltea-izq");
        const viejo = anim;
        // fundido salvo cuando EMPIEZA la física (agarrarla, caer, brincar: el punto de apoyo cambia de sentido) o no cambia
        // la hoja. 11-23 (Ovi: «ningún cambio de pose puede ser un corte»): al aterrizar ya hay fundido (antes era corte).
        const brusco = ["arrastre", "cae", "salta"].includes(a) || ["arrastre", "salta"].includes(accion) || accion === "cae" && a === "cae";
        if (a !== "camina" && a !== "trans" && alLlegar) {
            // se interrumpió el camino (situación, arrastre…): ya no va
            alLlegar = null;
            metaX = -1;
            closetLimpia();
            if (ropaNueva && biomboHoja) {
                ropaNueva = "";
                biomboHoja = "";
                biomboOp = 0;
            }
        }
        // clóset v2 interrumpido por otra cosa (IPC, situación, caída…): se quita el biombo (las fases ponen lo suyo antes)
        if (["va", "entra", "sale"].includes(closetFase) && !["camina", "trans", "gira"].includes(a))
            closetLimpia();
        prevDX = 0;
        esperaJuntos = false;
        // las caminatas arrancan en un cuadro de pies juntos (el más parecido a estar parada)
        const h = hojas[nuevo], hv = hoja, cv = cuadro, ev = espejo;
        // 11-24 QA: de una caminata (o una vuelta) a otra caminata (camina ↔ prisa) el cuadro de llegada es el de pies juntos que empalma mejor
        // (ver empalmeCam); al azar, prisa#9 (zancada abierta) dejaba el cuerpo ~25 px atrás de donde iba
        const nc = a === "trans" ? (reves ? (h?.n ?? 1) - 1 : transIni(nuevo)) : a === "camina" && h?.juntos?.length ? ((accion === "camina" || accion === "trans") && hv?.piesX && nuevo !== anim ? empalmeCam(hv, cv, h).c : h.juntos[Math.floor(Math.random() * h.juntos.length)]) : 0;
        // 11-26 (Ovi vio la caída en el banco: al aterrizar, DOS Neros ~6 cuadros = la colgada desvaneciéndose y la sentada casi
        // un cuerpo a la derecha): de la colgada («cae») a lo que sigue (aterriza / parada) es CORTE, como un golpe al caer, con
        // el CUERPO de la nueva (cuerpoX, medir-cuerpo.py; si no, sus pies) donde estaba el cuerpo de la colgada
        const desdeCae = base(viejo) === "cae" && base(nuevo) !== "cae";
        if (nuevo !== anim && !brusco && !desdeCae && seMuestra && hoja) {
            // fundido más largo cuando la figura cambia mucho de alto (de rodillas → de pie, sentada → parada sin clip):
            // así se lee como un movimiento y no como un corte
            const a0 = hoja.altos?.[cuadro], a1 = h?.altos?.[nc];
            fundido.duration = a0 && a1 && Math.abs(a1 / a0 - 1) > 0.06 ? 480 : 220;
            animPrev = anim;
            cuadroPrev = cuadro;
            espejoPrev = espejoFijo ?? espejo;
            fundido.restart();
        } else if (brusco || desdeCae) {
            if (brusco)
                closetLimpia();
            fundido.stop();
            animPrev = "";
            mezcla = 1;
        }
        // empalme de los pies: el centro de los pies de este cuadro (piesX) queda donde estaba el del cuadro anterior
        const pies = (hh, c, esp) => hh ? ((hh.piesX?.[c] ?? hh.ax) - hh.ax) * z * (esp ? -1 : 1) : 0;
        // 11-26 (banco, colgada con suéter): colgada («cae») patalea → su piesX va y viene con la patada (cae-casual 10–51 px
        // contra ax 26): de «cae» se sale por el cuerpo (cuerpoX; sin él, ax), nunca por los pies
        const cuerpo = (hh, c, esp, sinPies) => hh ? ((hh.cuerpoX?.[c] ?? (sinPies ? hh.ax : hh.piesX?.[c] ?? hh.ax)) - hh.ax) * z * (esp ? -1 : 1) : 0;
        const antes = brusco ? 0 : desdeCae ? cuerpo(hv, cv, espejoFijo ?? ev, true) : pies(hv, cv, espejoFijo ?? ev);
        espejoFijo = null;
        anim = nuevo;
        accion = a;
        cuadro = nc;
        // de biombo a biombo (entra-closet → closet-<nueva>): mismo encuadre, se empalma el biombo, no los pies
        const biombo = viejo.startsWith("entra-closet-") && nuevo.startsWith("closet-");
        if (!brusco && !biombo)
            px += antes - (desdeCae ? cuerpo(h, nc, espejo, false) : pies(h, nc, espejo));
        parar = false;
        reposa = false;
        sentido = 1;
        if (a !== "camina")
            orilla = "";
        if (a !== "camina") {
            aRitmo.stop();
            ritmo = 1;
            aCorrer = "";
        }
        trz("pon");
    }
    onDirChanged: trz("dir")
    // ── ritmo (11-23, Ovi: «frena muy en seco»): multiplica los fps de la caminata. Los pasos por cuadro son los mismos
    // (el pie apoyado no patina), así que la velocidad sube y baja con el ritmo: arranca despacio, frena despacio. ──
    property real ritmo: 1
    NumberAnimation {
        id: aRitmo
        target: root
        property: "ritmo"
    }
    function ritmoA(desde: real, hasta: real, ms: int, curva: int): void {
        aRitmo.stop();
        aRitmo.from = desde;
        aRitmo.to = hasta;
        aRitmo.duration = ms;
        aRitmo.easing.type = curva;
        aRitmo.start();
    }
    property bool frenando: false
    property string aCorrer: ""             // arrancando: camina primero y luego esta carrera
    property real tCorrer: 0
    readonly property var activas: ["dj", "escucha", "trabaja", "viendo", "pelicula", "chismosa", "hablando", "enojada", "historial"]
    property int sentido: 1                 // pingpong: 1 = adelante, -1 = de regreso
    property bool parar: false              // terminó la caminata: sigue hasta un cuadro de pies juntos y ahí se detiene
    // quieta o en una pose larga: un ciclo de la animación y luego se queda en el primer cuadro (= el último, el video es
    // bucle) unos segundos sin pintar nada; así quieta cuesta ~0 (meta de Ovi) y no se ve congelada
    property bool reposa: false
    Timer {
        id: reposo
        repeat: false
        running: root.reposa
        interval: 8000
        onTriggered: root.reposa = false
    }
    function ahora(): real {
        return Date.now();
    }
    function azar(a: real, b: real): real {
        return a + Math.random() * (b - a);
    }

    // situación nueva: si está en el aire o la tienes agarrada, espera a que aterrice
    function aplica(): void {
        if (!listo || mon === "" || ["cae", "salta", "arrastre"].includes(accion) || closetFase !== "")
            return;     // (clóset v2: al terminar, closetCierra() vuelve a llamar a aplica)
        const s = situacion;
        if (s === "oculta")
            return;
        if (ocupado(mon) || !scr) {
            const o = otroMonitor(mon);
            if (o)
                mudarse(o.name, -1, s === "pelicula" ? -1 : 0);
        }
        // 11-23: empieza la música → primero se acomoda los audífonos (capa larga; una vez por racha de música)
        if (s === "musica" && !audifonosListo && cual("audifonos") && accion !== "una") {
            audifonosListo = true;
            decide.stop();
            una("audifonos", "", 0);
            return;
        }
        if (s === "libre") {
            if (accion === "pose" || accion === "quieta" && anim !== cual("parada"))
                pon("parada", "quieta");
            if (accion !== "camina" && accion !== "una")
                programa(azar(1500, 4000));
            return;
        }
        if (s === "pelicula") {
            pelicula();
            return;
        }
        if (s === "viendo") {
            // junto a la ventana del video, en el piso, mirando hacia ella; nunca encima: si no cabe, al otro monitor
            const v = video;
            if (v.mon !== mon)
                mudarse(v.mon, -1, 0);
            const m = 70 * z;
            const izqLibre = v.x0 - m > izq + 30, derLibre = v.x1 + m < der - 30;
            if (!izqLibre && !derLibre) {
                pelicula();
                return;
            }
            const xv = izqLibre ? v.x0 - m : v.x1 + m, dv = izqLibre ? 1 : -1;
            necesita("viendo");
            // 11-23 (Ovi: «teletransportes»): si está sobre una ventana, primero se baja (11-24: caminando a la orilla del
            // lado del video) y desde el piso camina
            if (sobre && seMuestra && !["cae", "salta", "arrastre"].includes(accion)) {
                bajarse(xv, 0);
                return;
            }
            // 11-23 (Ovi: «teletransportes»): si ya está en el piso de ese monitor, camina hasta allá en vez de aparecer
            if (!sobre && seMuestra && Math.abs(px - xv) > 20 * z && !["cae", "salta", "arrastre"].includes(accion)) {
                irA(xv, () => {
                    root.dirPend = dv;   // mira hacia el video al sentarse (pasa por «de frente»: sin espejo de golpe)
                    root.pon("viendo", "pose");
                });
                return;
            }
            const cerca = !sobre && Math.abs(px - xv) <= 20 * z;
            px = xv;
            py = piso;
            sobre = "";
            if (cerca)
                dirPend = dv;     // ya estaba ahí: gira al pasar por «de frente», antes de sentarse (nunca espejo en caliente)
            else
                dir = dv;         // (aparece en otro lugar: no hay giro que ver)
            pon("viendo", "pose");
            return;
        }
        const poses = { enojada: "enojada", chismosa: "chismosa", hablando: "hablando", despedida: "despedida", duerme: "duerme", trabaja: "trabaja", historial: "historial", gano: "gano", perdio: "perdio", musica: tiene("dj") && Math.random() < 0.5 ? "dj" : "escucha" };
        decide.stop();
        necesita(poses[s] ?? "parada");
        pon(poses[s] ?? "parada", "pose");
        if (anim === cual("parada") && s !== "duerme")
            pon("parada", "pose");
    }

    // video maximizado / pantalla completa: a otro monitor, en la orilla del lado del video, mirando hacia él (S27)
    function pelicula(): void {
        const v = video;
        const o = (mon !== v.mon && !ocupado(mon)) ? scr : otroMonitor(v.mon);
        if (!o)
            return;
        const vm = pantallas.find(p => p.name === v.mon);
        const haciaDer = vm ? (vm.x + vm.width / 2) > (o.x + o.width / 2) : true;
        const m = 90 * z;
        if (o.name === mon && sobre && seMuestra && !["cae", "salta", "arrastre"].includes(accion)) {
            bajarse(-1, 0);     // primero se baja de la ventana; al aterrizar, aplica() la vuelve a mandar caminando
            return;
        }
        if (o.name === mon && !sobre && seMuestra && !["cae", "salta", "arrastre"].includes(accion)) {
            // 11-23: ya está en este monitor: camina a la orilla (sin aparecer ahí)
            necesita("pelicula");
            irA(haciaDer ? der - m : izq + m, () => {
                root.dirPend = haciaDer ? 1 : -1;
                root.pon("pelicula", "pose");
            });
            return;
        }
        if (o.name !== mon)
            mudarse(o.name, haciaDer ? 1 : 0, 0);
        px = haciaDer ? der - m : izq + m;
        py = piso;
        sobre = "";
        dir = haciaDer ? 1 : -1;
        necesita("pelicula");
        pon("pelicula", "pose");
    }

    // 11-24 QA (bug visto en Windows y reproducido en el banco): caer() ahí mismo volvía a aterrizar en la MISMA ventana
    // (debajo() la encuentra bajo sus pies) → aplica() → caer()… en bucle. Ahora camina a la orilla (la del lado de «hacia»;
    // -1 = la más cercana), camina hasta pasarla y cae (como Bajarse() de Windows, tybw-suelta 556ff48, sin su brinco de 12 px).
    // 11-26 (banco): con DOS ventanas pegadas a la misma altura (flotantes encimadas o sin hueco entre ellas) pasar la orilla
    // de una = quedar parada en la otra («aterriza … 0 px»); ahí volvía a decidir el lado por el centro de ESA ventana y podía
    // regresarse → A → B → A… cada ~3 s sin llegar nunca al video. Ahora, si al pasar la orilla hay otra ventana a la misma
    // altura bajo sus pies, se queda sobre ella y SIGUE hacia el mismo lado (lado: -1 izq / 1 der) hasta que haya vacío.
    function bajarse(hacia: real, lado: int): void {
        if (accion === "camina" && alLlegar)
            return;      // ya va a la orilla
        const v = ventanas().find(w => w.win === sobre);
        if (!v) {
            caer(false);
            return;
        }
        let porIzq = lado ? lado < 0 : hacia >= 0 ? hacia < (v.x0 + v.x1) / 2 : px - v.x0 < v.x1 - px;
        // 11-26 (banco): ventana pegada a la orilla del MONITOR (x1 = der): se bajaba en der + 2 y quedaba ~80 px fuera de la
        // pantalla viendo el video (la pared la volteaba y «llegaba» caminando al revés) → si de ese lado no hay piso dentro de
        // las paredes, por el otro lado; si de ninguno, por el que toque (y la pared ya no la regresa al caminar hacia adentro)
        if (!lado) {
            const okIzq = v.x0 - 2 >= izq + 30 * z, okDer = v.x1 + 2 <= der - 30 * z;
            if (porIzq && !okIzq && okDer)
                porIzq = false;
            else if (!porIzq && !okDer && okIzq)
                porIzq = true;
        }
        // camina hasta pasar la orilla con los pies (sin brinco de lado) y cae
        irA(porIzq ? v.x0 - 2 : v.x1 + 2, () => {
            const s = root.debajo(root.px, root.py);
            if (s.win && s.win !== v.win && Math.abs(s.y - root.py) <= 2) {
                root.log(`pasa a la ventana pegada ${s.win} y sigue ${porIzq ? "a la izq" : "a la der"}`);
                root.sobre = s.win;
                root.apoyo = s;
                root.py = s.y;
                root.bajarse(hacia, porIzq ? -1 : 1);
                return;
            }
            root.caer(false);
        });
    }
    // pasar a otro monitor (lado: 0 = izquierda, 1 = derecha, -1 = donde caiga)
    function mudarse(nombre: string, lado: int, alto: real): void {
        if (nombre === mon || !pantallas.some(s2 => s2.name === nombre))   // (nunca a un monitor no permitido)
            return;
        log(`se muda a ${nombre}`);
        // en el otro monitor puede llegar con la otra ropa (solo vagando: si va a una pose, la pose decide)
        if (situacion === "libre" && Math.random() < 0.35 && accion !== "trans")
            if (ropaLibre())
                cambiaVestuario(sorteaVestuario(true), false);
        mon = nombre;
        sobre = "";
        apoyo = null;
        px = lado === 0 ? izq + 60 : lado === 1 ? der - 60 : azar(izq + 80, Math.max(izq + 81, der - 80));
        py = piso;
    }

    function programa(ms: real): void {
        decide.interval = Math.max(50, ms);
        decide.restart();
    }
    Timer {
        id: decide
        repeat: false
        onTriggered: root.elige()
    }

    // vagar (situación libre): caminar, quedarse, descansar, subirse a una ventana
    function elige(): void {
        if (accion === "trans" || accion === "gira" || closetFase !== "") {
            programa(1500);
            return;
        }
        if (situacion !== "libre" || !seMuestra || ["cae", "salta", "arrastre", "una"].includes(accion))
            return;
        const r = Math.random();
        // de vez en cuando se cambia de ropa a la vista, detrás del biombo (en el piso, ya parada; IPC «closet» = la próxima vez)
        if (!sobre && (r > 0.93 && ropaLibre() || closetPend !== "") && accion === "quieta" && base(anim) === "parada" && closet(closetPend)) {
            closetPend = "";
            return;
        }
        if (sobre) {
            if (r < 0.45 && cual("sentada"))
                { quieta("sentada", azar(15000, 50000)); return; }
            if (r < 0.8)
                { camina(azar(3000, 9000)); return; }
            { quieta("parada", azar(4000, 10000)); return; }
        }
        const v = r < 0.18 ? ventanaParaSubir() : null;
        if (v) {
            irASubir(v);
            return;
        }
        // 11-23 (Ovi: «que no ande caminando todo el tiempo»): camina menos y descansa por ratos largos (té, escucha,
        // bostezo; si lleva mucho sin que pase nada, se duerme un rato). Las poses sentadas pasan por su clip de sentarse.
        if (r < 0.42)
            { camina(azar(4000, 12000)); return; }
        if (r < 0.62)
            { quieta("parada", azar(5000, 14000)); return; }
        const largo = ahora() - ultimaSituacion > 10 * 60000;
        if (largo && r > 0.95 && cual("duerme"))
            { quieta("duerme", azar(60000, 180000)); return; }
        // (solo las que tienen su clip de sentarse en esta ropa: sin él sería un fundido de parada a sentada)
        const d = ["te", "escucha", "bostezo"].filter(n => cual(n) && (n === "bostezo" || cual("levanta-" + n)));
        if (d.length) {
            const n = d[Math.floor(Math.random() * d.length)];
            if (n === "bostezo")
                una(n, "parada", 0);
            else
                quieta(n, azar(25000, 90000));
            return;
        }
        quieta("parada", azar(4000, 9000));
    }
    // camina hasta debajo de la ventana y brinca a su orilla
    function irASubir(v: var): void {
        decide.stop();
        metaVentana = v;
        metaX = azar(v.x0 + 30 * z, v.x1 - 30 * z);
        voltearA(metaX > px ? 1 : -1, cual("camina") ? "camina" : "paseo");
        finAccion = ahora() + 60000;
    }
    // va a caminar hacia nd: si ya venía caminando hacia el otro lado, media vuelta en su lugar (11-23) y luego camina n
    function voltearA(nd: int, n: string): void {
        // (sin clip de media vuelta, mediaVuelta() usa voltea ida y vuelta o se para de frente: nunca espejo de golpe)
        if (nd !== dir && accion === "camina" && clase(anim) === "perfil" && seMuestra) {
            mediaVuelta();
            if (meta)
                meta.n = cual(n) || meta.n;
            return;
        }
        // de frente: directo; en una pose de perfil o a media transición: cuando pase por «de frente» (siguePaso)
        if (nd !== dir && seMuestra && hoja && hoja.mira !== "frente" && accion !== "camina")
            dirPend = nd;
        else
            dir = nd;
        pon(n, "camina");
    }
    function camina(ms: real): void {
        decide.stop();
        metaX = -1;
        metaVentana = null;
        const ops = caminatas.length ? caminatas : ["parada"];
        // camina y paseo más seguido; saltitos/prisa/puntitas de vez en cuando
        const pesos = ops.map(n => ({ camina: 3, paseo: 3, saltitos: 1, prisa: 1, puntitas: 1 })[base(n)] ?? 1);
        let t = Math.random() * pesos.reduce((a, b) => a + b, 0), n = ops[0];
        for (let i = 0; i < ops.length; i++) {
            t -= pesos[i];
            if (t <= 0) {
                n = ops[i];
                break;
            }
        }
        voltearA(Math.random() < 0.5 ? -dir : dir, n);
        finAccion = ahora() + ms;
    }
    function quieta(n: string, ms: real): void {
        pon(n, "quieta");
        programa(ms);
    }
    // animación de una vez (o un ciclo de una de bucle) y luego «despues» ("" = seguir vagando)
    function una(n: string, despues: string, ms: real): void {
        if (!cual(n))
            { quieta("parada", 3000); return; }
        decide.stop();
        trasUna = despues;
        pon(n, "una");
        finAccion = ms > 0 ? ahora() + ms : 0;
    }
    function finUna(): void {
        const d = trasUna;
        trasUna = "";
        evento = "";
        if (d === "camina") {
            pon(caminatas[0] ?? "parada", "camina");
            return;
        }
        pon("parada", "quieta");
        if (situacion !== "libre")
            aplica();
        else
            programa(azar(2000, 6000));
    }

    // ═══════════ superficies: el piso y el borde de arriba de las ventanas visibles de este monitor ═══════════
    function ventanas(): var {
        tic;
        const out = [];
        if (!scr)
            return out;
        const cab = 0.8 * 131 * z;   // que le quepa la cabeza arriba de la ventana
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject;
            if (!o || !o.mapped || o.hidden || (o.fullscreen ?? 0) > 0 || !o.at || !seVe(t))
                continue;
            const x0 = o.at[0] - scr.x, y = o.at[1] - scr.y, x1 = x0 + o.size[0];
            if (x1 < izq + 40 || x0 > der - 40 || y - cab < (res[1] ?? 0) || y > piso - 40 || o.size[0] < 120)
                continue;
            out.push({ x0: Math.max(x0, izq), x1: Math.min(x1, der), y: y, win: t.address, flota: !!o.floating });
        }
        return out;
    }
    function ventanaParaSubir(): var {
        const vs = ventanas().filter(v => v.x1 - v.x0 > 100 * z);
        return vs.length ? vs[Math.floor(Math.random() * vs.length)] : null;
    }
    // la superficie más alta que hay debajo de (x, y)
    function debajo(x: real, y: real): var {
        let mejor = { x0: izq, x1: der, y: piso, win: "" };
        for (const v of ventanas())
            if (x >= v.x0 && x <= v.x1 && v.y >= y - 1 && v.y < mejor.y)
                mejor = v;
        return mejor;
    }
    // ¿sigue su ventana donde estaba? (eventos de Hyprland; si flota, también cada 1 s mientras está encima)
    function revisaApoyo(): void {
        if (!sobre || ["cae", "salta", "arrastre"].includes(accion))
            return;
        const v = ventanas().find(w => w.win === sobre);
        if (!v || Math.abs(v.y - py) > 2 || px < v.x0 - 4 || px > v.x1 + 4 || apoyo && (Math.abs(v.x0 - apoyo.x0) > 2 || Math.abs(v.x1 - apoyo.x1) > 2)) {
            log(`su ventana se fue/movió -> cae`);
            caer(true);
            return;
        }
        apoyo = v;
    }
    Timer {
        // ventanas flotantes que arrastras: Hyprland no avisa de cada movimiento
        interval: 1000
        repeat: true
        running: root.seMuestra && root.sobre !== "" && !!root.apoyo?.flota
        onTriggered: {
            Hyprland.refreshToplevels();
            trasEvento.restart();
        }
    }
    Timer {
        id: trasEvento
        interval: 120
        onTriggered: {
            root.tic++;
            root.revisaApoyo();
            // algo se puso en pantalla completa en su monitor: se va a otro (o se esconde si no hay)
            if (root.seMuestra && root.mon && root.ocupado(root.mon) && !["cae", "salta", "arrastre"].includes(root.accion))
                root.aplica();
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(e: var): void {
            const n = e.name;
            if (n.endsWith("v2") || n === "activelayout" || n === "submap")
                return;
            if (n.includes("window") || n.includes("workspace") || n.includes("mon") || ["fullscreen", "changefloatingmode", "activespecial", "minimize", "pin"].includes(n))
                trasEvento.restart();
        }
    }
    Connections {
        // lastIpcObject llega un poco después del evento (Hypr.qml pide refreshToplevels)
        target: Hyprland.toplevels
        function onValuesChanged(): void {
            trasEvento.restart();
        }
    }

    // ═══════════ física ═══════════
    function caer(f: bool): void {
        decide.stop();
        fuerte = f;
        sobre = "";
        apoyo = null;
        vy = 0;
        caidaDesde = py;
        // si se la quitaron (no la soltaste tú), se queda un instante colgada del aire (S6) antes de caer
        sosten = f && accion !== "arrastre" ? ahora() + 380 : 0;
        pon(cual("cae") ? "cae" : "agarrada", "cae");
    }
    property real caidaDesde: 0
    property real sosten: 0
    function saltar(v: var): void {
        decide.stop();
        salto = { x0: px, y0: py, x1: px, y1: v.y, t0: ahora(), dur: 650, alto: 50, win: v.win };
        pon(cual("cae") ? "cae" : "parada", "salta");
    }
    function aterrizo(s: var): void {
        py = s.y;
        sobre = s.win;
        apoyo = s.win ? s : null;
        const alto = py - caidaDesde;
        log(`aterriza en ${s.win || "el piso"} (${Math.round(alto)} px)`);
        if (fuerte || alto > 220 * z) {
            fuerte = false;
            una("aterriza", "", 0);
        } else {
            pon("parada", "quieta");
            if (situacion === "libre")
                programa(azar(800, 2500));
            else
                aplica();
        }
    }
    Timer {
        id: fisica
        interval: 16
        repeat: true
        running: root.seMuestra && (root.accion === "cae" || root.accion === "salta")
        property real antes: 0
        onRunningChanged: antes = Date.now()
        onTriggered: {
            const t = Date.now(), dt = Math.min(0.05, (t - antes) / 1000);
            antes = t;
            if (root.accion === "salta") {
                const s = root.salto, k = Math.min(1, (t - s.t0) / s.dur);
                root.px = s.x0 + (s.x1 - s.x0) * k;
                root.py = s.y0 + (s.y1 - s.y0) * k - s.alto * 4 * k * (1 - k);
                if (k >= 1) {
                    root.fuerte = false;
                    root.caidaDesde = s.y1;
                    const v = root.ventanas().find(w => w.win === s.win);
                    if (v && root.px >= v.x0 && root.px <= v.x1) {
                        root.aterrizo(v);
                        if (root.situacion === "libre" && root.cual("sentada"))
                            root.quieta("sentada", root.azar(15000, 50000));
                    } else
                        root.caer(false);
                }
                return;
            }
            if (t < root.sosten)
                return;
            root.vy = Math.min(1800, root.vy + 2600 * dt);
            const ny = root.py + root.vy * dt;
            const s = root.debajo(root.px, root.py);
            if (ny >= s.y) {
                root.aterrizo(s);
                return;
            }
            root.py = ny;
        }
    }

    // ═══════════ reloj de cuadros (y paso de caminata) ═══════════
    Timer {
        id: reloj
        // (el ritmo se aplica en cada cuadro, no por binding: un Timer se reinicia cada vez que cambia su interval y, con el
        // ritmo animándose a 60 Hz, no disparaba nunca mientras duraba la animación)
        interval: root.hoja ? Math.round(1000 / root.hoja.fps) : 125
        repeat: true
        running: root.seMuestra && !!root.hoja && !root.reposa && !(root.pausada && root.accion === "pose")
        onTriggered: {
            root.tictac();
            root.trz("tic");
            if (root.hoja)
                interval = Math.round(1000 / (root.hoja.fps * root.ritmo));
        }
    }
    function tictac(): void {
        const h = hoja;
        if (!h)
            return;
        if (closetFase === "fin" && accion !== "camina")
            closetCierra();
        if (accion === "trans") {
            const c2 = cuadro + (reves ? -1 : 1);
            if (c2 < transIni(anim) || c2 >= h.n) {
                finTrans();
                return;
            }
            cuadro = c2;
            return;
        }
        // 11-23: hojas cuyo video no cierra el bucle (último cuadro ≠ primero) van de ida y vuelta («pingpong» en
        // suelta.json): antes, al volver al cuadro 0 la figura brincaba (se veía como un parpadeo)
        const pp = h.pingpong && h.bucle && accion !== "camina";
        let c = cuadro + (pp ? sentido : 1);
        if (pp && c >= h.n) {
            sentido = -1;
            c = Math.max(0, h.n - 2);
        } else if (pp && c < 0 || !pp && c >= h.n) {
            sentido = 1;
            if (accion === "una" && !h.bucle) {
                finUna();
                return;
            }
            c = 0;
            // 11-23 (Ovi): las poses de ACTIVIDAD siguen en bucle mientras dura su estado (sin la pausa de reposo de 5–20 s);
            // las pausas largas solo en los reposos (parada, té, bostezo, duerme, sentada…)
            if ((accion === "quieta" || accion === "pose") && activas.includes(base(anim))) {
                cuadro = 0;
                return;
            }
            if (accion === "quieta" || accion === "pose") {
                cuadro = 0;
                reposo.interval = azar(accion === "pose" ? 6000 : 5000, accion === "pose" ? 20000 : 12000);
                reposa = true;
                return;
            }
        }
        cuadro = c;
        if (accion === "una" && finAccion > 0 && ahora() > finAccion) {
            finUna();
            return;
        }
        if (accion === "una" && h.bucle && finAccion === 0 && c === h.n - 1)
            { finUna(); return; }
        if (accion === "camina" && esperaJuntos && (h.juntos?.includes(cuadro) || ahora() > tEspera)) {
            esperaJuntos = false;
            siguePaso();
            return;
        }
        if (accion === "camina") {
            paso(h, (c - 1 + h.n) % h.n);
            // 11-26 clóset v2: ¿ya quedó toda detrás del biombo? / ¿ya salió?
            if (closetFase === "entra" && accion === "camina" && ocultaEn(px)) {
                closetOculta();
                return;
            }
            if (closetFase === "sale" && accion === "camina")
                closetAfuera();
            if (accion === "camina" && aCorrer && !parar && ahora() > tCorrer && h.juntos?.includes(cuadro)) {
                const n2 = aCorrer, vc = h.vel ?? 50, vp = hojas[n2]?.vel ?? 120;
                aCorrer = "";
                ponYa(n2, "camina");
                ritmoA(Math.max(0.4, 1.15 * vc / vp), 1, 900, Easing.OutQuad);
            }
            // ya tocaba detenerse: espera el cuadro de pies juntos (máx. medio ciclo) y ahí pasa a «parada» con fundido
            // 11-23: de prisa no se para en seco: en un cuadro de pies juntos pasa a «camina» con el ritmo de la carrera y va
            // frenando (~1 s); luego se para como siempre. Al detenerse de caminar, el último medio paso también va más lento.
            if (accion === "camina" && parar && base(anim) === "prisa" && cual("camina") && !frenando && (!h.juntos || cuadro === mejorSalida(h, hojas[cual("camina")]) || ahora() > finAccion + 1500)) {
                const vp = h.vel ?? 120, hc = hojas[cual("camina")], vc = hc?.vel ?? 50;
                ponYa(cual("camina"), "camina");
                frenando = true;
                finAccion = ahora() + 1100;
                ritmoA(Math.min(2.2, vp / vc), 0.8, 1300, Easing.OutQuad);
            } else if (accion === "camina" && parar && (!h.juntos || h.juntos.includes(cuadro) && !(base(anim) === "prisa" && cual("camina")) || ahora() > finAccion + 1500)) {
                frenando = false;
                quieta("parada", azar(3000, 9000));
            } else if (accion === "camina" && parar && !frenando && !aRitmo.running && ritmo > 0.9 && base(anim) !== "prisa") {
                ritmoA(ritmo, 0.75, 450, Easing.OutQuad);
            }
        }
    }
    // 11-24 QA (Ovi: «no se mantiene en el mismo sitio»): ponYa empalma los pies (piesX), pero en las caminatas el centro de
    // los pies se aleja del cuerpo (ax) en las zancadas abiertas (prisa: ±30 px). Entre dos caminatas se busca el cuadro de pies
    // juntos de la que llega cuyo (piesX − ax) se parezca más al del cuadro que se va: así empalmar pies = empalmar cuerpo.
    function desfase(h: var, c: int): real {
        return (h.piesX?.[c] ?? h.ax) - h.ax;
    }
    function empalmeCam(ha: var, ca: int, hb: var): var {
        let mejor = { c: hb.juntos?.[0] ?? 0, d: 1e9 };
        for (const c of hb.juntos ?? [0]) {
            const d = Math.abs(desfase(hb, c) - desfase(ha, ca));
            if (d < mejor.d)
                mejor = { c: c, d: d };
        }
        return mejor;
    }
    // el cuadro de pies juntos de «ha» desde el que mejor se pasa a «hb» (frenar de prisa a camina)
    function mejorSalida(ha: var, hb: var): int {
        let mejor = -1, md = 1e9;
        for (const c of ha.juntos ?? []) {
            const d = empalmeCam(ha, c, hb).d;
            if (d < md) {
                md = d;
                mejor = c;
            }
        }
        return mejor;
    }
    // cuánto avanza de aquí al siguiente cuadro de pies juntos (para darse la media vuelta con los pies juntos)
    function hastaJuntos(h: var, c: int): real {
        if (!h.juntos?.length || !h.pasos)
            return 0;
        let d = 0;
        for (let i = 0; i < h.n; i++) {
            const k = (c + i) % h.n;
            if (i > 0 && h.juntos.includes(k))
                break;
            d += h.pasos[k] ?? 0;
        }
        return d * z;
    }
    function paso(h: var, desde: int): void {
        // lo que retrocede el pie apoyado entre el cuadro «desde» y el siguiente (hacer-suelta.py «pasos»): así no patina
        const dx = (h.pasos ? h.pasos[desde] ?? 0 : (h.vel ?? 30) / h.fps) * z * dir;
        let nx = px + dx;
        // 11-23 (Ovi: «saltos raros», «no se le ve girar»): la media vuelta empieza en un cuadro de pies juntos — si el
        // siguiente cuadro de pies juntos ya cae fuera (pared / orilla de la ventana), se voltea AQUÍ
        if (metaX < 0 && h.juntos?.includes(cuadro)) {
            const nx2 = px + dir * hastaJuntos(h, cuadro);
            const v = sobre ? ventanas().find(w => w.win === sobre) : null;
            const lim0 = sobre ? (v ? v.x0 + 6 * z : -1e9) : izq + 30 * z, lim1 = sobre ? (v ? v.x1 - 6 * z : 1e9) : der - 30 * z;
            const vecino = !sobre && pantallas.some(s2 => s2.name !== mon && (dir > 0 ? Math.abs(s2.x - (scr.x + scr.width)) < 2 : Math.abs(s2.x + s2.width - scr.x) < 2) && Math.abs(s2.y - scr.y) < 2);
            if ((nx2 < lim0 && dir < 0 || nx2 > lim1 && dir > 0) && orilla === "") {   // (11-26: solo hacia la orilla)
                // se decide una vez por orilla: pasarse al monitor de al lado (35 %), bajarse de la ventana (50 %) o la vuelta
                orilla = vecino && Math.random() < 0.35 ? "cruza" : sobre && Math.random() < 0.5 ? "baja" : "vuelta";
                if (orilla === "vuelta") {
                    orilla = "";
                    mediaVuelta();
                    return;
                }
            }
        }
        // ¿va a subirse a una ventana / llegó a donde iba?
        if (metaX >= 0 && (dir > 0 ? nx >= metaX : nx <= metaX)) {
            if (alLlegar) {
                const f = alLlegar;
                alLlegar = null;
                metaX = -1;
                metaVentana = null;
                px = nx;
                f();
                return;
            }
            px = metaX;
            const v = ventanas().find(w => w.win === metaVentana?.win);
            metaX = -1;
            metaVentana = null;
            if (v && px >= v.x0 && px <= v.x1)
                saltar(v);
            else
                quieta("parada", 2000);
            return;
        }
        if (sobre) {
            const v = ventanas().find(w => w.win === sobre);
            if (!v) {
                caer(true);
                return;
            }
            // 11-24 QA (traza: «camina → cae» con brinco de ~20 px): para bajarse ya no aparece 12 px fuera de la orilla;
            // sigue caminando hasta que sus pies pasan la orilla y ahí cae (si no, «debajo» volvería a encontrar la ventana)
            if (orilla === "bajando") {
                px = nx;
                if (nx < v.x0 - 1 || nx > v.x1 + 1) {
                    orilla = "";
                    caer(false);
                }
                return;
            }
            if (!alLlegar && (nx < v.x0 + 6 * z || nx > v.x1 - 6 * z)) {
                const o = orilla;
                orilla = "";
                if (o !== "baja" && (o === "vuelta" || Math.random() < 0.5)) {
                    mediaVuelta();
                    return;
                }
                orilla = "bajando";
                px = nx;
                return;
            }
        } else if (nx < izq + 30 * z && dir < 0 || nx > der - 30 * z && dir > 0) {
            // (11-26: solo si camina HACIA la pared; si cayó cerca de ella y camina hacia adentro, sigue)
            // pared: a veces se pasa al monitor de al lado (si está pegado a la misma altura), si no se da la vuelta
            const lado = nx > der - 30 * z ? 1 : -1;
            const vecino = pantallas.find(s => s.name !== mon && (lado > 0 ? Math.abs(s.x - (scr.x + scr.width)) < 2 : Math.abs(s.x + s.width - scr.x) < 2) && Math.abs(s.y - scr.y) < 2 && !ocupado(s.name));
            const o = orilla;
            orilla = "";
            if (vecino && metaX < 0 && (o === "cruza" || o === "" && Math.random() < 0.35)) {
                mudarse(vecino.name, lado > 0 ? 0 : 1, 0);
                return;
            }
            mediaVuelta();
            return;
        }
        px = nx;
        if (metaX < 0 && ahora() > finAccion)
            parar = true;
        // tropiezo de vez en cuando (~1 vez cada 2 min de caminar)
        // 11-23 (Ovi: «saltó de golpe a quedar de frente»): el clip S25 gira de frente ~3 s a media caída. Apagado hasta tener
        // el clip de perfil (cola-3: tropieza-perfil, de perfil todo el tiempo y termina en el paso de camina).
        if (tiene("tropieza-perfil") && base(anim) === "camina" && h.juntos?.includes(cuadro) && Math.random() < 1 / 200)
            una("tropieza-perfil", "camina", 0);
    }

    // ═══════════ arrastre con el mouse ═══════════
    function agarra(x: real, y: real): void {
        decide.stop();
        tAgarre = ahora();
        agarreX = x;
        agarreY = y;
        sobre = "";
        apoyo = null;
        pon("agarrada", "arrastre");
        // el punto de agarre: la capucha (arriba al centro) queda bajo el mouse
        px = x;
        py = y;
        grande = true;
    }
    function mueve(x: real, y: real): void {
        if (accion !== "arrastre")
            return;
        px = Math.max(0, Math.min(anchoM, x));
        py = Math.max(0, Math.min(altoM - 20, y));
    }
    function suelta(x: real, y: real): void {
        if (accion !== "arrastre")
            return;
        grande = false;
        // si la soltaste en otro monitor, se pasa allá
        let g = scr ? monDePunto(scr.x + x, scr.y + y) : null;
        if (!g && scr && pantallas.length) {
            // la soltaste sobre un monitor donde no vive (XENEON) o fuera: al permitido más cercano
            const gx0 = scr.x + x, gy0 = scr.y + y;
            const dist = s2 => Math.hypot(Math.max(s2.x - gx0, 0, gx0 - (s2.x + s2.width)), Math.max(s2.y - gy0, 0, gy0 - (s2.y + s2.height)));
            g = pantallas.slice().sort((a2, b2) => dist(a2) - dist(b2))[0];
            x = Math.max(g.x, Math.min(g.x + g.width - 1, gx0)) - scr.x;
            y = Math.max(g.y, Math.min(g.y + g.height - 1, gy0)) - scr.y;
        }
        if (g && g.name !== mon) {
            const gx = scr.x + x - g.x, gy = scr.y + y - g.y;
            mon = g.name;
            px = gx;
            py = gy;
        }
        // queda colgando de la capucha en (px, py): los pies están ~1 cuerpo más abajo
        const h = hojas[cual("agarrada")] ?? hojas.agarrada;
        py = Math.min(piso, py + (h ? (h.h - h.ay) * z * 0.95 : 130 * z));
        px = Math.max(izq + 20, Math.min(der - 20, px));
        if (ahora() - tAgarre < 250 && Math.hypot(x - agarreX, y - agarreY) < 6) {
            // fue un clic: te saluda
            py = Math.min(piso, py);
            const s = debajo(px, py - 2);
            py = s.y;
            sobre = s.win;
            apoyo = s.win ? s : null;
            una(tiene("saluda") ? "saluda" : "parada", "", 2500);
            return;
        }
        caer(true);
    }

    // ═══════════ la ventanita ═══════════
    // 11-23 clóset: el biombo solo (cuadro 0 de closet-<ropa>), quieto donde va a salir, mientras ella camina hacia él
    LazyLoader {
        active: root.encendida && root.listo && root.biomboHoja !== "" && !!root.hojas[root.biomboHoja]

        PanelWindow {
            id: ventBiombo
            // (clóset v2: el biombo limpio; v1: el cuadro 0 de la hoja de clóset)
            readonly property bool solo: root.biomboV2 && !!root.biomboSolo
            readonly property var hb: solo ? root.biomboSolo : root.hojas[root.biomboHoja] ?? null
            screen: root.scr
            visible: root.seMuestra
            anchors.left: true
            anchors.top: true
            margins.left: hb ? Math.round(root.biomboX - hb.ax * root.z) : 0
            margins.top: hb ? Math.round(root.biomboY - hb.ay * root.z) : 0
            implicitWidth: hb ? Math.ceil(hb.w * root.z) : 1
            implicitHeight: hb ? Math.ceil(hb.h * root.z) : 1
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "nero-suelta-biombo"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}
            Component.onCompleted: Hypr.extras.batchMessage([`eval hl.layer_rule({ match = { namespace = "nero-suelta-biombo" }, no_anim = true })`])
            Figura {
                opacity: root.biomboOp
                hoja: ventBiombo.hb
                archivo: root.biomboHoja ? `${root.dirAssets}/${ventBiombo.solo ? "biombo-solo" : root.biomboHoja}@${root.z * root.dpr > 1.15 ? 2 : 1}x.webp` : ""
                cuadro: 0
                escala: root.z
            }
        }
    }

    LazyLoader {
        active: root.encendida && root.listo

        PanelWindow {
            id: ventana
            screen: root.scr
            visible: root.seMuestra
            anchors.left: true
            anchors.top: true
            margins.left: root.grande ? 0 : root.winX
            margins.top: root.grande ? 0 : root.winY
            implicitWidth: root.grande ? Math.round(root.anchoM) : root.winW
            implicitHeight: root.grande ? Math.round(root.altoM) : root.winH
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "nero-suelta"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            // arrastrando: TODA la ventana recibe el mouse (si no, al crecer el puntero queda un instante fuera y Qt suelta)
            mask: root.grande ? todo : soloElla
            Region {
                id: soloElla
                item: sprite
            }
            Region {
                id: todo
                item: lienzo
            }
            Component.onCompleted: Hypr.extras.batchMessage([`eval hl.layer_rule({ match = { namespace = "nero-suelta" }, no_anim = true })`])

            Item {
                id: lienzo
                anchors.fill: parent

                Globo {
                    visible: root.conGlobo
                    x: (root.grande ? root.winX : 0) + root.ancX - width / 2
                    y: (root.grande ? root.winY : 0) + Math.max(0, root.ancY + root.cajaT - height)
                    width: root.globoW
                    height: root.globoH
                    activo: root.conGlobo && !root.pausada
                }

                // 11-26 clóset v2: mientras se mete/sale de detrás del biombo, la figura (las dos del fundido) se dibuja con una
                // máscara INVERTIDA = la silueta del biombo rellena hasta el piso, en el mismo lugar que la ventanita del biombo:
                // donde se traslapan no se pinta (se ve el biombo, que está en su propia ventana). Fuera del clóset, sin capa.
                Item {
                    id: cuerpo
                    anchors.fill: parent
                    layer.enabled: root.tapando
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskInverted: true
                        maskSource: tapaFuente
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 0.1
                    }

                    Figura {
                        // la animación anterior, desvaneciéndose (solo durante el fundido)
                        visible: !!root.hojaPrev
                        // 11-23: fundido SIN bajón (antes 1-m y m: a la mitad las dos al 50 % = la figura se atenuaba, el «blink»).
                        // La nueva entra encima en la 1.ª mitad con la vieja al 100 % debajo; luego la vieja se va.
                        opacity: Math.min(1, 2 * (1 - root.mezcla))
                        x: (root.grande ? root.winX : 0) + root.ancX + root.prevL + root.prevDX
                        y: (root.grande ? root.winY : 0) + root.ancY + root.prevT
                        hoja: root.hojaPrev
                        archivo: root.hojaPrev ? `${root.dirAssets}/${root.animPrev}@${root.z * root.dpr > 1.15 ? 2 : 1}x.webp` : ""
                        cuadro: root.cuadroPrev
                        escala: root.z
                        espejo: root.espejoPrev
                    }

                    Figura {
                        id: sprite
                        opacity: root.hojaPrev ? Math.min(1, 2 * root.mezcla) : 1
                        x: (root.grande ? root.winX : 0) + root.ancX + root.cajaL
                        y: (root.grande ? root.winY : 0) + root.ancY + root.cajaT
                        hoja: root.hoja
                        archivo: root.archivo
                        cuadro: Math.min(root.cuadro, (root.hoja?.n ?? 1) - 1)
                        escala: root.z
                        espejo: root.espejo
                    }
                }
                Item {
                    id: tapaFuente
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    readonly property var hb: root.biomboSolo
                    // (la imagen SIEMPRE cargada y visible: si la capa empieza vacía, MultiEffect no ve el cambio y no tapa)
                    Image {
                        // (fuera del clóset se queda quieta en 0,0: la capa no se vuelve a pintar a cada paso)
                        x: root.tapando ? Math.round(root.biomboX - tapaFuente.hb.ax * root.z) - (root.grande ? 0 : root.winX) : 0
                        y: root.tapando ? Math.round(root.biomboY - tapaFuente.hb.ay * root.z) - (root.grande ? 0 : root.winY) : 0
                        width: tapaFuente.hb ? tapaFuente.hb.w * root.z : 0
                        height: tapaFuente.hb ? tapaFuente.hb.h * root.z : 0
                        source: root.tapa?.tapa ? `${root.dirAssets}/biombo-tapa@${root.z * root.dpr > 1.15 ? 2 : 1}x.png` : ""
                        smooth: true
                        cache: false
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    cursorShape: root.accion === "arrastre" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    // en modo chico las coordenadas son de la ventanita; en grande, del monitor
                    onPressed: m => root.log(`agarra ${m.x},${m.y}`) || root.agarra(m.x + Math.round(root.winX), m.y + Math.round(root.winY))
                    onPositionChanged: m => {
                        if (root.grande)
                            root.mueve(m.x, m.y);
                    }
                    onReleased: m => root.log(`suelta ${m.x},${m.y} grande=${root.grande}`) || root.suelta(root.grande ? m.x : m.x + root.winX, root.grande ? m.y : m.y + root.winY)
                    onCanceled: {
                        root.log("arrastre cancelado");
                        root.suelta(root.px, root.py);
                    }
                }
            }
        }
    }

    // ═══════════ «te estoy hablando» (S15): charla.py vigila los transcripts de Claude Code ═══════════
    Process {
        id: charla
        running: root.encendida
        command: ["python3", Quickshell.shellDir + "/modules/nerosuelta/charla.py", Quickshell.env("NERO_SUELTA_ESPERA") || "150", "900"]
        stdout: SplitParser {
            onRead: l => {
                const p = l.trim().split(/\s+/);
                root.hablando = p[0] === "1";
                root.hablaT = p[0] === "1" ? Number(p[2] ?? 0) : 0;
            }
        }
        onExited: if (root.encendida) reCharla.start()
    }
    Timer {
        id: reCharla
        interval: 30000
        onTriggered: charla.running = true
    }

    // ═══════════ arranque ═══════════
    Timer {
        id: arranque
        interval: 1500
        running: root.listo && root.encendida && root.mon === ""
        onTriggered: root.empieza()
    }
    function empieza(): void {
        Hyprland.refreshToplevels();
        Hyprland.refreshMonitors();
        trasEvento.restart();
        const f = Hyprland.focusedMonitor?.name ?? "";
        const p = pantallas.find(s => s.name === f && !ocupado(s.name)) ?? otroMonitor("") ?? pantallas[0];
        if (!p)
            return;
        mon = p.name;
        px = azar(izq + 200, Math.max(izq + 201, der - 200));
        py = piso;
        dir = Math.random() < 0.5 ? 1 : -1;
        // sesión recién iniciada (la firma de Hyprland trae la hora de arranque): saluda
        const sig = (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "").split("_");
        const inicio = Number(sig[1]) || 0;
        log(`empieza en ${mon} (${Math.round(px)}, ${Math.round(py)}); sesión de hace ${Math.round(Date.now() / 1000 - inicio)} s`);
        if (inicio && Date.now() / 1000 - inicio < 300 && tiene("saluda") && situacion === "libre")
            una("saluda", "", 0);
        else {
            pon("parada", "quieta");
            aplica();
        }
    }

    // ═══════════ atajo e IPC ═══════════
    GlobalShortcut {
        appid: "caelestia"
        name: "neroSuelta"
        description: "Esconde / muestra a Nero suelta"
        onPressed: root.escondida = !root.escondida
    }
    Process {
        id: atajo
        command: ["sh", "-c", "hyprctl binds -j | jq -e 'any(.[]; .modmask == 68 and .key == \"N\")' >/dev/null || hyprctl eval 'hl.bind(\"SUPER + CTRL + N\", hl.dsp.global(\"caelestia:neroSuelta\"))'"]
        running: root.encendida && Quickshell.env("NERO_SUELTA_SIN_ATAJO") !== "1"
    }

    IpcHandler {
        target: "nerosuelta"

        function estado(): string {
            return `${root.encendida ? "encendida" : "apagada"}${root.escondida ? " (escondida)" : ""} · ${root.situacion} · ${root.mon} (${Math.round(root.px)}, ${Math.round(root.py)}) sobre=${root.sobre || "piso"} · ${root.accion}/${root.anim} #${root.cuadro} · ropa=${root.vestuario} · hablando=${root.hablando} · video=${root.video ? root.video.mon + (root.video.max ? " max" : "") : "no"} · hojas: ${Object.keys(root.hojas).join(" ")}`;
        }
        function alternar(): void {
            root.escondida = !root.escondida;
        }
        function mostrar(): void {
            root.escondida = false;
        }
        function esconder(): void {
            root.escondida = true;
        }
        // gancho del Grimorio: gano | perdio | historial (dura ~10 s)
        function grimorio(que: string): void {
            if (!["gano", "perdio", "historial"].includes(que))
                return;
            root.evento = que;
            finEvento.restart();
        }
        function saluda(): void {
            root.una("saluda", "", 0);
        }
        function anim(n: string): void {
            root.una(n, "", 6000);
        }
        function caer(): void {
            root.py = Math.max(60, root.py - 400);
            root.caer(true);
        }
        function subir(): void {
            const v = root.ventanaParaSubir();
            if (v)
                root.irASubir(v);
        }
        // para medir: camina 60 s seguidos
        // para probar: ropa larga | corta | vestido | casual (sin desaparecer)
        function ropa(v: string): void {
            root.cambiaVestuario(v, false);
        }
        // para probar: se cambia detrás del biombo ("" = la que toque)
        function closet(v: string): string {
            if (root.closet(v))
                return "ok";
            root.closetPend = v;
            return "en cuanto esté parada en el piso";
        }
        function audifonos(): void {
            root.una("audifonos", "", 0);
        }
        function caminar(): void {
            root.camina(60000);
        }
        // banco: se queda en esa pose (pasa por sus clips de sentarse/levantarse) / corre unos segundos y frena
        function pose(n: string): void {
            decide.stop();
            root.quieta(n, 60000);
        }
        // banco: la pone en x (en el piso, parada) y la deja mirando hacia «d» (1 / -1)
        function lugar(x: real, d: int): void {
            // (escondida un instante: es un «aparece aquí» del banco, no un teletransporte que se vea)
            root.escondida = true;
            reaparece.restart();
            decide.stop();
            root.metaX = -1;
            root.alLlegar = null;
            root.sobre = "";
            root.ponYa(root.cual("parada") || "parada", "quieta");   // (primero de frente; luego el lugar y la dirección)
            root.px = x;
            root.py = root.piso;
            root.dir = d;
            root.programa(60000);
        }
        // banco: camina hacia «d» (sin sorteo de dirección) unos segundos
        function andar(d: int, seg: real): void {
            decide.stop();
            root.metaX = -1;
            root.alLlegar = null;
            root.voltearA(d, root.caminatas.find(c => root.base(c) === "camina") ?? root.caminatas[0] ?? "parada");
            root.finAccion = root.ahora() + seg * 1000;
        }
        // banco: lo mismo con el paseo (si su ropa no tiene, la caminata que haya)
        function pasear(d: int, seg: real): void {
            decide.stop();
            root.metaX = -1;
            root.alLlegar = null;
            root.voltearA(d, root.caminatas.find(c => root.base(c) === "paseo") ?? root.caminatas[0] ?? "parada");
            root.finAccion = root.ahora() + seg * 1000;
        }
        function correr(): void {
            if (!root.cual("prisa"))
                return;
            root.metaX = -1;
            root.alLlegar = null;
            root.voltearA(root.dir, "prisa");
            root.finAccion = root.ahora() + 5000;
        }
        // para probar: termina la caminata (se detiene en el próximo cuadro de pies juntos)
        function parar(): void {
            root.finAccion = root.ahora();     // (0 = se paraba en cualquier cuadro, sin esperar pies juntos)
            root.parar = true;
        }
        function ir(m: string): void {
            root.mudarse(m, -1, 0);
        }
        function video(si: bool): void {
            root.videoPrueba = si;
        }
        function hablar(si: bool): void {
            root.hablandoPrueba = si;
        }
    }
    Timer {
        id: reaparece
        interval: 250
        onTriggered: root.escondida = false
    }
    Timer {
        id: finEvento
        interval: 10000
        onTriggered: root.evento = ""
    }
}
