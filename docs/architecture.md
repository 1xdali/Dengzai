# 代码职责与边界

在线工作／活动计时由 `PostureAvailability.swift` 监听屏幕、睡眠及会话通知，以原因集合控制暂停。`ClockModel.postureElapsed` 统一扣除持久化暂停区间，面板读数、提醒、回合和当日活动累计复用同一口径。初始化检查全部显示器，正常退出记录暂停；普通切换应用或隐藏灯仔不暂停。专注与秒表不改。

`NotchTimeButton` 为两种 Notch 提供独立点击区。简洁顶栏将时间按钮置于独立命中层，避免嵌套按钮触发展开。`PostureOnlineProbe` 和 `NotchTimeClickProbe` 分别检查离线区间、跨日恢复与原生制式点击。

更新：2026-11-05。保持原生 AppKit 窗口 + SwiftUI 界面，不引入额外框架。

| 职责 | 文件 | 边界 |
| --- | --- | --- |
| 启动、菜单、应用生命周期 | `App.swift` | 创建一个窗口，连接各状态对象；隐藏时暂停数据请求与声音 |
| 原生窗口及指针序列 | `DengzaiPanel.swift`、`ClockClickGate.swift` | 拖拽判定集中，按钮统一检查，避免每个按钮各写一套手势 |
| 模式、设置返回路径、窗口过渡 | `ModeState.swift`、`WindowPresentation.swift` | 实时编辑器与独立设置宿主，目标内容固定尺寸，末帧重建边框，保持右上角锚点 |
| 当前笔记与保存事务 | `Store.swift` | 本地合并写入、保存检查点、失败恢复、防重复；仅这里协调远端写入 |
| 草稿数据、磁盘文件 | `Draft.swift` | JSON 字段与原有目录兼容；成功后清理本地副本 |
| 正文输入规则 | `ShortNotePolicy.swift` | 1000 个可见字符的插入预算；正文之外不占额度 |
| 本地图片信任边界 | `MediaFiles.swift` | 目录约束、软链接检查、格式白名单、20MiB 预检与有界读取；预览及上传共享规则 |
| Markdown 解析 | `NoteMarkup.swift` | 纯内容解析，不访问网络或磁盘 |
| Notion 目标库与字段探测 | `NotionTarget.swift` | 库链接/ID 解析、标题列与按类型探测的可选 URL 列；配置持久化，其他字段不匹配 |
| Notion JSON、分批规则 | `NotionPayload.swift` | 属性校验、Unicode 切片、请求体体积与块数预算 |
| Notion HTTP 与响应校验 | `NotionClient.swift` | 固定 HTTPS API、钥匙串取出的 token、完整响应与分页检查；不盲重试不确定写入 |
| HTTP 等待头 | `HTTPRetryAfter.swift` | 只共用数字/日期解析与可取消等待；各服务的重连和限流策略仍独立 |
| 编辑器、样式、光标与输入法 | `Editor.swift` | 原生 TextKit；不把正文排版搬入逐帧 SwiftUI 刷新 |
| 图片缩略图缓存 | `ThumbnailCache.swift` | ImageIO 下采样，8MiB/40 项的逐出预算 |
| 时钟、数据、配色 | `GlintClockModel.swift`、`GlintController.swift`、`ClockPaletteState.swift` | 秒级数据与文本主题隔离；音频按需创建、静音暂停 |
| 合约行情与汇率 | `MarketData.swift`、`MarketStore.swift`、`ForeignExchange.swift`、`ForeignExchangeFallback.swift` | WebSocket 与六小时参考汇率查询保持独立；持久化请求预算与限流期限 |
| 写作头像 | `NoteCompanion.swift`、`CompanionDrawing.swift`、`CompanionFace.swift` | 输入状态、原生局部重绘、纯时间采样的轮廓和视线；不逐帧刷新编辑器 |
| 保留宿主的可见性 | `WindowVisibility.swift` | 窗口隐藏、最小化、脱离宿主与应用隐藏时暂停局部动画 |

`Core.swift` 只保留共享常量和错误类型。原来的大文件不是按行数拆分，而是按存储、内容、网络三种边界拆开，JSON 和偏好键没有重命名。

