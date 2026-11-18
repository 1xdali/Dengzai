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

| 场景 | 检查什么 |
| --- | --- |
| `logic` | 逻辑与持久化回归（`test.sh`） |
| `onboarding` | 四步引导的原生按钮导航、四个插件入口、隔离安装失败、当前模式汇总及完成关闭；导出各步截图供核对，不安装真实插件或注册登录项 |
| `window` | 原生主窗、小屏和独立设置切换（`test-window.sh`） |
| `clock` | 离线整机换肤、尺寸和宿主稳定性；含像素启动后切金属、设置同步刷新和行情开关场景；另检查向左拉动、回位、每轮覆盖六套主题和机身拖动 |
| `flight` | 预览构建后的航程／小蛇进程，检查双向切换、保存和重启；不是设置页操作的替代 |

例如：换肤要在独立设置里连续点几种主题，观察整机是否更新，再跑 `clock`；航程要在设置里来回切换自动和定时并看实际状态，再跑 `flight`。如无法安全操作真实状态，用隔离探针并在交付时明确说明。

## 安装包与签名

仅在用户要求生成安装包时执行 `DENGZAI_MAKE_DMG=1 zsh build.sh`，或对现有签名 App 执行 `zsh tools/make-dmg.sh`。需要 Finder 图形会话；默认生成 `dist/releases/灯仔-<版本>.dmg`。背景源图在 `Resources/dmg/`，窗口和图标坐标由打包脚本维护。

默认优先使用本机 `Sidebrain Local Signing`，否则临时签名；这不等于 Developer ID 公证。正式分发可在构建前设置 `DENGZAI_SIGNING_IDENTITY` 和 `DENGZAI_NOTARY_PROFILE`，由脚本签名、公证并装订票据。不要提交账户凭据。

交付前校验并只读挂载 DMG，检查版本、构建号、严格签名及包内主程序与本机构建一致；卸载后生成相邻 SHA-256 文件。随后提交对应源码、资源、测试和文档到本地 Git，不纳入 `.build/` 和 `dist/`，未经要求不推送。旧版发布结果见 Git 历史，单项测量见[历史索引](history/README.md)。
