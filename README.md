# 灯仔

灯仔是 macOS 的工作节奏伙伴：桌面时钟和顶部陪伴条显示时间与常用操作，创作窗口把短笔记保存到 Notion、Apple 备忘录或 flomo。专注航程、时间小蛇、实时汇率和随手投递按需安装。

支持 Apple Silicon／macOS 13 及以上。第一次使用从菜单栏小灯打开设置；连接与授权步骤见[使用说明](docs/usage.md)。

## 开发

安装 Xcode Command Line Tools 后，在仓库根目录运行：

```sh
zsh tools/restart-preview.sh   # 构建并正常重启 dist/灯仔.app
zsh tools/verify-preview.sh window  # 按改动选择验收场景
```

`Sources/` 按功能组织，`Plugins/Features/` 是独立工作进程，`Resources/` 是随包素材；`Tests/` 放回归测试，`tools/probes/` 放定向探针。

[文档导航](docs/README.md) · [改动验收](docs/release.md#改动验收)

## 分支说明

- `system`：保存当前完整功能插件体系的阶段性里程碑分支，**请勿删除此分支**。
