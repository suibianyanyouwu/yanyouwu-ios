# 言有物 · iOS 版（Liquid Glass / iPhone）

把 Android 版「言有物」改写成的原生 iOS App：把八款游戏 Wiki 与《毛泽东选集》全文（共 47,341 个词条 / 272,046 个片段）装进一台 iPhone，检索、生成全部在设备本地完成，**完全离线、数据不出设备**。

- 原生 **SwiftUI**（最低 iOS 26.0，仅 iPhone 竖屏），不再使用 WebView / 本地 HTTP 服务；
- 界面全面采用 **iOS 26 Liquid Glass**（`glassEffect` / `GlassEffectContainer` / 玻璃按钮），遵循 Apple HIG；
- 检索：系统 `libsqlite3` 直接只读打开内置 `kb.sqlite`（FTS5 + bm25，排序与加权规则与 Android 版一致）；
- 生成：C 桥接（`LlamaBridge.cpp`）调用内置的 llama.cpp，三档 GGUF 模型任选，采样参数与 Android 版完全一致；
- 知识库与模型直接留在 App 包里 **mmap** 加载，首次启动无需解压 / 拷贝。

---

## 一、与 Android 版的功能对照

| 功能 | Android 版 | iOS 版 |
| --- | --- | --- |
| 知识库问答（Wiki 模式） | FTS5 + 标题 / 别名加权检索 → 提示词 → 流式回答 | 相同算法（`RAGEngine.swift` 逐行移植自 `Engine.java`），NDJSON 流改为 Swift 回调 |
| AI 闲聊（不查资料） | `talk` 模式 | 相同（`Prompts.talkSystem`） |
| 深度思考开关 | `/no_think` 控制 `<think>` | 相同（`think` 开关 + 可折叠「思考过程」框） |
| 三档本地模型 | Qwen3.5-2B（默认）/ Qwen3-1.7B / Qwen3.5-0.8B | 相同三档，`ModelSheet` 卡片切换（后台加载，加载完再释放旧模型） |
| 引用来源 | 回答下方来源按钮 → 弹层查看片段 → 跳全文 | 玻璃胶囊「引用 N」→ `SourcesSheet`（medium / large 两档 detent）→「全文」直达阅读器 |
| 图书馆 | 分区标签 + 词条列表 + 分页 60 条 + 搜索 | 相同；搜索改用系统 `.searchable`，毛选支持卷次切换、全书总览、篇目编号 |
| 阅读器 | 标题 / 目录 / 正文（标题、表格、副题、日期、分节、注释） | 相同解析规则（`ArticleParser`），新增可折叠「本篇目录」与一键跳转分节 |
| 历史对话 | `history.json`（50 会话 × 60 轮） | 相同 JSON 结构，存于 `Application Support/history.json`，可与 Android 版互相拷贝 |
| 清空历史 | 二次确认 | 相同（3 秒内再点一次） |
| 启动随机毛选语句 | 31 句，不连续重复 | 相同（`GameCatalog.quotes`，索引存 `UserDefaults`） |
| 从阅读器「问AI」 | 模板提问并返回对话页 | 相同（`《篇名》主要讲了什么？`） |
| 复制回答 / 复制全文 | 复制到剪贴板 + 提示 | 相同（`UIPasteboard` + 玻璃 Toast） |
| 字体徽记 | 柳建毛草（SIL OFL 1.1） | 相同，已放进 `Resources/Fonts`（附 `OFL.txt`） |

---

## 二、系统要求

- **iPhone**，iOS 26 或更高（Liquid Glass API 所需）；仅竖屏，`TARGETED_DEVICE_FAMILY = 1`；
- 建议 **iPhone 15 Pro 及以上（8 GB 内存）**：默认 2B 模型 + 4096 上下文加载后常驻约 1.3–1.7 GB；
  4 GB 内存的老机型可切到「Qwen3.5-0.8B」（`模型` 页第一档以下）以降低内存压力；
- App 安装后约 **3.4 GB**（知识库 533 MB + 三档模型 2.9 GB + 代码与资源），安装包同为约 3.4 GB；
- 构建需要：**macOS + Xcode 26（含 iOS 26 SDK）**、`cmake`（`brew install cmake`）、网络（仅编译 llama.cpp 时克隆源码）。

