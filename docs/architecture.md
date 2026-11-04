# 代码职责与边界

更新：2026-11-03。保持原生 AppKit 窗口 + SwiftUI 界面，不引入额外框架。

| 职责 | 文件 | 边界 |
| --- | --- | --- |
| 启动、菜单、应用生命周期 | `App.swift` | 创建一个窗口，连接各状态对象；隐藏时暂停数据请求与声音 |
| 原生窗口及指针序列 | `DengzaiPanel.swift`、`ClockClickGate.swift` | 拖拽判定集中，按钮统一检查，避免每个按钮各写一套手势 |
| 模式、设置返回路径、窗口过渡 | `ModeState.swift`、`WindowPresentation.swift` | 先冻结来源画面，目标内容固定尺寸，最后重建边框，保持右上角锚点 |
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
| 图片缩略图缓存 | `ThumbnailCache.swift` | ImageIO 下采样，24MiB/40 项的逐出预算 |
| 时钟、数据、配色 | `GlintClockModel.swift`、`GlintController.swift`、`ClockPaletteState.swift` | 秒级数据与文本主题隔离；音频按需创建、静音暂停 |
| 合约行情与汇率 | `MarketData.swift`、`MarketStore.swift`、`ForeignExchange.swift` | WebSocket 与分钟查询保持独立；持久化请求预算与限流期限 |
| 写作头像 | `NoteCompanion.swift`、`CompanionDrawing.swift`、`CompanionFace.swift` | 输入状态、原生局部重绘、纯时间采样的轮廓和视线；不逐帧刷新编辑器 |
| 保留宿主的可见性 | `WindowVisibility.swift` | 窗口隐藏、最小化、脱离宿主与应用隐藏时暂停局部动画 |

`Core.swift` 只保留共享常量和错误类型。原来的大文件不是按行数拆分，而是按存储、内容、网络三种边界拆开，JSON 和偏好键没有重命名。

未继续拆分 `Theme.swift` / `ThemePicker.swift` 和编辑器的排版事务：这些部分各自仍有共同状态，当前没有证据说明再加一层通用管理器会改善性能。Phosphor 图标是生成源码，继续由 `tools/generate-phosphor.py` 维护，避免手工拆散路径数据。

`test.sh` 通过 `UNIT_TEST` 编译全部应用源码，测试文件中的自定义轻量运行器逐项执行并自动计数；它不是 XCTest 的发现机制。`test-window.sh` 及 `tools/*Probe.swift` 验证真实原生视图/事件路径。发布构建仍使用 `build.sh`，负责打包资源和许可；SwiftPM 裸可执行文件不等同于完整 App 包。

## 模式过渡与链接栏

启动时为保留的文本宿主完成布局和一次离屏绘制，提前建立 TextKit、字体及当前纸纹绘制资源；绘制图片不保留、不用于过渡。已连接时提前读取并缓存钥匙串密钥。

时钟与文本模式使用各自的实时宿主，过渡时保持最终内容尺寸，只改变位置与透明度，不使用文本页截图或图片缓存。设置页来源仍在路由变化前临时冻结，避免设置 tab 闪烁；进入文本页的目标始终为原生实时编辑器。两种模式共用无边框 NSPanel 结构，不切换原生标题栏；文本页用内容层保留 10pt 圆角。面板显式转发关闭到 delegate，保留关闭返回时钟；文本页可编辑、缩放，时钟仍使用尺寸预设。

窗口尺寸与透明度由 AppKit 的 NSAnimationContext 同步驱动，无主线程 60Hz Timer。右上角锚点、0.22 秒时长、末帧边框重建和减少动态效果分支保持不变。

链接栏独立为 `NoteLinkInput`，固定 32pt 高度；占位文字、长链接粘贴、清空和不同宽度都不会改变正文可用高度。Notion 字段探测结果没有变化时，不重复发布 target 更新。

`test-window.sh` 检查预热后的原生编辑器、过渡中使用真实文本编辑器、链接栏高度、右上角锚点及重复/反向切换后的草稿与专注保留；同时输出首次展开准备时间及主循环采样间隔。该采样不是显示器帧时间或跨设备流畅度保证。

## 无箭头控制面板

专注与活动共用 `ArrowlessControlPanel` 管理的圆角无边框子 NSPanel，不依赖 NSPopover 的箭头或私有视图。面板跟随主窗口移动，限制在屏幕可见范围内；Esc、点击外部、应用隐藏或失活时关闭。切换面板只替换内容，普通状态刷新保留输入焦点。工作计时起点在模型首次初始化时立即保存，避免首次退出再启动重新起算。

创作与设置窗口的最小宽度均为 280pt。编辑器尺寸取独立保存的 editor frame；设置页的程序化缩放不会覆盖此尺寸，返回后恢复原宽度。标题栏模式控件与汇率之间减少留白以适应窄窗。

经典时钟背景与强调编辑按钮共用 ClockAnticipation：暖色渐变、现有秒数进度、提醒强度和 0.3 秒过渡保持同步，按钮光晕也使用时钟的暖色；无独立秒数门槛。
