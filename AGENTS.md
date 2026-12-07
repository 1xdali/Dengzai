# 项目协作约定

- 修改代码后运行 `zsh tools/restart-preview.sh` 构建并重启灯仔 App；仅在用户明确要求时运行 `zsh tools/package.sh` 打正式 DMG；未经要求不推送远程。
- 优先使用脚本与 `zsh test.sh` 验证；界面改动需核对实际可观察效果，交付时说明未覆盖场景。
