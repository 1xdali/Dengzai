# 灯仔表盘（Apple Watch 系列）执行文档

> 读者：实现者（Codex 会话）。目标：在灯仔桌面时钟中加入 Apple Watch 风格的表盘体系。
> 表盘数据以 Apple 官方《Apple Watch faces and their features》（watchOS 27，2026-09 更新，共 64 款）为准：https://support.apple.com/guide/watch/apde9218b440/watchos

## 0. 已定的方向（不要推翻）

- 表盘做在**时钟模式内部**，不做成独立插件。理由：灯仔插件是独立后台进程，只管数据与逻辑，界面仍在主 App；表盘几乎全是绘制，没有可下沉的逻辑，插件只会多一层安装与回退成本。
- 表盘是时钟的一个「显示样式」，与现有「数字时钟／分钟表盘」平级：设置里「显示方式」变为三选一（数字时钟、分钟表盘、手表表盘），选中手表表盘后再选具体表盘。
- 全部用代码绘制（SwiftUI `Canvas`/`Shape`），不引入第三方依赖、不内置位图素材（素材型表盘见 §3 的 P4，不做）。

## 1. 现状速览（改之前先读）

- `Sources/ClockModeView.swift`：时钟模式入口，包装 `ClockView` 并加工具条（创作、主题球、声音、航程、设置）。
- `Sources/GlintClockView.swift`：`ClockView` 当前实现。卡片内容 `fixedSize()`，背景/描边/闪光/TimeTimer 都在这里；`ClockAnticipation`（最后 10 秒暖色渐变）是现有「秒级仪式感」，表盘应复用而不是另起一套。
- `Sources/GlintClockModel.swift`：`ClockModel`（`@Published var date` 秒级更新；`use24Hour`、`size`（小0.8/中1.0/大1.3）、`themeIndex` 等都持久化在 `UserDefaults`，key 直接是属性名）。主题 `ClockTheme`（`baseTop`/`baseBottom`/`glow`，含 Phosphor 终端主题）。
- `Sources/ClockSettings.swift`：`ClockSettingsView` + `ClockAppearanceControls`（「显示方式」choiceRow 在此）。
- 计时与提醒：`ClockModel.minuteTick/hourTick/nudgeTick`、坐姿提醒 `postureDue`、专注航程 `FlightStore.shared`（`scheduled`、`countdown`、`actionText`）、行情 `MarketStore`、音乐 `AppleMusicStore.shared`。
- 系统「减少动态效果」必须降级动画（现有代码用 `@Environment(\.accessibilityReduceMotion)`）。
- 构建：不要跑 `swift build`（本机有 dyld 问题），统一 `zsh tools/restart-preview.sh`（编译+签名+重启）。测试：`zsh test.sh`。离屏截图验证参考 `.build/previews/` 下现有 probe 的写法（WINDOW_TRANSITION_TEST 编译条件）。

## 2. 架构（本次新增）

### 2.1 文件

```
Sources/WatchFace.swift          # WatchFaceKind 枚举、元数据、设置存储
Sources/WatchFaceView.swift      # WatchFaceView 容器：读 ClockModel，按 kind 分发
Sources/WatchFaces/Analog.swift  # 指针类共用件（表圈、刻度、指针）+ California/Color/Simple/Utility…
Sources/WatchFaces/Digital.swift # Numerals/Modular/X-Large/Siri Modular…
Sources/WatchFaces/Art.swift     # Palette/Flux/Flow/Stripes/Pride…（动态类）
Sources/WatchFaces/Complication.swift # 组件槽与内置组件
```

### 2.2 核心类型

```swift
enum WatchFaceKind: String, CaseIterable, Codable {
    case modular, modularCompact, siriModular, xLarge, numeralsDuo, numeralsMono, ...
    var title: String        // 中文显示名
    var tier: Int            // 开发批次 P1…P3
    var complicationSlots: [Slot]  // 每个表盘声明自己的槽位布局
}

struct WatchFaceSettings: Codable {   // 存 UserDefaults key "WatchFace.settings.v1"
    var kind: WatchFaceKind = .modular
    var colorIndex: Int = 0           // 每个表盘自己的配色表
    var styleIndex: Int = 0           // 表盘自带的样式选项（表盘/全屏、字形等）
    var complications: [String: ComplicationKind] = [:]  // slotID → 组件
}
```

- `ClockModel` 加 `watchFace` 显示方式开关与 `WatchFaceSettings` 的读写；现有 `timeTimerMode` 不动。
- `WatchFaceView` 输入只有：`date`、`ClockTheme`、`scale`、`reduceMotion`、`WatchFaceSettings`、各数据源（`FlightStore`、`MarketStore`、`AppleMusicStore`）。不反向读写 ClockModel。
- `ClockView` 改动最小：`body` 里按显示方式三分支（现有数字 / TimeTimer / WatchFaceView）。提醒覆盖层（坐姿提醒文字、`ClockAnticipation` 暖洗、描边、闪光）保留在最外层，对所有表盘生效。

