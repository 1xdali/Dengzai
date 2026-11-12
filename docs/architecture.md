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

创作与设置窗口的最小宽度均为 280pt。编辑器尺寸取独立保存的 editor frame；设置页的程序化缩放不会覆盖此尺寸，返回后恢复原宽度。标题栏模式控件与汇率之间减少留白以适应窄窗。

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

- 时钟参考 [Glint](https://github.com/salahu01/glint-app)，引入版本 `dcc072e33b540f9b748168a624f5ab432fa83813`；保留 `Resources/Glint-LICENSE.txt`。复用时间模型、提示、合成音频和设备运行状态检测；灯仔使用自己的窗口、菜单、保存与更新入口。
- 写作头像轮廓与眼睛参考 [Bloub](https://github.com/jeremy-prt/bloub)，MIT，作者 Jérémy Perret，许可为 `Resources/Bloub-LICENSE.txt`；非官方 Grok 代码，不声称完全复现。
- Phosphor 及行情图标分别见 `Resources/Phosphor-LICENSE.txt`、`Resources/MarketIcons/ATTRIBUTION.md`。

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

`FlightWindowController` 持有唯一非激活 `ControlFloatingPanel`，所有飞机入口直接唤回，复用 `FlightPanel`。不挂主窗口 child、不安装失焦或外部点击关闭监听。标题空白可拖动，`flight.window.frame` 保存独立位置，重开按有效屏幕约束；收起保留宿主与页签状态，地图依托 WindowVisibility 停止隐藏刷新。模式与应用隐藏遵循 Hissory：离开陪伴收起，回来须显式唤回。窗口初始只 orderFrontRegardless，不 activate/makeKey。旧 ArrowlessControlPanel 不再承载航程。

`SnakePresence` 是纯信号状态机：App bundle 改变后四秒探头，同 App 十分钟趴下；Hissory 的 120 秒输入闲置、availability 和定时航班已手动开始休息（含等待回到工作）优先打盹。复用 Hissory 两秒采样和激活通知，无新轮询；十分钟仅表示同 App 待机，不推断深度专注。`SnakePresenceState` 仅状态改变时发布，不修改航程计时与落地规则。

`HissoryNotchAnimation.swift` 的 `SnakeMotion` 使用统一的 33 个尾至头采样点绘制游走与姿态。入睡从当前显示帧和路径位置开始，0.55 秒沿原路线减速、0.85 秒就近盘身、最后 0.4 秒闭眼；安静态为低矮舒展且睁眼，探头为 S 形下身支撑、前身竖起并左右探看。探头竖身与唤醒／探头返回采用头部引导的弧线、身体循迹跟随，避免相反姿态直接插值挤成一点；返回接回保存路线，展开后恢复游走速度。头部描边与双眼适配侧边 16×56／26×46pt 和 Notch 16×16pt，路线按头半径内缩，两种路线跨圈接点一致。

原生视图按需预绘制小位图，单一 Core Animation contents 序列播放；游走约 12fps，短过渡约 15fps，只有每段结束的一个可取消 Timer，没有 SwiftUI 逐帧发布。同状态重复配置不重启；重定向从当前离散显示帧取样，代际令牌阻止过期完成回调，隐藏／拆卸取消定时器与图层动画。隐藏期间只保存语义状态、不绘制新帧；重新可见时游走续接保存位置，姿态显示最新静态终态。减少动态效果直接显示清晰终态。`tools/SnakeMotionProbe.swift` 不实例化 tracker 或读真实存档，检查多路径连续性、闭眼顺序、边界、重入、取消与减少动态效果，并生成三个实际画布的关键帧；`--live` 可在独立原生窗口循环体验合成状态。

`FlightSouvenir.earned` 仅从满足出票门槛的历史机票 destination 推导五城纪念品，城市去重，按实际完成时间选最近一次首次获得；不使用 currentDestination，不写额外奖励档案。时间浮窗第三个「纪念品」页签展示全部已获藏品，独立居中 LCD 卡片；侧边摘要不展示纪念品。收藏页隐藏日期、筛选与用时，原时间页状态留在同一 SwiftUI 宿主中。`FlightSouvenirCard` 读取系统减少动态效果，`SouvenirFlipCard` 以本地 `@State` 控制翻面；整张卡片是原生 Button，标签设置矩形 contentShape。正背两面保持相同布局，AnimatableModifier 在旋转经过 90° 时隐藏背向内容，减少动态效果直接切换。五城背面由 `SouvenirScene.swift` 的原创 72×54 多色网格绘制，矩形与扫描转换多边形落在整数网格，Canvas 使用整数倍缩放并关闭抗锯齿；素材一次静态生成，不联网。收藏为单列可滚动卡片，每张 202pt 高、图面 162pt，正面原图案放大至 182×130pt。正背面共用布局，只显示自然中文名称；辅助功能保留当前面与切换提示，没有可见操作文案、照片占位或下载入口。`tools/SouvenirFlipProbe.swift` 只创建合成机票与非激活卡片宿主，发送原生鼠标事件并比较位图验证翻面／返回，不创建 tracker 或读取真实历史。`TravelCompanionTests` 与 `tools/TravelCompanionProbe.swift` 使用隔离合成数据，Probe 禁用地图请求并输出合成浮窗与大小两种蛇姿态截图。

侧边摘要主体为 36×154pt，收起为 18×72pt，窗口与绘制画布使用同一尺寸，不增加横向透明 padding。黑色轮廓的上下肩部以三次曲线内凹收向物理屏边，外侧圆润，左右共用轮廓镜像；肩深取 min(12pt, 宽度/3)，摘要保持 12pt，收起为 6pt。摘要内容上下各内缩 20pt（12pt 肩部＋8pt 留白），上一 App／时长组固定 27pt，蛇区 26×46pt，组间距 8pt，底部当前 App 高亮框为 23×25pt；时长单行允许适度缩字。收起蛇画布为 16×56pt，沿用原生蛇路线内缩，不缩 Notch。`HissoryDockGeometry.summaryFrames` 一次计算主体与下方 32pt 圆入口的位置，以实际轮廓保留 5pt 可见间隙；入口 frame 与主体透明肩部区域重叠 7pt，黑色轮廓不接触。左右镜像并将整组约束在 visibleFrame 内，保持主体中心与收起小蛇对应。时间入口由控制器复用独立非激活 `ControlFloatingPanel`，`HissoryDockEntry` 只含数码宠物机按钮，直接调用原 `expand()`；摘要内容不再嵌入口。两窗口之间没有透明大宿主，间隙透传桌面；圆按钮无拖拽 surface。入口仅在侧边摘要态显示，拖拽开始立即隐藏，吸边完成按摘要状态恢复；进入详情、航程、Notch、隐藏及 stop 时收起。原小蛇指针循环、拖拽源宿主保留和 Notch 绘制未改。定向原生验证见 `tools/SideDockEntryProbe.swift`。

航程／时间浮窗使用 willShowFlight 与 willShowTime 两个单向通知，只有通过可见性门槛的展开动作发送，对方仅收起、不转发通知，避免 hide/toggle 递归与反转。侧边摘要展开也通过同一入口；离开陪伴及应用隐藏仍由原可见性路径控制。航程宿主固定 400pt、地图 172pt，单行顶栏不重复标题。HissorySidebarController 支持注入 tracker、FlightStore 和 UserDefaults，原生合成 Probe 使用临时目录及独立偏好域，不读取真实存档。
