// fogos-qml6: Qt 6 QML runner for fogos-apps (Ubuntu Touch 24.04 ships Qt 6 + Lomiri.Components 2.0 +
// QtWebEngine 6 = Chromium 140, but no Qt 6 qmlscene and no Qt 6 PyOtherSide).
// usage: fogos-qml6 qml/Main.qml [args...]   (the root item is shown in a window, like qmlscene)
// QML gets a context object "Sys": small file helpers, process runner, keep-screen-on, notifications.
#include <QBuffer>
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHash>
#include <QImage>
#include <QJSValue>
#include <QMutex>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSaveFile>
#include <QSet>
#include <QSqlDatabase>
#include <QSqlError>
#include <QSqlQuery>
#include <QSqlRecord>
#include <QProcess>
#include <QThreadPool>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickItemGrabResult>
#include <QQuickView>
#include <QTimer>
#include <QtWebEngineCore/QWebEngineCookieStore>
#include <QtWebEngineCore/QWebEngineUrlRequestInterceptor>
#include <QtWebEngineCore/qtwebenginecoreglobal.h>
#include <QtWebEngineQuick/qquickwebengineprofile.h>
#include <QtWebEngineQuick/qtwebenginequickglobal.h>
#include <gst/gst.h>
#include <unistd.h>
#include <memory>
#include "adblock.h"

// Saves a live stream (e.g. a CDN RTMP URL) exactly as sent: rtmpsrc ! flvdemux ! <parser> ! mp4mux ! filesink,
// no re-encoding. Fragmented MP4 (1 s fragments), so the file plays even if we die mid-way. Elements are built
// one by one (no gst_parse_launch), so a URL can't inject pipeline syntax.
class Relay : public QObject {
    Q_OBJECT
public:
    Relay(const QString &url, const QString &path, QObject *parent) : QObject(parent), m_url(url), m_path(path) {}
    ~Relay() override { teardown(); }
    bool start(QString *err) {
        m_pipe = gst_pipeline_new("fogos-relay");
        GstElement *src = m_src = gst_element_factory_make("rtmpsrc", nullptr);
        GstElement *demux = gst_element_factory_make("flvdemux", nullptr);
        m_mux = gst_element_factory_make("mp4mux", nullptr);
        GstElement *sink = gst_element_factory_make("filesink", nullptr);
        if (!m_pipe || !src || !demux || !m_mux || !sink) { *err = "GStreamer elements missing (rtmpsrc/flvdemux/mp4mux)"; return false; }
        g_object_set(src, "location", (m_url + " live=1 timeout=15").toUtf8().constData(), nullptr);
        g_object_set(m_mux, "fragment-duration", 1000, nullptr);
        g_object_set(sink, "location", m_path.toUtf8().constData(), nullptr);
        gst_bin_add_many(GST_BIN(m_pipe), src, demux, m_mux, sink, nullptr);
        if (!gst_element_link(src, demux) || !gst_element_link(m_mux, sink)) { *err = "link failed"; return false; }
        // mp4mux takes no new inputs once data flows, so ask for both now; the unused one goes at no-more-pads
        m_vpad = gst_element_request_pad_simple(m_mux, "video_%u");
        m_apad = gst_element_request_pad_simple(m_mux, "audio_%u");
        g_signal_connect(demux, "pad-added", G_CALLBACK(&Relay::padAdded), this);
        g_signal_connect(demux, "no-more-pads", G_CALLBACK(&Relay::noMorePads), this);
        if (gst_element_set_state(m_pipe, GST_STATE_PLAYING) == GST_STATE_CHANGE_FAILURE) { *err = "could not start"; return false; }
        connect(&m_bus, &QTimer::timeout, this, &Relay::pollBus);
        m_bus.start(200);
        return true;
    }
    // Fragmented MP4 needs no finishing pass: closing the pipeline keeps every complete 1 s fragment. (EOS into a
    // live rtmpsrc blocked while it waited on the network, so it isn't used.)
    void stop() { finish(true, QString()); }
signals:
    void finished(bool ok, const QString &error);
private:
    static void padAdded(GstElement *, GstPad *pad, gpointer data) {
        auto *self = static_cast<Relay *>(data);
        GstCaps *caps = gst_pad_get_current_caps(pad);
        if (!caps) caps = gst_pad_query_caps(pad, nullptr);
        const QString name = QString::fromUtf8(gst_structure_get_name(gst_caps_get_structure(caps, 0)));
        gst_caps_unref(caps);
        const char *parser = name == "video/x-h264" ? "h264parse" : name == "video/x-h265" ? "h265parse"
                           : name == "audio/mpeg" ? "aacparse" : nullptr;
        if (!parser) return;
        GstElement *q = gst_element_factory_make("queue", nullptr), *p = gst_element_factory_make(parser, nullptr);
        gst_bin_add_many(GST_BIN(self->m_pipe), q, p, nullptr);
        gst_element_sync_state_with_parent(q);
        gst_element_sync_state_with_parent(p);
        GstPad *qsink = gst_element_get_static_pad(q, "sink");
        gst_pad_link(pad, qsink);
        gst_object_unref(qsink);
        gst_element_link(q, p);
        GstPad *mpad = name.startsWith("video") ? self->m_vpad : self->m_apad;
        GstPad *psrc = gst_element_get_static_pad(p, "src");
        if (mpad && !gst_pad_is_linked(mpad) && gst_pad_link(psrc, mpad) != GST_PAD_LINK_OK)
            qWarning("relay: could not link %s", qPrintable(name));
        gst_object_unref(psrc);
    }
    static void noMorePads(GstElement *, gpointer data) {
        auto *self = static_cast<Relay *>(data);
        for (GstPad **pp : {&self->m_vpad, &self->m_apad})
            if (*pp && !gst_pad_is_linked(*pp)) { gst_element_release_request_pad(self->m_mux, *pp); gst_object_unref(*pp); *pp = nullptr; }
    }
    void pollBus() {
        if (!m_pipe) return;
        GstBus *bus = gst_element_get_bus(m_pipe);
        while (GstMessage *msg = gst_bus_pop_filtered(bus, GstMessageType(GST_MESSAGE_ERROR | GST_MESSAGE_EOS))) {
            if (GST_MESSAGE_TYPE(msg) == GST_MESSAGE_EOS) { gst_message_unref(msg); gst_object_unref(bus); finish(true, QString()); return; }
            GError *e = nullptr; gchar *dbg = nullptr;
            gst_message_parse_error(msg, &e, &dbg);
            const QString text = QString::fromUtf8(e ? e->message : "error");
            qWarning("relay: %s (%s)", qPrintable(text), dbg ? dbg : "");
            g_clear_error(&e); g_free(dbg); gst_message_unref(msg); gst_object_unref(bus);
            finish(false, text);
            return;
        }
        gst_object_unref(bus);
    }
    void finish(bool ok, const QString &error) {
        if (m_done) return;
        m_done = true;
        if (!ok) qWarning("relay: failed: %s", qPrintable(error));
        m_bus.stop();
        teardown();
        emit finished(ok, error);
    }
    void teardown() {
        if (!m_pipe) return;
        gst_element_set_state(m_pipe, GST_STATE_NULL);
        for (GstPad **pp : {&m_vpad, &m_apad}) if (*pp) { gst_object_unref(*pp); *pp = nullptr; }
        gst_object_unref(m_pipe);
        m_pipe = nullptr; m_mux = nullptr; m_src = nullptr;
    }
    QString m_url, m_path;
    GstElement *m_pipe = nullptr, *m_mux = nullptr, *m_src = nullptr;
    bool m_done = false;
    GstPad *m_vpad = nullptr, *m_apad = nullptr;
    QTimer m_bus;
};

