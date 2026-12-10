// Ad blocking for Tarantula: an EasyList / EasyPrivacy matcher in plain C++ (no Qt, so it can
// be tested on a computer: runner/qml6/adblock-test.cpp). Supports the part of the filter syntax that does nearly all
// the work in those lists:
//   network rules  ||host^  ||host/path*  |https://...  plain patterns with * and ^,  @@ exceptions,
//                  $third-party / $~third-party, $domain=a.com|~b.com, resource types ($script, $image, ...),
//                  $important, @@...$document (whole site allowed), @@...$generichide / $elemhide
//   cosmetic       ##selector (all sites), a.com,b.com##selector (those sites), a.com#@#selector (not there)
// Rules with anything else ($popup, $csp, $redirect, $removeparam, regex rules, scriptlets, :-abp-... selectors) are
// skipped: never applied half-understood.
// Lookup: pure host rules in a hash map (walking the request host's parent domains); other rules indexed by one
// "safe" token (a run of letters / digits the URL must contain as a whole token), so a request only tests the few
// rules that share a token with it.
#pragma once
#include <algorithm>
#include <cstdint>
#include <memory>
#include <string>
#include <string_view>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace adb {

enum Type : uint16_t {
    Script = 1, Image = 2, Stylesheet = 4, Xhr = 8, Subdoc = 16, Media = 32, Font = 64, Ping = 128,
    Websocket = 256, Object = 512, Other = 1024, AnyType = 2047
};

struct Rule {
    std::string host;                    // ||host anchored rules: the host part
    std::string pattern;                 // the rest (lowercase), with * and ^
    uint16_t types = AnyType;
    int8_t party = 0;                    // 1 = third-party only, -1 = first-party only
    bool startAnchor = false, endAnchor = false, important = false;
    std::vector<std::string> domains, notDomains;
};

inline bool isTokenChar(char c) { return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || (c >= 'A' && c <= 'Z'); }
inline bool isSeparator(char c) {        // ABP's ^: anything but a letter, a digit or _ - . %
    return !(isTokenChar(c) || c == '_' || c == '-' || c == '.' || c == '%');
}
inline std::string lower(std::string_view s) {
    std::string o(s);
    for (char &c : o) if (c >= 'A' && c <= 'Z') c = char(c - 'A' + 'a');
    return o;
}
// host is d or a subdomain of d
inline bool onDomain(std::string_view host, std::string_view d) {
    if (host.size() == d.size()) return host == d;
    return host.size() > d.size() && host.substr(host.size() - d.size()) == d && host[host.size() - d.size() - 1] == '.';
}
// registrable domain, roughly (example.co.uk, not co.uk): enough to tell first- from third-party
inline std::string_view site(std::string_view host) {
    static const std::unordered_set<std::string_view> second = {
        "co.uk", "org.uk", "ac.uk", "gov.uk", "com.au", "net.au", "org.au", "co.in", "net.in", "org.in", "co.jp",
        "ne.jp", "or.jp", "com.br", "com.cn", "com.mx", "co.nz", "co.za", "com.tr", "com.sg", "com.hk", "co.kr",
        "com.tw", "com.ar", "com.my", "co.id", "com.ph", "com.vn", "co.at", "or.at", "github.io", "blogspot.com",
        "appspot.com", "herokuapp.com", "netlify.app", "vercel.app", "pages.dev", "web.app", "firebaseapp.com"};
    size_t last = host.rfind('.');
    if (last == std::string_view::npos || last == 0) return host;
    size_t prev = host.rfind('.', last - 1);
    if (prev == std::string_view::npos) return host;
    if (second.count(host.substr(prev + 1))) {
        size_t third = prev == 0 ? std::string_view::npos : host.rfind('.', prev - 1);
        return third == std::string_view::npos ? host : host.substr(third + 1);
    }
    return host.substr(prev + 1);
}

