import Foundation
import Combine

/// 越狱 iOS 版第一阶段骨架：界面、状态、每日权益已就位；p389 同步解析器与真实播放源下一阶段移植。
@MainActor
final class HugoStore: ObservableObject {
    @Published var items: [MediaItem] = []
    @Published var selected: MediaKind = .all
    @Published var search = ""
    @Published var status = "正在启动…"
    @Published var syncing = false
    @Published var lastSync = "尚未同步"

    var filtered: [MediaItem] {
        items.filter { it in
            let kindOK = selected == .all || it.kind == selected.rawValue
            let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
            let queryOK = q.isEmpty || it.title.localizedCaseInsensitiveContains(q) || it.subtitle.localizedCaseInsensitiveContains(q)
            return kindOK && queryOK
        }
    }

    var statsLine: String {
        let ai = items.filter { $0.kind == "ai" }.count
        let short = items.filter { $0.kind == "short" }.count
        let tk = items.filter { $0.kind == "tk" }.count
        let vip = items.filter { $0.kind == "vip" }.count
        return "本地已入库 \(items.count) 条 · 当前显示 \(filtered.count) 条\n短剧 \(ai) · 抖阴+ \(short) · 走光 \(tk) · VIP \(vip) · 直播 1 路"
    }

    /// 注意：本阶段没有伪造同步结果。这里只实现触发/状态框架，真实抓取与 HTML 解析按安卓 SyncEngine/SyncStore 继续移植。
    func sync() async {
        if syncing { return }
        syncing = true
        status = "iOS 同步引擎正在移植 · 当前为界面骨架"
        defer { syncing = false }
    }
}