// Blocks tracking and advertising requests (pixels, attribution SDKs, analytics, crash reporting). Hosts match
// themselves and their subdomains; Google ad/analytics paths are matched on any google.* host, so sign-in keeps
// working. FOGOS_BLOCK_LOG=1 prints each blocked URL.
class TrackerBlocker : public QWebEngineUrlRequestInterceptor {
public:
    using QWebEngineUrlRequestInterceptor::QWebEngineUrlRequestInterceptor;
    void interceptRequest(QWebEngineUrlRequestInfo &info) override {
        const QUrl url = info.requestUrl();
        const QString host = url.host().toLower(), path = url.path();
        static const char *const hosts[] = {
            // TikTok, Meta, Snap, X, Bing, Microsoft Clarity
            "analytics.tiktok.com", "analytics-sg.tiktok.com", "business-api.tiktok.com", "connect.facebook.net",
            "facebook.com/tr", "tr.snapchat.com", "sc-static.net", "ads-twitter.com", "static.ads-twitter.com",
            "bat.bing.com", "clarity.ms",
            // attribution
            "appsflyer.com", "appsflyersdk.com", "onelink.me", "adjust.com", "branch.io", "app.link",
            // Google analytics and ads
            "google-analytics.com", "analytics.google.com", "googletagmanager.com", "doubleclick.net",
            "googleadservices.com", "googlesyndication.com", "firebaselogging-pa.googleapis.com",
            "firebaseinstallations.googleapis.com",
            // product analytics and crash reports
            "sentry.io", "hotjar.com", "mixpanel.com", "segment.io", "amplitude.com",
        };
        bool block = false;
        for (const char *h : hosts) {
            const QString b = QString::fromLatin1(h);
            if (b.contains('/')) { const int i = b.indexOf('/'); block = (host == b.left(i) || host.endsWith("." + b.left(i))) && path.startsWith(b.mid(i)); }
            else block = host == b || host.endsWith("." + b);
            if (block) break;
        }
        if (!block && (host == "google.com" || host.contains(".google.")) &&
            (path.startsWith("/ccm/") || path.startsWith("/pagead/") || path.startsWith("/ads/") || path.startsWith("/g/collect")))
            block = true;
        if (block) {
            if (m_log) qInfo("blocked %s", qPrintable(url.toString(QUrl::RemoveQuery)));
            info.block(true);
        }
    }
private:
    const bool m_log = qEnvironmentVariableIntValue("FOGOS_BLOCK_LOG") == 1;
};