未继续拆分 `Theme.swift` / `ThemePicker.swift` 和编辑器的排版事务：这些部分各自仍有共同状态，当前没有证据说明再加一层通用管理器会改善性能。Phosphor 图标是生成源码，继续由 `tools/generate-phosphor.py` 维护，避免手工拆散路径数据。

`test.sh` 通过 `UNIT_TEST` 编译全部应用源码，测试文件中的自定义轻量运行器逐项执行并自动计数；它不是 XCTest 的发现机制。`test-window.sh` 及 `tools/*Probe.swift` 验证真实原生视图/事件路径。发布构建仍使用 `build.sh`，负责打包资源和许可；SwiftPM 裸可执行文件不等同于完整 App 包。

## 模式过渡与链接栏

时钟启动不创建或预绘制编辑器、设置页，不预读 Notion 钥匙串；首次进入相应界面再加载。旧预热方案保留于[演进记录](history/interaction-decisions.md)。

时钟与文本模式使用各自的实时宿主，过渡时保持最终内容尺寸，只改变位置与透明度，不使用文本页截图或图片缓存。设置页来源仍在路由变化前临时冻结，避免设置 tab 闪烁；进入文本页的目标始终为原生实时编辑器。两种模式共用无边框 NSPanel 结构，不切换原生标题栏；文本页用内容层保留 10pt 圆角。面板显式转发关闭到 delegate，保留关闭返回时钟；文本页可编辑、缩放，时钟仍使用尺寸预设。

窗口尺寸与透明度由 AppKit 的 NSAnimationContext 同步驱动，无主线程 60Hz Timer。右上角锚点、0.22 秒时长、末帧边框重建和减少动态效果分支保持不变。

链接栏独立为 `NoteLinkInput`，固定 32pt 高度；占位文字、长链接粘贴、清空和不同宽度都不会改变正文可用高度。Notion 字段探测结果没有变化时，不重复发布 target 更新。

`test-window.sh` 检查预热后的原生编辑器、过渡中使用真实文本编辑器、链接栏高度、右上角锚点及重复/反向切换后的草稿与专注保留；同时输出首次展开准备时间及主循环采样间隔。该采样不是显示器帧时间或跨设备流畅度保证。

## 无箭头控制面板

专注与活动共用 `ArrowlessControlPanel` 管理的圆角无边框子 NSPanel，不依赖 NSPopover 的箭头或私有视图。面板跟随主窗口移动，限制在屏幕可见范围内；Esc、点击外部、应用隐藏或失活时关闭。切换面板只替换内容，普通状态刷新保留输入焦点。工作计时起点在模型首次初始化时立即保存，避免首次退出再启动重新起算。

创作窗口最小宽度为 280pt，编辑器尺寸取独立保存的 editor frame。新版设置使用独立窗口（最小 800×600pt），尺寸单独保存；关闭后恢复原工作面板。旧嵌入式设置路由仅留给未注入 handler 的逻辑测试。标题栏模式控件与汇率之间减少留白以适应窄窗。

经典时钟背景与强调编辑按钮共用 ClockAnticipation：暖色渐变、现有秒数进度、提醒强度和 0.3 秒过渡保持同步，按钮光晕也使用时钟的暖色；无独立秒数门槛。


## Notch、音乐与输入命中

`NotchPreferences.swift` 管理持久化显示偏好；`NotchGeometry` 以 NSScreen 安全区域和辅助顶栏区域处理摄像头、无刘海及非零原点。`ExpandableNotchView.swift` 使用与窗口尺寸一致的展开状态、固定顶栏高度和 32pt 操作行，外层允许缩到动画当前尺寸，避免顶部漂移。Notch 黑色表面与摄像头区域保持一致。

原生无激活 Notch 宿主接受首次点击。所有图形按钮必须给标签完整的 `contentShape`；只画 Path／像素图形会导致透明区域点不到。BTC 价格、模式切换和活动按钮的命中检查位于对应原生 Probe。

