// The library (menu → Library): bookmarks, history (by day) and downloads, behind one switch, with a search over
// the open list. Tap to open, × to remove; history can be cleared, downloads opened or shared through Content Hub.
// Data: Main.qml's SQLite database (bookmarks, history) and its downloads model.
import QtQuick
import Lomiri.Components

Rectangle {
    id: lib
    property int version: 0                    // Main bumps it on every change
    property var downloads                     // ListModel { id, name, path, mime, size, received, state, url }
    property string section: "bookmarks"       // bookmarks / history / downloads
    property bool shown: false
    signal openUrl(string url)
    signal openFile(string path, string mime)
    signal shareFile(string path, string mime)
    signal deleteDownload(int id, string path, bool removeFile)
    signal edited()

    function open(s) { section = s || section; query.text = ""; shown = true; reload() }
    function close() { shown = false; query.focus = false }
    onVersionChanged: if (shown) reload()
    onSectionChanged: reload()

    property var rows: []
    function reload() {
        if (section === "downloads") { rows = []; return }
        var q = "%" + query.text.trim() + "%"
        if (section === "bookmarks")
            rows = Sys.sql(root.db, "SELECT url, title, icon, created AS t FROM bookmarks WHERE url LIKE ? OR title LIKE ? ORDER BY created DESC", [q, q])
        else
            rows = Sys.sql(root.db, "SELECT url, title, icon, last AS t FROM history WHERE url LIKE ? OR title LIKE ? ORDER BY last DESC LIMIT 400", [q, q])
                .map(function(r) { r.day = lib.dayName(r.t); return r })
    }
    function dayName(ms) {
        var d = new Date(ms), now = new Date()
        var start = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
        if (ms >= start) return i18n.tr("Today")
        if (ms >= start - 86400000) return i18n.tr("Yesterday")
        if (ms >= start - 6 * 86400000) return Qt.formatDate(d, "dddd")
        return Qt.formatDate(d, "d MMMM")
    }
    function sizeText(b) {
        if (!(b > 0)) return ""
        if (b < 1024 * 1024) return Math.max(1, Math.round(b / 1024)) + " KB"
        if (b < 1024 * 1024 * 1024) return (b / 1048576).toFixed(1) + " MB"
        return (b / 1073741824).toFixed(2) + " GB"
    }
    function fileIcon(mime, name) {
        var m = String(mime), n = String(name).toLowerCase()
        if (/^image\//.test(m)) return "image-x-generic-symbolic"
        if (/^video\//.test(m)) return "video-x-generic-symbolic"
        if (/^audio\//.test(m)) return "audio-x-generic-symbolic"
        if (/pdf/.test(m) || /\.pdf$/.test(n)) return "x-office-document-symbolic"
        if (/zip|tar|compress|7z|rar/.test(m)) return "package-x-generic-symbolic"
        if (/\.click$|\.deb$/.test(n)) return "package-x-generic-symbolic"
        return "text-x-generic-symbolic"
    }

    width: parent.width; height: parent.height
    color: st.bg
    visible: x < parent.width
    x: shown ? 0 : parent.width
    Behavior on x { NumberAnimation { duration: st.med; easing.type: Easing.OutCubic } }
    MouseArea { anchors.fill: parent }

    // ---- header: back, title, the three sections, search
    Item {
        id: head
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: units.gu(8)
        AbstractButton {
            id: back
            anchors { left: parent.left; leftMargin: units.gu(1); verticalCenter: parent.verticalCenter }
            width: units.gu(5); height: width
            onClicked: lib.close()
            Rectangle { anchors.fill: parent; radius: width / 2; color: st.surface2; opacity: back.pressed ? 1 : 0 }
            Icon { anchors.centerIn: parent; width: units.gu(2.6); height: width; name: "go-previous"; color: st.text }
        }
        Label {
            anchors { left: back.right; leftMargin: units.gu(1); verticalCenter: parent.verticalCenter }
            text: i18n.tr("Library")
            font.pixelSize: st.hero * 0.8
            font.weight: Font.DemiBold
            color: st.text
        }
        AbstractButton {
            id: clearHist
            anchors { right: parent.right; rightMargin: units.gu(1.5); verticalCenter: parent.verticalCenter }
            visible: lib.section === "history" && lib.rows.length > 0
            width: chLbl.implicitWidth + units.gu(3); height: units.gu(4.4)
            onClicked: dialog.open({ title: i18n.tr("Clear history?"), message: i18n.tr("Bookmarks and downloads stay."),
                                     buttons: [{ text: i18n.tr("Cancel"), run: function() {} },
                                               { text: i18n.tr("Clear"), primary: true, run: function() {
                                                   Sys.sql(root.db, "DELETE FROM history"); lib.edited() } }] })
            Rectangle { anchors.fill: parent; radius: height / 2; color: st.surface2; opacity: clearHist.pressed ? 1 : 0.0 }
            Label { id: chLbl; anchors.centerIn: parent; text: i18n.tr("Clear"); font.pixelSize: st.body; color: st.danger }
        }
    }
    Rectangle {
        id: seg
        anchors { left: parent.left; right: parent.right; top: head.bottom; leftMargin: units.gu(2); rightMargin: units.gu(2) }
        height: units.gu(4.8)
        radius: height / 2
        color: st.surface2
        readonly property var keys: ["bookmarks", "history", "downloads"]
        Rectangle {
            width: parent.width / 3 - units.gu(0.6); height: parent.height - units.gu(0.8)
            y: units.gu(0.4)
            x: seg.keys.indexOf(lib.section) * parent.width / 3 + units.gu(0.3)
            Behavior on x { NumberAnimation { duration: st.med; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
            radius: height / 2
            color: st.accent
        }
        Row {
            anchors.fill: parent
            Repeater {
                model: [{ k: "bookmarks", t: i18n.tr("Bookmarks"), i: "starred" },
                        { k: "history", t: i18n.tr("History"), i: "history" },
                        { k: "downloads", t: i18n.tr("Downloads"), i: "save-to" }]
                delegate: AbstractButton {
                    width: seg.width / 3; height: seg.height
                    readonly property bool on: lib.section === modelData.k
                    onClicked: lib.section = modelData.k
                    Row {
                        anchors.centerIn: parent
                        spacing: units.gu(0.5)
                        Icon { anchors.verticalCenter: parent.verticalCenter; width: units.gu(1.7); height: width
                               name: modelData.i; color: on ? st.inkOnAccent : st.sub }
                        Label { anchors.verticalCenter: parent.verticalCenter; text: modelData.t; font.pixelSize: st.small
                                font.weight: Font.DemiBold; color: on ? st.inkOnAccent : st.sub }
                    }
                }
            }
        }
    }
    Rectangle {
        id: searchBox
        anchors { left: parent.left; right: parent.right; top: seg.bottom; margins: units.gu(2); topMargin: units.gu(1.5) }
        height: lib.section === "downloads" ? 0 : units.gu(4.8)
        visible: height > 0
        radius: height / 2
        color: st.surface
        border { width: units.dp(1); color: query.activeFocus ? st.accent : st.line }
        Icon { id: sIc; anchors { left: parent.left; leftMargin: units.gu(1.6); verticalCenter: parent.verticalCenter }
               width: units.gu(2); height: width; name: "search"; color: st.sub }
        TextInput {
            id: query
            anchors { left: sIc.right; leftMargin: units.gu(1); right: parent.right; rightMargin: units.gu(2); verticalCenter: parent.verticalCenter }
            font.pixelSize: st.body
            color: st.text
            clip: true
            inputMethodHints: Qt.ImhNoPredictiveText
            onTextChanged: searchTimer.restart()
            Label { anchors.verticalCenter: parent.verticalCenter; visible: query.text === ""; font.pixelSize: st.body; color: st.faint
                    text: lib.section === "bookmarks" ? i18n.tr("Search bookmarks") : i18n.tr("Search history") }
        }
        Timer { id: searchTimer; interval: 150; onTriggered: lib.reload() }
    }

    // ---- bookmarks and history
    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: searchBox.bottom; bottom: parent.bottom
                  topMargin: units.gu(1); bottomMargin: root.keyboardHeight }
        visible: lib.section !== "downloads"
        clip: true
        model: lib.rows
        delegate: Column {
            width: list.width
            Label {                                  // history: a heading at each new day
                x: units.gu(2.5)
                visible: lib.section === "history" && (index === 0 || lib.rows[index - 1].day !== modelData.day)
                topPadding: units.gu(1.5); bottomPadding: units.gu(0.6)
                text: String(modelData.day || "").toUpperCase()
                font.pixelSize: st.tiny
                font.weight: Font.DemiBold
                font.letterSpacing: units.dp(1)
                color: st.accent
            }
            Entry {
                width: list.width
                url: modelData.url
                title: modelData.title || modelData.url
                sub: (lib.section === "history" ? Qt.formatTime(new Date(modelData.t), "hh:mm") + " · " : "")
                     + String(modelData.url).replace(/^https?:\/\/(www\.)?/, "")
                icon: modelData.icon || ""
                onActivated: lib.openUrl(modelData.url)
                onRemoved: {
                    Sys.sql(root.db, lib.section === "bookmarks" ? "DELETE FROM bookmarks WHERE url = ?" : "DELETE FROM history WHERE url = ?", [modelData.url])
                    lib.edited()
                }
            }
        }
        Empty {
            visible: lib.rows.length === 0
            icon: lib.section === "bookmarks" ? "non-starred" : "history"
            text: query.text !== "" ? i18n.tr("Nothing found")
                : lib.section === "bookmarks" ? i18n.tr("No bookmarks yet.\nTap Bookmark in the menu on a page you like.")
                : i18n.tr("No history yet")
        }
    }

    // ---- downloads
    ListView {
        anchors { left: parent.left; right: parent.right; top: searchBox.bottom; bottom: parent.bottom; topMargin: units.gu(1) }
        visible: lib.section === "downloads"
        clip: true
        model: lib.downloads
        delegate: AbstractButton {
            id: dl
            width: ListView.view.width; height: units.gu(8)
            readonly property bool running: model.state === "running"
            readonly property bool done: model.state === "done"
            onClicked: if (done) lib.openFile(model.path, model.mime)
            Rectangle { anchors { fill: parent; leftMargin: units.gu(1); rightMargin: units.gu(1) } radius: units.gu(1.8)
                        color: st.surface2; opacity: dl.pressed ? 1 : 0 }
            Rectangle {
                id: dlIc
                anchors { left: parent.left; leftMargin: units.gu(2); verticalCenter: parent.verticalCenter }
                width: units.gu(4.6); height: width; radius: width * 0.3
                color: st.surface2
                Icon { anchors.centerIn: parent; width: units.gu(2.6); height: width
                       name: lib.fileIcon(model.mime, model.name); color: dl.done ? st.accent : st.sub }
            }
            Column {
                anchors { left: dlIc.right; leftMargin: units.gu(1.5); right: dlBtns.left; rightMargin: units.gu(1); verticalCenter: parent.verticalCenter }
                spacing: units.gu(0.4)
                Label { width: parent.width; text: model.name; font.pixelSize: st.body; color: st.text; elide: Text.ElideMiddle }
                Rectangle {
                    width: parent.width; height: units.dp(4); radius: height / 2
                    visible: dl.running
                    color: st.surface3
                    Rectangle { height: parent.height; radius: parent.radius; color: st.accent
                                width: parent.width * (model.size > 0 ? Math.min(1, model.received / model.size) : 0.08) }
                }
                Label {
                    width: parent.width
                    font.pixelSize: st.small
                    color: model.state === "failed" ? st.danger : st.sub
                    elide: Text.ElideRight
                    text: dl.running ? (model.size > 0 ? lib.sizeText(model.received) + " / " + lib.sizeText(model.size) : lib.sizeText(model.received))
                        : model.state === "failed" ? i18n.tr("Failed")
                        : lib.sizeText(model.size) + (Sys.exists(model.path) ? "" : " · " + i18n.tr("file deleted"))
                }
            }
            Row {
                id: dlBtns
                anchors { right: parent.right; rightMargin: units.gu(1); verticalCenter: parent.verticalCenter }
                RoundBtn { visible: dl.done; icon: "share"; onClicked: lib.shareFile(model.path, model.mime) }
                RoundBtn {
                    icon: "close"
                    onClicked: {
                        var id = model.id, path = model.path, name = model.name
                        if (dl.running) { lib.deleteDownload(id, path, true); return }
                        if (!Sys.exists(path)) { lib.deleteDownload(id, path, false); return }
                        dialog.open({ title: i18n.tr("Remove %1?").arg(name),
                                      buttons: [{ text: i18n.tr("From the list"), run: function() { lib.deleteDownload(id, path, false) } },
                                                { text: i18n.tr("Delete the file"), primary: true, run: function() { lib.deleteDownload(id, path, true) } }] })
                    }
                }
            }
        }
        Empty {
            visible: lib.downloads ? lib.downloads.count === 0 : true
            icon: "save-to"
            text: root.confined ? i18n.tr("No downloads yet.\nTap a download to open it or share it with another app.")
                                : i18n.tr("No downloads yet.\nFiles go to the Downloads folder.")
        }
    }

    // ---- building blocks
    component Entry: AbstractButton {
        id: en
        property string url
        property string title
        property string sub
        property string icon
        signal activated()
        signal removed()
        height: units.gu(7.4)
        onClicked: activated()
        Rectangle { anchors { fill: parent; leftMargin: units.gu(1); rightMargin: units.gu(1) } radius: units.gu(1.8)
                    color: st.surface2; opacity: en.pressed ? 1 : 0 }
        SiteIcon {
            id: enIc
            anchors { left: parent.left; leftMargin: units.gu(2); verticalCenter: parent.verticalCenter }
            size: units.gu(4.2)
            url: en.url
            icon: en.icon
        }
        Column {
            anchors { left: enIc.right; leftMargin: units.gu(1.5); right: enX.left; rightMargin: units.gu(0.5); verticalCenter: parent.verticalCenter }
            Label { width: parent.width; text: en.title; font.pixelSize: st.body; color: st.text; elide: Text.ElideRight }
            Label { width: parent.width; text: en.sub; font.pixelSize: st.small; color: st.sub; elide: Text.ElideMiddle }
        }
        RoundBtn { id: enX; anchors { right: parent.right; rightMargin: units.gu(1); verticalCenter: parent.verticalCenter }
                   icon: "close"; onClicked: en.removed() }
    }
    component RoundBtn: AbstractButton {
        id: rb
        property string icon
        width: units.gu(4.8); height: width
        Rectangle { anchors.centerIn: parent; width: units.gu(3.6); height: width; radius: width / 2; color: st.surface3; opacity: rb.pressed ? 1 : 0 }
        Icon { anchors.centerIn: parent; width: units.gu(2); height: width; name: rb.icon; color: st.sub }
    }
    component Empty: Column {
        property string icon
        property string text
        anchors.centerIn: parent
        spacing: units.gu(1.5)
        Icon { anchors.horizontalCenter: parent.horizontalCenter; width: units.gu(6); height: width; name: parent.icon; color: st.faint }
        Label { anchors.horizontalCenter: parent.horizontalCenter; horizontalAlignment: Text.AlignHCenter; text: parent.text
                font.pixelSize: st.body; color: st.sub }
    }
}
