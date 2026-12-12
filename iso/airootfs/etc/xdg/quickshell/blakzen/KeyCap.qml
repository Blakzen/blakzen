import QtQuick

// Una tecla dibujada, para enseñar los atajos junto a lo que hacen («Esc», «Intro», «←»).
Rectangle {
    id: cap
    property string text: ""
    property color ink: Theme.text
    implicitWidth: label.implicitWidth + 12
    implicitHeight: label.implicitHeight + 4
    radius: 6
    color: "transparent"
    border { width: 1; color: Theme.alpha(cap.ink, Theme.contrast ? 0.8 : 0.35) }
    Text {
        id: label
        anchors.centerIn: parent
        text: cap.text
        color: cap.ink
        font { family: Theme.ui; pixelSize: Theme.px(11); weight: Font.DemiBold }
    }
}
