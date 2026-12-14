.pragma library

// 11-22 Zangetsu TYBW (Lyra): geometría de las dos hojas, copiada de
// diseno-fable/barra-evolucion/final-tybw/src/plantilla.html (geo, formaGrande, formaRanura, formaBisel, puntaCorta,
// mangoCorto, formaCorta, biselCorta, vendas). Mismos números (ESPEC §1, versión 20: sin espolón, punta de 58 px,
// mango en tramos rectos con corte a 61°).
// m = corrimiento de la parte de arriba (0; STREAM 1080: −44 = mango de 56 px en vez de 100, ESPEC §2).

function f(n) {
    return (Math.round(n * 100) / 100).toString();
}

function geo(H, m) {
    m = m || 0;
    const ys0 = H - 274, tip = ys0 - 14, yT0 = tip - 140, slR = yT0 - 8, slA = slR + 54;
    return { H: H, m: m, ys0: ys0, tip: tip, yT0: yT0, slR: slR, slA: slA, rz0: 188 + m, rz1: slR - 4, yb: H - 88, yEnd: H - 3 };
}

// ── hoja grande ──
// mango recto → la curva del mango se funde directo con la hoja (sin pestañas) → lomo recto y filo curvo
function formaGrande(g) {
    const m = g.m;
    const cola = `L52,${g.yT0} C52,${g.yT0 + 62} 34,${g.tip - 22} 4,${g.tip}`;
    return `M23,${104 + m} L33,${104 + m} C33.5,${128 + m} 52,${140 + m} 52,${170 + m} ${cola} L4,${170 + m} C4,${140 + m} 22.5,${128 + m} 23,${104 + m} Z`;
}
// ranura cerrada: U junto a la guarda, chaflán hacia la punta
function formaRanura(g) {
    return `M9,${181 + g.m} A14,14 0 0 1 37,${181 + g.m} L37,${g.slR} L9,${g.slA} Z`;
}
function formaBisel(g) {
    return `M46,${176 + g.m} L52,${170 + g.m} L52,${g.yT0} C52,${g.yT0 + 62} 34,${g.tip - 22} 4,${g.tip} C28,${g.tip - 28} 46,${g.yT0 + 58} 46,${g.yT0} Z`;
}
function luzGrande(g) {
    return `M46.5,${178 + g.m} L46.5,${g.yT0} C46.5,${g.yT0 + 56} 29,${g.tip - 28} 8,${g.tip - 2}`;
}

// ── hoja corta: el filo se curva solo en la punta (58 px) y luego baja recto hasta el mango ──
function puntaCorta(y0) {
    return {
        fuera: `C26,${y0 + 6} 52,${y0 + 26} 52,${y0 + 58}`,
        dentro: `L46,${y0 + 58} C46,${y0 + 31} 24,${y0 + 12} 4,${y0}`,
        luz: `M8,${y0 + 3} C26,${y0 + 13} 46.5,${y0 + 31} 46.5,${y0 + 58}`
    };
}
// MANGO: aro de tramos rectos; el extremo cortado en ángulo a `a` grados del eje (61° = segunda marca de Ovi)
function mangoCorto(b, e, a) {
    const tg = Math.tan((90 - (a || 61)) * Math.PI / 180);
    const y = x => e - (x - 4) * tg;
    const yi = x => y(x) - 5.5 / Math.cos(Math.atan(tg));
    return {
        fuera: `L52,${f(y(52) - 2)} Q52,${f(y(52))} 50,${f(y(50))} L6,${f(y(6))} Q4,${f(y(4))} 4,${f(e - 2.5)}`,
        hueco: `M10.5,${b} L46,${b} L46,${f(yi(46) - 1.5)} Q46,${f(yi(46))} 44.5,${f(yi(44.5))} L12,${f(yi(12))} Q10.5,${f(yi(10.5))} 10.5,${f(yi(10.5) - 1.5)} Z`
    };
}
function formaCorta(g, y0) {
    const k = mangoCorto(g.yb, g.yEnd, 61);
    return `M4,${y0} ${puntaCorta(y0).fuera} L52,${g.yb} ${k.fuera} Z ${k.hueco}`;
}
function biselCorta(g, y0) {
    const p = puntaCorta(y0);
    return `M4,${y0} ${p.fuera} L52,${g.yb} L46,${g.yb} ${p.dentro} Z`;
}
function luzCorta(g, y0) {
    return `${puntaCorta(y0).luz} L46.5,${g.yb}`;
}

// venda lisa: vueltas parejas en diagonal cada 6 px (el fondo claro va aparte, como rectángulo)
function vueltas(x0, x1, y0, y1) {
    let s = "";
    for (let y = y0 + 3; y < y1 - 2; y += 6)
        s += `M${x0},${y + 3} L${x1},${y} `;
    return s;
}

// media luna con los cuernos a la derecha (luna del menú)
function creciente(cx, cy, r) {
    const d = 0.46 * r, r2 = 0.8 * r, x = (d * d + r * r - r2 * r2) / (2 * d), yy = Math.sqrt(r * r - x * x);
    return `M${f(cx + x)},${f(cy - yy)} A${r},${r} 0 1 0 ${f(cx + x)},${f(cy + yy)} A${f(r2)},${f(r2)} 0 1 1 ${f(cx + x)},${f(cy - yy)} Z`;
}

// Getsuga: arco de 32 × 24 con 5 px de grosor en el centro, panza abajo (la maqueta: elipse menos su copia 5 px abajo)
const GETSUGA = "M0.35,14.5 A16,12 0 1 0 31.65,14.5 A16,12 0 0 1 0.35,14.5 Z";
// lengua de 5 × 11 (clip-path de la maqueta)
const LENGUA = "M0,11 L1.75,6.05 L0.5,4.4 L3,0 L3.75,4.95 L5,3.3 L4,11 Z";
// hilo rojo atado en el mango (28 × 30)
const NUDO = "M8,9 Q14,6.5 20,10 M8.5,13 Q14,10.5 19.5,14.5 M19,13 q5,6 1,13 M20,12 q-6,7 -4,15";

// curvas
function bezier(x1, y1, x2, y2, t) {
    // y(x) de una cúbica (0,0)-(x1,y1)-(x2,y2)-(1,1), resuelto por Newton
    let u = t;
    for (let i = 0; i < 6; i++) {
        const x = 3 * (1 - u) * (1 - u) * u * x1 + 3 * (1 - u) * u * u * x2 + u * u * u - t;
        const dx = 3 * (1 - u) * (1 - u) * x1 + 6 * (1 - u) * u * (x2 - x1) + 3 * u * u * (1 - x2);
        if (Math.abs(dx) < 1e-6)
            break;
        u = Math.max(0, Math.min(1, u - x / dx));
    }
    return 3 * (1 - u) * (1 - u) * u * y1 + 3 * (1 - u) * u * u * y2 + u * u * u;
}
function brillo(t) {   // (.4, 0, .6, 1)
    return bezier(0.4, 0, 0.6, 1, Math.max(0, Math.min(1, t)));
}
