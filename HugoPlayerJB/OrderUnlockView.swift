import SwiftUI
import UIKit

@MainActor
final class OrderViewModel: ObservableObject {
    @Published var type = "0"
    @Published var qq = ""
    @Published var pass = ""
    @Published var busy = false
    @Published var msg = "输入下单手机号或17位订单号 + 取卡密码，查询今天已完成的订单。"
    @Published var isError = false
    @Published var success = false
    @Published var challengeImage: UIImage? = nil
    @Published var challengeId = ""
    @Published var answer = ""

    func begin(entitlement: EntitlementStore) async {
        challengeImage = nil; challengeId = ""; answer = ""
        await run(entitlement: entitlement, page: 1, challengeId: "", answer: "")
    }
    func submitCaptcha(entitlement: EntitlementStore) async {
        guard !challengeId.isEmpty else { await begin(entitlement: entitlement); return }
        await run(entitlement: entitlement, page: 1, challengeId: challengeId, answer: answer)
    }
    private func run(entitlement: EntitlementStore, page: Int, challengeId: String, answer: String) async {
        let q = qq.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { msg = "请输入下单手机号或订单号"; isError = true; return }
        guard !pass.isEmpty else { msg = "请输入取卡密码（下单时填写的密码，不是网站登录密码）"; isError = true; return }
        if busy { return }
        busy = true; isError = false; msg = page == 1 ? "正在查询订单…" : "正在继续查询第 \(page) 页…"
        let r = await OrderAPI.query(type: type, qq: q, pass: pass, page: page, challengeId: challengeId, answer: answer)
        if r.code == 428 || r.needCaptcha {
            let ch = await OrderAPI.challenge(qq: q, pass: pass)
            if ch.code == 0, let comma = ch.imageDataURL.firstIndex(of: ","), let data = Data(base64Encoded: String(ch.imageDataURL[ch.imageDataURL.index(after: comma)...])) {
                challengeImage = UIImage(data: data); self.challengeId = ch.id; self.answer = ""; msg = "请输入图中字符（不区分大小写），然后点「提交验证码并查单」"; isError = false; busy = false
            } else { msg = ch.msg.isEmpty ? "图形验证码加载失败，请重试" : ch.msg; isError = true; busy = false }
            return
        }
        if r.code != 0 { msg = "查询失败：\(r.msg)"; isError = true; busy = false; return }
        let today = OrderAPI.todayKey()
        var unfinished: String? = nil
        for o in r.orders {
            let d = OrderAPI.dateKey(o.addtime)
            guard d == today else { continue }
            if o.status == 1 {
                entitlement.grantUntilMidnight(); success = true; msg = "查单成功！今日已完成订单 #\(o.id) 已核验，视频观看权益已开通至今晚24:00（次日00:00自动失效）。"; isError = false; busy = false; challengeImage = nil; return
            }
            if o.status == 0 || o.status == 2 { unfinished = o.id }
        }
        if r.isNext && page < 5 { busy = false; await run(entitlement: entitlement, page: page + 1, challengeId: "", answer: ""); return }
        if let id = unfinished { msg = "查到今天的订单 #\(id)，但状态还是「待处理/处理中」。等发货完成后再查。"; isError = true }
        else { msg = "没有查到今天的已完成订单。请确认：① 已在红丸俱乐部付款并完成发货；② 手机号/订单号与取卡密码正确；③ 只认今天订单，昨天及以前不算。"; isError = true }
        busy = false
    }
}

struct OrderUnlockView: View {
    @EnvironmentObject var entitlement: EntitlementStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = OrderViewModel()

