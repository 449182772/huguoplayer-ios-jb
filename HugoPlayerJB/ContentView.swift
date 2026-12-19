import SwiftUI

struct ContentView: View {
    @StateObject private var store = HugoStore()
    @StateObject private var entitlement = EntitlementStore()
    @State private var showPlayer = false
    @State private var showOrder = false
    @State private var picked: MediaItem?

    private let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ZStack {
            HugoTheme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 12) {
                    header
                    adBanner
                    orderBar
                    categoryTabs
                    searchBar
                    if store.filtered.isEmpty { emptyState } else {
                        LazyVGrid(columns: cols, spacing: 14) {
                            ForEach(store.filtered) { it in
                                Button { picked = it; showPlayer = true } label: { card(it) }.buttonStyle(.plain)
                            }
                        }
                    }
                    Text(store.statsLine).font(.system(size: 12)).foregroundColor(HugoTheme.sub).multilineTextAlignment(.center).padding(.top, 4)
                }
                .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .task { await store.sync() }
        .task { await store.livePoll() }
        .sheet(isPresented: $showOrder) { OrderUnlockView().environmentObject(entitlement) }
        .sheet(isPresented: $showPlayer) {
            if let it = picked { PlayerView(item: it).environmentObject(entitlement) }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("黄果播放器").font(.system(size: 30, weight: .heavy)).foregroundColor(HugoTheme.gold)
            Spacer()
            Text("实时同步版").font(.system(size: 12, weight: .bold)).foregroundColor(HugoTheme.gold)
                .padding(.horizontal, 9).padding(.vertical, 6).background(Color(hex: 0x232B3B)).cornerRadius(14)
            Button { Task { await store.sync() } } label: {
                Text(store.syncing ? "同步中…" : "立即同步").font(.system(size: 13, weight: .bold)).foregroundColor(HugoTheme.gold)
                    .padding(.horizontal, 12).padding(.vertical, 7).background(Color(hex: 0x232B3B)).cornerRadius(16)
            }
        }
    }

    private var adBanner: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("广告 · RED PILL CLUB 红丸俱乐部").font(.system(size: 11, weight: .bold)).foregroundColor(HugoTheme.gold)
                Text("只卖能打的硬核上分装备").font(.system(size: 20, weight: .heavy)).foregroundColor(.white)
                Text("LOL 天卡严选 · He-Bot ¥20/天 · 本期加推 GS天卡 ¥21/天").font(.system(size: 12.5)).foregroundColor(Color(hex: 0xFFE2C4))
                Text(entitlement.isTodayActive ? "● 今日已开通视频权益 · 至24:00" : "每日免费 \(entitlement.clock(entitlement.freeRemaining)) / 10:00 · 点开卡查看说明")
                    .font(.system(size: 12, weight: .bold)).foregroundColor(entitlement.isTodayActive ? Color(hex: 0x5CF2B6) : Color(hex: 0xFFFFD0))
            }
            Spacer(minLength: 0)
            Button { UIApplication.shared.open(PromoCatalog.shopURL) } label: {
                Text("开卡\n抢购 ›").font(.system(size: 13, weight: .bold)).foregroundColor(Color(hex: 0x2A1200)).multilineTextAlignment(.center)
                    .padding(.horizontal, 10).padding(.vertical, 10)
                    .background(LinearGradient(colors: [Color(hex: 0xFFE08A), Color(hex: 0xFFB347)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .cornerRadius(12)
            }
        }
        .padding(14)
        .background(LinearGradient(colors: [Color(hex: 0xC11432), Color(hex: 0x7B1028), Color(hex: 0x26101C)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .cornerRadius(16).overlay(RoundedRectangle(cornerRadius: 16).stroke(HugoTheme.gold.opacity(0.4), lineWidth: 1))
    }

    private var categoryTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(MediaKind.allCases) { k in
                    Button { store.selected = k } label: {
                        Text(k.title).font(.system(size: 14, weight: store.selected == k ? .bold : .medium))
                            .foregroundColor(store.selected == k ? Color(hex: 0x171300) : HugoTheme.text)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(store.selected == k ? HugoTheme.gold : HugoTheme.panel2).cornerRadius(18)
                    }
                }
            }
        }
    }

    private var orderBar: some View {
        Button { showOrder = true } label: {
            HStack(spacing: 8) {
                Text(entitlement.isTodayActive ? "● 今日视频权益已开通 · 有效至今晚24:00" : "已购买？点这里查单自动开通 →")
                    .font(.system(size: 14, weight: .bold)).foregroundColor(entitlement.isTodayActive ? Color(hex: 0x5CF2B6) : Color(hex: 0x1B1300))
                Spacer()
                Text(entitlement.isTodayActive ? "续查" : "今日订单").font(.system(size: 11.5, weight: .bold)).foregroundColor(entitlement.isTodayActive ? Color(hex: 0x5CF2B6) : Color(hex: 0x1B1300)).padding(.horizontal, 8).padding(.vertical, 4).overlay(RoundedRectangle(cornerRadius: 8).stroke(entitlement.isTodayActive ? Color(hex: 0x5CF2B6) : Color(hex: 0x1B1300), lineWidth: 1))
            }.padding(.horizontal, 14).padding(.vertical, 12)
            .background(entitlement.isTodayActive ? AnyView(HugoTheme.panel) : AnyView(LinearGradient(colors: [Color(hex: 0xFFE08A), Color(hex: 0xFFB347)], startPoint: .leading, endPoint: .trailing))).cornerRadius(14)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(HugoTheme.gold.opacity(0.5), lineWidth: entitlement.isTodayActive ? 1 : 0))
        }.buttonStyle(.plain)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            TextField("", text: $store.search, prompt: Text("搜索本地全库：剧名 / 标签 / 编号").foregroundColor(HugoTheme.sub))
                .foregroundColor(HugoTheme.text).padding(.horizontal, 14).frame(height: 46).background(HugoTheme.panel2).cornerRadius(14)
            Text("搜索").font(.system(size: 15, weight: .bold)).foregroundColor(Color(hex: 0x1B1300)).padding(.horizontal, 16).frame(height: 46).background(HugoTheme.gold).cornerRadius(14)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "play.rectangle.on.rectangle").font(.system(size: 44)).foregroundColor(HugoTheme.gold.opacity(0.85))
            Text("黄果播放器 · iOS 越狱版").font(.system(size: 19, weight: .bold)).foregroundColor(HugoTheme.text)
            Text("第一阶段原生工程骨架已建立\n当前版本不含任何代理/节点功能").font(.system(size: 13.5)).foregroundColor(HugoTheme.sub).multilineTextAlignment(.center)
            Text(store.status).font(.system(size: 12.5)).foregroundColor(Color(hex: 0xFFE08A)).multilineTextAlignment(.center).padding(.top, 2)
            Text("下一步：移植 p389 数据同步解析、封面缓存、HLS 播放与查单开通").font(.system(size: 12)).foregroundColor(HugoTheme.sub.opacity(0.85)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 42).padding(.horizontal, 18).darkCard()
    }

    private func card(_ it: MediaItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x101724))
                if it.kind == "live" {
                    LinearGradient(colors: [Color(hex: 0x241046), Color(hex: 0x0B1020)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    VStack(spacing: 5) {
                        Image(systemName: "tv").font(.system(size: 36)).foregroundColor(HugoTheme.gold)
                        Text("AI TV").font(.system(size: 18, weight: .heavy)).foregroundColor(.white)
                        HStack(spacing: 4) { Circle().fill(Color(hex: 0xFF3B55)).frame(width: 7, height: 7); Text(store.liveOn ? "LIVE · 在线 \(store.online)" : "直播频道").font(.system(size: 10.5, weight: .bold)).foregroundColor(HugoTheme.gold) }
                    }
                } else if let u = URL(string: it.cover) { AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { ProgressView().tint(HugoTheme.gold) } }
            }
            .frame(height: 150).clipped().cornerRadius(10)
            Text(it.title).font(.system(size: 14, weight: .medium)).foregroundColor(HugoTheme.text).lineLimit(2)
            Text(it.subtitle).font(.system(size: 11.5)).foregroundColor(HugoTheme.sub).lineLimit(1)
        }
    }
}
