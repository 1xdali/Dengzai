# 构建与发布

当前版本 1.13.2（构建 622），支持 Apple Silicon／macOS 13 及以上。需 Xcode Command Line Tools。

升级到 1.3 会迁移旧版的创作偏好和部分窗口位置到新键名。降级时，旧版不会读取新键名；如需保留旧版设置，升级前请备份偏好。

## 本地开发

```sh
zsh tools/restart-preview.sh      # 构建并正常退出、重启项目 App
zsh tools/verify-preview.sh window # 按改动选择一项或多项
```

`zsh build.sh` 生成签名的 `dist/灯仔.app`，插件中间产物留在 `.build/`；不会覆盖 `/Applications/灯仔.app`。SwiftPM 裸可执行文件不包含 App 包素材或插件目录。仅在性能相关改动时运行 `zsh performance-check.sh`；其他原生检查见[探针说明](../tools/probes/README.md)。

健身收藏可用 `zsh tools/fitness-preview.sh` 打开隔离预览。它使用独立的 Bundle ID，样本、插件安装和存档都在本工作区 `.build/previews/fitness-collection/`。运行 `zsh tools/fitness-preview.sh verify` 可检查真实分享解析、内置包的安装与卸载、五条官方视频的画面进展与播放器移除，以及重启持久化。页面截图输出到同目录的 `screenshots/`。此检查需要访问抖音和本机窗口截图权限。

插件清单由 `Plugins/Features/*/plugin.json` 生成，清单和对应的插件包都随 App 签名。用户把 App 拖进「应用程序」后，即可从「设置 → 插件」离线安装。插件仅随 App 更新。详见[插件指南](reference/plugin-development.md)。

## 改动验收

1. 先写下用户怎么触发、预期看到什么；能重现时先确认旧行为。改完后重启预览，亲自操作同一路径并核对结果。权限、屏幕硬件或真实指针不可用时，记录实际覆盖范围。
2. 用 `zsh tools/verify-preview.sh <场景>` 跑相关回归，不必全跑。可一次传多个场景；任一失败即停止，先修或说明阻碍，再复验。
3. 界面测试使用合成数据和临时目录；不为验收写真实笔记、投递消息或安装插件。探针注入事件不能证明系统会把真实鼠标事件交给透明窗口；遇到穿透按[鼠标复盘](history/clock-pointer-pass-through.md)分层检查。

TradingView 唤起可在解锁桌面、显示陪伴顶栏行情并退出 TradingView 后运行 `swift tools/probes/TradingViewColdLaunchProbe.swift`。探针从 Finder 前台点按行情，核对冷启动和复用已有进程。保持灯仔运行，正常退出 TradingView 后再次运行探针，可核对退出后重新启动。

软件更新可运行 `zsh tools/check-app-update-settings.sh`：用本机签名测试源、临时 App 和原生设置页按钮验证下载进度、固定窗口与更新重启。