// pattern (with * and ^) against url from position u; pattern must match there. Returns true if it does; an end
// anchor makes it match only up to the end of the url.
inline bool matchHere(std::string_view p, size_t pi, std::string_view u, size_t ui, bool endAnchor) {
    while (pi < p.size()) {
        char c = p[pi];
        if (c == '*') {
            while (pi < p.size() && p[pi] == '*') pi++;
            if (pi == p.size()) return true;
            for (size_t k = ui; k <= u.size(); k++)
                if (matchHere(p, pi, u, k, endAnchor)) return true;
            return false;
        }
        if (c == '^') {
            if (ui == u.size()) { pi++; continue; }        // ^ also matches the end
            if (!isSeparator(u[ui])) return false;
            pi++; ui++; continue;
        }
        if (ui >= u.size() || u[ui] != c) return false;
        pi++; ui++;
    }
    return !endAnchor || ui == u.size();
}

class Engine {
public:
    // one filter list's text; call for each list, then finish()
    void add(std::string_view text) {
        size_t pos = 0;
        while (pos < text.size()) {
            size_t nl = text.find('\n', pos);
            if (nl == std::string_view::npos) nl = text.size();
            std::string_view line = text.substr(pos, nl - pos);
            while (!line.empty() && (line.back() == '\r' || line.back() == ' ' || line.back() == '\t')) line.remove_suffix(1);
            while (!line.empty() && (line.front() == ' ' || line.front() == '\t')) line.remove_prefix(1);
            addLine(line);
            pos = nl + 1;
        }
    }
    void finish() {
        genericCss_ = cssFor(generic_, nullptr);
        rules_ = block_.rules.size() + allow_.rules.size() + hostBlock_.size();
    }
    size_t ruleCount() const { return rules_; }
    size_t cosmeticCount() const { return generic_.size() + specificCount_; }

    // url: the full request URL; host: its host (lowercase); page: the page's host (first party, lowercase)
    bool shouldBlock(std::string_view url, std::string_view host, std::string_view page, Type type) const {
        if (!page.empty() && pageAllowed(page)) return false;
        const std::string u = lower(url);
        const bool third = !page.empty() && site(host) != site(page);
        bool important = false;
        bool hit = false;
        // pure host rules
        for (std::string_view h = host;;) {
            auto it = hostBlock_.find(std::string(h));
            if (it != hostBlock_.end()) {
                for (int i : it->second) {
                    const Rule &r = hostRules_[i];
                    if (applies(r, page, third, type)) { hit = true; important |= r.important; }
                }
            }
            size_t dot = h.find('.');
            if (dot == std::string_view::npos) break;
            h.remove_prefix(dot + 1);
        }
        if (!hit || !important) {
            if (!hit) hit = block_.match(u, host, page, third, type, &important);
            if (!hit) return false;
            if (important) return true;
            return !allow_.match(u, host, page, third, type, nullptr);
        }
        return true;
    }