### 2.3 组件（Complication）

Apple 的组件有角部圆形（circular）、顶部行内（inline）、矩形大组件（rectangular）、表圈（bezel）四种物理形态。实现一个通用渲染器：

```swift
enum ComplicationKind: String, CaseIterable, Codable {
    case none, date, seconds, battery, flightProgress, flightCountdown,
         posture, marketPrice, exchangeRate, musicPlaying
}
```

数据源映射（全部复用现有 store，插件未启用时显示「--」或留空）：
日期/星期（系统）、秒表读秒、`FlightStore`（航程进度环、倒计时）、坐姿提醒状态、`MarketStore`（合约价格）、汇率插件（exchange 已装时）、`AppleMusicStore`（播放中）。电量用 `IOKit` 读取（笔记本电池；台式机显示 --）。**不要**接天气（无现有数据源，不做新服务）。

## 3. 表盘全清单（watchOS 27 官方 64 款）与分批

图例：组件数按官方文档；P1=首批必做，P2=第二批，P3=动态/艺术（需动画设计），P4=需素材或授权，**不做**。

| 批次 | 表盘 | 类型 | 组件 | 备注 |
|---|---|---|---|---|
| P1 | Modular 模块 | 数字 | 6 | 大号时间+网格组件，最能展示组件系统 |
| P1 | Numerals Duo 双行数字 | 数字 | 0 | 超大时/分两行，无组件，最快出效果 |
| P1 | Utility 实用 | 指针 | 3 | 经典小三针+组件 |
| P1 | California 加州面 | 指针 | 4角 | 罗马/阿拉伯混合刻度 |
| P1 | X-Large 特大 | 数字 | 0/1 | 单一超大数字 |
| P1 | Siri Modular（watchOS 27 新款） | 数字 | 三区 | 上两区可合并为大时钟；灯仔没有 Siri/Smart Stack，三区放组件，顶部显示「随手投递」目标数或航程 |
| P2 | Modular Compact 紧凑模块 | 数字/指针 | 3 | 含指针/数字两种表盘样式 |
| P2 | Modular Duo 双模块 | 数字 | 3(两大) | 两个矩形大组件 |
| P2 | Simple 简约 | 指针 | 4角 | 极简刻度 |
| P2 | Color 彩色 | 指针 | 4角 | 单色可调 |
| P2 | Meridian 子午线 | 指针 | 4子盘 | 全屏四子盘，子盘即组件 |
| P2 | Chronograph Pro 计时码表 | 指针 | 4角 | 先只做表盘外观；点按变码表（60/30/6/3 秒刻度）列为增强项 |
| P2 | GMT 格林尼治 | 指针 | 4角 | 内 12h 外 24h 双圈，第二时区可配 |
| P2 | Count Up 正计时 | 指针 | 4角 | 点外圈对齐分针开始计时，可当「航程计时」皮肤 |
| P2 | Activity Analog/Digital 健身记录 | 指针/数字 | 3 | 三环换成：今日站立分钟、航程完成数、坐姿回合数（`ClockModel.standingMinutesToday` 等已有） |
| P2 | Solar Dial 日相 | 指针 | 1 | 24h 太阳轨迹盘 |
| P2 | Solar Graph 日照曲线 | 混合 | 0 | 太阳弧线+日期时间 |
| P2 | Lunar 月相 | 混合 | 1 | 支持农历显示（灯仔主要用户中文） |
| P2 | World Time 世界时钟 | 指针 | 0 | 24 时区外圈；时区表可精简到 8 个常用城市 |
| P2 | Wayfinder 寻路者 | 指针 | 5 | Ultra 表盘，信息密度高 |
| P2 | Waypoint 航点（watchOS 26+） | 指针/数字 | 若干 | Ultra 表盘；「POI」换成已识别城市的航程纪念品 |
| P2 | Exactograph 精密（新款） | 多盘 | 4角 | 时/分/秒三个独立小盘 |
| P2 | Infograph 图文 | 指针 | 8 | 组件最多的表盘，考验组件系统 |
| P2 | Metropolitan 大都会 | 数字 | 4角 | 字形随表冠变化，静态实现 2-3 档粗细即可 |
| P2 | Contour 轮廓 | 数字 | 1 | 数字沿屏幕边缘排布、当前小时放大 |
| P2 | Nike Analog/Digital/Compact/Hybrid/Globe | 混合 | 3-5 | 去掉 Nike 商标与 NRC 入口，只保留版式（改名「运动」系列，避免商标） |
| P3 | Palette 调色板 | 指针 | 0 | 渐变随秒针旋转 |
| P3 | Flux 流动（新款） | 数字 | 0 | 数字随分钟变换、底部色彩随秒上涨 |
| P3 | Flow 流光（新款，Liquid Glass） | 数字 | 0 | 彩色流体背景；可用多层渐变+模糊近似，不上 Metal |
| P3 | Stripes 条纹 | 数字 | 0 | 条纹数量/角度/配色可调 |
| P3 | Pride 全系（Analog/Digital/Celebration/Harmony/Radiance/Threads/Woven/Luminance） | 混合 | 0 | 彩虹带动画，选 2-3 款实现即可 |
| P3 | Unity 全系（Unity/Bloom/Lights/Mosaic/Rhythm） | 混合 | 0 | 泛非旗帜配色，选 1-2 款 |
| P3 | Breathe 呼吸 | 动画 | 0 | 与现有平静模式语义契合 |
| P3 | Astronomy 天文 | 动画 | 0 | 2D 地球/月相近似即可，不做 3D |
| P3 | Reflections 反射 | 指针 | 0 | 金属柱体反光动画，近似实现 |
| P3 | Motion 动态 | 动画 | 0 | 蝴蝶/花朵/水母，需逐帧设计，最后做 |
| P3 | Playtime 玩乐 | 动画 | 0 | 角色点击互动 |
| P3 | Kaleidoscope 万花筒 | 动画 | 0 | 不用照片，用几何图案做底 |
| P4（不做） | Photos 照片、Portraits 人像、Timelapse 延时摄影、Snoopy 史努比、Mickey/Minnie 米奇、Toy Story 玩具总动员、Memoji、Artist 艺术家、Typograph 字体（Apple 定制字体）、Faubourg Party（爱马仕专属）、Nike 的商标元素 | — | — | 版权素材/视频素材/平台字体，无法合法内置 |

