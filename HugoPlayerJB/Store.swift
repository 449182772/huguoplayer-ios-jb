import Foundation
import Combine

/// 原生 p389 同步引擎：首页先取四个分类第1页立即出片，再以8并发补齐全部分页并落盘缓存。
/// 不含任何代理/VPN/节点代码，仅用系统 URLSession 直接访问站点。
@MainActor
final class HugoStore: ObservableObject {
    @Published var items: [MediaItem] = []
    @Published var selected: MediaKind = .all
    @Published var search = ""
    @Published var status = "准备同步片库…"
    @Published var syncing = false
    @Published var lastSync = "尚未同步"
    @Published var progress = 0.0
    @Published var liveOn = false
    @Published var online = -1
    private var liveURL = ""
    private var liveCh = "1"
    private var byKind: [String: [MediaItem]] = [:]
    private var indexByKind: [String: [String: Int]] = [:]
    private let cacheURL: URL = {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return d.appendingPathComponent("hugo_ios_catalog_v1.json")
    }()

    init() { loadCache() }

    var filtered: [MediaItem] {
        items.filter { it in
            let kindOK = selected == .all || it.kind == selected.rawValue
            let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
            let queryOK = q.isEmpty || it.title.localizedCaseInsensitiveContains(q) || it.subtitle.localizedCaseInsensitiveContains(q)
            return kindOK && queryOK
        }
    }
    var statsLine: String {
        "本地已入库 \(items.count) 条 · 当前显示 \(filtered.count) 条\n短剧 \(byKind["ai"]?.count ?? 0) · 抖阴+ \(byKind["short"]?.count ?? 0) · 走光 \(byKind["tk"]?.count ?? 0) · VIP \(byKind["vip"]?.count ?? 0) · 直播 1 路"
    }

    private func loadCache() {
        guard let data = try? Data(contentsOf: cacheURL), let saved = try? JSONDecoder().decode([String: [MediaItem]].self, from: data) else { return }
        byKind = saved
        for k in SyncParser.kinds { rebuildIndex(k) }
        rebuild()
        lastSync = "已加载本地缓存 \(items.count) 条"
        status = "本地缓存已就绪，后台继续同步最新片库"
    }
    private func saveCache() {
        if let data = try? JSONEncoder().encode(byKind) { try? data.write(to: cacheURL, options: .atomic) }
    }
    private func rebuildIndex(_ kind: String) {
        var map: [String: Int] = [:]; for (i, it) in (byKind[kind] ?? []).enumerated() { map[it.id] = i }; indexByKind[kind] = map
    }
    private func merge(_ kind: String, _ list: [MediaItem]) {
        var arr = byKind[kind] ?? []
        if indexByKind[kind] == nil { rebuildIndex(kind) }
        var map = indexByKind[kind] ?? [:]
        for it in list {
            if let i = map[it.id] { arr[i] = it } else { map[it.id] = arr.count; arr.append(it) }
        }
        byKind[kind] = arr; indexByKind[kind] = map
    }
    private func rebuild() {
        var all: [MediaItem] = []
        if !liveURL.isEmpty {
            let sub = liveOn ? ("正在直播 · 在线 " + (online >= 0 ? "\(online)" : "…") + " 人") : "直播暂未开播 · 点击进入查看"
            all.append(MediaItem(id: "live", kind: "live", slug: "", title: "AI TV · 在线直播", cover: "", subtitle: sub, playUrl: liveURL, episodes: 1))
        }
        for k in SyncParser.kinds { all.append(contentsOf: byKind[k] ?? []) }
        items = all
    }

    /// 每5秒刷新 AI直播：/live/?n=1 的 anchorUrl/anchorId + /live/status.php?ch= 的 live/online_count。
    func livePoll() async {
        while !Task.isCancelled {
            if let info = await Self.fetchLive() {
                liveURL = info.url; liveCh = info.ch; liveOn = info.on; online = info.online
                rebuild()
                if !syncing && items.count > 1 { status = "AI直播已更新：" + (info.on ? "正在直播 · 在线 \(info.online) 人" : "暂未开播") }
            }
            try? await Task.sleep(nanoseconds: 5_000_000_000)
        }
    }

