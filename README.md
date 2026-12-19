# 黄果播放器 · iOS 越狱版（工程骨架 v0.1）

> 这是按安卓 v1.8.2 功能做的 iOS 原生 SwiftUI 工程第一步。**当前 Windows 机器没有 macOS/Xcode/swiftc，这里只写好了源码，尚未编译，也没有产出的 IPA。** 需要 Mac 或云 Mac 用 Xcode 编译。

## 已剔除：所有 VPN / 代理功能

本 iOS 工程不包含、不引用以下任何内容：

- 免费英国 Shadowsocks 节点、CF-StarRing VLESS 极速节点
- VPN 自动连接、开关、线路选择、节点状态页
- 极速 VPN 推荐弹窗、免费 VPN 提醒横幅
- 订单号/激活码永久节点授权（VpnTunnel、VpnPass、libsingbox.so 均不移植）
- NetworkExtension、Packet Tunnel、任何代理配置或 entitlements

联网只用于普通的 HTTPS 请求（首页广告、后续同步与查单、HLS 视频播放），按越狱机普通 App 权限运行，不申请特殊 VPN 权限。

## 当前已写好的部分

| 文件 | 内容 |
|---|---|
| `project.yml` | XcodeGen 工程定义，target `HugoPlayerJB`，bundle id `com.huguoplayer.ios.jb`，iOS15+，iPhone，关闭签名 |
| `HugoPlayerJB/HugoApp.swift` | SwiftUI `@main` 入口 |
| `HugoPlayerJB/Theme.swift` | 黑金主题色板、金色渐变按钮、暗色卡片样式 |
| `HugoPlayerJB/Models.swift` | `MediaKind / MediaItem / PromoProduct` 数据模型；主推产品 He-Bot天卡¥20、GS天卡¥21（需配合FF）、鲨鱼天卡¥5起 |
| `HugoPlayerJB/Store.swift` | 首页状态、分类筛选、搜索、同步状态框架（真实同步抓取/解析暂未移植） |
| `HugoPlayerJB/EntitlementStore.swift` | 视频权益本地状态：每日免费10分钟、跨天重置、今日开通到期时间、当地下一个零点计算 |
| `HugoPlayerJB/ContentView.swift` | 原生首页骨架：金色标题栏、立即同步按钮、红丸俱乐部广告横幅、分类标签、搜索框、三列封面网格、空状态说明；不含 VPN 横幅或弹窗 |
| `HugoPlayerJB/PlayerView.swift` | AVPlayer 播放 HLS 的骨架；播放中每秒扣减免费时长，免费10分钟用完暂停并提示，今日已开通不扣时长 |
| `build_jailbreak_ipa.sh` | macOS 上生成工程、xcodebuild 无签名编译、可选 ldid 伪签名并打包 Payload/*.app 成 IPA |

## 还没做的部分（下一步）

1. **p389 同步引擎**：把安卓 `SyncEngine.java / SyncStore.java` 的请求、HTML 解析、VIP 多轮抽样收敛、封面缓存完整移植为 Swift `URLSession + actor`；当前 `HugoStore.sync()` 只维护状态，不伪造数据。
2. **真实视频源**：原安卓 App 依赖原版 `PlayerActivity` 的播放 URL/选集/直播解析；iOS 需要把条目解析出的 m3u8 与选集 json 接上 `AVPlayer`，并处理 HLS 自定义头、失败重试、自动下一集、直播。
3. **查单开通**：把 `OrderApi` 两接口（`act=query`、`act=query_challenge`）用 Swift `URLSession` 移植，验证码 PNG base64 弹窗显示，成功调用 `EntitlementStore.grantUntilMidnight()`。当前只有权益存储，没有查询界面。
4. **广告/支付页面**：安卓有启动全屏红丸广告、开卡页等；iOS 当前只有首页红丸广告横幅和产品推荐模型，完整广告页待补。
5. 在 Mac 上编译、修 Swift 编译错误、模拟器验收、真机/越狱机签名安装实测。以上代码未经编译器验证，不应当作已完成可运行成品。

## 在 Mac 上编译

```bash
brew install xcodegen
# 如需越狱机无 AppSync 也可直接安装，再装 ldid：brew install ldid
cd ios_jailbreak
bash build_jailbreak_ipa.sh
```

输出：`ios_jailbreak/build/HugoPlayerJB-jailbreak.ipa`（未签名/ldid伪签）。工程未申请任何付费开发者权限或 NetworkExtension entitlement。

## 不用自己的 Mac：GitHub Actions 云编译

工程已带 `.github/workflows/build-ios.yml`，每次 push 到 main/master 或手动点 Run workflow，都会在 GitHub 提供的 macOS 云机器上安装 XcodeGen/ldid、编译并上传 IPA 为 Actions artifact（保留14天）。

1. 注册/登录 GitHub，新建一个仓库（公开仓库的 macOS runner 分钟不计费；私有仓库 macOS 分钟按 GitHub 当前计费规则扣额度）。
2. 把本目录**里面的内容**上传到仓库根目录，确保仓库里能看到 `.github/workflows/build-ios.yml`、`project.yml`、`HugoPlayerJB/`、`build_jailbreak_ipa.sh`。
3. 打开仓库 Actions 页 → 选 `Build Jailbreak iOS IPA` → Run workflow；或 push 后自动运行。
4. 构建完点进这次运行，页面底部 Artifacts 下载 `HugoPlayerJB-jailbreak-ipa`，解压得到 `HugoPlayerJB-jailbreak.ipa`。
5. 注意：当前源码尚未经过任何 Xcode 编译，第一次云端构建很可能会在 Swift 编译阶段报错；需要根据 Actions 日志逐项修复后再下载可用 IPA。Artifact 是无签名/ldid 伪签的越狱包，普通未越狱手机装不了。

## 越狱机安装

- 已装 AppSync Unified/Filza：把 IPA 传到手机，用 Filza 点开安装或 `ipainstaller HugoPlayerJB-jailbreak.ipa`。
- TrollStore：支持的系统可把 IPA 分享给 TrollStore 安装。
- 普通未越狱手机：此无签名包不能安装。

## 云构建记录（2026-12-20）

- 仓库：https://github.com/449182772/huguoplayer-ios-jb （Public，main）
- Actions run 50542751810：build-unsigned-ipa 成功（1m22s）。
- 产物：dist/cloud/HugoPlayerJB-jailbreak.ipa，128,086字节，SHA-256 AC875513586DED4BA747AB0A2B703E3B37C25C845965C772E84568F6CB867A16。
- 结构校验：Payload/HugoPlayerJB.app/HugoPlayerJB（Mach-O arm64，547,200字节）+ Info.plist；Bundle com.huguoplayer.ios.jb，版本1.0.0；zip完整性通过。
- 注意：这是能安装的界面/权益骨架v0.1，真实p389同步和视频源尚未移植，安装后为空数据页；不含任何VPN/代理功能。

