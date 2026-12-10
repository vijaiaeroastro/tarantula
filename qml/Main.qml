// Tarantula: a web browser for Ubuntu Touch. Same engine as Morph (Qt 6 WebEngine = Chromium 140), our own phone UI:
// a floating bottom bar (BottomBar.qml), tabs and private tabs (BrowserTab.qml, TabsPage.qml), bookmarks, history and
// downloads (LibraryPage.qml, SQLite through the runner), suggestions while typing, ad blocking (runner adblock.h),
// themes and light / dark (Style.qml), low energy mode, settings (SettingsPage.qml), uploads through Content Hub,
// per-site permissions. Run by bin/fogos-qml6 (the runner).
import QtQuick
import QtQuick.Window
import QtCore
import QtWebEngine
import QtWebChannel
import Lomiri.Components

MainView {
    id: root
    applicationName: "tarantula.fogos"
    width: units.gu(51); height: units.gu(114)
    backgroundColor: st.bg
    Style {
        id: st
        mode: store.mode
        themeName: store.theme
        systemDark: root.systemTheme.indexOf("Dark") >= 0
        lowEnergy: root.lowEnergy
    }
    // the phone's own theme, read before we set ours; Lomiri's widgets (text fields) follow the mode we pick
    property string systemTheme: ""
    function applyMode() {
        theme.name = store.mode === "dark" ? "Lomiri.Components.Themes.SuruDark"
                   : store.mode === "light" ? "Lomiri.Components.Themes.Ambiance" : root.systemTheme
    }
    Component.onCompleted: {
        systemTheme = theme.name
        applyMode()
        store.debugWanted = Sys.debugAccess()
        dbInit()
        adblockStart()
        updatePageScripts()
        readBattery()
        restoreSession()
    }

    Settings {
        id: store
        location: "file://" + Sys.home() + "/.local/share/tarantula.fogos/tarantula.ini"
        property string engine: "duckduckgo"
        property bool predict: false            // search predictions from the engine while typing (sends what you type)
        property bool desktop: false
        property string mode: "system"          // system / light / dark
        property string theme: "ember"
        property bool darkPages: false
        property string adblockOff: "[]"        // sites ad blocking is switched off for (JSON list of hosts)
        property double listsUpdated: 0         // when the filter lists were last downloaded (ms)
        property double textScale: 1            // text size: the page zoom on top of the phone fit
        property string openWith: "last"        // last / start
        property bool autoplay: false           // videos play without a tap
        property bool javascript: true
        property bool adblock: true
        property string lowEnergy: "off"        // off / auto / on
        property bool debugWanted: false        // mirrors the runner's flag file
        property string session: "[]"           // the normal tabs: [{ u: url ("" = start page), t: title }]
        property int sessionIndex: 0
    }

    readonly property string mobileUa: "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.7339.225 Mobile Safari/537.36"
    readonly property string desktopUa: "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.7339.225 Safari/537.36"
    readonly property var engines: ({
        // suggest: the engine's OpenSearch suggestion address (the one other browsers use), answer ["text", [predictions]]
        duckduckgo: { home: "https://duckduckgo.com/", search: "https://duckduckgo.com/?q=",
                      suggest: "https://duckduckgo.com/ac/?type=list&q=" },
        google: { home: "https://www.google.com/", search: "https://www.google.com/search?q=",
                  suggest: "https://suggestqueries.google.com/complete/search?client=firefox&q=" },
        startpage: { home: "https://www.startpage.com/", search: "https://www.startpage.com/do/search?q=",
                     suggest: "https://www.startpage.com/osuggestions?q=" },
        bing: { home: "https://www.bing.com/", search: "https://www.bing.com/search?q=" }   // its osjson answers 204 now: no predictions
    })
    readonly property var engine: engines[store.engine] || engines.duckduckgo
    // keyboard height in item units: keyboardRectangle is in physical pixels here
    readonly property real keyboardHeight: Qt.inputMethod.visible ? Qt.inputMethod.keyboardRectangle.height / Screen.devicePixelRatio : 0
    property bool editing: false
    property bool barShown: true
    // the page is only ever resized behind the solid bar: folding, it grows first (Chromium paints the new strip
    // while the bar still covers it) and the bar folds a moment later; unfolding, the bar grows first and the page
    // shrinks once it is covered. Resizing together with the animation flickered at the bottom.
    property bool barFolded: false             // what the bar shows
    property bool barRoom: true                // the page leaves room for the full bar
    onBarShownChanged: {
        if (barShown) { foldTimer.stop(); barFolded = false; roomTimer.restart() }
        else { roomTimer.stop(); barRoom = false; foldTimer.restart() }
    }
    Timer { id: foldTimer; interval: st.lowEnergy ? 0 : 120; onTriggered: root.barFolded = !root.barShown }
    Timer { id: roomTimer; interval: st.med + 20; onTriggered: root.barRoom = root.barShown }
    property bool fullscreen: false
    readonly property string dataDir: Sys.home() + "/.local/share/tarantula.fogos"
    readonly property string db: dataDir + "/tarantula.db"
    // confined (OpenStore build): only the app's own folders are writable; files leave through Content Hub
    readonly property bool confined: typeof Sys.confined === "function" && Sys.confined()
    readonly property string downloadDir: confined ? dataDir + "/Downloads" : Sys.home() + "/Downloads"
    readonly property string iconPath: String(Qt.resolvedUrl("../assets/spider.png")).replace(/^file:\/\//, "")

    // ---------------------------------------------------------------- profiles
    // (WebEngineProfilePrototype, the 6.9+ way, segfaulted in the Reddit app; plain profiles are fine)
    WebEngineProfile {
        id: webProfile
        storageName: "tarantula"
        offTheRecord: false
        httpUserAgent: store.desktop ? root.desktopUa : root.mobileUa
        persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
        httpCacheType: WebEngineProfile.DiskHttpCache
        httpCacheMaximumSize: 300 * 1024 * 1024
        downloadPath: root.downloadDir
        onDownloadRequested: function(download) { root.startDownload(download) }
        onPresentNotification: function(notification) { root.webNotification(notification) }
    }
    WebEngineProfile {                          // private tabs: nothing written to disk, gone with the last one
        id: privateProfile
        offTheRecord: true
        httpUserAgent: store.desktop ? root.desktopUa : root.mobileUa
        downloadPath: root.downloadDir
        onDownloadRequested: function(download) { root.startDownload(download) }
    }

    // ---------------------------------------------------------------- tabs
    property var tabs: []
    property var currentTab: null
    readonly property var view: currentTab ? currentTab.web : null
    readonly property bool atStart: currentTab ? currentTab.atStart : true
    readonly property bool incognito: currentTab ? currentTab.incognito : false
    readonly property int tabCount: tabs.filter(function(t) { return t.incognito === root.incognito }).length
    Component { id: tabComp; BrowserTab {} }

    function newTab(o) {
        o = o || {}
        var t = tabComp.createObject(viewHost, {
            incognito: !!o.incognito, profile: o.incognito ? privateProfile : webProfile,
            pendingUrl: o.pendingUrl || "", savedTitle: o.title || "", atStart: !!o.atStart, lastUsed: Date.now() })
        var list = tabs.slice()
        var at = o.after ? list.indexOf(o.after) + 1 : list.length
        list.splice(at > 0 ? at : list.length, 0, t)
        tabs = list
        if (o.url) t.load(o.url)
        if (!o.background) switchTo(t)
        saveSessionSoon()
        lifecycle()
        return t
    }
    function switchTo(t) {
        if (!t) return
        editing = false
        if (findBar.visible) findBar.close()
        currentTab = t
        t.lastUsed = Date.now()
        barShown = true
        lifecycle()
        saveSessionSoon()
    }
    function closeTab(t) {
        var list = tabs.slice(), i = list.indexOf(t)
        if (i < 0) return
        list.splice(i, 1)
        tabs = list
        if (t === currentTab) {
            var same = list.filter(function(x) { return x.incognito === t.incognito })
            var next = same.length ? same.sort(function(a, b) { return b.lastUsed - a.lastUsed })[0] : null
            if (!next) next = list.filter(function(x) { return !x.incognito }).sort(function(a, b) { return b.lastUsed - a.lastUsed })[0]
            if (next) switchTo(next)
            else { currentTab = null; newTab({ atStart: true }) }
        }
        if (t.incognito && !tabs.some(function(x) { return x.incognito })) {
            privateProfile.clearHttpCache()
            Sys.clearCookies(privateProfile)
        }
        t.destroy()
        saveSessionSoon()
        lifecycle()
    }
    // memory: the open tab runs; the next most recent ones are paused (frozen), older ones unloaded (discarded,
    // reloaded when opened). A tab making sound keeps playing. Low energy keeps fewer paused tabs around.
    function lifecycle() {
        var others = tabs.filter(function(t) { return t !== currentTab && t.web })
                         .sort(function(a, b) { return b.lastUsed - a.lastUsed })
        var keep = lowEnergy ? 1 : 3
        others.forEach(function(t, i) {
            t.web.lifecycleState = (t.web.recentlyAudible || t.web.loading) ? WebEngineView.LifecycleState.Active
                                 : i < keep ? WebEngineView.LifecycleState.Frozen : WebEngineView.LifecycleState.Discarded
        })
        if (view) view.lifecycleState = (lowEnergy && !onScreen && !view.recentlyAudible)
                                        ? WebEngineView.LifecycleState.Frozen : WebEngineView.LifecycleState.Active
    }
    function newWindow(fromTab, request) {
        if (request.destination === WebEngineNewWindowRequest.InNewDialog && !fromTab.incognito) {
            popup.visible = true
            request.openIn(popupView)               // sign-in popups keep window.opener
            return
        }
        var bg = request.destination === WebEngineNewWindowRequest.InNewBackgroundTab
        var t = newTab({ incognito: fromTab.incognito, after: fromTab, background: bg })
        t.ensureView()
        request.openIn(t.web)
        if (bg) toast.show(i18n.tr("Opened in a new tab"))
    }

    // the session: normal tabs come back at the next start (private ones never do)
    Timer { id: sessionTimer; interval: 1000; onTriggered: root.saveSession() }
    function saveSessionSoon() { sessionTimer.restart() }
    function saveSession() {
        var normal = tabs.filter(function(t) { return !t.incognito })
        store.session = JSON.stringify(normal.map(function(t) {
            return { u: t.atStart || !webUrl(t.url) ? "" : t.url, t: t.title }
        }))
        store.sessionIndex = Math.max(0, normal.indexOf(currentTab))
    }
    function restoreSession() {
        var saved = []
        try { saved = JSON.parse(store.session) } catch (e) {}
        saved.forEach(function(s) {
            newTab({ pendingUrl: s.u || "", title: s.t || "", atStart: !s.u, background: true })
        })
        var arg = Qt.application.arguments.filter(function(a) { return /^https?:\/\//i.test(a) })[0]
        if (arg) { newTab({ url: arg }); return }
        if (!tabs.length) { newTab({ atStart: true }); return }
        switchTo(tabs[Math.min(store.sessionIndex, tabs.length - 1)])
        if (store.openWith === "start") currentTab.atStart = true
    }

    // ---------------------------------------------------------------- low energy mode
    // "on", or "auto" at 20% battery or less while not charging. No motion, videos wait for a
    // tap, ads always blocked, the page paused while Tarantula isn't on screen, fewer paused tabs.
    property string battery: ""
    property bool batteryLow: false
    readonly property bool lowEnergy: store.lowEnergy === "on" || (store.lowEnergy === "auto" && batteryLow)
    function readBattery() {
        var cap = parseInt(Sys.readText("/sys/class/power_supply/battery/capacity"))
        var status = Sys.readText("/sys/class/power_supply/battery/status").trim()
        if (isNaN(cap)) return
        battery = cap + "%" + (status ? ", " + status.toLowerCase() : "")
        batteryLow = cap <= 20 && status !== "Charging" && status !== "Full"
    }
    Timer { interval: 60000; repeat: true; running: store.lowEnergy === "auto"; onTriggered: root.readBattery() }
    onLowEnergyChanged: { Sys.adblockSetEnabled(store.adblock || lowEnergy); lifecycle(); pageScriptsSoon() }
    readonly property bool onScreen: Qt.application.state === Qt.ApplicationActive
    onOnScreenChanged: { lifecycle(); if (onScreen && currentTab) currentTab.wake() }

    Connections {
        target: store
        function onDesktopChanged() { root.updatePageScripts(); root.reloadPage() }
        function onAdblockChanged() { Sys.adblockSetEnabled(store.adblock || root.lowEnergy); root.pageScriptsSoon() }
        function onAdblockOffChanged() { root.pageScriptsSoon() }
        function onJavascriptChanged() { root.reloadPage() }
    }
    function reloadPage() { if (view && webUrl(view.url) && !atStart) view.reload() }

    // desktop site: everywhere (Settings, the profile's user agent) or for some sites until Tarantula closes (menu
    // tile). Per site, the runner swaps the user agent on that site's requests and a page script tells the page's
    // JavaScript the same; the zoom fits a computer-width page.
    property var desktopSites: []
    readonly property string youtubeJs: Sys.readText(String(Qt.resolvedUrl("../js/youtube.js")).replace(/^file:\/\//, ""), 200000)
    function isDesktop(u) { return store.desktop || desktopSites.indexOf(hostOf(u)) >= 0 }
    function setDesktopSite(host, on) {
        var l = desktopSites.filter(function(h) { return h !== host })
        if (on) l.push(host)
        desktopSites = l
        updatePageScripts()
        Sys.setUaOverride(l, desktopUa)
    }

    // ---------------------------------------------------------------- ad blocking (runner: adblock.h)
    // bundled EasyList + EasyPrivacy at first, our own copies updated weekly
    property var adblockInfo: ({ rules: 0, cosmetic: 0 })
    readonly property var lists: ["easylist", "easyprivacy"]
    function listFiles() {
        return lists.map(function(l) {
            var own = root.dataDir + "/filters/" + l + ".txt"
            return Sys.exists(own) ? own : String(Qt.resolvedUrl("../assets/filters/" + l + ".txt")).replace(/^file:\/\//, "")
        }).concat([String(Qt.resolvedUrl("../assets/filters/tarantula.txt")).replace(/^file:\/\//, "")])   // our own, not updated
    }
    function adblockStart() {
        Sys.adblockAttach(webProfile)
        Sys.adblockAttach(privateProfile)
        Sys.adblockSetAllowed(adblockOffList())
        Sys.adblockSetEnabled(store.adblock || lowEnergy)
        Sys.adblockLoad(listFiles(), function(rules, cosmetic) {
            root.adblockInfo = { rules: rules, cosmetic: cosmetic }
            console.log("adblock: " + rules + " rules, " + cosmetic + " cosmetic")
        })
        if (Date.now() - store.listsUpdated > 7 * 24 * 3600 * 1000) listUpdate.start()
    }
    Timer {                                     // weekly list update, a while after start
        id: listUpdate
        interval: 20000
        onTriggered: {
            var left = root.lists.length, ok = true
            root.lists.forEach(function(l) {
                Sys.fetch("https://easylist.to/easylist/" + l + ".txt", root.dataDir + "/filters/" + l + ".txt", function(done, err) {
                    if (!done) { ok = false; console.log("adblock: update of " + l + " failed: " + err) }
                    if (--left === 0 && ok) {
                        store.listsUpdated = Date.now()
                        Sys.adblockLoad(root.listFiles(), function(rules, cosmetic) {
                            root.adblockInfo = { rules: rules, cosmetic: cosmetic }
                            console.log("adblock: updated, " + rules + " rules")
                        })
                    }
                })
            })
        }
    }
    function adblockOffList() { try { return JSON.parse(store.adblockOff) } catch (e) { return [] } }
    function siteKey(host) { return String(host).replace(/^www\./, "") }
    function adblockOnFor(host) {
        var off = adblockOffList(), h = siteKey(host)
        return !off.some(function(o) { return h === o || h.slice(-(o.length + 1)) === "." + o })
    }
    function setAdblockFor(host, on) {
        var h = siteKey(host)
        var off = adblockOffList().filter(function(o) { return o !== h })
        if (!on) off.push(h)
        store.adblockOff = JSON.stringify(off)
        Sys.adblockSetAllowed(off)
    }
    function hostOf(u) { var m = /^[a-z]+:\/\/([^\/?#:]+)/i.exec(String(u)); return m ? m[1].toLowerCase() : "" }
    // ---------------------------------------------------------------- page scripts
    // On the profiles (both), like the other fogos apps: scripts set on a single WebEngineView never ran here (Qt 6.11;
    // found 2026-12-07, so 0.2.x's per-view ad-hiding CSS, YouTube blocker and no-scrollbar style did nothing).
    // Rebuilt when a setting they depend on changes; they apply to pages loaded after that.
    //  - no scrollbars, every page and frame (a phone);
    //  - the ad-hiding stylesheet of the page's site: the page asks for it over the web channel (isolated world,
    //    pages can't reach it), Sys.adblockCss(host) answers ("" where ad blocking is off);
    //  - YouTube ad blocking (js/youtube.js), only on youtube.com while ad blocking is on there;
    //  - desktop site for some sites only: the page's JavaScript sees the desktop browser too.
    function pageScripts() {
        var adOn = store.adblock || lowEnergy
        var ytOff = adblockOffList()
        var desk = store.desktop ? [] : desktopSites
        var list = [{
            name: "tarantula-noscrollbars", injectionPoint: WebEngineScript.DocumentCreation,
            worldId: WebEngineScript.ApplicationWorld, runsOnSubFrames: true,
            sourceCode: "(function(){var s=document.createElement('style');s.textContent='*{scrollbar-width:none!important}"
                        + "::-webkit-scrollbar{display:none!important;width:0!important;height:0!important}';"
                        + "var put=function(){var r=document.head||document.documentElement;if(!r)return false;r.appendChild(s);return true};"
                        + "if(!put()){var mo=new MutationObserver(function(){if(put())mo.disconnect()});"
                        + "mo.observe(document,{childList:true,subtree:true})}})()"
        }, {
            name: "qwebchannel", sourceUrl: "qrc:///qtwebchannel/qwebchannel.js",
            injectionPoint: WebEngineScript.DocumentCreation, worldId: WebEngineScript.ApplicationWorld
        }, {
            name: "tarantula-adblock", injectionPoint: WebEngineScript.DocumentCreation,
            worldId: WebEngineScript.ApplicationWorld, runsOnSubFrames: false,
            sourceCode: "(function(){if(!/^https?:$/.test(location.protocol)||!window.qt||!qt.webChannelTransport)return;"
                        + "var s=document.createElement('style');s.id='tarantula-adblock';"
                        + "var put=function(){var r=document.head||document.documentElement;if(!r)return false;r.appendChild(s);return true};"
                        + "if(!put()){var mo=new MutationObserver(function(){if(put())mo.disconnect()});"
                        + "mo.observe(document,{childList:true,subtree:true})}"
                        + "new QWebChannel(qt.webChannelTransport,function(ch){ch.objects.tarantula.css(location.hostname,"
                        + "function(c){s.textContent=c||''})})})()"
        }]
        if (adOn) list.push({
            name: "tarantula-youtube", injectionPoint: WebEngineScript.DocumentCreation,
            worldId: WebEngineScript.MainWorld, runsOnSubFrames: false,
            sourceCode: "if(/(^|\\.)youtube\\.com$/.test(location.hostname)&&!" + JSON.stringify(ytOff)
                        + ".some(function(o){var h=location.hostname.replace(/^www\\./,'');return h===o||h.slice(-(o.length+1))==='.'+o})){"
                        + youtubeJs + "\n}"
        })
        if (desk.length) list.push({
            name: "tarantula-desktop", injectionPoint: WebEngineScript.DocumentCreation,
            worldId: WebEngineScript.MainWorld, runsOnSubFrames: true,
            sourceCode: "(function(){if(" + JSON.stringify(desk) + ".indexOf(location.hostname)<0)return;"
                        + "var ua=" + JSON.stringify(desktopUa) + ",N=Navigator.prototype,d=function(k,v){"
                        + "try{Object.defineProperty(N,k,{get:function(){return v},configurable:true})}catch(e){}};"
                        + "d('userAgent',ua);d('appVersion',ua.slice(8));d('platform','Linux x86_64');d('maxTouchPoints',0);"
                        + "try{var D=navigator.userAgentData;if(D)Object.defineProperty(Object.getPrototypeOf(D),'mobile',"
                        + "{get:function(){return false},configurable:true})}catch(e){}})()"
        })
        return list
    }
    function updatePageScripts() {
        var l = pageScripts()
        webProfile.userScripts.collection = l
        privateProfile.userScripts.collection = l
    }
    Timer { id: scriptsTimer; interval: 0; onTriggered: root.updatePageScripts() }
    function pageScriptsSoon() { scriptsTimer.restart() }
    // what the pages' ad-block script asks for (web channel id "tarantula")
    QtObject {
        id: pageBridge
        WebChannel.id: "tarantula"
        function css(host) { return Sys.adblockCss(String(host)) }
    }
    property WebChannel pageChannel: WebChannel { registeredObjects: [pageBridge] }

    // ---------------------------------------------------------------- bookmarks, history, downloads (SQLite)
    property int libraryVersion: 0             // bumped on every change, so views re-read
    function dbInit() {
        Sys.sql(db, "CREATE TABLE IF NOT EXISTS history (url TEXT PRIMARY KEY, title TEXT, host TEXT, icon TEXT, visits INTEGER, last INTEGER)")
        Sys.sql(db, "CREATE TABLE IF NOT EXISTS bookmarks (url TEXT PRIMARY KEY, title TEXT, icon TEXT, created INTEGER)")
        Sys.sql(db, "CREATE TABLE IF NOT EXISTS downloads (id INTEGER PRIMARY KEY AUTOINCREMENT, url TEXT, path TEXT, name TEXT, mime TEXT, size INTEGER, state TEXT, time INTEGER)")
        Sys.sql(db, "DELETE FROM history WHERE last < ?", [Date.now() - 90 * 24 * 3600 * 1000])   // 90 days
        Sys.sql(db, "UPDATE downloads SET state = 'failed' WHERE state = 'running'")              // died with the app
    }
    function recordVisit(u, title, icon) {
        Sys.sql(db, "INSERT INTO history (url, title, host, icon, visits, last) VALUES (?, ?, ?, ?, 1, ?) "
                  + "ON CONFLICT(url) DO UPDATE SET visits = visits + 1, last = excluded.last, "
                  + "title = CASE WHEN excluded.title <> '' THEN excluded.title ELSE title END, "
                  + "icon = CASE WHEN excluded.icon <> '' THEN excluded.icon ELSE icon END",
                [u, title || "", siteKey(hostOf(u)), icon || "", Date.now()])
        libraryVersion++
    }
    function updateTitle(u, title) { if (title) Sys.sql(db, "UPDATE history SET title = ? WHERE url = ?", [title, u]) }
    function isBookmarked(u) { return Sys.sql(db, "SELECT 1 AS b FROM bookmarks WHERE url = ?", [u]).length > 0 }
    function setBookmark(u, title, icon, on) {
        if (on) Sys.sql(db, "INSERT OR REPLACE INTO bookmarks (url, title, icon, created) VALUES (?, ?, ?, ?)", [u, title || u, icon || "", Date.now()])
        else Sys.sql(db, "DELETE FROM bookmarks WHERE url = ?", [u])
        libraryVersion++
    }
    function topSites() {
        var r = libraryVersion
        // a site's front page (scheme + host of its most visited page), most visited sites first
        return Sys.sql(db, "SELECT h.host AS host, SUM(h.visits) AS v, MAX(h.last) AS l, "
                         + "(SELECT url FROM history x WHERE x.host = h.host ORDER BY x.visits DESC LIMIT 1) AS url, "
                         + "(SELECT icon FROM history x WHERE x.host = h.host AND x.icon <> '' ORDER BY x.last DESC LIMIT 1) AS icon "
                         + "FROM history h WHERE h.host NOT IN ('', 'duckduckgo.com', 'google.com', 'startpage.com', 'bing.com') GROUP BY h.host ORDER BY v DESC, l DESC LIMIT 8")
            .map(function(r) { var m = /^https?:\/\/[^\/?#]+/i.exec(r.url); return { host: r.host, icon: r.icon, url: m ? m[0] + "/" : r.url } })
    }

    // downloads: to ~/Downloads (the app's own Downloads folder when confined), progress on the Downloads page,
    // a notification when done
    ListModel { id: downloadModel }                // { id, name, path, mime, size, received, state, url }
    property var activeDownloads: ({})          // id -> DownloadRequest while running
    property var notified: ({})                 // notification id -> { kind, ... }
    function loadDownloads() {
        downloadModel.clear()
        Sys.sql(db, "SELECT * FROM downloads ORDER BY time DESC LIMIT 200").forEach(function(d) {
            downloadModel.append({ id: d.id, name: d.name, path: d.path, mime: d.mime, size: d.size, received: d.size,
                               state: d.state, url: d.url })
        })
    }
    function uniqueName(name) {
        if (!Sys.exists(downloadDir + "/" + name)) return name
        var dot = name.lastIndexOf("."), base = dot > 0 ? name.slice(0, dot) : name, ext = dot > 0 ? name.slice(dot) : ""
        for (var i = 1; i < 1000; i++) {
            var n = base + " (" + i + ")" + ext
            if (!Sys.exists(downloadDir + "/" + n)) return n
        }
        return Date.now() + "-" + name
    }
    function startDownload(d) {
        Sys.mkpath(downloadDir)
        var name = uniqueName(d.downloadFileName || "download")
        Sys.mkpath(downloadDir)
        d.downloadDirectory = downloadDir
        d.downloadFileName = name
        d.accept()
        var path = downloadDir + "/" + name
        Sys.sql(db, "INSERT INTO downloads (url, path, name, mime, size, state, time) VALUES (?, ?, ?, ?, ?, 'running', ?)",
                [String(d.url), path, name, d.mimeType || "", d.totalBytes > 0 ? d.totalBytes : 0, Date.now()])
        var id = Sys.sql(db, "SELECT last_insert_rowid() AS id")[0].id
        var a = activeDownloads; a[id] = d; activeDownloads = a
        loadDownloads()
        toast.show(i18n.tr("Downloading %1").arg(name))
        downloadTick.start()
    }
    Timer {                                     // progress of running downloads
        id: downloadTick
        interval: 500; repeat: true
        onTriggered: {
            var any = false
            for (var id in root.activeDownloads) {
                var d = root.activeDownloads[id]
                var done = d.state === WebEngineDownloadRequest.DownloadCompleted
                var dead = d.state === WebEngineDownloadRequest.DownloadCancelled || d.state === WebEngineDownloadRequest.DownloadInterrupted
                for (var i = 0; i < downloadModel.count; i++) {
                    if (downloadModel.get(i).id !== Number(id)) continue
                    downloadModel.setProperty(i, "received", d.receivedBytes)
                    if (d.totalBytes > 0) downloadModel.setProperty(i, "size", d.totalBytes)
                    if (done || dead) downloadModel.setProperty(i, "state", done ? "done" : "failed")
                }
                if (done || dead) {
                    Sys.sql(db, "UPDATE downloads SET state = ?, size = ? WHERE id = ?", [done ? "done" : "failed", d.receivedBytes, Number(id)])
                    var a = root.activeDownloads; delete a[id]; root.activeDownloads = a
                    var name = d.downloadFileName, file = d.downloadDirectory + "/" + name, mime = d.mimeType
                    if (done) toast.show(i18n.tr("Downloaded %1").arg(name), i18n.tr("Open"), function() { root.openFile(file, mime) })
                    else toast.show(i18n.tr("Download failed: %1").arg(name))
                    var n = Sys.notify(done ? i18n.tr("Downloaded") : i18n.tr("Download failed"), name, root.iconPath,
                                       done ? ["open", i18n.tr("Open")] : [], {})
                    if (done) { var m = root.notified; m[n] = { kind: "download", path: d.downloadDirectory + "/" + name, mime: d.mimeType }; root.notified = m }
                } else any = true
            }
            if (!any) stop()
        }
    }
    function deleteDownload(id, path, removeFile) {
        var d = activeDownloads[id]
        if (d) { d.cancel(); var a = activeDownloads; delete a[id]; activeDownloads = a }
        if (removeFile) Sys.remove(path)
        Sys.sql(db, "DELETE FROM downloads WHERE id = ?", [id])
        loadDownloads()
    }

    // web notifications (sites you allowed), shown as phone notifications; tapping one brings its page up
    property var webNotes: ({})
    function webNotification(n) {
        var id = Sys.notify(n.title, n.message, root.iconPath, ["default", i18n.tr("Open")], {})
        var m = notified; m[id] = { kind: "web", note: n }; notified = m
        n.show()
    }
    Connections {
        target: Sys
        function onNotificationAction(id, action) {
            var what = root.notified[id]
            if (!what) return
            Sys.dispatchUrl("appid://tarantula.fogos/tarantula/current-user-version")
            if (what.kind === "download") root.openFile(what.path, what.mime)
            else if (what.kind === "web") what.note.click()
        }
        // links from other apps while we run (runner: org.freedesktop.Application.Open): a new tab
        function onOpened(uris) {
            var u = uris.filter(function(x) { return /^https?:\/\//i.test(x) })[0]
            if (u) root.newTab({ url: u })
        }
    }

    // keyboard away as soon as the app leaves the screen (Lomiri can leave its window up for a moment otherwise)
    Connections {
        target: Qt.application
        function onStateChanged() {
            if (Qt.application.state !== Qt.ApplicationActive && Qt.inputMethod.visible) {
                if (Window.activeFocusItem) Window.activeFocusItem.focus = false
                Qt.inputMethod.hide()
            }
        }
    }

    // ---------------------------------------------------------------- navigation
    // what was typed: an address (with or without https://) or a search
    function fixup(t) {
        t = String(t).trim()
        if (t === "") return ""
        if (/^(https?|file|about|data|view-source):/i.test(t)) return t
        if (/\s/.test(t)) return engine.search + encodeURIComponent(t)
        if (/^localhost(:\d+)?(\/|$)/i.test(t) || /^\d{1,3}(\.\d{1,3}){3}(:\d+)?(\/|$)/.test(t)
                || /^[^\s\/:]+\.[a-z][a-z0-9-]*(:\d+)?([\/?#]|$)/i.test(t))
            return "https://" + t
        return engine.search + encodeURIComponent(t)
    }
    function go(t) {
        var u = fixup(t)
        if (!u) return
        editing = false
        if (!currentTab) newTab({})
        currentTab.load(u)
    }
    function goBack() {
        if (atStart) { if (view && webUrl(view.url)) currentTab.atStart = false }
        else if (view && view.canGoBack) view.goBack()
        else if (currentTab && currentTab.web) currentTab.atStart = true
    }
    function copyText(t) { clip.text = t; clip.selectAll(); clip.copy(); clip.text = "" }
    function webUrl(u) { return /^https?:/i.test(String(u)) }
    function ignore(request) {
        if (typeof request.reject === "function") request.reject()
        else request.action = WebEngineNavigationRequest.IgnoreRequest
    }
    function fullScreen(request) {
        request.accept()
        fullscreen = request.toggleOn
        Window.window.visibility = request.toggleOn ? Window.FullScreen : Window.AutomaticVisibility
    }
    TextEdit { id: clip; visible: false }

    // ---------------------------------------------------------------- the screen
    Page {
        anchors.fill: parent
        header: PageHeader { visible: false }

        Item {
            id: viewHost
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom }
            anchors.bottomMargin: root.fullscreen ? 0
                                : findBar.visible ? root.keyboardHeight + findBar.height
                                : (root.keyboardHeight > 0 && !root.editing) ? root.keyboardHeight
                                : bar.hidden || !(root.barRoom || root.atStart) ? 0 : bar.fullHeight + st.gap * 2
        }

        StartPage {
            id: startPage
            anchors.fill: viewHost
            visible: root.atStart
            incognito: root.incognito
            sites: visible && !root.incognito ? root.topSites() : []
            onSiteOpened: function(u) { root.go(u) }
        }

        // pages opened as popups (sign-in windows): over the page, with a close button
        Rectangle {
            id: popup
            anchors.fill: parent
            anchors.bottomMargin: root.keyboardHeight
            visible: false
            z: 20
            color: st.surface
            onVisibleChanged: if (!visible) popupView.url = "about:blank"
            Rectangle {
                id: popupHead
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: units.gu(6.5)
                color: st.surface
                Label {
                    anchors { left: parent.left; leftMargin: units.gu(2); right: popupClose.left; verticalCenter: parent.verticalCenter }
                    text: popupView.title || bar.shortUrl(String(popupView.url))
                    font.pixelSize: st.body
                    font.weight: Font.DemiBold
                    color: st.text
                    elide: Text.ElideRight
                }
                AbstractButton {
                    id: popupClose
                    anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                    width: units.gu(6)
                    onClicked: popup.visible = false
                    Icon { anchors.centerIn: parent; width: units.gu(2.5); height: width; name: "close"; color: st.text }
                }
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: units.dp(1); color: st.line }
            }
            WebEngineView {
                id: popupView
                anchors { left: parent.left; right: parent.right; top: popupHead.bottom; bottom: parent.bottom }
                profile: webProfile
                onLoadingChanged: zoomFactor = Math.max(1, Math.min(width, height) / 412)
                onWindowCloseRequested: popup.visible = false
                onJavaScriptDialogRequested: function(request) { request.accepted = true; root.pageDialog(request) }
                onNewWindowRequested: function(request) { popup.visible = false; root.newTab({ url: String(request.requestedUrl) }) }
                onContextMenuRequested: function(request) { request.accepted = true }
                onPermissionRequested: function(permission) { root.permissionPrompt(permission) }
                onFileDialogRequested: function(request) { request.accepted = true; root.pickFiles(request) }
            }
        }

        BottomBar {
            id: bar
            view: root.view
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            atStart: root.atStart
            incognito: root.incognito
            showTabs: true
            tabCount: root.tabCount
            expanded: !root.barFolded || root.atStart
            hidden: root.fullscreen || findBar.visible || root.editing || (root.keyboardHeight > 0 && !root.editing)
            onEditRequested: root.startEditing()
            onExpandRequested: root.barShown = true
            onHomeRequested: { if (root.currentTab) root.currentTab.atStart = true; root.barShown = true }
            onTabsRequested: root.openTabs()
            onMenuRequested: root.openMenu()
        }

        FindBar {
            id: findBar
            view: root.view
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: root.keyboardHeight }
        }

        // ---- typing an address or a search: a field above the keyboard, suggestions above it, over a dimmed page
        Rectangle {
            anchors.fill: parent
            visible: opacity > 0
            opacity: root.editing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: st.fast } }
            color: st.scrim
            MouseArea { anchors.fill: parent; onClicked: root.editing = false }
        }
        Shadow { anchors.fill: sugCard; radius: sugCard.radius; visible: sugCard.visible }
        Rectangle {
            id: sugCard
            visible: root.editing && root.suggestions.length > 0
            anchors { left: parent.left; right: parent.right; bottom: editor.top; margins: st.gap }
            height: sugCol.height + units.gu(1)
            radius: st.radius
            color: st.surface
            border { width: units.dp(1); color: st.line }
            Column {
                id: sugCol
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: units.gu(0.5) }
                Repeater {
                    model: root.suggestions
                    delegate: AbstractButton {
                        width: sugCol.width; height: units.gu(6.4)
                        onClicked: modelData.kind === "tab" ? root.switchTo(modelData.tab) : root.go(modelData.url)
                        Rectangle { anchors { fill: parent; leftMargin: units.gu(0.6); rightMargin: units.gu(0.6) }
                                    radius: units.gu(1.5); color: st.surface2; opacity: parent.pressed ? 1 : 0 }
                        SiteIcon {
                            id: sIc
                            anchors { left: parent.left; leftMargin: units.gu(1.8); verticalCenter: parent.verticalCenter }
                            size: units.gu(3.4)
                            url: modelData.url
                            icon: modelData.icon || ""
                            visible: modelData.kind !== "predict"
                        }
                        Icon {
                            anchors.centerIn: sIc
                            width: units.gu(2.2); height: width
                            visible: modelData.kind === "predict"
                            name: "search"
                            color: st.sub
                        }
                        Column {
                            anchors { left: sIc.right; leftMargin: units.gu(1.5); right: kind.left; rightMargin: units.gu(1)
                                      verticalCenter: parent.verticalCenter }
                            Label { width: parent.width; text: modelData.title || modelData.url; font.pixelSize: st.body
                                    color: st.text; elide: Text.ElideRight }
                            Label { width: parent.width; visible: modelData.kind !== "predict"
                                    text: modelData.url.replace(/^https?:\/\/(www\.)?/, ""); font.pixelSize: st.tiny
                                    color: st.sub; elide: Text.ElideMiddle }
                        }
                        Icon {
                            id: kind
                            anchors { right: parent.right; rightMargin: units.gu(2); verticalCenter: parent.verticalCenter }
                            width: units.gu(2); height: width
                            visible: modelData.kind !== "predict"
                            name: modelData.kind === "bookmark" ? "starred" : modelData.kind === "tab" ? "browser-tabs" : "history"
                            color: modelData.kind === "bookmark" ? st.accent : st.faint
                        }
                    }
                }
            }
        }
        Shadow { anchors.fill: editor; radius: editor.radius; visible: editor.visible }
        Rectangle {
            id: editor
            visible: root.editing
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: st.gap
                      bottomMargin: root.keyboardHeight + st.gap }
            height: units.gu(7.4)
            radius: st.radius
            color: st.surface
            border { width: units.dp(1); color: st.line }
            Rectangle {
                id: field
                anchors { left: parent.left; right: cancel.left; verticalCenter: parent.verticalCenter; leftMargin: units.gu(1) }
                height: units.gu(5.2)
                radius: height / 2
                color: st.surface2
                border { width: units.dp(1.5); color: st.accent }
                Icon {
                    id: fieldIc
                    anchors { left: parent.left; leftMargin: units.gu(1.6); verticalCenter: parent.verticalCenter }
                    width: units.gu(2.2); height: width
                    name: root.incognito ? "private-browsing" : "search"
                    color: st.accent
                }
                TextInput {
                    id: addr
                    anchors { left: fieldIc.right; leftMargin: units.gu(1.2); right: clearBtn.left; verticalCenter: parent.verticalCenter }
                    font.pixelSize: st.body
                    color: st.text
                    selectionColor: st.accent
                    selectedTextColor: st.inkOnAccent
                    clip: true
                    inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    onAccepted: root.go(text)
                    onTextChanged: if (root.editing) sugTimer.restart()
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: addr.text === ""
                        text: root.incognito ? i18n.tr("Search privately or type an address") : i18n.tr("Search or type an address")
                        font.pixelSize: st.body
                        color: st.faint
                    }
                }
                AbstractButton {
                    id: clearBtn
                    anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                    width: visible ? units.gu(4.5) : units.gu(1.5)
                    visible: addr.text !== ""
                    onClicked: { addr.text = ""; addr.forceActiveFocus() }
                    Icon { anchors.centerIn: parent; width: units.gu(2); height: width; name: "clear"; color: st.sub }
                }
            }
            AbstractButton {
                id: cancel
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                width: cancelLbl.implicitWidth + units.gu(3)
                onClicked: root.editing = false
                Label { id: cancelLbl; anchors.centerIn: parent; text: i18n.tr("Cancel"); font.pixelSize: st.body
                        font.weight: Font.DemiBold; color: st.accent }
            }
        }

        TabsPage {
            id: tabsPage
            z: 25
            tabs: root.tabs
            current: root.currentTab
            onPicked: function(t) { root.switchTo(t); tabsPage.close() }
            onCloseRequested: function(t) { root.closeTab(t) }
            onNewRequested: function(priv) { tabsPage.close(); root.newTab({ incognito: priv, atStart: true }); root.startEditing() }
            onCloseAllRequested: function(priv) {
                root.tabs.filter(function(t) { return t.incognito === priv }).forEach(function(t) { root.closeTab(t) })
            }
        }
        Sheet { id: menu; z: 30 }
        Sheet { id: ctxMenu; z: 30 }
        LibraryPage {
            id: library
            z: 35
            version: root.libraryVersion
            downloads: downloadModel
            onOpenUrl: function(u) { library.close(); root.go(u) }
            onOpenFile: function(path, mime) { root.openFile(path, mime) }
            onShareFile: function(path, mime) { sharePage.shareFile(path, mime) }
            onDeleteDownload: function(id, path, removeFile) { root.deleteDownload(id, path, removeFile) }
            onEdited: root.libraryVersion++
        }
        SettingsPage {
            id: settingsPage
            z: 35
            store: store
            adblockInfo: root.adblockInfo
            battery: root.battery
            permissions: root.permissionList
            onModePicked: function(m) { store.mode = m; root.applyMode() }
            onAdblockSiteRemoved: function(h) { root.setAdblockFor(h, true) }
            onUpdateLists: { listUpdate.interval = 100; listUpdate.restart() }
            onPermissionReset: function(p) { p.reset(); root.refreshPermissions() }
            onClearData: dialog.open({ title: i18n.tr("Clear cookies and cache?"),
                                       message: i18n.tr("You will be signed out of websites."),
                                       buttons: [{ text: i18n.tr("Cancel"), run: function() {} },
                                                 { text: i18n.tr("Clear"), primary: true, run: function() {
                                                     webProfile.clearHttpCache(); Sys.clearCookies(webProfile)
                                                     root.toast.show(i18n.tr("Cookies and cache cleared")) } }] })
        }
        AppearanceSheet {
            id: lookSheet
            z: 30
            mode: store.mode
            themeName: store.theme
            darkPages: store.darkPages
            onModePicked: function(m) { store.mode = m; root.applyMode() }
            onThemePicked: function(t) { store.theme = t }
            onDarkPagesPicked: function(on) { store.darkPages = on }
        }
        PageDialog { id: dialog; z: 60 }
        SharePage { id: sharePage }
        FilePicker { id: filePicker }
        Toast { id: toastItem }
    }
    property alias toast: toastItem

    // ---------------------------------------------------------------- address editing and suggestions
    property var suggestions: []
    Timer { id: sugTimer; interval: 120; onTriggered: root.suggest(addr.text) }
    function suggest(text) {
        text = String(text).trim()
        if (text === "" || (view && text === String(view.url))) { suggestions = []; return }
        var q = "%" + text + "%", out = [], seen = {}
        var add = function(r, kind) { if (!seen[r.url] && out.length < 6) { seen[r.url] = 1; out.push({ url: r.url, title: r.title, icon: r.icon, kind: kind, tab: r.tab }) } }
        var low = text.toLowerCase()
        tabs.filter(function(t) { return t !== currentTab && !t.atStart && webUrl(t.url) && (t.url + " " + t.title).toLowerCase().indexOf(low) >= 0 })
            .slice(0, 2).forEach(function(t) { add({ url: t.url, title: t.title, icon: t.icon, tab: t }, "tab") })
        Sys.sql(db, "SELECT url, title, icon FROM bookmarks WHERE url LIKE ? OR title LIKE ? ORDER BY created DESC LIMIT 3", [q, q])
            .forEach(function(r) { add(r, "bookmark") })
        Sys.sql(db, "SELECT url, title, icon FROM history WHERE url LIKE ? OR title LIKE ? ORDER BY (host LIKE ?) DESC, visits DESC, last DESC LIMIT 6", [q, q, text + "%"])
            .forEach(function(r) { add(r, "history") })
        suggestions = out
        predict(text, out.slice(0, 3))
    }
    // search predictions: only when switched on, never from a private tab, not for something that looks like an address
    property int predictSeq: 0
    function predict(text, local) {
        var seq = ++predictSeq
        if (!store.predict || incognito || !engine.suggest || /^\S+\.\S+$|:\/\//.test(text)) return
        var x = new XMLHttpRequest()
        x.onreadystatechange = function() {
            if (x.readyState !== XMLHttpRequest.DONE || seq !== predictSeq || !editing || x.status !== 200) return
            var list
            try { list = JSON.parse(x.responseText)[1] } catch (e) { return }
            if (!Array.isArray(list)) return
            var out = local.slice(), low = text.toLowerCase()
            list.slice(0, 8).forEach(function(p) {
                p = String(p)
                if (out.length < 7 && p.toLowerCase() !== low)
                    out.push({ url: engine.search + encodeURIComponent(p), title: p, kind: "predict" })
            })
            suggestions = out
        }
        x.open("GET", engine.suggest + encodeURIComponent(text))
        x.send()
    }
    onEditingChanged: if (!editing) { addr.focus = false; Qt.inputMethod.hide(); suggestions = [] }
    function startEditing() {
        editing = true
        addr.text = view && !atStart && webUrl(view.url) ? String(view.url) : ""
        addr.forceActiveFocus()
        addr.selectAll()
        Qt.inputMethod.show()
    }

    function openTabs() {
        if (currentTab) currentTab.snapshot()
        tabsPage.open(incognito)
    }

    // ---------------------------------------------------------------- menus
    function openMenu() {
        var u = view ? String(view.url) : "", web = webUrl(u) && !atStart
        var items = []
        if (web) {
            var marked = isBookmarked(u), title = view.title, icon = String(view.icon)
            items.push({ tile: true, icon: "share", text: i18n.tr("Share"), run: function() { sharePage.share(u, title) } })
            items.push({ tile: true, icon: "edit-copy", text: i18n.tr("Copy link"), run: function() { root.copyText(u); toast.show(i18n.tr("Link copied")) } })
            items.push({ tile: true, icon: "find", text: i18n.tr("Find"), run: function() { findBar.open() } })
            items.push({ tile: true, icon: marked ? "starred" : "non-starred", on: marked, text: marked ? i18n.tr("Saved") : i18n.tr("Bookmark"),
                         run: function() { root.setBookmark(u, title, icon, !marked); toast.show(marked ? i18n.tr("Bookmark removed") : i18n.tr("Bookmarked")) } })
            var host = hostOf(u), on = adblockOnFor(host) && (store.adblock || lowEnergy), n = Sys.adblockCount(host)
            items.push({ tile: true, iconSource: Qt.resolvedUrl("../assets/shield.svg"), on: on,
                         text: on ? (n > 0 ? i18n.tr("%1 blocked").arg(n) : i18n.tr("Ad block")) : i18n.tr("Ads allowed"),
                         run: function() { root.setAdblockFor(host, !adblockOnFor(host)); view.reload() } })
        }
        if (store.desktop)              // everywhere (Settings): the tile turns that off
            items.push({ tile: true, icon: "computer-symbolic", text: i18n.tr("Desktop site"), on: true,
                         run: function() { store.desktop = false; toast.show(i18n.tr("Desktop sites off")) } })
        else if (web) {                 // this site only, until Tarantula closes
            var dh = hostOf(u), don = desktopSites.indexOf(dh) >= 0
            items.push({ tile: true, icon: "computer-symbolic", text: i18n.tr("Desktop site"), on: don,
                         run: function() {
                             root.setDesktopSite(dh, !don)
                             root.view.reload()
                             toast.show(don ? i18n.tr("Mobile site") : i18n.tr("Desktop site for %1 until Tarantula closes").arg(dh))
                         } })
        }
        items.push({ tile: true, icon: "private-tab-new", text: i18n.tr("Private tab"),
                     run: function() { root.newTab({ incognito: true, atStart: true }); root.startEditing() } })
        items.push({ tile: true, iconSource: Qt.resolvedUrl("../assets/palette.svg"), text: i18n.tr("Look"), run: function() { lookSheet.open() } })
        items.push({ tile: true, iconSource: Qt.resolvedUrl("../assets/leaf.svg"), text: i18n.tr("Low energy"), on: root.lowEnergy,
                     run: function() { store.lowEnergy = root.lowEnergy ? "off" : "on" } })
        items.push({ tile: true, icon: "settings", text: i18n.tr("Settings"),
                     run: function() { root.readBattery(); root.refreshPermissions(); settingsPage.open() } })
        // the library first: always the top row, in the same place
        items = [{ tile: true, icon: "bookmark", text: i18n.tr("Bookmarks"), run: function() { library.open("bookmarks") } },
                 { tile: true, icon: "history", text: i18n.tr("History"), run: function() { library.open("history") } },
                 { tile: true, icon: "save-to", text: i18n.tr("Downloads"), on: Object.keys(root.activeDownloads).length > 0,
                   run: function() { root.loadDownloads(); library.open("downloads") } }].concat(items)
        menu.open(web ? { title: view.title || bar.site, subtitle: (incognito ? i18n.tr("Private · ") : "") + bar.site, icon: String(view.icon) }
                      : { title: "Tarantula", subtitle: incognito ? i18n.tr("Private tab") : i18n.tr("Start page") }, items)
    }

    function contextMenu(web, r) {
        var items = [], title = ""
        var link = String(r.linkUrl || ""), media = String(r.mediaUrl || "")
        var image = r.mediaType === ContextMenuRequest.MediaTypeImage
        var priv = currentTab ? currentTab.incognito : false
        if (r.isContentEditable) {
            if (r.selectedText) {
                items.push({ icon: "edit-cut", text: i18n.tr("Cut"), run: function() { web.triggerWebAction(WebEngineView.Cut) } })
                items.push({ icon: "edit-copy", text: i18n.tr("Copy"), run: function() { web.triggerWebAction(WebEngineView.Copy) } })
            }
            items.push({ icon: "edit-paste", text: i18n.tr("Paste"), run: function() { web.triggerWebAction(WebEngineView.Paste) } })
            items.push({ icon: "edit-select-all", text: i18n.tr("Select all"), run: function() { web.triggerWebAction(WebEngineView.SelectAll) } })
        } else if (link !== "") {
            title = link
            items.push({ icon: "tab-new", text: i18n.tr("Open in new tab"),
                         run: function() { root.newTab({ url: link, incognito: priv, after: root.currentTab, background: true }); toast.show(i18n.tr("Opened in a new tab")) } })
            if (!priv) items.push({ icon: "private-tab-new", text: i18n.tr("Open in private tab"), run: function() { root.newTab({ url: link, incognito: true }) } })
            items.push({ icon: "edit-copy", text: i18n.tr("Copy link"), run: function() { root.copyText(link); toast.show(i18n.tr("Link copied")) } })
            items.push({ icon: "share", text: i18n.tr("Share link"), run: function() { sharePage.share(link, r.linkText) } })
            items.push({ icon: "save-to", text: i18n.tr("Download link"), run: function() { web.triggerWebAction(WebEngineView.DownloadLinkToDisk) } })
        } else if (r.selectedText) {
            var sel = String(r.selectedText)
            title = sel
            items.push({ icon: "edit-copy", text: i18n.tr("Copy"), run: function() { root.copyText(sel) } })
            items.push({ icon: "search", text: i18n.tr("Search the web"),
                         run: function() { root.newTab({ url: root.engine.search + encodeURIComponent(sel), incognito: priv, after: root.currentTab }) } })
            items.push({ icon: "share", text: i18n.tr("Share"), run: function() { sharePage.share("", sel) } })
        }
        if (image && media !== "") {
            if (title === "") title = media
            items.push({ icon: "stock_image", text: i18n.tr("Open image in new tab"),
                         run: function() { root.newTab({ url: media, incognito: priv, after: root.currentTab }) } })
            items.push({ icon: "save", text: i18n.tr("Save image"), run: function() { web.triggerWebAction(WebEngineView.DownloadImageToDisk) } })
            items.push({ icon: "edit-copy", text: i18n.tr("Copy image"), run: function() { web.triggerWebAction(WebEngineView.CopyImageToClipboard) } })
            if (link === "") items.push({ icon: "share", text: i18n.tr("Share image link"), run: function() { sharePage.share(media, "") } })
        }
        if (items.length) ctxMenu.open({ title: r.linkText && link ? String(r.linkText).trim() : "", subtitle: title }, items)
    }

    // ---------------------------------------------------------------- files: open / share (Content Hub), uploads
    function openFile(path, mime) { sharePage.openFile(path, mime) }
    function pickFiles(request) { filePicker.pick(request) }

    // ---------------------------------------------------------------- permissions (asked once per site, kept by the
    // profile on disk; Settings lists and resets them)
    property var permissionList: []
    function refreshPermissions() {
        var l = []
        try { l = webProfile.listAllPermissions() } catch (e) { console.log("permissions: " + e) }
        permissionList = l.filter(function(p) { return p.state !== WebEnginePermission.State.Ask && root.permissionName(p.permissionType) !== "" })
    }
    function permissionName(type) {
        switch (type) {
        case WebEnginePermission.PermissionType.Geolocation: return i18n.tr("know your location")
        case WebEnginePermission.PermissionType.MediaAudioCapture: return i18n.tr("use your microphone")
        case WebEnginePermission.PermissionType.MediaVideoCapture: return i18n.tr("use your camera")
        case WebEnginePermission.PermissionType.MediaAudioVideoCapture: return i18n.tr("use your camera and microphone")
        case WebEnginePermission.PermissionType.Notifications: return i18n.tr("send you notifications")
        case WebEnginePermission.PermissionType.ClipboardReadWrite: return i18n.tr("read your clipboard")
        }
        return ""
    }
    function permissionPrompt(p) {
        var what = permissionName(p.permissionType)
        if (what === "") { p.deny(); return }      // screen sharing, mouse lock, local fonts: no
        var site = bar.shortUrl(String(p.origin))
        dialog.open({ title: i18n.tr("%1 wants to %2").arg(site).arg(what),
                      message: incognito ? i18n.tr("Only for this private tab.") : i18n.tr("You can change this later in Settings."),
                      buttons: [{ text: i18n.tr("Block"), run: function() { p.deny() } },
                                { text: i18n.tr("Allow"), primary: true, run: function() { p.grant() } }],
                      dismiss: function() { p.deny() } })
    }

    // ---------------------------------------------------------------- page dialogs
    function pageDialog(r) {
        var site = bar.shortUrl(String(r.securityOrigin))
        if (r.type === JavaScriptDialogRequest.DialogTypeBeforeUnload) {
            dialog.open({ title: i18n.tr("Leave this page?"), message: i18n.tr("Changes you made may not be saved."),
                          buttons: [{ text: i18n.tr("Stay"), run: function() { r.dialogReject() } },
                                    { text: i18n.tr("Leave"), primary: true, run: function() { r.dialogAccept() } }],
                          dismiss: function() { r.dialogReject() } })
        } else if (r.type === JavaScriptDialogRequest.DialogTypePrompt) {
            dialog.open({ title: site, message: r.message, fields: [{ text: r.defaultText }],
                          buttons: [{ text: i18n.tr("Cancel"), run: function() { r.dialogReject() } },
                                    { text: i18n.tr("OK"), primary: true, run: function(v) { r.dialogAccept(v[0]) } }],
                          dismiss: function() { r.dialogReject() } })
        } else if (r.type === JavaScriptDialogRequest.DialogTypeConfirm) {
            dialog.open({ title: site, message: r.message,
                          buttons: [{ text: i18n.tr("Cancel"), run: function() { r.dialogReject() } },
                                    { text: i18n.tr("OK"), primary: true, run: function() { r.dialogAccept() } }],
                          dismiss: function() { r.dialogReject() } })
        } else {
            dialog.open({ title: site, message: r.message,
                          buttons: [{ text: i18n.tr("OK"), primary: true, run: function() { r.dialogAccept() } }],
                          dismiss: function() { r.dialogAccept() } })
        }
    }
    function authDialog(r) {
        dialog.open({ title: i18n.tr("Sign in"),
                      message: bar.shortUrl(String(r.url)) + (r.realm ? " (" + r.realm + ")" : ""),
                      fields: [{ placeholder: i18n.tr("Username") }, { placeholder: i18n.tr("Password"), password: true }],
                      buttons: [{ text: i18n.tr("Cancel"), run: function() { r.dialogReject() } },
                                { text: i18n.tr("Sign in"), primary: true, run: function(v) { r.dialogAccept(v[0], v[1]) } }],
                      dismiss: function() { r.dialogReject() } })
    }
    // certificate problems: "Go back" is the main action; going on is possible when Chromium allows it
    function sameSite(a, b) { return b !== "" && bar.shortUrl(String(a)) === b }
    function certDialog(tab, error) {
        var site = bar.shortUrl(String(error.url))
        if (!error.overridable) { error.rejectCertificate(); return }
        error.defer()
        dialog.open({ title: i18n.tr("This connection isn't private"),
                      message: site + "\n\n" + error.description + "\n\n"
                               + i18n.tr("Someone could be trying to read or change what you send to this site."),
                      buttons: [{ text: i18n.tr("Continue anyway"),
                                  run: function() { tab.certSite = site; tab.certProblem = true; error.acceptCertificate() } },
                                { text: i18n.tr("Go back"), primary: true, run: function() { error.rejectCertificate() } }],
                      dismiss: function() { error.rejectCertificate() } })
    }
    function errorTitle(code) {
        if (code === -106) return i18n.tr("No internet connection")
        if (code === -105 || code === -137) return i18n.tr("Can't find this site")
        if (code === -118 || code === -7) return i18n.tr("The site took too long to answer")
        if (code <= -200 && code > -300) return i18n.tr("This connection isn't private")
        return i18n.tr("Can't open this page")
    }
    function errorText(code, s) {
        if (code === -106) return i18n.tr("Check Wi-Fi or mobile data, then try again.")
        if (code === -105 || code === -137) return i18n.tr("Check the address for typos.")
        if (code === -102) return i18n.tr("The site refused the connection.")
        return s
    }
}
