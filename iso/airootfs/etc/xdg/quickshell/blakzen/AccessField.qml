import QtQuick
import QtQuick.Effects

// Campo de contraseña del inicio de sesión y del bloqueo: 440 × 64, sin contorno de acento (el foco se
// ve en el cursor), con el ojo para ver lo escrito y el botón de acento para entrar.
Item {
    id: box
    property alias text: field.text
    property alias input: field
    property string placeholder: "Contraseña"
    property string label: "Contraseña"          // nombre accesible del campo
    property string goLabel: "Entrar"
    property bool busy: false                    // comprobando: no se acepta otra
    property bool error: false
    property string lockedText: ""               // cuenta bloqueada: el campo no admite nada y dice esto
    property bool reveal: false
    readonly property bool blocked: lockedText.length > 0
    signal accepted()
    signal escaped()
    signal arrow(int dir)                        // ← → con el campo vacío
    signal capsPressed()

    function clear() { field.clear(); reveal = false }
    function shake() { shakeAnim.restart() }
    function grab() { field.forceActiveFocus() }

    width: Math.round(440 * Math.max(1, Theme.textScale * 0.9)); height: 64
    transform: Translate { id: shakeX }
    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: shakeX; property: "x"; to: -10; duration: Theme.dur(45) }
        NumberAnimation { target: shakeX; property: "x"; to: 10; duration: Theme.dur(70) }
        NumberAnimation { target: shakeX; property: "x"; to: -6; duration: Theme.dur(60) }
        NumberAnimation { target: shakeX; property: "x"; to: 0; duration: Theme.dur(50) }
    }

    // sombra difusa y corta: separa el campo de un fondo claro o con mucho detalle sin verse como
    // una mancha (antes era un óvalo oscuro desplazado, con el borde duro)
    RectangularShadow {
        anchors.fill: plate
        radius: plate.radius
        offset.y: 4
        blur: 22
        spread: -2
        color: Qt.rgba(0, 0, 0, Theme.light ? 0.10 : 0.28)
    }
    Rectangle {
        id: plate
        anchors.fill: parent
        radius: height / 2
        color: Theme.alpha(Theme.window, Theme.contrast ? 1 : 0.9)
        border { width: 1; color: box.error ? Theme.alpha("#ff8a8a", 0.8) : Theme.border }
        Behavior on border.color { ColorAnimation { duration: Theme.dur(120) } }
    }

    TextInput {
        id: field
        anchors { left: parent.left; right: eye.left; top: parent.top; bottom: parent.bottom; leftMargin: 28; rightMargin: 6 }
        verticalAlignment: TextInput.AlignVCenter
        focus: true
        enabled: !box.blocked
        readOnly: box.busy
        echoMode: box.reveal ? TextInput.Normal : TextInput.Password
        passwordCharacter: "•"
        color: Theme.text
        selectionColor: Theme.alpha(Theme.accent, 0.4)
        selectedTextColor: Theme.text
        font { family: Theme.ui; pixelSize: Theme.px(18); letterSpacing: box.reveal ? 0 : 3 }
        clip: true
        Accessible.role: Accessible.EditableText
        Accessible.name: box.label
        Accessible.passwordEdit: !box.reveal
        onAccepted: box.accepted()
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_CapsLock) box.capsPressed();
            if (e.key === Qt.Key_Escape) { box.escaped(); e.accepted = true; }
            else if ((e.key === Qt.Key_Left || e.key === Qt.Key_Right) && text.length === 0) {
                box.arrow(e.key === Qt.Key_Right ? 1 : -1); e.accepted = true;
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            elide: Text.ElideRight
            visible: !field.text.length
            text: box.blocked ? box.lockedText : box.placeholder
            color: Theme.dim
            font { family: Theme.ui; pixelSize: Theme.px(18) }
        }
    }

    // ver lo escrito
    Rectangle {
        id: eye
        anchors { right: go.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
        width: 44; height: 44; radius: 22
        visible: !box.blocked
        color: box.reveal ? Theme.alpha(Theme.text, 0.08) : eyeArea.containsMouse ? Theme.alpha(Theme.text, 0.06) : "transparent"
        AccessIcon { anchors.centerIn: parent; name: "eye"; size: 22; color: box.reveal ? Theme.text : Theme.dim }
        MouseArea {
            id: eyeArea
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.CheckBox
            Accessible.name: "Ver la contraseña"
            Accessible.checked: box.reveal
            onClicked: { box.reveal = !box.reveal; field.forceActiveFocus() }
        }
    }

    // entrar (con la cuenta bloqueada, un candado apagado)
    Rectangle {
        id: go
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        width: 48; height: 48; radius: 24
        color: box.blocked ? Theme.alpha(Theme.text, 0.1) : goArea.containsMouse && !box.busy ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
        opacity: box.busy ? 0.5 : 1
        AccessIcon {
            anchors.centerIn: parent
            name: box.blocked ? "lock" : "arrow-right"; size: 22
            color: box.blocked ? Theme.dim : Theme.onAccent
        }
        MouseArea {
            id: goArea
            anchors.fill: parent; hoverEnabled: true
            enabled: !box.blocked
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.Button
            Accessible.name: box.goLabel
            onClicked: { box.accepted(); field.forceActiveFocus() }
        }
    }
}
