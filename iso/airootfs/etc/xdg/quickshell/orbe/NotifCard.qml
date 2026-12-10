import Quickshell
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Effects

// Tarjeta de una notificación: aviso emergente (popup) o fila del centro de notificaciones.
Rectangle {
    id: card
    required property var n
    property bool popup: false
    property real now: Date.now()
    readonly property bool critical: n && n.urgency === NotificationUrgency.Critical
    readonly property var buttons: n ? n.actions.filter(a => a.identifier !== "default" && a.text) : []
    readonly property var defaultAction: n ? n.actions.find(a => a.identifier === "default") ?? null : null
    readonly property bool hovered: area.containsMouse || closeArea.containsMouse
    readonly property color danger: "#ff6b6b"
    signal timedOut()

    width: parent ? parent.width : 360
    height: content.implicitHeight + 28
    radius: 14
    color: popup ? Theme.surfaceSolid : (area.containsMouse ? Theme.alpha(Theme.text, 0.07) : Theme.alpha(Theme.text, 0.045))
    border { width: critical ? 1.5 : 1; color: critical ? Theme.alpha(danger, 0.7) : popup ? Theme.border : "transparent" }

    // los avisos se cierran solos (las urgentes no), y se paran mientras el ratón está encima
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
            if (card.defaultAction) { card.defaultAction.invoke(); Ui.panelOpen = false; }
            else if (card.popup) card.timedOut();
        }
    }

    Column {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 8

        // cabecera: icono, app, hora y cerrar
        Item {
            width: parent.width; height: 18
            Image {
                id: appIcon
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                width: 16; height: 16
                sourceSize { width: 32; height: 32 }
                source: card.n ? Notifs.icon(card.n) : ""
                visible: status === Image.Ready
            }
            Text {
                anchors { left: appIcon.visible ? appIcon.right : parent.left; leftMargin: appIcon.visible ? 8 : 0; verticalCenter: parent.verticalCenter; right: when.left; rightMargin: 8 }
                text: card.n ? (card.n.appName || "Notificación") : ""
                elide: Text.ElideRight
                color: Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.Medium }
            }
            Text {
                id: when
                anchors { right: close.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                text: card.n ? Notifs.ago(card.n, card.now) : ""
                color: Theme.dim
                font { family: Theme.mono; pixelSize: Theme.px(11) }
            }
            Rectangle {
                id: close
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: 22; height: 22; radius: 7
                color: closeArea.containsMouse ? Theme.hover : "transparent"
                opacity: card.hovered || !card.popup ? 1 : 0.5
                Image {
                    anchors.centerIn: parent
                    source: Qt.resolvedUrl("icons/x.svg")
                    sourceSize { width: 28; height: 28 }
                    width: 14; height: 14
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.dim }
                }
                // en el aviso, cerrar solo lo quita de la pantalla; en el centro, lo borra
                MouseArea {
                    id: closeArea
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: card.popup ? card.timedOut() : card.n.dismiss()
                }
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
                spacing: 3
                Text {
                    width: parent.width
                    text: card.n ? card.n.summary : ""
                    visible: text !== ""
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold }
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

        // acciones que ofrece la app
        Row {
            visible: card.buttons.length > 0
            spacing: 6
            Repeater {
                model: card.buttons
                Rectangle {
                    required property var modelData
                    width: Math.min(160, aText.implicitWidth + 24); height: 30; radius: 8
                    color: aArea.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.alpha(Theme.text, 0.07)
                    Text {
                        id: aText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, 136)
                        text: modelData.text
                        elide: Text.ElideRight
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                    }
                    MouseArea { id: aArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: modelData.invoke() }
                }
            }
        }
    }
}
