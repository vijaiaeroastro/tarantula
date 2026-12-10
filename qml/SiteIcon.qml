// A site's mark: its favicon when Chromium has it (image://favicon/... only resolves while a page of that site is
// open), otherwise a tile with the site's first letter in a colour picked from its name.
import QtQuick
import Lomiri.Components

Item {
    id: si
    property string url: ""
    property string icon: ""
    property real size: units.gu(4)
    width: size; height: size
    readonly property string host: { var m = /^[a-z]+:\/\/(?:www\.)?([^\/?#:]+)/i.exec(url); return m ? m[1] : "" }
    readonly property var hues: [0.04, 0.09, 0.55, 0.62, 0.75, 0.83, 0.95, 0.35]
    readonly property real hue: { var h = 0; for (var i = 0; i < host.length; i++) h = (h * 31 + host.charCodeAt(i)) % 997; return hues[h % hues.length] }

    Rectangle {
        anchors.fill: parent
        radius: width * 0.3
        visible: !fav.visible
        color: Qt.hsla(si.hue, 0.55, st.dark ? 0.32 : 0.86, 1)
        Label {
            anchors.centerIn: parent
            text: si.host ? si.host.charAt(0).toUpperCase() : "?"
            font.pixelSize: si.size * 0.48
            font.weight: Font.DemiBold
            color: Qt.hsla(si.hue, 0.7, st.dark ? 0.82 : 0.3, 1)
        }
    }
    Image {
        id: fav
        anchors.centerIn: parent
        width: si.size * 0.72; height: width
        source: si.icon
        sourceSize { width: si.size * 2; height: si.size * 2 }
        visible: status === Image.Ready && si.icon !== ""
        smooth: true
    }
    Rectangle {                                  // a soft tile behind real favicons too
        anchors.fill: parent
        z: -1
        radius: width * 0.3
        visible: fav.visible
        color: st.surface2
    }
}
