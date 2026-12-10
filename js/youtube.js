// Tarantula: YouTube ad blocking.
// Network lists can't do it: YouTube serves ads from the same hosts as the videos and schedules them in the player
// data. So, like uBlock Origin's scriptlets, in the page itself (main world, before YouTube's own scripts):
//  1. strip the ad schedule (adPlacements, adSlots, playerAds, ...) from the player data: the inline
//     ytInitialPlayerResponse, and the /youtubei/v1/player|next|browse|search answers (fetch and XHR, JSON.parse);
//  2. a safety net: if an ad still plays (the player gets "ad-showing"), mute it, jump to its end and press Skip;
//  3. hide promoted items in feeds, search and the watch page.
// Injected by Main.qml only on youtube.com pages while ad blocking is on there.
(function () {
    "use strict";
    if (window.__tarantulaYt) return;
    window.__tarantulaYt = true;
    var AD_KEYS = ["adPlacements", "adSlots", "playerAds", "adBreakHeartbeatParams", "adParams"];
    var stripped = 0;

    function strip(o, depth) {
        if (!o || typeof o !== "object" || depth > 4) return o;
        for (var i = 0; i < AD_KEYS.length; i++) {
            if (Object.prototype.hasOwnProperty.call(o, AD_KEYS[i])) { delete o[AD_KEYS[i]]; stripped++ }
        }
        // the player answer nests the player response in some calls
        if (o.playerResponse) strip(o.playerResponse, depth + 1);
        if (Array.isArray(o)) for (var j = 0; j < o.length && j < 8; j++) strip(o[j], depth + 1);
        return o;
    }
    // the inline player data (set by YouTube's page script before the player starts)
    ["ytInitialPlayerResponse", "playerResponse"].forEach(function (name) {
        var value;
        try {
            Object.defineProperty(window, name, {
                configurable: true,
                get: function () { return value },
                set: function (v) { value = strip(v, 0) }
            });
        } catch (e) {}
    });
    // every JSON YouTube parses (cheap: only objects that carry one of the keys change)
    var parse = JSON.parse;
    JSON.parse = function () {
        var r = parse.apply(this, arguments);
        try { if (r && typeof r === "object") strip(r, 0) } catch (e) {}
        return r;
    };
    // fetch: the /youtubei/v1/ answers, rewritten without the ad keys
    var API = /\/youtubei\/v1\/(player|next|browse|search|reel)/;
    var fetch0 = window.fetch;
    if (fetch0) window.fetch = function (input, init) {
        var url = typeof input === "string" ? input : (input && input.url) || "";
        var p = fetch0.apply(this, arguments);
        if (!API.test(url)) return p;
        return p.then(function (res) {
            return res.clone().text().then(function (t) {
                if (!/"(adPlacements|adSlots|playerAds)"/.test(t)) return res;
                var body;
                try { body = JSON.stringify(strip(parse(t), 0)) } catch (e) { return res }
                return new Response(body, { status: res.status, statusText: res.statusText, headers: res.headers });
            }, function () { return res });
        });
    };
    // XHR: the mobile site uses it for some of the same calls
    var open0 = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (m, url) {
        this.__tYt = API.test(String(url));
        return open0.apply(this, arguments);
    };
    function xhrGetter(prop) {
        var d = Object.getOwnPropertyDescriptor(XMLHttpRequest.prototype, prop);
        if (!d || !d.get) return;
        Object.defineProperty(XMLHttpRequest.prototype, prop, {
            configurable: true,
            get: function () {
                var v = d.get.call(this);
                if (!this.__tYt || this.readyState !== 4) return v;
                try {
                    if (prop === "response" && v && typeof v === "object") return strip(v, 0);
                    if (typeof v === "string" && /"(adPlacements|adSlots|playerAds)"/.test(v))
                        return JSON.stringify(strip(parse(v), 0));
                } catch (e) {}
                return v;
            }
        });
    }
    xhrGetter("responseText");
    xhrGetter("response");

    // the safety net: an ad that still plays is muted, run to its end and skipped
    var wasMuted = null;
    function tick() {
        var player = document.querySelector(".html5-video-player");
        var video = document.querySelector("video");
        var ad = player && player.classList.contains("ad-showing");
        if (ad && video) {
            if (wasMuted === null) wasMuted = video.muted;
            video.muted = true;
            if (isFinite(video.duration) && video.duration > 0 && video.currentTime < video.duration - 0.2)
                video.currentTime = video.duration - 0.1;
            var skip = document.querySelector(".ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button, " +
                                              "button[class*='skip-ad'], .ytm-skip-ad-button, [class*='skip-button']");
            if (skip) skip.click();
        } else if (wasMuted !== null && video) {
            video.muted = wasMuted;
            wasMuted = null;
        }
    }
    setInterval(tick, 300);

    // promoted items, ad cards and the "ad blockers violate" style overlays YouTube may show
    var css = [
        "ytd-ad-slot-renderer", "ytm-ad-slot-renderer", "ytd-in-feed-ad-layout-renderer", "ytd-promoted-sparkles-web-renderer",
        "ytm-promoted-sparkles-web-renderer", "ytd-promoted-video-renderer", "ytm-promoted-video-renderer",
        "ytd-display-ad-renderer", "ytm-companion-ad-renderer", "ytd-companion-slot-renderer", "ytd-player-legacy-desktop-watch-ads-renderer",
        "ytd-banner-promo-renderer", "ytm-banner-promo-renderer", "#masthead-ad", "ytd-statement-banner-renderer",
        "ytm-promoted-sparkles-text-search-renderer", "ytd-search-pyv-renderer", "ytm-item-section-renderer:has(> lazy-list > ad-slot-renderer)",
        "ad-slot-renderer", "ytm-companion-slot", ".ytp-ad-overlay-container", ".ytp-ad-message-container",
        "ytd-merch-shelf-renderer", "ytm-merch-shelf-renderer", "ytd-engagement-panel-section-list-renderer[target-id='engagement-panel-ads']"
    ].join(",") + "{display:none!important}";
    function addStyle() {
        var root = document.head || document.documentElement;
        if (!root) return false;
        var s = document.createElement("style");
        s.id = "tarantula-yt";
        s.textContent = css;
        root.appendChild(s);
        return true;
    }
    if (!addStyle()) {
        var mo = new MutationObserver(function () { if (addStyle()) mo.disconnect() });
        mo.observe(document, { childList: true, subtree: true });
    }
    window.__tarantulaYtCount = function () { return stripped };
})();
