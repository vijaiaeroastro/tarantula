// Tests runner/qml6/adblock.h against the real lists, on a computer:
//   g++ -O2 -std=c++17 adblock-test.cpp -o /tmp/adbt && /tmp/adbt easylist.txt easyprivacy.txt
#include "adblock.h"
#include <chrono>
#include <cstdio>
#include <fstream>
#include <sstream>

struct Case { const char *url, *page; adb::Type type; bool block; };
static std::string hostOf(const std::string &u) {
    size_t a = u.find("://"); a = a == std::string::npos ? 0 : a + 3;
    size_t b = u.find_first_of("/?#:", a);
    return adb::lower(u.substr(a, b == std::string::npos ? std::string::npos : b - a));
}
int main(int argc, char **argv) {
    adb::Engine e;
    auto t0 = std::chrono::steady_clock::now();
    for (int i = 1; i < argc; i++) { std::ifstream f(argv[i]); std::stringstream s; s << f.rdbuf(); e.add(s.str()); }
    e.finish();
    auto t1 = std::chrono::steady_clock::now();
    printf("parsed in %lld ms: %zu network rules, %zu cosmetic\n",
           (long long)std::chrono::duration_cast<std::chrono::milliseconds>(t1 - t0).count(), e.ruleCount(), e.cosmeticCount());
    const Case cases[] = {
        {"https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js", "www.theguardian.com", adb::Script, true},
        {"https://www.google-analytics.com/analytics.js", "www.bbc.com", adb::Script, true},
        {"https://securepubads.g.doubleclick.net/tag/js/gpt.js", "edition.cnn.com", adb::Script, true},
        {"https://c.amazon-adsystem.com/aax2/apstag.js", "www.nytimes.com", adb::Script, true},
        {"https://connect.facebook.net/en_US/fbevents.js", "www.example.com", adb::Script, true},
        {"https://www.googletagmanager.com/gtm.js?id=GTM-XXXX", "www.example.com", adb::Script, true},
        {"https://cdn.taboola.com/libtrc/site/loader.js", "www.independent.co.uk", adb::Script, true},
        {"https://example.com/ads/banners/top728.gif", "example.com", adb::Image, true},
        {"https://ib.adnxs.com/ut/v3/prebid", "www.example.com", adb::Xhr, true},
        // must stay
        {"https://www.wikipedia.org/static/images/project-logos/enwiki.png", "www.wikipedia.org", adb::Image, false},
        {"https://upload.wikimedia.org/wikipedia/commons/a/a9/Example.jpg", "en.wikipedia.org", adb::Image, false},
        {"https://www.google.com/recaptcha/api.js", "www.example.com", adb::Script, false},
        {"https://ajax.googleapis.com/ajax/libs/jquery/3.6.0/jquery.min.js", "www.example.com", adb::Script, false},
        {"https://cdnjs.cloudflare.com/ajax/libs/react/18.2.0/umd/react.production.min.js", "www.example.com", adb::Script, false},
        {"https://i.ytimg.com/vi/abc/hqdefault.jpg", "www.youtube.com", adb::Image, false},
        {"https://www.redditstatic.com/shreddit/en-US/shell.js", "www.reddit.com", adb::Script, false},
        {"https://github.githubassets.com/assets/app.js", "github.com", adb::Script, false},
        {"https://fonts.gstatic.com/s/roboto/v30/font.woff2", "www.example.com", adb::Font, false},
        {"https://www.headlines.com/news/2026/12/07/the-road-ahead.html", "www.headlines.com", adb::Subdoc, false},
        {"https://shop.example.com/download/badge.png", "shop.example.com", adb::Image, false},
    };
    int bad = 0;
    for (const auto &c : cases) {
        bool b = e.shouldBlock(c.url, hostOf(c.url), c.page, c.type);
        printf("%s %-5s %s\n", b == c.block ? "ok  " : "FAIL", b ? "block" : "allow", c.url);
        bad += b != c.block;
    }
    // speed: every case 20000 times
    auto t2 = std::chrono::steady_clock::now();
    int n = 0;
    for (int k = 0; k < 20000; k++) for (const auto &c : cases) { n += e.shouldBlock(c.url, hostOf(c.url), c.page, c.type); }
    auto t3 = std::chrono::steady_clock::now();
    double us = std::chrono::duration_cast<std::chrono::microseconds>(t3 - t2).count() / double(20000 * (sizeof cases / sizeof *cases));
    printf("%.2f us per request (%d)\n", us, n);
    for (const char *h : {"www.theguardian.com", "www.reddit.com", "example.com"})
        printf("css %s: %zu bytes\n", h, e.css(h).size());
    return bad ? 1 : 0;
}
