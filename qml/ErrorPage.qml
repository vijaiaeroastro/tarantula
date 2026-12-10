// Shown over the page area when a page can't load (no connection, unknown address, ...) or its process died.
// Chromium's own error page is off (settings.errorPageEnabled: false) so this one matches the rest of the app:
// the spider, a little tangled, over a faint web.
import QtQuick
import Lomiri.Components

Rectangle {
    id: ep
    property string title: ""
    property string detail: ""
    property string url: ""
    signal retry()
    visible: false
    color: st.bg

    function show(t, d, u) { title = t; detail = d; url = u; visible = true }

    MouseArea { anchors.fill: parent }
    Web { anchors.fill: parent; centreY: parent.height * 0.38; strength: 0.05 }

    Column {
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: units.gu(4) }
        spacing: units.gu(1.6)
        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            width: units.gu(11); height: width
            source: Qt.resolvedUrl("../assets/spider.png")
            sourceSize { width: units.gu(22); height: units.gu(22) }
            smooth: true
            opacity: 0.85
            rotation: -12
            SequentialAnimation on rotation {
                running: ep.visible && !st.lowEnergy; loops: Animation.Infinite
                NumberAnimation { to: 12; duration: 1600; easing.type: Easing.InOutSine }
                NumberAnimation { to: -12; duration: 1600; easing.type: Easing.InOutSine }
            }
        }
        Item { width: 1; height: units.gu(1) }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: ep.title
            font.pixelSize: st.big
            font.weight: Font.DemiBold
            color: st.text
            wrapMode: Text.Wrap
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: ep.detail
            font.pixelSize: st.body
            color: st.sub
            wrapMode: Text.Wrap
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: ep.url
            elide: Text.ElideMiddle
            font.pixelSize: st.tiny
            color: st.faint
        }
        Item { width: 1; height: units.gu(1) }
        PillButton {
            anchors.horizontalCenter: parent.horizontalCenter
            text: i18n.tr("Try again")
            primary: true
            onClicked: ep.retry()
        }
    }
}
