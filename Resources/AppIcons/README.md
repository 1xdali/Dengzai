# 灯仔应用图标

七款独立生成的灯仔形象，2026-11-14 更新：经典（原始小台灯）、探头（深紫背景斜向近景）、像素（复古游戏像素）、软胶（圆润玩具）、灯脸（珐琅近景徽章）、暖阳（丝网印刷）、蓝图（精密制图）。

- `source/`：内置 image_gen 生成的原图与完整提示词 `prompts.json`；参考原作 `Resources/AppIcon-source.jpg`。不随 App 分发。
- 顶层 PNG：512×512 RGBA 交付文件，统一 32px 外留白、448px 图标主体、透明圆角。原图经生产遮罩导出以移除外缘碎片，不改变画面内容。
- `build.sh` 仅复制顶层 PNG。运行时只读本机资源，不调用图像服务。

重新导出和重建经典系统图标：

```sh
swift -module-cache-path .build/clang tools/prepare-app-icons.swift
swift -module-cache-path .build/clang Resources/MakeIcon.swift .build/refined-app.iconset .build/AppIcon-classic-1024.png
iconutil -c icns .build/refined-app.iconset -o Resources/AppIcon.icns
```

经典图标的透明外角同时用于 Dock 选择、设置预览以及系统默认 AppIcon.icns。Finder 可能继续显示系统缓存，设置中的款式切换仍仅作用于 Dock／应用切换器。
