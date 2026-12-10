// A floating card that rises from the bottom over a dimmed page. Used for the menu (the page's name, then round
// quick-action tiles) and the long-press menu (what was pressed, then a list).
// open(head, items): head = { title, subtitle, icon (image url) }; items: { icon, text, run: function,
// tile: true for a round tile, on: true for a lit (switched on) tile }. Tapping outside closes it.
import QtQuick
import Lomiri.Components

Item {
    id: sheet
    anchors.fill: parent
    visible: opacity > 0
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: st.fast } }

    property bool shown: false
    property var head: ({})
    property var items: []
    readonly property var tiles: items.filter(function(i) { return i.tile })
    readonly property var rows: items.filter(function(i) { return !i.tile })
    function open(h, list) { head = h || {}; items = list; shown = true }
    function close() { shown = false }

    Rectangle {
        anchors.fill: parent
        color: st.scrim
        MouseArea { anchors.fill: parent; onClicked: sheet.close() }
    }

    Shadow { anchors.fill: card; radius: card.radius }
    Rectangle {
        id: card
        anchors { left: parent.left; right: parent.right; margins: st.gap }
        y: sheet.shown ? parent.height - height - st.gap : parent.height + units.gu(2)
        Behavior on y { NumberAnimation { duration: st.med; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
        height: col.height + units.gu(2)
        radius: st.radius
        color: st.surface
        border { width: units.dp(1); color: st.line }
        MouseArea { anchors.fill: parent }        // taps on the card don't reach the backdrop

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: units.gu(1) }

            // what this is about: the page, or the link / image / text that was pressed
            Item {
                width: parent.width
                height: (sheet.head.title || sheet.head.subtitle) ? units.gu(7) : units.gu(1)
                visible: height > units.gu(1)
                Rectangle {
                    id: headIcon
                    anchors { left: parent.left; leftMargin: units.gu(2); verticalCenter: parent.verticalCenter }
                    width: units.gu(4.4); height: width; radius: units.gu(1.2)
                    color: st.surface2
                    Image {
                        anchors.centerIn: parent
                        width: units.gu(2.6); height: width
                        source: sheet.head.icon || Qt.resolvedUrl("../assets/spider.png")
                        sourceSize { width: units.gu(5); height: units.gu(5) }
                        smooth: true
                    }
                }
                Column {
                    anchors { left: headIcon.right; leftMargin: units.gu(1.5); right: parent.right; rightMargin: units.gu(2)
                              verticalCenter: parent.verticalCenter }
                    Label {
                        width: parent.width
                        text: sheet.head.title || ""
                        font.pixelSize: st.body
                        font.weight: Font.DemiBold
                        color: st.text
                        elide: Text.ElideRight
                        visible: text !== ""
                    }
                    Label {
                        width: parent.width
                        text: sheet.head.subtitle || ""
                        font.pixelSize: st.small
                        color: st.sub
                        elide: Text.ElideMiddle
                        visible: text !== ""
                    }
                }
            }

            // round tiles, four to a row
            Grid {
                id: grid
                visible: sheet.tiles.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                columns: 4
                topPadding: units.gu(0.5)
                bottomPadding: units.gu(1)
                readonly property real cell: (col.width - units.gu(2)) / 4
                Repeater {
                    model: sheet.tiles
                    delegate: AbstractButton {
                        width: grid.cell; height: units.gu(10)
                        onClicked: { sheet.close(); modelData.run() }
                        Rectangle {
                            id: disc
                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: units.gu(0.8) }
                            width: units.gu(5.8); height: width; radius: width / 2
                            color: modelData.on ? "transparent" : st.surface2
                            gradient: modelData.on ? lit : null
                            scale: parent.pressed ? 0.9 : 1
                            Behavior on scale { NumberAnimation { duration: st.fast } }
                            Gradient {
                                id: lit
                                GradientStop { position: 0; color: st.a1 }
                                GradientStop { position: 1; color: st.a2 }
                            }
                            Icon {
                                anchors.centerIn: parent
                                width: units.gu(2.6); height: width
                                // one of the two: an empty name would reset a file source
                                source: modelData.iconSource ? modelData.iconSource : modelData.icon ? "image://theme/" + modelData.icon : ""
                                color: modelData.on ? st.inkOnAccent : st.text
                            }
                        }
                        Label {
                            anchors { top: disc.bottom; topMargin: units.gu(0.8); horizontalCenter: parent.horizontalCenter }
                            width: parent.width - units.gu(0.5)
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData.text
                            font.pixelSize: st.tiny
                            color: st.sub
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            Rectangle {
                visible: sheet.tiles.length > 0 && sheet.rows.length > 0
                anchors { left: parent.left; right: parent.right; leftMargin: units.gu(2); rightMargin: units.gu(2) }
                height: units.dp(1)
                color: st.line
            }

            // list rows
            Repeater {
                model: sheet.rows
                delegate: AbstractButton {
                    width: col.width; height: units.gu(6)
                    onClicked: { sheet.close(); modelData.run() }
                    Rectangle {
                        anchors { fill: parent; leftMargin: units.gu(1); rightMargin: units.gu(1) }
                        radius: units.gu(1.5)
                        color: st.surface2
                        opacity: parent.pressed ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: st.fast } }
                    }
                    Icon {
                        id: ic
                        anchors { left: parent.left; leftMargin: units.gu(2.5); verticalCenter: parent.verticalCenter }
                        width: units.gu(2.4); height: width
                        // one of the two: an empty name would reset a file source
                        source: modelData.iconSource ? modelData.iconSource : modelData.icon ? "image://theme/" + modelData.icon : ""
                        color: modelData.on ? st.accent : st.text
                    }
                    Label {
                        anchors { left: ic.right; leftMargin: units.gu(2); right: parent.right; rightMargin: units.gu(2)
                                  verticalCenter: parent.verticalCenter }
                        text: modelData.text
                        font.pixelSize: st.body
                        color: st.text
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