    var body: some View {
        ZStack {
            HugoTheme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("查单自动开通").font(.system(size: 26, weight: .heavy)).foregroundColor(HugoTheme.gold)
                        Spacer()
                        Button("关闭") { dismiss() }.foregroundColor(HugoTheme.sub)
                    }.padding(.top, 8)
                    Text("今日下单产品并完成发货后，用下单手机号或订单号 + 取卡密码查单。只认今天已完成订单，开通后视频观看到今晚24:00，次日自动失效；本 iOS 版不含 VPN/节点功能。").font(.system(size: 13)).foregroundColor(HugoTheme.sub).lineSpacing(3)

                    HStack(spacing: 8) {
                        modeButton("手机号查单", "0"); modeButton("17位订单号", "1")
                    }
                    TextField("", text: $vm.qq, prompt: Text(vm.type == "0" ? "下单时填写的手机号" : "17位订单号").foregroundColor(HugoTheme.sub))
                        .keyboardType(vm.type == "0" ? .phonePad : .asciiCapable).autocapitalization(.none).disableAutocorrection(true)
                        .foregroundColor(HugoTheme.text).padding(.horizontal, 14).frame(height: 48).background(HugoTheme.panel2).cornerRadius(12)
                    SecureField("", text: $vm.pass, prompt: Text("取卡密码（下单时设置的密码）").foregroundColor(HugoTheme.sub))
                        .foregroundColor(HugoTheme.text).padding(.horizontal, 14).frame(height: 48).background(HugoTheme.panel2).cornerRadius(12)

                    if let img = vm.challengeImage {
                        VStack(spacing: 8) {
                            Text("网站图形验证码").font(.system(size: 13, weight: .bold)).foregroundColor(HugoTheme.gold)
                            Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 84).background(Color.white).cornerRadius(8)
                            TextField("图中字符（不区分大小写）", text: $vm.answer).autocapitalization(.allCharacters).disableAutocorrection(true).foregroundColor(HugoTheme.text).padding(.horizontal, 14).frame(height: 46).background(HugoTheme.panel2).cornerRadius(12)
                            Button { Task { await vm.submitCaptcha(entitlement: entitlement) } } label: {
                                Text(vm.busy ? "正在验证…" : "提交验证码并查单").font(.system(size: 15, weight: .bold)).frame(maxWidth: .infinity)
                            }.buttonStyle(GoldButtonStyle()).disabled(vm.busy)
                        }.padding(12).darkCard()
                    }

                    Button { Task { await vm.begin(entitlement: entitlement) } } label: {
                        Text(vm.busy ? "正在查询…" : (vm.success ? "已开通 · 可返回看视频" : "查单自动开通")).font(.system(size: 17, weight: .bold)).frame(maxWidth: .infinity)
                    }.buttonStyle(GoldButtonStyle()).disabled(vm.busy).opacity(vm.busy ? 0.6 : 1)

                    Text(vm.msg).font(.system(size: 13.5, weight: .medium)).foregroundColor(vm.success ? Color(hex: 0x5CF2B6) : (vm.isError ? Color(hex: 0xFF8A9A) : Color(hex: 0xFFE08A))).lineSpacing(3).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(HugoTheme.panel).cornerRadius(12)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("规则").font(.system(size: 14, weight: .bold)).foregroundColor(HugoTheme.gold)
                        Text("① 只认当天已完成（status=1）的订单；昨天、待处理、处理中、退款/异常都不算。\n② 查单成功同时只开通视频观看至今晚24:00，次日00:00失效；不开启任何代理或节点。\n③ 未开通每天免费看10分钟，次日重置；开通期间不扣免费时长。\n④ 取卡密码是下单时填写的查询密码，不是网站登录密码。\n⑤ 查询频繁被限流时等1分钟再试；图形验证码每次重新获取。").font(.system(size: 12.5)).foregroundColor(HugoTheme.sub).lineSpacing(3)
                    }.padding(12).darkCard()
                    if vm.success { Button("返回首页看视频") { dismiss() }.buttonStyle(GoldButtonStyle()).frame(maxWidth: .infinity).padding(.top, 4) }
                }.padding(.horizontal, 18).padding(.bottom, 24)
            }
        }.preferredColorScheme(.dark)
    }

    private func modeButton(_ title: String, _ value: String) -> some View {
        Button { vm.type = value } label: {
            Text(title).font(.system(size: 14, weight: vm.type == value ? .bold : .medium)).foregroundColor(vm.type == value ? Color(hex: 0x1B1300) : HugoTheme.text).frame(maxWidth: .infinity).padding(.vertical, 10).background(vm.type == value ? HugoTheme.gold : HugoTheme.panel2).cornerRadius(11)
        }
    }
}