// Ad blocking (Tarantula, 2026-12-07): EasyList / EasyPrivacy via adblock.h. The lists are parsed on a worker
// thread and swapped in whole; requests are checked against the page's host (first party). The page itself (main
// frame) is never blocked. Sites it is switched off for, and "off", let everything through. Blocked
// requests are counted per page host for the menu.
class AdBlocker : public QWebEngineUrlRequestInterceptor {
public:
    using QWebEngineUrlRequestInterceptor::QWebEngineUrlRequestInterceptor;
    void setEngine(std::shared_ptr<const adb::Engine> e) { QMutexLocker l(&m_mutex); m_engine = std::move(e); }
    std::shared_ptr<const adb::Engine> engine() const { QMutexLocker l(&m_mutex); return m_engine; }
    void setEnabled(bool on) { QMutexLocker l(&m_mutex); m_enabled = on; }
    void setAllowed(const QStringList &hosts) {
        QMutexLocker l(&m_mutex);
        m_allowed.clear();
        for (const QString &h : hosts) m_allowed.insert(h.toLower());
    }
    bool allowedSite(const QString &host) const {      // the host or a parent domain was switched off
        QMutexLocker l(&m_mutex);
        if (!m_enabled) return true;
        QString h = host.toLower();
        while (true) {
            if (m_allowed.contains(h)) return true;
            const int dot = h.indexOf('.');
            if (dot < 0) return false;
            h = h.mid(dot + 1);
        }
    }
    // desktop site for some hosts only (Tarantula's per-site "Desktop site", 2026-12-07): the profile keeps its own
    // user agent; requests of a page on these hosts (and the page itself) get this one instead, plus the client
    // hints saying "not mobile". The page script side (navigator.userAgent) is Tarantula's.
    void setUaOverride(const QStringList &hosts, const QString &ua) {
        QMutexLocker l(&m_mutex);
        m_uaHosts.clear();
        for (const QString &h : hosts) m_uaHosts.insert(h.toLower());
        m_ua = ua.toUtf8();
    }
    int count(const QString &page) const { QMutexLocker l(&m_mutex); return m_counts.value(page.toLower()); }
    void reset(const QString &page) { QMutexLocker l(&m_mutex); m_counts.remove(page.toLower()); }