    // the stylesheet that hides ad boxes on a page of this host ("" = none)
    std::string css(std::string_view host) const {
        if (pageAllowed(host)) return "";
        std::string out;
        bool genericOff = false;
        for (std::string_view h = host;;) {
            if (noGeneric_.count(std::string(h))) genericOff = true;
            size_t dot = h.find('.');
            if (dot == std::string_view::npos) break;
            h.remove_prefix(dot + 1);
        }
        std::unordered_set<std::string> except;
        std::vector<std::string> mine;
        for (std::string_view h = host;;) {
            auto e = cosmeticExcept_.find(std::string(h));
            if (e != cosmeticExcept_.end()) except.insert(e->second.begin(), e->second.end());
            auto s = specific_.find(std::string(h));
            if (s != specific_.end()) mine.insert(mine.end(), s->second.begin(), s->second.end());
            size_t dot = h.find('.');
            if (dot == std::string_view::npos) break;
            h.remove_prefix(dot + 1);
        }
        if (!genericOff) out = except.empty() ? genericCss_ : cssFor(generic_, &except);
        out += cssFor(mine, &except);
        return out;
    }

private:
    struct Index {
        std::vector<Rule> rules;
        std::unordered_map<std::string, std::vector<int>> byHost;   // ||host/... rules, by their host
        std::unordered_map<std::string, std::vector<int>> byToken;  // other rules, by a token
        std::vector<int> rest;                                      // no usable token
        void put(Rule &&r) {
            int i = int(rules.size());
            if (!r.host.empty()) byHost[r.host].push_back(i);
            else {
                std::string t = bestToken(r);
                if (t.empty()) rest.push_back(i); else byToken[t].push_back(i);
            }
            rules.push_back(std::move(r));
        }
        bool test(const Rule &r, std::string_view u, std::string_view host, std::string_view page, bool third, Type type) const {
            if (!applies(r, page, third, type)) return false;
            if (!r.host.empty()) {
                if (!onDomain(host, r.host)) return false;
                // the pattern continues right after the host in the url
                size_t at = u.find("://");
                at = at == std::string_view::npos ? 0 : at + 3;
                size_t hostEnd = at + host.size();
                if (u.substr(at, host.size()) != host) {   // userinfo or odd urls: search for it
                    size_t f = u.find(host);
                    if (f == std::string_view::npos) return false;
                    hostEnd = f + host.size();
                }
                return matchHere(r.pattern, 0, u, hostEnd, r.endAnchor);
            }
            if (r.startAnchor) return matchHere(r.pattern, 0, u, 0, r.endAnchor);
            if (r.pattern.empty()) return true;
            const char first = r.pattern[0];
            for (size_t k = 0; k < u.size(); k++) {
                if (first != '*' && first != '^' && u[k] != first) continue;
                if (matchHere(r.pattern, 0, u, k, r.endAnchor)) return true;
            }
            return false;
        }
        bool match(std::string_view u, std::string_view host, std::string_view page, bool third, Type type, bool *important) const {
            bool hit = false;
            auto consider = [&](int i) {
                const Rule &r = rules[i];
                if (hit && !(important && r.important && !*important)) return;
                if (test(r, u, host, page, third, type)) { hit = true; if (important && r.important) *important = true; }
            };
            for (std::string_view h = host;;) {
                auto it = byHost.find(std::string(h));
                if (it != byHost.end()) for (int i : it->second) consider(i);
                size_t dot = h.find('.');
                if (dot == std::string_view::npos) break;
                h.remove_prefix(dot + 1);
            }
            size_t k = 0;
            while (k < u.size()) {
                while (k < u.size() && !isTokenChar(u[k])) k++;
                size_t s = k;
                while (k < u.size() && isTokenChar(u[k])) k++;
                if (k - s >= 3) {
                    auto it = byToken.find(std::string(u.substr(s, k - s)));
                    if (it != byToken.end()) for (int i : it->second) consider(i);
                }
            }
            for (int i : rest) consider(i);
            return hit;
        }
        // a token the url must contain whole: letters/digits bounded by separators (not *, which could glue on)
        static std::string bestToken(const Rule &r) {
            const std::string &p = r.pattern;
            std::string best;
            size_t k = 0;
            while (k < p.size()) {
                while (k < p.size() && !isTokenChar(p[k])) k++;
                size_t s = k;
                while (k < p.size() && isTokenChar(p[k])) k++;
                if (k - s < 3) continue;
                bool leftOk = s == 0 ? r.startAnchor : p[s - 1] != '*';
                bool rightOk = k == p.size() ? r.endAnchor : p[k] != '*';
                if (leftOk && rightOk && k - s > best.size()) best = p.substr(s, k - s);
            }
            return best;
        }
    };

    static bool applies(const Rule &r, std::string_view page, bool third, Type type) {
        if (!(r.types & type)) return false;
        if (r.party == 1 && !third) return false;
        if (r.party == -1 && third) return false;
        if (!r.notDomains.empty() || !r.domains.empty()) {
            if (page.empty()) return r.domains.empty();
            for (const auto &d : r.notDomains) if (onDomain(page, d)) return false;
            if (!r.domains.empty()) {
                bool any = false;
                for (const auto &d : r.domains) if (onDomain(page, d)) { any = true; break; }
                if (!any) return false;
            }
        }
        return true;
    }