> 为什么安装包这么大：这是完全离线的本地知识库 + 端侧大模型应用，三档模型与整份知识库都必须随包携带，
> 与 Android 版（APK 约 3.4 GB）一致。

---

## 三、工程结构

```
YanYouWu-iOS/
├── .github/workflows/ios-build.yml  GitHub Actions 云构建：macos-26 上编译 → 未签名 IPA（没有 Mac 时用）
├── YanYouWu.xcodeproj/            Xcode 工程（objectVersion 77，同步文件夹，无需手动添加文件）
│   └── xcshareddata/xcschemes/YanYouWu.xcscheme
├── Config/Info.plist              UIAppFonts、仅竖屏、LaunchBackground、中文为开发语言等
├── YanYouWu/                      ← 同步文件夹：所有新增 .swift 自动进入编译
│   ├── App/                       YanYouWuApp（@main）、AppModel（@Observable 全局状态）、RootView
│   ├── Design/                    Theme（品牌色板 / 动态色 / Liquid Glass 便捷写法）、Components
│   ├── Engine/                    RAGEngine、KnowledgeBase、LocalLLM、Prompts、Tokenizer、TextParsing、
│   │                              EnginePaths、LlamaBridge.h/.cpp、YanYouWu-Bridging-Header.h
│   ├── Models/                    ChatModels、LibraryModels、GameCatalog、ModelSpec
│   ├── Features/Chat/             ChatScreen、TopBar、WelcomeHero、MessageViews、Composer、SourcesSheet、LaunchView
│   ├── Features/Drawer/           LibraryDrawer（左侧抽屉：AI 闲聊 / 图书馆 / 历史对话）
│   ├── Features/Library/          LibraryView（图书馆 + 搜索）、ReaderView（阅读器 + 目录）
│   ├── Features/Models/           ModelSheet（三档模型切换）
│   ├── Features/History/          ConversationStore（history.json）
│   └── Resources/                 Assets.xcassets（AppIcon / AccentColor / LaunchBackground / game-*.imageset）、Fonts
├── EngineAssets/                  知识库与模型（由 embed_assets.sh 拷进 App 包 Engine/，不入 git）
├── Frameworks/                    setup_engine.sh 的产物：include/*.h、LLama.xcframework
├── scripts/
│   ├── setup_engine.sh            编译 llama.cpp（iphoneos + iphonesimulator）→ Frameworks/LLama.xcframework
│   ├── sync_assets.sh             从 Android 工程同步 kb.sqlite / 三档模型 / version.txt
│   ├── embed_assets.sh            Xcode 构建阶段脚本：把 EngineAssets 嵌进 App 包
│   ├── build_ipa.sh               命令行 Archive + 导出 IPA（有 Mac 时可选）
│   ├── make_full_ipa.py           Windows/任意系统：把未签名 IPA 与 EngineAssets 合成完整 IPA（无 Mac 流程第 2 步）
│   └── make_icon.py               App 图标生成脚本（Pillow，已生成 AppIcon-1024.png）
└── README_IOS.md
```

### 运行时数据流

```
用户提问
  → AppModel.ask()（@MainActor）
  → RAGEngine.chat()（串行队列 com.yanyouwu.rag，后台线程）
      ├─ KnowledgeBase.ftsSearch / 标题别名加权 → Hit[]（含来源片段）
      ├─ PromptBuilder.wiki / talk（ChatML `<|im_start|>`，与 Android 版一致）
      └─ LocalLLM.generate → LlamaBridge.cpp → llama.cpp（CPU，6 线程，mmap 模型）
  → 逐 token 字节片段 → UTF-8 拼装 → EngineEvent.delta
  → 回到主线程更新 TurnState → SwiftUI 增量渲染（思考框 / 正文 / 引用胶囊）
```

- 模型切换在引擎串行队列上执行：新模型加载成功后才释放旧模型，期间 `switchingModel` 状态驱动顶栏转圈与卡片「请稍候…」；
- 停止生成：`stopGeneration()` 置位 C 侧的 `std::atomic<int> abort_flag`，生成循环在下一个 token 前退出，已生成内容保留；
- prompt 超出上下文（返回 -2）时，检索条数逐次减 2 重试（最多 4 次），与 Android 版相同。

