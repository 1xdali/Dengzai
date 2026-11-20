# 灯仔｜新插件开发讨论背景

> 历史讨论快照，保留当时的设想。现行方案是仅维护灯仔内置插件，统一随 App 更新；以[插件维护指南](reference/plugin-development.md)和[发布流程](release.md)为准。

## 1. 这是什么项目

灯仔是一个原生 macOS 工作节奏伙伴。核心是随手写短笔记、看时间，以及在工作时获得低干扰的陪伴。它不是浏览器应用，也不是通用插件平台。技术栈是 Swift、AppKit、SwiftUI 和 Combine，面向 Apple Silicon，最低 macOS 13。AppKit 管应用生命周期、原生窗口、菜单、焦点、拖拽和全局快捷键；SwiftUI 负责大部分界面组合，创作编辑器使用 TextKit。仓库里仍有 `LearningNotes`、`Glint`、`Notch` 等内部名称；对用户统一叫「创作／时钟／陪伴」。

源码默认版本是 **6.0.1（构建 601）**。`main` 和本地记录的 `origin/main` 指向 `b0a336d`（主 App 的 Sparkle 签名更新和发布工作流）。当前工作区还包含未提交的**独立在线插件目录、下载与更新**实现、工作流和相关测试。讨论可以按工作区源码设计，但不要假设现有 6.0.1 安装包已经具有这套在线插件能力。

## 2. 用户现在看到什么

| 界面 | 用途与设计语言 | 新插件的接入边界 |
| --- | --- | --- |
| **创作** | 纸页式短笔记窗口；有独立创作主题、Markdown、本地草稿和图片。用户主动「收好」才提交到 Notion、Apple 备忘录或 flomo；flomo 只发送正文。 | 标题栏适合汇率这类短读数。不要打断输入、抢焦点，或把插件动作和笔记保存混成一个操作。 |
| **陪伴** | 屏幕顶部的紧凑条，按实际刘海布局，无刘海不留假缺口。显示时间，可选行情和 Apple Music／Spotify；简洁模式可点击展开操作。时间小蛇还可拖到侧边。 | 适合少量、可扫一眼的状态。复杂设置或内容不要挤进常驻顶栏。 |
| **时钟** | 可拖动的桌面仪表：主屏显示时分，可选小屏、行情播报和换肤摇杆。六套整机主题：金属、终端、灯仔、软胶、像素、蓝图。现有小屏可切航程／小蛇或按分钟轮动。 | 小屏不是任意插件插槽。若接入，要处理安装状态、点击／拖拽分流和不同主题，不改变既有读时与拖动体验。 |
| **设置／功能浮窗** | 设置是独立原生窗口，白色侧栏、分组卡片和统一操作按钮；「插件」页负责安装和管理。航程与使用记录各有独立浮窗，一次只展开一个；前者用工程图、地图和机票，后者有 CRT／星际穿越主题。 | 首选设置承载配置，菜单栏承载按需入口；只有需要查看细节或持续交互，再加独立窗口。不必强迫功能浮窗跟时钟用同一套皮肤。 |

**产品有三个工作界面，内部不是三个并列的模式。** `WindowMode` 只有 `.text` 和 `.clock`；当前 `WindowPresentation` 在 `.clock` 根据偏好选择桌面时钟或顶部陪伴的视图宿主和位置，复用主 `DengzaiPanel`。设置和功能浮窗才是另开的原生窗口。新插件通常不需要新增 `WindowMode`。窗口隐藏、功能关闭、进程停止也不是同一件事：例如收起航程浮窗不会停止计时。

## 3. 整体代码怎么分

| 位置 | 职责 |
| --- | --- |
| `Sources/App/`、`Sources/Windows/` | `AppDelegate` 组装主窗口、菜单、快捷键和功能生命周期；`ModeState` 管模式；`WindowPresentation` 管宿主切换、窗口布局、过渡和数据可见性。 |
| `Sources/Creation/`、`Sources/Appearance/` | `NotebookView`、编辑器、`NoteStore`、草稿和图片；创作主题与材质。编辑、本地落盘和远端提交是不同阶段。 |
| `Sources/Clock/`、`Sources/Companion/` | 时间模型、声音、时钟机身和小屏；顶部条的布局与展开交互。显示和材质可变，不应因此重建计时或网络任务。 |
| `Sources/Flight/`、`Sources/Hissory/` | 航程和时间小蛇的宿主代理、原生浮窗、界面和模型；供 worker 编译的引擎用编译条件隔离。 |
| `Sources/Settings/`、`Sources/Integrations/` | 设置导航、共享行／卡片／按钮；笔记、行情、汇率和音乐服务适配。Notion 密钥和 flomo 地址进系统钥匙串，不写进源码或普通偏好。 |
| `Sources/Plugins/`、`Plugins/Features/` | 宿主负责目录、安装、验包和进程会话；各 `plugin.json` 指定 worker 的版本、API、编译条件和源码。`_template` 是起点，不参与构建。素材在 `Resources/`，通用类型在 `Sources/Shared/`。 |

