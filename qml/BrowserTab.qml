// One tab: its page (a WebEngineView, made when the tab is first shown, so tabs restored at start cost nothing until
// opened), its error page, and what the tab overview and the session need (title, address, thumbnail, private).
// The page's requests (dialogs, menus, new tabs, downloads) go to Main.qml, which owns the shared UI.
import QtQuick
import QtWebEngine
import Lomiri.Components

Item {
    id: tab
    property bool incognito: false
    property var profile
    property string pendingUrl: ""              // restored or not yet shown: loaded when the tab is first shown
    property string savedTitle: ""
    property bool atStart: false                 // the start page covers this tab
    property bool certProblem: false             // opened past a certificate warning
    property string certSite: ""
    property string thumb: ""                    // last look at the page, for the tab overview
    property var grab: null                      // keeps the grab (and so thumb's image) alive
    property double lastUsed: Date.now()
    readonly property var web: loader.item
    readonly property string url: web ? String(web.url) : pendingUrl
    readonly property string title: web && web.title ? web.title : savedTitle
    readonly property string icon: web ? String(web.icon) : ""
    readonly property bool current: root.currentTab === tab
    readonly property bool loading: web ? web.loading : false
    visible: current
    anchors.fill: parent

    function ensureView() {
        if (loader.active) return
        loader.active = true
        if (pendingUrl !== "") { web.url = pendingUrl; pendingUrl = "" }
    }
    // back from the background (Lomiri pauses apps, more so in battery saver): Chromium's page compositor can come back
    // without a new frame, a black page under a live bar. Hiding the view for a moment makes Chromium draw it again.
    function wake() { if (web) { loader.visible = false; wakeTimer.restart() } }
    Timer { id: wakeTimer; interval: 60; onTriggered: loader.visible = true }
    function load(u) { atStart = false; errorPage.visible = false; ensureView(); web.url = u }
    function snapshot() {
        if (!web || atStart || !visible || width <= 0) return
        web.grabToImage(function(r) { tab.grab = r; tab.thumb = r.url }, Qt.size(width / 2, height / 2))
    }
    onCurrentChanged: if (current) { lastUsed = Date.now(); if (!atStart) ensureView() }
    onAtStartChanged: if (!atStart && current) ensureView()

    Loader {
        id: loader
        anchors.fill: parent
        active: false
        sourceComponent: WebEngineView {
            id: web
            profile: tab.profile
            webChannel: root.pageChannel
            webChannelWorld: WebEngineScript.ApplicationWorld
            backgroundColor: st.bg
            settings.fullScreenSupportEnabled: true
            settings.errorPageEnabled: false
            settings.focusOnNavigationEnabled: true
            settings.touchIconsEnabled: false
            settings.scrollAnimatorEnabled: false
            settings.forceDarkMode: store.darkPages && st.dark
            settings.playbackRequiresUserGesture: !store.autoplay || root.lowEnergy
            settings.javascriptEnabled: store.javascript
            onRecentlyAudibleChanged: root.lifecycle()

            // phone-width pages (~412 CSS px across, like Chrome on Android); desktop site: ~980 px; times the text
            // size setting. Chromium resets the zoom on every load.
            readonly property real fitZoom: (root.isDesktop(String(url)) ? Math.max(0.3, Math.min(width, height) / 980)
                                                           : Math.max(1, Math.min(width, height) / 412)) * store.textScale
            onFitZoomChanged: zoomFactor = fitZoom

            onUrlChanged: root.saveSessionSoon()
            onTitleChanged: if (!tab.incognito && root.webUrl(url)) root.updateTitle(String(url), title)
            onLoadingChanged: function(info) {
                zoomFactor = fitZoom
                if (info.status === WebEngineView.LoadStartedStatus) {
                    Sys.adblockReset(root.hostOf(info.url))
                    errorPage.visible = false
                    if (tab.current) root.barShown = true
                    if (!root.sameSite(info.url, tab.certSite)) tab.certProblem = false
                } else if (info.status === WebEngineView.LoadSucceededStatus) {
                    if (!tab.incognito && root.webUrl(info.url)) root.recordVisit(String(info.url), title, String(icon))
                    snapTimer.restart()
                    if (!tab.current) root.lifecycle()      // a background tab finished: it can rest now
                } else if (info.status === WebEngineView.LoadFailedStatus) {
                    // aborted (a new load replaced it) and HTTP errors (the server's own page shows) are not ours
                    if (info.errorCode === -3 || info.errorDomain === WebEngineLoadingInfo.HttpErrorDomain) return
                    errorPage.show(root.errorTitle(info.errorCode), root.errorText(info.errorCode, info.errorString), String(info.url))
                }
            }
            Timer { id: snapTimer; interval: 1200; onTriggered: tab.snapshot() }

            // hide the bar while scrolling down, back on scroll up or at the top
            property real lastY: 0
            property real travel: 0
            onScrollPositionChanged: {
                var y = scrollPosition.y, dy = y - lastY
                lastY = y
                if (!tab.current || settle.running || root.editing) return
                if (y <= 2) { root.barShown = true; travel = 0; return }
                if ((dy > 0) !== (travel > 0)) travel = 0
                travel += dy
                if (travel > 48 && root.barShown) { root.barShown = false; settle.restart() }
                else if (travel < -48 && !root.barShown) { root.barShown = true; settle.restart() }
            }
            Timer { id: settle; interval: 500 }      // the page resizes when the bar moves: ignore that scroll

            onNavigationRequested: function(request) {
                var u = String(request.url)
                if (/^(https?|about|data|blob|file|javascript|view-source):/i.test(u)) return
                root.ignore(request)
                if (/^intent:/i.test(u)) {               // Android app links: their web fallback, if any
                    var m = /;S\.browser_fallback_url=([^;]+)/.exec(u)
                    if (m) web.url = decodeURIComponent(m[1])
                    return
                }
                if (/^(market|itms-apps?):/i.test(u)) return
                Qt.openUrlExternally(u)                  // tel:, mailto:, sms:, geo:, ... to the phone's apps
            }
            onNewWindowRequested: function(request) { root.newWindow(tab, request) }
            onFullScreenRequested: function(request) { root.fullScreen(request) }
            onJavaScriptDialogRequested: function(request) { request.accepted = true; root.pageDialog(request) }
            onAuthenticationDialogRequested: function(request) { request.accepted = true; root.authDialog(request) }
            onCertificateError: function(error) { root.certDialog(tab, error) }
            onContextMenuRequested: function(request) { request.accepted = true; Sys.vibrate(12); root.contextMenu(web, request) }
            onTooltipRequested: function(request) { request.accepted = true }
            onPermissionRequested: function(permission) { root.permissionPrompt(permission) }
            onFileDialogRequested: function(request) { request.accepted = true; root.pickFiles(request) }
            onRenderProcessTerminated: function(status, code) {
                if (status === WebEngineView.NormalTerminationStatus) return
                errorPage.show(i18n.tr("This page stopped working"), i18n.tr("It used too much memory or crashed."), String(url))
            }
            onWindowCloseRequested: root.closeTab(tab)
        }
    }

    ErrorPage {
        id: errorPage
        anchors.fill: parent
        onRetry: { visible = false; if (tab.web) tab.web.reload() }
    }
}