---

## 四、没有 Mac：GitHub 云构建 + Windows 侧载

> 适用：手头只有 Windows 电脑和 iPhone（iOS 26+）。原理：把代码推到 GitHub，由 GitHub 提供的 macOS 26 运行器（`macos-26`，自带 Xcode 26）编译出**未签名 IPA**（只有代码与界面，约几十 MB）；下载后在 Windows 运行 `scripts/make_full_ipa.py`，把本地 `EngineAssets/`（3.3 GB）注入进去得到完整 IPA；最后用 **Sideloadly** 以你自己的 Apple ID 签名并安装到 iPhone。

### 0. 准备

- GitHub 账号（免费即可）；本机已有 `git` 与 Python 3（本工程已实测可用：git 2.55、Python 3.13，脚本只需标准库）；
- Windows 上安装 [Sideloadly](https://sideloadly.io/)（免费），**并安装 Apple 官网“网页版”iTunes 与 iCloud**（不要用 Microsoft Store 版本；若已装需先卸载，Sideloadly 依赖它们与 iPhone 通信）；
- iPhone：数据线、首次连接时在手机上点「信任」；系统需为 iOS 26+；
- 磁盘：合成完整 IPA 需要额外约 **3.4 GB** 空闲空间；Sideloadly 传输时手机也需有足够空间（App 约 3.4 GB）。

### 1. 把工程推到 GitHub

工程目录已经是一个 git 仓库并做好了首次提交（3.3 GB 的知识库与模型被 `.gitignore` 排除，仓库内容只有约 6 MB（73 个文件，实测 5.5 MB）：源码、图标、字体、脚本、`EngineAssets/version.txt`）。

1. 在 github.com 新建一个**空仓库**（例如 `yanyouwu-ios`），不要勾选 “Add a README / .gitignore / license”；
2. 在本目录执行（把 `<你的账号>` 换成你的 GitHub 用户名）：

   ```bash
   git remote add origin https://github.com/<你的账号>/yanyouwu-ios.git
   git push -u origin main
   ```

   推送时需要认证：HTTPS 方式下“密码”要填 GitHub 的 Personal Access Token（github.com → Settings → Developer settings → Personal access tokens → Fine-grained tokens，只给这个仓库 **Contents: Read and write** 权限）；或者用 GitHub Desktop / VS Code 登录后点 Push；
3. 仓库 **Public 或 Private 都可以**：Public 仓库 Actions 分钟数不限；Private 仓库免费额度每月 2000 分钟，macOS 运行器按 10 倍计费（≈ 200 分钟/月）——首次冷构建约 15–25 分钟，之后命中缓存每次约 3–6 分钟，够用；
4. 推送后到仓库的 **Actions** 页：「iOS 云构建（未签名 IPA）」会自动开始（也可以点 *Run workflow* 手动触发）。完成后在该次运行页面底部 **Artifacts** 下载 `YanYouWu-unsigned-ipa`，解压得到 `YanYouWu-unsigned.ipa`。

### 2. 在 Windows 上合成完整 IPA

把 `YanYouWu-unsigned.ipa` 放到本工程目录（与 `EngineAssets/` 同级），然后：

```bat
python scripts\make_full_ipa.py YanYouWu-unsigned.ipa
```

脚本会：按 `version.txt` 校验 `EngineAssets/` 里的 kb.sqlite 与三档模型字节数 → 读取未签名 IPA 的 `Payload/YanYouWu.app/` → 清掉其中旧的 `Engine/` 内容 → 把 `kb.sqlite`、`version.txt`、`model-*.gguf` 写入 `Payload/YanYouWu.app/Engine/` → 输出 `YanYouWu-unsigned-full.ipa`（约 3.4 GB）。`.gguf/.sqlite` 以“存储”方式写入（不重复压缩），整个过程只是磁盘拷贝，几分钟内完成。

- 只想确认资源齐不齐：`python scripts\make_full_ipa.py --check`（本机已验证：kb 559,349,760 B、三档模型字节数与清单一致）；
- 合成过程不会修改原未签名 IPA；重复执行结果一致。

### 3. 用 Sideloadly 装到 iPhone

1. 用数据线连接 iPhone，打开 Sideloadly；把 `YanYouWu-unsigned-full.ipa` 拖进窗口；
2. **Apple account** 填你的 Apple ID（免费账号即可，密码只发送给 Apple；开启双重认证的账号按提示完成验证）；
3. 点 **Start**，等待签名 → 上传 → 安装（3.4 GB，通常几分钟到十几分钟，取决于数据线/接口速度）；
4. iPhone 上：**设置 → 通用 → VPN 与设备管理** → 信任你的开发者证书；**设置 → 隐私与安全性 → 开发者模式** → 打开并重启（iOS 16 及以上首次自签安装必须）；
5. 打开「言有物」。首次启动加载知识库索引与 2B 模型约几秒到十几秒，之后完全离线可用。

关于签名有效期：

- **免费 Apple ID**：签名 7 天有效，同时最多 3 个自签 App。Sideloadly 自带自动续签守护进程（Auto-Refresh）：电脑开着并与 iPhone 同处 Wi-Fi（需先在 iTunes 里勾选「通过 Wi-Fi 同步此 iPhone」）时，会在到期前自动重签；也可以到期后把同一个 IPA 再拖进 Sideloadly 点 Start 覆盖安装（Bundle ID 不变，历史对话保留）；
- **付费开发者账号（$99/年）**：同一个完整 IPA，在 Sideloadly 里登录付费账号签名即可，有效期 1 年、不用每周续签；也可以改用 Xcode Cloud + TestFlight 全程云端安装。

### 4. 云构建失败 / 编译报错怎么办

这是我第一次在无 Mac 环境下交付这个工程，**云端首次编译很可能会暴露个别 Swift / SDK 层面的编译错误**（工程逻辑与 Android 版一一对应，改起来快）：

1. 打开 Actions 里失败的那次运行，点开红色 ✗ 的步骤，把 `error:` 开头的几行（或 `##[error]` 附近的内容）复制给我；
2. 或者在该次运行页面底部下载 `ios-build-logs` artifact（含完整 `archive.log`）；
3. 我改完代码后你 `git push`，Actions 自动重新编译；如果不方便用命令行，直接在 GitHub 网页上编辑对应文件提交也可以。

其它常见现象：

| 现象 | 原因 / 处理 |
| --- | --- |
| `编译 llama.cpp` 步骤失败 | 多为网络/上游临时问题，重新 Run workflow（缓存键含提交号，成功后不会再重编）；若 llama.cpp API 有变化，我会按日志调整 `scripts/setup_engine.sh` 或 `LlamaBridge.cpp` |
| 找不到 `YanYouWu-unsigned-ipa` artifact | 构建在更早步骤就失败了，看 Actions 运行页的红色步骤 |
| Sideloadly 签名成功但手机装不上 | 确认已开开发者模式；换 USB 口/数据线；确认 Windows 装的是官网版 iTunes；手机剩余空间需 ≥ 4 GB |
| 7 天后 App 打不开 | 免费签名过期：按第 3 步重新 Start 同一个 IPA 即可，数据保留 |
| 私有仓库提示分钟数不足 / 被限流 | 把仓库改成 Public，或减少推送次数 |

### 5. 后续更新

改代码 → `git push` → 等 Actions 完成 → 下载新的 `YanYouWu-unsigned.ipa` → 再跑一次 `python scripts\make_full_ipa.py YanYouWu-unsigned.ipa` → Sideloadly 重新拖入安装。

---

## 五、有 Mac 时的本地构建（步骤）

工程内已放入 `EngineAssets/`（kb.sqlite + 三档模型 + version.txt）、字体、游戏图标与 App 图标，**只差 llama.cpp 静态库一步**。

### 0. 准备

```bash
# 安装 Xcode 26（App Store），安装后：
sudo xcode-select -s /Applications/Xcode.app
brew install cmake            # 若未安装 cmake
```

### 1. 编译 llama.cpp 引擎（只需一次）

```bash
cd YanYouWu-iOS
bash scripts/setup_engine.sh
```

脚本会：克隆 llama.cpp → 检出与 Android 版对齐的提交 `f5e6915c`（2026-11-23，`llama-cpp-python 0.3.38` vendor 同源）→
交叉编译 `iphoneos/arm64` 与 `iphonesimulator/arm64` 两片静态库（`GGML_METAL=OFF`，纯 CPU）→ 用 `libtool` 合并 → 生成
`Frameworks/LLama.xcframework` 并导出 `Frameworks/include/llama.h` 等头文件。首次编译约几分钟到十几分钟。

成功后 `LlamaBridge.cpp` 里的 `__has_include("llama.h")` 为真，引擎自动启用；
没跑这一步也能编译（占位引擎：可以浏览图书馆，但模型不可用并在「模型」页给出提示）。

### 2. 在 Xcode 中运行到 iPhone

1. 双击打开 `YanYouWu.xcodeproj`；
2. 选中 **YanYouWu** target → *Signing & Capabilities* → 勾选 *Automatically manage signing* → 选择你的 **Team**；
   如需真机安装，建议把 *Bundle Identifier* 改成你自己的（例如 `com.yourname.yanyouwu`）；
3. 顶部设备选择你的 iPhone（首次需在 iPhone 上：设置 → 隐私与安全性 → 开发者模式 打开）；
4. `⌘R` 运行。第一次构建由 `Embed Engine Assets` 阶段把约 3.4 GB 资源拷进 App 包（APFS 上 `cp -c` 克隆，通常数秒）。

> **免费 Apple ID** 也可以真机运行，但签名 7 天有效，过期需重新 Run；开发者账号（$99/年）为 1 年。
> 只想预览界面：选择任意 iPhone 模拟器即可（无模型推理，图书馆、阅读器、玻璃动效都能看）。

### 3. 可选：命令行导出 IPA

```bash
DEVELOPMENT_TEAM=你的团队ID bash scripts/build_ipa.sh     # 产物 build/ipa/YanYouWu.ipa
# 也可在 Xcode 里 Product → Archive → Distribute App，用图形界面导出
```

### 4. 可选：重新同步资源

```bash
bash scripts/sync_assets.sh [Android 工程的 assets 目录]
```

默认从 `../../2026-12-19-13-27-07/warframe-ai/android-apk/assets` 拷贝 kb.sqlite、model-*.gguf、version.txt，
并按 `version.txt` 校验每个文件字节数（当前：`models-v10-library-20261220`，kb 559,349,760 B）。

---

## 六、Liquid Glass 与 Apple HIG 的落地方式

设计原则：**玻璃只服务于「控件与浮层」，内容本身保持清晰可读**；所有颜色使用动态语义色，自动适配浅色 / 深色、
「降低透明度」「增强对比度」与动态字体。

| 界面元素 | 材质 / 写法 | 说明 |
| --- | --- | --- |
| 页面底色 | `AppBackground`：暖象牙白 `#F3EFE6` / 深空蓝黑 `#0B0D13` + 两团低饱和柔光 | 让玻璃有可折射的层次，又保持安静；不透明，正文永远可读 |
| 顶栏三个按钮（品牌 / 模型 / 新对话） | `GlassEffectContainer(spacing: 10)` + 胶囊 `.glassEffect(.regular.interactive(), in: .capsule)` | 品牌按钮带状态点与副标题；切换模型时按钮内显示转圈 |
| 发送按钮 | 自绘金色渐变圆形按钮 + `PressableButtonStyle`（按压缩放 0.92） | 不叠玻璃，保证金色渐变与深墨箭头对比度约 9:1；生成中变为「停止」 |
| 输入框 | 无边框输入区 + 玻璃胶囊底，`TextField(axis: .vertical)` 1–5 行 | 键盘弹出时由 `safeAreaInset` 自动上推，列表可交互式收起键盘 |
| 深度思考开关 | 胶囊玻璃条 + 系统 `Toggle`（金色 tint） | 切换时玻璃 Toast 提示「已开启 / 已关闭深度思考」 |
| 示例问题、入口卡片、模型卡片 | `.glassEffect(..., in: .rect(cornerRadius:style: .continuous))` | 欢迎页示例按钮处于 `GlassEffectContainer` 并用 `glassEffectID` 参与玻璃融合 |
| 用户气泡 | 金色着色的玻璃胶囊（`.regular.tint(Brand.userBubbleTint).interactive()`） | 文字用对应的 `userBubbleInk` 动态色保证对比度 |
| 引用来源胶囊 | 胶囊玻璃按钮「引用 N」+ 单个来源胶囊 | 点按弹出 `SourcesSheet`（`.presentationDetents([.medium, .large])`） |
| 弹层（模型 / 引用 / 目录） | 系统 sheet + `.presentationDragIndicator(.visible)` + `Brand.background` 背景 | 大表面不用玻璃，改用可读的不透明底色 |
| 抽屉 | `.regularMaterial` + `UnevenRoundedRectangle`(30pt 连续圆角) + 遮罩 + 左滑关闭 | 内容密集区以材质替代玻璃 |
| 图书馆分区标签 | 横向滚动胶囊，选中项 `.glassEffect(.regular.tint(Brand.gold.opacity(0.20)))` | 与系统 `.searchable` 搜索栏配合 |
| 错误 / 空态 / 加载 | `EmptyStateView` / `ErrorStateView` / `LoadingStateView` + 玻璃重试按钮（`.buttonStyle(.glass).controlSize(.large)`） | 失败一定有可读原因与下一步操作 |
| 反馈 | 玻璃 Toast（1.9 s 自动消失）用于复制、切换思考等轻量确认 | 破坏性操作（清空历史）用「再点一次清空」的二次确认，不弹系统对话框打断 |
| 动效 | 全部 `.snappy` / `.smooth` 短时长；抽屉滑入、玻璃 `glassEffectID` 融合、启动徽记呼吸 | 尊重「减弱动态效果」：系统材质与过渡会随辅助功能自动降级 |

其他 HIG 细节：浅色下金色文字用深棕金 `#9A671F`、深色下用亮金 `#E9C481`，避免亮金在象牙底上对比度不足；
所有图标按钮都有 `accessibilityLabel`；底部安全区与顶部安全区由 `safeAreaInset` 处理而非硬编码；仅竖屏、仅 iPhone。

---

## 七、隐私与数据

- 无任何网络请求、无统计 SDK、无账号；App 的 Info.plist 也未申请任何敏感权限；
- 唯一写入的数据在 App 沙盒内：`Application Support/history.json`（历史对话）与 `UserDefaults`（当前模型、上次毛选语句索引、是否开启深度思考）；
- 知识库只读打开（`SQLITE_OPEN_READONLY`）；模型与知识库均从 App 包 `mmap`，不复制到沙盒；
- 已附 `YanYouWu/Resources/PrivacyInfo.xcprivacy` 隐私清单：声明不追踪、不收集任何数据，仅使用 `UserDefaults`（原因 `CA92.1`，App 自身偏好）。

---

## 八、已知限制与注意事项

1. **本工程在 Windows 环境下编写，尚未在 Xcode 中实际编译验证过**。没有 Mac 时可用第四节 GitHub Actions（`macos-26` / Xcode 26）云端编译验证：首次运行大概率会遇到个别编译告警 / 错误（例如新 SDK 的 API 微调），把日志里的报错发回来按提示修正即可；整体结构与 Android 版逻辑一一对应，便于排查。
2. **llama.cpp 必须先用 `scripts/setup_engine.sh` 编译**（有 Mac 则本地运行；没有 Mac 时由 GitHub Actions 自动编译并缓存），否则为占位引擎：能启动、能浏览图书馆，模型加载会给出「未集成 llama.cpp 引擎」提示。
   若上游 llama.cpp 的 API 在 `f5e6915c` 之后又有变化，脚本默认检出的固定提交可保证与 `LlamaBridge.cpp` 一致。
3. **推理速度**：纯 CPU（`n_gpu_layers = 0`，与 Android 版相同），A17 Pro / A18 上 0.8B 约 15–25 tok/s、2B 约 6–10 tok/s，属于可用但不算快的水平；
   如需更快可在 `setup_engine.sh` 打开 `GGML_METAL=ON` 并把 `LlamaBridge.cpp` 的 `mp.n_gpu_layers` 调大（属进阶改动，未在本工程验证）。
4. **上架 App Store**：单包 3.4 GB 已接近 App Store 体积上限（4 GB），且审核对「内置完整大模型」的包体不友好。
   若要上架，建议只保留 0.8B 一个模型（约 1.6 GB）或把大模型改为首次启动按需下载（需额外实现下载管理器并配置 ATS）。
   自己真机使用（免费 / 付费账号直接 Run 或 Ad-hoc IPA）不受此限制。
5. **模拟器**：只有 arm64 模拟器片，Apple Silicon Mac 可用；模拟器上模型推理极慢（或缺少神经网络指令集），仅建议预览界面。
6. **游戏图标**：`warframe / isaac / lobotomy` 三枚图标沿用 Android 原始资源（32×32），在 Retina 屏上放大显示会偏软；如有高清原图，替换 `YanYouWu/Resources/Assets.xcassets/game-<key>.imageset/<key>.png` 即可（建议 256×256）。
7. **`history.json` 兼容**：字段与 Android 版完全一致（`id / title / mode / createdAt / updatedAt / turns[q,a,ts,sources]`），可互相拷贝；但 iOS 不暴露文件共享，需通过 Xcode Devices 窗口或 Finder 备份获取。
8. **「问AI」返回对话页**：`openReader(page:)` 会先收起图书馆全屏页、延迟约 340 ms 后再发起提问，避免键盘与模态转场冲突；在真机上如遇动画顿挫可调小该延迟。
9. **内存**：2B 模型 4096 上下文在小内存机型上可能被系统回收；`AppModel` 里 `nCtx` 固定 4096，必要时可降到 2048（`LocalLLM` 初始化参数 `nCtx`）。

---

## 九、常见问题

| 现象 | 原因与处理 |
| --- | --- |
| 打开工程后 `LLama.xcframework` 显示红色 | 还没编译引擎 → 运行 `bash scripts/setup_engine.sh` |
| 构建报 `embed_assets.sh: 未找到 EngineAssets/kb.sqlite` | 资源未同步 → `bash scripts/sync_assets.sh`；只想调界面可设 `YYW_ALLOW_MISSING_ASSETS=1` |
| App 启动提示「未集成 llama.cpp 引擎」 | 引擎库未编进 App → 重新运行 `setup_engine.sh` 并 Clean Build Folder（⇧⌘K） |
| 真机运行报签名错误 | 在 Signing & Capabilities 选择 Team，并把 Bundle Identifier 改为全局唯一 |
| `setup_engine.sh` 报 `cmake: command not found` | `brew install cmake` |
| 归档 / 导出非常慢 | 3.4 GB 资源要一并处理；确保磁盘剩余 ≥ 15 GB，并耐心等待 |
| 想换默认模型 | `Models/ModelSpec.swift` 里 `ModelCatalog.defaultID`（默认 `qwen3.5-2b`）；用户手动切换过则以用户选择为准 |
| 没有 Mac 怎么装到手机 | 走第四节：GitHub Actions 云构建 → `scripts/make_full_ipa.py` 注入资源 → Sideloadly 侧载 |
| Actions 里 `macos-26` 报 “label not found” | 极少见（`macos-26` 自 2026-02 起正式可用）；把工作流里 `runs-on: macos-26` 改为 `macos-latest` 即可 |
| 侧载安装的 App 图标 / 名称 | 桌面显示「言有物」，图标是暖象牙底 + 草书「言」；Sideloadly 的 *Change App Name* 可改显示名 |

---

## 十、版本对齐记录

- 知识库与模型清单 `EngineAssets/version.txt`：
  `models-v10-library-20261220 | kb 559,349,760 B | model-2b 1,280,835,840 B | model-1.7b 1,107,409,472 B | model-0.8b 532,517,120 B`
- llama.cpp：提交 `f5e6915c28f10330885fcb9243a93ae98d3115ab`（2026-11-23，与 Android 版所用 `llama-cpp-python 0.3.38` vendor 源码一致）
  - 采样链：`top_k = 40 → top_p = 0.9 → temp = 0.2 → dist(seed = 42)`；`LLAMA_LOAD_MODE_MMAP`；`llama_memory_clear` 每次生成前清空 KV
  - 生成上限：Wiki 模式 512 token、闲聊 384 token；上下文 4096；线程数 `min(6, 性能核数 - 1)`（至少 2）
- 解析规则、提示词、检索加权、来源格式、无命中回复、闲聊系统提示均逐条对照 `Engine.java` / `LocalServer.java` / `web/index.html` 移植。
