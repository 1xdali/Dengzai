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
- 同样编译 `SettingsPreviewProbe.swift` 后运行 `--check-sidebar`，可从时钟设置切到通用，点开「清空数据…」并核对取消和确认的行为。探针使用临时存档，随后导出设置截图。附加 `--reveal-local-data` 会点按「在 Finder 中查看」。
- `SettingsPreviewProbe.swift --check-privacy` 切换「通用」和「网络与隐私」，核对侧栏分组、行情联网开关及服务说明的直接显示，并导出 800 × 620 的截图。
- `MarketWeatherSettingsProbe.swift` 使用隔离配置和模拟服务，在原生设置中搜索并更换陪伴交易对、添加/移除时钟交易对、搜索和选择天气城市，核对实际时钟显示与插件优先级。用 `zsh tools/verify-preview.sh market-weather` 运行。
- 附加 `--full-sidebar` 会在临时目录准备六个插件占位包，核对全部侧栏项目在固定窗口内的位置；不会修改实际插件或偏好。
- `CompanionToolbarDragPerfProbe.swift` 在 `NSApp.run()` 下以 120 Hz 把项目库图标拖过预览，输出主线程 CPU 与事件延迟；`--real` 使用完整设置窗口，`--crowded` 使用满载展开区（曾因测量反馈每帧重排）。
- `MarketPixelArtPreviewProbe.swift` 把内置币标和传入的 PNG/JPG 按 17、15、12 pt 渲染到 `.build/previews/market-pixel-art.png`；`MarketContractRowProbe.swift` 截取交易对行与时钟胶囊到 `.build/previews/settings/contract-row.png`；`MarketContractPickerProbe.swift`（`--online` 读取币安目录）截取交易对选择器到 `.build/previews/settings/contract-picker.png`。
- `CompanionTrayDividerProbe.swift` 用隔离偏好和模拟音乐渲染展开区，按像素量分隔线两侧到图形的间距：默认与拖到最右时两侧相同，往左时左侧不变、右侧图标仍贴边。`companion-toolbar` 场景会一并运行。
- `FeedbackToastProbe.swift` 验证桌面时钟的计时提示与机身等宽，不计摇杆；覆盖两种机身宽度、移动和摇杆显隐。
- `EditorResizeProbe.swift` 验证窗口 `minSize` 被清空时，创作的四个拖拽角仍受普通／禅模式尺寸下限约束。单独编译：`swiftc Sources/Creation/EditorResizeEdges.swift tools/probes/EditorResizeProbe.swift -o .build/editor-resize-probe`。
- `SpotifyCompanionProbe.swift`（`zsh tools/verify-preview.sh companion-music`）验证 App 图标选项的显隐、切换和回退，以及模拟 Spotify 的连接、封面和两种陪伴栏的基本控制；另用隔离数据核对 MyGo 播放顺序和播客封面匹配。若真实播放器已打开并载入有封面的内容，可运行 `.build/companion-music-probe --live-accessibility`，点按陪伴栏连接 MyGo Music 和播客，核对真实元数据及封面解码，不切歌。
- `CompanionToolbarPreviewProbe.swift` 用隔离偏好来回切换标准／简洁，检查时间与小蛇的位置、未安装插件隐藏并导出截图。带 `--drag` 再经 WindowServer 发送合成鼠标事件，覆盖上下两行的四个落点及拖回移除；需要系统允许发送辅助功能事件。
- `FlightMapMotionProbe.swift` 使用合成航班和原生 MapKit 底图，采样地图位移、航迹与飞机接点，并检查刷新与暂停。用 `UNIT_TEST` 编译还会操纵航程浮窗的页签绑定和 Esc 路由，检查切页复用、收起卸载和重开，并各采样 3 秒进程 CPU 和物理内存。需要底图能加载；读数不含 WindowServer、GPU 和瓦片服务进程。
- `HistoryAsyncProbe.swift` 用 `UNIT_TEST` 检查历史加载时合并新片段、退出落盘和损坏保护，并打印 0／1 万／10 万条旧历史时的 200 次前台采样耗时。不写实际记录目录。
- `HissoryDockProbe.swift` 用 `UNIT_TEST` 编译，使用临时数据和 AppKit 鼠标事件检查陪伴条小蛇点击、左右贴边、摘要、离开陪伴模式时隐藏与回到顶部。
- 优先使用合成数据和临时存储。`*LiveProbe.swift` 会访问外部服务，只在明确需要时单次运行。
- 判断真实鼠标穿透时，不把注入事件测试当作人工鼠标验证。历史命令可能使用重构前的路径，当前源码从本目录查找。
