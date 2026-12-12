import QtQuick

// Botón de la barra del inicio de sesión y del bloqueo: icono y etiqueta, como los de la barra del
// escritorio. Con «confirm», el primer clic pregunta («¿Apagar?») y solo el segundo lo hace.
Rectangle {
    id: btn
    property string icon: ""
    property string text: ""
    property string description: ""          // nombre accesible, si dice más que la etiqueta
    property bool confirm: false
    property bool open: false                // con su menú desplegado
    property bool armed: false
    signal clicked()

    implicitWidth: row.implicitWidth + 24
    implicitHeight: 38
    radius: 11
    color: armed ? Theme.alpha("#ff8a8a", 0.2) : open ? Theme.alpha(Theme.text, 0.12) : area.containsMouse ? Theme.hover : "transparent"
    Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
    Timer { id: disarm; interval: 4000; onTriggered: btn.armed = false }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 9
        AccessIcon { anchors.verticalCenter: parent.verticalCenter; name: btn.icon; size: 19; color: Theme.text; visible: btn.icon !== "" }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: btn.armed ? "¿" + btn.text + "?" : btn.text
            color: Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: btn.armed ? Font.DemiBold : Font.Normal }
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        Accessible.role: Accessible.Button
        Accessible.name: btn.armed ? "Confirmar: " + btn.text : (btn.description || btn.text)
        onClicked: {
            if (btn.confirm && !btn.armed) { btn.armed = true; disarm.restart(); return; }
            btn.armed = false;
            btn.clicked();
        }
        onExited: if (btn.armed) disarm.restart()
    }
}
