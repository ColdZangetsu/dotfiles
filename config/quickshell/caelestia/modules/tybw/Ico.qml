import QtQuick
import QtQuick.Shapes
import qs.services

// Ícono de Zangetsu TYBW: los de Espada.ico (rejilla 16) + «capa» (escritorio especial). ESPEC §4: trazo 1.7 a 17 px.
Item {
    id: root

    property string nombre: "ventana"
    property color color: Espada.hueso
    property real tam: 17
    property bool tacha: false
    property bool relleno: false

    readonly property var extra: ({
            capa: "M8 2l6 3.3-6 3.4-6-3.4z M2 8.7l6 3.4 6-3.4",
            punto: "M8 4a4 4 0 1 0 0 8a4 4 0 0 0 0-8z"
        })

    implicitWidth: tam
    implicitHeight: tam

    Shape {
        width: 16
        height: 16
        scale: root.tam / 16
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.relleno ? "transparent" : root.color
            strokeWidth: 1.7 * 16 / Math.max(11, root.tam)
            fillColor: root.relleno ? root.color : "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.extra[root.nombre] ?? Espada.ico[root.nombre] ?? Espada.ico.ventana }
        }
        ShapePath {
            strokeColor: root.tacha ? root.color : "transparent"
            strokeWidth: 1.4
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            startX: 2
            startY: 14
            PathLine { x: 14; y: 2 }
        }
    }
}
