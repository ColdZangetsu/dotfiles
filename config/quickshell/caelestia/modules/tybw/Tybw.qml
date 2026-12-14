pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets
import Caelestia.Config
import qs.components
import qs.services
import qs.utils
import "forma.js" as F

// 11-22 Zangetsu TYBW (Lyra): la barra alterna de Tsuka. Diseño final:
// /mnt/Compartido/Nero/diseno-fable/barra-evolucion/final-tybw/ (ESPEC.md, PALETA-TRABAJO.md, boceto.html).
// Dos espadas en la franja de 56 px: la hoja grande (la ranura es la barra) y la hoja corta (hora, marcas, menú).
// NADA se dibuja fuera de la franja. Todo vectorial y liso (Shape); las lunas son un Canvas que solo se pinta al cambiar.
// Lo que se mueve mucho tiempo (destello de trabajo, turnando, respiración, latidos, fundido del filo) va con UN Timer
// (no animaciones de QML: con el bucle de render en hilos repintan todas las ventanas del shell). En reposo, nada corre.
// La carga BarWrapper según TybwConf.espadaDe(monitor). Ver LEEME.md.
Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState
    required property bool fullscreen
    property var popouts: null

    // ── monitor ──
    readonly property HyprlandMonitor monitor: Hypr.monitorFor(screen)
    readonly property bool esLG: (monitor?.lastIpcObject?.description ?? "").indexOf("LG") >= 0
    readonly property color eco: {
        const p = Colours.of(QsWindow.window ?? root).palette;
        return Espada.ecoSeguro(esLG ? p.m3tertiaryFixed : p.m3primary);
    }
    readonly property real dpr: (QsWindow.window as QsWindow)?.devicePixelRatio ?? 1
    readonly property bool conFoco: Hyprland.focusedMonitor === monitor
    readonly property bool mov: Espada.mov

    // ── tamaños: XENEON (450) = solo la hoja corta; STREAM (1080) = mango corto y celdas chicas ──
    readonly property real hT: Math.max(height, 300)
    readonly property bool xe: height > 0 && height < 600
    readonly property bool chica: !xe && height < 1300
    readonly property var g: F.geo(hT, chica ? -44 : 0)
    readonly property real y0c: xe ? 4 : g.ys0      // punta de la hoja corta
    readonly property bool listo: height > 200

    // ── colores (ESPEC §4) ──
    readonly property color tinta: "#0c0e12"
    readonly property color hueso: "#efe6d8"
    readonly property color huesoAlto: "#fffaf0"
    readonly property color rojo: "#e0303a"
    readonly property color apagado: Qt.rgba(0.914, 0.894, 0.847, 0.44)
    readonly property color canto: "#bcc2cc"
    readonly property real velo: TybwConf.velo(screen?.name ?? "")
    readonly property var colObra: ({ nero: "#ff6170", lyra: "#f0c85a", nerito: "#59b4ff" })

    // ════════════════════ escritorios ════════════════════
    readonly property var wsAqui: {
        const mon = monitor;
        if (!mon)
            return [];
        return Hypr.workspaces.values.filter(w => w.monitor === mon && !w.name.startsWith("special:"));
    }
    readonly property var numerados: wsAqui.filter(w => w.id > 0).sort((a, b) => a.id - b.id)
    readonly property var wsCero: wsAqui.find(w => w.name === "gaming") ?? null
    readonly property var ordenWs: (wsCero ? [wsCero] : []).concat(numerados)
    readonly property string especialVisible: monitor?.lastIpcObject?.specialWorkspace?.name ?? ""
    readonly property string especialNombre: especialVisible || "special:claude"
    readonly property var wsEspecial: Hypr.workspaces.values.find(w => w.name === especialNombre) ?? null

    function ventanasDe(w: var): var {
        if (!w)
            return [];
        return Hypr.toplevels.values.filter(t => t.workspace === w && !Hypr.isToplevelIgnored(t)).sort((a, b) => (a.lastIpcObject?.focusHistoryID ?? 99) - (b.lastIpcObject?.focusHistoryID ?? 99));
    }
    function kanji(w: var): string {
        if (!w)
            return "";
        if (w.name === "gaming")
            return "零";
        if (w.id >= 1 && w.id <= 9)
            return ["", "一", "二", "三", "四", "五", "六", "七", "八", "九"][w.id];
        return String(w.name)[0] ?? "";
    }
    readonly property int activoWs: ordenWs.indexOf(monitor?.activeWorkspace)
    // el modelo de las lunas solo cambia si cambia algo que se ve (si no, el Canvas ni se entera)
    readonly property string claveLunas: ordenWs.map(w => kanji(w) + (ventanasDe(w).length ? "1" : "0") + (ventanasDe(w).some(t => t.urgent === true) ? "!" : "")).join(",")
    property var modeloLunas: []
    onClaveLunasChanged: modeloLunas = ordenWs.map(w => ({
                k: kanji(w),
                o: ventanasDe(w).length > 0,
                urg: ventanasDe(w).some(t => t.urgent === true)
            }))
    readonly property bool hayUrgente: claveLunas.indexOf("!") >= 0
    readonly property var ventanasVisibles: ventanasDe(especialVisible ? wsEspecial : monitor?.activeWorkspace)
    readonly property var alFrente: {
        const v = ventanasVisibles;
        if (!v.length)
            return null;
        const act = Hyprland.activeToplevel;
        return v.includes(act) ? act : v[0];
    }

    function irA(i: int): void {
        const w = ordenWs[i];
        if (!w)
            return;
        if (especialVisible)
            Hypr.toggleSpecial(especialVisible.slice(8));
        Hypr.focusWorkspace(w.id < 0 ? `name:${w.name}` : w.id);
    }
    function enfocar(t: var): void {
        if (t?.address)
            Hypr.dispatch(`hl.dsp.focus({ window = "address:0x${t.address}" })`);
    }
    function cerrar(t: var): void {
        if (t?.address)
            Hypr.dispatch(`hl.dsp.window.close({ window = "address:0x${t.address}" })`);
    }
    function ejecutar(cmd: string): void {
        Hypr.dispatch(`hl.dsp.exec_cmd(${JSON.stringify(cmd)})`);
    }
    readonly property string bin: TsukaConf.home + "/.local/bin/"

    // ── interfaz que espera BarWrapper (la de Bar y Tsuka) ──
    readonly property int alcance: 0          // nada sale de la franja: no suma nada a la máscara de entrada
    readonly property real alcanceY: 0
    readonly property real alcanceAlto: 0
    function closeTray(): void {
        bandejaAbierta = false;
    }
    function checkPopout(y: real): void {
    }
    function salir(): void {
        sobreVentana = false;
    }
    function handleWheel(y: real, angleDelta: point): void {
        if (fullscreen || !angleDelta.y)
            return;
        const dir = angleDelta.y > 0 ? -1 : 1;
        const i = activoWs + dir;
        if (i >= 0 && i < ordenWs.length)
            irA(i);
    }

    // ════════════════════ modos y vigías (gemas de Tsuka) ════════════════════
    readonly property var infoGemas: ({
            casa: ["trabajo", "Trabajo", true],
            musica: ["musica", "Música", false],
            cine: ["cine", "Cine", true],
            juego: ["juego", "Juego", false],
            zangetsu: ["servidor", "Zangetsu", false],
            stream: ["pantalla", "Stream", false],
            apagado: ["apagar", "Apagado", false],
            respaldo: ["respaldo", "Respaldo", false],
            temp: ["temp", "Temperatura", false]
        })
    readonly property var modos: TsukaConf.gemasArriba.filter(id => id in infoGemas)
    readonly property var vigias: TsukaConf.gemasAbajo.filter(id => id in infoGemas)
    function valorGema(id: string): int {
        const v = TsukaConf.gemas[id]?.v ?? 0;
        if (id === "juego" && GameMode.enabled)
            return Math.max(1, v);
        if (id === "casa")   // la gema «casa» encendida = en casa; aquí la celda es «Trabajo»: encendida = modo trabajo
            return (TsukaConf.gemas.casa?.v ?? 1) ? 0 : 1;
        return v;
    }
    function textoGema(id: string): string {
        const t = TsukaConf.gemas[id]?.t ?? "";
        if (t)
            return t;
        const v = valorGema(id);
        return v === 2 ? "¡atención!" : v ? "encendido" : "apagado";
    }
    function grados(): string {
        const m = /(\d+)\s*°/.exec(TsukaConf.gemas.temp?.t ?? "");
        return m ? m[1] + "°" : "—";
    }
    function accionGema(id: string): void {
        const v = valorGema(id);
        if (id === "casa")
            ejecutar(v ? bin + "modo-casa" : bin + "modo-trabajo on");
        else if (id === "musica")
            ejecutar(bin + "modo-musica");
        else if (id === "cine")
            ejecutar("ssh -o BatchMode=yes -o ConnectTimeout=3 zangetsu 'f=~/.config/nero/modo-cine-off; [ -e $f ] && ~/.local/bin/modo-cine on || ~/.local/bin/modo-cine off'");
        else if (id === "juego")
            ejecutar(bin + "govee-juego-tecla");
        else if (id === "apagado" && v === 2)
            ejecutar(bin + "apagado-auto cancelar");
    }

    // ════════════════════ red, bluetooth, bandeja, grabación ════════════════════
    readonly property bool hayRed: !!Nmcli.active || Nmcli.isConnected || !!Nmcli.activeEthernet
    readonly property string textoRed: Nmcli.active ? Nmcli.active.ssid : Nmcli.activeEthernet ? "cable" : Nmcli.isConnected ? "conectada" : "sin conexión"
    readonly property var adaptador: Bluetooth.defaultAdapter
    readonly property var btDisp: Bluetooth.devices.values.find(x => x.connected) ?? null
    readonly property bool hayBt: !!adaptador?.enabled && !!btDisp
    readonly property string textoBt: !adaptador?.enabled ? "apagado" : btDisp ? (btDisp.name || btDisp.deviceName) : "sin dispositivo"
    readonly property var bandeja: SystemTray.items.values
    property bool bandejaAbierta: false
    function abrirPopout(nombre: string, y: real): void {
        if (!popouts)
            return;
        popouts.currentName = nombre;
        popouts.currentCenter = y;
        popouts.hasCurrent = true;
    }
    readonly property var es: Qt.locale("es_MX")
    readonly property string fechaCorta: {
        const _h = Time.hours;
        const d = new Date();
        return ["DOM", "LUN", "MAR", "MIÉ", "JUE", "VIE", "SÁB"][d.getDay()] + " " + d.getDate();
    }
    readonly property string fechaLarga: {
        const _m = Time.minutes;
        return es.toString(new Date(), "d 'de' MMMM · h:mm ") + (Time.hours < 12 ? "a. m." : "p. m.");
    }
    readonly property string diaNombre: {
        const _h = Time.hours;
        const s = es.toString(new Date(), "dddd");
        return s.charAt(0).toUpperCase() + s.slice(1);
    }

    // ════════════════════ Nero: el filo (ESPEC §5, PALETA-TRABAJO.md) ════════════════════
    readonly property bool musicaOn: TsukaConf.neroMusica && valorGema("musica") > 0
    readonly property string estadoN: {
        const e = TsukaConf.estadoVisto;
        if ((e === "vigila" || e === "escribio") && TybwObra.quienes.length)
            return "trabaja";       // Stop con subagentes vivos (aunque Nero ya haya escrito): siguen en «trabaja» con sus colores; el hilo rojo sigue aparte
        if (e === "vigila" && musicaOn)
            return "musica";
        return e;
    }
    readonly property var obra: estadoN !== "trabaja" ? [] : (TsukaConf.estadoVisto === "trabaja" ? ["nero"] : []).concat(TybwObra.quienes)
    property int turnoObra: 0
    onObraChanged: {
        turnoObra = 0;
        if (obra.length > 1)
            turnando.restart();
    }
    Timer {
        // varias a la vez: TURNANDO (decidido por Ovi). Cada 2.2 s el filo pasa al siguiente; el fundido de 600 ms hace el paso
        id: turnando
        interval: 2200
        repeat: true
        running: root.obra.length > 1 && !root.pausa
        onTriggered: root.turnoObra = (root.turnoObra + 1) % root.obra.length
    }
    readonly property color filoMeta: {
        switch (estadoN) {
        case "trabaja":
            return obra.length ? colObra[obra[turnoObra % obra.length]] : eco;
        case "escucha":
            return huesoAlto;
        case "escribio":
            return "#b9b0a1";
        case "duerme":
            return "#14151a";
        case "musica":
            return Portada.hay ? Portada.color : eco;
        case "juega":
            return "#23252b";
        default:
            return Espada.mezcla("#1c1e23", eco, 0.34);
        }
    }
    readonly property bool trabaja: estadoN === "trabaja"
    readonly property bool respira: estadoN === "escucha" || estadoN === "musica"
    readonly property bool escribio: TsukaConf.estadoVisto === "escribio"   // hilo rojo aunque el filo siga en «trabaja» por las neritos

    // ── el reloj único ──
    // pausa como la hoja viva de Tsuka: modo trabajo (pantallas apagadas), 3 min sin actividad, pantalla completa, sin movimiento
    readonly property bool pausa: !mov || fullscreen || TsukaConf.enTrabajo || TsukaConf.inactivo || salida > 0.99
    property color filo: filoMeta
    property color filoDesde: filoMeta
    property real fade0: -1
    onFiloMetaChanged: {
        if (!mov || !listo) {
            filo = filoMeta;
            return;
        }
        filoDesde = filo;
        fade0 = Date.now();
        reloj.start();
    }
    property real ahora: 0
    property real alerta0: 0         // cuándo entró la última alerta (late 30 s y se queda fija)
    readonly property bool hayAlerta: vigias.concat(modos).some(id => valorGema(id) === 2)
    onHayAlertaChanged: if (hayAlerta) alerta0 = Date.now()
    property real urg0: 0
    onHayUrgenteChanged: if (hayUrgente) urg0 = Date.now()
    // los latidos viven en la ventana grande (repintarla cuesta ≈ 4 % por barra a 15 pasos/s en el banco): van a 8 pasos/s,
    // la alerta y el urgente laten 30 s y se quedan fijos (ESPEC §7), la grabación solo late en el monitor que habla
    readonly property bool lateAlerta: hayAlerta && ahora - alerta0 < 30000
    readonly property bool lateUrg: hayUrgente && ahora - urg0 < 30000
    readonly property bool late: !pausa && (lateAlerta || lateUrg || (Recorder.running && hablo))
    // destello y lenguas: cada paso repinta la ventanita (≈ 3–4 % de un núcleo por barra a 20 pasos/s en el banco), así que
    // por omisión solo corren en el monitor que «habla» (el del foco, como las lenguas de Tsuka); los demás llevan el color
    // de quien trabaja, quieto. "tybwDestello": "todos" los enciende en todos.
    readonly property bool hablo: TybwConf.destelloTodos || Espada.monitorQueHabla() === (screen?.name ?? "")
    readonly property bool anima: trabaja && !pausa && hablo
    readonly property bool vivo: !pausa && (anima || respira || late)
    onVivoChanged: if (vivo) reloj.start()
    Timer {
        id: reloj
        interval: root.anima ? 50 : root.respira || root.fade0 >= 0 ? 66 : 125       // 20 pasos/s el destello; 15 respirar y fundidos; 8 latidos
        repeat: true
        running: false
        onTriggered: {
            const t = Date.now();
            root.ahora = t;
            if (root.fade0 >= 0) {
                const k = (t - root.fade0) / 600;
                if (k >= 1) {
                    root.fade0 = -1;
                    root.filo = root.filoMeta;
                } else {
                    root.filo = Espada.mezcla(root.filoDesde, root.filoMeta, F.brillo(k));
                }
            }
            if (root.fade0 < 0 && !root.vivo)
                stop();
        }
    }
    function onda(T: real): real {          // 0 → 1 → 0 suave con periodo T (ms)
        return 0.5 - 0.5 * Math.cos(2 * Math.PI * ((ahora % T) / T));
    }
    readonly property real opRespira: respira && !pausa ? 1 - 0.4 * onda(2400) : 1
    readonly property real opLate: lateAlerta && !pausa ? 1 - 0.38 * onda(2400) : 1
    readonly property real opUrg: lateUrg && !pausa ? 1 - 0.38 * onda(1200) : 1
    readonly property real opRec: Recorder.running && hablo && !pausa ? 1 - 0.38 * onda(1600) : 1

    // ════════════════════ lector (ESPEC §6): toda explicación va en el tramo Ventana ════════════════════
    property string lecApp: ""
    property string lecTxt: ""
    property bool leyendo: false
    property bool sobreVentana: false
    readonly property string baseApp: alFrente ? (Espada.nombreApp(alFrente) || "Ventana") : "Escritorio"
    readonly property string baseTxt: alFrente ? (alFrente.title || "—") : "vacío"
    readonly property string verApp: leyendo ? lecApp : baseApp
    readonly property string verTxt: leyendo ? lecTxt : baseTxt
    property string muestraApp: verApp
    property string muestraTxt: verTxt
    property bool muestraLee: leyendo
    property real opLector: 1
    function refresca(): void {
        if (muestraApp === verApp && muestraTxt === verTxt && muestraLee === leyendo)
            return;
        if (!mov) {
            muestraApp = verApp;
            muestraTxt = verTxt;
            muestraLee = leyendo;
            return;
        }
        cambiaLector.restart();
    }
    onVerAppChanged: refresca()
    onVerTxtChanged: refresca()
    onLeyendoChanged: refresca()
    SequentialAnimation {
        id: cambiaLector
        NumberAnimation { target: root; property: "opLector"; to: 0; duration: 120 }
        ScriptAction {
            script: {
                root.muestraApp = root.verApp;
                root.muestraTxt = root.verTxt;
                root.muestraLee = root.leyendo;
            }
        }
        NumberAnimation { target: root; property: "opLector"; to: 1; duration: 120 }
    }
    function lee(app: string, txt: string, fija: int): void {
        sueltaT.stop();
        lecApp = app;
        lecTxt = txt;
        leyendo = true;
        if (fija > 0) {
            sueltaT.interval = fija;
            sueltaT.restart();
        }
    }
    function suelta(): void {
        if (sueltaT.running && sueltaT.interval > 500)
            return;   // una lectura fijada por clic se queda su tiempo
        sueltaT.interval = 500;
        sueltaT.restart();
    }
    Timer {
        id: sueltaT
        interval: 500
        onTriggered: root.leyendo = false
    }

    // ════════════════════ movimiento (ESPEC §7) ════════════════════
    property real salida: 0          // 0 en su lugar, 1 fuera (la grande arriba, la corta abajo)
    property real salidaC: 0
    property real golpe: 0           // la hoja corta sube 4 px y regresa
    property real chispaK: 0         // 0..1 la chispa entre las puntas
    property real getsugaK: -1       // -1 = no hay; 0..1 viaje
    property real rayoK: -1
    property real rayoDe: 0
    property real rayoA: 0

    function chispa(): void {
        if (!mov)
            return;
        golpeAnim.restart();
        chispaAnim.restart();
    }
    SequentialAnimation {
        id: golpeAnim
        NumberAnimation { target: root; property: "golpe"; to: -4; duration: 91; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "golpe"; to: 1; duration: 91 }
        NumberAnimation { target: root; property: "golpe"; to: 0; duration: 78 }
    }
    SequentialAnimation {
        id: chispaAnim
        PauseAnimation { duration: 90 }
        NumberAnimation { target: root; property: "chispaK"; from: 0; to: 1; duration: 240 }
        PropertyAction { target: root; property: "chispaK"; value: 0 }
    }
    function getsuga(): void {
        if (!mov)
            return;
        getsugaAnim.restart();
    }
    SequentialAnimation {
        id: getsugaAnim
        NumberAnimation { target: root; property: "getsugaK"; from: 0; to: 1; duration: 460; easing.type: Easing.BezierSpline; easing.bezierCurve: Espada.cBrillo }
        PropertyAction { target: root; property: "getsugaK"; value: -1 }
    }
    Timer {
        id: chispaGetsuga
        interval: 360
        onTriggered: root.chispa()
    }
    property bool trabajaba: false
    onTrabajaChanged: {
        if (trabajaba && !trabaja && !pausa && hablo) {   // el Getsuga sale en el monitor que habla
            getsuga();
            chispaGetsuga.restart();
        }
        trabajaba = trabaja;
    }
    Connections {
        target: Time
        function onMinutesChanged(): void {
            if (Time.minutes === 0 && TybwConf.campanada && !root.pausa && root.hablo) {
                root.getsuga();
                chispaGetsuga.restart();
            }
        }
    }
    function rayo(de: real, a: real): void {
        if (!mov || !conFoco)
            return;
        rayoDe = de;
        rayoA = a;
        rayoAnim.restart();
        chispaRayo.restart();
    }
    SequentialAnimation {
        id: rayoAnim
        NumberAnimation { target: root; property: "rayoK"; from: 0; to: 1; duration: 240; easing.type: Easing.BezierSpline; easing.bezierCurve: Espada.cBrillo }
        PropertyAction { target: root; property: "rayoK"; value: -1 }
    }
    Timer {
        id: chispaRayo
        interval: 200
        onTriggered: root.chispa()
    }

    // entrada / salida (arranque, volver de pantalla completa, turno)
    function entrar(): void {
        salidaAnim.stop();
        if (!mov) {
            salida = 0;
            salidaC = 0;
            return;
        }
        entradaAnim.restart();
    }
    function irse(): void {
        entradaAnim.stop();
        if (!mov) {
            salida = 1;
            salidaC = 1;
            return;
        }
        salidaAnim.restart();
    }
    ParallelAnimation {
        id: entradaAnim
        NumberAnimation { target: root; property: "salida"; from: 1; to: 0; duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: Espada.cEntra }
        SequentialAnimation {
            PropertyAction { target: root; property: "salidaC"; value: 1 }
            PauseAnimation { duration: 100 }
            NumberAnimation { target: root; property: "salidaC"; to: 0; duration: 340; easing.type: Easing.BezierSpline; easing.bezierCurve: Espada.cEntra }
            ScriptAction { script: root.chispa() }
        }
    }
    ParallelAnimation {
        id: salidaAnim
        NumberAnimation { target: root; property: "salida"; to: 1; duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: Espada.cSale }
        NumberAnimation { target: root; property: "salidaC"; to: 1; duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: Espada.cSale }
    }
    property bool turnoFuera: false   // BarWrapper la manda a irse antes de cargar Tsuka
    onTurnoFueraChanged: turnoFuera ? irse() : entrar()
    onFullscreenChanged: fullscreen ? irse() : entrar()
    Component.onCompleted: {
        if (fullscreen || turnoFuera) {
            salida = 1;
            salidaC = 1;
            return;
        }
        entrar();
    }

    // menú de lunas (golpe + chispa, luego las lunas de siempre)
    function menu(): void {
        chispa();
        screenState.sesionFoco = "";
        if (!mov)
            screenState.session = true;
        else
            lunasEn.restart();
    }
    Timer {
        id: lunasEn
        interval: 170
        onTriggered: root.screenState.session = true
    }
    function bloquear(): void {
        Quickshell.execDetached(["qs", "-c", "caelestia", "ipc", "call", "lock", "lock"]);
    }

    // ════════════════════ geometría de la ranura ════════════════════
    readonly property real hEsc: chica ? 32 : 36
    readonly property real hMod: chica ? 28 : 32
    readonly property real hVig: chica ? 24 : 32
    readonly property real mSep: chica ? 4 : 8
    readonly property real yEsc: g.rz0
    readonly property real yEsp: yEsc + ordenWs.length * hEsc
    readonly property real yMod: yEsp + hMod + 2 * mSep + 1
    readonly property real yVen: yMod + modos.length * hMod + 2 * mSep + 1
    readonly property real altoVig: vigias.reduce((s, id) => s + hVig + (id === "temp" ? 10 : 0), 0)
    readonly property real yVig: g.rz1 - altoVig
    readonly property real hVen: Math.max(0, yVig - mSep * 2 - 1 - yVen)

    function celdaDe(id: string): var {
        let i = modos.indexOf(id);
        if (i >= 0)
            return { y: yMod + i * hMod, h: hMod };
        i = vigias.indexOf(id);
        let y = yVig;
        for (let k = 0; k < i; k++)
            y += hVig + (vigias[k] === "temp" ? 10 : 0);
        return { y: y, h: hVig + (id === "temp" ? 10 : 0) };
    }

    // ════════════════════ piezas ════════════════════
    // celda de modo / vigía / especial: ícono + diente (encendido) + travesaño (mantener / alerta)
    component Celda: Item {
        id: cel
        property string id_: ""
        property string ico: "ventana"
        property int valor: 0
        property bool mantener: false
        property color colDiente: root.hueso
        property real ancho: 28
        property real alcanceTrav: 43        // hasta el bisel
        property real progreso: 0
        property bool apretando: false
        signal accion
        signal encima(bool si)
        width: ancho
        // travesaño: mantener (hueso, crece 480 ms) o alerta (rojo, late 30 s)
        Shape {
            id: trav
            x: 0
            y: 2
            z: -1
            width: cel.alcanceTrav
            height: cel.height - 4
            preferredRendererType: Shape.CurveRenderer
            visible: cel.valor !== 2   // la alerta la pinta la ventanita del filo (late sin repintar la ventana grande)
            transform: Scale {
                origin.x: cel.alcanceTrav
                xScale: cel.progreso
            }
            ShapePath {
                strokeColor: "transparent"
                fillColor: root.hueso
                PathSvg { path: `M9,0 L${cel.alcanceTrav},0 L${cel.alcanceTrav},${trav.height} L9,${trav.height} L0,${trav.height / 2} Z` }
            }
        }
        Ico {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: cel.id_ === "temp" ? -5 : 0
            nombre: cel.ico
            tam: root.chica ? 15 : 17
            color: cel.valor === 2 ? "#ffffff" : cel.apretando && cel.progreso > 0.4 ? root.tinta : cel.valor === 1 ? root.huesoAlto : area.containsMouse ? root.hueso : root.apagado
            Behavior on color {
                enabled: root.mov
                ColorAnimation { duration: 160 }
            }
        }
        // diente: triángulo 8 × 12 que sale de la pared derecha de la ranura
        Shape {
            x: cel.ancho - 8
            y: cel.height / 2 - 6 - (cel.id_ === "temp" ? 5 : 0)
            width: 8
            height: 12
            preferredRendererType: Shape.CurveRenderer
            transform: Scale {
                origin.x: 8
                xScale: cel.valor === 1 ? 1 : 0
                Behavior on xScale {
                    enabled: root.mov
                    NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: Espada.cFilo }
                }
            }
            ShapePath {
                strokeColor: "transparent"
                fillColor: cel.colDiente
                PathSvg { path: "M8,0 L8,12 L0,6 Z" }
            }
        }
        Text {
            visible: cel.id_ === "temp"
            anchors.horizontalCenter: parent.horizontalCenter
            y: cel.height - 13
            text: root.grados()
            font.family: "Anton"
            font.pointSize: 7.125 // 9.5 px
            font.letterSpacing: 0.4
            color: root.hueso
        }
        NumberAnimation {
            id: llena
            target: cel
            property: "progreso"
            from: 0
            to: 1
            duration: root.mov ? 480 : 0
            onFinished: {
                if (cel.apretando) {
                    cel.apretando = false;
                    cel.progreso = 0;
                    cel.accion();
                }
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: cel.encima(containsMouse)
            onPressed: {
                if (cel.mantener) {
                    cel.apretando = true;
                    llena.restart();
                }
            }
            onReleased: {
                if (cel.mantener && cel.apretando) {
                    llena.stop();
                    cel.apretando = false;
                    cel.progreso = 0;
                }
            }
            onClicked: {
                if (!cel.mantener)
                    cel.accion();
            }
        }
    }

    // ── una hoja: capas 1–8 (velo, canto, acero, borde, vendas, bisel, luz) ──
    component Acero: ShapePath {
        strokeColor: "transparent"
        fillGradient: LinearGradient {
            x1: 4
            y1: 0
            x2: 52
            y2: 0
            GradientStop { position: 0; color: "#09090b" }
            GradientStop { position: 0.55; color: "#101013" }
            GradientStop { position: 1; color: "#0c0c0f" }
        }
    }
    component BiselAcero: ShapePath {
        strokeColor: "transparent"
        fillGradient: LinearGradient {
            x1: 46
            y1: 0
            x2: 52
            y2: 0
            GradientStop { position: 0; color: "#24262c" }
            GradientStop { position: 0.7; color: "#3b3e46" }
            GradientStop { position: 1; color: "#5c6069" }
        }
    }

    // ════════════════════ la hoja grande ════════════════════
    Item {
        id: grande
        visible: !root.xe && root.listo && root.salida < 1
        width: 56
        height: root.hT
        y: -root.hT * 1.02 * root.salida

        // arte (capas 1–8): se teselan una vez; solo el bisel cambia de color
        Shape {
            id: arteG
            width: 56
            height: root.hT
            preferredRendererType: Shape.CurveRenderer
            // pomo
            ShapePath {
                strokeColor: "transparent"
                fillColor: "#0c0c0f"
                PathSvg { path: `M24,${4 + root.g.m} L32,${4 + root.g.m} Q34,${4 + root.g.m} 34,${6 + root.g.m} L34,${8 + root.g.m} Q34,${10 + root.g.m} 32,${10 + root.g.m} L24,${10 + root.g.m} Q22,${10 + root.g.m} 22,${8 + root.g.m} L22,${6 + root.g.m} Q22,${4 + root.g.m} 24,${4 + root.g.m} Z` }
            }
            // venda del mango
            ShapePath {
                strokeColor: "transparent"
                fillColor: "#d6d2c7"
                PathSvg { path: `M23,${10 + root.g.m} L33,${10 + root.g.m} L33,${105 + root.g.m} L23,${105 + root.g.m} Z` }
            }
            ShapePath {
                strokeColor: "#77736a"
                strokeWidth: 0.8
                fillColor: "transparent"
                PathSvg { path: F.vueltas(23, 33, 10 + root.g.m, 105 + root.g.m) }
            }
            // canto bajo la silueta
            ShapePath {
                strokeColor: Qt.rgba(0.737, 0.761, 0.8, 0.42)
                strokeWidth: 1.6
                fillColor: "transparent"
                PathSvg { path: F.formaGrande(root.g) }
            }
            // velo de la ranura
            ShapePath {
                strokeColor: "transparent"
                fillColor: Qt.rgba(6 / 255, 6 / 255, 10 / 255, root.velo)
                PathSvg { path: F.formaRanura(root.g) }
            }
            // acero (hoja menos ranura)
            Acero {
                fillRule: ShapePath.OddEvenFill
                PathSvg { path: F.formaGrande(root.g) + " " + F.formaRanura(root.g) }
            }
            // borde de la ranura
            ShapePath {
                strokeColor: Qt.rgba(0.737, 0.761, 0.8, 0.34)
                strokeWidth: 0.8
                fillColor: "transparent"
                PathSvg { path: F.formaRanura(root.g) }
            }
        }
        }
        Shape {
            width: 56
            height: root.hT
            preferredRendererType: Shape.CurveRenderer
            // anillo
            ShapePath {
                strokeColor: "transparent"
                fillColor: "#5c6069"
                PathSvg { path: `M23.5,${102.5 + root.g.m} L32.5,${102.5 + root.g.m} Q33.5,${102.5 + root.g.m} 33.5,${103.5 + root.g.m} L33.5,${104.5 + root.g.m} Q33.5,${105.5 + root.g.m} 32.5,${105.5 + root.g.m} L23.5,${105.5 + root.g.m} Q22.5,${105.5 + root.g.m} 22.5,${104.5 + root.g.m} L22.5,${103.5 + root.g.m} Q22.5,${102.5 + root.g.m} 23.5,${102.5 + root.g.m} Z` }
            }
        }

        // hilo rojo atado en el mango (Nero escribió)
        Shape {
            x: 14
            y: root.chica ? 18 : 46
            width: 28
            height: 30
            visible: root.escribio
            preferredRendererType: Shape.CurveRenderer
            opacity: hiloK
            property real hiloK: root.escribio ? 1 : 0
            Behavior on hiloK {
                enabled: root.mov
                NumberAnimation { duration: 450; easing.type: Easing.BezierSpline; easing.bezierCurve: Espada.cEntra }
            }
            ShapePath {
                strokeColor: root.rojo
                strokeWidth: 1.6
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathSvg { path: F.NUDO }
            }
        }
        // mango: turnar con Tsuka
        MouseArea {
            x: 14
            y: 4 + root.g.m
            width: 28
            height: 104
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: containsMouse ? root.lee("Turnar", "clic: sale Zangetsu, entra Tsuka", 0) : root.suelta()
            onClicked: TybwConf.turnar(root.screen.name)
        }

        // ── contenido de la ranura ──
        // lunas (capa 10)
        Lunas {
            id: lunas
            x: 0
            y: root.yEsc
            width: 56
            height: root.ordenWs.length * root.hEsc
            modelo: root.modeloLunas
            activo: root.activoWs
            sinFoco: !root.conFoco
            modo: TybwConf.lunas
            celda: root.hEsc
            cx: 23
            dpr: root.dpr
            mov: root.mov
            urgOp: 1
            onCambio: (d, h) => root.rayo(root.yEsc + d * root.hEsc + root.hEsc / 2, root.yEsc + h * root.hEsc + root.hEsc / 2)
        }
        Repeater {
            model: root.ordenWs
            MouseArea {
                required property var modelData
                required property int index
                x: 9
                y: root.yEsc + index * root.hEsc
                width: 28
                height: root.hEsc
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: {
                    if (containsMouse) {
                        const v = root.ventanasDe(modelData);
                        root.lee("Escritorio " + root.kanji(modelData), v.length ? v.map(t => Espada.nombreApp(t) || "ventana").join(" · ") : "vacío", 0);
                    } else
                        root.suelta();
                }
                onClicked: root.irA(index)
            }
        }
        Celda {
            id_: "esp"
            x: 9
            y: root.yEsp
            height: root.hMod
            ico: "capa"
            valor: root.especialVisible ? 1 : 0
            onEncima: si => si ? root.lee("Especial", root.especialVisible ? "abierto · clic lo cierra" : "cerrado · clic lo abre", 0) : root.suelta()
            onAccion: {
                Hypr.toggleSpecial(root.especialNombre.slice(8));
                root.lee("Especial", root.especialVisible ? "cerrado" : "abierto", 1500);
            }
        }
        Rectangle { x: 18; y: root.yEsp + root.hMod + root.mSep; width: 10; height: 1; color: root.hueso; opacity: 0.3 }
        Repeater {
            model: root.modos
            Celda {
                required property string modelData
                required property int index
                id_: modelData
                x: 9
                y: root.yMod + index * root.hMod
                height: root.hMod
                ico: root.infoGemas[modelData][0]
                valor: root.valorGema(modelData)
                mantener: root.infoGemas[modelData][2]
                colDiente: modelData === "musica" && Portada.hay ? Portada.color : root.hueso
                onEncima: si => si ? root.lee(root.infoGemas[modelData][1], root.textoGema(modelData) + (mantener ? " · mantén para cambiar" : ""), 0) : root.suelta()
                onAccion: {
                    root.accionGema(modelData);
                    root.lee(root.infoGemas[modelData][1], mantener ? "cambiando…" : root.textoGema(modelData), 1800);
                }
            }
        }
        Rectangle { x: 18; y: root.yVen - root.mSep - 1; width: 10; height: 1; color: root.hueso; opacity: 0.3 }

        // ventana + lector: renglón vertical (se lee de abajo hacia arriba)
        Item {
            id: tramo
            x: 9
            y: root.yVen
            width: 28
            height: root.hVen
            clip: true
            readonly property bool lista: (root.sobreVentana || root.bandejaAbierta) && !root.chica
            readonly property real altoTexto: lista ? Math.max(0, height - 92) : height
            Item {
                // el renglón girado −90°: su ancho es el alto del tramo
                x: 14 - width / 2
                y: (tramo.lista ? tramo.altoTexto / 2 + 2 : tramo.height / 2) - height / 2
                width: tramo.altoTexto - 4
                height: 28
                rotation: -90
                transformOrigin: Item.Center
                opacity: root.opLector
                Row {
                    id: renglon
                    anchors.centerIn: parent
                    spacing: 9
                    Text {
                        id: tApp
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, Math.max(0, tramo.altoTexto - 4))
                        elide: Text.ElideRight
                        text: root.muestraApp.toUpperCase()
                        font.family: "Anton"
                        font.pixelSize: 11
                        font.letterSpacing: 2.2
                        color: root.muestraLee ? root.hueso : root.eco
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !root.chica
                        width: Math.min(implicitWidth, Math.max(0, tramo.altoTexto - 4 - tApp.width - 9))
                        text: root.muestraTxt
                        elide: Text.ElideRight
                        font.family: "Inter"
                        font.weight: Font.Medium
                        font.pixelSize: 13
                        color: root.huesoAlto
                        style: Text.Outline
                        styleColor: Qt.rgba(0, 0, 0, 0.35)
                    }
                }
            }
            HoverHandler {
                onHoveredChanged: {
                    if (hovered) {
                        root.sobreVentana = true;
                        cierraLista.stop();
                    } else
                        cierraLista.restart();
                }
            }
            Timer {
                id: cierraLista
                interval: 250
                onTriggered: {
                    root.sobreVentana = false;
                    root.bandejaAbierta = false;
                }
            }
            // lista de ventanas (o de la bandeja): fichas de 22 px abajo
            Column {
                visible: tramo.lista
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                spacing: 5
                Repeater {
                    model: root.bandejaAbierta ? root.bandeja.slice(0, 4) : []
                    MouseArea {
                        id: fichaB
                        required property SystemTrayItem modelData
                        width: 22
                        height: 22
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: if (containsMouse) root.lee(modelData.title || modelData.id || "App", "clic: abrir · derecho: menú", 0)
                        onClicked: ev => {
                            if (ev.button === Qt.LeftButton)
                                modelData.activate();
                            else if (ev.button === Qt.MiddleButton)
                                modelData.secondaryActivate();
                            else if (modelData.hasMenu) {
                                const p = fichaB.mapToItem(null, fichaB.width + 4, 0);
                                modelData.display(QsWindow.window, p.x, p.y);
                            }
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: 3
                            color: "transparent"
                            border.width: 1
                            border.color: root.apagado
                        }
                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: 14
                            source: Icons.getTrayIcon(fichaB.modelData.id, fichaB.modelData.icon, fichaB.modelData.title)
                        }
                    }
                }
                Repeater {
                    model: root.bandejaAbierta ? [] : root.ventanasVisibles.slice(0, 4)
                    MouseArea {
                        id: ficha
                        required property var modelData
                        readonly property bool foco: modelData === root.alFrente
                        width: 22
                        height: 22
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: if (containsMouse) root.lee(Espada.nombreApp(modelData) || "Ventana", modelData.title || "—", 0)
                        onClicked: ev => {
                            if (ev.button === Qt.MiddleButton)
                                root.cerrar(modelData);
                            else
                                root.enfocar(modelData);
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: 3
                            color: ficha.foco ? root.hueso : "transparent"
                            border.width: ficha.foco ? 0 : 1
                            border.color: root.apagado
                        }
                        Ico {
                            anchors.centerIn: parent
                            tam: 13
                            nombre: Espada.icoApp(ficha.modelData?.lastIpcObject?.class ?? "")
                            color: ficha.foco ? root.tinta : root.hueso
                        }
                    }
                }
            }
        }
        Rectangle { x: 18; y: root.yVig - root.mSep - 1; width: 10; height: 1; color: root.hueso; opacity: 0.3 }
        Repeater {
            model: root.vigias
            Celda {
                required property string modelData
                required property int index
                id_: modelData
                x: 9
                y: root.yVig + root.vigias.slice(0, index).reduce((s, id) => s + root.hVig + (id === "temp" ? 10 : 0), 0)
                height: root.hVig + (modelData === "temp" ? 10 : 0)
                ico: root.infoGemas[modelData][0]
                valor: modelData === "temp" ? Math.min(root.valorGema("temp"), 2) : root.valorGema(modelData)
                onEncima: si => si ? root.lee(root.infoGemas[modelData][1], root.textoGema(modelData), 0) : root.suelta()
                onAccion: {
                    if (modelData === "apagado" && valor === 2) {
                        root.accionGema("apagado");
                        root.lee("Apagado", "cancelado", 2000);
                    } else
                        root.lee(root.infoGemas[modelData][1], root.textoGema(modelData), 4000);
                }
            }
        }


    // ════════════════════ la hoja corta ════════════════════
    Item {
        id: corta
        visible: root.listo && root.salidaC < 1
        width: 56
        height: root.hT
        y: root.golpe + 320 * root.salidaC

        Shape {
            width: 56
            height: root.hT
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.rgba(0.737, 0.761, 0.8, 0.42)
                strokeWidth: 1.6
                fillColor: "transparent"
                fillRule: ShapePath.OddEvenFill
                PathSvg { path: F.formaCorta(root.g, root.y0c) }
            }
            Acero {
                fillRule: ShapePath.OddEvenFill
                PathSvg { path: F.formaCorta(root.g, root.y0c) }
            }
            ShapePath {
                strokeColor: "transparent"
                fillColor: "#d6d2c7"
                PathSvg { path: `M4.5,${root.g.yb + 5} L10,${root.g.yb + 5} L10,${root.g.yEnd - 16} L4.5,${root.g.yEnd - 16} Z` }
            }
            ShapePath {
                strokeColor: "#77736a"
                strokeWidth: 0.8
                fillColor: "transparent"
                PathSvg { path: F.vueltas(4.5, 10, root.g.yb + 5, root.g.yEnd - 16) }
            }
        }

        // cuerpo de la hoja corta: clic / jalar = menú de lunas; derecho = bloquear
        MouseArea {
            x: 0
            y: root.y0c + 40
            width: 56
            height: root.g.yb - root.y0c - 40
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            property real y0: 0
            property bool jalo: false
            onContainsMouseChanged: !root.xe && (containsMouse ? root.lee("Menú", "clic o jalar: lunas · derecho: bloquear", 0) : root.suelta())
            onPressed: ev => {
                y0 = ev.y;
                jalo = false;
            }
            onPositionChanged: ev => {
                if (pressed && !jalo && ev.y - y0 >= 12) {
                    jalo = true;
                    root.menu();
                }
            }
            onClicked: ev => {
                if (jalo)
                    return;
                if (ev.button === Qt.RightButton)
                    root.bloquear();
                else
                    root.menu();
            }
        }

        // ── hora (hoja corta de los monitores grandes) ──
        Column {
            visible: !root.xe
            x: 5
            y: root.y0c + 72
            width: 42
            spacing: 0
            MouseArea {
                width: 42
                height: horaCol.height
                hoverEnabled: true
                onContainsMouseChanged: containsMouse ? root.lee(root.diaNombre, root.fechaLarga, 0) : root.suelta()
                onClicked: root.lee(root.diaNombre, root.fechaLarga, 3000)
                Column {
                    id: horaCol
                    width: 42
                    Text {
                        width: 42
                        horizontalAlignment: Text.AlignHCenter
                        text: String(Time.hours % 12 || 12)
                        font.family: "Anton"
                        font.pixelSize: 25
                        height: 25.5
                        verticalAlignment: Text.AlignVCenter
                        color: root.huesoAlto
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 3
                        topPadding: 3
                        bottomPadding: 2
                        Repeater {
                            model: 2
                            Rectangle {
                                width: 4
                                height: 4
                                color: Time.hours >= 12 ? root.hueso : "transparent"
                                border.width: 1
                                border.color: root.hueso
                            }
                        }
                    }
                    Text {
                        width: 42
                        horizontalAlignment: Text.AlignHCenter
                        text: (Time.minutes < 10 ? "0" : "") + Time.minutes
                        font.family: "Anton"
                        font.pixelSize: 25
                        height: 25.5
                        verticalAlignment: Text.AlignVCenter
                        color: root.huesoAlto
                    }
                    Item { width: 1; height: 5 }
                    Text {
                        width: 42
                        horizontalAlignment: Text.AlignHCenter
                        text: root.fechaCorta
                        font.family: "Inter"
                        font.weight: Font.DemiBold
                        font.pointSize: 4.875 // 6.5 px
                        font.letterSpacing: 1
                        color: root.apagado
                    }
                }
            }
        }
        // fila de marcas: red, Bluetooth, bandeja, grabación
        Row {
            visible: !root.xe
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: -2
            y: root.g.yb - 24
            spacing: 3
            Marca { nombre: "red"; hay: root.hayRed; tacha: !root.hayRed; onEncima: si => si ? root.lee("Red", root.textoRed, 0) : root.suelta(); onClic: root.abrirPopout("network", root.g.yb - 16) }
            Marca { nombre: "bt"; hay: root.hayBt; tacha: !root.adaptador?.enabled; onEncima: si => si ? root.lee("Bluetooth", root.textoBt, 0) : root.suelta(); onClic: root.abrirPopout("bluetooth", root.g.yb - 16) }
            Marca { nombre: "bandeja"; hay: false; onEncima: si => si ? root.lee("Bandeja", root.bandeja.length + (root.bandeja.length === 1 ? " app · clic: verlas" : " apps · clic: verlas"), 0) : root.suelta(); onClic: { root.bandejaAbierta = !root.bandejaAbierta; root.sobreVentana = false; } }
            Marca { nombre: "punto"; visible: Recorder.running; relleno: true; colorFijo: "transparent"; opacity: 0; onEncima: si => si ? root.lee("Grabando", "clic: detener", 0) : root.suelta(); onClic: Recorder.stop() }
        }
        // luna del menú en el hueco del aro
        MouseArea {
            visible: !root.xe
            x: 16
            y: root.g.yb + 4
            width: 24
            height: 58
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: containsMouse ? root.lee("Menú", "clic o jalar: lunas · derecho: bloquear", 0) : root.suelta()
            onClicked: ev => ev.button === Qt.RightButton ? root.bloquear() : root.menu()
            Shape {
                anchors.centerIn: parent
                width: 21
                height: 21
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: root.eco
                    PathSvg { path: F.creciente(10.5 * 11 / 12, 10.5, 9.5 * 21 / 24) }
                }
            }
        }

        // ── XENEON: todo en la hoja corta ──
        Item {
            visible: root.xe
            x: 5
            y: root.y0c + 100
            width: 42
            height: root.g.yb - root.y0c - 104
            Column {
                width: 42
                Item {
                    width: 42
                    height: root.ordenWs.length * 30
                    Lunas {
                        x: -5
                        width: 56
                        height: parent.height
                        visible: root.xe
                        modelo: root.xe ? root.modeloLunas : []
                        activo: root.activoWs
                        sinFoco: !root.conFoco
                        modo: TybwConf.lunas
                        celda: 30
                        cx: 26
                        dpr: root.dpr
                        mov: root.mov
                        urgOp: 1
                        onCambio: root.chispa()
                    }
                    Repeater {
                        model: root.xe ? root.ordenWs : []
                        MouseArea {
                            required property int index
                            y: index * 30
                            width: 42
                            height: 30
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.irA(index)
                        }
                    }
                }
                Celda {
                    id_: "esp"
                    ancho: 42
                    alcanceTrav: 47
                    height: 30
                    ico: "capa"
                    valor: root.especialVisible ? 1 : 0
                    onAccion: Hypr.toggleSpecial(root.especialNombre.slice(8))
                }
                Item { width: 42; height: 17; Rectangle { x: 16; y: 8; width: 10; height: 1; color: root.hueso; opacity: 0.3 } }
                // cuadrícula 2 × 2 con solo lo encendido (máx. 4; alerta en rojo)
                Grid {
                    readonly property var lit: root.modos.concat(root.vigias).filter(id => root.valorGema(id) > 0).slice(0, 4)
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: 2
                    rowSpacing: 2
                    height: Math.max(44, implicitHeight)
                    Repeater {
                        model: parent.lit
                        Item {
                            required property string modelData
                            width: 20
                            height: 20
                            Ico {
                                anchors.centerIn: parent
                                tam: 14
                                nombre: root.infoGemas[parent.modelData][0]
                                color: root.valorGema(parent.modelData) === 2 ? root.rojo : root.huesoAlto
                            }
                        }
                    }
                }
                Item { width: 42; height: 17; Rectangle { x: 16; y: 8; width: 10; height: 1; color: root.hueso; opacity: 0.3 } }
                Column {
                    width: 42
                    Text {
                        width: 42
                        horizontalAlignment: Text.AlignHCenter
                        text: String(Time.hours % 12 || 12)
                        font.family: "Anton"
                        font.pixelSize: 21
                        color: root.huesoAlto
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 3
                        topPadding: 2
                        bottomPadding: 2
                        Repeater {
                            model: 2
                            Rectangle {
                                width: 4
                                height: 4
                                color: Time.hours >= 12 ? root.hueso : "transparent"
                                border.width: 1
                                border.color: root.hueso
                            }
                        }
                    }
                    Text {
                        width: 42
                        horizontalAlignment: Text.AlignHCenter
                        text: (Time.minutes < 10 ? "0" : "") + Time.minutes
                        font.family: "Anton"
                        font.pixelSize: 21
                        color: root.huesoAlto
                    }
                }
            }
        }
        // XENEON: en el hueco del marco, en columna pegada al lomo: red, BT, bandeja, luna
        Column {
            visible: root.xe
            x: 9
            y: root.g.yb + 4
            width: 22
            spacing: 3
            Ico { anchors.horizontalCenter: parent.horizontalCenter; nombre: "red"; tam: 11; color: root.hayRed ? root.hueso : root.apagado; tacha: !root.hayRed }
            Ico { anchors.horizontalCenter: parent.horizontalCenter; nombre: "bt"; tam: 11; color: root.hayBt ? root.hueso : root.apagado; tacha: !root.adaptador?.enabled }
            Ico { anchors.horizontalCenter: parent.horizontalCenter; nombre: "bandeja"; tam: 11; color: root.apagado }
            Shape {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 15
                height: 15
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: root.eco
                    PathSvg { path: F.creciente(15 * 11 / 24, 7.5, 9.5 * 15 / 24) }
                }
            }
        }
    }

    component Marca: MouseArea {
        id: mk
        property string nombre: "red"
        property bool hay: false
        property bool tacha: false
        property bool relleno: false
        property color colorFijo: "transparent"
        signal clic
        signal encima(bool si)
        width: 13
        height: 16
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: encima(containsMouse)
        onClicked: clic()
        Ico {
            anchors.centerIn: parent
            nombre: mk.nombre
            tam: 11
            relleno: mk.relleno
            tacha: mk.tacha
            color: mk.colorFijo.a > 0 ? mk.colorFijo : mk.hay || mk.containsMouse ? root.hueso : root.apagado
        }
    }


    // ════════════════════ el filo, en su ventanita ════════════════════
    // Todo lo que se mueve mucho tiempo (color del bisel, respiración, destello y lenguas de trabajo, rayo, Getsuga,
    // chispa) va en una superficie aparte de 56 px, sin entrada (máscara vacía), encima de la barra. Así cada paso repinta
    // 56 × alto y no la ventana de los drawers del monitor entero (medido en el banco: destello en la ventana grande
    // ≈ 13 % de un núcleo por monitor; en la ventanita, ver LEEME.md).
    LazyLoader {
        active: root.listo
        PanelWindow {
            screen: root.screen
            anchors.left: true
            anchors.top: true
            implicitWidth: 56
            implicitHeight: Math.max(1, root.height)
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "tybw-filo"
            mask: Region {}
            Component.onCompleted: Hypr.extras.batchMessage([`eval hl.layer_rule({ match = { namespace = "tybw-filo" }, no_anim = true })`])

            Item {
                visible: !root.xe && root.salida < 1
                width: 56
                height: root.hT
                y: -root.hT * 1.02 * root.salida
                // bisel: el color del estado de Nero
                Shape {
                    width: 56
                    height: root.hT
                    preferredRendererType: Shape.CurveRenderer
                    opacity: root.opRespira
                    ShapePath {
                        strokeColor: "transparent"
                        fillColor: TybwConf.filo ? root.filo : "transparent"
                        PathSvg { path: F.formaBisel(root.g) }
                    }
                }
                Shape {
                    visible: !TybwConf.filo
                    width: 56
                    height: root.hT
                    preferredRendererType: Shape.CurveRenderer
                    BiselAcero {
                        PathSvg { path: F.formaBisel(root.g) }
                    }
                }
                // línea de luz pegada al bisel
                Shape {
                    width: 56
                    height: root.hT
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: Qt.rgba(1, 1, 1, 0.13)
                        strokeWidth: 1
                        fillColor: "transparent"
                        PathSvg { path: F.luzGrande(root.g) }
                    }
                }
                // destello de trabajo: copia del bisel en hueso alto, recortada a un tramo (6 % del alto) que baja en 2.4 s
                Item {
                    id: destello
                    readonly property real p: root.anima ? F.brillo((root.ahora % 2400) / 2400) : 0
                    visible: root.anima
                    // mover con Translate y no con «y»: cambiar y por cuadro costaba ~2 % por barra (medido en el banco)
                    readonly property real dy: root.hT * (0.10 + 0.64 * p)
                    transform: Translate { y: destello.dy }
                    width: 56
                    height: root.hT * 0.06
                    clip: true
                    Shape {
                        transform: Translate { y: -destello.dy }
                        width: 56
                        height: root.hT
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: Qt.rgba(root.eco.r, root.eco.g, root.eco.b, 0.5)
                            strokeWidth: 3
                            fillColor: "transparent"
                            PathSvg { path: F.formaBisel(root.g) }
                        }
                        ShapePath {
                            strokeColor: "transparent"
                            fillColor: Qt.rgba(1, 0.98, 0.94, 0.95)
                            PathSvg { path: F.formaBisel(root.g) }
                        }
                    }
                }
                // lenguas: 8 de 5 × 11 en eco, pegadas al filo, parpadean desfasadas 1.1 s
                Repeater {
                    model: root.anima ? [0.04, 0.16, 0.27, 0.4, 0.52, 0.63, 0.77, 0.9] : []
                    Shape {
                        id: lengua
                        required property real modelData
                        required property int index
                        readonly property real q: ((root.ahora / 1000 - (index * 0.37 % 1.1)) % 1.1 + 1.1) % 1.1 / 1.1
                        readonly property real k: {
                            const s = x => x * x * (3 - 2 * x);
                            return q < 0.45 ? s(q / 0.45) : s((1 - q) / 0.55);
                        }
                        x: 50
                        y: 170 + root.g.m + modelData * (root.g.yT0 - 170 - root.g.m)
                        width: 5
                        height: 11
                        opacity: 0.9 * k
                        preferredRendererType: Shape.CurveRenderer
                        transform: [
                            Scale {
                                origin.y: 11
                                yScale: 0.6 + 0.4 * lengua.k
                            },
                            Translate {
                                y: 3 * (1 - lengua.k)
                            }
                        ]
                        ShapePath {
                            strokeColor: "transparent"
                            fillColor: root.eco
                            PathSvg { path: F.LENGUA }
                        }
                    }
                }
                // alertas (valor 2): travesaño rojo con el ícono en blanco; late 30 s y se queda fijo
                Repeater {
                    model: root.xe ? [] : root.modos.concat(root.vigias).filter(id => root.valorGema(id) === 2)
                    Item {
                        id: al
                        required property string modelData
                        readonly property var c: root.celdaDe(modelData)
                        x: 9
                        y: c.y
                        width: 43
                        height: c.h
                        Shape {
                            y: 2
                            width: 43
                            height: al.height - 4
                            opacity: root.opLate
                            preferredRendererType: Shape.CurveRenderer
                            transform: Scale {
                                id: pega
                                origin.x: 43
                                xScale: 1
                            }
                            NumberAnimation {
                                running: root.mov
                                target: pega
                                property: "xScale"
                                from: 0
                                to: 1
                                duration: 180
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Espada.cFilo
                            }
                            ShapePath {
                                strokeColor: "transparent"
                                fillColor: root.rojo
                                PathSvg { path: `M9,0 L43,0 L43,${al.height - 4} L9,${al.height - 4} L0,${(al.height - 4) / 2} Z` }
                            }
                        }
                        Ico {
                            x: 14 - width / 2
                            y: al.height / 2 - height / 2 - (al.modelData === "temp" ? 5 : 0)
                            nombre: root.infoGemas[al.modelData][0]
                            tam: root.chica ? 15 : 17
                            color: "#ffffff"
                        }
                        Text {
                            visible: al.modelData === "temp"
                            x: 0
                            width: 28
                            horizontalAlignment: Text.AlignHCenter
                            y: al.height - 13
                            text: root.grados()
                            font.family: "Anton"
                            font.pointSize: 7.125 // 9.5 px
                            font.letterSpacing: 0.4
                            color: "#ffffff"
                        }
                    }
                }
                // escritorio urgente: contorno rojo que late 30 s (el kanji rojo ya lo pinta la luna)
                Repeater {
                    model: root.xe ? [] : root.modeloLunas.map((e, i) => e.urg ? i : -1).filter(i => i >= 0)
                    Shape {
                        required property int modelData
                        x: 23 - 13
                        y: root.yEsc + modelData * root.hEsc + root.hEsc / 2 - 13
                        width: 26
                        height: 26
                        opacity: root.opUrg
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: root.rojo
                            strokeWidth: 1.4
                            fillColor: "transparent"
                            PathSvg { path: "M13,1 A12,12 0 1 1 12.99,1 Z" }
                        }
                    }
                }
                // rayo del filo entre dos lunas (6 × 44, hueso alto)
                Rectangle {
                    visible: root.rayoK >= 0
                    x: 46
                    width: 6
                    height: 44
                    y: root.rayoDe - 22 + (root.rayoA - root.rayoDe) * Math.max(0, root.rayoK)
                    opacity: root.rayoK < 0 ? 0 : root.rayoK < 0.25 ? 0.95 * root.rayoK / 0.25 : root.rayoK > 0.75 ? 0.95 * (1 - root.rayoK) / 0.25 : 0.95
                    gradient: Gradient {
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 0.5; color: root.huesoAlto }
                        GradientStop { position: 1; color: "transparent" }
                    }
                }
            }
            Item {
                visible: root.salidaC < 1
                width: 56
                height: root.hT
                y: root.golpe + 320 * root.salidaC
                Shape {
                    width: 56
                    height: root.hT
                    preferredRendererType: Shape.CurveRenderer
                    opacity: root.opRespira
                    ShapePath {
                        strokeColor: "transparent"
                        fillColor: TybwConf.filo ? root.filo : "transparent"
                        PathSvg { path: F.biselCorta(root.g, root.y0c) }
                    }
                }
                Shape {
                    visible: !TybwConf.filo
                    width: 56
                    height: root.hT
                    preferredRendererType: Shape.CurveRenderer
                    BiselAcero {
                        PathSvg { path: F.biselCorta(root.g, root.y0c) }
                    }
                }
                Shape {
                    width: 56
                    height: root.hT
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: Qt.rgba(1, 1, 1, 0.13)
                        strokeWidth: 1
                        fillColor: "transparent"
                        PathSvg { path: F.luzCorta(root.g, root.y0c) }
                    }
                }
                // XENEON: el destello va por la corta (no hay grande)
                Item {
                    id: destelloX
                    readonly property real p: root.xe && root.anima ? F.brillo((root.ahora % 2400) / 2400) : 0
                    visible: root.xe && root.anima
                    readonly property real dy: root.y0c + 20 + (root.g.yb - root.y0c - 60) * p
                    transform: Translate { y: destelloX.dy }
                    width: 56
                    height: 28
                    clip: true
                    Shape {
                        transform: Translate { y: -destelloX.dy }
                        width: 56
                        height: root.hT
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: Qt.rgba(root.eco.r, root.eco.g, root.eco.b, 0.5)
                            strokeWidth: 3
                            fillColor: "transparent"
                            PathSvg { path: F.biselCorta(root.g, root.y0c) }
                        }
                        ShapePath {
                            strokeColor: "transparent"
                            fillColor: Qt.rgba(1, 0.98, 0.94, 0.95)
                            PathSvg { path: F.biselCorta(root.g, root.y0c) }
                        }
                    }
                }
            }
            // punto de grabación (late en el monitor que habla)
            Ico {
                visible: !root.xe && Recorder.running && root.salidaC < 1
                x: 28 - 2 - 30.5 + 48 + 1
                y: root.g.yb - 24 + 2.5 + root.golpe + 320 * root.salidaC
                nombre: "punto"
                tam: 11
                relleno: true
                color: root.rojo
                opacity: root.opRec
            }
            // ════════════════════ efímeros (capa 13) ════════════════════
            // Getsuga: media luna de hueso alto que baja con la panza por delante, resplandor en eco
            Shape {
                visible: root.getsugaK >= 0
                x: 19
                readonly property real de: root.xe ? root.y0c + 10 : 150 + root.g.m
                readonly property real a: root.xe ? root.g.yb - 40 : root.g.tip - 40
                y: de + (a - de) * Math.max(0, root.getsugaK)
                width: 32
                height: 24
                opacity: root.getsugaK < 0 ? 0 : root.getsugaK < 0.1 ? root.getsugaK / 0.1 : root.getsugaK > 0.9 ? (1 - root.getsugaK) / 0.1 : 1
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Qt.rgba(root.eco.r, root.eco.g, root.eco.b, 0.45)
                    strokeWidth: 4
                    joinStyle: ShapePath.RoundJoin
                    fillColor: "transparent"
                    PathSvg { path: F.GETSUGA }
                }
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: root.huesoAlto
                    PathSvg { path: F.GETSUGA }
                }
            }
            // chispa: cruz de 14 px en eco entre las dos puntas
            Item {
                visible: root.chispaK > 0
                x: 3
                y: (root.xe ? root.y0c - 7 : root.g.tip) + root.golpe
                width: 14
                height: 14
                readonly property real k: root.chispaK
                opacity: k < 0.4 ? k / 0.4 : (1 - k) / 0.6
                scale: k < 0.4 ? 0.2 + 0.9 * k / 0.4 : 1.1 - 0.5 * (k - 0.4) / 0.6
                rotation: k < 0.4 ? 45 * k / 0.4 : 45 + 35 * (k - 0.4) / 0.6
                Rectangle { x: 6; y: 0; width: 2; height: 14; radius: 1; color: root.eco }
                Rectangle { x: 0; y: 6; width: 14; height: 2; radius: 1; color: root.eco }
                Rectangle { x: 4; y: 4; width: 6; height: 6; radius: 3; color: Qt.rgba(root.eco.r, root.eco.g, root.eco.b, 0.35) }
            }
        }
    }
}
