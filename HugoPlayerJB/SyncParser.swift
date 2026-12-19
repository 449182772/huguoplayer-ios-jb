import Foundation

/// p389 移动端 HTML 的原生 Swift 解析器（对应安卓 SyncStore.parseDramas / parseTk / parseVideos）。
enum SyncParser {
    static let base = "https://p389.com"
    static let kinds = ["ai", "short", "tk", "vip"]
    struct Parsed { var items: [MediaItem] = []; var pages = 0 }

    private static func rx(_ pattern: String) -> NSRegularExpression {
        // 所有模式都是固定常量；若系统正则方言不接受，返回永不匹配表达式由上层显示网络/解析错误。
        return (try? NSRegularExpression(pattern: pattern, options: [])) ?? (try! NSRegularExpression(pattern: "(?!)", options: []))
    }
    private static func first(_ pattern: String, _ s: String, _ group: Int = 1) -> String? {
        let ns = s as NSString
        guard let m = rx(pattern).firstMatch(in: s, options: [], range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > group else { return nil }
        let r = m.range(at: group)
        return r.location == NSNotFound ? nil : ns.substring(with: r)
    }
    private static func all(_ pattern: String, _ s: String) -> [NSTextCheckingResult] {
        rx(pattern).matches(in: s, options: [], range: NSRange(location: 0, length: (s as NSString).length))
    }
    private static func group(_ ns: NSString, _ m: NSTextCheckingResult, _ i: Int) -> String? {
        guard m.numberOfRanges > i else { return nil }; let r = m.range(at: i); return r.location == NSNotFound ? nil : ns.substring(with: r)
    }
    static func absUrl(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("//") { return "https:" + t }
        if t.hasPrefix("http://") || t.hasPrefix("https://") { return t }
        if t.hasPrefix("/") { return base + t }
        return base + "/" + t
    }
    static func pageURL(_ kind: String, _ page: Int) -> String {
        switch kind {
        case "ai": return base + "/ai/?page=\(page)&n=1"
        case "short": return base + "/v/?page=\(page)&n=1"
        case "tk": return base + "/tk/?page=\(page)&n=1"
        default: return base + "/v/vipvideos/?page=\(page)&n=1"
        }
    }
    static func aiPlayURL(id: String, episode: Int) -> String {
        return "https://vv.199688.cc/ai/ts/\(id)/\(episode)/index.m3u8"
    }
    /// AI直播：从 /live/?n=1 的 window.__LIVE.anchorUrl 取 HLS 地址，JS 反转义后补全为 https://p389.com/...
    static func parseLiveUrl(_ html: String) -> String? {
        guard let raw = first(#"anchorUrl\s*:\s*"((?:[^"\\]|\\.)*)""#, html) else { return nil }
        return absUrl(jsUnescape(raw))
    }
    static func parseAnchorId(_ html: String) -> String? { first(#"anchorId\s*:\s*"([^"]+)""#, html) }
    static func jsUnescape(_ str: String) -> String {
        let c = Array(str); var out = ""; var i = 0
        while i < c.count {
            if c[i] != "\\" || i + 1 >= c.count { out.append(c[i]); i += 1; continue }
            let n = c[i + 1]
            if n == "n" { out.append("\n") } else if n == "r" { out.append("\r") } else if n == "t" { out.append("\t") } else if n == "b" { out.append("\u{8}") } else if n == "f" { out.append("\u{c}") }
            else if n == "u" && i + 5 < c.count {
                if let code = UInt32(String(c[(i + 2)...(i + 5)]), radix: 16), let us = UnicodeScalar(code) { out.unicodeScalars.append(us); i += 6; continue } else { out.append(n) }
            } else { out.append(n) }
            i += 2
        }
        return out
    }

    static func parse(_ kind: String, _ html: String) -> Parsed {
        var p = Parsed()
        if html.isEmpty { return p }
        if kind == "ai" { p = parseDramas(html) }
        else if kind == "tk" { p = parseTk(html) }
        else { p = parseVideos(html, kind) }
        if p.pages <= 0, let v = first(#"<b>\s*(\d+)\s*/\s*(\d+)\s*</b>"#, html, 2) { p.pages = Int(v) ?? 0 }
        return p
    }

    private static func parseDramas(_ html: String) -> Parsed {
        var out = Parsed()
        let ns = html as NSString
        for m in all(#"<a class="card" href="/ai/play/([^"?]+)\?n=1">([\s\S]*?)</a>"#, html) {
            guard let slug = group(ns, m, 1), let inner = group(ns, m, 2) else { continue }
            var title = first(#"<span class="cover" title="([^"]*)""#, inner) ?? ""
            if title.isEmpty { title = first(#"<span class="tt">([^<]+)</span>"#, inner) ?? slug }
            let cover = first(#"<img src="([^"]+)""#, inner) ?? ""
            let eps = Int(first(#"共\s*(\d+)\s*集"#, inner) ?? "") ?? 0
            let status = first(#"<span class="stt-badge[^"]*">([^<]+)</span>"#, inner)
            let upd = first(#"更新时间\s*([0-9\-]+)"#, inner)
            let id = slug.contains("-") ? String(slug[..<slug.firstIndex(of: "-")!]) : slug
            var sub: [String] = []
            if eps > 0 { sub.append("共 \(eps) 集") }
            if let st = status, !st.isEmpty { sub.append(decodeEntities(st)) }
            if let u = upd, !u.isEmpty { sub.append(u) }
            out.items.append(MediaItem(id: id, kind: "ai", slug: slug, title: decodeEntities(title), cover: cover.isEmpty ? "" : absUrl(decodeEntities(cover)), subtitle: sub.joined(separator: " · "), playUrl: "", episodes: max(1, eps)))
        }
        if let v = first(#"<b>\s*(\d+)\s*/\s*(\d+)\s*</b>"#, html, 2) { out.pages = Int(v) ?? 0 }
        return out
    }

    private static func parseTk(_ html: String) -> Parsed {
        var out = Parsed()
        let ns = html as NSString
        for m in all(##"<a class="card" href="#" data-id="(\d+)" data-vsrc="([^"]+)" data-ext="([^"]+)"[^>]*>([\s\S]*?)</a>"##, html) {
            guard let id = group(ns, m, 1), let vsrc = group(ns, m, 2), let ext = group(ns, m, 3) else { continue }
            let inner = group(ns, m, 4) ?? ""
            let badge = first(#"class="updbadge">([^<]+)<"#, inner)
            out.items.append(MediaItem(id: id, kind: "tk", slug: "", title: "走光漏点 #\(id)", cover: absUrl(decodeEntities(ext)), subtitle: badge.map { "更新 " + decodeEntities($0) } ?? "", playUrl: absUrl(decodeEntities(vsrc)), episodes: 1))
        }
        if let v = first(#"<b>\s*(\d+)\s*/\s*(\d+)\s*</b>"#, html, 2) { out.pages = Int(v) ?? 0 }
        return out
    }

    private static func parseVideos(_ html: String, _ kind: String) -> Parsed {
        var out = Parsed()
        guard let arr = extractVideosArray(html) else { return out }
        let vip = kind == "vip"
        for obj in topLevelObjects(arr) {
            if (valueOf(obj, "isAd") ?? "false").lowercased() == "true" { continue }
            guard let id = valueOf(obj, "id"), !id.isEmpty, id != "0", let title = valueOf(obj, "title") else { continue }
            let cover = valueOf(obj, "cover") ?? ""
            if vip {
                let src = valueOf(obj, "src") ?? ""
                let author = valueOf(obj, "author") ?? ""
                let dur = Int64(valueOf(obj, "dur") ?? "") ?? 0
                var sub: [String] = []
                if !author.isEmpty { sub.append(author) }
                if dur > 0 { sub.append(durText(dur)) }
                out.items.append(MediaItem(id: id, kind: kind, slug: "", title: decodeEntities(title), cover: cover.isEmpty ? "" : absUrl(cover), subtitle: sub.joined(separator: " · "), playUrl: src.isEmpty ? "" : absUrl(src), episodes: 1))
            } else {
                let likes = Int64(valueOf(obj, "likes") ?? "") ?? 0
                let dur = Int64(valueOf(obj, "dur") ?? "") ?? 0
                var sub: [String] = []
                if likes > 0 { sub.append("♥ " + likesText(likes)) }
                if dur > 0 { sub.append(durText(dur)) }
                out.items.append(MediaItem(id: id, kind: kind, slug: "", title: decodeEntities(title), cover: cover.isEmpty ? "" : absUrl(cover), subtitle: sub.joined(separator: " · "), playUrl: base + "/v/local_video.php?v=" + id, episodes: 1))
            }
        }
        if let v = first(#"(?:^|[\s,{])pages\s*:\s*(\d+)"#, html) { out.pages = Int(v) ?? 0 }
        return out
    }

    private static func likesText(_ n: Int64) -> String {
        if n >= 1000 { return String(format: "%.1fK", Double(n) / 1000.0) }
        return String(n)
    }
    private static func durText(_ n: Int64) -> String { return String(format: "%d:%02d", n / 60, n % 60) }

    private static func extractVideosArray(_ str: String) -> String? {
        guard let a = str.range(of: "window.__V") else { return nil }
        let rest = str[a.lowerBound...]
        guard let b = rest.range(of: "videos"), let c = rest[b.upperBound...].firstIndex(of: "[") else { return nil }
        let chars = Array(rest[c...]); var inStr = false, esc = false, depth = 0
        for i in 0..<chars.count {
            let ch = chars[i]
            if inStr { if esc { esc = false } else if ch == "\\" { esc = true } else if ch == "\"" { inStr = false } }
            else if ch == "\"" { inStr = true }
            else if ch == "[" { depth += 1 }
            else if ch == "]" { depth -= 1; if depth == 0 { return String(chars[1..<i]) } }
        }
        return nil
    }
    private static func topLevelObjects(_ str: String) -> [String] {
        let chars = Array(str); var out: [String] = []; var inStr = false, esc = false, depth = 0, start = -1
        for i in 0..<chars.count {
            let ch = chars[i]
            if inStr { if esc { esc = false } else if ch == "\\" { esc = true } else if ch == "\"" { inStr = false } }
            else if ch == "\"" { inStr = true }
            else if ch == "{" { if depth == 0 { start = i }; depth += 1 }
            else if ch == "}" { depth -= 1; if depth == 0 && start >= 0 { out.append(String(chars[start...i])); start = -1 } }
        }
        return out
    }
    /// 读取非标准 JS 对象字面量里的字符串/数字/布尔值，等价于安卓 SyncStore.valueOf。
    static func valueOf(_ str: String, _ key: String) -> String? {
        let chars = Array(str); let needle = Array("\"\(key)\":")
        if chars.count < needle.count { return nil }
        var found = -1
        for i in 0...(chars.count - needle.count) { if Array(chars[i..<(i + needle.count)]) == needle { found = i; break } }
        if found < 0 { return nil }
        var p = found + needle.count
        while p < chars.count && chars[p].isWhitespace { p += 1 }
        if p >= chars.count { return nil }
        if chars[p] == "\"" {
            p += 1; var out = ""
            while p < chars.count {
                let c = chars[p]
                if c == "\"" { break }
                if c == "\\" && p + 1 < chars.count {
                    let e = chars[p + 1]
                    if e == "n" { out.append("\n") } else if e == "r" { out.append("\r") } else if e == "t" { out.append("\t") } else if e == "b" { out.append("\u{8}") } else if e == "f" { out.append("\u{c}") }
                    else if e == "u" && p + 5 < chars.count {
                        if let code = UInt32(String(chars[(p + 2)...(p + 5)]), radix: 16), let us = UnicodeScalar(code) { out.unicodeScalars.append(us); p += 4 } else { out.append(e) }
                    } else { out.append(e) }
                    p += 2; continue
                }
                out.append(c); p += 1
            }
            return out
        }
        var q = p
        while q < chars.count { let c = chars[q]; if c == "," || c == "}" || c == "]" || c.isWhitespace { break }; q += 1 }
        return String(chars[p..<q])
    }
    static func decodeEntities(_ str: String) -> String {
        var s = str.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#039;", with: "'").replacingOccurrences(of: "&#39;", with: "'").replacingOccurrences(of: "&nbsp;", with: " ")
        let regex = rx(#"&#(\d+);"#); let ns = s as NSString; let ms = regex.matches(in: s, options: [], range: NSRange(location: 0, length: ns.length))
        for m in ms.reversed() {
            guard let n = Int(ns.substring(with: m.range(at: 1))), let us = UnicodeScalar(n) else { continue }
            if let r = Range(m.range, in: s) { s.replaceSubrange(r, with: String(us)) }
        }
        return s
    }
}