音乐逻辑见 [外部服务](integrations.md#apple-music)。菜单拆卸必须移除计时器、订阅和委托；异步回写检查 generation，断连或退出清理待执行命令。

`EditorResizeEdges.swift` 为创作／设置提供 10pt 边缘和 18pt 四角命中区，中心透传编辑事件，拖动遵守最小尺寸。视觉图标可以缩小，点击区域不跟着缩到图案轮廓。

## 缓存与后台工作

纸纹预渲染为 192pt 无缝贴图，按材质、档位、色相和日夜缓存，缩放只平铺；预算 8MiB／40 项。缩略图单独使用 ImageIO 下采样缓存，预算同样有界。本地图片只允许草稿 media 目录，读取与上传共享路径、软链接、格式及 20MiB 检查。

写作头像的输入状态只在动静切换时发布；20pt 原生 NSView 单独重绘，活动与过渡约 30Hz，默认态约 8Hz，隐藏暂停，不逐帧刷新编辑器。轮廓以 64 个径向采样缓动，视线、投影与眨眼按时间采样。声音按需建立，隐藏或静音时清队列并暂停引擎。

性能采样及其适用范围见[证据记录](history/performance-evidence.md)、[资源采样](history/resource-review.md)和[显示检查](history/performance-review.md)。测量数字不是跨设备保证。

## 来源与许可

- 时钟参考 [Glint](https://github.com/salahu01/glint-app)，引入版本 `dcc072e33b540f9b748168a624f5ab432fa83813`；许可声明见设置「感谢开源」（`Sources/OpenSourceCredits.swift`）。复用时间模型、提示、合成音频和设备运行状态检测；灯仔使用自己的窗口、菜单、保存与更新入口。
- 写作头像轮廓与眼睛参考 [Bloub](https://github.com/jeremy-prt/bloub)，MIT，作者 Jérémy Perret，许可声明见 `Sources/OpenSourceCredits.swift`；非官方 Grok 代码，不声称完全复现。
- Phosphor 及行情图标Ark Pixel 字体、Natural Earth 的声明统一在 `Sources/OpenSourceCredits.swift`，于设置「感谢开源」展示；行情图标来源另见 `Resources/MarketIcons/ATTRIBUTION.md`。新增第三方代码或素材时在该文件追加条目。

## 使用记录按天存储

`HissoryTracker` 将使用记录保存在 `DengzaiHissory/days/<本地日界时间戳>.json`，每次只对有变化的日期做原子写入。内存建立日期索引，并增量维护各日总时长与应用统计，避免每次界面读取都筛选全部历史。

首次启动从原 `sessions.json` 或旧 HissoryPhosphor 文件迁移；所有日期文件写入成功后才提交 `daily-v1` 标记，原始文件保留。迁移失败不覆盖原始数据；没有完成标记的分片不会被当成完整数据读取。历史仍保留在内存供现有月历与跨日摘要使用，但读盘、解码、迁移、排序和初始统计索引都由后台 HistoryLoader 完成，初始化立即返回。加载期间的新采样独立累计，完成后合并；加载完成前禁止写盘，退出时等待加载并合并后再保存。跨午夜采样会同时更新两天，存储验证见 `tools/HissoryDailyStorageProbe.swift`。


2026-11-11：移除全屏轮询、Space 观察和 SkyLight 动态加载，Notch／小蛇允许在全屏继续显示。使用记录和航程历史均改为后台加载；航程加载期间的计时边界与用户操作按顺序回放，退出前完成加载与保存，损坏文件不被空历史覆盖。主线程只发布完成结果与合并加载期间的增量；不在启动路径等待磁盘。验证见 `tools/HistoryAsyncProbe.swift`。

## 当前航程地图与界面边界

### 页签复用与航程目的地

航程视图由独立、可拖动的非激活 NSPanel 承载，飞机入口唤回同一窗口；失焦不自动隐藏，显式收起后再次点击飞机打开。航程与机票页在窗口会话内复用身份：切换页签时地图保留但停止刷新，返回时复用已有 MapKit 实例、底图与取景；收起窗口时地图的 WindowVisibility 状态停止后台刷新。窗口位置独立保存。时间衬底使用 withinWindow 的 NSVisualEffectView，材料保持窗口内效果。

目的地按时长 × 750 km/h 在内置城市库中匹配最近距离，自动模式按已投入时长变化，定时模式按本班 workGoal 固定。统一定时模式顶部城市标签与地图目的地，避免顶部按已过去时长显示另一座城市。从大连出发的当前匹配示例：30 分钟青岛，1 小时南京，2 小时台北；城市库有限，不代表实际航班或严格等距航程。

设置控件与页头调整见[动效记录](history/flight-motion.md)；变更地图时读取[地图记录](history/flight-map.md)，其按段记录旧版方案，最后对应段为后续调整。

## 独立航程与小蛇自然状态（2026-11-12）

陪伴栏入口使用 `HissoryNotchMascot` 的珠光蓝紫幼蛇形象：34×20pt 原生矢量画布，大眼睛、圆润蛇头和短弯颈；16pt 当前 App 图标位于左侧，蛇嘴仅覆盖右缘，不带图标描边。前台 App 激活通知触发轻咬、点头与新旧图标替换的短动画，无持续待机轮询；连续切换以代际令牌取消旧回调，隐藏、拆卸或开启减少动态效果时直接落到最新静态状态。侧边小蛇与使用记录保持原有形态和口径。

`FlightWindowController` 持有唯一非激活 `ControlFloatingPanel`，所有飞机入口直接唤回，复用 `FlightPanel`。不挂主窗口 child、不安装失焦或外部点击关闭监听。标题空白可拖动，`flight.window.frame` 保存独立位置，重开按有效屏幕约束；收起保留宿主与页签状态，地图依托 WindowVisibility 停止隐藏刷新。模式与应用隐藏遵循 Hissory：离开陪伴收起，回来须显式唤回。窗口初始只 orderFrontRegardless，不 activate/makeKey。旧 ArrowlessControlPanel 不再承载航程。

`SnakePresence` 是纯信号状态机：App bundle 改变后四秒探头，同 App 十分钟趴下；Hissory 的 120 秒输入闲置、availability 和定时航班已手动开始休息（含等待回到工作）优先打盹。复用 Hissory 两秒采样和激活通知，无新轮询；十分钟仅表示同 App 待机，不推断深度专注。`SnakePresenceState` 仅状态改变时发布，不修改航程计时与落地规则。

`HissoryNotchAnimation.swift` 的 `SnakeMotion` 使用统一的 33 个尾至头采样点绘制游走与姿态。入睡从当前显示帧和路径位置开始，0.55 秒沿原路线减速、0.85 秒就近盘身、最后 0.4 秒闭眼；安静态为低矮舒展且睁眼，探头为 S 形下身支撑、前身竖起并左右探看。探头竖身与唤醒／探头返回采用头部引导的弧线、身体循迹跟随，避免相反姿态直接插值挤成一点；返回接回保存路线，展开后恢复游走速度。头部描边与双眼适配侧边 16×56／26×46pt 和 Notch 16×16pt，路线按头半径内缩，两种路线跨圈接点一致。

原生视图按需预绘制小位图，单一 Core Animation contents 序列播放；游走约 12fps，短过渡约 15fps，只有每段结束的一个可取消 Timer，没有 SwiftUI 逐帧发布。同状态重复配置不重启；重定向从当前离散显示帧取样，代际令牌阻止过期完成回调，隐藏／拆卸取消定时器与图层动画。隐藏期间只保存语义状态、不绘制新帧；重新可见时游走续接保存位置，姿态显示最新静态终态。减少动态效果直接显示清晰终态。`tools/SnakeMotionProbe.swift` 不实例化 tracker 或读真实存档，检查多路径连续性、闭眼顺序、边界、重入、取消与减少动态效果，并生成三个实际画布的关键帧；`--live` 可在独立原生窗口循环体验合成状态。

`FlightSouvenir.earned` 仅从满足出票门槛的历史机票 destination 推导五城纪念品，城市去重，按每个目的地最近一次合格抵达时间倒序排列；再次抵达同城时该纪念品重新置顶；不使用 currentDestination，不写额外奖励档案。时间浮窗第三个「纪念品」页签展示全部已获藏品，独立居中 LCD 卡片；侧边摘要不展示纪念品。收藏页隐藏日期、筛选与用时，原时间页状态留在同一 SwiftUI 宿主中。`FlightSouvenirCard` 读取系统减少动态效果，`SouvenirFlipCard` 以本地 `@State` 控制翻面；整张卡片是原生 Button，标签设置矩形 contentShape。正背两面保持相同布局，AnimatableModifier 在旋转经过 90° 时隐藏背向内容，减少动态效果直接切换。五城背面由 `SouvenirScene.swift` 的原创 72×54 多色网格绘制，矩形与扫描转换多边形落在整数网格，Canvas 使用整数倍缩放并关闭抗锯齿；素材一次静态生成，不联网。收藏为单列可滚动卡片，每张 202pt 高、图面 162pt，正面原图案放大至 182×130pt。正背面共用布局，只显示自然中文名称；辅助功能保留当前面与切换提示，没有可见操作文案、照片占位或下载入口。`tools/SouvenirFlipProbe.swift` 只创建合成机票与非激活卡片宿主，发送原生鼠标事件并比较位图验证翻面／返回，不创建 tracker 或读取真实历史。`TravelCompanionTests` 与 `tools/TravelCompanionProbe.swift` 使用隔离合成数据，Probe 禁用地图请求并输出合成浮窗与大小两种蛇姿态截图。

侧边摘要主体为 36×154pt，收起为 18×72pt，窗口与绘制画布使用同一尺寸，不增加横向透明 padding。黑色轮廓的上下肩部以三次曲线内凹收向物理屏边，外侧圆润，左右共用轮廓镜像；肩深取 min(12pt, 宽度/3)，摘要保持 12pt，收起为 6pt。摘要内容上下各内缩 20pt（12pt 肩部＋8pt 留白），上一 App／时长组固定 27pt，蛇区 26×46pt，组间距 8pt，底部当前 App 高亮框为 23×25pt；时长单行允许适度缩字。收起蛇画布为 16×56pt，沿用原生蛇路线内缩，不缩 Notch。`HissoryDockGeometry.summaryFrames` 一次计算主体与下方 32pt 圆入口的位置，以实际轮廓保留 5pt 可见间隙；入口 frame 与主体透明肩部区域重叠 7pt，黑色轮廓不接触。左右镜像并将整组约束在 visibleFrame 内，保持主体中心与收起小蛇对应。时间入口由控制器复用独立非激活 `ControlFloatingPanel`，`HissoryDockEntry` 只含数码宠物机按钮，直接调用原 `expand()`；摘要内容不再嵌入口。两窗口之间没有透明大宿主，间隙透传桌面；圆按钮无拖拽 surface。入口仅在侧边摘要态显示，拖拽开始立即隐藏，吸边完成按摘要状态恢复；进入详情、航程、Notch、隐藏及 stop 时收起。原小蛇指针循环、拖拽源宿主保留和 Notch 绘制未改。定向原生验证见 `tools/SideDockEntryProbe.swift`。

航程／时间浮窗使用 willShowFlight 与 willShowTime 两个单向通知，只有通过可见性门槛的展开动作发送，对方仅收起、不转发通知，避免 hide/toggle 递归与反转。侧边摘要展开也通过同一入口；离开陪伴及应用隐藏仍由原可见性路径控制。航程宿主固定 400pt、地图 172pt，单行顶栏不重复标题。HissorySidebarController 支持注入 tracker、FlightStore 和 UserDefaults，原生合成 Probe 使用临时目录及独立偏好域，不读取真实存档。

### 纪念品位图缓存

纪念品正面使用 40×32 城市像素徽章，包含 28 类细化造型及城市专属图案；背面保留 72×54 城市场景。两面通过 SouvenirRasterCache 缓存原始尺寸 CGImage（最多 240 张、4 MiB），按整数倍最近邻显示，避免每帧逐像素绘制。FlightStore 在票据数量变化时派生 earnedSouvenirs，时钟刷新不重复整理收藏；已完成票据保持不可变。

## 首次启动引导

OnboardingController 管理独立的 820×580 原生窗口和版本化完成标记 `Dengzai.Onboarding.Completed.v1`；OnboardingView 保存临时模式和计时选择，完成时通过现有模式、NotchPreferences 与 FlightStore 入口应用。关闭窗口不提交临时选择；稍后设置可完成标记，菜单允许重开。登录项沿用 LaunchAtLoginStore 的显式操作。引导显示期间，applyMode 不呈现工作面板，数据可见性关闭行情／音乐轮询及侧边浮窗；采样、草稿与航程历史口径不变。不读取 Notion 密钥或预建编辑器。

创作快捷键由 AppShortcutStore 持久化用户显式录入的组合，默认无快捷键，不迁移旧硬编码 Control+Option+N。设置仅在创作 tab 显示；录入期间暂时注销当前组合，Esc／离开页面取消录入，清除后立即注销。AppDelegate 负责 Carbon 全局热键注册与冲突反馈，动作复用原创作入口；无需辅助功能权限。

## 独立设置与插件首阶段（2026-11-13）

实际 App 的 ModeState.settingsHandler 将设置入口路由到 PreferencesController 的独立原生窗口（默认 900×680，最小 800×600）；不改变创作窗口尺寸或当前陪伴模式。打开时暂时收起原工作面板，关闭后恢复，避免浮动 Notch 覆盖设置。未注入 handler 的逻辑测试保留旧路由。左侧分为通用、创作、陪伴、插件和关于；快捷键仍仅在创作页。设置采用浅色原生分组，不使用纸纹。新手引导使用暗色背景和首页 Logo 晕光，后续步骤不重复 Logo。

汇率插件：ForeignExchangeTypes 是 IPC 数据协议，ForeignExchangeStore 与胶囊留在本体；ForeignExchangeFallback 和 Plugins/Exchange/Worker.swift 编译进独立执行文件，不链接进正式主程序。插件通过单次短进程返回 JSON；预算与缓存沿用原有口径，隐藏时不发起下一轮。

PluginManager 读取 App 内的固定目录清单，接受匹配清单 SHA-256、id、版本及 API=1 的独立 .dzplugin 包；包内 executable 为 Base64 编码，不解压任意路径。下载后在临时目录完整校验再安装，加载前再次核对可执行文件。目录由构建时扫描 Plugins/Features/*/plugin.json 生成并随 App 签名；只接受目录中的条目，id 须为小写字母、数字或连字符（同时用作安装目录名），不执行任意来源包。新插件开发见 [plugin-development.md](plugin-development.md)。卸载删除插件自身目录并停止工作进程，不删缓存或笔记。安装状态从已验证文件派生，不依赖一个显示开关。

插件放在 ~/Library/Application Support/DengzaiPlugins/。本机开发包在 dist/plugins/，主 App 中仅包含目录清单，不包含插件二进制。构建配置 DENGZAI_PLUGIN_BASE_URL 后清单改为 HTTPS 地址；当前按用户决定先使用本机独立包。航程与应用使用记录／小蛇现分别由独立长进程提供状态，主 App 只保留展示、JSON 协议和代理对象。

### 专注航程与时间小蛇插件

正式构建中 FlightStore 与 HissoryTracker 的原计时／采样／落盘引擎不链接进主 App；编译条件 FEATURE_WORKER 将它们分别放入 flight 和 hissory 独立执行文件，UNIT_TEST 保留原引擎用于合成验证。主 App 使用 FlightPluginProxy 与 HissoryPluginProxy，未安装时不读对应历史、不创建计时器或采样器。FeaturePluginSession 以 stdin/stdout JSON 行传递命令和状态，在后台串行解码，旧代际数据不可回写。

时间小蛇首次加载发送一次历史，后续仅传递当日末两段与当前姿态，避免每两秒重传全量历史。主 App 保留日期索引和原图层动画，不增加全屏检测。航程的操作经命令发送给引擎，机票、专注／休息边界与原路径不变。卸载先等待插件停止与存储落盘，成功后才移除可执行包；停止失败保留安装和数据。主 App 退出也等待引擎结束，父进程管道关闭时引擎会保存后退出。

用户命名：实时汇率、专注航程、时间小蛇。汇率来源仍是日参考数据，名称不改变更新频率。引导现使用创作模式「灯仔」预设的夜间 palette、相同纸纹参数与独立首页 Logo 晕光；设置不使用纸纹。

## 设置与陪伴行情的开发增量（待用户开启验证）

SettingsTab 新增 companion，clock 的显示名改为时钟；实际 ModeState 仍共用原 text/clock 窗口路由，NotchPreferences.enabled 决定顶部陪伴或桌面时钟，保持旧偏好兼容。独立 PreferencesPage 分离 companion 与 clock，不以重命名存储键迁移用户数据。设置可见性不参与工作面板、声音及采样的允许条件。

NotchPreferences.marketAssets 保存已选品种，marketAsset 保存当前项；至少一项，移除当前项回落到首项。MarketStore.companionQuote 与桌面 quote 分别发布，共用有界 cache 和单一多路流；切换陪伴品种不改变桌面 asset、不重连。NotchMarketView 使用当前品种的图标和像素价格，右键菜单提供已选品种与来源。

PluginArtwork 以同一套原生矢量材质提供三个插件目录／侧栏图标，不新增运行时或纹理下载。创作 SettingsView 自身包含快捷键，独立设置外层不再重复挂载；其按钮、选项和菜单入口使用新表单外观。此增量未执行构建与测试，等待用户指令统一验证。

### 原生设置窗口结构

PreferencesController 使用 NSHostingController 挂载 NavigationSplitView；侧栏以 List(selection:) 提供系统选中、键盘导航和可调分栏宽度，页面标题及历史按钮位于原生 toolbar。窗口采用 unified 工具栏，不手动移动 standardWindowButton，不使用私有标题栏视图。SettingsMetrics 共用表单字号、行高、卡片和图标尺寸；陪伴／时钟页不再包含重复的模式启用卡片。此轮按用户要求仅构建重启，未运行测试。

## 可选应用图标（2026-11-14）

`AppIconSettings.swift` 提供经典、探头、像素、软胶、灯脸、暖阳、蓝图共七款图标，通用设置内用展示台浏览：居中放大、两侧缩小，底部台面带柔和投影和淡倒影；支持点击邻近图标、拖动、方向键及圆点切换，浏览不改变已用图标，只有点击中间图标或「点击使用」才应用。`AppIconStage.swift` 的 NSView／CALayer 单独处理拖动，位图与静态阴影复用，只变换位置、缩放和透明度，不在鼠标移动时刷新整组 SwiftUI 或重新计算模糊。原生视图接收键盘但 focusRingType 为 none，不绘制展示台蓝框。拖动跟手、松开临界阻尼吸附，抓取时从当前解析位置接续，反向及快速重定向保留速度；首尾阻尼且不循环。吸附期间按屏幕刷新率（最高 120Hz）短暂运行计时器，完成／隐藏／拆卸立即停止，无后台常驻刷新；减少动态效果时无弹簧过渡，减少透明度时隐藏倒影。无持续动画或轮询。原生验证见 tools/AppIconStageProbe.swift。七款均从已签名包内 AppIcons/ 读取 512px RGBA 图片，按款式惰性缓存，最多七张；不联网、不在运行时生成图片或写入应用包。生成原图和提示词留在 Resources/AppIcons/source/，不进入应用包。tools/prepare-app-icons.swift 统一导出透明外缘和留白；经典同时生成 1024px 中间图，通过 Resources/MakeIcon.swift 重建 AppIcon.icns，系统默认图标也不保留白角。`AppIconStore` 持久化 Dengzai.AppIcon，启动时和选择时通过 NSApplication.applicationIconImage 应用到 Dock／应用切换器；不更改菜单栏图标或 Finder 的默认包图标。偏好值无效时回到经典，显示位置仍独立由 AppPresenceStore 控制。

## 随手投递

`AgentDispatch.swift` 提供目标配置与常见 AI App 自动识别、由独立快捷键（Carbon 热键 id 2）唤起的无边框非激活悬浮面板及请求代理，`AgentDispatchProtocol.swift` 是两端共享 Codable。自动化逻辑在独立 agent-dispatch worker 中按请求运行，不进入宿主、不常驻轮询。通过系统辅助功能定位精确窗口、唯一可写空输入框及唯一发送按钮，禁止键盘／剪贴板回退。投递前本地保存待核对状态，只有明确未点击或观察到提交后清除；未知结果需人工核对。协议和权限限制见 [插件指南](plugin-development.md#随手投递agent-dispatch实验版)。

随手投递的状态提示使用固定高度的上方提示区，状态切换不改变窗口尺寸，也不对输入区施加整组布局动画。卡片四周留出 56pt 透明空间容纳投影；旧拖拽坐标按原留白迁移，保持输入框的屏幕位置。
