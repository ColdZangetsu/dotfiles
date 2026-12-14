import QtQuick

// Lunas de escritorio de Zangetsu TYBW (ESPEC §1.1). Motor de modules/bar/components/workspaces/fable/EscritoriosLunas.qml
// + Base.qml (foco 0→1 en 0.24 s, suave, se hincha 7 %, inclinación −0.44 rad, creciente 0.10) con radio 12.5 y las dos
// variantes de la maqueta (lunaCalc): "fases" (llena, por omisión) y "eclipse".
// Un Canvas que se pinta SOLO al cambiar algo: el bucle (FrameAnimation) corre lo que dura el cambio y se duerme.
Item {
    id: b

    // [{ k: "一", o: true|false, urg: true|false }]
    property var modelo: []
    property int activo: -1
    property bool sinFoco: false
    property string modo: "fases"
    property real celda: 36
    property real cx: 23
    property real dpr: 1
    property bool mov: true
    property real urgOp: 1           // latido del urgente (lo da la barra; solo cambia mientras hay uno)
    property real sangre: 8

    readonly property real r: 12.5
    readonly property real crec: 0.10
    readonly property real inclina: -0.44
    readonly property real durFoco: 0.24

    property var foco: []
    property var ocup: []
    property bool quieto: true
    property bool listo: false

    signal cambio(int desde, int hacia)

    implicitHeight: modelo.length * celda

    function suave(x) {
        x = Math.max(0, Math.min(1, x));
        return x * x * (3 - 2 * x);
    }
    function cy(i) {
        return i * celda + celda / 2;
    }
    function ajusta() {
        const n = modelo.length;
        while (foco.length < n) {
            foco.push(foco.length === activo ? 1 : 0);
            ocup.push(modelo[ocup.length].o ? 1 : 0);
        }
        foco.length = n;
        ocup.length = n;
    }
    function fija() {
        ajusta();
        for (let i = 0; i < modelo.length; i++) {
            foco[i] = i === activo ? 1 : 0;
            ocup[i] = modelo[i].o ? 1 : 0;
        }
        quieto = true;
        lienzo.requestPaint();
    }
    function despierta() {
        if (!listo)
            return;
        ajusta();
        if (!mov)
            fija();
        else
            quieto = false;
    }
    property int previo: -1
    onActivoChanged: {
        if (!listo)
            return;
        const d = previo;
        previo = activo;
        if (d >= 0 && activo >= 0)
            cambio(d, activo);
        despierta();
    }
    onModeloChanged: despierta()
    onSinFocoChanged: lienzo.requestPaint()
    onModoChanged: lienzo.requestPaint()
    onUrgOpChanged: lienzo.requestPaint()
    onDprChanged: lienzo.requestPaint()
    Component.onCompleted: {
        listo = true;
        previo = activo;
        fija();
    }

    FrameAnimation {
        running: b.visible && !b.quieto
        onTriggered: b.avanza(Math.min(0.05, frameTime))
    }
    function avanza(dt) {
        let vivo = false;
        for (let i = 0; i < foco.length; i++) {
            const of = i === activo ? 1 : 0, oo = modelo[i].o ? 1 : 0;
            if (foco[i] !== of) {
                foco[i] = of > foco[i] ? Math.min(1, foco[i] + dt / durFoco) : Math.max(0, foco[i] - dt / durFoco);
                vivo = true;
            }
            if (ocup[i] !== oo) {
                ocup[i] = oo > ocup[i] ? Math.min(1, ocup[i] + dt / 0.22) : Math.max(0, ocup[i] - dt / 0.22);
                vivo = true;
            }
        }
        lienzo.requestPaint();
        if (!vivo)
            quieto = true;
    }

    function rgba(hex, a) {
        const c = Qt.color(hex);
        return Qt.rgba(c.r, c.g, c.b, a);
    }
    function fase(ctx, R, p) {
        const k = 2 * p - 1;
        ctx.beginPath();
        ctx.arc(0, 0, R, -Math.PI / 2, Math.PI / 2, true);
        for (let j = 1; j <= 16; j++) {
            const t = Math.PI / 2 - j * Math.PI / 16;
            ctx.lineTo(k * R * Math.cos(t), R * Math.sin(t));
        }
        ctx.closePath();
    }

    Canvas {
        id: lienzo
        x: 0
        y: -b.sangre
        width: b.width
        height: b.height + 2 * b.sangre
        renderTarget: Canvas.Image
        renderStrategy: Canvas.Cooperative
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onAvailableChanged: if (available) requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            ctx.translate(0, b.sangre);
            if (b.foco.length !== b.modelo.length)
                b.ajusta();
            const R = b.r, T = 2 * Math.PI, ecl = b.modo === "eclipse", sf = b.sinFoco;
            for (let i = 0; i < b.modelo.length; i++) {
                const e = b.modelo[i], fr = b.foco[i], f = b.suave(fr), o = b.ocup[i];
                const x = b.cx, y = b.cy(i);
                const pl = ecl ? Math.max(b.crec * o * (1 - f), 0.92 * Math.sin(Math.PI * fr)) : b.crec * o + (1 - b.crec * o) * f;
                const halo = ecl ? 0 : f * f;
                const cor = (ecl || sf) ? 0 : f;
                const eo = ecl ? f * (sf ? 0.4 : 1) : 0;
                const esc = 1 + 0.07 * Math.sin(Math.PI * fr);
                const urg = !!e.urg, ao = urg ? b.urgOp : 1;
                ctx.save();
                ctx.globalAlpha = ao;
                // halo frío (fases)
                if (halo > 0.004) {
                    const h = ctx.createRadialGradient(x, y, 0, x, y, 19);
                    h.addColorStop(0, b.rgba("#a9d4ff", 0.3 * halo));
                    h.addColorStop(0.6, b.rgba("#a9d4ff", 0.3 * halo));
                    h.addColorStop(1, b.rgba("#a9d4ff", 0));
                    ctx.fillStyle = h;
                    ctx.beginPath();
                    ctx.arc(x, y, 19, 0, T);
                    ctx.fill();
                }
                // resplandor de la corona (eclipse)
                if (eo > 0.004) {
                    const h = ctx.createRadialGradient(x, y, 0, x, y, 19);
                    h.addColorStop(0, b.rgba("#fffaf0", 0.6 * eo));
                    h.addColorStop(0.64, b.rgba("#fffaf0", 0.6 * eo));
                    h.addColorStop(0.8, b.rgba("#ffd9d0", 0.22 * eo));
                    h.addColorStop(1, b.rgba("#e0303a", 0));
                    ctx.fillStyle = h;
                    ctx.beginPath();
                    ctx.arc(x, y, 19, 0, T);
                    ctx.fill();
                }
                // corona roja (fases)
                if (cor > 0.004) {
                    ctx.fillStyle = b.rgba("#e0303a", cor);
                    ctx.beginPath();
                    ctx.arc(x - 0.4, y + 0.4, R + 0.8, 0, T);
                    ctx.fill();
                    ctx.strokeStyle = b.rgba("#ff2448", cor);
                    ctx.lineWidth = 0.9;
                    ctx.beginPath();
                    ctx.arc(x, y, R + 0.45, 0, T);
                    ctx.stroke();
                }
                // disco y contorno
                ctx.fillStyle = b.rgba("#05060a", 0.55 + 0.45 * Math.max(o, f));
                ctx.beginPath();
                ctx.arc(x, y, R, 0, T);
                ctx.fill();
                ctx.strokeStyle = urg ? b.rgba("#e0303a", 0.9) : b.rgba("#efe6d8", 0.13 + 0.09 * o);
                ctx.lineWidth = 1;
                ctx.beginPath();
                ctx.arc(x, y, R - 0.5, 0, T);
                ctx.stroke();
                // eclipse: filo rojo, anillo hueso y la perla
                if (eo > 0.004) {
                    ctx.strokeStyle = b.rgba("#e0303a", 0.85 * eo);
                    ctx.lineWidth = 0.8;
                    ctx.beginPath();
                    ctx.arc(x, y, R + 1.5, 0, T);
                    ctx.stroke();
                    ctx.strokeStyle = b.rgba("#fffaf0", eo);
                    ctx.lineWidth = 1.4;
                    ctx.beginPath();
                    ctx.arc(x, y, R + 0.3, 0, T);
                    ctx.stroke();
                    ctx.fillStyle = b.rgba("#fffaf0", eo);
                    ctx.beginPath();
                    ctx.arc(x - 9.3, y + 9.3, 1.8, 0, T);
                    ctx.fill();
                }
                // kanji sobre la sombra
                ctx.font = "17px 'Yuji Boku'";
                ctx.textAlign = "center";
                ctx.textBaseline = "alphabetic";
                const kc = urg ? "#e0303a" : ((o > 0.5 || f > 0.3) ? (f > 0.6 ? "#fffaf0" : "#efe6d8") : "#8a8f9c");
                const ko = urg ? 1 : Math.max(o > 0.5 ? 0.88 : 0.5, f);
                ctx.fillStyle = b.rgba(kc, ko);
                ctx.fillText(e.k, x, y + 6);
                // la luz y el kanji en tinta recortado a ella
                if (pl >= 0.004) {
                    ctx.save();
                    ctx.translate(x, y);
                    ctx.rotate(b.inclina);
                    ctx.scale(esc, esc);
                    b.fase(ctx, R, pl);
                    const lg = ctx.createLinearGradient(-12.5, -12.5, 7.5, 12.5);
                    lg.addColorStop(0, "#fffaf0");
                    lg.addColorStop(1, "#efe6d8");
                    ctx.fillStyle = lg;
                    ctx.globalAlpha = ao * (sf ? 0.55 : 1);
                    ctx.fill();
                    ctx.globalAlpha = ao;
                    ctx.clip();
                    ctx.scale(1 / esc, 1 / esc);
                    ctx.rotate(-b.inclina);
                    ctx.translate(-x, -y);
                    ctx.fillStyle = "#05060a";
                    ctx.fillText(e.k, x, y + 6);
                    ctx.restore();
                }
                ctx.restore();
            }
        }
    }
}