    void interceptRequest(QWebEngineUrlRequestInfo &info) override {
        using I = QWebEngineUrlRequestInfo;
        const bool mainFrame = info.resourceType() == I::ResourceTypeMainFrame
                               || info.resourceType() == I::ResourceTypeNavigationPreloadMainFrame;
        {
            QMutexLocker l(&m_mutex);
            if (!m_uaHosts.isEmpty()) {
                const QString h = (mainFrame ? info.requestUrl() : info.firstPartyUrl()).host().toLower();
                if (m_uaHosts.contains(h)) {
                    info.setHttpHeader("User-Agent", m_ua);
                    info.setHttpHeader("Sec-CH-UA-Mobile", "?0");
                    info.setHttpHeader("Sec-CH-UA-Platform", "\"Linux\"");
                }
            }
        }
        adb::Type type;
        switch (info.resourceType()) {
        case I::ResourceTypeMainFrame: case I::ResourceTypeNavigationPreloadMainFrame: return;
        case I::ResourceTypeSubFrame: case I::ResourceTypeNavigationPreloadSubFrame: type = adb::Subdoc; break;
        case I::ResourceTypeStylesheet: type = adb::Stylesheet; break;
        case I::ResourceTypeScript: case I::ResourceTypeWorker: case I::ResourceTypeSharedWorker:
        case I::ResourceTypeServiceWorker: type = adb::Script; break;
        case I::ResourceTypeImage: case I::ResourceTypeFavicon: type = adb::Image; break;
        case I::ResourceTypeFontResource: type = adb::Font; break;
        case I::ResourceTypeMedia: type = adb::Media; break;
        case I::ResourceTypeObject: case I::ResourceTypePluginResource: type = adb::Object; break;
        case I::ResourceTypeXhr: type = adb::Xhr; break;
        case I::ResourceTypePing: type = adb::Ping; break;
        case I::ResourceTypeWebSocket: type = adb::Websocket; break;
        default: type = adb::Other; break;
        }
        const QString page = info.firstPartyUrl().host().toLower();
        if (allowedSite(page)) return;
        auto e = engine();
        if (!e) return;
        const QUrl url = info.requestUrl();
        if (url.scheme() != QLatin1String("http") && url.scheme() != QLatin1String("https")
            && url.scheme() != QLatin1String("ws") && url.scheme() != QLatin1String("wss")) return;
        const QByteArray u = url.toEncoded(), host = url.host().toLower().toUtf8(), p = page.toUtf8();
        if (e->shouldBlock(std::string_view(u.constData(), u.size()), std::string_view(host.constData(), host.size()),
                           std::string_view(p.constData(), p.size()), type)) {
            info.block(true);
            QMutexLocker l(&m_mutex);
            m_counts[page]++;
        }
    }
private:
    mutable QMutex m_mutex;
    std::shared_ptr<const adb::Engine> m_engine;
    bool m_enabled = true;
    QSet<QString> m_allowed;
    QSet<QString> m_uaHosts;
    QByteArray m_ua;
    QHash<QString, int> m_counts;
};

// Debug access: when switched on in the app, Chromium's DevTools port listens on the phone's loopback only
// (127.0.0.1, reachable from a computer through SSH port forwarding, never from the network) from the next start.
// The switch is a flag file in the app's data folder; its content is the port (default 9223, so apps using
// different ports can be on at once). Off = no file = no port.
static QString debugFlagPath() {
    const QString pkg = qEnvironmentVariable("APP_ID").section('_', 0, 0);
    return QDir::homePath() + "/.local/share/" + (pkg.isEmpty() ? QStringLiteral("fogos-qml6") : pkg) + "/remote-debug";
}
static QString g_debugPort;

// Links handed to an app that is already running (Tarantula, 2026-12-07: the default browser gets links from other
// apps while open). lomiri-app-launch finds the app's session-bus connection by its process and calls
// org.freedesktop.Application.Open(as uris, a{sv}) on an object path made from the app id (Qt 5's UriHandler did
// this; Lomiri.Components for Qt 6 has no UriHandler). QML: Sys.opened(uris).
class AppOpenAdaptor : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Application")
public:
    explicit AppOpenAdaptor(QObject *parent) : QDBusAbstractAdaptor(parent) {}
public Q_SLOTS:
    void Open(const QStringList &uris, const QVariantMap &) { Q_EMIT opened(uris); }
    void Activate(const QVariantMap &) {}
    void ActivateAction(const QString &, const QVariantList &, const QVariantMap &) {}
Q_SIGNALS:
    void opened(const QStringList &uris);
};
// "/" + the id with everything but letters and digits written as _XX (hex). The full APP_ID (pkg_app_version) and
// pkg_app, lower- and upper-case hex: the one lomiri-app-launch uses was
// confirmed with dbus-monitor.
static QStringList appObjectPaths() {
    const QString full = qEnvironmentVariable("APP_ID");
    if (full.isEmpty()) return {};
    QStringList ids{full};
    const QStringList parts = full.split('_');
    if (parts.size() >= 2) ids << parts[0] + "_" + parts[1];
    QStringList out;
    for (const QString &id : ids)
        for (bool upper : {false, true}) {
            QString p("/");
            for (const QChar c : id) {
                if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')) p += c;
                else { QString h = QString("%1").arg(uint(c.unicode()), 2, 16, QChar(u'0')); p += "_" + (upper ? h.toUpper() : h); }
            }
            if (!out.contains(p)) out << p;
        }
    return out;
}

