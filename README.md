# 灯仔

原生 macOS 便签与陪伴时钟：随手记录，点击“收好”写入自己选择的 Notion 数据库。

当前版本 **5.0.0（构建 500）**，支持 Apple Silicon / macOS 13 及以上。

## 使用

- 创作：Markdown 轻排版、1000 字短笔记、图片粘贴、本地草稿和 Notion 按名称选库。
- 陪伴：经典时钟或 Notch，专注、秒表、工作／活动提醒、合约行情与 Apple Music。
- Notch 简洁模式：点击展开一行操作区，保留摄像头避让、像素时间和 BTC 行情。

安装后打开 `/Applications/灯仔.app`。菜单栏、Dock 或 Control + Option + N 可唤起；Command + W 返回时钟，Command + Q 退出。

首次使用在创作设置粘贴 Notion 集成密钥，按名称选库并点“使用”。数据库需先连接该集成；存在 URL 类型字段时才显示链接输入。密钥仅存本机钥匙串。

编辑只保存到本地草稿，点击“收好”才发送；成功后清理本机草稿、历史和图片，失败保留原文。创建结果未知时先核对 Notion，不要重复发送。

## 开发与发布

需要 Xcode Command Line Tools：

```sh
zsh build.sh             # 构建 dist/灯仔.app
zsh test.sh              # 按改动运行逻辑测试
zsh test-window.sh       # 窗口交互检查
```

按用户要求打包时执行 `DENGZAI_MAKE_DMG=1 zsh build.sh`，产物位于 `dist/releases/`。每次打包完成后提交对应代码；生成产物不纳入 Git，未经要求不推送远程。

## 文档

| 文档 | 内容 |
| --- | --- |
| [使用说明](docs/usage.md) | 创作、主题、时钟、Notch、专注与活动、音乐、连接和数据位置 |
| [架构与维护](docs/architecture.md) | 文件职责、窗口／事件、缓存、异步边界、来源许可 |
| [外部服务](docs/integrations.md) | Notion 保存恢复、币安请求预算、汇率缓存与音乐同步 |
| [构建与发布](docs/release.md) | 构建、签名、公证、打包、5.0 发布记录及历史摘要 |

历史设计取舍与测量证据见 `docs/history/`，它们不替代当前使用说明。Agent 的读取时机见根目录 `AGENTS.md`。
