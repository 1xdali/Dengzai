# 构建与发布

当前版本 6.0.1（构建 601），支持 Apple Silicon／macOS 13 及以上。需 Xcode Command Line Tools。

## 本地开发

```sh
zsh tools/restart-preview.sh      # 构建并正常退出、重启项目 App
zsh tools/verify-preview.sh window # 按改动选择一项或多项
```

`zsh build.sh` 生成签名的 `dist/灯仔.app` 和 `dist/plugins/`；不会覆盖 `/Applications/灯仔.app`。SwiftPM 裸可执行文件不包含 App 包素材或插件目录。仅在性能相关改动时运行 `zsh performance-check.sh`；其他原生检查见[探针说明](../tools/probes/README.md)。

插件清单由 `Plugins/Features/*/plugin.json` 生成，清单和对应的插件包都随 App 签名。用户把 App 拖进「应用程序」后，即可从「设置 → 插件」离线安装，无需单独发插件包。如需配置线上来源，可用 `DENGZAI_PLUGIN_BASE_URL`。详见[插件指南](reference/plugin-development.md)。

## 改动验收

1. 先写下用户怎么触发、预期看到什么；能重现时先确认旧行为。改完后重启预览，亲自操作同一路径并核对结果。权限、屏幕硬件或真实指针不可用时，记录实际覆盖范围。
2. 用 `zsh tools/verify-preview.sh <场景>` 跑相关回归，不必全跑。可一次传多个场景；任一失败即停止，先修或说明阻碍，再复验。
3. 界面测试使用合成数据和临时目录；不为验收写真实笔记、投递消息或安装插件。探针注入事件不能证明系统会把真实鼠标事件交给透明窗口；遇到穿透按[鼠标复盘](history/clock-pointer-pass-through.md)分层检查。

软件更新可运行 `zsh tools/check-app-update-settings.sh`：用本机签名测试源、临时 App 和原生设置页按钮验证下载进度、固定窗口与更新重启。

| 场景 | 检查什么 |
| --- | --- |
| `logic` | 逻辑与持久化回归（`test.sh`） |
| `plugins` | 原生插件设置页从隔离的签名目录下载与更新一个插件，不接触用户的插件或数据。 |
| `onboarding` | 四步引导的原生按钮导航、全插件版的插件入口和隔离安装失败、基础版的空目录提示和继续操作；导出截图供核对，不安装真实插件或注册登录项 |
| `window` | 原生主窗、小屏和独立设置切换（`test-window.sh`） |
| `clock` | 离线整机换肤、尺寸和宿主稳定性；含像素启动后切金属、设置同步刷新和行情开关场景；另检查向左拉动、回位、每轮覆盖六套主题和机身拖动 |
| `flight` | 预览构建后的航程／小蛇进程，检查双向切换、保存和重启；不是设置页操作的替代 |
| `hissory-theme` | 在原生使用记录浮窗点按两套主题，检查日期、页签和记录不变、重开保留主题，并导出两页截图 |

例如：换肤要在独立设置里连续点几种主题，观察整机是否更新，再跑 `clock`；航程要在设置里来回切换自动和定时并看实际状态，再跑 `flight`。如无法安全操作真实状态，用隔离探针并在交付时明确说明。

## 安装包与签名

仅在用户要求生成安装包时，按本次要求选择下表中的入口。只要求一种就只打那一种；要求两种时依次运行。若对话里没有明确包型，先确认是否需要内置插件。只准备或修改打包脚本时，不运行打包。

| 包型 | 命令 | 默认产物 |
| --- | --- | --- |
| 基础版，不带插件清单和插件包 | `zsh tools/package-without-plugins.sh` | `dist/releases/灯仔-<版本>-基础版.dmg` |
| 全插件版，内置所有功能插件，可离线按需安装 | `zsh tools/package-with-plugins.sh` | `dist/releases/灯仔-<版本>-全插件版.dmg` |

两种包共用构建和封装流程，分别构建到 `dist/base/灯仔.app` 和 `dist/灯仔.app`。构建脚本共享临时目录，请依次运行。安装后的 App 名称和标识相同，在同一个「应用程序」目录中会互相替换。打包需要 Finder 图形会话；背景源图在 `Resources/dmg/`，窗口和图标坐标由 `tools/make-dmg.sh` 维护。

默认优先使用本机 `Sidebrain Local Signing`，否则临时签名；这不等于 Developer ID 公证。正式分发可在构建前设置 `DENGZAI_SIGNING_IDENTITY` 和 `DENGZAI_NOTARY_PROFILE`，由脚本签名、公证并装订票据。不要提交账户凭据。

打包脚本生成相邻的 `.sha256` 文件。交付前校验并只读挂载 DMG，检查版本、构建号、严格签名及包内主程序与本机构建一致；基础版须没有插件清单和目录，全插件版须包含清单中的全部插件包。随后提交对应源码、资源、测试和文档到本地 Git，不纳入 `.build/` 和 `dist/`，未经要求不推送。旧版发布结果见 Git 历史，单项测量见[历史索引](history/README.md)。