class Sys : public QObject {
    Q_OBJECT
public:
    explicit Sys(QObject *parent) : QObject(parent) {
        auto bus = QDBusConnection::sessionBus();
        bus.connect("", "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "ActionInvoked",
                    this, SLOT(onNotifyAction(uint, QString)));
        bus.connect("", "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "NotificationClosed",
                    this, SLOT(onNotifyClosed(uint, uint)));
        auto *target = new QObject(this);
        auto *adaptor = new AppOpenAdaptor(target);
        connect(adaptor, &AppOpenAdaptor::opened, this, &Sys::opened);
        for (const QString &path : appObjectPaths())
            bus.registerObject(path, target, QDBusConnection::ExportAdaptors);
    }
    ~Sys() override { keepDisplayOn(false); qDeleteAll(m_files); }

    // debug access switch (see main()): wanted from the next start / on in this run (port, or "")
    Q_INVOKABLE bool debugAccess() const { return QFileInfo::exists(debugFlagPath()); }
    Q_INVOKABLE QString debugPortNow() const { return g_debugPort; }
    // port: 9223 for most fogos apps; Tarantula uses 9224 so it can be on alongside them
    Q_INVOKABLE bool setDebugAccess(bool on, int port = 9223) {
        const QString p = debugFlagPath();
        if (!on) return !QFileInfo::exists(p) || QFile::remove(p);
        QDir().mkpath(QFileInfo(p).path());
        QFile f(p);
        return f.open(QIODevice::WriteOnly | QIODevice::Truncate) && f.write(QByteArray::number(port) + "\n") > 0;
    }
    // a small text file (e.g. /sys/class/power_supply/battery/capacity); "" if it can't be read
    Q_INVOKABLE QString readText(const QString &path, int maxBytes = 65536) const {
        QFile f(path);
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.read(maxBytes)) : QString();
    }
    // SQLite for app data (Tarantula: bookmarks, history, downloads): one statement with ? placeholders; rows as
    // maps for a SELECT, [] otherwise (and on errors, which are logged). The database file is created on first use.
    Q_INVOKABLE QVariantList sql(const QString &path, const QString &statement, const QVariantList &args = {}) {
        QSqlDatabase db;
        if (QSqlDatabase::contains(path)) db = QSqlDatabase::database(path);
        else {
            QDir().mkpath(QFileInfo(path).path());
            db = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), path);
            db.setDatabaseName(path);
        }
        if (!db.isOpen() && !db.open()) { qWarning("sql: cannot open %s", qPrintable(path)); return {}; }
        QSqlQuery q(db);
        if (!q.prepare(statement)) { qWarning("sql: %s", qPrintable(q.lastError().text())); return {}; }
        for (const QVariant &a : args) q.addBindValue(a);
        if (!q.exec()) { qWarning("sql: %s", qPrintable(q.lastError().text())); return {}; }
        QVariantList rows;
        while (q.next()) {
            const QSqlRecord r = q.record();
            QVariantMap m;
            for (int i = 0; i < r.count(); i++) m.insert(r.fieldName(i), q.value(i));
            rows << m;
        }
        return rows;
    }
    Q_INVOKABLE void clearCookies(QObject *profile) {
        if (auto *p = qobject_cast<QQuickWebEngineProfile *>(profile)) p->cookieStore()->deleteAllCookies();
    }
    Q_INVOKABLE QVariantMap engineInfo() const {
        return {{"qt", QString::fromLatin1(qVersion())}, {"chromium", QString::fromLatin1(qWebEngineChromiumVersion())},
                {"webengine", QString::fromLatin1(qWebEngineVersion())}};
    }
    Q_INVOKABLE QString home() const { return QDir::homePath(); }
    Q_INVOKABLE QString env(const QString &name) const { return qEnvironmentVariable(name.toUtf8().constData()); }
    Q_INVOKABLE bool mkpath(const QString &p) const { return QDir().mkpath(p); }
    Q_INVOKABLE bool exists(const QString &p) const { return QFileInfo::exists(p); }
    Q_INVOKABLE bool remove(const QString &p) { closeFile(p); return QFile::remove(p); }
    Q_INVOKABLE bool rename(const QString &from, const QString &to) {
        closeFile(from);
        QFile::remove(to);
        return QFile::rename(from, to);
    }
    // append base64 data; the file stays open until closeFile()
    Q_INVOKABLE bool appendBase64(const QString &p, const QString &data) {
        QFile *f = m_files.value(p);
        if (!f) {
            f = new QFile(p);
            if (!f->open(QIODevice::WriteOnly | QIODevice::Append)) { delete f; return false; }
            m_files.insert(p, f);
        }
        const QByteArray b = QByteArray::fromBase64(data.toLatin1());
        return f->write(b) == b.size();
    }
    Q_INVOKABLE void closeFile(const QString &p) { delete m_files.take(p); }
    Q_INVOKABLE qint64 size(const QString &p) const { return QFileInfo(p).size(); }
    // [{name, path, size, mtime (ms)}], newest first
    Q_INVOKABLE QVariantList list(const QString &dir, const QStringList &filters) const {
        QVariantList out;
        const auto infos = QDir(dir).entryInfoList(filters, QDir::Files, QDir::Time);
        for (const QFileInfo &i : infos)
            out << QVariantMap{{"name", i.fileName()}, {"path", i.absoluteFilePath()}, {"size", i.size()},
                               {"mtime", i.lastModified().toMSecsSinceEpoch()}};
        return out;
    }
    // true when the app runs under an AppArmor profile (a confined click): only its own folders are writable
    Q_INVOKABLE bool confined() const {
        QFile f(QStringLiteral("/proc/self/attr/current"));
        if (!f.open(QIODevice::ReadOnly)) return false;
        const QByteArray label = f.readAll().trimmed();
        return !label.isEmpty() && label != "unconfined";
    }
