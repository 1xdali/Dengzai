# Agent 上下文整理（2026-11-11）

用户批准清单 R1–R10、D1–D9、S1–S17，并明确覆盖原搬迁方案：删除 Binance 钱包（含重复备份）、meme-rush、剧有词、answer-me-with-html、飞书／Meegle 的 Skill 入口与代码；不删除个人数据、钱包数据、学习器文件、真实经历和旧对话。

本轮主 Agent：gpt-6.1-sol（Codex/T3）。宿主命令版本见生成证据中的 host-versions.txt；调用记录只用于确认既往使用，不据缺失记录推断闲置。

## 完成范围

- R1–R4：根目录原四条约定逐字保留；R6、R9：增加有读取时机的项目资料入口，不假设所有工具都读全局规则，不新增根 CLAUDE.md。
- R7：构建、正常退出与重启固化到 `tools/restart-preview.sh`；无打包、提交、推送和强制结束进程。
- D1–D9：当前使用说明和历史演进分开。原段落与日期原样进入 `docs/history/`；旧预热、旧缓存预算保留原文并标为历史，不当作当前行为。
- S1–S7、S16–S18：被用户点名删除的能力不再搬迁或重写。删除四个实际存在的 Codex Skill 目录（钱包、同名备份、meme-rush、剧有词）与 29 个 Claude 飞书／Meegle 失效入口；answer-me-with-html 已不存在，没有伪称又删了一份。Skill 发现目录之外的个人内容未改动。
- S8–S11：apple-design 正文参考原样分流为 motion/materials/feedback/accessibility/typography/principles/process/quick-reference，入口只保留目标与路由。
- S12–S13：find-skills 触发收窄为明确找技能／扩展能力，普通 how-to 不触发；旧教学例原样进 reference，只有一条冗余介绍真正删除。
- S14–S15：经历偏好与边界不变；两端复习间隔策略原样进入 review-policy reference，计算继续由已有脚本执行。
- 系统 Skill、供应商插件缓存、全局权限 allowlist 和个人数据不改。

## 数量与证据

字符计数不是 token 计数。审计涉及的本地 Skill 描述由 3,784 字符降至 402 字符；新增可复用 context-maintenance 描述 183 字符，合计 585。未将供应商目录或失效链接计作节省。

apple-design 入口从 22,559 字符降至 1,582，原正文在 references 按需读；usage 从 11,237 降至 3,371，原演进在 history 保留。这是加载位置变化，不是声称删除了全部知识。

全部 8,037 条消失源行已记录并关联批准项：454 条原文搬迁、1 条链接更新、2 条描述改写、2 条复习段拆分、1 条获准冗余删除；7,577 条属于用户明确删除的整项 Skill 代码文档。独立新 Agent 仅获 460 条保留范围消失行和仓库，按关键名词查语义，未发现需要原样恢复的误删；它明确指出 find-skills 触发收窄属于真实行为变化。

逐行账本与原始快照为生成证据，保存在 `.build/context-audit/2026-11-11/`：`before.json`、`line-ledger.json`、`line-summary.json`、`skill-actions.json`、`independent-review.md`。不纳入应用安装包或常驻上下文。

## 加载验证与限制

`tools/check-agent-context.py` 验证所有路由 glob 可匹配真实文件、资料章节存在，命中注入、不命中不注入及同一会话去重均通过；Markdown 相对链接检查无失效。没有新增 `paths:` 规则，也没有假设 Codex 支持 Claude 的 Read hook。root 路由是跨工具兜底。

Claude 项目 PostToolUse(Read) hook 已配置。但真实新会话暗号测试未通过验收：真实源码读取测试被自动审批拒绝（未明确授权向外部 Claude 发送源码），随后仅使用合成文本的正反新会话均因本机 OAuth 过期在读取前退出。不能据此声称实际宿主会注入成功；本轮没有绕过登录或导出源码。

恢复 Claude 登录后可运行 `python3 tools/test-context-loading.py`，仅用合成文件和两个独立会话补测，暗号不出现在提示词中、不永久留在资料中。脚本不读取产品源码或个人数据。真实项目宿主的根规则发现和 hook 生效仍需独立确认。

系统 quick_validate.py 缺少本机 PyYAML 依赖，未为此安装全局包；已用 Ruby 的 YAML.safe_load 验证四个变动 Skill 的 frontmatter、名称与描述。未把替代验证冒称系统验证器成功。

## 后续复用

新 Skill 为 `~/.codex/skills/context-maintenance`，可用 `$context-maintenance` 在模型升级后重新做只读盘点和确认清单。可审阅源码位于 `tools/context-maintenance-skill/`；它要求先批准再变更、保留隐性边界、独立语义复核及真实加载正反测试，不把本次批准视为以后删除其他能力的授权。

本轮已执行 `tools/restart-preview.sh`：构建与正常退出／重启完成，未制作 DMG，未提交或推送。
