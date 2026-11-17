# 项目协作约定

- 每次按用户要求完成安装包后，提交对应源码、资源、测试与文档到本地 Git；无需再次确认。除非用户明确要求，不推送远程。
- `.build/` 和 `dist/` 为生成产物，不纳入代码提交。
- 验证应围绕改动及发布风险进行，不反复测试未修改的低风险功能。

- 每次修改代码后，构建并正常退出、重启本项目的灯仔 App，让用户直接查看最新效果；无需再次确认。

## 按需上下文

- 修改窗口、动画、计时或存储前，读 `docs/architecture.md` 对应模块；涉及布局取舍时核对 `docs/history/interaction-decisions.md` 相关关键词。
- 遇到透明窗口无法点击、无法拖拽或鼠标穿透时，读 `docs/history/clock-pointer-pass-through.md`；先区分系统派发与视图命中，不能用视图截图 alpha 或注入事件成功代替真实鼠标验证。
- 修改 Notion、行情、汇率或音乐时，读 `docs/integrations.md` 对应服务；构建、签名或发布时读 `docs/release.md`。
- 新建或修改功能插件（`Plugins/Features/`、插件清单、`PluginManager`、`FeaturePluginSession`）时，读 `docs/plugin-development.md`。
- 回复功能说明时以 `docs/usage.md` 为入口；历史决策和采样证据在 `docs/history/`，不将旧方案当作当前行为。
- `tools/restart-preview.sh` 实现上面的构建、正常退出、重启要求；脚本不会打 DMG、提交或推送。
- Claude 的 Read hook 已配置模块资料注入，真实会话尚待登录恢复后验证；未验证或没有该 hook 的工具按本节读取，不依赖全局规则已被加载。

## Herdr 会话的 agent 与模型

- 用户明确指定：后续通过 Herdr 创建或委派本项目会话时，必须使用 **Codex**，模型必须精确为 **`gpt-6-luna`**；不得使用 Claude，也不得自动替换为其他模型。
- 创建会话时必须在真正的启动参数中指定模型，例如 Herdr 文档支持的 `tab.new` / `space.new` 的 `argv: ["codex", "--no-daemon", "--model", "gpt-6-luna"]`。本机桌面菜单的对应设置是 `~/.config/herdr-app/programs.json` 中的 `programs.codex.run`。
- 当前安装的 Alma `alma herdr new` 仅支持 `--agent codex`，不支持模型参数；其服务端直接输入 `codex`，绕过桌面菜单的 `programs.codex.run`。因此该命令单独使用不能保证目标模型。通过 Alma 集成创建前，必须先确认入口已支持并实际传入 `gpt-6-luna`；否则使用支持显式 `argv` 的 Herdr 入口，入口不可用则报告限制，不静默继承默认模型。
- 续用现有会话前，确认其 agent 为 Codex、实际模型为 `gpt-6-luna`；不向 Claude 或模型未确认的会话发送任务。模型不可用时报告原始错误，不回退到其他模型。
- 不通过修改 Alma 全局默认模型、当前聊天模型、其他提供商或 Codex 全局默认模型来实现本要求。`magpie knows no model codex/gpt-6.1-sol` 是另一条模型调用路径的错误，不能据此推断 Herdr 的模型设置。
- 配置落盘或写入本规则仅表示设置/约定已保存；只有实际会话证据才能证明运行模型已切换。