## GitHub Releases 和应用内更新

源码保留在私有的 `1xdali/Dengzai`。另建一个公开的发布仓库（例如 `1xdali/Dengzai-releases`），只发布可安装的 DMG、Sparkle 更新 ZIP、更新清单及独立插件包。创建时初始化一个 README（发布工作流需要默认分支）。不要把源码仓库改成公开，也不要在 App 里放 GitHub token。轻量版不使用全插件版的 Sparkle 更新源，两种 DMG 安装时会互相替换。

在源码仓库的 **Settings → Secrets and variables → Actions** 一次性配置：

| 类型 | 名称 | 值 |
| --- | --- | --- |
| Variable | `DENGZAI_RELEASE_REPOSITORY` | 公开发布仓库的 `owner/repo` |
| Variable | `DENGZAI_UPDATE_PUBLIC_KEY` | 对应 Sparkle 公钥 |
| Secret | `DENGZAI_SPARKLE_PRIVATE_KEY` | 同一把 Sparkle Ed25519 私钥种子的 Base64，保留一份安全备份 |
| Secret | `DENGZAI_RELEASE_TOKEN` | 只授权到公开发布仓库、具有 Contents 读写权限的 fine-grained token |

在可信的 Mac 上用 `zsh tools/fetch-sparkle.sh` 找到 Sparkle SDK，再用 SDK 中的 `bin/generate_keys --account dengzai-release` 生成并保存密钥到钥匙串。`-p` 只打印公钥，`-x <私钥文件>` 导出私钥供录入 Actions Secret；私钥文件须放在仓库外，只用于配置和安全备份。不要把私钥放进提交、日志、聊天或发布附件。后续每个版本必须使用同一把密钥。

推送到源码仓库的 `main` 会自动测试并打出全插件和轻量两个 DMG。产物在该次 **Actions → macOS app update** 的 Artifacts 中，版本和构建号取自 `tools/release-defaults.env`。自动构建使用临时密钥和无效更新地址，不会公开发布，也不会向现有用户推送更新。

在私有仓库打开 **Actions → macOS app update → Run workflow**，选择 `main`，填发行版本和递增构建号（例如 `6.0.2` / `602`）。不勾选 Publish 时只生成测试构件，使用临时更新密钥与无效地址。勾选后会先完成测试与打包，再将文件上传到公开仓库的草稿，最后设为最新发布。全插件版的 ZIP 和更新清单都用 Sparkle 签名，更新源是公开仓库的 `releases/latest/download/appcast.xml`。

同一次 Actions 打包提供两种 DMG：`*-full-arm64.dmg` 内置所有插件并支持主 App 更新；`*-lite-arm64.dmg` 不含插件，可在 App 内独立下载和更新插件。两个本地打包脚本仍按上表使用；本地默认不访问在线目录，配置 `DENGZAI_PLUGIN_CATALOG_URL` 和 `DENGZAI_UPDATE_PUBLIC_KEY` 后才启用。

朋友需要手动安装一次启用了更新的全插件版，然后可在「设置 → 关于 → 软件更新」检查、下载并重启。进度显示在设置内，Sparkle 继续负责验签与安装。构建流程默认用临时 macOS 签名，Sparkle 的签名用于验证更新内容，不能替代 Apple 公证。正式给朋友使用前，在另一台 Mac 上从前一构建升级到后一构建，验证系统允许打开和替换 App、草稿与插件仍能使用。当前 Actions 配置不依赖 Apple 开发者账号，也不提供 Apple 公证。

## 独立发布插件

先配置上节同一套 Variables 和 Secrets。想让第一版轻量 DMG 装好就能看到插件，可先运行 **Actions → macOS plugin updates**。首发 `sequence` 填 `1`；`minimum_build` 填已支持在线插件且与该批插件兼容的最旧主 App 构建号，例如首个正式版为 `602` 时填 `602`。勾选 **Publish** 后才会公开发布；不勾选只上传临时签名测试构件。

以后只改一个插件时，递增该插件 `plugin.json` 的 `version`，然后用更大的 `sequence` 运行同一个工作流。已有相同版本沿用原发布包；需要更高宿主版本的插件可单独填 `minimumHostBuild`。无需重新发布主 App。主 App 和插件的发布可以分别触发。

插件包放在版本独立的 GitHub 预发行 Release，不抢占主 App 的最新版本。所有附件发布成功后，工作流才更新公开仓库 `plugin-catalog` 分支的签名 `plugins.json`。客户端通过 `https://raw.githubusercontent.com/<owner>/<repo>/plugin-catalog/plugins.json` 读取。保留目录仍引用的旧 Release；失败重试不影响旧目录和已安装插件。
