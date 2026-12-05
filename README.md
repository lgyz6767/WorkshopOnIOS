# 工坊下载 WorkshopOnIOS

[![build-ipa-15](https://github.com/lgyz6767/WorkshopOnIOS/actions/workflows/build-ipa-15.yml/badge.svg)](https://github.com/lgyz6767/WorkshopOnIOS/actions/workflows/build-ipa-15.yml)
[![license](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

[WorkshopOnAndroidDownloader](https://github.com/Apricityx/WorkshopAndroidDownloader) 的原生 iOS 移植版本。
用 Swift 重写了 Android 端的 Steam 协议层、下载引擎与 Jetpack Compose 界面，不依赖 Android 运行环境，也不使用 WebView 套壳。

- 目标平台：iPhone / iPad，iOS 15.0+
- 目标机型（已验证的编译目标）：iPhone 7 / iOS 15.8.7 / Dopamine rootless（arm64）
- Bundle ID：`top.apricityx.workshoponios`

## 功能

1. **游戏库**：手动添加 AppID，内置 10 个常见创意工坊游戏（杀戮尖塔、环世界、GMod、天际线、饥荒联机、壁纸引擎、僵尸毁灭工程、潜渊症、L4D2、泰拉瑞亚）。
2. **浏览工坊**：与 Android 原版一致的排序方式（热门 / 最新发布 / 最近更新 / 订阅最多）与热门时间窗（今日 / 本周 / 30 天 / 3 个月 / 6 个月 / 1 年 / 全部时间），支持关键词搜索、滚动自动加载更多，直接显示缩略图与文件大小。
3. **模组详情**：标题、作者、简介、订阅/收藏/浏览量、最后更新时间，一键下载并原地显示进度。
4. **下载引擎**：
   - 匿名 Steam CM 登录 → `PublishedFile.GetDetails` 取 `hcontent_file` / `file_url`
   - `GetManifestRequestCode` → CDN 取 depot key → 解密 depot 清单
   - 区块并发下载（1–8 可调，默认 4），支持 `VZa`(VZip) / `VSZa`(zstd) / zip / 明文四种编码
   - Valve Adler32 校验、AES-ECB 取 IV + AES-CBC/PKCS7 解密、自动重试
   - 多文件条目按清单的目录结构落盘，保留原始扩展名
5. **下载中心**：排队、暂停（取消）、重试、删除，失败原因中文提示。
6. **模组库**：按游戏分组浏览已下载模组，查看文件清单，调用系统分享导出。
7. **设置**：可选 Steam 账号登录（保存刷新令牌，不保存密码）、并发数、内容语言、存储路径、文件 App 访问。
8. **文件访问**：已开启 `UIFileSharingEnabled` 与 `LSSupportsOpeningDocumentsInPlace`，产物在
   `文件 App › 我的 iPhone › 工坊下载 › Workshop › <游戏名> › <模组名>/`。

## 目录结构

```
WorkshopOnIOS/
├── WorkshopOnIOS.xcodeproj/          # Xcode 工程（含共享 Scheme）
├── WorkshopOnIOS/
│   ├── App/WorkshopOnIOSApp.swift    # @main 入口
│   ├── Core/
│   │   ├── Data/                     # AppState（持久化/下载调度）、WorkshopService、AppModels
│   │   ├── Protobuf/                 # 轻量 protobuf 编解码（无第三方依赖）
│   │   ├── Steam/                    # CM 会话、封包、认证、目录/内容服务、机器 ID
│   │   ├── Support/                  # SHA1、CommonCrypto 封装
│   │   └── Workshop/                 # 下载器、清单、区块处理、CDN、zip
│   ├── UI/                           # SwiftUI 界面
│   ├── C/                            # zlib 之外的 zstd 解压 + Crypto shim
│   ├── CLzma/                        # LZMA SDK（7z 解压）
│   ├── Resources/Info.plist
│   └── WorkshopOnIOS-Bridging-Header.h
└── verification/                     # Linux 端到端验证工具（可选，不参与 iOS 构建）
```

## 编译

需要 macOS + Xcode 15 或更新（工程用 Xcode 15 格式书写，Xcode 16 亦可直接打开）。

1. 打开 `WorkshopOnIOS.xcodeproj`。
2. 选中 `WorkshopOnIOS` target → Signing & Capabilities，选择自己的 Team，必要时改 Bundle Identifier。
3. 真机运行：连接 iPhone，选择设备后 Run。
   - 免费账号签名 7 天有效，可用 TrollStore / 自签工具重签。
4. 打包 ipa：`Product → Archive`，或用命令行：

```bash
xcodebuild -project WorkshopOnIOS.xcodeproj -scheme WorkshopOnIOS \
  -configuration Release -sdk iphoneos -archivePath build/WorkshopOnIOS.xcarchive archive
```

不需要 CocoaPods / SwiftPM 依赖，C 源码（zstd、LZMA、shim）已随工程携带，链接系统 `libz`。

如果工程文件在你的 Xcode 版本上打不开，可安装 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 后用同目录的 `project.yml` 重新生成：

```bash
xcodegen generate
```

## 实现说明（与 Android 版的差异）

- **协议层**：Android 版用 OkHttp WebSocket；iOS 版用 `URLSessionWebSocketTask`，封装为 `CmTransport` 协议，便于替换与测试。封包格式保持 4 字节小端 emsg + 4 字节头长 + protobuf 头/体。
- **工坊列表（双通道竞速）**：Android 版抓 `steamcommunity.com/workshop/browse/` 的 HTML / SSR JSON；iOS 版把这套参数与两级解析原样移植（`CommunityWorkshopBrowser`），同时并行跑 CM 的 `PublishedFile.QueryFiles#1`，**谁先返回非空列表就用谁**。
  - 国内网络下社区页常被墙，CM 通道先回；能访问社区页时得到的就是 Android 同款结果。
  - 竞速用**不抛错**的任务组：任一路超时只会记下自己的错误，不会取消另一路（这是 v1.10 踩过的坑）。
  - `query_type` 实测：0/1/3/6/9/10/11/12/13 有数据，2/4/5/7/8 在匿名态稳定返回 0 条，所以排序映射为 热门→3、最新发布→1、最近更新→1（取回后按 `time_updated` 本地倒序）、订阅最多→13。
- **图片**：直接用 `AsyncImage` 拉 `cdn.cloudflare.steamstatic.com` 的 header/preview。
- **解压**：`VZa` 用内置 LZMA SDK，`VSZa` 用 zstd 1.4.x 源码（关闭汇编以兼容 arm64），zip 走自带的小型 ZipArchive。
- **校验**：沿用 Valve 变体 Adler32（初值 0，与 zlib 默认 1 不同），这是能吃下真实清单的关键细节。

## 验证情况

协议层与下载引擎在 Linux（Swift 6.0.3）上用真实网络做过端到端验证：

- 匿名登录真实 CM，拿到 cell / CDN 列表；
- `QueryFiles` 列出真实工坊条目（30 条/页）；
- 下载单文件条目（4678 B，1 区块）与多文件条目（6,354,674 B，8 区块 / 2 文件）并校验通过，产出可用的 `jar` 与 `ModTheSpire.json`。

另外做过两轮静态验证（Linux 上、无 Xcode）：

- **Swift 层全量类型检查**：自制 SwiftUI / Combine / UIKit 桩模块（`verification/linux-typecheck/`），用 Linux Swift 6.0.3 对 Core + Data + UI + App 共 34 个 Swift 文件执行 `swiftc -typecheck`，结果 **0 error**；过程中修掉两处真实问题（`WorkshopError` 分支漏写、`AppState` 的 `static` 属性跨 actor 隔离）。
- **C 层交叉编译**：zstd / LZMA / shim 共 14 个 `.c` 用 `clang -target arm64-apple-ios15.0 -isysroot iPhoneOS17.2.sdk` 编译，全部产出真实的 arm64 Mach-O 目标文件，0 失败。

Swift 层未能真正交叉编译到 iOS 目标，原因是 Linux 工具链不带 ObjC interop，Apple SDK 的 `Foundation` Clang 模块无法构建，这属于工具链限制而非代码问题。

验证工具在 `verification/`，其中 `bridge.py` 是把 WebSocket 桥接成明文 TCP 的调试脚本（Linux 的 swift-corelibs-foundation 不支持 `wss://`，iOS 上不需要它）。

SwiftUI 界面层在无 Xcode 的 Linux 环境无法编译验证，若首次编译出现少量 API 名称差异，按 Xcode 报错微调即可，不影响协议与下载部分。

## 已验证出 IPA

2026-11-29 在 GitHub Actions `macos-15`（Xcode 16）上真实编译通过：

- 第一次编译失败于 `PlatformCrypto.swift`：iOS 上 `CommonCrypto` 不导出 `CCOption` 类型，改为 `UInt32` 已修复。
- 第二次编译成功，产物：`WorkshopOnIOS.ipa`（435 KB，未签名），内部 `Payload/WorkshopOnIOS.app/WorkshopOnIOS` 为 1.09 MB 的 **Mach-O 64-bit arm64** 可执行文件，`MinimumOSVersion = 15.0`。

安装方式（越狱机）：AppSync Unified 直接装 ipa；或 TrollStore；或 `ldid -S` 伪签名后丢进 `/Applications`。

## 液态玻璃与图标

- `UI/Glass.swift`：应用内玻璃表面，`CABackdropLayer` + 私有 `gaussianBlur` 滤镜 + 镜面高光 + 1px 边缘；取不到私有类时自动降级为 `UIBlurEffect(.systemUltraThinMaterial)`，并叠加半透明底色保证可读性。卡片样式由 `CardBackground` 统一走这套。
- 视觉参考 [winaviation-tweaks/liquidass](https://github.com/winaviation-tweaks/liquidass)（CC BY-NC 4.0，非商业使用，已注明）。该 tweak 是注入 SpringBoard/BackBoardd 的系统插件，无法整包内置，这里只复刻其渲染要素。
- 图标：`WorkshopOnIOS/Resources/Assets.xcassets/AppIcon.appiconset`，1024 单尺寸，已由 CI 编译进 `Assets.car`。

## 出 IPA

本机（macOS）一条命令：

```bash
./scripts/build-ipa.sh
```

产物在 `build/WorkshopOnIOS.ipa`，未签名；装了 `ldid` 会自动伪签名，可直接丢给 TrollStore / AppSync / Filza 安装。

也可以把它推到任意 GitHub 仓库，用自带的工作流 `.github/workflows/build-ipa.yml`（macos-14 runner）自动产出 artifact。

## 更新记录

- **v1.11**：列表双通道竞速改为不抛错任务组（修掉「一路超时把另一路一起取消」）；每路独立硬超时；CM 节点列表内存缓存 + 6s 上限，首屏不再长转圈。
- **v1.10**：移植 Android 的 `steamcommunity.com/workshop/browse/` 通道（SSR JSON + 旧版 DOM 两级解析）；加载卡显示已等秒数。
- **v1.9**：修正 `query_type` 映射（3/1/1/13）与空结果自动回退；搜索防抖即时生效；列表上限 90 条；液态模式下降载面板；下载卡显示当前步骤。
- **v1.7**：会话重连（`isLoggedOn` 改判 socket 是否存活）、实时下载速度、按压弹簧形变。
- **v1.4–v1.6**：修横向溢出、透出连接错误、liquidass 可选玻璃开关、液态模式移除内置磨砂层。

## 许可证

本项目基于 [Apache License 2.0](LICENSE) 开源，与上游 Android 版保持一致。

- 上游项目：[Apricityx/WorkshopAndroidDownloader](https://github.com/Apricityx/WorkshopAndroidDownloader)（Apache-2.0），协议常量、排序语义与界面设计基线均来自该项目。
- 玻璃观感参考 [winaviation-tweaks/liquidass](https://github.com/winaviation-tweaks/liquidass)（CC BY-NC 4.0）。该 tweak 是注入 SpringBoard 的系统插件，本仓库**不包含**其任何代码或二进制，仅在运行时通过 `dlsym` 尝试调用其导出符号，取不到即回退到公开 API 实现。

## 限制

- 仅匿名/账号两种公开下载路径；需要「创意工坊物品所有权」或付费内容的条目可能返回失败，这是 Steam 侧的限制。
- 不做后台下载（App 进入后台会暂停），这是 iOS 生命周期限制；如需后台可后续接 `URLSession` 后台传输或 `BGTaskScheduler`。
- 登录流程（Guard 码 / 手机确认）已实现但未在真实账号上实测，首次使用如遇异常可先只用匿名下载。
- 本工具仅用于下载你已拥有游戏的创意工坊内容，请遵守 Steam 订阅协议，不要用于分发受版权保护的内容。
