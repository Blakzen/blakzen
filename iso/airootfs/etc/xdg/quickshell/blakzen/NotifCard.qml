import Quickshell
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Effects

// Ficha de un aviso: la misma en el aviso emergente (popup) y en el panel de avisos y calendario.
// Emergente: superficie opaca con su filo; en el panel, un fondo tenue sin contorno. Solo los urgentes
// llevan contorno (rojo). Las acciones de la app son botones: la primera, de acento.
Glass {
    id: card
    required property var n
    property bool popup: false
    property real now: Date.now()
    readonly property bool critical: n && n.urgency === NotificationUrgency.Critical
    readonly property var buttons: n ? n.actions.filter(a => a.identifier !== "default" && a.text) : []
    readonly property var defaultAction: n ? n.actions.find(a => a.identifier === "default") ?? null : null
    readonly property bool hovered: area.containsMouse || closeArea.containsMouse || overAction
    property bool overAction: false
    readonly property color danger: Theme.light ? "#c62828" : "#ff6b6b"
    readonly property int pad: popup ? 14 : 12
    signal timedOut()

    width: parent ? parent.width : 380
    height: content.implicitHeight + pad * 2
    radius: popup ? 16 : 12
    active: popup
    solid: popup ? Theme.window : (area.containsMouse ? Theme.alpha(Theme.text, 0.08) : Theme.alpha(Theme.text, 0.05))
    rim: !critical
    border { width: critical ? 1.5 : popup && !on ? 1 : 0; color: critical ? Theme.alpha(danger, 0.8) : popup ? Theme.border : "transparent" }

    Accessible.role: Accessible.Notification
    Accessible.name: n ? (n.appName || "Aviso") + ": " + (n.summary || "") : ""

    // los avisos se cierran solos (los urgentes no), y se paran mientras el ratón está encima
    Timer {
        running: card.popup && !card.critical && !card.hovered
        interval: card.n && card.n.expireTimeout > 0 ? Math.max(3000, card.n.expireTimeout) : 6000
        onTriggered: card.timedOut()
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: card.defaultAction ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (card.defaultAction) { card.defaultAction.invoke(); Ui.panelOpen = false; Ui.agendaOpen = false; }
            else if (card.popup) card.timedOut();
        }
    }

    Column {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: card.pad }
        spacing: 6

        // cabecera: icono, app, hora y quitar
        Item {
            width: parent.width; height: 22
            Rectangle {
                id: appBox
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                width: 22; height: 22; radius: 7
                color: appIcon.visible ? "transparent" : Theme.alpha(Theme.text, 0.08)
                Image {
                    id: appIcon
                    anchors.centerIn: parent
                    width: 18; height: 18
                    sourceSize { width: 36; height: 36 }
                    source: card.n ? Notifs.icon(card.n) : ""
                    visible: source != "" && status === Image.Ready
                }
                // la app no trae icono: una campana
                Image {
                    anchors.centerIn: parent
                    visible: !appIcon.visible
                    source: Qt.resolvedUrl("icons/bell.svg")
                    sourceSize { width: 26; height: 26 }
                    width: 13; height: 13
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                }
            }
            Text {
                anchors { left: appBox.right; leftMargin: 8; verticalCenter: parent.verticalCenter; right: when.left; rightMargin: 8 }
                text: card.n ? (card.n.appName || "Aviso") : ""
                elide: Text.ElideRight
                color: Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(12) }
            }
            Text {
                id: when
                anchors { right: close.visible ? close.left : parent.right; rightMargin: close.visible ? 6 : 0; verticalCenter: parent.verticalCenter }
                text: card.n ? Notifs.ago(card.n, card.now) : ""
                color: Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(12); features: { "tnum": 1 } }
            }
            // en el aviso emergente siempre está; en el panel, al pasar el ratón por la ficha
            Rectangle {
                id: close
                visible: card.popup || card.hovered
                anchors { right: parent.right; rightMargin: -4; verticalCenter: parent.verticalCenter }
                width: 26; height: 26; radius: 8
                color: closeArea.containsMouse ? Theme.alpha(Theme.text, 0.12) : "transparent"
                Image {
                    anchors.centerIn: parent
                    source: Qt.resolvedUrl("icons/x.svg")
                    sourceSize { width: 28; height: 28 }
                    width: 14; height: 14
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: closeArea.containsMouse ? Theme.text : Theme.dim }
                }
                // en el aviso, quitar solo lo saca de la pantalla (se queda guardado); en el panel, lo borra
                MouseArea {
                    id: closeArea
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: card.popup ? card.timedOut() : card.n.dismiss()
                }
                Accessible.role: Accessible.Button
                Accessible.name: card.popup ? "Quitar el aviso" : "Borrar el aviso"
                Accessible.onPressAction: card.popup ? card.timedOut() : card.n.dismiss()
            }
        }

        // imagen (foto de contacto, portada…) y texto
        Row {
            width: parent.width
            spacing: 12
            Image {
                id: pic
                width: 44; height: 44
                fillMode: Image.PreserveAspectCrop
                sourceSize { width: 88; height: 88 }
                source: card.n ? Notifs.image(card.n) : ""
                visible: source != "" && status === Image.Ready
                layer.enabled: true
                layer.effect: MultiEffect { maskEnabled: true; maskSource: picMask }
            }
            Rectangle { id: picMask; width: 44; height: 44; radius: 10; visible: false; layer.enabled: true }
            Column {
                width: parent.width - (pic.visible ? pic.width + 12 : 0)
                spacing: 6
                Text {
                    width: parent.width
                    text: card.n ? card.n.summary : ""
                    visible: text !== ""
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold }
                }
                Text {
                    width: parent.width
                    text: card.n ? card.n.body : ""
                    visible: text !== ""
                    wrapMode: Text.WordWrap
                    maximumLineCount: card.popup ? 4 : 3
                    elide: Text.ElideRight
                    textFormat: Text.StyledText
                    color: Theme.dim
                    linkColor: Theme.accent
                    lineHeight: 1.15
                    font { family: Theme.ui; pixelSize: Theme.px(13) }
                }
            }
        }

        // acciones que ofrece la app: la primera es la principal
        Row {
            visible: card.buttons.length > 0
            topPadding: 4
            spacing: 8
            Repeater {
                model: card.buttons
                Rectangle {
                    id: act
                    required property var modelData
                    required property int index
                    readonly property bool main: index === 0
                    width: Math.min(170, aText.implicitWidth + 28); height: 30; radius: 9
                    color: main ? (aArea.containsMouse ? Qt.lighter(Theme.accent, 1.12) : Theme.accent)
                                : (aArea.containsMouse ? Theme.alpha(Theme.text, 0.16) : Theme.alpha(Theme.text, 0.08))
                    Text {
                        id: aText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, 142)
                        text: act.modelData.text
                        elide: Text.ElideRight
                        color: act.main ? Theme.onAccent : Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(13); weight: act.main ? Font.DemiBold : Font.Medium }
                    }
                    MouseArea {
                        id: aArea
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: card.overAction = containsMouse
                        onClicked: act.modelData.invoke()
                    }
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.text
                    Accessible.onPressAction: modelData.invoke()
                }
            }
        }
    }
}