合计：P1 六款、P2 约二十款、P3 动态类约十五款。P4 不做并向用户说明原因。

## 4. 分批交付与验收

每一批完成后都要：`zsh tools/restart-preview.sh` 通过并重启；`zsh test.sh` 通过；为每款表盘在 `.build/previews/watchfaces/` 出一张离屏截图（仿 `.build/previews/dispatch/Probe.swift` 的写法，注入固定时间如 10:09:36，方便对比）。

- **里程碑 A（框架+P1）**：`WatchFaceView`、组件渲染器、设置页表盘选择（带实时预览缩略图）。验收：6 款 P1 在 小/中/大 三档尺寸下布局不破；切 12/24 小时制生效；组件可在设置中改配；Phosphor 主题下表盘整体退化为单色终端风（沿用 `theme.isPhosphor`）。
- **里程碑 B（P2）**：指针类共用件（刻度环生成器、指针样式：棒形/箭头/细秒针）完成后，P2 应主要是排版工作。验收：GMT 第二时区、Count Up 点按计时、Activity 三环接真实数据。
- **里程碑 C（P3）**：每款先静态再动画；`accessibilityReduceMotion` 下全部静态；动画只用 `TimelineView(.animation)` 或现有秒级 `date`，帧预算：连续运行 5 分钟 CPU 增量 < 5%（参考 `docs/history/performance-evidence.md` 的测量方法）。

## 5. 硬性约束

- 不引入第三方依赖；不用私有 API；不用位图素材。
- 表盘必须响应 `ClockModel.date`（秒级）而不是自建 Timer；动画类可用 `TimelineView`。
- 所有表盘遵守现有外层卡片协议：`fixedSize`、圆角 20（Phosphor 为 0）、`ClockAnticipation` 暖洗与闪光叠加在最外层，表盘自身不画卡片背景。
- 窗口拖拽、工具条、行情 header 不变；表盘内容区与工具条之间不留空白抖动。
- 持久化 key 新增 `watchFace.enabled`、`WatchFace.settings.v1`；不改旧 key 的含义。
- 提醒逻辑（坐姿、航程、整点闪光）行为不变，只换呈现。
- 文档：完成后更新 `docs/usage.md`（时钟章节）、`docs/architecture.md`（时钟小节）、`docs/history/interaction-decisions.md`（记录表盘取舍）。
- 代码风格与提交：遵循 `AGENTS.md`（构建后用 `tools/restart-preview.sh` 重启验证；不要 `git push`；`.build/`、`dist/` 不进提交）。

## 6. 给 Codex 会话的补充说明

- 会话必须用 Codex，模型 `gpt-6-luna`（Herdr 入口需显式 `argv: ["codex","--no-daemon","--model","gpt-6-luna"]`，详见 AGENTS.md）。
- 先读 `docs/architecture.md` 时钟相关段落与 §1 列出的源码，再动手。
- 每个里程碑结束先出截图再汇报，不要一次性写完全部表盘。
