import Foundation

enum MediaKind: String, Codable, CaseIterable, Identifiable {
    case all, ai, short, tk, vip, live
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "全部"
        case .ai: return "黄果短剧"
        case .short: return "抖阴+"
        case .tk: return "走光漏点"
        case .vip: return "VIP"
        case .live: return "AI直播"
        }
    }
}

/// 与安卓版 SyncItem 对齐的最小媒体模型。
struct MediaItem: Codable, Identifiable, Equatable {
    var id: String
    var kind: String
    var slug: String
    var title: String
    var cover: String
    var subtitle: String
    var playUrl: String
    var episodes: Int

    enum CodingKeys: String, CodingKey { case id, kind, slug, title, cover, subtitle, playUrl, episodes }
}

/// 站点主推产品：只保留网站广告/推荐使用，不含任何 VPN 内容。
struct PromoProduct: Identifiable {
    let id = UUID()
    let tag: String
    let name: String
    let price: String
    let detail: String
    let accent: UInt32
}

enum PromoCatalog {
    static let shopURL = URL(string: "https://sdwj.hkyxs.cn/s/")!
    static let products: [PromoProduct] = [
        PromoProduct(tag: "TOP 1", name: "He-Bot 天卡", price: "¥20/天", detail: "自带 BOT · 全系统稳过机器码 · 自带特权", accent: 0xFFC857),
        PromoProduct(tag: "本期加推", name: "GS 天卡", price: "¥21/天", detail: "店内 Gs足本天卡 · GG单板足本 · 需配合 FF 使用", accent: 0xFF4D6D),
        PromoProduct(tag: "高性价比", name: "鲨鱼天卡", price: "¥5/天起", detail: "自带机器码 · 稳定 BOT / OS · 小号口粮首选", accent: 0xFFC857)
    ]
}