    nonisolated static func fetchLive() async -> (url: String, ch: String, on: Bool, online: Int)? {
        func get(_ u: String, timeout: TimeInterval = 12) async -> Data? {
            guard let url = URL(string: u) else { return nil }
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: timeout)
            req.setValue("Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36", forHTTPHeaderField: "User-Agent")
            req.setValue("*/*", forHTTPHeaderField: "Accept"); req.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language"); req.setValue("https://p389.com/", forHTTPHeaderField: "Referer")
            guard let (d, r) = try? await URLSession.shared.data(for: req), (r as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return d
        }
        guard let d = await get("https://p389.com/live/?n=1"), let html = String(data: d, encoding: .utf8), let u = SyncParser.parseLiveUrl(html), !u.isEmpty else { return nil }
        let ch = SyncParser.parseAnchorId(html) ?? "1"
        var on = false; var online = -1
        let enc = ch.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ch
        if let sd = await get("https://p389.com/live/status.php?ch=" + enc), let obj = try? JSONSerialization.jsonObject(with: sd) as? [String: Any] {
            on = (obj["live"] as? Bool) ?? false
            if let n = obj["online_count"] as? NSNumber { online = n.intValue } else if let s = obj["online_count"] as? String { online = Int(s) ?? -1 }
        }
        return (u, ch, on, online)
    }

    nonisolated static func fetchPage(kind: String, page: Int) async throws -> SyncParser.Parsed {
        guard let url = URL(string: SyncParser.pageURL(kind, page)) else { throw URLError(.badURL) }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 18)
        req.httpMethod = "GET"
        req.setValue("Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Mobile Safari/537.36", forHTTPHeaderField: "User-Agent")
        req.setValue("*/*", forHTTPHeaderField: "Accept")
        req.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        req.setValue("https://p389.com/", forHTTPHeaderField: "Referer")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let h = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard h.statusCode == 200 else { throw NSError(domain: "HugoSync", code: h.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(h.statusCode)"]) }
        let html = String(data: data, encoding: .utf8) ?? ""
        return SyncParser.parse(kind, html)
    }

    func sync() async {
        if syncing { return }
        syncing = true; progress = 0; status = "正在连接 p389.com 获取首页片库…"
        defer { syncing = false }
        var pages: [String: Int] = [:]
        var firstOK = 0
        await withTaskGroup(of: (String, SyncParser.Parsed?).self) { group in
            for k in SyncParser.kinds {
                group.addTask { (k, try? await Self.fetchPage(kind: k, page: 1)) }
            }
            for await (k, parsed) in group {
                if let p = parsed {
                    firstOK += 1; pages[k] = max(1, p.pages); merge(k, p.items)
                }
            }
        }
        rebuild(); saveCache()
        if firstOK == 0 {
            status = items.isEmpty ? "连接 p389.com 失败：请检查手机网络后点「立即同步」重试" : "网络暂时不可用，当前显示本地缓存 \(items.count) 条，可稍后刷新"
            return
        }
        var queue: [(String, Int)] = []
        for k in ["ai", "short", "tk", "vip"] {
            let n = pages[k] ?? 1
            if n > 1 { for p in 2...n { queue.append((k, p)) } }
        }
        let total = max(1, queue.count); var done = 0; var failedPages = 0
        lastSync = "正在同步 \(items.count) 条 · 首页已就绪"
        status = "正在同步全量片库：已入库 \(items.count) 条（0/\(total) 页）"
        for start in stride(from: 0, to: queue.count, by: 8) {
            let end = min(queue.count, start + 8); let batch = Array(queue[start..<end])
            await withTaskGroup(of: (String, SyncParser.Parsed?).self) { group in
                for job in batch { group.addTask { (job.0, try? await Self.fetchPage(kind: job.0, page: job.1)) } }
                for await (k, parsed) in group {
                    done += 1
                    if let p = parsed { merge(k, p.items) } else { failedPages += 1 }
                }
            }
            progress = Double(done) / Double(total)
            rebuild(); saveCache()
            status = "正在同步全量片库：已入库 \(items.count) 条（\(done)/\(total) 页）"
            let df = DateFormatter(); df.dateFormat = "HH:mm:ss"; lastSync = "上次同步 " + df.string(from: Date())
        }
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        lastSync = "上次同步 " + f.string(from: Date()) + (failedPages > 0 ? " · 失败 \(failedPages) 页" : " · 全部完成")
        status = items.isEmpty ? "没有解析到视频条目，请稍后重试" : "同步完成：本地已入库 \(items.count) 条"
    }
}
