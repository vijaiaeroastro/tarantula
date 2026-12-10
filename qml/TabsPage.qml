// The tabs overview (the tabs button): cards with a look at each page in two columns, rising from the bar. Tap a card
// to go to it, swipe it sideways or tap its × to close it. On top a switch between normal and private tabs; at the
// bottom a new tab button (private in private) and "Close all".
import QtQuick
import Lomiri.Components

Rectangle {
    id: tp
    property var tabs: []
    property var current: null
    property bool privateMode: false
    property bool shown: false
    signal picked(var tab)
    signal closeRequested(var tab)
    signal newRequested(bool priv)
    signal closeAllRequested(bool priv)

    readonly property var shownTabs: tabs.filter(function(t) { return t.incognito === tp.privateMode })
    readonly property color mark: privateMode ? st.priv : st.accent
    function open(priv) { privateMode = priv; shown = true; grid.positionViewAtIndex(Math.max(0, shownTabs.indexOf(current)), GridView.Contain) }
    function close() { shown = false }

    anchors.fill: parent
    color: st.bg
    visible: opacity > 0
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: st.fast } }
    transform: Translate { y: tp.shown ? 0 : units.gu(6); Behavior on y { NumberAnimation { duration: st.med; easing.type: Easing.OutCubic } } }

    MouseArea { anchors.fill: parent }

    // ---- top: back, normal / private
    Item {
        id: head
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: units.gu(8)
        AbstractButton {
            id: back
            anchors { left: parent.left; leftMargin: units.gu(1); verticalCenter: parent.verticalCenter }
            width: units.gu(5); height: width
            onClicked: tp.close()
            Rectangle { anchors.fill: parent; radius: width / 2; color: st.surface2; opacity: back.pressed ? 1 : 0 }
            Icon { anchors.centerIn: parent; width: units.gu(2.6); height: width; name: "go-down"; color: st.text }
        }
        Rectangle {
            id: seg
            anchors.centerIn: parent
            width: units.gu(26); height: units.gu(4.6)
            radius: height / 2
            color: st.surface2
            Rectangle {                              // the sliding highlight
                width: parent.width / 2 - units.gu(0.6); height: parent.height - units.gu(0.8)
                y: units.gu(0.4)
                x: tp.privateMode ? parent.width / 2 + units.gu(0.2) : units.gu(0.4)
                Behavior on x { NumberAnimation { duration: st.med; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
                radius: height / 2
                color: tp.mark
                Behavior on color { ColorAnimation { duration: st.med } }
            }
            Row {
                anchors.fill: parent
                Repeater {
                    model: [false, true]
                    delegate: AbstractButton {
                        width: seg.width / 2; height: seg.height
                        onClicked: tp.privateMode = modelData
                        readonly property bool on: tp.privateMode === modelData
                        readonly property int n: tp.tabs.filter(function(t) { return t.incognito === modelData }).length
                        Row {
                            anchors.centerIn: parent
                            spacing: units.gu(0.6)
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: units.gu(1.9); height: width
                                name: modelData ? "private-browsing" : "browser-tabs"
                                color: on ? st.inkOnAccent : st.sub
                            }
                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: (modelData ? i18n.tr("Private") : i18n.tr("Tabs")) + (n ? "  " + n : "")
                                font.pixelSize: st.small
                                font.weight: Font.DemiBold
                                color: on ? st.inkOnAccent : st.sub
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- the cards
    GridView {
        id: grid
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: foot.top
                  leftMargin: units.gu(1); rightMargin: units.gu(1) }
        clip: true
        cellWidth: width / 2
        cellHeight: cellWidth * 1.42
        model: tp.shownTabs
        boundsBehavior: Flickable.StopAtBounds
        add: Transition { NumberAnimation { property: "scale"; from: 0.8; to: 1; duration: st.med; easing.type: Easing.OutBack } }
        displaced: Transition { NumberAnimation { properties: "x,y"; duration: st.med; easing.type: Easing.OutCubic } }

        delegate: Item {
            id: cell
            width: grid.cellWidth; height: grid.cellHeight
            readonly property var t: modelData
            readonly property bool isCurrent: t === tp.current

            Item {
                id: card
                width: parent.width - units.gu(1.4); height: parent.height - units.gu(1.4)
                y: units.gu(0.7)
                x: units.gu(0.7)
                opacity: 1 - Math.min(0.8, Math.abs(x - units.gu(0.7)) / cell.width)
                Behavior on x { enabled: !swipe.drag.active; NumberAnimation { duration: st.med; easing.type: Easing.OutCubic } }

                Shadow { anchors.fill: face; radius: face.radius; spread: units.gu(0.8); strength: st.dark ? 0.35 : 0.1 }
                Rectangle {
                    id: face
                    anchors.fill: parent
                    radius: units.gu(2.2)
                    color: st.surface
                    border { width: cell.isCurrent ? units.dp(2.5) : units.dp(1); color: cell.isCurrent ? tp.mark : st.line }
                    clip: true

                    Item {                           // the title row
                        id: titleRow
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        height: units.gu(4.6)
                        SiteIcon {
                            id: fav
                            anchors { left: parent.left; leftMargin: units.gu(1); verticalCenter: parent.verticalCenter }
                            size: units.gu(2.4)
                            url: cell.t.url
                            icon: cell.t.icon
                            visible: !cell.t.atStart
                        }
                        Label {
                            anchors { left: fav.right; leftMargin: units.gu(0.8); right: closeBtn.left; verticalCenter: parent.verticalCenter }
                            text: cell.t.atStart || !cell.t.url ? i18n.tr("Start page") : (cell.t.title || cell.t.url)
                            font.pixelSize: st.small
                            font.weight: Font.DemiBold
                            color: st.text
                            elide: Text.ElideRight
                        }
                        Item {                       // the close mark; taps on it are caught by the swipe area (below)
                            id: closeBtn
                            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                            width: units.gu(4.6)
                            property bool pressed: false
                            Rectangle { anchors.centerIn: parent; width: units.gu(3.2); height: width; radius: width / 2
                                        color: closeBtn.pressed ? st.line : st.surface3 }
                            Icon { anchors.centerIn: parent; width: units.gu(1.7); height: width; name: "close"; color: st.text }
                        }
                    }
                    Rectangle {                      // the page
                        anchors { left: parent.left; right: parent.right; top: titleRow.bottom; bottom: parent.bottom
                                  margins: units.gu(0.6); topMargin: 0 }
                        radius: units.gu(1.6)
                        color: st.surface2
                        clip: true
                        Image {
                            anchors.fill: parent
                            source: cell.t.atStart ? "" : cell.t.thumb
                            fillMode: Image.PreserveAspectCrop
                            verticalAlignment: Image.AlignTop
                            visible: status === Image.Ready
                            asynchronous: true
                        }
                        Image {                      // start page / not loaded yet: the logo or the site's mark
                            anchors.centerIn: parent
                            width: units.gu(6); height: width
                            visible: cell.t.atStart || !cell.t.thumb
                            source: cell.t.atStart || !cell.t.url ? Qt.resolvedUrl("../assets/spider.png") : ""
                            sourceSize { width: units.gu(12); height: units.gu(12) }
                            opacity: 0.85
                        }
                        SiteIcon {
                            anchors.centerIn: parent
                            size: units.gu(6)
                            visible: !cell.t.atStart && !cell.t.thumb && cell.t.url !== ""
                            url: cell.t.url
                            icon: cell.t.icon
                        }
                        Rectangle {                  // loading
                            anchors { left: parent.left; bottom: parent.bottom }
                            height: units.dp(3)
                            width: parent.width * (cell.t.web ? cell.t.web.loadProgress / 100 : 0)
                            visible: cell.t.loading
                            color: tp.mark
                        }
                    }
                }
            }
            MouseArea {
                id: swipe
                anchors.fill: parent
                drag { target: card; axis: Drag.XAxis; threshold: units.gu(1.5) }
                preventStealing: drag.active
                // this area covers the card (for swiping), so it also takes taps on the close mark: a tap in the
                // card's top-right corner (generous, a thumb) closes the tab, anywhere else opens it
                function onClose(m) { return m.x > card.x + card.width - units.gu(6.5) && m.y < card.y + units.gu(6) }
                onPressed: function(m) { closeBtn.pressed = onClose(m) }
                onCanceled: closeBtn.pressed = false
                onClicked: function(m) { closeBtn.pressed = false; if (onClose(m)) tp.closeRequested(cell.t); else tp.picked(cell.t) }
                onReleased: {
                    closeBtn.pressed = false
                    var moved = card.x - units.gu(0.7)
                    if (Math.abs(moved) > cell.width * 0.35) {
                        card.x = moved > 0 ? cell.width * 1.2 : -cell.width * 1.2
                        gone.start()
                    } else card.x = units.gu(0.7)
                }
            }
            Timer { id: gone; interval: st.med + 20; onTriggered: tp.closeRequested(cell.t) }
        }

        // nothing here
        Column {
            anchors.centerIn: parent
            visible: tp.shownTabs.length === 0
            spacing: units.gu(1.5)
            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                width: units.gu(6); height: width
                name: tp.privateMode ? "private-browsing" : "browser-tabs"
                color: st.faint
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tp.privateMode ? i18n.tr("No private tabs") : i18n.tr("No tabs")
                font.pixelSize: st.body
                color: st.sub
            }
        }
    }

    // ---- bottom: close all, new tab
    Item {
        id: foot
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: units.gu(11)
        AbstractButton {
            id: closeAll
            anchors { left: parent.left; leftMargin: units.gu(2); verticalCenter: plus.verticalCenter }
            width: caLbl.implicitWidth + units.gu(3); height: units.gu(5)
            visible: tp.shownTabs.length > 1
            onClicked: dialog.open({ title: tp.privateMode ? i18n.tr("Close all private tabs?") : i18n.tr("Close all tabs?"),
                                     buttons: [{ text: i18n.tr("Cancel"), run: function() {} },
                                               { text: i18n.tr("Close all"), primary: true,
                                                 run: function() { tp.closeAllRequested(tp.privateMode) } }] })
            Rectangle { anchors.fill: parent; radius: height / 2; color: st.surface2; opacity: closeAll.pressed ? 1 : 0 }
            Label { id: caLbl; anchors.centerIn: parent; text: i18n.tr("Close all"); font.pixelSize: st.body; color: st.sub }
        }
        AbstractButton {
            id: plus
            anchors.centerIn: parent
            width: units.gu(7.5); height: width
            onClicked: tp.newRequested(tp.privateMode)
            scale: pressed ? 0.9 : 1
            Behavior on scale { NumberAnimation { duration: st.fast } }
            Shadow { anchors.fill: plusBg; radius: plusBg.radius; spread: units.gu(1); strength: st.dark ? 0.45 : 0.18 }
            Rectangle {
                id: plusBg
                anchors.fill: parent
                radius: width / 2
                gradient: Gradient {
                    GradientStop { position: 0; color: tp.privateMode ? Qt.lighter(st.priv, 1.15) : st.a1 }
                    GradientStop { position: 1; color: tp.privateMode ? Qt.darker(st.priv, 1.3) : st.a2 }
                }
            }
            Icon { anchors.centerIn: parent; width: units.gu(3.2); height: width; name: "add"; color: "#FFFFFF" }
        }
    }
}
