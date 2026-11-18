# 纪念品像素画与翻面验证（2026-11-12）

这是当时的验证记录；下文的 `SouvenirFlipProbe` 已随旧设置入口移除。当前纪念品验证入口为逻辑测试及 `tools/probes/TravelCompanionProbe.swift`。

## 当前交付

收藏页改为适配 260×450pt 时间浮窗的可滚动单列大卡。卡片宽 240pt、高 202pt，内部主图区高 162pt；正面沿用原 7×5 纪念品图案，放大到 182×130pt 并居中。名称直接使用「大连小帆船」「北京城楼」「上海明珠塔」「成都熊猫」「东京富士山」。正背面共用同一布局，翻面不改变尺寸。可见内容只有图画和名称，移除了操作文案、tooltip、照片占位及城市说明；辅助功能仍说明当前面与点击效果。

`Sources/SouvenirScene.swift` 是保留的原创像素素材源码：72×54 网格、矩形和扫描转换多边形，先生成五城固定色块，再由 Canvas 整数倍绘制并关闭抗锯齿。五城分别为帆船与分层海面、红色城楼与石阶、东方明珠与江面天际线、竹林熊猫、富士山与樱花枝。整体低饱和 LCD 配色，各城有不同主色。首次探针发现绘画边界裁剪范围错误，已用明确的空矩形检查修复。

本轮明确以本地原创像素绘画替代此前照片空状态方案；不加入照片、网络请求、下载功能或相关授权流程。原获取逻辑、机票门槛和存储保持不变。

## 定向验证

```sh
swiftc -parse-as-library -D UNIT_TEST -target arm64-apple-macos13.0 -module-cache-path .build/clang Sources/*.swift tools/SouvenirFlipProbe.swift -o .build/souvenir-flip-probe
.build/souvenir-flip-probe
```

探针只用临时合成机票、独立偏好域和临时 tracker 目录，不读真实历史或创建地图。真实非激活 ControlFloatingPanel 中发送 NSEvent mouseDown/mouseUp，比较位图验证：

- 五城 × 普通／减少动态效果：逐卡点击翻面、再点击完全还原。
- 卡片留白命中与返回。
- 实际 HissoryContentView、260×450pt、真实顶部页签：首张卡翻面／返回。
- 实际原生 ScrollView 滚动到末尾，末张上海卡点击翻面／返回；顶部页签仍在固定位置。

已通过 Read 亲自核对五城正面与背面合成总览，以及实际浮窗首张正反面、滚动末尾正反面截图。图画占主体区域，无操作说明、照片提示或镜像文本，正面和背面同尺寸；滚动到末尾可完整看见上海卡，顶部不被遮挡。未运行针对文案的镜像测试，未重复未改动功能的全套测试。探针参数覆盖减少动态效果分支，未改变用户系统偏好；未实测 VoiceOver 或逐帧流畅度。

完整探针输出 PASS。一次合并编译与运行的 60 秒命令超时后，单独运行已编译探针约 20 秒完整通过。保留像素素材及 Probe 源码；临时探针二进制与核验截图在本轮清理。

`git diff --check` 通过。`zsh tools/restart-preview.sh` 给定 240 秒时限，于 09:02:35–09:03:48（约 73 秒）完成优化构建、签名、正常退出与重启，退出码 0。运行 PID 从 30504 更新为 93630，确认可执行文件为本项目 `dist/灯仔.app/Contents/MacOS/LearningNotes`。未制作 DMG、未提交 Git；保留已有其他未提交改动。