    bool pageAllowed(std::string_view page) const {
        for (std::string_view h = page;;) {
            if (allowPage_.count(std::string(h))) return true;
            size_t dot = h.find('.');
            if (dot == std::string_view::npos) return false;
            h.remove_prefix(dot + 1);
        }
    }

    static bool cssUsable(std::string_view s) {
        static const char *bad[] = {":-abp-", ":has-text", ":contains(", ":xpath(", ":upward(", ":remove(", ":style(",
                                    ":matches-css", ":min-text-length", ":watch-attr", ":if(", ":if-not(",
                                    ":nth-ancestor", ":matches-path", ":others(", ":matches-attr", ":matches-prop"};
        for (const char *b : bad) if (s.find(b) != std::string_view::npos) return false;
        return !s.empty() && s.find('{') == std::string_view::npos && s.find('}') == std::string_view::npos;
    }
    // batches of 40 selectors (one bad selector only loses its batch)
    static std::string cssFor(const std::vector<std::string> &sels, const std::unordered_set<std::string> *except) {
        std::string out;
        int n = 0;
        for (const auto &s : sels) {
            if (except && except->count(s)) continue;
            out += n ? "," : "";
            out += s;
            if (++n == 40) { out += "{display:none!important}\n"; n = 0; }
        }
        if (n) out += "{display:none!important}\n";
        return out;
    }

