# 功能插件开发

长驻插件参考 `flight`（专注航程）和 `hissory`（时间小蛇）；单次短进程参考 `exchange`（实时汇率）和 `agent-dispatch`（随手投递）。

## 1. 运行模型

- 插件是一个独立的 arm64 命令行可执行文件（worker），不链接进主 App。主 App 只保留界面、JSON 协议类型和代理对象。
- 长驻插件由 `Sources/Plugins/FeaturePluginSession.swift` 启动：stdin 接收命令，stdout 输出状态，均为一行一个 JSON（NDJSON）。stderr 被丢弃，调试输出不要写 stdout。
- 启动参数：宿主目前不传参数；`--data-root <目录>` 仅供测试脚本指定临时数据目录。未指定时插件自己决定 Application Support 下的存储路径。
- 宿主关闭 stdin 或发送 `{"action":"stop"}` 时，插件必须保存数据并以退出码 0 退出。宿主最多等待 4 秒，超时会拒绝卸载并提示用户。
- 单行状态上限 64 MiB；宿主在主线程按接收顺序应用当前会话的状态，丢弃旧会话数据。航程进程退出后可从设置重启；新操作在启动期间排队，不回放旧进程未确认的操作。

## 2. 目录结构

```
Plugins/Features/
  Worker.swift          # flight / hissory 共用的 worker 入口（按编译条件切换）
  agent-dispatch/       # 清单与短进程源码
  exchange/             # 清单与短进程源码
  flight/plugin.json
  hissory/plugin.json
  _template/            # 最小模板；下划线开头的目录不会被构建
    plugin.json
    Worker.swift
```

新建插件：复制 `_template` 为 `Plugins/Features/<id>/`，修改 `plugin.json` 和 `Worker.swift`。目录名必须等于 `id`。

## 3. 清单 plugin.json

```json
{
  "id": "eye-rest",
  "name": "护眼休息",
  "summary": "按专注节奏提醒远眺与起身。",
  "version": "1.0.0",
  "api": 1,
  "order": 40,
  "defines": ["FEATURE_WORKER"],
  "sources": ["Plugins/Features/eye-rest/Worker.swift"]
}
```

| 字段 | 说明 |
| --- | --- |
| `id` | 必须匹配 `^[a-z][a-z0-9-]{1,31}$`，并与目录名一致。它同时是安装目录名，宿主 `PluginFiles.isValidID` 会拒绝其他形式。 |
| `name` / `summary` | 显示在设置页插件目录中。 |
| `version` | `主.次.修订`，各段为不带前导零的非负整数。改动插件后递增；线上发布只生成新版本，已发布的相同版本沿用原包。 |
| `minimumHostBuild` | 可选，正整数。在线版所需的最低灯仔构建号（`CFBundleVersion`）；未填时使用发布工作流的输入。 |
| `api` | 目前只能是 `1`。 |
| `order` | 可选，决定目录排序（默认 1000，同值按 id）。 |
| `experimental` | 可选布尔值，`true` 在「实验室」分组并展示标签；默认归入「正式」。旧目录未标注的随手投递仍归入「实验室」。 |
| `replaces` | 可选，列出受信任的旧 `version` 和原包 `sha256`。仅当本机已有匹配的完整安装时，用随 App 签名的内置包离线更新。 |
| `defines` | 可选，编译条件，逐个以 `-D` 传给 swiftc。 |
| `sources` | 相对仓库根目录的 Swift 源文件。可以复用 `Sources/` 中的模型文件，但不要引入依赖 SwiftUI 窗口或 `@main` 的文件。 |

## 4. 协议

长驻插件的命令统一是 `FeatureCommand`（`Sources/Plugins/FeaturePluginProtocol.swift`）：

```json
{"action":"<名称>","value":"可选字符串","number":1,"date":0,"flag":true}
```

`date` 使用 `JSONEncoder` 默认编码（自 2001-01-01 起的秒数）。必须处理 `stop`；未知 `action` 应忽略。

插件输出的状态由插件自定义，例如 `FlightPluginState`。约定：

