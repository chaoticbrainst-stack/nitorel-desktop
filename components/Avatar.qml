import QtQuick

// Initials in a circle; a person outline when no name is known.
Rectangle {
    id: avatar
    property string name: ""
    property int size: 34
    property color accent: "#405e75"
    property color background: "#f6f4ef"
    readonly property string initials: name.trim().split(/\s+/).filter(part => part).slice(0, 2).map(part => part[0].toLocaleUpperCase()).join("")
    implicitWidth: size
    implicitHeight: size
    radius: size / 2
    color: initials ? accent : "transparent"
    border.color: accent
    border.width: initials ? 0 : 1.5
    Text {
        anchors.centerIn: parent
        visible: avatar.initials !== ""
        text: avatar.initials
        textFormat: Text.PlainText
        color: avatar.background
        font.pixelSize: avatar.size * 0.38
        font.bold: true
    }
    // Head and shoulders, drawn so no icon font is needed.
    Item {
        anchors.fill: parent
        visible: avatar.initials === ""
        Rectangle {
            x: parent.width * 0.36
            y: parent.height * 0.2
            width: parent.width * 0.28
            height: width
            radius: width / 2
            color: "transparent"
            border.color: avatar.accent
            border.width: 1.5
        }
        Rectangle {
            x: parent.width * 0.26
            y: parent.height * 0.54
            width: parent.width * 0.48
            height: parent.height * 0.26
            radius: width / 2
            color: "transparent"
            border.color: avatar.accent
            border.width: 1.5
        }
    }
}
