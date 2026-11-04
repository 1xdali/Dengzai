# 灯仔 DMG 安装包

分发给另一台 Mac 时，用拖拽安装页的磁盘映像，而不是只拷 `灯仔.app`。

## 产物

- 路径：`dist/releases/灯仔-4.0.0.dmg`（版本号跟 `Info.plist` 的 `CFBundleShortVersionString`）
- 卷名：`灯仔 4.0.0`
- 内容：`灯仔.app`、指向 `/Applications` 的别名、安装页背景

`dist/` 已被 git 忽略；脚本与背景源图在仓库里。

## 视觉

卡通拟物（软 3D / 桌面玩具感），偏可爱热闹：

- 彩旗、笑脸便签、多肉、台灯、时钟、贴纸本、碎纸屑
- 中间两个圆盘 + 箭头提示「拖到 Applications」
- 源图：`Resources/dmg/background-source.jpg`
- 打包时用 `sips` 生成 Retina 背景 `Resources/dmg/background.png`（1280×720、144 DPI，对应窗口 640×360 pt；缺 144 DPI 时 Finder 会按 72DPI 只显示左上角裁切）

图标落点（Finder icon view 坐标，与圆盘中心对齐）：

| 项目 | X | Y |
| --- | --- | --- |
| 灯仔.app | 190 | 172 |
| Applications | 440 | 172 |
| 图标大小 | 128 |  |

圆盘与箭头按图标坐标程序合成到背景上，与 Finder 落点一致。
换背景后应用 `tools/make-dmg.sh` 里同名变量，或先量圆盘中心再改。

## 怎么打

先有签名好的 App，再打 DMG：

```sh
zsh build.sh
zsh tools/make-dmg.sh
```

或一步带出：

```sh
DENGZAI_MAKE_DMG=1 zsh build.sh
```

也可指定 App 路径：

```sh
zsh tools/make-dmg.sh /path/to/灯仔.app
```

脚本会：生成背景 PNG → 暂存 App 与 Applications 别名 → 创建可写 DMG → 用 Finder 写窗口布局与 `.DS_Store` → 压成 UDZO。需要本机可开 Finder（图形会话）；无第三方 `create-dmg` 依赖。

## 签名与另一台电脑

- App 签名规则与 `build.sh` 相同：有 `Sidebrain Local Signing` 就用，否则临时签名；有 `DENGZAI_SIGNING_IDENTITY` + `DENGZAI_NOTARY_PROFILE` 则 Developer ID 签名并公证。
- 仅本地签名时，另一台 Mac 可能被 Gatekeeper 拦住：选中 App 后右键「打开」一次即可。
- 要无阻拦分发：先公证再打 DMG（同上环境变量跑 `build.sh`，再 `make-dmg.sh`）。

## 自检

```sh
hdiutil attach dist/releases/灯仔-4.0.0.dmg
open "/Volumes/灯仔 4.0.0"
# 确认：背景为卡通桌面；App 在左圆盘，Applications 在右圆盘；可拖入 Applications
hdiutil detach "/Volumes/灯仔 4.0.0"
```

## 相关文件

- `tools/make-dmg.sh` — 打包脚本
- `build.sh` — `DENGZAI_MAKE_DMG=1` 时调用上述脚本
- `Resources/dmg/background-source.jpg` — 背景源图
