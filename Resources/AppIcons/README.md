# 灯仔应用图标

可选款式：经典（原始小台灯）、探头（深紫背景斜向近景）、像素（复古游戏像素）、软胶（圆润玩具）、灯脸（珐琅近景徽章）、暖阳（丝网印刷）、蓝图（精密制图）、毒液（斜角近景）。

- `source/`：原图与既有款式的生成提示词 `prompts.json`；灯仔原作见 `Resources/AppIcon-source.jpg`。不随 App 分发。
- 顶层 PNG：512×512 RGBA 交付文件。原有七款采用统一留白和生产遮罩，移除外缘碎片。毒液保留原图的圆角和构图，导出时用透明轮廓向下投一层软阴影，四周仍留有透明空间。
- `build.sh` 仅复制顶层 PNG。运行时只读本机资源，不调用图像服务。

重新导出和重建经典系统图标：

```sh
swift -module-cache-path .build/clang tools/prepare-app-icons.swift
swift -module-cache-path .build/clang Resources/MakeIcon.swift .build/refined-app.iconset .build/AppIcon-classic-1024.png
iconutil -c icns .build/refined-app.iconset -o Resources/AppIcon.icns
```

经典图标的透明外角同时用于 Dock 选择、设置预览以及系统默认 AppIcon.icns。Finder 可能继续显示系统缓存，设置中的款式切换仍仅作用于 Dock／应用切换器。

仅重导灯脸可运行 `swift tools/prepare-app-icons.swift face`。灯脸保留原图的圆角和高光，柔和阴影沿透明轮廓生成。

仅重导毒液可运行 `swift tools/prepare-app-icons.swift venom`。
