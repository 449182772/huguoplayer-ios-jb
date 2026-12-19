import Foundation

/// 红丸网站查单接口的 Swift 原生移植。只开通 App 内视频权益，不含任何 VPN/节点逻辑。
struct OrderInfo: Identifiable {
    let id: String; let name: String; let value: String; let addtime: String; let status: Int
}
struct OrderQueryResult {
    var code: Int = -1; var msg: String = ""; var orders: [OrderInfo] = []; var needCaptcha = false; var isNext = false; var page = 1
}
struct OrderChallenge { var code: Int = -1; var msg: String = ""; var id: String = ""; var imageDataURL: String = "" }
enum OrderError: LocalizedError {
    case message(String)
    var errorDescription: String? { switch self { case .message(let m): return m } }
}

enum OrderAPI {
    static let endpoint = "https://sdwj.hkyxs.cn/s/ajax.php"
    static let ua = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148 Safari/604.1"

    private static func enc(_ s: String) -> String {
        // 仅保留 ASCII 未保留字符，其余（含中文取卡密码、+、&、@）全部按 UTF-8 百分号编码。
        var allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._*")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }
    private static func post(act: String, form: String) async throws -> [String: Any] {
        guard let url = URL(string: endpoint + "?act=" + act) else { throw OrderError.message("接口地址错误") }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 22)
        req.httpMethod = "POST"
        req.httpShouldHandleCookies = true
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json, text/javascript, */*; q=0.01", forHTTPHeaderField: "Accept")
        req.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        req.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        req.setValue("https://sdwj.hkyxs.cn/s/", forHTTPHeaderField: "Referer")
        req.setValue("https://sdwj.hkyxs.cn", forHTTPHeaderField: "Origin")
        req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = form.data(using: .utf8)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let h = resp as? HTTPURLResponse else { throw OrderError.message("服务器没有响应，请检查网络") }
            if h.statusCode == 429 { throw OrderError.message("查询过于频繁，请1分钟后再试") }
            guard (200..<300).contains(h.statusCode) else { throw OrderError.message("网站返回 HTTP \(h.statusCode)") }
            guard let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), let obj = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { throw OrderError.message("网站返回内容不是有效 JSON，请稍后重试") }
            return obj
        } catch let e as OrderError { throw e
        } catch { throw OrderError.message("网络异常：\(error.localizedDescription)。请确认手机能直接访问 sdwj.hkyxs.cn 后重试") }
    }
    private static func intVal(_ any: Any?) -> Int {
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s) ?? -1 }
        return -1
    }
    private static func strVal(_ any: Any?) -> String {
        if let s = any as? String { return s }
        if let n = any as? NSNumber { return n.stringValue }
        return ""
    }

    static func query(type: String, qq: String, pass: String, page: Int = 1, challengeId: String = "", answer: String = "") async -> OrderQueryResult {
        var r = OrderQueryResult()
        let form = "type=\(enc(type))&qq=\(enc(qq))&pass=\(enc(pass))&page=\(page)&query_challenge_id=\(enc(challengeId))&query_challenge_answer=\(enc(answer))"
        do {
            let j = try await post(act: "query", form: form)
            let code = intVal(j["code"])
            if code == 428 { r.code = 428; r.msg = strVal(j["msg"]); if r.msg.isEmpty { r.msg = "需要图形验证码" }; r.needCaptcha = true; return r }
            if code != 0 { r.code = code; r.msg = strVal(j["msg"]); if r.msg.isEmpty { r.msg = "查询失败（code=\(code)）" }; return r }
            r.code = 0; r.msg = strVal(j["msg"]); r.isNext = (j["isnext"] as? Bool) ?? false; r.page = intVal(j["page"]); if r.page <= 0 { r.page = page }
            if let arr = j["data"] as? [[String: Any]] {
                for o in arr { r.orders.append(OrderInfo(id: strVal(o["id"]), name: strVal(o["name"]), value: strVal(o["value"]), addtime: strVal(o["addtime"]), status: intVal(o["status"]))) }
            }
            return r
        } catch {
            r.code = -1; r.msg = (error as? OrderError)?.errorDescription ?? error.localizedDescription; return r
        }
    }
    static func challenge(qq: String, pass: String) async -> OrderChallenge {
        var ch = OrderChallenge()
        do {
            let j = try await post(act: "query_challenge", form: "qq=\(enc(qq))&pass=\(enc(pass))")
            ch.code = intVal(j["code"]); ch.msg = strVal(j["msg"]); ch.id = strVal(j["challenge_id"]); ch.imageDataURL = strVal(j["image"])
            if ch.code != 0 || ch.id.isEmpty || !ch.imageDataURL.hasPrefix("data:image/png;base64,") {
                if ch.msg.isEmpty { ch.msg = "验证码加载失败（code=\(ch.code)）" }; ch.code = -1
            }
            return ch
        } catch {
            ch.code = -1; ch.msg = (error as? OrderError)?.errorDescription ?? error.localizedDescription; return ch
        }
    }
    static func todayKey(_ d: Date = Date()) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d) }
    static func dateKey(_ addtime: String) -> String {
        let s = addtime.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.range(of: #"^\d{10}$"#, options: .regularExpression) != nil, let v = TimeInterval(s) { return todayKey(Date(timeIntervalSince1970: v)) }
        if s.range(of: #"^\d{13}$"#, options: .regularExpression) != nil, let v = TimeInterval(s) { return todayKey(Date(timeIntervalSince1970: v / 1000)) }
        if s.count >= 10 { return String(s.prefix(10)) }
        return ""
    }
}