| 场景 | 检查什么 |
| --- | --- |
| `logic` | 逻辑与持久化回归（`test.sh`） |
| `plugins` | 使用隔离的内置包验证离线安装与卸载、侧栏显隐，以及「答案之书」设置页的打开入口、简繁同步、清除记录确认与保留计次，不接触用户的插件或数据。 |
| `plugin-launcher` | 使用隔离偏好从「通用」录制并恢复 Shift 组合键，点「启动」验证插件筛选、图标无障碍名称、朝屏幕内侧展开、逐张开合与中途反向、叠牌命中和键盘选择。`DENGZAI_VERIFY_POINTER=1` 额外验证 Finder 在前台时系统派发的全局快捷键和鼠标点击。 |
| `market-weather` | 用隔离设置与模拟网络操作陪伴、时钟的交易对选择和天气城市搜索，核对实际小屏读数及插件优先级。 |
| `onboarding` | 3 步引导的欢迎页、三种启动方式真实预览、偏好就绪页、完整按钮点击区域、跳过和关窗；使用隔离偏好并导出三页截图 |
| `window` | 原生主窗、小屏、独立设置与禅模式窗框（`test-window.sh`）。`DENGZAI_VERIFY_ZEN_ONLY=1` 单独核对禅模式留白、动画中途反向与纸面位置。桌面解锁后可加 `DENGZAI_VERIFY_POINTER=1` 核对鼠标触发；整组还覆盖 Finder 前台时陪伴栏显隐。 |
| `creation-theme` | 在隔离创作窗点按色球、联名卡和外观选项，核对日夜换肤、重开时的选中分组、偏好恢复和草稿保留；导出日夜截图。 |
| `companion-toolbar` | 隔离偏好下核对旧标志项迁移、预设、时间与小蛇的位置及插件显隐；检查两排单图标的可见轮廓和居中，并截图；设置 `DENGZAI_VERIFY_POINTER=1` 额外通过系统鼠标事件验收窗口未获焦时的首次拖拽、四区拖放，以及按住项目来回拖动时相邻图标实时让位 |
| `companion-daylight` | 使用隔离设置、原生陪伴栏视图与固定本地时间，核对开合、顶部无描边、两侧和底部光色，以及设置中两个同排开关可独立点按和保存；截图在 `.build/previews/companion-daylight/`。相机避让可模拟验证，真实刘海与鼠标派发仍需要对应设备。 |
| `companion-music` | 点按原生设置里的 App 图标，核对未安装时隐藏、安装后显示、移除后回退，以及模拟 Spotify 在两种陪伴布局中的连接、封面和播放控制。 |
| `clock` | 离线整机换肤、尺寸和宿主稳定性；含像素启动后切金属、设置同步刷新和行情开关场景；另检查向左拉动、回位、每轮覆盖全部主题和机身拖动 |
| `flight` | 预览构建后的航程／小蛇进程，检查双向切换、保存和重启；不是设置页操作的替代 |
| `hissory-icon` | 在隔离 App 中切换灯仔和 Finder，检查顶部小蛇跟随前台，并使用通用设置选定的图标。 |
| `hissory-theme` | 在原生使用记录浮窗点按两套主题，检查日期、页签和记录不变、重开保留主题，并导出两页截图 |
| `answer-book` | 校验 348 条双语答案库与旧记录兼容；用隔离数据点按无标题栏面板，核对封面翻开、按方向翻页、边界不回绕、计次、超额确认、合书后收起、翻页中取消、问题记录、重载、跨天与减少动态效果；截取翻页与合书中间帧。 |
| `calc-pad` | 用隔离存档打开投资算盘，点按右侧答案插入引用，核对增删行后引用和小计跟随、撤销、删除被引用行不串行、跨币种相加，报告 800 行输入与滚动耗时并导出截图。 |
| `water-drop` | 使用隔离存档打开陪伴鱼缸、独立悬浮窗和水世界，核对窗口、快捷饮水配置及落盘，并导出截图。`DENGZAI_WATER_DROP_FRESH_START=1` 检查初始空鱼缸、记录第一口、孵化和存档。`DENGZAI_WATER_DROP_ECOLOGY_ONLY=1` 检查生态解锁与鱼蛋交互。`DENGZAI_WATER_DROP_WINDOW_ONLY=1` 检查窗口暂停和恢复。`DENGZAI_WATER_DROP_GULP_ONLY=1` 检查「一大口」写入 30 mL 并显示倒计时，同时报告按钮动作耗时和主线程最长采样间隔。可加 `DENGZAI_WATER_DROP_LONG_HISTORY=1` 测一万条历史，或用 `DENGZAI_WATER_DROP_MUTE=1` 静音对照。 |

例如：换肤要在独立设置里连续点几种主题，观察整机是否更新，再跑 `clock`；航程要在设置里来回切换自动和定时并看实际状态，再跑 `flight`。如无法安全操作真实状态，用隔离探针并在交付时明确说明。

## 安装包与签名

