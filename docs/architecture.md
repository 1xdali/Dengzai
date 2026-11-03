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
