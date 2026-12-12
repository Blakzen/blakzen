import QtQuick
import QtQuick.Effects

// Barra del inicio de sesión y del bloqueo: en el mismo sitio y con la misma forma que la del escritorio
// (Bar.qml), para que al entrar solo se llene. La marca a la izquierda; lo demás lo pone quien la usa.
Rectangle {
    id: bar
    default property alias buttons: rightRow.data
    property alias middle: centerRow.data

    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.gap }
    height: Theme.barHeight
    radius: 16
    color: Theme.alpha(Theme.window, Theme.contrast ? 1 : 0.9)
    border { width: 1; color: Theme.line }

    Row {
        anchors { left: parent.left; leftMargin: 15; verticalCenter: parent.verticalCenter }
        spacing: 10
        Image {
            anchors.verticalCenter: parent.verticalCenter
            source: Qt.resolvedUrl("icons/logo.png")
            width: 22; height: 22
            sourceSize: Qt.size(44, 44)
            layer.enabled: true
            layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.accent }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "blakzen"
            color: Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold }
        }
    }
    Row { id: centerRow; anchors.centerIn: parent; spacing: 4 }
    Row { id: rightRow; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } spacing: 2 }
}
