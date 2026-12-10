// Settings: a page that slides in from the right, its
// settings grouped on cards. Everything applies at once and is kept in Main.qml's store.
//   Appearance   mode, theme, dark websites, text size
//   Browsing     search engine, what opens at start, desktop site, videos playing by themselves
//   Privacy      ad blocking, sites ads are allowed on, JavaScript, clear cookies and cache
//   Permissions  what sites were allowed or blocked (location, camera, microphone, notifications); tap to forget
//   Energy       low energy mode (off / on / automatic at low battery) and what it does
//   Ad blocking  the lists: rules, last update, update now
//   Debug        debug access (DevTools on the phone's loopback), engine versions
import QtQuick
import QtWebEngine
import Lomiri.Components

Rectangle {
    id: page
    property var store
    property var adblockInfo: ({ rules: 0, cosmetic: 0 })
    property string battery: ""
    property var permissions: []               // WebEnginePermission objects the profile keeps
    signal closed()
    signal permissionReset(var p)
    signal modePicked(string m)
    signal clearData()
    signal updateLists()
    signal adblockSiteRemoved(string host)

    visible: x < parent.width
    x: shown ? 0 : parent.width
    width: parent.width; height: parent.height
    color: st.bg
    property bool shown: false
    Behavior on x { NumberAnimation { duration: st.med; easing.type: Easing.OutCubic } }
    function open() { shown = true; flick.contentY = 0 }
    function close() { shown = false; closed() }

    MouseArea { anchors.fill: parent }

    // header
    Item {
        id: head
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: units.gu(8)
        AbstractButton {
            id: back
            anchors { left: parent.left; leftMargin: units.gu(1); verticalCenter: parent.verticalCenter }
            width: units.gu(5); height: width
            onClicked: page.close()
            Rectangle { anchors.fill: parent; radius: width / 2; color: st.surface2; opacity: back.pressed ? 1 : 0 }
            Icon { anchors.centerIn: parent; width: units.gu(2.6); height: width; name: "go-previous"; color: st.text }
        }
        Label {
            anchors { left: back.right; leftMargin: units.gu(1); verticalCenter: parent.verticalCenter }
            text: i18n.tr("Settings")
            font.pixelSize: st.hero * 0.8
            font.weight: Font.DemiBold
            color: st.text
        }
    }

    Flickable {
        id: flick
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom }
        contentHeight: col.height + units.gu(4) + root.keyboardHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; margins: st.gap }
            topPadding: units.gu(0.5)
            spacing: units.gu(3.2)

            // ---------------- Appearance
            Section {
                title: i18n.tr("Appearance")
                Chips {
                    title: i18n.tr("Mode")
                    options: [{ k: "system", t: i18n.tr("System") }, { k: "light", t: i18n.tr("Light") }, { k: "dark", t: i18n.tr("Dark") }]
                    current: page.store.mode
                    onPicked: function(k) { page.modePicked(k) }
                }
                Item {
                    width: parent.width; height: themeLbl.y + themeLbl.height + units.gu(1.3) + themeRow.height + units.gu(1.4)
                    Hairline {}
                    Label { id: themeLbl; x: units.gu(2); y: units.gu(1.9); text: i18n.tr("Theme"); font.pixelSize: st.body; color: st.text }
                    Flow {
                        id: themeRow
                        anchors { left: parent.left; right: parent.right; top: themeLbl.bottom; leftMargin: units.gu(2); rightMargin: units.gu(2); topMargin: units.gu(1.3) }
                        spacing: units.gu(1.2)
                        Repeater {
                            model: st.order
                            delegate: AbstractButton {
                                readonly property var th: st.themes[modelData]
                                readonly property bool picked: page.store.theme === modelData
                                width: units.gu(6.4); height: units.gu(8.6)
                                onClicked: page.store.theme = modelData
                                Rectangle {
                                    id: sw
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: units.gu(5.6); height: width; radius: width / 2
                                    color: st.dark ? th.d[1] : th.l[1]
                                    border { width: picked ? units.dp(3) : units.dp(1); color: picked ? st.accent : st.line }
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: parent.width * 0.52; height: width; radius: width / 2
                                        gradient: Gradient {
                                            GradientStop { position: 0; color: th.a1 }
                                            GradientStop { position: 1; color: th.a2 }
                                        }
                                    }
                                }
                                Label {
                                    anchors { top: sw.bottom; topMargin: units.gu(0.6); horizontalCenter: parent.horizontalCenter }
                                    text: th.name
                                    font.pixelSize: st.tiny
                                    color: picked ? st.text : st.sub
                                }
                            }
                        }
                    }
                }
                Toggle {
                    title: i18n.tr("Dark websites")
                    subtitle: st.dark ? i18n.tr("Darken sites that only come in light") : i18n.tr("Only while Tarantula is dark")
                    checked: page.store.darkPages
                    onToggled: page.store.darkPages = !page.store.darkPages
                }
                Chips {
                    title: i18n.tr("Text size")
                    options: [{ k: "0.85", t: "85%" }, { k: "1", t: "100%" }, { k: "1.15", t: "115%" }, { k: "1.3", t: "130%" }, { k: "1.5", t: "150%" }]
                    current: String(page.store.textScale)
                    onPicked: function(k) { page.store.textScale = Number(k) }
                }
            }

            // ---------------- Browsing
            Section {
                title: i18n.tr("Browsing")
                Chips {
                    title: i18n.tr("Search with")
                    options: [{ k: "duckduckgo", t: "DuckDuckGo" }, { k: "google", t: "Google" }, { k: "startpage", t: "Startpage" }, { k: "bing", t: "Bing" }]
                    current: page.store.engine
                    onPicked: function(k) { page.store.engine = k }
                }
                Toggle {
                    title: i18n.tr("Search predictions")
                    subtitle: i18n.tr("Suggestions from your search engine as you type. What you type is sent to it; never from private tabs. Not with Bing")
                    checked: page.store.predict
                    onToggled: page.store.predict = !page.store.predict
                }
                Chips {
                    title: i18n.tr("When Tarantula opens")
                    options: [{ k: "last", t: i18n.tr("Last page") }, { k: "start", t: i18n.tr("Start page") }]
                    current: page.store.openWith
                    onPicked: function(k) { page.store.openWith = k }
                }
                Toggle {
                    title: i18n.tr("Desktop sites")
                    subtitle: i18n.tr("Every site. For one site only: menu → Desktop site")
                    checked: page.store.desktop
                    onToggled: page.store.desktop = !page.store.desktop
                }
                Toggle {
                    title: i18n.tr("Videos play by themselves")
                    subtitle: i18n.tr("Off: a video starts when you tap it")
                    checked: page.store.autoplay
                    onToggled: page.store.autoplay = !page.store.autoplay
                }
            }

            // ---------------- Privacy
            Section {
                title: i18n.tr("Privacy and security")
                Toggle {
                    title: i18n.tr("Block ads and trackers")
                    subtitle: i18n.tr("EasyList and EasyPrivacy, on every site you haven't allowed")
                    checked: page.store.adblock
                    onToggled: page.store.adblock = !page.store.adblock
                }
                Repeater {
                    model: { try { return JSON.parse(page.store.adblockOff) } catch (e) { return [] } }
                    delegate: Row2 {
                        title: modelData
                        subtitle: i18n.tr("Ads allowed")
                        glyph: "close"
                        onActivated: page.adblockSiteRemoved(modelData)
                    }
                }
                Toggle {
                    title: i18n.tr("JavaScript")
                    subtitle: i18n.tr("Most sites need it; off makes some pages faster and quieter")
                    checked: page.store.javascript
                    onToggled: page.store.javascript = !page.store.javascript
                }
                Row2 {
                    title: i18n.tr("Clear cookies and cache")
                    subtitle: i18n.tr("Signs you out of websites")
                    danger: true
                    glyph: "delete"
                    onActivated: page.clearData()
                }
            }

            // ---------------- Site permissions
            Section {
                title: i18n.tr("Site permissions")
                Label {
                    x: units.gu(2); width: parent.width - units.gu(4)
                    topPadding: units.gu(1.8); bottomPadding: units.gu(1.8)
                    visible: page.permissions.length === 0
                    wrapMode: Text.Wrap
                    font.pixelSize: st.small
                    color: st.sub
                    text: i18n.tr("Sites ask before using your location, camera, microphone or notifications. What you answer shows here.")
                }
                Repeater {
                    model: page.permissions
                    delegate: Row2 {
                        readonly property bool granted: modelData.state === WebEnginePermission.State.Granted
                        title: String(modelData.origin).replace(/^https?:\/\/(www\.)?/, "").replace(/\/$/, "")
                        subtitle: (granted ? i18n.tr("Allowed to %1") : i18n.tr("Blocked from %1")).arg(root.permissionName(modelData.permissionType))
                        glyph: "close"
                        onActivated: page.permissionReset(modelData)
                    }
                }
            }

            // ---------------- Energy
            Section {
                title: i18n.tr("Energy")
                Chips {
                    title: i18n.tr("Low energy mode")
                    options: [{ k: "off", t: i18n.tr("Off") }, { k: "auto", t: i18n.tr("Low battery") }, { k: "on", t: i18n.tr("Always") }]
                    current: page.store.lowEnergy
                    onPicked: function(k) { page.store.lowEnergy = k }
                }
                Label {
                    x: units.gu(2); width: parent.width - units.gu(4)
                    bottomPadding: units.gu(2)
                    wrapMode: Text.Wrap
                    lineHeight: 1.15
                    font.pixelSize: st.small
                    color: st.sub
                    text: i18n.tr("No animations, videos wait for a tap, ads always blocked, and the page is paused while Tarantula isn't on screen.")
                          + (page.store.lowEnergy === "auto" ? " " + i18n.tr("Low battery: at 20% or less, while not charging.") : "")
                          + (page.battery ? "\n" + i18n.tr("Battery: %1").arg(page.battery) : "")
                          + (st.lowEnergy ? "\n" + i18n.tr("On now.") : "")
                }
            }

            // ---------------- Ad-block lists
            Section {
                title: i18n.tr("Ad blocking lists")
                Info { title: i18n.tr("Network rules"); value: page.adblockInfo.rules.toLocaleString(Qt.locale(), "f", 0) }
                Info { title: i18n.tr("Hiding rules"); value: page.adblockInfo.cosmetic.toLocaleString(Qt.locale(), "f", 0) }
                Info {
                    title: i18n.tr("Last updated")
                    value: page.store.listsUpdated > 0 ? Qt.formatDateTime(new Date(page.store.listsUpdated), "d MMM yyyy, hh:mm")
                                                       : i18n.tr("Built in")
                }
                Row2 { title: i18n.tr("Update now"); glyph: "reload"; onActivated: page.updateLists() }
            }

            // ---------------- Debug
            Section {
                title: i18n.tr("Debug and about")
                Toggle {
                    title: i18n.tr("Debug access")
                    subtitle: Sys.debugPortNow() !== ""
                              ? i18n.tr("DevTools on the phone at 127.0.0.1:%1").arg(Sys.debugPortNow())
                              : (page.store.debugWanted ? i18n.tr("On from the next start (port 9224)")
                                                        : i18n.tr("Lets a computer inspect pages over USB"))
                    checked: page.store.debugWanted
                    onToggled: {
                        page.store.debugWanted = !page.store.debugWanted
                        Sys.setDebugAccess(page.store.debugWanted, 9224)
                    }
                }
                Info { title: "Chromium"; value: Sys.engineInfo().chromium || "" }
                Info { title: "Qt WebEngine"; value: Sys.engineInfo().webengine || "" }
                Info { title: "Tarantula"; value: "0.2.14" }
            }
        }
    }

    // ---- building blocks
    component Section: Column {
        property string title
        default property alias rows: box.data
        width: col.width
        spacing: units.gu(1.1)
        Label {
            x: units.gu(2)
            text: parent.title.toUpperCase()
            font.pixelSize: st.tiny
            font.weight: Font.DemiBold
            font.letterSpacing: units.dp(1)
            color: st.accent
        }
        Rectangle {
            width: parent.width
            height: box.height
            radius: units.gu(2.2)
            color: st.surface
            border { width: units.dp(1); color: st.line }
            Column { id: box; width: parent.width; topPadding: units.gu(0.4); bottomPadding: units.gu(0.4) }
        }
    }
    // the line between two rows of a card (not above the first)
    component Hairline: Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: units.gu(2); rightMargin: units.gu(2) }
        height: units.dp(1)
        color: st.line
        visible: parent.y > units.gu(1)
    }
    component Toggle: AbstractButton {
        id: tg
        property string title
        property string subtitle
        property bool checked
        signal toggled()
        width: parent ? parent.width : 0
        height: Math.max(units.gu(7.5), tgCol.height + units.gu(3.6))
        onClicked: toggled()
        Hairline {}
        Column {
            id: tgCol
            anchors { left: parent.left; right: sw.left; leftMargin: units.gu(2); rightMargin: units.gu(2); verticalCenter: parent.verticalCenter }
            spacing: units.gu(0.4)
            Label { width: parent.width; text: tg.title; font.pixelSize: st.body; color: st.text; wrapMode: Text.Wrap }
            Label { width: parent.width; text: tg.subtitle; font.pixelSize: st.small; color: st.sub; wrapMode: Text.Wrap; visible: text !== "" }
        }
        Rectangle {
            id: sw
            anchors { right: parent.right; rightMargin: units.gu(2); verticalCenter: parent.verticalCenter }
            width: units.gu(6); height: units.gu(3.4); radius: height / 2
            color: tg.checked ? st.accent : st.surface3
            Behavior on color { ColorAnimation { duration: st.fast } }
            Rectangle {
                width: parent.height - units.gu(0.8); height: width; radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                x: tg.checked ? parent.width - width - units.gu(0.4) : units.gu(0.4)
                Behavior on x { NumberAnimation { duration: st.med; easing.type: Easing.OutBack } }
                color: tg.checked ? st.inkOnAccent : st.surface
            }
        }
    }
    component Chips: Item {
        id: ch
        property string title
        property var options: []
        property string current
        signal picked(string k)
        width: parent ? parent.width : 0
        height: chLbl.height + chFlow.height + units.gu(5)
        Hairline {}
        Label { id: chLbl; x: units.gu(2); y: units.gu(1.9); text: ch.title; font.pixelSize: st.body; color: st.text }
        Flow {
            id: chFlow
            anchors { left: parent.left; right: parent.right; top: chLbl.bottom; leftMargin: units.gu(2); rightMargin: units.gu(2); topMargin: units.gu(1.3) }
            spacing: units.gu(1)
            Repeater {
                model: ch.options
                delegate: AbstractButton {
                    readonly property bool on: ch.current === modelData.k
                    width: chipLbl.implicitWidth + units.gu(3.6); height: units.gu(4.2)
                    onClicked: ch.picked(modelData.k)
                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: parent.on ? st.accent : st.surface2
                        Behavior on color { ColorAnimation { duration: st.fast } }
                    }
                    Label {
                        id: chipLbl
                        anchors.centerIn: parent
                        text: modelData.t
                        font.pixelSize: st.small
                        font.weight: parent.on ? Font.DemiBold : Font.Normal
                        color: parent.on ? st.inkOnAccent : st.text
                    }
                }
            }
        }
    }
    component Row2: AbstractButton {
        id: r2
        property string title
        property string subtitle
        property string glyph: ""
        property bool danger: false
        signal activated()
        width: parent ? parent.width : 0
        height: Math.max(units.gu(7.5), r2Col.height + units.gu(3.6))
        onClicked: activated()
        Hairline {}
        Rectangle { anchors { fill: parent; leftMargin: units.gu(0.8); rightMargin: units.gu(0.8) } radius: units.gu(1.5)
                    color: st.surface2; opacity: r2.pressed ? 1 : 0 }
        Column {
            id: r2Col
            anchors { left: parent.left; right: r2Ic.left; leftMargin: units.gu(2); rightMargin: units.gu(2); verticalCenter: parent.verticalCenter }
            spacing: units.gu(0.4)
            Label { width: parent.width; text: r2.title; font.pixelSize: st.body; color: r2.danger ? st.danger : st.text; elide: Text.ElideMiddle }
            Label { width: parent.width; text: r2.subtitle; font.pixelSize: st.small; color: st.sub; visible: text !== ""; wrapMode: Text.Wrap }
        }
        Icon {
            id: r2Ic
            anchors { right: parent.right; rightMargin: units.gu(2); verticalCenter: parent.verticalCenter }
            width: units.gu(2.2); height: width
            name: r2.glyph
            visible: r2.glyph !== ""
            color: r2.danger ? st.danger : st.sub
        }
    }
    component Info: Item {
        property string title
        property string value
        width: parent ? parent.width : 0
        height: units.gu(6.5)
        Hairline {}
        Label { anchors { left: parent.left; leftMargin: units.gu(2); verticalCenter: parent.verticalCenter }
                text: parent.title; font.pixelSize: st.body; color: st.text }
        Label { anchors { right: parent.right; rightMargin: units.gu(2); verticalCenter: parent.verticalCenter }
                text: parent.value; font.pixelSize: st.small; color: st.sub }
    }
}
