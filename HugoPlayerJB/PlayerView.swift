import SwiftUI
import AVKit
import Combine

/// 原生 AVPlayer 播放：AI短剧按 slug+集数拼 vv.199688.cc 的 HLS；抖阴+/走光/VIP 直接播放解析出的 m3u8/视频地址。
/// 播放中每秒累计免费10分钟；今日已完成订单查单开通后不扣时长，当晚24:00自动失效。无任何 VPN/代理逻辑。
struct PlayerView: View {
    let item: MediaItem
    @EnvironmentObject var entitlement: EntitlementStore
    @Environment(\.dismiss) private var dismiss
    @State private var player = AVPlayer()
    @State private var blocked = false
    @State private var showOrder = false
    @State private var ep = 1
    @State private var errorText = ""
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var currentURL: String {
        if item.kind == "ai" { return SyncParser.aiPlayURL(id: item.id, episode: ep) }
        return item.playUrl
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 10) {
                HStack {
                    Button { dismiss() } label: { Label("返回", systemImage: "chevron.left").foregroundColor(HugoTheme.gold) }
                    Spacer()
                    Text(item.title).foregroundColor(.white).font(.system(size: 16, weight: .bold)).foregroundColor(HugoTheme.text).lineLimit(1)
                    Spacer()
                    if entitlement.isTodayActive { Text("今日已开通").font(.system(size: 12, weight: .bold)).foregroundColor(Color(hex: 0x5CF2B6)) }
                    else { Text("免费剩余 \(entitlement.clock(entitlement.freeRemaining))").font(.system(size: 12, weight: .bold)).foregroundColor(Color(hex: 0xFFE08A)) }
                }.padding(.horizontal, 16).padding(.top, 8)

                ZStack {
                    VideoPlayer(player: player).aspectRatio(9.0 / 16.0, contentMode: .fit).background(Color.black)
                    if !errorText.isEmpty {
                        VStack(spacing: 10) {
                            Text(errorText).font(.system(size: 13)).foregroundColor(Color(hex: 0xFF9AA8)).multilineTextAlignment(.center)
                            Button("重试播放") { load() }.buttonStyle(GoldButtonStyle())
                        }.padding(16).background(Color.black.opacity(0.8)).cornerRadius(14)
                    }
                }

                if item.kind == "ai" {
                    Text("黄果短剧 · 共 \(item.episodes) 集 · 当前第 \(ep) 集").font(.system(size: 12.5, weight: .bold)).foregroundColor(HugoTheme.gold)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(1...max(1, item.episodes), id: \.self) { n in
                                Button { ep = n; load() } label: {
                                    Text("第\(n)集").font(.system(size: 12.5, weight: n == ep ? .bold : .medium)).foregroundColor(n == ep ? Color(hex: 0x1B1300) : HugoTheme.text).padding(.horizontal, 10).padding(.vertical, 7).background(n == ep ? HugoTheme.gold : HugoTheme.panel2).cornerRadius(10)
                                }
                            }
                        }.padding(.horizontal, 14)
                    }.frame(height: 38)
                } else {
                    Text(item.kind == "live" ? "AI TV 实时直播 · HLS滑窗 · 自动跟播" : (item.kind == "short" ? "抖阴+短视频 · 站点 HLS 代理" : (item.kind == "tk" ? "走光漏点 · HLS直连" : "VIP精品 · 直连 m3u8"))).font(.system(size: 12.5, weight: .bold)).foregroundColor(HugoTheme.gold)
                }
                Text(item.subtitle).font(.system(size: 13)).foregroundColor(HugoTheme.sub).lineLimit(2).padding(.horizontal, 16)
                Spacer(minLength: 4)
                Text("每天免费观看10分钟 · 今日已完成订单查单开通后看到当晚24:00；本版不含 VPN 功能").font(.system(size: 11.5)).foregroundColor(HugoTheme.sub).multilineTextAlignment(.center).padding(.horizontal, 20).padding(.bottom, 8)
            }
            if blocked && !entitlement.isTodayActive {
                Color.black.opacity(0.9).ignoresSafeArea()
                VStack(spacing: 14) {
                    Text("今日免费10分钟已用完").font(.system(size: 23, weight: .heavy)).foregroundColor(.white).multilineTextAlignment(.center)
                    Text("在红丸俱乐部购买网站产品并完成发货后，回到这里点「查单自动开通」，用下单手机号或订单号 + 取卡密码查询。只认今天已完成订单，视频开通到今晚24:00，次日失效。").font(.system(size: 14)).foregroundColor(HugoTheme.sub).multilineTextAlignment(.center).lineSpacing(3)
                    Button("已购买 · 去查单自动开通") { player.pause(); showOrder = true }.buttonStyle(GoldButtonStyle())
                    Button("关闭播放") { dismiss() }.foregroundColor(HugoTheme.sub)
                }.padding(24)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { entitlement.rollDayIfNeeded(); ep = 1; load() }
        .onDisappear { player.pause() }
        .sheet(isPresented: $showOrder) { OrderUnlockView().environmentObject(entitlement) }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { note in
            guard let ended = note.object as? AVPlayerItem, ended === player.currentItem else { return }
            if item.kind == "ai" && ep < item.episodes { ep += 1; load() }
        }
        .onReceive(timer) { _ in
            if let err = player.currentItem?.error, player.timeControlStatus != .playing { errorText = "播放失败：\(err.localizedDescription)\n可试试点重试或换一集"; return }
            if blocked && entitlement.isTodayActive { blocked = false; player.play(); return }
            guard !blocked else { return }
            if player.timeControlStatus == .playing {
                entitlement.consumeFree(1)
                if !entitlement.canWatch { player.pause(); blocked = true }
            }
        }
    }

    private func load() {
        errorText = ""; player.pause()
        guard !currentURL.isEmpty, let u = URL(string: currentURL) else { errorText = "没有可用的播放地址"; return }
        let asset = AVURLAsset(url: u, options: ["AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": OrderAPI.ua, "Referer": "https://p389.com/"]])
        let it = AVPlayerItem(asset: asset); player.replaceCurrentItem(with: it); player.play()
    }
}
