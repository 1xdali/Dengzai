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

## 私有 GitHub Releases

源码和安装包都在私有仓库 `1xdali/Dengzai`。给朋友开通仓库读取权限后，朋友可登录 GitHub，从 [Releases](https://github.com/1xdali/Dengzai/releases) 下载安装包。没有仓库访问权限时，发链接不能代替发文件。

- 推送到 `main` 会在 GitHub 的 macOS runner 上运行测试并打出两个 DMG，上传到 **Actions → macOS app packages → Artifacts**。版本和构建号取自 `tools/release-defaults.env`。自动构建不创建 Release。
- 要正式发给朋友，在同一个工作流点 **Run workflow**，选 `main`，填发行版本和递增构建号（例如 `6.0.2` / `602`），勾选 **Publish**。Actions 校验两个 DMG 和 SHA-256，用本仓库内置的 `GITHUB_TOKEN` 发布到私有 Releases。全程不需要本地打包、手动上传或额外的 GitHub token。
- `*-full-arm64.dmg` 内置所有插件，可离线安装；`*-lite-arm64.dmg` 不带插件。这两个包安装时会互相替换。云端默认用临时 macOS 签名，没有 Apple 开发者签名或公证。

## App 和插件如何更新

私有 Releases 的下载需要 GitHub 登录。当前私有发布版没有客户端登录流程，因此不配置在线更新地址：主 App 通过下载新版 DMG 更新，内置插件随全插件版分发。不要把发布令牌打进 App。需要应用内更新时，先提供客户端可访问的更新服务（例如实现用户登录和授权），再配置签名更新源。

在线更新代码仍可独立验证：`zsh tools/check-app-update-settings.sh` 用签名本地源演练主 App 检测、下载、重启；`zsh tools/verify-preview.sh plugins` 验证签名目录和按插件更新。**macOS plugin test packages** 工作流可单独打插件并上传测试构件，不发布在线目录。`tools/package-update.sh` 仅用于已配置可访问的 Sparkle 和插件发布源的构建。
