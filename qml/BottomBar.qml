// The bottom bar (address bar and buttons at the bottom, in thumb reach): a floating rounded card with the address pill (the site's icon and name; tap to type an address or
// a search) over back, forward, the Tarantula logo (start page), tabs and menu. While scrolling down it shrinks to a
// small capsule with just the site's name (tap it to bring the bar back). The load progress is an ember glow along
// the pill (or the capsule).
import QtQuick
import Lomiri.Components

Item {
    id: bar
    property var view
    property bool expanded: true               // false = the capsule
    property bool hidden: false                // keyboard / find bar / fullscreen: out of the way
    property bool showTabs: true
    property bool incognito: false             // a private tab: purple pill, mask instead of the favicon
    property int tabCount: 1
    property bool atStart: false               // the start page is showing
    signal editRequested()
    signal expandRequested()
    signal homeRequested()
    signal tabsRequested()
    signal menuRequested()

    // room the page leaves for the bar
    readonly property real space: hidden || !expanded ? 0 : fullHeight + st.gap * 2
    readonly property real fullHeight: units.gu(11)
    readonly property real miniHeight: units.gu(3.8)

    readonly property string pageUrl: view && !atStart ? String(view.url) : ""
    readonly property bool loading: view && view.loading && !atStart
    readonly property bool certProblem: root.currentTab ? root.currentTab.certProblem : false
    readonly property bool secure: /^https:/.test(pageUrl) && !certProblem
    readonly property bool insecure: /^http:/.test(pageUrl) || (/^https:/.test(pageUrl) && certProblem)
    function shortUrl(u) {
        if (!u || u === "about:blank") return ""
        var m = /^[a-z]+:\/\/([^\/?#]+)/i.exec(u)
        return m ? m[1].replace(/^www\./, "").replace(/:\d+$/, "") : u
    }
    readonly property string site: shortUrl(pageUrl)

    height: fullHeight + st.gap * 2

    Shadow { anchors.fill: card; radius: card.radius; visible: card.opacity > 0 }

    Rectangle {
        id: card
        readonly property real fullWidth: bar.width - st.gap * 2
        width: bar.expanded ? fullWidth : Math.min(fullWidth, miniRow.implicitWidth + units.gu(4))
        height: bar.expanded ? bar.fullHeight : bar.miniHeight
        x: (bar.width - width) / 2
        y: bar.hidden ? bar.height + units.gu(2) : bar.height - height - (bar.expanded ? st.gap : units.gu(1))
        radius: bar.expanded ? st.radius : height / 2
        color: st.surface
        border { width: units.dp(1); color: st.line }
        opacity: bar.hidden ? 0 : 1
        clip: true
        Behavior on width { NumberAnimation { duration: st.med; easing.type: Easing.OutBack; easing.overshoot: 0.6 } }
        Behavior on height { NumberAnimation { duration: st.med; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: st.med; easing.type: Easing.OutCubic } }
        Behavior on radius { NumberAnimation { duration: st.med } }
        Behavior on opacity { NumberAnimation { duration: st.fast } }

        // ---- the capsule
        AbstractButton {
            anchors.fill: parent
            visible: opacity > 0
            opacity: bar.expanded ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: st.fast } }
            onClicked: bar.expandRequested()
            Row {
                id: miniRow
                anchors.centerIn: parent
                spacing: units.gu(0.7)
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: units.gu(1.6); height: width
                    visible: bar.secure || bar.insecure
                    name: bar.secure ? "lock" : "security-alert"
                    color: bar.secure ? st.sub : st.danger
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: bar.site || "Tarantula"
                    font.pixelSize: st.small
                    font.weight: Font.DemiBold
                    color: st.text
                }
            }
            Glow { anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                   active: bar.loading; progress: bar.view ? bar.view.loadProgress : 0 }
        }

        // ---- the full bar
        Item {
            anchors.fill: parent
            visible: opacity > 0
            opacity: bar.expanded ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: st.fast } }

            AbstractButton {
                id: pill
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: units.gu(1) }
                height: units.gu(4.8)
                onClicked: bar.editRequested()
                Rectangle {
                    id: pillBg
                    anchors.fill: parent
                    radius: height / 2
                    color: pill.pressed ? st.surface3 : st.surface2
                    border { width: bar.incognito ? units.dp(1.5) : 0; color: st.priv }
                    Behavior on color { ColorAnimation { duration: st.fast } }
                }
                Item {
                    id: siteMark
                    anchors { left: parent.left; leftMargin: units.gu(1.4); verticalCenter: parent.verticalCenter }
                    width: units.gu(2.2); height: width
                    Image {
                        id: favicon
                        anchors.fill: parent
                        source: bar.view && !bar.atStart && bar.site !== "" ? bar.view.icon : ""
                        sourceSize { width: units.gu(4); height: units.gu(4) }
                        visible: status === Image.Ready && !bar.incognito
                        smooth: true
                    }
                    Icon {
                        anchors.fill: parent
                        visible: bar.incognito
                        name: "private-browsing"
                        color: st.priv
                    }
                    Icon {
                        anchors.fill: parent
                        visible: !favicon.visible && !bar.incognito
                        name: bar.site !== "" ? "stock_website" : "search"
                        color: bar.site !== "" ? st.sub : st.accent
                    }
                }
                Row {
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - units.gu(11))
                    spacing: units.gu(0.6)
                    Icon {
                        id: lockIc
                        anchors.verticalCenter: parent.verticalCenter
                        width: visible ? units.gu(1.6) : 0; height: units.gu(1.6)
                        visible: bar.secure || bar.insecure
                        name: bar.secure ? "lock" : "security-alert"
                        color: bar.secure ? st.sub : st.danger
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.parent.width - units.gu(13))
                        text: bar.site || i18n.tr("Search or type an address")
                        font.pixelSize: st.body
                        font.weight: bar.site ? Font.DemiBold : Font.Normal
                        color: bar.site ? st.text : st.faint
                        elide: Text.ElideRight
                    }
                }
                AbstractButton {
                    id: reload
                    anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                    width: units.gu(5)
                    visible: bar.site !== ""
                    onClicked: bar.loading ? bar.view.stop() : bar.view.reload()
                    Icon {
                        anchors.centerIn: parent
                        width: units.gu(2.2); height: width
                        name: bar.loading ? "close" : "reload"
                        color: st.sub
                        rotation: reload.pressed ? 90 : 0
                        Behavior on rotation { NumberAnimation { duration: st.med } }
                    }
                }
                Glow {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                              leftMargin: pillBg.radius * 0.6; rightMargin: pillBg.radius * 0.6 }
                    active: bar.loading; progress: bar.view ? bar.view.loadProgress : 0
                }
            }

            Item {
                id: buttons
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; top: pill.bottom
                          leftMargin: units.gu(0.5); rightMargin: units.gu(0.5) }
                BarButton { id: backBtn; anchors.left: parent.left; icon: "go-previous"
                            enabled: bar.view && (bar.view.canGoBack || bar.atStart); onClicked: root.goBack() }
                BarButton { anchors.left: backBtn.right; icon: "go-next"
                            enabled: bar.view && bar.view.canGoForward && !bar.atStart; onClicked: bar.view.goForward() }

                // home (the start page)
                AbstractButton {
                    id: logo
                    anchors.centerIn: parent
                    width: units.gu(6); height: parent.height
                    onClicked: bar.homeRequested()
                    Icon {
                        anchors.centerIn: parent
                        width: units.gu(2.6); height: width
                        name: "go-home"
                        color: bar.atStart ? st.accent : st.text
                        scale: logo.pressed ? 0.88 : 1
                        Behavior on scale { NumberAnimation { duration: st.fast } }
                    }
                }

                BarButton { id: menuBtn; anchors.right: parent.right; icon: "navigation-menu"; onClicked: bar.menuRequested() }
                BarButton {
                    anchors.right: menuBtn.left
                    visible: bar.showTabs
                    onClicked: bar.tabsRequested()
                    Rectangle {
                        anchors.centerIn: parent
                        width: units.gu(2.5); height: width; radius: units.dp(6)
                        color: "transparent"
                        border { width: units.dp(2); color: bar.incognito ? st.priv : st.text }
                        Label {
                            anchors.centerIn: parent
                            text: bar.tabCount > 99 ? "∞" : bar.tabCount
                            font.pixelSize: st.tiny
                            font.weight: Font.Bold
                            color: bar.incognito ? st.priv : st.text
                        }
                    }
                }
            }
        }
    }

    // the ember glow: load progress
    component Glow: Item {
        id: glowRoot
        property bool active: false
        property real progress: 0
        height: units.dp(3)
        visible: active
        Rectangle {
            id: beam
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: glowRoot.width * Math.max(0.05, glowRoot.progress / 100)
            radius: height / 2
            Behavior on width { NumberAnimation { duration: st.med; easing.type: Easing.OutCubic } }
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: st.a2 }
                GradientStop { position: 1; color: st.a1 }
            }
        }
        Rectangle {                                // the bright head of the beam
            x: beam.width - width / 2
            anchors.verticalCenter: beam.verticalCenter
            width: units.gu(1.6); height: units.gu(0.9); radius: height / 2
            color: st.a1
            opacity: 0.55
            SequentialAnimation on opacity {
                running: glowRoot.active && !st.lowEnergy; loops: Animation.Infinite
                NumberAnimation { to: 0.2; duration: 500 }
                NumberAnimation { to: 0.6; duration: 500 }
            }
        }
    }

    component BarButton: AbstractButton {
        property string icon: ""
        width: units.gu(6.5); height: parent.height
        opacity: enabled ? 1 : 0.3
        Behavior on opacity { NumberAnimation { duration: st.fast } }
        Rectangle {
            anchors.centerIn: parent
            width: units.gu(5); height: units.gu(4.4); radius: height / 2
            color: st.surface2
            opacity: parent.pressed ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: st.fast } }
        }
        Icon {
            anchors.centerIn: parent
            width: units.gu(2.5); height: width
            name: parent.icon
            visible: name !== ""
            color: st.text
        }
    }
}
