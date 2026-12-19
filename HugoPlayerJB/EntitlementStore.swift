import Foundation
import Combine

/// 视频权益：每天免费10分钟；网站今日已完成订单查单成功后开通到当地当天24:00。
/// VPN 相关逻辑、节点与自动连接已全部剔除，不包含任何 NetworkExtension / 代理代码。
@MainActor
final class EntitlementStore: ObservableObject {
    @Published var expiresAt: TimeInterval = 0
    @Published var freeUsed: TimeInterval = 0
    private let defaults = UserDefaults.standard
    private let kExpiry = "hugo_video_expires_at"
    private let kDay = "hugo_free_day"
    private let kUsed = "hugo_free_used"
    let freeLimit: TimeInterval = 10 * 60

    init() {
        expiresAt = defaults.double(forKey: kExpiry)
        rollDayIfNeeded()
    }

    private func dayKey(_ date: Date = Date()) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    func rollDayIfNeeded() {
        let today = dayKey()
        if defaults.string(forKey: kDay) != today {
            defaults.set(today, forKey: kDay)
            defaults.set(0.0, forKey: kUsed)
            freeUsed = 0
        } else {
            freeUsed = defaults.double(forKey: kUsed)
        }
    }

    var isTodayActive: Bool { expiresAt > Date().timeIntervalSince1970 }
    var freeRemaining: TimeInterval { isTodayActive ? -1 : max(0, freeLimit - freeUsed) }
    var canWatch: Bool { isTodayActive || freeRemaining > 0 }

    func consumeFree(_ seconds: TimeInterval) {
        rollDayIfNeeded()
        guard !isTodayActive else { return }
        freeUsed = min(freeLimit, freeUsed + seconds)
        defaults.set(freeUsed, forKey: kUsed)
    }

    /// 仅由真实查单成功回调调用。到期时间=当地下一个零点。
    func grantUntilMidnight() {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let next = cal.date(byAdding: .day, value: 1, to: start) ?? Date().addingTimeInterval(86400)
        expiresAt = next.timeIntervalSince1970
        defaults.set(expiresAt, forKey: kExpiry)
    }

    func clock(_ t: TimeInterval) -> String {
        if t < 0 { return "已开通" }
        let s = Int(max(0, t + 0.99)); return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
