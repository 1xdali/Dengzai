# 构建与发布

当前版本 6.0.2（构建 602），支持 Apple Silicon／macOS 13 及以上。需 Xcode Command Line Tools。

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

## 自动发布到私有 GitHub Releases

`1xdali/Dengzai` 保持私有。日常推送 `main` 会测试并生成全插件、轻量两个测试 DMG。在 `tools/release-defaults.env` 同时提高版本号和构建号再推送（例如 `6.0.3` / `603`），Actions 会自动生成正式构件并发布到[私有 Releases](https://github.com/1xdali/Dengzai/releases)。不需要点 Publish，也不需要额外的 GitHub 发布令牌。[当前的 6.0.2](https://github.com/1xdali/Dengzai/releases/tag/v6.0.2) 未嵌入更新源，用户需要手动安装一次新版才能进入更新链。

首次发布前，在私有仓库的 **Settings → Secrets and variables → Actions** 配置：

| 类型 | 名称 | 值 |
| --- | --- | --- |
| Variable | `DENGZAI_UPDATE_REPOSITORY` | 你用来托管下载文件的公开 GitHub 仓库，格式 `owner/repo`。发版后保持同一个地址。 |
| Variable | `DENGZAI_UPDATE_PUBLIC_KEY` | Sparkle Ed25519 公钥。 |
| Secret | `DENGZAI_SPARKLE_PRIVATE_KEY` | 对应的 32 字节 Ed25519 私钥种子的 Base64。后续主 App 和插件都使用同一把钥匙，私钥须备份，不能放进源码或公开仓库。 |

签名密钥可用 Sparkle SDK 的 `bin/generate_keys --account dengzai-release` 创建并保存在钥匙串。`-p` 输出公钥，`-x <仓库外的临时文件>` 导出私钥供写入 Actions Secret。发布前应限制临时文件权限，录入后清除临时导出文件。

## 手动把正式包放到公开仓库

1. 从私有 Release 下载所有附件，在指定的公开仓库创建**同名 tag**（例如 `v6.0.3`）的正式 Release，把附件原名上传，然后发布并设为 **Latest**。
2. 两个 `*.dmg` 供首次安装；`*-full-arm64.zip` 配 `appcast.xml`，`*-lite-arm64.zip` 配 `appcast-lite.xml`，两组分别供两个版本升级。`SHA256SUMS.txt` 用来核对复制前后文件一致。不要修改清单、重压 ZIP 或给文件改名，否则下载或验签会失败。
3. 用户装好后在「设置 → 关于 → 软件更新」检查新版。全插件版更新后仍是全插件版；轻量版仍是轻量版。GitHub Actions 的临时 macOS 签名没有 Apple 公证；正式发给用户前，用接收方 Mac 从上一版测试一次下载安装和应用内升级。

## 独立发布插件

1. 在对应 `Plugins/Features/<id>/plugin.json` 提高插件版本，并在 `tools/plugin-release-defaults.env` 提高目录序号（首发为 `1`）。需要时调整最低宿主构建号。推送 `main` 后，Actions 自动打出签名目录与变动的插件包，并在私有仓库生成 `plugins-<序号>` 预发行 Release。无需提高主 App 版本。
2. 在公开仓库建**同名预发行 Release**，原样上传 `.dzplugin` 附件。旧版目录仍引用的 Release 和插件附件需保留。
3. 附件上传完后，把签名的 `plugins.json` 原样放到公开仓库 `plugin-catalog` 分支的根目录。这一步随时可以用 GitHub 网页提交。不要把插件 Release 设为 Latest，否则 App 的更新地址会指错。
4. 用户进入「设置 → 插件」会刷新已配置的在线目录，或点击「检查插件更新」。灯仔只提示更高且兼容的插件版本；需要更新主 App 时会显示相应提示。下一次签名插件目录前，上一版目录必须已经放到公开仓库。

独立验证：`zsh tools/check-app-update-settings.sh` 用签名本地源验证 App 检测、下载、重启；`zsh tools/verify-preview.sh plugins` 验证签名目录与按插件更新。
