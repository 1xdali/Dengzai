# 项目协作约定

- 只在用户要求生成安装包时打包，并按本次要求选择入口：「基础版／不带插件」用 `zsh tools/package-without-plugins.sh`；「全插件版／带所有插件」用 `zsh tools/package-with-plugins.sh`。两种都要时依次运行；从本次对话仍无法判断包型时，先问清楚。见[安装包与签名](docs/release.md#安装包与签名)。
- 每次按用户要求完成安装包后，提交对应源码、资源、测试与文档到本地 Git；无需再次确认。除非用户明确要求，不推送远程。
- `.build/` 和 `dist/` 为生成产物，不纳入代码提交。
- 验证应围绕改动及发布风险进行，不反复测试未修改的低风险功能。

- 每次修改代码后，构建并正常退出、重启本项目的灯仔 App，让用户直接查看最新效果；无需再次确认。

## 验收

- 能用脚本完成的复现、采样和验证优先使用脚本，不使用浏览器或 computer use。
- 界面修复不能只以编译、重启或进程存在算完成。重做用户原操作，核对可观察结果；失败就继续修。按[验收指南](docs/release.md#改动验收)运行定向检查。
- 能稳定复现且值得防回归的错误，补成测试、探针或可重复检查。先让单个任务闭环，不用并行代替验收。交付时区分已验证行为和因设备、权限或环境未覆盖的场景。

## 按需上下文

- 修改窗口、动画、计时或存储前，读 `docs/architecture.md` 对应模块；涉及布局取舍时核对 `docs/history/interaction-decisions.md` 相关关键词。
- 遇到透明窗口无法点击、无法拖拽或鼠标穿透时，读 `docs/history/clock-pointer-pass-through.md`；先区分系统派发与视图命中，不能用视图截图 alpha 或注入事件成功代替真实鼠标验证。
- 修改 Notion、行情、汇率或音乐时，读 `docs/reference/integrations.md` 对应服务；构建、签名或发布时读 `docs/release.md`。
- 新建或修改功能插件（`Plugins/Features/`、插件清单、`PluginManager`、`FeaturePluginSession`）时，读 `docs/reference/plugin-development.md`。
- 回复功能说明时以 `docs/usage.md` 为入口；历史决策和采样证据在 `docs/history/`，不将旧方案当作当前行为。
- `tools/restart-preview.sh` 实现上面的构建、正常退出、重启要求；脚本不会打 DMG、提交或推送。
- Claude 的 Read hook 已配置模块资料注入，真实会话尚待登录恢复后验证；未验证或没有该 hook 的工具按本节读取，不依赖全局规则已被加载。
