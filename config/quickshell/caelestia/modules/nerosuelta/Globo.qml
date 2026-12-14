import QtQuick

// Globo de chat de «te estoy hablando» (S15), dibujado por código encima de su cabeza. Las frases rotan cada 7 s.
Item {
    id: root

    property bool activo: false
    readonly property var frases: ["¡Te estoy hablando!", "¿Hola? ¿Me oyes?", "Ovi… te contesté.", "¡Ey! Ya te respondí.", "Te estoy esperando…"]
    property int i: 0
    onActivoChanged: if (activo) i = Math.floor(Math.random() * frases.length)

    Timer {
        interval: 7000
        repeat: true
        running: root.activo && root.visible
        onTriggered: root.i = (root.i + 1) % root.frases.length
    }

    Rectangle {
        id: caja
        anchors.horizontalCenter: parent.horizontalCenter
        y: 2
        width: Math.min(root.width - 4, texto.implicitWidth + 22)
        height: root.height - 12
        radius: 12
        color: "#fbf6ee"
        border.color: "#3a2f45"
        border.width: 1.5

        Text {
            id: texto
            anchors.centerIn: parent
            text: root.frases[root.i]
            color: "#3a2f45"
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }
    // colita apuntando a su cabeza
    Rectangle {
        width: 11
        height: 11
        rotation: 45
        color: "#fbf6ee"
        border.color: "#3a2f45"
        border.width: 1.5
        x: root.width / 2 - 5
        y: caja.y + caja.height - 7
        z: -1
    }
    Rectangle {
        // tapa la mitad de arriba del borde de la colita
        width: 16
        height: 6
        color: "#fbf6ee"
        x: root.width / 2 - 8
        y: caja.y + caja.height - 7.5
    }
}
