import SwiftUI
import AVKit
import Combine

/// 原版播放器的 iOS 对应骨架：AVPlayer 播放 HLS；播放中每秒累计免费10分钟；今日开通用户不扣时长。
struct PlayerView: View {
    let item: MediaItem
    @EnvironmentObject var entitlement: EntitlementStore
    @Environment(\.dismiss) private var dismiss
    @State private var player = AVPlayer()
    @State private var blocked = false
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 12) {
                HStack {
                    Button { dismiss() } label: { Label("返回", systemImage: "chevron.left").foregroundColor(HugoTheme.gold) }
                    Spacer()
                    Text(item.title).foregroundColor(.white).font(.system(size: 16, weight: .bold)).lineLimit(1)
                    Spacer()
                    if entitlement.isTodayActive {
                        Text("今日已开通").font(.system(size: 12, weight: .bold)).foregroundColor(Color(hex: 0x5CF2B6))
                    } else {
                        Text("免费剩余 \(entitlement.clock(entitlement.freeRemaining))").font(.system(size: 12, weight: .bold)).foregroundColor(Color(hex: 0xFFE08A))
                    }
                }.padding(.horizontal, 16).padding(.top, 8)
                VideoPlayer(player: player).aspectRatio(9.0 / 16.0, contentMode: .fit).background(Color.black)
                Text(item.subtitle).font(.system(size: 14)).foregroundColor(HugoTheme.sub)
                Spacer()
                Text("每天免费观看 10 分钟 · 网站今日已完成订单查单开通后可看到当晚24:00").font(.system(size: 12)).foregroundColor(HugoTheme.sub).multilineTextAlignment(.center).padding(.horizontal, 20)
            }
            if blocked {
                Color.black.opacity(0.82).ignoresSafeArea()
                VStack(spacing: 12) {
                    Text("今日免费额度已用完").font(.system(size: 24, weight: .heavy)).foregroundColor(.white)
                    Text("购买网站产品并完成发货后，回到首页打开红丸俱乐部入口，使用查单自动开通，视频+权益当天24:00前有效。").font(.system(size: 14)).foregroundColor(HugoTheme.sub).multilineTextAlignment(.center)
                    Button("关闭播放") { dismiss() }.buttonStyle(GoldButtonStyle())
                }.padding(24)
            }
        }
        .onAppear {
            if !item.playUrl.isEmpty, let u = URL(string: item.playUrl) { player.replaceCurrentItem(with: AVPlayerItem(url: u)); player.play() }
        }
        .onDisappear { player.pause() }
        .onReceive(timer) { _ in
            guard !blocked else { return }
            if player.timeControlStatus == .playing {
                entitlement.consumeFree(1)
                if !entitlement.canWatch { player.pause(); blocked = true }
            }
        }
    }
}