仅在用户要求生成安装包时运行 `zsh tools/package.sh`。产物是 `dist/灯仔.dmg`，总是包含全部插件，通过验证后替换上一份 DMG。`dist/` 仅用于当前 App、最新 DMG 和对应校验文件。此脚本封装 `dist/灯仔.app`，需要 Finder 图形会话；背景源图在 `Resources/dmg/`，窗口和图标坐标由 `tools/make-dmg.sh` 维护。对外分发且需要应用内升级时，使用启用了公开更新源的 Actions 正式 DMG。

默认优先使用本机 `Sidebrain Local Signing`，否则临时签名；这不等于 Developer ID 公证。正式分发可在构建前设置 `DENGZAI_SIGNING_IDENTITY` 和 `DENGZAI_NOTARY_PROFILE`，由脚本签名、公证并装订票据。不要提交账户凭据。

打包脚本生成相邻的 `.sha256` 文件。交付前校验并只读挂载 DMG，核对版本、构建号、签名、主程序及全部内置插件。随后提交对应源码、资源、测试和文档到本地 Git，不纳入 `.build/` 和 `dist/`，未经要求不推送。旧版发布结果见 Git 历史，单项测量见[历史索引](history/README.md)。

## 自动发布到私有 GitHub Releases

`1xdali/Dengzai` 保持私有。推送 `main` 时，Actions 以构建号最高的正式 Release 为基准。版本未变时只上传测试附件；要发新版，在 `tools/release-defaults.env` 同时提高 App 版本号和构建号，再推送 `main`。从 6.0.3 调整为 1.0 是一次性例外，构建号仍从 603 增至 604，后续版本从 1.0 继续递增。Actions 会生成一个包含全部插件的正式 DMG，并自动发布到[私有 Releases](https://github.com/1xdali/Dengzai/releases)，不用再点 Publish。

没有配置公开更新源时，Release 只包含 DMG 和校验文件，用户通过 DMG 安装或升级。配置公开更新源后，正式 Release 还会附带 Sparkle 更新 ZIP 和签名 `appcast.xml`。之前安装的包若还没有更新源，需要手动装一次带更新源的新版。启用应用内更新时，在私有仓库的 **Settings → Secrets and variables → Actions** 配置：

| 类型 | 名称 | 值 |
| --- | --- | --- |
| Variable | `DENGZAI_UPDATE_REPOSITORY` | 你用来托管下载文件的公开 GitHub 仓库，格式 `owner/repo`。发版后保持同一个地址。 |
| Variable | `DENGZAI_UPDATE_PUBLIC_KEY` | Sparkle Ed25519 公钥。 |
| Secret | `DENGZAI_SPARKLE_PRIVATE_KEY` | 对应的 32 字节 Ed25519 私钥种子的 Base64，用于签名 App 更新。私钥须备份，不能放进源码或公开仓库。 |

签名密钥可用 Sparkle SDK 的 `bin/generate_keys --account dengzai-release` 创建并保存在钥匙串。`-p` 输出公钥，`-x <仓库外的临时文件>` 导出私钥供写入 Actions Secret。发布前应限制临时文件权限，录入后清除临时导出文件。

## 手动把正式包放到公开仓库

1. 从私有 Release 下载所有附件，在指定的公开仓库创建**同名 tag**（例如 `v1.0`）的正式 Release，把附件原名上传，然后发布并设为 **Latest**。
2. `Dengzai-<版本>-arm64.dmg` 供首次安装；同名 `.zip` 配 `appcast.xml` 供应用内升级，`SHA256SUMS.txt` 供核对。保持附件原名和内容不变。插件随同一个 App 分发，无需上载 `.dzplugin`。
3. 用户装好后在「设置 → 关于 → 软件更新」检查新版。新版第一次启动时会替换已安装插件的工作进程，保留安装状态。各插件按自己的存档格式处理升级。水滴星球从格式 1–3 升到格式 4 时会重置旧进度，范围见[水滴星球使用说明](usage.md#水滴星球)。旧安装若没有更新源，或曾使用已停用的轻量更新地址，先手动安装一次新版 DMG。GitHub Actions 的临时 macOS 签名没有 Apple 公证；正式发给用户前，用接收方 Mac 从上一版测试一次下载安装和应用内升级。