- 每次可见状态变化后输出一份完整快照；合并同一轮事件循环内的多次变化（参考 `FeatureWorker.schedule()`）。
- 包含 `loading` 与 `error` 字段，便于宿主显示「正在加载」「运行中」或错误。
- 大数据只在首次发送（参考小蛇 `history` 字段），之后发送增量。
- 航程在读取完成后发一次全量机票；后续 `ticketOffset` 是宿主已有的机票数，`ledger.tickets` 仅包含其后的新增机票。无新增时为空数组。偏移不符时宿主请求 `ticket-history` 补一份全量。磁盘格式不变。
- 新增状态类型放在 `FeaturePluginProtocol.swift` 或新文件中，并同时加入插件 `sources` 和主 App 编译，保证两端 Codable 结构一致。

## 5. 宿主侧接入

清单驱动的部分（无需改宿主代码）：构建、打包、`PluginCatalog.json`、设置页插件目录的安装／卸载与校验。

需要手写的部分：

1. 代理对象：仿照 `Sources/Flight/FlightPluginProxy.swift`，检查插件是否已安装，用 `FeaturePluginSession` 启动、发送命令和停止。
2. 生命周期：在 `App.swift` 的 `PluginManager.shared.beforeUninstall` 中停止该插件；在安装状态变化（`syncFeaturePlugins`）时启动或停止代理。
3. 界面：设置页条目（`PreferencesPage` 与 `pluginHeader`）、`PluginArtwork` 图标、需要显示时的入口（参考 `WindowPresentation.swift` 中按 `installed.contains` 控制可见性）。
4. 与专注航程联动：航程状态目前只在主 App 的 `FlightStore` 代理中可见（`phase`、`resting`、`countdown` 等）。新插件若需要按航程节奏提醒，优先由宿主读取 `FlightStore.shared` 后把相关事件以命令转发给新插件，不要让两个 worker 直接互相通信或读写对方的数据文件。时间小蛇独立根据本机活动决定陪伴状态，宿主不会转发航程休息指令。

## 6. 构建与安装

```sh
zsh tools/build-plugins.sh        # 扫描 Plugins/Features/*/plugin.json
```

产物：`.build/plugins/<id>`（已签名可执行文件）、`dist/plugins/<id>-<version>.dzplugin`、`.build/plugins/PluginCatalog.json`。成功构建后，`dist/plugins/` 只保留当前清单列出的插件包。`build.sh` 会调用该脚本并把目录清单复制进 App。签名身份沿用 `DENGZAI_SIGNING_IDENTITY`，线上地址使用 `DENGZAI_PLUGIN_BASE_URL`（见 `docs/release.md`）。

安装：构建 App 后在设置 → 插件中点击安装。宿主优先从 App 的 `Contents/Resources/Plugins/` 读取包，校验 SHA-256、id、版本和 API 后安装到 `~/Library/Application Support/DengzaiPlugins/<id>/`（`package.dzplugin` 与 `worker`）。默认清单使用 `dengzai-bundled` 标记内置包，不记录构建机路径。每次启动前会再次比对 worker 与包内容。

内置版的目录随 App 构建，内置插件和 App 一起发。启动时仅对 `replaces` 明确列出且包和工作进程均匹配的旧安装执行离线迁移。插件数据留在原目录。

