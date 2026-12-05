# 构建与发布

当前版本 1.13.6（构建 626），支持 Apple Silicon／macOS 13 及以上。需 Xcode Command Line Tools。

升级到 1.3 会迁移旧版的创作偏好和部分窗口位置到新键名。降级时，旧版不会读取新键名；如需保留旧版设置，升级前请备份偏好。

## 本地开发

```sh
zsh tools/restart-preview.sh      # 构建并正常退出、重启项目 App
zsh tools/verify-preview.sh window # 按改动选择一项或多项
```

`zsh build.sh` 生成签名的 `dist/灯仔.app`，不会覆盖 `/Applications/灯仔.app`。SwiftPM 裸可执行文件不包含 App 包素材。仅在性能相关改动时运行 `zsh performance-check.sh`；其他原生检查见[探针说明](../tools/probes/README.md)。

## 改动验收

1. 先写下用户怎么触发、预期看到什么；能重现时先确认旧行为。改完后重启预览，亲自操作同一路径并核对结果。权限、屏幕硬件或真实指针不可用时，记录实际覆盖范围。
2. 用 `zsh tools/verify-preview.sh <场景>` 跑相关回归，不必全跑。可一次传多个场景；任一失败即停止，先修或说明阻碍，再复验。
3. 界面测试使用合成数据和临时目录；不为验收写真实笔记。探针注入事件不能证明系统会把真实鼠标事件交给透明窗口；遇到穿透按[鼠标复盘](history/clock-pointer-pass-through.md)分层检查。

TradingView 唤起可在解锁桌面、显示陪伴顶栏行情并退出 TradingView 后运行 `swift tools/probes/TradingViewColdLaunchProbe.swift`。探针从 Finder 前台点按行情，核对冷启动和复用已有进程。保持灯仔运行，正常退出 TradingView 后再次运行探针，可核对退出后重新启动。

软件更新可运行 `zsh tools/check-app-update-settings.sh`：用本机签名测试源、临时 App 和原生设置页按钮验证下载进度、固定窗口与更新重启。

| 场景 | 检查什么 |
| --- | --- |
| `logic` | 逻辑与持久化回归（`test.sh`） |
| `card-toaster` | 用隔离卡包测三张大图的保存和冷预览，并用原生窗口核对写卡、短拉、完整下拉、换卡、收起和高清导出复用。 |
| `market-weather` | 用隔离设置与模拟网络操作陪伴、时钟的交易对选择和天气城市搜索，核对实际小屏读数。 |
| `onboarding` | 3 步引导的欢迎页、三种启动方式真实预览、偏好就绪页、完整按钮点击区域、跳过和关窗；使用隔离偏好并导出三页截图 |
| `window` | 原生主窗、小屏、独立设置与禅模式窗框（`test-window.sh`）。`DENGZAI_VERIFY_ZEN_ONLY=1` 单独核对禅模式留白、动画中途反向与纸面位置。桌面解锁后可加 `DENGZAI_VERIFY_POINTER=1` 核对鼠标触发；整组还覆盖 Finder 前台时陪伴栏显隐。 |
| `creation-theme` | 在隔离创作窗点按色球、联名卡和外观选项，核对日夜换肤、重开时的选中分组、偏好恢复和草稿保留；导出日夜截图。 |
| `companion-toolbar` | 隔离偏好下核对旧标志项迁移、预设与位置；检查两排单图标的可见轮廓和居中，并截图；设置 `DENGZAI_VERIFY_POINTER=1` 额外通过系统鼠标事件验收窗口未获焦时的首次拖拽、四区拖放，以及按住项目来回拖动时相邻图标实时让位 |
| `companion-music` | 点按原生设置里的 App 图标，核对未安装时隐藏、安装后显示、移除后回退，以及模拟 Spotify 在两种陪伴布局中的连接、封面和播放控制。 |
| `clock` | 离线整机换肤、尺寸和宿主稳定性；含分钟读数刷新、像素启动后切金属、设置同步刷新和行情开关场景；另检查向左拉动、回位、每轮覆盖全部主题和机身拖动 |

例如：换肤要在独立设置里连续点几种主题，观察整机是否更新，再跑 `clock`。如无法安全操作真实状态，用隔离探针并在交付时明确说明。

