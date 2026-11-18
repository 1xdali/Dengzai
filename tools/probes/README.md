# 定向探针

每个 Swift 探针单独编译；它们不是 `test.sh` 的逻辑测试。需要原生窗口的探针在登录后的 macOS 图形会话运行。常用换肤、窗口及插件检查见[改动验收](../../docs/release.md#改动验收)。其他探针可单独编译，例如：

```zsh
mkdir -p .build/clang
swiftc -O -parse-as-library -D WINDOW_TRANSITION_TEST \
  -target arm64-apple-macos13.0 -module-cache-path .build/clang \
  Sources/**/*.swift tools/probes/ClockInstrumentProbe.swift \
  -o .build/clock-instrument-probe
.build/clock-instrument-probe
```

- `WINDOW_TRANSITION_TEST` 保留正式宿主与插件代理，只排除 App 入口。需要注入本地航程或使用记录引擎的探针用 `UNIT_TEST`，例如 `HistoryAsyncProbe`。
- 同样编译 `SettingsPreviewProbe.swift` 后运行 `--check-sidebar`，可从时钟设置切到通用，检查版本、本机数据和侧栏入口，并截图核对图标。
- 优先使用合成数据和临时存储。`*LiveProbe.swift` 会访问外部服务，只在明确需要时单次运行。
- 判断真实鼠标穿透时，不把注入事件测试当作人工鼠标验证。历史命令可能使用重构前的路径，当前源码从本目录查找。
