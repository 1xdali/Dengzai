# 灯仔

灯仔是 macOS 上克制而专注的桌面伴侣：顶部陪伴条和桌面时钟呈现时间、天气、音乐与合约行情，创作窗口支持短笔记（保存至 Notion、Apple 备忘录、flomo 或 Obsidian）与独立浮窗的 Notion 表格速记，并内置轻量的定时喝水提醒。

支持 Apple Silicon／macOS 13 及以上。第一次使用从菜单栏小灯打开设置；连接与授权步骤见[使用说明](docs/usage.md)。

## 开发

安装 Xcode Command Line Tools 后，在仓库根目录运行：

```sh
zsh tools/restart-preview.sh   # 构建并正常重启 dist/灯仔.app
zsh test.sh                    # 运行架构护栏与单元测试
```

`Sources/` 按功能组织，`Resources/` 是随包素材，`Tests/` 放回归测试。

[文档导航](docs/README.md) · [改动验收](docs/release.md#改动验收)

## 分支说明

- `system`：保存此前完整多插件体系的阶段性里程碑分支，**请勿删除此分支**。
