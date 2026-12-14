pragma ComponentBehavior: Bound

import QtQuick
import qs.services

// 11-19 «Nero recargada»: Nero chiquita asomada DENTRO de la placa del ojo (Lyra; diseño final y fuente de verdad:
// /mnt/Compartido/Nero/diseno-fable/nero-juega-recargada/final/ — final.html, nero-juega.js = prototipo canvas, assets/rig.js).
// Port del títere de nero-juega.js: mismas capas, pivotes, curvas y tiempos. Las medidas van en px de la PLACA del
// prototipo: LG/ASUS = px lógicos (la placa empieza en y = 0 de la barra, el ojo de hoy en y = 14); XENEON = px FÍSICOS
// (escala 1.6): todo el árbol se pinta escalado 1/1.6 para que sus capas @1x caigan 1:1 en el panel.
//
// Costo («lo caro» de la página):
//  - Va en su propia ventanita (Tsuka.qml, capa Top, 56 × 96) y SOLO con Timer, nada de NumberAnimation/Behavior
//    (una animación de QML repinta las ~25 ventanas del shell). Respirar = 4 cuadros/s; gestos = 24 cuadros/s
//    mientras algo se mueve; los resortes de ahoge/plumas son la misma física del prototipo, pero solo se calculan
//    en esos cuadros.
//  - Degradados (resplandor del hueco y luz del juego) pintados una vez en PNG (assets/nero/recargada/luz); el titileo
//    es solo su opacidad y va en los mismos cuadros de la respiración (no agrega repintados).
//  - Fija (pantalla completa), pausa (modo trabajo, 3 min sin uso, bloqueo, barra retirada) y rendija: 0 Timers.
//  - Las dos poses del ASUS: solo una cargada; se cambia con la rendija cerrada.
Item {
    id: root

    // ── lo que da Tsuka ──
    property string base: "lg"            // lg | asus | xe (monitor)
    property string modo: "rendija"       // lo que pide NeroRecargada.situacion: rendija | chismosa | fija | desprecio | musica | musicaFija
    property bool pausa: false
    property string arteHoy: "juega"      // lo que muestra la rendija de hoy (Rendija.qml) cuando ella está adentro
    property real altoHoy: 20             // alto de esa rendija en px lógicos
    readonly property real altoP: altoHoy * k
    property real dpr: 1
    // colores de la rendija de hoy (para entregarle la placa sin brinco)
    property color cLabioHoy: "#e8decc"
    property color cLabioBajoHoy: "#8f8a80"
    property color cPernoHoy: "#3a3630"
    property real veloHoy: 0.22

    // ── lo que lee Tsuka ──
    property bool ocupa: false            // la ventanita se necesita (ella afuera o a medio entrar/salir)

    readonly property bool esXe: base === "xe"
    readonly property real k: esXe ? 1.6 : 1                    // px de la placa por px lógico
    width: (esXe ? 92 : 60) / k
    height: (esXe ? 80 : 96) / k

    readonly property string cHueso: "#e8decc"
    readonly property string cNegro: "#020305"

    // geometría del prototipo (mon + assets/rig.js)
    readonly property var mon: ({
            lg: { ranura: [4, 26, 48, 20], ventana: [4, 14, 48, 51], arte: [0, 24, 56, 24], labio: 1.7, radio: 4, pernos: [[3.1, 36], [52.9, 36]], lado: 1, lienzo: [64, 78], margen: 8, asoma: [2.6, -1.2, 3.2], mete: 30, espia: 0.48, luz: "lg", piv: { codo: [43.42, 71.0], ahoge: [39.22, 16.68], pluma: [26.76, 24.52] } },
            asus: { ranura: [4, 26, 48, 20], ventana: [4, 14, 48, 51], arte: [0, 24, 56, 24], labio: 1.7, radio: 4, pernos: [[3.1, 36], [52.9, 36]], lado: 1, lienzo: [64, 78], margen: 8, asoma: [1.3, -0.9, 0], mete: 0, espia: 0, cachada: "rubor", luz: "asus", piv: { cuello: [33.83, 42.87], ahoge: [38.08, 9.73] } },
            asus2: { ranura: [4, 26, 48, 20], ventana: [4, 14, 48, 51], arte: [0, 24, 56, 24], labio: 1.7, radio: 4, pernos: [[3.1, 36], [52.9, 36]], lado: 1, lienzo: [64, 88], margen: 8, asoma: [1.3, -0.4, 0], hmph: [0, 1.1, 0], mete: 0, espia: 0, cachada: "rubor", sinMira: true, simple: true, parpadeo: 1.5, luz: "asus", piv: { base: [32, 59] } },
            asus3: { ranura: [4, 26, 48, 20], ventana: [4, 14, 48, 51], arte: [0, 24, 56, 24], labio: 1.7, radio: 4, pernos: [[3.1, 36], [52.9, 36]], lado: 1, lienzo: [64, 88], margen: 8, asoma: [1.3, -0.4, 0], hmph: [0, 1.1, 0], mete: 0, espia: 0, cachada: "rubor", sinMira: true, simple: true, parpadeo: 1.5, luz: "asus", piv: { base: [32, 59] } },   // 11-22 pose 3 (cara entre las manos): SOLO sprite de Veo (sin títere; NeroRecargada.posesAsus la saca si no está registrada)
            st: { ranura: [4, 26, 48, 20], ventana: [4, 14, 48, 51], arte: [0, 24, 56, 24], labio: 1.7, radio: 4, pernos: [[3.1, 36], [52.9, 36]], lado: 1, lienzo: [64, 88], margen: 8, asoma: [0, 1, 1.2], hmph: [-1.6, -0.6, -4], mete: 0, espia: 0, simple: true, sinLuz: true, luz: "st", piv: { base: [32, 59] } },
            xe: { ranura: [6, 19, 77, 32], ventana: [6, 12, 77, 54], arte: [-0.3, 15.8, 89.6, 38.4], labio: 2.7, radio: 6, pernos: [[4.6, 35], [84.4, 35]], lado: -1, lienzo: [97, 80], margen: 10, asoma: [-3.4, -2.2, -2.6], mete: 30, espia: 0.5, luz: "xe", manos: true, piv: { cuello: [50.24, 65.47], ahoge: [61.97, 14.16], pluma1: [35.95, 21.85], pluma2: [77.73, 35.78] } }
        })

    property string variante: base        // lg | asus | asus2 | asus3 | xe | st | mu (música: sprite de Veo con la geometría del monitor)
    readonly property bool esMu: variante === "mu"
    readonly property var m: (esMu ? mon[base] : mon[variante]) ?? mon.lg
    readonly property var ven: m.ventana
    readonly property var ran: m.ranura
    readonly property real lab: m.labio
    // escala de las capas: XENEON ya está en px físicos (1:1); LG/ASUS según el monitor
    readonly property int esc: esXe ? 1 : (dpr <= 1.05 ? 1 : 2)
    function capa(n: string): string {
        return n ? Qt.resolvedUrl(`../../assets/nero/recargada/${variante}/${n}@${esc}x.png`) : "";
    }
    function luzPng(n: string): string {
        return Qt.resolvedUrl(`../../assets/nero/recargada/luz/${n}-${m.luz}@${esc}x.png`);
    }
    function ojoHoy(a: string): string {
        if (!a)
            return "";
        // 11-22: si la rendija de ese estado ya es de Veo, su primer cuadro (así no brinca al salir/entrar)
        const cv = "rendija-" + (a === "vigila-lado" ? "vigila" : a);
        if (NeroRecargada.hojaVeo(cv))
            return NeroRecargada.rutaVeo(cv, esXe ? 2 : esc, true);
        return Qt.resolvedUrl(`../../assets/nero/ojo/ojo-${a}@${esXe ? 2 : esc}x.png`);
    }

    // ── 11-22 sprites de Veo (videos de Gemini) en lugar del títere, donde haya uno registrado (NeroRecargada.veo) ──
    // chismosa-<pose> (lg | asus | asus2 | asus3 | xe): anima en «chismosa», su -fija en «fija»; desprecio-<lg|asus>: anima en
    // «desprecio». Mientras se ve el sprite el títere no corre (sin respirar, sin asomadas ni parpadeos: el video ya los trae);
    // cuesta lo mismo que la Nero de música (+ ~0.7 % de núcleo por placa animada; fija/pausa 0).
    function claveVeo(pose: string): string {
        if (pose === "st")
            return "desprecio-" + base;
        return pose === "lg" || pose === "asus" || pose === "asus2" || pose === "asus3" || pose === "xe" ? "chismosa-" + pose : "";
    }
    readonly property string veoClave: esMu ? "" : claveVeo(variante)
    readonly property var hojaVeo: veoClave ? NeroRecargada.hojaVeo(veoClave) : null
    readonly property bool esVeo: !!hojaVeo

    // ── estado (this.p del prototipo) ──
    property real y0: ran[1]
    property real y1: ran[1] + ran[3]
    property real sube: 0
    property real asoma: 0
    property real mete: 0
    property real mano: 0
    property real vida: 1
    property real luz: 1
    property real toque: 0
    property real hoy: 1
    property real rubor: 0
    property real hmph: 0
    property string exp: ""               // "" | medio | cerrado | mira
    property bool fuera: false
    property bool viva: false
    property string modoActual: "rendija"
    property real libreEn: 0              // hasta cuándo está ocupada en un gesto o cambio (ms)
    // derivados de cada cuadro
    property real resp: 0
    property real angA: 0
    property real angB: 0
    property real titila: 0.75

    readonly property real hh: Math.max(0, y1 - y0)
    readonly property real sube0: (1 - sube) * (ven[3] + 6)
    readonly property real subeY: sube0 + (variante === "asus" ? 0 : mete * m.mete)
    readonly property bool enHoy: hoy > 0.5

    // ════════ motor: tweens + agenda con UN Timer (port de a()/espera()/corta()) ════════
    property var tws: []
    property var agenda: []
    property int gen: 0
    property real ant: 0
    property real reloj: 0
    property real antX: 0
    property var res: ({ a: 0, va: 0, b: 0, vb: 0 })
    // cuadros: cada uno cuesta lo mismo sin importar el tamaño de la ventana (~2 ms de CPU, sincronizar y pintar),
    // así que se cuentan: gestos a 24/s; respirar/titilar (±0.5 px, ±1.2°) a 4/s, que a ese tamaño ya se ve continuo
    readonly property int fRapido: 42
    readonly property int fLento: 250

    function curva(c: string, t: real): real {
        switch (c) {
        case "lin": return t;
        case "in": return t * t * t;
        case "io": return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
        case "back": { const k = 1.9; return 1 + (k + 1) * Math.pow(t - 1, 3) + k * Math.pow(t - 1, 2); }
        default: return 1 - Math.pow(1 - t, 3);
        }
    }
    // a(prop, to, ms, curva): empieza AHORA (desde la agenda); quita el tween anterior del mismo número
    function a(prop: string, to: real, ms: real, c: string): void {
        tws = tws.filter(t => t.prop !== prop);
        if (ms <= 0) {
            root[prop] = to;
            return;
        }
        tws.push({ prop: prop, de: root[prop], to: to, ms: ms, c: c || "out", t0: Date.now() });
        despierta();
        if (cuadro.interval !== fRapido)
            cuadro.interval = fRapido;
    }
    // en(t, fn): en el instante t (ms absolutos)
    function en(t: real, fn: var): void {
        agenda.push({ at: t, fn: fn, gen: gen });
        despierta();
        if (t - Date.now() < fLento && cuadro.interval !== fRapido)
            cuadro.interval = fRapido;   // un gesto que empieza ya no espera al cuadro lento
    }
    function corta(): void {
        gen++;
        tws = [];
        agenda = [];
    }
    function despierta(): void {
        if (pausa)
            return;
        if (!cuadro.running) {
            ant = Date.now();
            cuadro.interval = root.fRapido;
            cuadro.start();
        }
    }
    function golpe(f: real): void {        // empujón a ahoge y plumas
        res.va += f;
        res.vb += f * 0.7;
        despierta();
    }

    Timer {
        id: cuadro
        repeat: true
        interval: root.fRapido
        onTriggered: root.tick()
    }
    function tick(): void {
        const ahora = Date.now();
        const dt = Math.min(400, Math.max(1, ahora - ant));
        ant = ahora;
        // agenda
        for (let vuelta = 0; vuelta < 30; vuelta++) {
            const ya = agenda.filter(x => x.at <= ahora);
            if (!ya.length)
                break;
            agenda = agenda.filter(x => x.at > ahora);
            ya.sort((p, q) => p.at - q.at);
            for (const x of ya)
                if (x.gen === gen)
                    x.fn();
        }
        // tweens
        if (tws.length) {
            const vivos = [];
            for (const t of tws) {
                const q = Math.min(1, (ahora - t.t0) / t.ms);
                root[t.prop] = t.de + (t.to - t.de) * curva(t.c, q);
                if (q < 1)
                    vivos.push(t);
            }
            tws = vivos;
        }
        // respira (3.8 s) y resortes; ahoge más suelto que las plumas; los mueve la velocidad de la cabeza
        if (viva)
            reloj += dt;
        const t = reloj / 1000;
        const hx = asoma * m.asoma[0];
        const vel = (hx - antX) / dt * 16;
        antX = hx;
        const s = res;
        const n = Math.max(1, Math.round(dt / 8));
        for (let i = 0; i < n; i++) {
            const f = dt / n / 16;
            s.va += (-s.a * 0.055 - s.va * 0.09 - vel * 0.9) * f;
            s.a += s.va * f;
            s.vb += (-s.b * 0.08 - s.vb * 0.14 - vel * 0.6) * f;
            s.b += s.vb * f;
        }
        const brisa = Math.sin(t * 1.7) * 1.2 * vida;
        resp = Math.sin(t * 2 * Math.PI / 3.8) * vida;
        angA = s.a + brisa;
        angB = s.b + brisa * 0.6;
        titila = m.sinLuz ? 0 : (0.75 + 0.25 * Math.sin(t * 5.3) * Math.sin(t * 1.9)) * luz;
        // siguiente cuadro: 24/s si algo se mueve, 4/s si solo respira, nada si está quieta
        const resorte = Math.abs(s.va) + Math.abs(s.vb) > 0.02 || (!viva && Math.abs(s.a) + Math.abs(s.b) > 0.05);
        const pronto = agenda.some(x => x.at - ahora < root.fLento);
        if (tws.length || pronto || resorte)
            cuadro.interval = root.fRapido;
        else if (viva || agenda.length)
            cuadro.interval = root.fLento;
        else
            cuadro.stop();
    }

    // ════════ gestos (devuelven cuánto duran, en ms) ════════
    function parpadeaEn(t: real, doble: bool): real {
        const k = m.parpadeo || 1;
        let antes = "";
        let t0 = t;
        for (let i = 0; i < (doble ? 2 : 1); i++) {
            en(t, () => {
                if (i === 0)
                    antes = root.exp === "mira" ? "mira" : "";
                if (root.exp !== "cerrado" || i > 0)
                    root.exp = "medio";
            });
            t += 45 * k;
            en(t, () => root.exp = "cerrado");
            t += 75 * k;
            en(t, () => root.exp = "medio");
            t += 45 * k;
            en(t, () => root.exp = antes);
            if (doble)
                t += 90;
        }
        return t - t0;
    }
    function parpadea(doble: bool): void {
        if (exp === "cerrado" || !fuera)
            return;
        parpadeaEn(Date.now(), doble);
    }

    function asomarse(cachada: bool, retraso: real): real {
        if (esVeo)               // 11-22: el video de Veo ya trae su propio gesto (se asoma, la cachan, se sonroja)
            return 0;
        const l = m.lado;
        const t0 = Date.now() + retraso;
        let t = t0;
        en(t, () => {
            root.golpe(-9 * l);
            root.a("asoma", 1, 420, "out");
        });
        t += 300;
        en(t, () => root.a("toque", 1, 90));
        t += 90;
        en(t, () => root.a("toque", 0, 110));
        t += 110;
        en(t, () => root.a("toque", 1, 90));
        t += 90;
        en(t, () => root.a("toque", 0, 140));
        t += 140;
        t += NeroRecargada.azar(1400, 2600);
        if (cachada && m.cachada === "rubor" && m.sinMira) {
            // ASUS pose 2: sus ojos de SD no se tocan; se sonroja, parpadea nerviosa y se encoge tantito
            t += 350;
            en(t, () => {
                root.a("rubor", 1, 280);
                root.a("asoma", 0.2, 300, "io");
                root.a("hmph", 1, 300, "io");
            });
            t += 200;
            t += parpadeaEn(t, true);
            t += 650;
            t += parpadeaEn(t, false);
            t += 800;
            en(t, () => root.exp = "medio");      // baja la mirada apenada un momento
            t += 700;
            en(t, () => {
                root.exp = "";
                root.a("hmph", 0, 500, "io");
                root.a("asoma", 0, 520, "io");
                root.a("rubor", 0, 1400, "io");
            });
            t += 1400;
        } else if (cachada && m.cachada === "rubor") {
            // ASUS pose 1: no se esconde, se sonroja y no sabe a dónde mirar
            en(t, () => root.exp = "mira");
            t += 420;
            en(t, () => root.a("rubor", 1, 280));
            t += parpadeaEn(t, true);
            for (let i = 0; i < 2; i++) {
                en(t, () => root.exp = "");
                t += 260;
                en(t, () => root.exp = "mira");
                t += 340;
            }
            t += 700;
            en(t, () => {
                root.exp = "";
                root.golpe(7 * l);
                root.a("asoma", 0, 520, "io");
                root.a("rubor", 0, 1400, "io");
            });
            t += 1400;
        } else if (cachada) {
            // LG y XENEON: te voltea a ver… cachada: se mete de golpe y luego asoma solo los ojos
            en(t, () => root.exp = "mira");
            t += 520;
            t += parpadeaEn(t, true);
            en(t, () => {
                root.golpe(14 * l);
                root.a("mete", 1, 190, "in");
            });
            t += 190 + 900;
            en(t, () => root.a("mete", root.m.espia, 620, "io"));
            t += 620 + 800;
            en(t, () => root.exp = "");
            t += 350;
            en(t, () => {
                root.golpe(-6 * l);
                root.a("asoma", 0, 520, "io");
                root.a("mete", 0, 460, "back");
            });
            t += 520;
        } else {
            en(t, () => {
                root.golpe(7 * l);
                root.a("asoma", 0, 520, "io");
            });
            t += 520;
        }
        libreEn = t;
        return t - t0;
    }

    // ── la del stream: desprecio frío, todo lento ──
    function lentoEn(t: real): real {
        const d = NeroRecargada.azar(320, 480);
        en(t, () => {
            if (!root.exp)
                root.exp = "cerrado";
        });
        en(t + d, () => {
            if (root.exp === "cerrado")
                root.exp = "";
        });
        return d;
    }
    function apartaEn(t: real, largo: bool): real {
        const t0 = t;
        en(t, () => root.exp = "cerrado");
        t += 180;
        en(t, () => root.a("hmph", 1, 800, "io"));
        t += 800 + (largo ? 2300 : 1300);
        en(t, () => root.a("hmph", 0, 1000, "io"));
        t += 1000 + 150;
        en(t, () => root.exp = "");
        return t - t0;
    }
    function teCachaEn(t: real): real {
        const t0 = t;
        en(t, () => {
            root.exp = "";
            root.a("asoma", 1, 600, "io");
        });
        t += 600 + 1900;
        en(t, () => root.a("asoma", 0, 700, "io"));
        t += apartaEn(t, true);
        return t - t0;
    }
    property int faltanDesprecio: 1 + Math.floor(Math.random() * 6)
    Timer {
        id: citaDesprecio
        onTriggered: {
            if (root.modoActual !== "desprecio" || !root.fuera || root.pausa || root.esVeo)
                return;
            const t = Math.max(Date.now(), root.libreEn);
            let d;
            if (--root.faltanDesprecio <= 0) {
                root.faltanDesprecio = 1 + Math.floor(Math.random() * 6);
                d = root.teCachaEn(t);
            } else if (Math.random() < 0.6) {
                d = root.lentoEn(t);
            } else {
                d = root.apartaEn(t, false);
            }
            root.libreEn = t + d;
            interval = d + NeroRecargada.azar(5000, 9000);
            restart();
        }
    }
    // parpadeo de las chismosas: cada 3.5-8 s (una de cada cinco, doble)
    Timer {
        id: citaParpadeo
        onTriggered: {
            if (root.modoActual !== "chismosa" || root.pausa)
                return;
            if (root.fuera && root.mete < 0.1 && !root.esVeo)
                root.parpadea(Math.random() < 0.2);
            interval = NeroRecargada.azar(3500, 8000);
            restart();
        }
    }

    // ── salir y meterse ──
    function ponAdentro(arte: string, alto: real): void {
        const c = ran[1] + ran[3] / 2, h = alto || ran[3];
        y0 = c - h / 2;
        y1 = c + h / 2;
        sube = 0;
        mano = 0;
        hoy = 1;
        asoma = 0;
        mete = 0;
        rubor = 0;
        hmph = 0;
        toque = 0;
        fuera = false;
        arteHoy_ = arte || arteHoy;
        exp = "";
    }
    property string arteHoy_: arteHoy    // el arte que pinta esta ventanita mientras ella está adentro
    function salirEn(t: real): real {         // rendija -> asomada (~0.91 s)
        const c = ran[1] + ran[3] / 2;
        const t0 = t;
        en(t, () => {
            root.sube = 0;
            root.mano = 0;
            root.asoma = 0;
            root.mete = 0;
            root.exp = "";
            root.a("y0", c, 130, "in");
            root.a("y1", c, 130, "in");
        });
        t += 130;
        en(t, () => {
            root.hoy = 0;
            root.fuera = true;
            root.a("y0", root.ven[1], 320, "back");
            root.a("y1", root.ven[1] + root.ven[3], 320, "back");
        });
        en(t + 230, () => root.a("mano", 1, 200, "back"));
        t += 300;
        en(t, () => {
            root.golpe(-16 * root.m.lado);
            root.a("sube", 1, 480, "back");
        });
        t += 480;
        return t - t0;
    }
    function meterseEn(t: real, arte: string, alto: real): real {   // asomada -> rendija (~0.7 s)
        const c = ran[1] + ran[3] / 2, h = alto || ran[3];
        const t0 = t;
        en(t, () => {
            root.exp = "";
            root.a("asoma", 0, 200);
            root.a("mete", 0, 200);
            root.a("sube", 0, 280, "in");
        });
        en(t + 140, () => root.a("mano", 0, 160, "in"));
        t += 280;
        en(t, () => {
            root.a("y0", c, 240, "out");
            root.a("y1", c, 240, "out");
        });
        t += 240;
        en(t, () => {
            root.fuera = false;
            root.arteHoy_ = arte;
            root.hoy = 1;
            root.rubor = 0;
            root.hmph = 0;
            root.a("y0", c - h / 2, 180, "back");
            root.a("y1", c + h / 2, 180, "back");
        });
        t += 180;
        return t - t0;
    }
    function ranuraEn(t: real, arte: string, alto: real): real {    // ya adentro: solo cambia arte / alto
        const c = ran[1] + ran[3] / 2, h = alto || ran[3];
        en(t, () => {
            root.arteHoy_ = arte;
            root.hoy = 1;
            root.a("y0", c - h / 2, 200);
            root.a("y1", c + h / 2, 200);
        });
        return 200;
    }
    function quietaEn(t: real, congela: bool): real {   // termina el gesto y queda en la pose de descanso
        en(t, () => {
            root.exp = "";
            root.a("rubor", 0, 200);
            root.a("hmph", 0, 200);
            root.a("asoma", 0, 260, "io");
            root.a("toque", 0, 120);
            root.a("sube", 1, 260);
            root.a("mano", 1, 200);
            root.a("y0", root.ven[1], 200);
            root.a("y1", root.ven[1] + root.ven[3], 200);
            if (congela) {
                root.a("vida", 0, 260);
                root.a("luz", 0.75, 260);
            }
            root.a("mete", 0, 260, "io");
        });
        if (!congela)
            return 260;
        en(t + 960, () => root.viva = false);
        return 960;
    }
    // cambio de pose del ASUS (lo pide NeroRecargada cada 6-12 min): se mete, 0.9 s de rendija, sale otra (de las 3, al azar)
    function cambiaPose(): real {
        if (!fuera || !NeroRecargada.esPoseAsus(variante))
            return 0;
        return cambiaA(NeroRecargada.otraPose(variante), Date.now());
    }
    function cambiaA(otra: string, t: real): real {
        const t0 = t;
        if (fuera)
            t += meterseEn(t, arteHoy, ran[3]);
        t += 900;
        en(t, () => {
            root.variante = otra;
            root.ponAdentro(root.arteHoy, ran[3]);
            root.viva = true;
            root.vida = 1;
            root.luz = 1;
        });
        t += 500;
        t += salirEn(t);
        libreEn = t;
        return t - t0;
    }

    // ════════ qué hacer con cada situación ════════
    onModoChanged: aplica()
    onPausaChanged: aplica()
    Component.onCompleted: {
        NeroRecargada.registra(root);
        ponAdentro(arteHoy, altoP);
        aplica();
    }
    Component.onDestruction: NeroRecargada.quita(root)
    onArteHoyChanged: if (!fuera && modo === "rendija") arteHoy_ = arteHoy

    function listaParaAsomar(): bool {
        return modoActual === "chismosa" && fuera && !pausa && Date.now() >= libreEn;
    }

    function aplica(): void {
        corta();
        citaParpadeo.stop();
        citaDesprecio.stop();
        if (pausa) {
            congelada();
            return;
        }
        const quiere = modo;
        let t = Date.now();
        if (quiere === "rendija") {
            if (fuera)
                t += meterseEn(t, arteHoy, altoP);
            else if (ocupa)
                t += ranuraEn(t, arteHoy, altoP);
            en(t, () => root.ocupa = false);
            modoActual = "rendija";
            libreEn = t;
            return;
        }
        ocupa = true;
        const fam = NeroRecargada.esPoseAsus(variante);
        const esMusica = quiere === "musica" || quiere === "musicaFija";
        const pose = quiere === "desprecio" ? "st" : esMusica ? "mu" : base === "asus" ? (fuera && fam ? variante : NeroRecargada.poseNueva()) : base;
        if (!fuera) {
            if (hoy < 0.5 || modoActual === "rendija")
                ponAdentro(arteHoy, altoP);
            variante = pose;
            en(t, () => {
                root.viva = true;
                root.vida = 1;
                root.luz = 1;
            });
            t += salirEn(t);
        } else if (variante !== pose) {
            t += cambiaA(pose, t);
        } else {
            en(t, () => {
                root.viva = true;
                root.a("vida", 1, 300);
                root.a("luz", 1, 300);
            });
        }
        modoActual = quiere;
        t += quietaEn(t, quiere === "fija" || esMusica || !!NeroRecargada.hojaVeo(claveVeo(pose)));   // música/Veo: el títere se para; anima el sprite (muAnda)
        libreEn = t;
        en(t, () => {
            if (quiere === "chismosa") {
                citaParpadeo.interval = NeroRecargada.azar(3500, 8000);
                citaParpadeo.restart();
                NeroRecargada.despierta();
            } else if (quiere === "desprecio") {
                citaDesprecio.interval = NeroRecargada.azar(5000, 9000);
                citaDesprecio.restart();
            }
        });
    }
    // pausa: queda quieta en su pose de descanso (o adentro) y no corre nada
    function congelada(): void {
        cuadro.stop();
        if (modo === "rendija" || modoActual === "rendija" && !fuera) {
            ponAdentro(arteHoy, altoP);
            ocupa = false;
            modoActual = "rendija";
            return;
        }
        const esMusica = modo === "musica" || modo === "musicaFija";
        if (modo === "desprecio" && variante !== "st")
            variante = "st";
        else if (esMusica && variante !== "mu")
            variante = "mu";
        else if (modo !== "desprecio" && !esMusica && (variante === "st" || variante === "mu"))
            variante = base === "asus" ? NeroRecargada.poseNueva() : base;
        ocupa = true;
        fuera = true;
        y0 = ven[1];
        y1 = ven[1] + ven[3];
        sube = 1;
        mano = 1;
        hoy = 0;
        asoma = 0;
        mete = 0;
        rubor = 0;
        hmph = 0;
        toque = 0;
        exp = "";
        vida = 0;
        luz = 0.75;
        resp = 0;
        angA = 0;
        angB = 0;
        res = { a: 0, va: 0, b: 0, vb: 0 };
        titila = m.sinLuz ? 0 : 0.75 * luz;
        viva = false;
        modoActual = modo;
    }

    // ════════ 11-21 «Nero música»: hoja de sprites de Veo (diseno-fable/nero-musica/boceto, assets/veo*.js) ════════
    // bucle de ida y vuelta a 12 cuadros/s; un cuadro = mover la hoja dentro de un recorte (sin decodificar nada).
    // Pinta SOLO al cambiar de cuadro; quieta (pausa de Cider < 20 s), fija o pausa de la barra: 0 Timers.
    readonly property var hojaMu: ({
            lg: { n: 58, cols: 10, w: 48, h: 51, arch: "lg" },
            asus: { n: 116, cols: 12, w: 48, h: 51, arch: "asus" },
            xe: { n: 79, cols: 10, w: 77, h: 54, arch: "xe" }
        })[base] ?? null
    readonly property var hojaAct: esMu ? hojaMu : hojaVeo      // la de música o la de Veo (mismos campos n, cols, w, h)
    readonly property bool spriteFijo: esMu ? modoActual === "musicaFija" : modoActual === "fija"
    property int muPaso: 0
    readonly property int muCuadro: {
        if (!hojaAct)
            return 0;
        if (tramosVeo)
            return veoCuadro;
        const L = 2 * hojaAct.n - 2, j = muPaso % L;
        return j < hojaAct.n ? j : L - j;
    }
    readonly property bool muAnda: !pausa && !enHoy && (esMu && modoActual === "musica" && !NeroRecargada.musicaQuieta || esVeo && (modoActual === "chismosa" || modoActual === "desprecio"))
    function muArchivo(fija: bool): string {
        if (esVeo)
            return NeroRecargada.rutaVeo(veoClave, esc, fija);
        return hojaMu ? Qt.resolvedUrl(`../../assets/nero/recargada/mu/${hojaMu.arch}${fija ? "-fija" : ""}@${esc}x.webp`) : "";
    }
    Timer {
        id: cuadroMu
        interval: 83
        repeat: true
        running: root.muAnda
        onTriggered: {
            if (root.tramosVeo)
                root.pasoVeo();
            else
                root.muPaso = (root.muPaso + 1) % 100000;
        }
    }

    // ── 11-22 tramos de Veo (Ovi: «que no se esconda tan seguido, sino de forma aleatoria»; antes todo el video iba de ida
    // y vuelta y el gesto grande salía cada ~20 s). veo.json "tramos" (boceto/assets/veo-tramos.json vía registrar-veo.py):
    //   {reposo: [a, b], cada: [min, max] s, gestos: [{n, ruta: [[desde, hasta], …], peso}]}
    // Reposo = ida y vuelta suave en [a, b]. Cada «cada» s (al azar) un gesto sorteado por peso, nunca el mismo dos veces
    // seguidas (esconderse lleva peso bajo = más raro). La ruta se toca tramo por tramo: si empieza dentro del reposo se camina
    // hasta su inicio; si no, es un corte entre cuadros casi iguales (elegidos con ver-tramos.py). Al acabar vuelve al reposo.
    // Monitores desfasados: cada placa sortea lo suyo y entre gestos de dos placas hay ≥ 8 s (NeroRecargada.ultimoGestoVeo).
    // Mismo Timer de 12 cuadros/s (no agrega nada). Sin "tramos" = como antes.
    readonly property var tramosVeo: {
        const t = esVeo && hojaVeo ? hojaVeo.tramos : null;
        return t && Array.isArray(t.reposo) && Array.isArray(t.gestos) && t.gestos.length ? t : null;
    }
    property int veoCuadro: 0
    property int veoDir: 1
    property var veoLista: []
    property int veoI: 0
    property string veoUltimo: ""
    property real veoProximo: 0
    onTramosVeoChanged: veoReinicia()
    onMuAndaChanged: if (muAnda) veoReinicia()
    function veoReinicia(): void {
        veoLista = [];
        veoI = 0;
        if (!tramosVeo)
            return;
        const r = tramosVeo.reposo, a = Math.min(r[0], r[1]), b = Math.max(r[0], r[1]);
        veoCuadro = a + Math.floor(Math.random() * (b - a + 1));
        veoDir = Math.random() < 0.5 ? 1 : -1;
        veoProximo = Date.now() + NeroRecargada.azar(6000, 30000);   // el primero, a destiempo de las otras placas
    }
    function veoCada(): real {
        const c = Array.isArray(tramosVeo.cada) && tramosVeo.cada.length > 1 ? tramosVeo.cada : [25, 90];
        return NeroRecargada.azar(c[0] * 1000, c[1] * 1000);
    }
    function armaGesto(a: int, b: int): var {
        const n = hojaAct.n;
        const G = tramosVeo.gestos.filter(g => Array.isArray(g.ruta) && g.ruta.length);
        const C = G.length > 1 ? G.filter(g => (g.n ?? "") !== veoUltimo) : G;
        if (!C.length)
            return [];
        let x = Math.random() * C.reduce((s, g) => s + (g.peso ?? 1), 0), g = C[C.length - 1];
        for (const c of C) {
            x -= c.peso ?? 1;
            if (x < 0) {
                g = c;
                break;
            }
        }
        veoUltimo = g.n ?? "";
        const L = [];
        const pon = c => {
            c = Math.max(0, Math.min(n - 1, c));
            if (!L.length || L[L.length - 1] !== c)
                L.push(c);
        };
        const s = g.ruta[0][0];
        if (s >= a && s <= b)
            for (let c = veoCuadro, d = s > c ? 1 : -1; c !== s; ) {
                c += d;
                pon(c);
            }
        for (const t of g.ruta) {
            const d = t[1] >= t[0] ? 1 : -1;
            for (let c = t[0]; ; c += d) {
                pon(c);
                if (c === t[1])
                    break;
            }
        }
        return L;
    }
    function pasoVeo(): void {
        if (veoI < veoLista.length) {
            veoCuadro = veoLista[veoI++];
            if (veoI >= veoLista.length) {
                veoLista = [];
                veoI = 0;
                veoProximo = Date.now() + veoCada();
            }
            return;
        }
        const r = tramosVeo.reposo, a = Math.min(r[0], r[1]), b = Math.max(r[0], r[1]);
        const ahora = Date.now();
        if (ahora >= veoProximo) {
            if (ahora - NeroRecargada.ultimoGestoVeo < 8000) {
                veoProximo = ahora + NeroRecargada.azar(3000, 10000);   // otra placa acaba de moverse: después
            } else {
                const L = armaGesto(a, b);
                if (L.length) {
                    NeroRecargada.ultimoGestoVeo = ahora;
                    console.info(`recargada: ${root.base} ${root.veoClave}: gesto «${root.veoUltimo}» (${L.length} cuadros)`);
                    veoLista = L;
                    veoI = 0;
                    pasoVeo();
                    return;
                }
                veoProximo = ahora + veoCada();
            }
        }
        if (veoCuadro < a || veoCuadro > b) {          // acaba de terminar un gesto fuera del reposo: corte a la orilla más cercana
            veoCuadro = Math.abs(veoCuadro - a) <= Math.abs(veoCuadro - b) ? a : b;
            veoDir = veoCuadro === a ? 1 : -1;
            return;
        }
        if (a === b)
            return;
        let c = veoCuadro + veoDir;
        if (c > b || c < a) {
            veoDir = -veoDir;
            c = veoCuadro + veoDir;
        }
        veoCuadro = c;
    }

    // ════════ dibujo (port de pinta()) ════════
    component Capa: Image {
        property string n
        width: root.m.lienzo[0]
        height: root.m.lienzo[1]
        source: n ? root.capa(n) : ""
        sourceSize: Qt.size(root.m.lienzo[0] * root.esc, root.m.lienzo[1] * root.esc)
        smooth: true
        mipmap: false
        asynchronous: false
        cache: true
    }
    component Barra: Rectangle {
        radius: height / 2
    }
    component Ojos: Item {
        width: root.m.lienzo[0]
        height: root.m.lienzo[1]
        Capa { n: root.exp === "medio" ? "ojos-medio" : ""; visible: root.exp === "medio" }
        Capa { n: root.exp === "cerrado" ? "ojos-cerrado" : ""; visible: root.exp === "cerrado" }
        Capa { n: root.exp === "mira" && !root.m.sinMira && root.variante !== "st" ? "ojos-mira" : ""; visible: n !== "" }
    }

    Item {
        id: placa
        width: root.esXe ? 92 : 60
        height: root.esXe ? 80 : 96
        scale: 1 / root.k
        transformOrigin: Item.TopLeft

        // ── el hueco: recorte rectangular (las esquinas las redondea el aro de abajo) ──
        Item {
            id: hueco
            x: root.ven[0]
            y: root.y0
            width: root.ven[2]
            height: root.hh
            clip: true
            visible: root.hh > 0.05

            Item {
                x: -root.ven[0]
                y: -root.y0
                width: placa.width
                height: placa.height

                Rectangle {
                    x: root.ven[0]
                    y: root.y0
                    width: root.ven[2]
                    height: root.hh
                    color: root.cNegro
                }
                // la rendija de hoy (ella adentro): ojos grandes + velo
                Item {
                    visible: root.enHoy
                    Image {
                        x: root.m.arte[0]
                        y: root.m.arte[1]
                        width: root.m.arte[2]
                        height: root.m.arte[3]
                        source: root.enHoy ? root.ojoHoy(root.arteHoy_) : ""
                        sourceSize: Qt.size(56 * (root.esXe ? 2 : root.esc), 24 * (root.esXe ? 2 : root.esc))
                        smooth: true
                        asynchronous: false
                    }
                    Rectangle {
                        x: root.ven[0]
                        y: root.y0
                        width: root.ven[2]
                        height: root.hh
                        color: "#05060a"
                        opacity: root.veloHoy
                    }
                }
                // ella
                Item {
                    visible: !root.enHoy
                    // resplandor frío de la pantalla del juego
                    Image {
                        x: root.ven[0]
                        y: root.ven[1]
                        width: root.ven[2]
                        height: root.ven[3]
                        source: root.esMu ? Qt.resolvedUrl(`../../assets/nero/recargada/luz/fondo-mu-${root.base}@${root.esc}x.png`) : root.m.sinLuz ? "" : root.luzPng("fondo")
                        opacity: root.esMu ? 1 : root.titila
                        smooth: true
                    }
                    Item {
                        id: lienzo
                        x: root.ven[0] - root.m.margen
                        y: root.ven[1] - root.m.margen + root.subeY

                        // LG: hombros suben y bajan; cabeza (con pluma y ahoge) gira desde el codo
                        Item {
                            visible: root.variante === "lg" && !root.esVeo
                            Capa { n: root.variante === "lg" ? "cuerpo" : ""; y: root.resp * 0.28 }
                            Item {
                                x: root.asoma * root.m.asoma[0]
                                y: root.asoma * root.m.asoma[1] - root.resp * 0.45
                                transform: Rotation {
                                    origin.x: root.mon.lg.piv.codo[0]
                                    origin.y: root.mon.lg.piv.codo[1]
                                    angle: root.asoma * root.m.asoma[2] + root.resp * 0.25
                                }
                                Capa {
                                    n: root.variante === "lg" ? "pluma" : ""
                                    transform: Rotation { origin.x: root.mon.lg.piv.pluma[0]; origin.y: root.mon.lg.piv.pluma[1]; angle: root.angB }
                                }
                                Capa { n: root.variante === "lg" ? "cabeza" : "" }
                                Ojos { visible: root.variante === "lg" }
                                Capa {
                                    n: root.variante === "lg" ? "ahoge" : ""
                                    transform: Rotation { origin.x: root.mon.lg.piv.ahoge[0]; origin.y: root.mon.lg.piv.ahoge[1]; angle: root.angA }
                                }
                            }
                        }
                        // ASUS pose 1: solo la cabeza se mueve, detrás de los brazos cruzados
                        Item {
                            visible: root.variante === "asus" && !root.esVeo
                            Capa { n: root.variante === "asus" ? "cuerpo" : ""; y: root.resp * 0.28 }
                            Item {
                                x: root.asoma * root.m.asoma[0]
                                y: root.asoma * root.m.asoma[1] - root.resp * 0.45 + root.mete * root.m.mete
                                transform: Rotation {
                                    origin.x: root.mon.asus.piv.cuello[0]
                                    origin.y: root.mon.asus.piv.cuello[1]
                                    angle: root.asoma * root.m.asoma[2] + root.resp * 0.3
                                }
                                Capa { n: root.variante === "asus" ? "cabeza" : "" }
                                Ojos { visible: root.variante === "asus" }
                                Capa { n: root.variante === "asus" ? "rubor" : ""; opacity: root.rubor; visible: root.rubor > 0.01 }
                                Capa {
                                    n: root.variante === "asus" ? "ahoge" : ""
                                    transform: Rotation { origin.x: root.mon.asus.piv.ahoge[0]; origin.y: root.mon.asus.piv.ahoge[1]; angle: root.angA }
                                }
                            }
                            Capa { n: root.variante === "asus" ? "brazos" : ""; y: root.resp * 0.28 }
                        }
                        // XENEON: cabeza con dos plumas y ahoge (las manitas van encima del labio, abajo)
                        Item {
                            visible: root.variante === "xe" && !root.esVeo
                            x: root.asoma * root.m.asoma[0]
                            y: root.asoma * root.m.asoma[1] - root.resp * 0.5
                            transform: Rotation {
                                origin.x: root.mon.xe.piv.cuello[0]
                                origin.y: root.mon.xe.piv.cuello[1]
                                angle: root.asoma * root.m.asoma[2] + root.resp * 0.3
                            }
                            Capa {
                                n: root.variante === "xe" ? "pluma1" : ""
                                transform: Rotation { origin.x: root.mon.xe.piv.pluma1[0]; origin.y: root.mon.xe.piv.pluma1[1]; angle: root.angB }
                            }
                            Capa {
                                n: root.variante === "xe" ? "pluma2" : ""
                                transform: Rotation { origin.x: root.mon.xe.piv.pluma2[0]; origin.y: root.mon.xe.piv.pluma2[1]; angle: -root.angB * 0.8 }
                            }
                            Capa { n: root.variante === "xe" ? "cabeza" : "" }
                            Ojos { visible: root.variante === "xe" }
                            Capa {
                                n: root.variante === "xe" ? "ahoge" : ""
                                transform: Rotation { origin.x: root.mon.xe.piv.ahoge[0]; origin.y: root.mon.xe.piv.ahoge[1]; angle: root.angA }
                            }
                        }
                        // música / Veo: el sprite (o su fija) ocupa la ventana y sube con ella al salir
                        Item {
                            visible: root.esMu || root.esVeo
                            x: root.m.margen
                            y: root.m.margen
                            width: root.ven[2]
                            height: root.ven[3]
                            clip: true
                            Image {
                                visible: !root.spriteFijo
                                x: root.hojaAct ? -(root.muCuadro % root.hojaAct.cols) * root.hojaAct.w : 0
                                y: root.hojaAct ? -Math.floor(root.muCuadro / root.hojaAct.cols) * root.hojaAct.h : 0
                                width: root.hojaAct ? root.hojaAct.cols * root.hojaAct.w : 0
                                height: root.hojaAct ? Math.ceil(root.hojaAct.n / root.hojaAct.cols) * root.hojaAct.h : 0
                                source: (root.esMu || root.esVeo) && !root.spriteFijo ? root.muArchivo(false) : ""
                                smooth: true
                                mipmap: false
                                asynchronous: false
                                cache: true
                            }
                            Image {
                                visible: root.spriteFijo
                                width: root.ven[2]
                                height: root.ven[3]
                                source: (root.esMu || root.esVeo) && root.spriteFijo ? root.muArchivo(true) : ""
                                smooth: true
                                asynchronous: false
                            }
                        }
                        // de una pieza (ASUS pose 2, stream): se mueve entera desde la base
                        Item {
                            readonly property var h: root.m.hmph || [0, 0, 0]
                            visible: !!root.m.simple && !root.esVeo
                            x: root.asoma * root.m.asoma[0] + root.hmph * h[0]
                            y: root.asoma * root.m.asoma[1] + root.hmph * h[1] - root.resp * 0.4
                            transform: Rotation {
                                origin.x: 32
                                origin.y: 59
                                angle: root.asoma * root.m.asoma[2] + root.hmph * (root.m.hmph ? root.m.hmph[2] : 0) + root.resp * 0.22
                            }
                            Capa { n: root.m.simple ? "todo" : "" }
                            Ojos { visible: !!root.m.simple }
                            Capa { n: root.variante === "asus2" ? "rubor" : ""; opacity: root.rubor; visible: root.rubor > 0.01 }
                        }
                    }
                    // luz de la pantalla sobre ella (titila) y sombra del lado de adentro
                    Image {
                        x: root.ven[0]
                        y: root.ven[1]
                        width: root.ven[2]
                        height: root.ven[3]
                        source: root.m.sinLuz || root.esMu ? "" : root.luzPng("luz")
                        opacity: root.titila
                        smooth: true
                    }
                    Image {
                        x: root.ven[0]
                        y: root.ven[1]
                        width: root.ven[2]
                        height: root.ven[3]
                        source: root.esMu ? "" : root.luzPng("sombra")
                        smooth: true
                    }
                }
                // sombra del labio de arriba y de los lados (como la rendija)
                Rectangle {
                    x: root.ven[0]
                    y: root.y0
                    width: root.ven[2]
                    height: Math.min(root.hh, 6 * root.lab / 1.7)
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.78) }
                        GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0) }
                    }
                }
                Rectangle {
                    x: root.ven[0]
                    y: root.y0
                    width: root.ven[2]
                    height: root.hh
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.7) }
                        GradientStop { position: 0.07; color: Qt.rgba(0, 0, 0, 0) }
                        GradientStop { position: 0.93; color: Qt.rgba(0, 0, 0, 0) }
                        GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.7) }
                    }
                }
            }
        }
        // el aro negro: redondea las esquinas del recorte (radio min(radio, h/2)), el truco de Rendija.qml
        Rectangle {
            readonly property real b: 1.5 * root.k
            x: root.ven[0] - b
            y: root.y0 - b
            width: root.ven[2] + 2 * b
            height: root.hh + 2 * b
            radius: Math.min(root.m.radio, root.hh / 2) + b
            color: root.hh > 0.05 ? "transparent" : root.cNegro
            border.width: b
            border.color: root.cNegro
        }

        // ── labios y pernos ──
        Barra {
            x: root.ven[0] - 0.6
            y: root.y0 - root.lab * 1.5
            width: root.ven[2] + 1.2
            height: root.lab * 1.55
            color: "#000000"
            opacity: 0.6
        }
        Barra {
            x: root.ven[0]
            y: root.y0 - root.lab * 1.55
            width: root.ven[2]
            height: root.lab
            color: root.enHoy ? root.cLabioHoy : root.cHueso
        }
        Barra {
            x: root.ven[0] + 2
            y: root.y0 - root.lab * 1.5
            width: root.ven[2] - 4
            height: root.lab * 0.27
            color: "#ffffff"
            opacity: 0.5
        }
        Barra {
            x: root.ven[0] + 1
            y: root.y1 + root.lab * 0.5
            width: root.ven[2] - 2
            height: root.lab * 0.6
            color: root.enHoy ? root.cLabioBajoHoy : "#c9c1b2"
        }
        Repeater {
            model: root.m.pernos
            Item {
                required property var modelData
                Rectangle {
                    x: parent.modelData[0] - root.lab * 0.8
                    y: parent.modelData[1] - root.lab * 0.8
                    width: root.lab * 1.6
                    height: width
                    radius: width / 2
                    color: root.enHoy ? root.cPernoHoy : "#3a3630"
                }
                Rectangle {
                    x: parent.modelData[0] - root.lab * 0.35
                    y: parent.modelData[1] - root.lab * 0.35
                    width: root.lab * 0.7
                    height: width
                    radius: width / 2
                    color: "#9a958b"
                }
            }
        }

        // ASUS pose 1: los brazos cruzados rebasan el labio (capa aparte, fuera del recorte de la rendija)
        Item {
            visible: !root.enHoy && root.variante === "asus" && root.sube > 0.5 && !root.esVeo
            x: root.ven[0]
            y: root.y1 - 0.2
            width: root.ven[2]
            height: 12
            clip: true
            opacity: Math.min(1, (root.sube - 0.5) * 4)
            Capa {
                n: root.variante === "asus" ? "brazos" : ""
                x: -root.m.margen
                y: root.ven[1] - root.m.margen + root.sube0 + root.resp * 0.28 - (root.y1 - 0.2)
            }
        }
        // XENEON: manitas en el borde, encima del labio de abajo (no se meten con ella)
        Repeater {
            model: root.variante === "xe" && !root.enHoy && root.mano > 0.01 && !root.esVeo ? ["mano-izq", "mano-der"] : []
            Capa {
                required property string modelData
                required property int index
                n: modelData
                opacity: Math.min(1, root.mano * 1.6)
                x: root.ven[0] - root.m.margen
                y: root.ven[1] - root.m.margen + (1 - root.mano) * 5 - root.toque * (index ? 0.25 : 0.7) + (root.y1 - (root.ven[1] + root.ven[3]))
            }
        }
    }
}
