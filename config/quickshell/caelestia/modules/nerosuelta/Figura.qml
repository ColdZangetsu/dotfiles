import QtQuick

// Un cuadro de una hoja de sprites de «Nero suelta» (assets/nero/suelta/<anim>@Nx.webp, metadatos en suelta.json).
// Pinta SOLO al cambiar de cuadro; la hoja se decodifica una vez (cache: false -> al cambiar de animación se suelta la vieja).
Item {
    id: root

    required property var hoja       // entrada de suelta.json: {n, cols, w, h, ax, ay, fps, bucle, mira}
    required property string archivo // ruta de la hoja ya con su escala
    property int cuadro: 0
    property real escala: 1               // px lógicos por px de la hoja @1x
    property bool espejo: false

    width: hoja ? hoja.w * escala : 0
    height: hoja ? hoja.h * escala : 0
    clip: true

    Image {
        x: root.hoja ? -(root.cuadro % root.hoja.cols) * root.hoja.w * root.escala : 0
        y: root.hoja ? -Math.floor(root.cuadro / root.hoja.cols) * root.hoja.h * root.escala : 0
        width: root.hoja ? root.hoja.cols * root.hoja.w * root.escala : 0
        height: root.hoja ? Math.ceil(root.hoja.n / root.hoja.cols) * root.hoja.h * root.escala : 0
        source: root.archivo
        smooth: true
        mipmap: false
        cache: false
        asynchronous: false
    }

    transform: Scale {
        origin.x: root.width / 2
        xScale: root.espejo ? -1 : 1
    }
}
