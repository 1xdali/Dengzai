# 航程浮窗与时间浮窗验证（2026-11-12，本轮接管）

本轮在已有未提交工作上整合，仅使用 Codex。没有使用 Claude Code、harness、Git 提交／推送或 DMG；原有改动保留。旧会话的结果不作为本轮通过证据。

## 实现与隔离

航程只保留单行航程／机票页签和包裹式收起，窗口 300×400pt，地图 172pt；保留地图宿主身份，切页只停刷新。底部为已有到访数、休息阶段／下一步、上一趟与虚拟路线说明。时间浮窗 260×450pt，三页签与收起第一行、日期与筛选第二行。纪念品使用历史出票目的地推导五城藏品，不改变出票门槛、历史与计时，不与航程页面联动；收藏隐藏筛选、日期及底部用时，返回时间页保留状态。

willShowFlight / willShowTime 为两个单向展开通知：通过模式门槛后发送，接收端仅收起，不递归发送或切换对方。侧边摘要与 Notch 仍使用原入口。HissorySidebarController 注入隔离 tracker、FlightStore 与 UserDefaults。Probe 的历史、航程均为临时目录，显式指定不存在的旧档案路径，不启动前台应用采样，不读取真实历史；地图替换为同高的本地合成占位，不发起地图请求。没有新增联网或权限。

## 可复现命令

工作目录：`/Users/dali/Desktop/Canva/dengzai`。

```sh
zsh test.sh > .build/travel-tests-current.log 2>&1
swiftc -parse-as-library -D UNIT_TEST -target arm64-apple-macos13.0 -module-cache-path .build/clang Sources/*.swift tools/TravelCompanionProbe.swift -o .build/travel-probe > .build/travel-probe-compile.log 2>&1
.build/travel-probe > .build/travel-probe-current.log 2>&1
git diff --check
zsh tools/restart-preview.sh > .build/travel-build-restart-current.log 2>&1
```

## 本轮截图与人工核验

所有截图均为原生 NSHostingView / AppKit 合成截图，2× 输出。对可见宿主仅按本 Probe 自己创建的 windowNumber 捕获单窗，不捕获桌面、不申请屏幕权限；无宿主的状态图用本地原生图层合成。主 agent 可独立读取以下绝对路径：

- `/Users/dali/Desktop/Canva/dengzai/.build/travel-window.png`：航程单行顶部、172pt 地图替身、底部真实衍生信息与完整说明。
- `/Users/dali/Desktop/Canva/dengzai/.build/travel-tickets.png`：相同宿主的机票页。
- `/Users/dali/Desktop/Canva/dengzai/.build/travel-return.png`：切回航程。
- `/Users/dali/Desktop/Canva/dengzai/.build/time-timeline.png`：260pt 时间轴，两层顶栏与底部用时。
- `/Users/dali/Desktop/Canva/dengzai/.build/time-filter-menu.png`：合成 App 筛选菜单。
- `/Users/dali/Desktop/Canva/dengzai/.build/time-filtered.png`：筛选后的原页。
- `/Users/dali/Desktop/Canva/dengzai/.build/time-blocks.png`：260pt 时间块。
- `/Users/dali/Desktop/Canva/dengzai/.build/time-collection.png`：五城藏品独立居中 LCD 卡片。
- `/Users/dali/Desktop/Canva/dengzai/.build/time-collection-empty.png`：无机票的收藏空状态。
- `/Users/dali/Desktop/Canva/dengzai/.build/time-return.png`：收藏返回时间轴，日期与筛选恢复。
- `/Users/dali/Desktop/Canva/dengzai/.build/mutual-flight.png`：航程展开、时间收起的合成窗口状态图，绘图前断言可见性互斥。
- `/Users/dali/Desktop/Canva/dengzai/.build/mutual-time.png`：反向打开时间、航程收起的合成窗口状态图。
- `/Users/dali/Desktop/Canva/dengzai/.build/snake-states.png`：四种蛇状态的大小两类原生位图。

首轮人工读取发现 374pt 航程底部裁切，已增加到 400pt 并固定内容区；发现 Probe 收藏点击坐标在间隙，修正并增加实际页签偏好断言。第二轮读取确认收藏空状态与三页签正常，五城卡片再次压紧以完整容纳最后一件名称。上述历史问题不作为通过结果。

## 最终执行结果

`zsh test.sh` 本轮报告 **All 116 tests passed**；涵盖四秒探头／十分钟停驻、闲置边界、休息优先、出票门槛、五城归并去重与序列化恢复、窗口位置边界等。新增五城全集及重复票据的合成断言，不使用 UI 文案镜像测试。

`tools/restart-preview.sh` 通过 Python subprocess 设置 **240 秒 timeout** 完整运行，exit 0。脚本优化构建、本地签名，正常 AppleScript 请求退出旧实例后重启；未强制杀进程。旧 PID **47923** 及首轮预览 PID **62949** 均已退出；新 PID **68478**，`ps -p 68478 -o pid=,comm=` 与 `pgrep -fl` 均确认可执行路径为 `/Users/dali/Desktop/Canva/dengzai/dist/灯仔.app/Contents/MacOS/LearningNotes`。`codesign --verify --deep --strict dist/灯仔.app` exit 0；`git diff --check` 通过。

日志绝对路径：`/Users/dali/Desktop/Canva/dengzai/.build/travel-tests-current.log`、`/Users/dali/Desktop/Canva/dengzai/.build/travel-probe-compile.log`、`/Users/dali/Desktop/Canva/dengzai/.build/travel-probe-current.log`、`/Users/dali/Desktop/Canva/dengzai/.build/travel-build-restart-current.log`。


最终原生 Probe exit 0：保留单一航程窗口、首次不抢 keyWindow、失焦保留、位置保存、收起唤回、模式禁止展开、时间入口 toggle 展开／收起、双向互斥后 detail/summary 一致、收藏与空状态页签实际选中、历史日期保留、四项原生动画断言均通过。五城规则测试使用全城、重复、低于门槛、未支持城市及序列化合成数据。筛选后的时间轴截图与收藏切回截图逐字节一致，此断言已写入 Probe。

最终人工已读取航程顶部与底部、机票、切回航程、时间轴、时间块、筛选菜单、收藏、空状态、返回筛选态、双向互斥状态图与蛇位图。正常单窗捕获保留底部说明与复用文字；刚重新 orderFront 的面板如 compositor 尚为空，则回退到同一合成视图的本地图层。双向互斥状态图从实际 isVisible 生成，绘图前断言仅一个窗口可见，不采集用户桌面。时间块另用原生新宿主生成完整无筛选参考图；返回状态验证仍使用原来的保留宿主。

本轮未运行真实地图联网或读取真实历史；地图实例保留通过现有 ZStack 身份和 visibility 路径维持，合成 Probe 不宣称已采样真实 MapKit 底图。没有新增权限、联网服务或航程联动。
