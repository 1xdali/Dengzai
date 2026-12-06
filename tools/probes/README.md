# 定向探针

每个 Swift 探针单独编译；它们不是 `test.sh` 的逻辑测试。需要原生窗口的探针在登录后的 macOS 图形会话运行。常用换肤、窗口及功能验收见[改动验收](../../docs/release.md#改动验收)。其他探针可单独编译，例如：

```zsh
mkdir -p .build/clang
swiftc -O -parse-as-library -D WINDOW_TRANSITION_TEST \
  -target arm64-apple-macos13.0 -module-cache-path .build/clang \
  Sources/**/*.swift tools/probes/ClockThemeSwitchProbe.swift \
  -o .build/clock-theme-switch-probe
.build/clock-theme-switch-probe
```

- `WINDOW_TRANSITION_TEST` 保留正式宿主，只排除 App 入口。
- `MarketPixelArtPreviewProbe.swift` 把内置币标和传入的 PNG/JPG 按 17、15、12 pt 渲染到 `.build/previews/market-pixel-art.png`；`MarketContractRowProbe.swift` 截取交易对行与时钟胶囊到 `.build/previews/settings/contract-row.png`；`MarketContractPickerProbe.swift`（`--online` 读取币安目录）截取交易对选择器到 `.build/previews/settings/contract-picker.png`。
- `FeedbackToastProbe.swift` 验证桌面时钟的计时提示与机身等宽，不计摇杆；覆盖两种机身宽度、移动和摇杆显隐。
- `EditorResizeProbe.swift` 验证窗口 `minSize` 被清空时，创作的四个拖拽角仍受普通／禅模式尺寸下限约束。单独编译：`swiftc Sources/Creation/EditorResizeEdges.swift tools/probes/EditorResizeProbe.swift -o .build/editor-resize-probe`。
- `SpotifyCompanionProbe.swift`（`zsh tools/verify-preview.sh companion-music`）验证 App 图标选项的显隐、切换和回退，以及模拟 Spotify 的连接、封面和两种陪伴栏的基本控制；另用隔离数据核对 MyGo 播放顺序和播客封面匹配。若真实播放器已打开并载入有封面的内容，可运行 `.build/companion-music-probe --live-accessibility`，点按陪伴栏连接 MyGo Music 和播客，核对真实元数据及封面解码，不切歌。
- `CardToasterPerformanceProbe.swift`（`zsh tools/verify-preview.sh card-toaster`）用隔离卡包核对写卡、弹卡、换卡、收起、高清导出复用，以及原附件无法读取时的编辑保护。
- 优先使用合成数据和临时存储。`*LiveProbe.swift` 会访问外部服务，只在明确需要时单次运行。
- 判断真实鼠标穿透时，不把注入事件测试当作人工鼠标验证。
