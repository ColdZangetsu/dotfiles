import QtQuick
import QtQuick.Shapes
import qs.services

// 11-18 el ojo final de Nero: «la rendija» a color (Lyra; /mnt/Compartido/Nero/diseno-fable/ojo-logo-final:
// DISENO.md = geometría, capas y tiempos; ojo.js = prototipo de referencia). Misma caja (56 x 44, ranura centrada en
// y = 22) y misma interfaz que Ojo.qml (estado, eco, marco, dormido, sobrePomo, mira, dur, parpadea()).
// Interruptor: tsuka.json "ojoRendija": false -> vuelve Ojo.qml.
//
// Costo (DISENO §4 «lo caro»): sin Canvas; todo son Rectangle/Image ya pintados que solo mueven posición y opacidad.
// - Recorte rectangular (clip) y las esquinas redondas las tapa el aro del hueco pintado encima.
// - Ciclos de trabaja / escribió / escucha a 12 cuadros/s con un Timer (solo mientras algo se mueve), y se pausan como la hoja viva
//   (modo trabajo, 3 min sin actividad, barra retirada, pantalla completa) -> `pausa`.
// - En reposo (vigila) lo único que corre es el Timer del parpadeo automático (3.5-8 s), también en pausa con `pausa`.
// - Seguir al cursor: solo mientras el cursor está en la cabeza (como el ojo de antes).
Item {
    id: root

    property string estado: "vigila"
    property color eco: "#adc9ea"
    property color marco: "#b6c1ce"
    property bool dormido: false       // arranque y retirada: cerrado sin importar el estado (NO es el estado «duerme»)
    property bool sobrePomo: false
    property var mira: null            // [x, y] como en Tsuka.mirar (x -4..8, y -3..5) o null
    property int dur: Espada.dOjo      // compatibilidad con Ojo.qml (el arranque lo pone en 260)
    property bool pausa: false
    property real dpr: 1

    width: 56
    height: 44

    readonly property color hueso: Espada.hueso
    readonly property color alto: Espada.huesoAlto
    // 11-23 dos «dormidos» distintos: "duerme" = ranura CERRADA (arranque/retirada con `dormido`, o el estado duerme sin
    // sprite de Veo); "dormida" = el ESTADO real de Nero es duerme y hay rendija-duerme en veo.json -> la ranura se abre
    // y se la ve dormida (ojos cerrados en el video, sin parpadeo encima). Sin Veo ("neroVeo": false) = cerrada como antes.
    readonly property var artes: ({ duerme: "", dormida: "duerme", vigila: "vigila-lado", escucha: "escucha", trabaja: "trabaja", escribio: "escribio", juega: "juega" })
    readonly property bool hayDormida: !!NeroRecargada.hojaVeo("rendija-duerme")
    readonly property string meta: dormido ? "duerme" : (estado === "duerme" ? (hayDormida ? "dormida" : "duerme") : (artes[estado] !== undefined ? estado : "vigila"))
    readonly property bool encima: !!mira

    property string actual: "duerme"   // el estado que se está mostrando
    property string desde: "duerme"
    property string arte: "vigila-lado"
    property real tEntra: 0

    // los números del prototipo (ojo.js: this.p)
    property real h: 0
    property real cierre: 0
    property real mirada: 0
    property real brillo: -1
    property real linea: 0
    property real luz: 0
    property real estrella: 0
    property real vivo: 0
    property real sombra: 0.22
    property real ondas: 0
    property real fase: 0              // ms desde que abrió (solo avanza con los ciclos vivos)

    readonly property real hh: Math.max(0, h)
    readonly property real y0: 22 - hh / 2
    readonly property real yl: y0 + hh + 4.8
    readonly property bool vida: ciclo.running

    // mirada: el cursor manda; si no, la del ciclo (trabaja lee, escribió cabecea)
    property real cx: 0
    property real cy: 0
    readonly property real tx: mira ? Math.max(-1.6, Math.min(3, mira[0] * 0.42)) : cx
    readonly property real ty: mira ? Math.max(-1, Math.min(1.5, mira[1] * 0.32)) : cy
    property real px: tx
    property real py: ty
    Behavior on px { enabled: !root.vida || root.encima; NumberAnimation { duration: Espada.mov ? 180 : 0; easing.type: Easing.OutCubic } }
    Behavior on py { enabled: !root.vida || root.encima; NumberAnimation { duration: Espada.mov ? 180 : 0; easing.type: Easing.OutCubic } }

    // escala del arte: @1x en ASUS/LG, @2x en el XENEON (1.6)
    readonly property int esc: dpr > 1.05 ? 2 : 1
    function ruta(k: string): string {
        return k ? Qt.resolvedUrl(`../../assets/nero/ojo/ojo-${k}@${esc}x.png`) : "";
    }
    readonly property string cerrado: (esVeo || arte === "escribio" || arte === "juega") ? "" : ((arte === "vigila-lado" && mirada > 0.5) ? "vigila" : arte) + "-cerrados"

    // ── 11-22 sprite de Veo del estado (rendija-<estado> en NeroRecargada.veo, boceto registrar-veo.py) en lugar del arte
    // de SD; sin entrada, el arte de siempre. Se toca en RÁFAGAS: una ida y vuelta a 12 cuadros/s y luego quieta en el
    // cuadro 0 «cada» s (al azar entre los dos números de veo.json): cada cuadro repinta la barra entera (~3 ms), así que
    // en reposo no corre nada más que la cita (un Timer de un disparo). Sin parpadeo de SD encima (el video ya parpadea);
    // se pausa igual que los ciclos (juego, pantalla completa, modo trabajo, inactivo, retirada).
    readonly property string veoClave: arte ? "rendija-" + (arte === "vigila-lado" ? "vigila" : arte) : ""
    readonly property var hojaVeo: veoClave ? NeroRecargada.hojaVeo(veoClave) : null
    readonly property bool esVeo: !!hojaVeo
    property int veoPaso: 0
    property bool veoRafaga: false
    readonly property int veoCuadro: {
        if (!hojaVeo || !veoRafaga)
            return 0;
        const L = 2 * hojaVeo.n - 2, j = veoPaso % L;
        return j < hojaVeo.n ? j : L - j;
    }
    readonly property bool veoPuede: esVeo && Espada.mov && TsukaConf.ojoVivo && !pausa && visible && hh > 0.5
    onVeoPuedeChanged: {
        if (veoPuede) {
            citaVeo(700);
        } else {
            veoCitaT.stop();
            veoRafaga = false;
            veoPaso = 0;
        }
    }
    onVeoClaveChanged: {
        veoRafaga = false;
        veoPaso = 0;
        if (veoPuede)
            citaVeo(700);      // al cambiar de estado, la primera ráfaga casi de inmediato
    }
    function citaVeo(ms: real): void {
        veoCitaT.interval = Math.max(50, ms);
        veoCitaT.restart();
    }
    Timer {
        id: veoCitaT
        onTriggered: {
            if (!root.veoPuede)
                return;
            root.veoPaso = 0;
            root.veoRafaga = true;
        }
    }

    function mez(a: color, b: color, t: real): color {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1);
    }
    function va(t: real): real {
        return t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2;
    }
    readonly property color cLabio: mez(mez(marco, hueso, 0.55 * vivo), alto, 0.5 * estrella)
    readonly property color cLabioBajo: mez(mez(marco, "#000000", 0.45), hueso, 0.3 * vivo)
    readonly property color cPerno: mez(marco, "#000000", 0.55)

    // ── tweens (uno por número; espera + animación) ──
    component Tw: SequentialAnimation {
        id: t
        property QtObject blanco
        property string prop
        property real to
        property int ms
        property int espera
        property int curva: Easing.OutCubic
        PauseAnimation { duration: t.espera }
        NumberAnimation { target: t.blanco; property: t.prop; to: t.to; duration: t.ms; easing.type: t.curva; easing.overshoot: 1.9 }
    }
    Tw { id: aH; blanco: root; prop: "h" }
    Tw { id: aMirada; blanco: root; prop: "mirada" }
    Tw { id: aBrillo; blanco: root; prop: "brillo" }
    Tw { id: aLinea; blanco: root; prop: "linea" }
    Tw { id: aLuz; blanco: root; prop: "luz" }
    Tw { id: aEstrella; blanco: root; prop: "estrella" }
    Tw { id: aVivo; blanco: root; prop: "vivo" }
    Tw { id: aSombra; blanco: root; prop: "sombra" }
    Tw { id: aOndas; blanco: root; prop: "ondas" }

    // tw(anim, a, ms[, curva[, espera]]): curva/espera opcionales (sin tipo: Easing.Linear = 0 nunca se usa aquí)
    function tw(a, to, ms, curva, espera): void {
        a.stop();
        if (!Espada.mov || (ms <= 0 && !espera)) {
            root[a.prop] = to;
            return;
        }
        a.to = to;
        a.ms = ms;
        a.curva = curva || Easing.OutCubic;
        a.espera = espera || 0;
        a.start();
    }

    function alto_(): real {
        return actual === "vigila" && encima ? 15 : ({ duerme: 0, dormida: 20, vigila: 9.5, escucha: 20, trabaja: 20, escribio: 20, juega: 20 })[actual];
    }
    function despierta(): bool {
        return actual !== "duerme" && actual !== "dormida" && (actual !== "vigila" || encima);
    }

    onMetaChanged: pon(meta)
    Component.onCompleted: pon(meta)

    function pon(e: string): void {
        if (e === actual)
            return;
        desde = actual;
        actual = e;
        tAbre.stop();
        parpadeo.stop();
        doble.stop();
        cierre = 0;
        tw(aLinea, 0, 120);
        tw(aLuz, 0, 160);
        tw(aEstrella, 0, 120);
        tw(aOndas, 0, 120);
        if (e === "duerme") {
            tw(aH, 0, 200, Easing.InQuad);
            tw(aVivo, 0, 200);
            return;
        }
        if (h < 0.5 || !Espada.mov) {
            abre();
        } else {
            tw(aH, 0, 110, Easing.InQuad);
            tAbre.restart();
        }
    }
    Timer {
        id: tAbre
        interval: 150
        onTriggered: root.abre()
    }
    function abre(): void {
        const e = actual;
        arte = artes[e] || "vigila-lado";
        aMirada.stop();
        mirada = e === "vigila" && encima ? 1 : 0;
        tEntra = Date.now();
        fase = 0;
        cx = 0;
        cy = 0;
        const deDuerme = desde === "duerme";
        tw(aH, alto_(), deDuerme ? 260 : 240, deDuerme ? Easing.OutCubic : Easing.OutBack);
        tw(aVivo, despierta() ? 1 : 0, 160);
        tw(aSombra, despierta() ? 0.04 : 0.22, 200);
        aBrillo.stop();
        brillo = -1;
        if (Espada.mov)
            tw(aBrillo, 1, 420, Easing.InOutQuad, 60);
        if (e === "trabaja") {
            tw(aLinea, 1, 260, Easing.OutCubic, 200);
            tw(aLuz, 1, 320, Easing.OutCubic, 120);
        } else if (e === "escribio") {
            tw(aEstrella, 1, 300, Easing.OutBack, 180);
        } else if (e === "escucha") {
            tw(aOndas, 1, 200, Easing.OutCubic, 160);
        }
    }

    // cursor en el pomo: en vigila abre más (15) y te voltea a ver
    onEncimaChanged: {
        if (actual === "duerme")
            return;
        tw(aVivo, despierta() ? 1 : 0, 160);
        tw(aSombra, despierta() ? 0.04 : 0.22, 200);
        if (actual === "vigila" && !tAbre.running) {
            tw(aH, alto_(), encima ? 160 : 220);
            tw(aMirada, encima ? 1 : 0, encima ? 140 : 220, Easing.InOutQuad);
        }
    }

    // ── parpadeo: párpados de verdad (imagen de ojos cerrados encima) ──
    function parpadea(dos: bool): void {
        if (!Espada.mov || !cerrado || actual === "duerme" || actual === "dormida" || actual === "escribio" || tAbre.running)
            return;
        tParp = Date.now();
        parpadeo.restart();
        if (dos)
            doble.restart();
    }
    // Con Timer y no con NumberAnimation: en el render loop «threaded» cualquier animación de QML en marcha hace que
    // TODAS las ventanas del shell (≈25 en 3 monitores) repinten cada cuadro (medido en el banco: el parpadeo con
    // animación costaba ≈5 % de CPU en reposo; con Timer solo repinta la ventana de la barra unos 15 cuadros).
    property real tParp: 0
    Timer {
        id: parpadeo
        interval: 33
        repeat: true
        onTriggered: {
            const t = Date.now() - root.tParp;
            if (t >= 250) {
                root.cierre = 0;
                stop();
                return;
            }
            root.cierre = t < 70 ? Math.pow(t / 70, 2) : t < 120 ? 1 : Math.pow(1 - (t - 120) / 130, 3);
        }
    }
    Timer {
        id: doble
        interval: 300
        onTriggered: root.parpadea(false)
    }
    // automático cada 3.5-8 s al azar (15 % doble). Es el único costo en reposo; se pausa como la hoja viva.
    Timer {
        id: citaParpadeo
        running: Espada.mov && TsukaConf.ojoParpadeo && !root.pausa && root.visible && root.actual !== "duerme" && root.actual !== "dormida" && root.actual !== "escribio"
        repeat: true
        interval: 3500 + Math.random() * 4500
        onTriggered: {
            root.parpadea(Math.random() < 0.15);
            interval = 3500 + Math.random() * 4500;
        }
    }

    // ── ciclos (trabaja, escribió, escucha) a 12 cuadros/s ──
    Timer {
        id: ciclo
        interval: 83
        repeat: true
        running: Espada.mov && TsukaConf.ojoVivo && !root.pausa && root.visible && root.hh > 0.5 && (root.esVeo ? root.veoRafaga : (root.actual === "trabaja" || root.actual === "escribio" || root.actual === "escucha"))
        onTriggered: root.paso()
        onRunningChanged: if (!running) {
            root.cx = 0;
            root.cy = 0;
        }
    }
    // Cada cuadro de la ventana de la barra cuesta ~3 ms de CPU (se repinta entera), así que el Timer solo toca
    // propiedades cuando algo se ve moverse: trabaja = los primeros 1.25 s de cada ciclo de 2.6 s (barrido y lectura),
    // escribió = 0.65 s de cada 2.4 s (destello y cabeceo), escucha = rayitas a 6 cuadros/s. El resto del ciclo, quieto.
    property bool tickPar: false
    function paso(): void {
        const f = Date.now() - tEntra;
        if (esVeo) {
            fase = f;
            if (++veoPaso >= 2 * hojaVeo.n - 2) {
                veoPaso = 0;
                veoRafaga = false;
                const c = hojaVeo.cada || [45, 120];
                citaVeo(1000 * (c[0] + Math.random() * (c[1] - c[0])));
            }
            return;
        }
        if (actual === "trabaja" && f > 500 && (f - 500) % 2600 >= 1250)
            return;
        if (actual === "escribio" && f > 600 && (f - 600) % 2400 >= 650)
            return;
        if (actual === "escucha") {
            tickPar = !tickPar;
            if (tickPar)
                return;
        }
        fase = f;
        let x = 0, y = 0;
        if (actual === "trabaja" && f > 500) {
            const c = (f - 500) % 2600;
            x = c < 300 ? -0.9 : c < 600 ? 0 : c < 900 ? 0.9 : 0;
            y = 0.5;
        }
        if (actual === "escribio" && f > 600) {
            const c = (f - 600) % 2400;
            if (c < 240)
                y += Math.sin(c / 240 * Math.PI) * 0.9;
        }
        const k = 1 - Math.exp(-ciclo.interval / 90);
        cx = Math.abs(x - cx) < 0.02 ? x : cx + (x - cx) * k;
        cy = Math.abs(y - cy) < 0.02 ? y : cy + (y - cy) * k;
    }
    // trabaja: barrido de la línea; escribió: pulso y giro del destello
    readonly property real cBarr: (fase - 500) % 2600
    readonly property bool hayBarr: vida && actual === "trabaja" && linea > 0.9 && fase > 500 && cBarr < 900
    readonly property real qDest: (fase - 600) % 2400
    readonly property bool hayPulso: vida && actual === "escribio" && fase > 600 && qDest < 520
    readonly property real pulso: hayPulso ? Math.sin(qDest / 520 * Math.PI) : 0
    readonly property real giro: hayPulso ? 90 * va(qDest / 520) : 0

    // ════════ capas (de atrás hacia adelante) ════════
    Item {
        id: ranura
        x: 4
        y: root.y0
        width: 48
        height: root.hh
        clip: true
        visible: root.hh > 0.05

        Rectangle {
            anchors.fill: parent
            color: "#020305"
        }
        // 2 · el arte (con su margen para moverse)
        Item {
            x: -4 + root.px
            y: 10 - root.y0 + root.py
            width: 56
            height: 24
            Image {
                anchors.fill: parent
                source: root.esVeo ? "" : root.ruta(root.arte)
                sourceSize: Qt.size(56 * root.esc, 24 * root.esc)
                smooth: true
                asynchronous: false
            }
            Image {
                anchors.fill: parent
                source: root.arte === "vigila-lado" && !root.esVeo ? root.ruta("vigila") : ""
                sourceSize: Qt.size(56 * root.esc, 24 * root.esc)
                smooth: true
                asynchronous: false
                opacity: root.mirada
                visible: opacity > 0.003
            }
            Image {
                anchors.fill: parent
                source: root.ruta(root.cerrado)
                sourceSize: Qt.size(56 * root.esc, 24 * root.esc)
                smooth: true
                asynchronous: false
                opacity: root.cierre
                visible: opacity > 0.003 && !!root.cerrado
            }
            // Veo: la hoja de sprites recortada al cuadro de este instante
            Item {
                anchors.fill: parent
                visible: root.esVeo
                clip: true
                Image {
                    readonly property var hj: root.hojaVeo
                    x: hj ? -(root.veoCuadro % hj.cols) * 56 : 0
                    y: hj ? -Math.floor(root.veoCuadro / hj.cols) * 24 : 0
                    width: hj ? hj.cols * 56 : 0
                    height: hj ? Math.ceil(hj.n / hj.cols) * 24 : 0
                    source: root.esVeo ? NeroRecargada.rutaVeo(root.veoClave, root.esc, false) : ""
                    smooth: true
                    asynchronous: false
                    cache: true
                }
            }
        }
        // 3 · luz del monitor (trabaja), titila ±22 % con el ciclo
        Rectangle {
            y: 10 - root.y0
            width: 48
            height: 24
            visible: root.luz > 0.01
            opacity: root.luz * 0.3      // sin el titileo de ±22 % del prototipo (DISENO §4: lo primero que se quita)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(root.eco, 0) }
                GradientStop { position: 0.25; color: Qt.alpha(root.eco, 0) }
                GradientStop { position: 1; color: Qt.alpha(root.eco, 0.85) }
            }
        }
        // 4 · velo
        Rectangle {
            y: 10 - root.y0
            width: 48
            height: 24
            color: "#05060a"
            opacity: root.sombra
        }
        // 5 · sombra del labio y de los lados
        Rectangle {
            width: 48
            height: Math.min(root.hh, 5.5)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.78) }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0) }
            }
        }
        Rectangle {
            y: 10 - root.y0
            width: 48
            height: 24
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.7) }
                GradientStop { position: 0.09; color: Qt.rgba(0, 0, 0, 0) }
                GradientStop { position: 0.91; color: Qt.rgba(0, 0, 0, 0) }
                GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.7) }
            }
        }
        // 6 · brillo que cruza al abrir (banda de 13 px inclinada -24°)
        Item {
            x: -4
            y: -root.y0
            visible: root.brillo > -1 && root.brillo < 1
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -0.4452, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
            Rectangle {
                x: 20 + root.brillo * 52
                y: 8
                width: 13
                height: 28
                opacity: 0.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(root.alto, 0) }
                    GradientStop { position: 0.5; color: Qt.alpha(root.alto, 0.5) }
                    GradientStop { position: 1; color: Qt.alpha(root.alto, 0) }
                }
            }
        }
    }
    // 1 · el hueco negro, como aro encima del recorte: redondea las esquinas de la ranura (radio min(4, h/2))
    Rectangle {
        x: 2.5
        y: root.y0 - 1.5
        width: 51
        height: root.hh + 3
        radius: Math.min(4, root.hh / 2) + 1.5
        color: root.hh > 0.05 ? "transparent" : "#020305"
        border.width: 1.5
        border.color: "#020305"
    }

    // 7 · labios y pernos (color del marco; despierta se aclaran hacia hueso)
    Rectangle {
        x: 3.4
        y: root.y0 - 2.5
        width: 49.2
        height: 2.6
        radius: 1.3
        color: "#000000"
        opacity: 0.6
    }
    Rectangle {
        x: 4
        y: root.y0 - 2.6
        width: 48
        height: 1.7
        radius: 0.85
        color: root.cLabio
    }
    Rectangle {
        x: 6
        y: root.y0 - 2.5
        width: 44
        height: 0.45
        radius: 0.2
        color: root.alto
        opacity: 0.25 + 0.3 * root.vivo
    }
    Rectangle {
        x: 5
        y: root.y0 + root.hh + 0.9
        width: 46
        height: 1
        radius: 0.5
        color: root.cLabioBajo
    }
    Repeater {
        model: [3.1, 52.9]
        Item {
            required property real modelData
            Rectangle {
                x: parent.modelData - 1.5
                y: 22 - 1.5
                width: 3
                height: 3
                radius: 1.5
                color: root.cPerno
                border.width: 0.5
                border.color: "#000000"
            }
            Rectangle {
                x: parent.modelData - 0.3 - 0.35
                y: 21.7 - 0.35
                width: 0.7
                height: 0.7
                radius: 0.35
                color: root.alto
                opacity: 0.55
            }
        }
    }

    // 8 · trabaja: línea del eco que crece del centro + barrido claro
    Rectangle {
        readonly property real w: 18 * root.linea
        visible: root.linea > 0.02
        x: 28 - w - 0.7
        y: root.yl - 0.7
        width: 2 * w + 1.4
        height: 1.4
        radius: 0.7
        color: root.eco
    }
    Rectangle {
        readonly property real cx: 10 + 36 * root.va(Math.max(0, Math.min(1, root.cBarr / 900)))
        readonly property real a: Math.max(10, cx - 4)
        readonly property real b: Math.min(46, cx + 4)
        visible: root.hayBarr
        x: a - 0.7
        y: root.yl - 0.7
        width: Math.max(0, b - a) + 1.4
        height: 1.4
        radius: 0.7
        color: root.alto
        opacity: Math.sin(Math.max(0, Math.min(1, root.cBarr / 900)) * Math.PI)
    }
    // escucha: tres rayitas bajo la ranura
    Repeater {
        model: 3
        Rectangle {
            required property int index
            readonly property real r: (1.4 + 1.6 * (0.5 + 0.5 * Math.sin((root.vida ? root.fase / 260 : 0) + index * 1.9))) * root.ondas
            visible: root.ondas > 0.02
            x: 22 + index * 6 - 0.5
            y: root.yl - r / 2 + 0.6 - 0.5
            width: 1
            height: r + 1
            radius: 0.5
            color: root.hueso
            opacity: root.ondas * 0.8
        }
    }
    // escribió: halo del eco y destello de 4 puntas (dos estrellas)
    Item {
        id: destello
        readonly property real ex: 8.2
        readonly property real ey: root.y0 + 0.2
        visible: root.estrella > 0.02
        Shape {
            x: destello.ex - 7.5
            y: destello.ey - 7.5
            width: 15
            height: 15
            opacity: root.estrella * (0.5 + 0.4 * root.pulso)
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"
                fillGradient: RadialGradient {
                    centerX: 7.5
                    centerY: 7.5
                    centerRadius: 7.5
                    focalX: 7.5
                    focalY: 7.5
                    GradientStop { position: 0; color: Qt.alpha(root.eco, 0.9) }
                    GradientStop { position: 0.45; color: Qt.alpha(root.eco, 0.35) }
                    GradientStop { position: 1; color: Qt.alpha(root.eco, 0) }
                }
                PathAngleArc { centerX: 7.5; centerY: 7.5; radiusX: 7.5; radiusY: 7.5; startAngle: 0; sweepAngle: 360 }
            }
        }
        Repeater {
            model: [[0, 0, 3.9, 1.2, 1, 1], [6.2, -3.4, 1.5, 0.5, -1, 0.9]]
            Item {
                required property var modelData
                x: destello.ex + modelData[0]
                y: destello.ey + modelData[1]
                rotation: root.giro * modelData[4]
                scale: (modelData[2] + modelData[3] * root.pulso) * root.estrella
                opacity: modelData[5]
                Shape {
                    x: -1
                    y: -1
                    width: 2
                    height: 2
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: "transparent"
                        fillColor: root.alto
                        PathSvg { path: "M1 0Q1.12 .88 2 1Q1.12 1.12 1 2Q.88 1.12 0 1Q.88 .88 1 0Z" }
                    }
                }
            }
        }
    }
}