## 安装包与签名

仅在用户要求生成安装包时运行 `zsh tools/package.sh`。产物是 `dist/灯仔.dmg`，通过验证后替换上一份 DMG。`dist/` 仅用于当前 App、最新 DMG 和对应校验文件。此脚本封装 `dist/灯仔.app`，需要 Finder 图形会话；背景源图在 `Resources/dmg/`，窗口和图标坐标由 `tools/make-dmg.sh` 维护。对外分发且需要应用内升级时，使用启用了公开更新源的 Actions 正式 DMG。

默认优先使用本机 `Sidebrain Local Signing`，否则临时签名；这不等于 Developer ID 公证。正式分发可在构建前设置 `DENGZAI_SIGNING_IDENTITY` 和 `DENGZAI_NOTARY_PROFILE`，由脚本签名、公证并装订票据。不要提交账户凭据。

打包脚本生成相邻的 `.sha256` 文件。交付前校验并只读挂载 DMG，核对版本、构建号、签名与主程序。随后提交对应源码、资源、测试和文档到本地 Git，不纳入 `.build/` 和 `dist/`，未经要求不推送。旧版发布结果见 Git 历史，单项测量见[历史索引](history/README.md)。

## 自动发布到私有 GitHub Releases

`1xdali/Dengzai` 保持私有。推送 `main` 时，Actions 以构建号最高的正式 Release 为基准。版本未变时只上传测试附件；要发新版，在 `tools/release-defaults.env` 同时提高 App 版本号和构建号，再推送 `main`。从 6.0.3 调整为 1.0 是一次性例外，构建号仍从 603 增至 604，后续版本从 1.0 继续递增。Actions 会生成正式 DMG 并自动发布到[私有 Releases](https://github.com/1xdali/Dengzai/releases)，不用再点 Publish。

没有配置公开更新源时，Release 只包含 DMG 和校验文件，用户通过 DMG 安装或升级。配置公开更新源后，正式 Release 还会附带 Sparkle 更新 ZIP 和签名 `appcast.xml`。之前安装的包若还没有更新源，需要手动装一次带更新源的新版。启用应用内更新时，在私有仓库的 **Settings → Secrets and variables → Actions** 配置：

| 类型 | 名称 | 值 |
| --- | --- | --- |
| Variable | `DENGZAI_UPDATE_REPOSITORY` | 你用来托管下载文件的公开 GitHub 仓库，格式 `owner/repo`。发版后保持同一个地址。 |
| Variable | `DENGZAI_UPDATE_PUBLIC_KEY` | Sparkle Ed25519 公钥。 |
| Secret | `DENGZAI_SPARKLE_PRIVATE_KEY` | 对应的 32 字节 Ed25519 私钥种子的 Base64，用于签名 App 更新。私钥须备份，不能放进源码或公开仓库。 |

签名密钥可用 Sparkle SDK 的 `bin/generate_keys --account dengzai-release` 创建并保存在钥匙串。`-p` 输出公钥，`-x <仓库外的临时文件>` 导出私钥供写入 Actions Secret。发布前应限制临时文件权限，录入后清除临时导出文件。

## 手动把正式包放到公开仓库

1. 从私有 Release 下载所有附件，在指定的公开仓库创建**同名 tag**（例如 `v1.0`）的正式 Release，把附件原名上传，然后发布并设为 **Latest**。
2. `Dengzai-<版本>-arm64.dmg` 供首次安装；同名 `.zip` 配 `appcast.xml` 供应用内升级，`SHA256SUMS.txt` 供核对，`dengzai.rb` 可直接提交到公开 Homebrew Tap 仓库（`Casks/dengzai.rb`）供用户通过 `brew install --cask <owner>/dengzai/dengzai` 免隔离弹窗安装。保持附件原名和内容不变。
3. 用户装好后在「设置 → 关于 → 软件更新」检查新版。旧安装若没有更新源，或曾使用已停用的轻量更新地址，先手动安装一次新版 DMG。GitHub Actions 的临时 macOS 签名没有 Apple 公证；正式发给用户前，用接收方 Mac 从上一版测试一次下载安装和应用内升级。
