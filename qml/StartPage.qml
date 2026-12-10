// The start page (home, and a fresh start): the Tarantula logo glowing over a faint web, with the most visited
// sites under it. Searching is the bar's job (one place to type). In a private tab: a mask and what private means.
import QtQuick
import Lomiri.Components

Rectangle {
    id: sp
    property bool incognito: false
    property var sites: []                     // most visited: [{ url, title, icon, host }]
    signal siteOpened(string url)
    color: st.bg

    MouseArea { anchors.fill: parent }        // keeps taps off the page underneath

    // a slow ember glow behind the logo
    Rectangle {
        id: glow
        anchors.centerIn: logo
        width: logo.width * 2.6; height: width; radius: width / 2
        color: "transparent"
        Repeater {
            model: 10
            Rectangle {
                anchors.centerIn: parent
                width: glow.width * (1 - index / 10); height: width; radius: width / 2
                color: st.a2
                opacity: (st.dark ? 0.035 : 0.025)
            }
        }
        SequentialAnimation on scale {
            running: sp.visible && !st.lowEnergy; loops: Animation.Infinite
            NumberAnimation { to: 1.08; duration: 2600; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0.94; duration: 2600; easing.type: Easing.InOutSine }
        }
    }
    Web { anchors.fill: parent; centreY: logo.y + logo.height / 2; strength: st.dark ? 0.06 : 0.08 }

    Image {
        id: logo
        anchors { horizontalCenter: parent.horizontalCenter; bottom: name.top; bottomMargin: units.gu(2) }
        width: units.gu(13); height: width
        source: Qt.resolvedUrl("../assets/spider.png")
        sourceSize { width: units.gu(26); height: units.gu(26) }
        smooth: true
        // drops in on its thread when the page appears; a toy too: tap and it bobs, pull it down and let go and it
        // springs back up the thread, tap it fast and it spins
        transform: [
            Translate { id: drop; y: 0 },
            Rotation { id: twist; origin.x: logo.width / 2; origin.y: 0; angle: 0 }
        ]
        MouseArea {
            id: toy
            anchors.fill: parent
            anchors.margins: -units.gu(1.5)
            property real startY: 0
            property bool pulled: false
            property int taps: 0
            onPressed: function(m) { spring.stop(); bob.stop(); startY = m.y; pulled = false }
            onPositionChanged: function(m) {
                var d = m.y - startY
                if (d > units.gu(1)) pulled = true
                if (pulled) drop.y = Math.max(0, Math.min(units.gu(16), d * 0.8))
            }
            onReleased: {
                if (pulled) { Haptics.play(); spring.start(); return }
                taps++; tapReset.restart()
                if (taps >= 5) { taps = 0; spin.restart() } else bob.restart()
            }
            Timer { id: tapReset; interval: 600; onTriggered: toy.taps = 0 }
        }
    }
    SpringAnimation { id: spring; target: drop; property: "y"; to: 0; spring: 3.5; damping: 0.12; epsilon: 0.3 }
    SequentialAnimation {
        id: bob
        ParallelAnimation {
            NumberAnimation { target: drop; property: "y"; to: units.gu(2.5); duration: 140; easing.type: Easing.OutQuad }
            SequentialAnimation {
                NumberAnimation { target: twist; property: "angle"; to: 9; duration: 90 }
                NumberAnimation { target: twist; property: "angle"; to: -7; duration: 120 }
                NumberAnimation { target: twist; property: "angle"; to: 4; duration: 120 }
                NumberAnimation { target: twist; property: "angle"; to: 0; duration: 140 }
            }
        }
        SpringAnimation { target: drop; property: "y"; to: 0; spring: 4; damping: 0.15; epsilon: 0.3 }
    }
    SequentialAnimation {
        id: spin
        NumberAnimation { target: drop; property: "y"; to: units.gu(3); duration: 150; easing.type: Easing.OutQuad }
        NumberAnimation { target: logo; property: "rotation"; from: 0; to: 360; duration: 700; easing.type: Easing.InOutBack }
        PropertyAction { target: logo; property: "rotation"; value: 0 }
        SpringAnimation { target: drop; property: "y"; to: 0; spring: 4; damping: 0.15; epsilon: 0.3 }
    }
    onVisibleChanged: if (visible && !st.lowEnergy) dropIn.restart()
    SequentialAnimation {
        id: dropIn
        NumberAnimation { target: drop; property: "y"; from: -units.gu(6); to: 0; duration: 700; easing.type: Easing.OutBounce }
    }
    Rectangle {                                    // the thread
        anchors { horizontalCenter: logo.horizontalCenter; bottom: logo.top; bottomMargin: -units.gu(1) - drop.y }
        width: units.dp(1.5)
        height: logo.y + units.gu(1) + drop.y
        color: st.sub
        opacity: 0.35
    }

    Label {
        id: name
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -units.gu(2) }
        text: sp.incognito ? i18n.tr("Private") : "Tarantula"
        font.pixelSize: st.hero
        font.weight: Font.Light
        font.letterSpacing: units.gu(0.3)
        color: st.text
    }

    Label {                                        // private: what it means
        anchors { left: parent.left; right: parent.right; top: name.bottom; margins: units.gu(4); topMargin: units.gu(3) }
        visible: sp.incognito
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: i18n.tr("Pages you open in private tabs aren't kept in your history, and their cookies are gone when you close the last private tab. Downloads and bookmarks are kept.")
        font.pixelSize: st.small
        color: st.sub
    }

    Grid {                                         // the most visited sites
        id: sitesGrid
        anchors { horizontalCenter: parent.horizontalCenter; top: name.bottom; topMargin: units.gu(4) }
        visible: !sp.incognito
        columns: 4
        rowSpacing: units.gu(1.5)
        readonly property real cell: Math.min(units.gu(10), (sp.width - units.gu(6)) / 4)
        Repeater {
            model: sp.sites
            delegate: AbstractButton {
                width: sitesGrid.cell; height: units.gu(9.5)
                onClicked: sp.siteOpened(modelData.url)
                scale: pressed ? 0.92 : 1
                Behavior on scale { NumberAnimation { duration: st.fast } }
                SiteIcon {
                    id: tile
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: units.gu(0.5) }
                    size: units.gu(5.6)
                    url: modelData.url
                    icon: modelData.icon || ""
                }
                Label {
                    anchors { left: parent.left; right: parent.right; top: tile.bottom; topMargin: units.gu(0.8) }
                    horizontalAlignment: Text.AlignHCenter
                    text: String(modelData.host || "").replace(/\.(com|org|net|in|co\.uk|io)$/, "")
                    font.pixelSize: st.tiny
                    color: st.sub
                    elide: Text.ElideRight
                }
            }
        }
    }
}