## 4. 插件如何工作，哪里不能靠插件包解决

- **先选运行模型。** `flight`（专注航程）和 `hissory`（时间小蛇）是长驻 worker，适合持续计划、采样或维护状态；`exchange`（实时汇率）和 `agent-dispatch`（随手投递，实验功能）是短进程，按请求启动。界面属于主 App；worker 是独立 arm64 可执行文件，进程分离不等于安全沙箱。
- **长驻协议已有约定。** `FeaturePluginSession` 管进程，stdin 接收 `FeatureCommand`，stdout 输出一行一个 JSON 状态，不混入日志。先发快照，大历史后续用增量；考虑加载、错误和异常退出。收到 `stop` 或 stdin 关闭时，必须落盘并正常退出。若只是展示秒级倒计时，由宿主按截止时间渲染，不让 worker 每秒发状态。短进程参考各自 runner，并定义超时、取消和结果不明确的处理。
- **清单驱动分发，不自动接好功能。** `PluginManager` 和构建工具根据清单管理插件包及安装状态，但新功能的入口、设置详情、代理、启动／退出、更新前停机、卸载时收起 UI，都要在主 App 接线。不要把这个系统当作能加载任意 SwiftUI 模块的第三方 SDK。新增 UI、宿主能力或不兼容协议，先发支持它的 App；已有接入且协议兼容的 worker 才适合单独更新。
- **现有发布形态。** 全插件版随 App 带包，可离线按需安装；本地基础版默认不带包也没配置在线目录。当前工作区为配置了可信在线目录的构建提供按需下载和更新：验目录签名、最低宿主构建号、API 和包 SHA-256，下载校验后才替换；已安装在线插件可离线使用。在线插件更新与 Sparkle 主 App 更新是两条路径；更新或卸载插件不删除用户的历史或草稿。
- **跨插件在宿主协调。** 如果新插件要随航程阶段变化，优先让主 App 读取 `FlightStore` 的状态并转发所需事件；不要让 worker 互相调用或读写彼此的数据文件。权限按功能按需申请，仅采集所需数据，有数据就明确说明是否落盘、外传，以及在哪里删除。

## 5. 实现与验收入口

- 长驻参考 `Sources/Flight/FlightPluginProxy.swift`、`Plugins/Features/Worker.swift`；历史增量参考 `Sources/Hissory/HissoryPluginProxy.swift`。短任务参考 `Sources/Integrations/Exchange/ExchangePluginRunner.swift`；涉及系统授权或外部副作用时，再参考随手投递的错误和结果核对策略。
- 宿主入口看 `Sources/App/App.swift`、`Sources/Windows/WindowPresentation.swift`、`Sources/Settings/Preferences.swift` 和 `Sources/Plugins/PluginManager.swift`。设置外观优先复用 `SettingsControls.swift`。持久化写入用原子写，测试用临时数据目录，不碰真实用户数据。
- 构建插件：`zsh tools/build-plugins.sh`；逻辑回归：`zsh test.sh`；worker 可参考 `tools/check-feature-plugins.py` 验证启动、消息、退出落盘和重启恢复。修改代码后用 `zsh tools/restart-preview.sh` 构建并正常重启，再按 `zsh tools/verify-preview.sh <场景>` 做定向回归并重做原 UI 操作。只在明确要求时打安装包。
- 原始资料：[使用说明](usage.md)、[架构与维护](architecture.md)、[插件开发](reference/plugin-development.md)、[构建与发布](release.md)。浏览历史交互记录时，以当前源码为准。

## 6. 我想和你讨论的新插件

- **想法：**［它帮谁在什么时刻解决什么问题？现在的操作有什么麻烦？］
- **理想路径：**［用户在哪里触发、第一眼看到什么、最少几步完成？］
- **数据／约束：**［它需要读写什么，是否联网、需要系统权限或依赖其他功能？不想做什么？］

请先一起敲定产品与架构，不急着写代码。判断它更适合做内建功能、短进程插件还是长驻插件，解释理由。给出一个足够小的 MVP：入口、交互流程、宿主／worker 各负责什么、数据和协议如何走、何时申请权限。如果有后台工作，说清楚窗口隐藏、锁屏／睡眠、退出或插件被卸载时该怎样；如果有外部提交，说清楚结果不明时如何避免重复提交。最后列出需要改的文件、必须升级主 App 的部分，以及最小可重复验收场景。优先沿用现有入口和组件，不为一个插件顺带重写框架。