#ifndef FOGOS_PUBLIC
    // run a program; callback(exitCode, stdout, stderr). Left out of public builds (FOGOS_PUBLIC).
    Q_INVOKABLE void run(const QString &program, const QStringList &args, QJSValue callback = QJSValue()) {
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [p, callback](int code, QProcess::ExitStatus) mutable {
            if (callback.isCallable())
                callback.call({code, QString::fromUtf8(p->readAllStandardOutput()),
                               QString::fromUtf8(p->readAllStandardError())});
            p->deleteLater();
        });
        p->start(program, args);
    }
#endif
    // keep the display on (com.canonical.Unity.Screen); the request also ends when this process exits
    // One frame of an item (and its children only: overlays beside it stay out), scaled to `width` px wide,
    // as base64 JPEG: callback(data), or callback("") on failure. Used for full-app recording.
    Q_INVOKABLE void grabJpeg(QQuickItem *item, int width, int quality, QJSValue callback) {
        if (!item || item->width() <= 0) { if (callback.isCallable()) callback.call({QString()}); return; }
        const QSize size(width, qRound(item->height() * width / item->width()) & ~1);
        QSharedPointer<QQuickItemGrabResult> res = item->grabToImage(size);
        if (!res) { if (callback.isCallable()) callback.call({QString()}); return; }
        connect(res.data(), &QQuickItemGrabResult::ready, this, [this, res, quality, callback]() mutable {
            // JPEG + base64 off the GUI thread, so the next grab (and the UI) don't wait for it
            QImage img = res->image();
            QThreadPool::globalInstance()->start([this, img, quality, callback]() mutable {
                QByteArray jpg;
                QBuffer buf(&jpg);
                buf.open(QIODevice::WriteOnly);
                img.convertToFormat(QImage::Format_RGB888).save(&buf, "JPEG", quality);
                const QString data = QString::fromLatin1(jpg.toBase64());
                QMetaObject::invokeMethod(this, [callback, data]() mutable {
                    if (callback.isCallable()) callback.call({data});
                }, Qt::QueuedConnection);
            });
        });
    }
    // Original-quality recording of a live stream URL into an MP4 (see Relay). Returns an id (> 0) or -1;
    // onDone(ok, error) when it ends: relayStop(id), the stream ending, or an error.
    Q_INVOKABLE int relayStart(const QString &url, const QString &path, QJSValue onDone) {
        if (!url.startsWith("rtmp://") && !url.startsWith("rtmps://")) return -1;
        auto *r = new Relay(url, path, this);
        QString err;
        if (!r->start(&err)) { qWarning("relay: %s", qPrintable(err)); delete r; return -1; }
        const int id = ++m_relayId;
        m_relays.insert(id, r);
        connect(r, &Relay::finished, this, [this, id, onDone](bool ok, const QString &error) mutable {
            if (Relay *x = m_relays.take(id)) x->deleteLater();
            if (onDone.isCallable()) onDone.call({ok, error});
        });
        return id;
    }
    // Turns on TrackerBlocker for a WebEngineProfile
    Q_INVOKABLE void blockTrackers(QObject *profile) {
        if (auto *p = qobject_cast<QQuickWebEngineProfile *>(profile)) {
            if (!m_blocker) m_blocker = new TrackerBlocker(this);
            p->setUrlRequestInterceptor(m_blocker);
        }
    }
    Q_INVOKABLE void relayStop(int id) { if (Relay *r = m_relays.value(id)) r->stop(); }

    // ad blocking (AdBlocker above): attach to each profile, load lists (parsed on a worker thread;
    // onDone(networkRules, cosmeticRules) when they are in use), switch on / off, sites it is off for
    Q_INVOKABLE void adblockAttach(QObject *profile) {
        if (auto *p = qobject_cast<QQuickWebEngineProfile *>(profile)) {
            if (!m_adblock) m_adblock = new AdBlocker(this);
            p->setUrlRequestInterceptor(m_adblock);
        }
    }
    Q_INVOKABLE void adblockLoad(const QStringList &files, QJSValue onDone = QJSValue()) {
        if (!m_adblock) m_adblock = new AdBlocker(this);
        QThreadPool::globalInstance()->start([this, files, onDone]() mutable {
            auto e = std::make_shared<adb::Engine>();
            for (const QString &f : files) {
                QFile file(f);
                if (!file.open(QIODevice::ReadOnly)) continue;
                const QByteArray text = file.readAll();
                e->add(std::string_view(text.constData(), text.size()));
            }
            e->finish();
            const int rules = int(e->ruleCount()), cosmetic = int(e->cosmeticCount());
            QMetaObject::invokeMethod(this, [this, e, rules, cosmetic, onDone]() mutable {
                m_adblock->setEngine(e);
                if (onDone.isCallable()) onDone.call({rules, cosmetic});
            }, Qt::QueuedConnection);
        });
    }
    Q_INVOKABLE void adblockSetEnabled(bool on) { if (m_adblock) m_adblock->setEnabled(on); }
    Q_INVOKABLE void adblockSetAllowed(const QStringList &hosts) { if (m_adblock) m_adblock->setAllowed(hosts); }
    // per-site user agent (AdBlocker::setUaOverride; works with ad blocking off too, the interceptor stays attached)
    Q_INVOKABLE void setUaOverride(const QStringList &hosts, const QString &ua) {
        if (!m_adblock) m_adblock = new AdBlocker(this);
        m_adblock->setUaOverride(hosts, ua);
    }
    // the stylesheet hiding ad boxes on pages of this host ("" when off there)
    Q_INVOKABLE QString adblockCss(const QString &host) const {
        if (!m_adblock || m_adblock->allowedSite(host)) return QString();
        auto e = m_adblock->engine();
        if (!e) return QString();
        const QByteArray h = host.toLower().toUtf8();
        return QString::fromStdString(e->css(std::string_view(h.constData(), h.size())));
    }
    Q_INVOKABLE int adblockCount(const QString &pageHost) const { return m_adblock ? m_adblock->count(pageHost) : 0; }
    Q_INVOKABLE void adblockReset(const QString &pageHost) { if (m_adblock) m_adblock->reset(pageHost); }

    // download url to path (written whole or not at all); onDone(ok, error)
    Q_INVOKABLE void fetch(const QString &url, const QString &path, QJSValue onDone = QJSValue()) {
        if (!m_net) m_net = new QNetworkAccessManager(this);
        QNetworkRequest req{QUrl(url)};
        req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
        req.setTransferTimeout(60000);
        QNetworkReply *reply = m_net->get(req);
        connect(reply, &QNetworkReply::finished, this, [reply, path, onDone]() mutable {
            reply->deleteLater();
            QString err;
            if (reply->error() != QNetworkReply::NoError) err = reply->errorString();
            else {
                QDir().mkpath(QFileInfo(path).path());
                QSaveFile f(path);
                if (!f.open(QIODevice::WriteOnly) || f.write(reply->readAll()) < 0 || !f.commit()) err = "could not write " + path;
            }
            if (onDone.isCallable()) onDone.call({err.isEmpty(), err});
        });
    }
    Q_INVOKABLE bool keepDisplayOn(bool on) {
        QDBusInterface scr("com.canonical.Unity.Screen", "/com/canonical/Unity/Screen", "com.canonical.Unity.Screen",
                           QDBusConnection::systemBus());
        if (on && m_cookie < 0) {
            QDBusReply<int> r = scr.call("keepDisplayOn");
            if (!r.isValid()) { qWarning("keepDisplayOn: %s", qPrintable(r.error().message())); return false; }
            m_cookie = r.value();
        } else if (!on && m_cookie >= 0) {
            scr.call("removeDisplayOnRequest", m_cookie);
            m_cookie = -1;
        }
        return true;
    }

    // Lomiri notifications (org.freedesktop.Notifications). actions: [key, label, ...]; with actions a tap invokes the
    // first one (notificationAction signal). Hints are strings, e.g. "x-lomiri-snap-decisions": "true" (call-style,
    // keeps the screen on), "sound-file": path. Returns the id (0 on failure); replaces = id to update in place.
    Q_INVOKABLE uint notify(const QString &summary, const QString &body, const QString &icon, const QStringList &actions,
                            const QVariantMap &hints, int timeoutMs = -1, uint replaces = 0) {
        QDBusInterface n("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                         "org.freedesktop.Notifications", QDBusConnection::sessionBus());
        QVariantMap h;
        for (auto it = hints.cbegin(); it != hints.cend(); ++it) h.insert(it.key(), it.value().toString());
        QDBusReply<uint> r = n.call("Notify", QCoreApplication::applicationName(), replaces, icon, summary, body,
                                    actions, h, timeoutMs);
        if (!r.isValid()) { qWarning("notify: %s", qPrintable(r.error().message())); return 0; }
        return r.value();
    }
    Q_INVOKABLE void closeNotification(uint id) {
        if (!id) return;
        QDBusInterface n("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                         "org.freedesktop.Notifications", QDBusConnection::sessionBus());
        n.call("CloseNotification", id);
    }
    Q_INVOKABLE void vibrate(int ms) {
        QDBusInterface v("com.lomiri.hfd", "/com/lomiri/hfd", "com.lomiri.hfd.Vibrator", QDBusConnection::systemBus());
        v.call(QDBus::NoBlock, "vibrate", ms);
    }
    // System Settings → Sound (AccountsService): SilentMode, OtherVibrate, IncomingCallVibrate, ...
    Q_INVOKABLE QVariant soundSetting(const QString &name) const {
        QDBusInterface p("org.freedesktop.Accounts", QStringLiteral("/org/freedesktop/Accounts/User%1").arg(getuid()),
                         "org.freedesktop.DBus.Properties", QDBusConnection::systemBus());
        QDBusReply<QDBusVariant> r = p.call("Get", "com.lomiri.touch.AccountsService.Sound", name);
        return r.isValid() ? r.value().variant() : QVariant();
    }
    // brings an app to the front (appid://pkg/app/current-user-version, or any URL)
    Q_INVOKABLE void dispatchUrl(const QString &url) {
        QDBusInterface d("com.lomiri.URLDispatcher", "/com/lomiri/URLDispatcher", "com.lomiri.URLDispatcher",
                         QDBusConnection::sessionBus());
        d.call(QDBus::NoBlock, "DispatchURL", url, QString());
    }

Q_SIGNALS:
    void opened(const QStringList &uris);          // links sent to the running app (AppOpenAdaptor)
    void notificationAction(uint id, const QString &action);
    void notificationClosed(uint id, uint reason);

private Q_SLOTS:
    void onNotifyAction(uint id, const QString &action) { Q_EMIT notificationAction(id, action); }
    void onNotifyClosed(uint id, uint reason) { Q_EMIT notificationClosed(id, reason); }

private:
    QHash<int, Relay *> m_relays;
    TrackerBlocker *m_blocker = nullptr;
    AdBlocker *m_adblock = nullptr;
    QNetworkAccessManager *m_net = nullptr;
    int m_relayId = 0;
    QHash<QString, QFile *> m_files;
    int m_cookie = -1;
};

int main(int argc, char **argv) {
    gst_init(&argc, &argv);
    QCoreApplication::setAttribute(Qt::AA_ShareOpenGLContexts);
    {
        QFile flag(debugFlagPath());
        if (flag.open(QIODevice::ReadOnly)) {
            bool ok = false;
            const int port = QString::fromUtf8(flag.readAll()).trimmed().toInt(&ok);
            g_debugPort = QString::number(ok && port > 1024 && port < 65536 ? port : 9223);
            qputenv("QTWEBENGINE_REMOTE_DEBUGGING", ("127.0.0.1:" + g_debugPort).toUtf8());
            qInfo("debug access on: DevTools on 127.0.0.1:%s", qPrintable(g_debugPort));
        }
    }
    QtWebEngineQuick::initialize();
    QGuiApplication app(argc, argv);
    QString file = QStringLiteral("qml/Main.qml");
    for (int i = 1; i < argc; i++)
        if (QString::fromLocal8Bit(argv[i]).endsWith(".qml")) { file = QString::fromLocal8Bit(argv[i]); break; }

    QQuickView view;
    view.setResizeMode(QQuickView::SizeRootObjectToView);
    view.setColor(Qt::black);
    view.engine()->rootContext()->setContextProperty("Sys", new Sys(&app));
    QObject::connect(view.engine(), &QQmlEngine::quit, &app, &QCoreApplication::quit);
    view.setSource(QUrl::fromLocalFile(QFileInfo(file).absoluteFilePath()));
    if (view.status() == QQuickView::Error) return 1;
    view.show();
    return app.exec();
}

#include "main.moc"