在线版可单独发布。宿主先用内置公钥验证目录签名，再检查最低构建号、插件 API、版本和安装包 SHA-256。更新会下载并验证完再停止已有进程，替换包和 worker 后重新启动长驻插件。安装时把签名目录与安装包一起保存，离线启动也能验包；刷新到不兼容的目录不会改变已安装版本。私有发布的更新限制和插件测试入口见[构建与发布](../release.md#app-和插件如何更新)。若修改了宿主与 worker 的协议，请同时调整兼容要求并用对应的宿主验证。

## 7. 调试

- 直接运行 worker，手动输入命令：
  ```sh
  mkdir -p /tmp/eye && .build/plugins/eye-rest --data-root /tmp/eye
  {"action":"stop"}
  ```
- 参考 `tools/check-feature-plugins.py` 为新插件增加定向检查：临时目录启动、发送命令、等待状态、`stop` 后检查退出码与落盘文件，再次启动确认数据恢复。
- 宿主侧逻辑测试参考 `Tests/FeatureSessionTests.swift`（命令排队、正常卸载）和 `Tests/PluginTests.swift`（包校验）。运行 `zsh test.sh`。
- worker 崩溃或退出时宿主显示「插件进程已停止」；查看 `PluginManager.shared.runtime[id]` 的状态文本。

## 8. 注意事项

- stdout 只能输出状态 JSON；`print` 调试会被宿主当作坏行丢弃，用 stderr 或文件日志。
- 不要在 worker 中使用高频 Timer。提醒类插件以分钟级为主，设置 `tolerance`；需要秒级倒计时显示时由宿主根据快照中的截止时间自行渲染。
- 落盘使用原子写入；`stop` 时同步保存。父进程退出导致 stdin 关闭时也要保存后退出，避免成为孤儿进程。
- 需要通知、屏幕遮罩等 UI 的功能放在宿主侧；worker 设置 `NSApplication.setActivationPolicy(.prohibited)`（若链接 AppKit）以免出现 Dock 图标。
- 只读取完成功能所需的数据；涉及前台应用、窗口等隐私数据时在设置页说明记录范围。
- 正式 App 不应编译插件引擎代码；共享源文件用 `#if FEATURE_WORKER` / `#if UNIT_TEST` 隔离（参考 `FlightStore.swift`）。

## 随手投递（agent-dispatch，实验版）

独立短进程，源码 `Plugins/Features/agent-dispatch/Worker.swift`，共享协议为 `Sources/Plugins/AgentDispatchProtocol.swift`。宿主管理目标与草稿，每次请求校验安装包，再启动 worker；请求／响应各为一行 JSON，不驻留、不轮询。

请求含 action（inspect / permission / send）、pid、target、text。target 含 bundleID、精确 windowTitle、可选 inputHint、精确 sendTitle。worker 通过辅助功能访问指定进程，先核对 bundleID。inspect 仅输出窗口标题与控件标签，不读取聊天正文；send 只接受唯一窗口、唯一可写的空输入框和唯一发送按钮，写入后再次校验内容和窗口才执行 AXPress。无剪贴板、键盘、坐标或前台激活回退，不自动新建会话／搜索聊天；目标 App 自身可能显示窗口。后台兼容性需按具体 App 实测。

宿主有 50 秒进程期限，控件遍历上限 1800 节点，每次辅助功能调用超时 0.35 秒。输入清空仅作为提交到 App 的证据，不代表服务器接收；点击失败／超时等结果不明确时不自动重发。确认目标可用并即将启动发送动作时才持久化 pending，插件校验或目标启动失败不锁定草稿；发送中异常退出重启后仍要求手动核对并解除保护。未完成／不明确时保留灯仔原文；不会覆盖目标已有草稿。目标配置、输入草稿与待核对标记存在本机 UserDefaults；worker 不保存消息或日志、不调用网络。卸载保留配置与草稿，投递进行中拒绝卸载。

首次在插件目录安装，设置 → 随手投递（常见 AI App 自动列出），打开辅助功能授权开关；worker 的 `status` 动作只返回 `trusted`、不弹窗，`permission` 动作才请求授权；识别窗口，选择精确窗口标题，再次识别并配置输入框／发送按钮标签。只在用户点击目标图标时投递。权限应授予系统识别出的插件进程或负责启动它的灯仔，具体以系统提示为准；更新 worker 后可能需要重新授权。

定向验证：构建插件后运行 `python3 tools/check-agent-dispatch.py`。该工具创建离屏原生测试 App，检查后台 AXValue 写入、AXPress、输入清空证据、窗口／按钮不匹配拒绝、保留已有草稿和未清空时的结果不明确分支；不向真实 AI App 发消息。需执行环境已有辅助功能权限。2026-11-15 本机检查通过；豆包只读识别未返回可读取窗口，因此尚未确认其兼容性。

### 执行中补充消息（2026-11-15）

`AgentDispatchSubmitLabels` 集中定义可提交的按钮标签；`com.openai.codex` 额外接受「引导／排队」及英文标签，沿用目标 App 当前的后续消息处理方式。所有目标排除「停止」类按钮，即使自定义标签也不能把停止当发送。填入后最多等待 4.5 秒让提交控件出现，执行 AXPress 前再核对唯一输入框、文本、按钮与弹窗；单次只点击一次，结果不明确仍保留重发保护。定向检查涵盖排队与停止按钮共存、只有停止时拒绝提交，以及标签的客户端范围。