    void addLine(std::string_view l) {
        if (l.empty() || l[0] == '!' || l[0] == '[') return;
        // cosmetic
        size_t ex = l.find("#@#");
        if (ex != std::string_view::npos) {
            std::string sel(l.substr(ex + 3));
            if (!cssUsable(sel)) return;
            forDomains(l.substr(0, ex), [&](const std::string &d) { cosmeticExcept_[d].insert(sel); });
            return;
        }
        if (l.find("#?#") != std::string_view::npos || l.find("#$#") != std::string_view::npos
            || l.find("#%#") != std::string_view::npos || l.find("##+js") != std::string_view::npos
            || l.find("##^") != std::string_view::npos) return;
        size_t hh = l.find("##");
        if (hh != std::string_view::npos) {
            std::string sel(l.substr(hh + 2));
            if (!cssUsable(sel)) return;
            std::string_view ds = l.substr(0, hh);
            if (ds.empty()) { generic_.push_back(sel); return; }
            if (ds.find('~') != std::string_view::npos) return;     // "everywhere but": skipped
            forDomains(ds, [&](const std::string &d) { specific_[d].push_back(sel); specificCount_++; });
            return;
        }
        // network
        bool exception = false;
        if (l.size() > 2 && l[0] == '@' && l[1] == '@') { exception = true; l.remove_prefix(2); }
        if (l.size() > 1 && l.front() == '/' && l.find('/', 1) != std::string_view::npos
            && (l.back() == '/' || l.find("/$") != std::string_view::npos)) return;   // regex rule
        Rule r;
        std::string_view pat = l;
        size_t dollar = l.rfind('$');
        bool documentOpt = false, hideOpt = false;
        if (dollar != std::string_view::npos && dollar + 1 < l.size() && l.find("://", dollar) == std::string_view::npos) {
            pat = l.substr(0, dollar);
            std::string_view opts = l.substr(dollar + 1);
            uint16_t yes = 0, no = 0;
            size_t p = 0;
            while (p <= opts.size()) {
                size_t c = opts.find(',', p);
                if (c == std::string_view::npos) c = opts.size();
                std::string o = lower(opts.substr(p, c - p));
                p = c + 1;
                if (o.empty()) continue;
                bool neg = o[0] == '~';
                std::string name = neg ? o.substr(1) : o;
                uint16_t t = 0;
                if (name == "script") t = Script;
                else if (name == "image") t = Image;
                else if (name == "stylesheet") t = Stylesheet;
                else if (name == "xmlhttprequest") t = Xhr;
                else if (name == "subdocument") t = Subdoc;
                else if (name == "media") t = Media;
                else if (name == "font") t = Font;
                else if (name == "ping") t = Ping;
                else if (name == "websocket") t = Websocket;
                else if (name == "object") t = Object;
                else if (name == "other") t = Other;
                if (t) { (neg ? no : yes) |= t; continue; }
                if (name == "third-party" || name == "3p") r.party = neg ? -1 : 1;
                else if (name == "first-party" || name == "1p") r.party = neg ? 1 : -1;
                else if (name == "important") r.important = true;
                else if (name == "match-case") {}
                else if (name.rfind("domain=", 0) == 0) {
                    std::string_view ds = std::string_view(o).substr(7);
                    size_t q = 0;
                    while (q <= ds.size()) {
                        size_t bar = ds.find('|', q);
                        if (bar == std::string_view::npos) bar = ds.size();
                        std::string d(ds.substr(q, bar - q));
                        q = bar + 1;
                        if (d.empty()) continue;
                        if (d[0] == '~') r.notDomains.push_back(d.substr(1)); else r.domains.push_back(d);
                    }
                } else if (name == "document" && exception) documentOpt = true;
                else if ((name == "generichide" || name == "elemhide" || name == "ghide" || name == "ehide") && exception) hideOpt = true;
                else return;                    // $popup, $csp, $redirect, $removeparam, ...: not ours
            }
            if (yes) r.types = yes; else if (no) r.types = uint16_t(AnyType & ~no);
        }
        std::string p = lower(pat);
        if (exception && (documentOpt || hideOpt)) {
            // whole-site exceptions: only the simple ||host^ form
            if (p.rfind("||", 0) == 0) {
                std::string h = p.substr(2);
                while (!h.empty() && (h.back() == '^' || h.back() == '/' || h.back() == '*')) h.pop_back();
                if (h.find_first_of("/*^") == std::string::npos && !h.empty()) {
                    if (documentOpt) allowPage_.insert(h);
                    if (hideOpt) noGeneric_.insert(h);
                }
            }
            return;
        }
        if (p.empty() || p == "*") return;
        if (p.rfind("||", 0) == 0) {
            p.erase(0, 2);
            size_t end = 0;
            while (end < p.size() && (isTokenChar(p[end]) || p[end] == '.' || p[end] == '-')) end++;
            r.host = p.substr(0, end);
            p.erase(0, end);
            if (r.host.empty() || r.host.find('.') == std::string::npos) {
                // ||ads* and the like: a start-of-host match is close enough as a plain pattern
                p = r.host + p; r.host.clear();
            }
        } else if (p[0] == '|') { r.startAnchor = true; p.erase(0, 1); }
        if (!p.empty() && p.back() == '|') { r.endAnchor = true; p.pop_back(); }
        r.pattern = p;
        // ||host^ with nothing after: the hash map
        if (!exception && !r.host.empty() && (p.empty() || p == "^") && !r.endAnchor) {
            int i = int(hostRules_.size());
            hostBlock_[r.host].push_back(i);
            hostRules_.push_back(std::move(r));
            return;
        }
        (exception ? allow_ : block_).put(std::move(r));
    }

    template <typename F> static void forDomains(std::string_view ds, F f) {
        size_t q = 0;
        while (q <= ds.size()) {
            size_t c = ds.find(',', q);
            if (c == std::string_view::npos) c = ds.size();
            std::string d = lower(ds.substr(q, c - q));
            q = c + 1;
            if (!d.empty() && d[0] != '~') f(d);
        }
    }

    std::vector<Rule> hostRules_;
    std::unordered_map<std::string, std::vector<int>> hostBlock_;
    Index block_, allow_;
    std::unordered_set<std::string> allowPage_, noGeneric_;
    std::vector<std::string> generic_;
    std::unordered_map<std::string, std::vector<std::string>> specific_;
    std::unordered_map<std::string, std::unordered_set<std::string>> cosmeticExcept_;
    std::string genericCss_;
    size_t specificCount_ = 0, rules_ = 0;
};

} // namespace adb
