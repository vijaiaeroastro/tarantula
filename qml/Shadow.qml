// Soft shadow under a floating card: faint rounded rectangles stacked outwards (Qt 6's effects module isn't on the
// phone). Put it right before the card, anchors.fill: card, same radius.
import QtQuick
import Lomiri.Components

Item {
    property real radius: 0
    property real spread: units.gu(1.6)
    property real strength: st.dark ? 0.55 : 0.22
    property real dy: units.gu(0.5)
    Repeater {
        model: 8
        Rectangle {
            readonly property real m: (index + 1) * parent.spread / 8
            anchors { fill: parent; margins: -m; topMargin: -m + parent.dy; bottomMargin: -m - parent.dy }
            radius: parent.radius + m
            color: "black"
            opacity: parent.strength / 8 * (1 - index / 12)
        }
    }
}
