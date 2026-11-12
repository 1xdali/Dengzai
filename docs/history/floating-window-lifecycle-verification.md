# 航程／时间浮窗互斥生命周期补测

日期：2026-11-12。仅由 Codex 在当前工作区新增 `tools/FloatingWindowLifecycleProbe.swift` 与本文；未修改产品实现或既有测试，未使用 harness／Claude，未打 DMG、未提交、未重启灯仔 App。本次结果是补充原生控制器验证，不替代另一会话的 116 项测试结果。

## 方法与隔离

直接编译当前全部产品源码，通过 `WINDOW_TRANSITION_TEST` 排除产品 `@main`；不创建 `AppDelegate`，不运行产品启动流程。创建临时 `FlightStore`、临时 `HissoryTracker`（同时指定不存在的临时 legacy 路径）和独立 UUID `UserDefaults` 域。加载空的临时历史，不读取用户真实历史；不调用 store/tracker 的 `start()`，所有航程 `show` 均显式 `mapEnabled:false`。

控制器真实入口包括 `toggle()`、`expand()`、`show(model:flights:mapEnabled:)`、`hide()`、`setClockVisible`。断言读取实际 `ControlFloatingPanel.isVisible`、控制器 `detail/summary/expandedVisible`、面板身份与尺寸；不建立 UI 文案镜像。时间详情「收起」经 NSPanel 的实际鼠标 down/up 事件命中；Esc 检查直接调用 AppKit responder 入口 `cancelOperation(nil)`，没有模拟全局键盘输入。

Notch gate 未提供注入，因此临时启用 `NotchPreferences.shared.enabled`，退出时恢复原偏好对象（原键不存在则删除），同时恢复进程内 dock side、controller、notchFrame。其余偏好均注入临时域。正常退出清除临时目录与偏好域、隐藏 probe 自己的面板并移除观察者。通知仅在 probe 进程内生效，不操作另一个灯仔进程。

注意：初轮 228 断言通过后，检查发现 `sidebar.stop()` 会间接调用 `tracker.tick()`，即便从未 `start()`。初轮清理因此进行过一次前台状态读取，目标仍为临时 tracker，并随临时目录删除；最终 probe 已移除此调用，改为直接隐藏与注销观察者，不走该采样路径。最终运行不启动采样，也不在清理时采样。

## 覆盖

| 真实路径 | 验证结果 |
| --- | --- |
| 侧边 toggle → 摘要 → expand | 摘要 44×166，detail false；详情宽 260，summary false |
| 侧边摘要 Esc 与重开 | 不再展开；保留宽 26 的收起小蛇面板，再 toggle 可重开摘要 |
| Notch toggle | 直接进入详情；Esc 后原生面板隐藏，可再次打开 |
| 航程打开收起时间 | 分别从摘要与详情进入航程，两个状态标志均清零 |
| 时间打开收起航程 | toggle/expand 均使航程隐藏；保留航程宿主身份 |
| 重复航程 show／时间 expand | 同一面板保持打开，不反转状态 |
| 时间 toggle 收起／原生详情收起按钮后再开航程 | 航程均可正常打开，无残留 expanded 状态 |
| 航程 gate 拒绝 | 不发送 willShowFlight，不影响已展开时间详情 |
| 时间 gate 拒绝 toggle/expand | 不发送 willShowTime，不影响已显示航程 |
| 航程 Esc／普通 hide | 不反向通知；隐藏后允许显式重开 |
| 普通失活 | didResignActive 通知不关闭独立航程窗口 |
| 模式／应用隐藏的可见性 gate | 两个原生面板均隐藏；恢复后航程仍隐藏，显式 show 可唤回 |
| 时间详情隐藏与恢复 | 隐藏期间 expandedVisible false，detail 意图保留，恢复 gate 后详情重新显示 |
| 连续 12 轮时间／航程切换 | 每次仅一个展开；面板身份不变；状态与原生可见性一致 |
| 单向通知 | 每次打开仅发预期通知，收起／Esc／拒绝均不发；互斥接收方不转发，未出现递归反转 |

## 精确复现命令与最终结果

工作目录 `/Users/dali/Desktop/Canva/dengzai`，Apple Silicon arm64，macOS 26.7.1（25G241），Apple Swift 6.3.3。

```sh
swiftc -parse-as-library -D WINDOW_TRANSITION_TEST -target arm64-apple-macos13.0 -module-cache-path .build/clang Sources/*.swift tools/FloatingWindowLifecycleProbe.swift -o .build/floating-window-lifecycle-probe
.build/floating-window-lifecycle-probe
rm .build/floating-window-lifecycle-probe
```

最终编译退出码 0，无警告；运行退出码 0，全部 244 断言通过：

```text
PASS: 244 assertions; 0 failures; willShowFlight=20, willShowTime=21; isolated stores/defaults; sampling never started; maps disabled
```

运行后按上述命令删除 `.build/floating-window-lifecycle-probe`，确认该二进制不存在。

## 限制与交接

- 不运行完整 AppDelegate、真实模式动画、全局 Esc 投递、跨进程事件或真实硬件 Notch 手势；模式/普通应用隐藏测试直接使用 `updateDataVisibility` 当前所调用的相同控制器 gate，而不启动含真实数据源的 App。
- 时间详情当前会在 gate 恢复后自动重新显示，航程则须显式唤回。这是直接观察到的现有行为，未擅自改产品；若主任务要求**两个浮窗**在回到陪伴后都须显式唤回，则仍有需求差异。复现：`time.expand()` → `time.setClockVisible(false,screen:...)` → `time.setClockVisible(true,screen:...)`，详情自动出现，`detail` 一直为 true。当前 architecture 中“回来须显式唤回”的段落应由主 agent 核对其适用范围。
- 无发现已覆盖打开／互斥路径的失败。没有为覆盖以外的显示硬件、系统版本或布局作保证。
- 未新增截图：本次只补生命周期入口断言，无产品视觉改动；真实摘要尺寸、详情尺寸和面板可见性已直接验证，既有 TravelCompanionProbe 的视觉产物由主 agent 管理。
- 只删除本次命名的编译二进制，保留既有 `.build` 缓存与其它会话产物。源码及本文交由主 agent 最终整合；不自行提交或重启。
