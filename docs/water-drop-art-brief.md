# 《水滴星球》美术补齐与升级交接文档（供生图 / 协作 Agent 阅读）

本文档说明《水滴星球》（Droplet Planet）当前尚未补齐的美术素材、统一画风规范、可直接使用的生图 Prompt，以及图片生成后的切图、落盘与验收流程。

---

## 1. 当前进度与待办

- **已完成**：
  - 淡水世界（12/12）、珊瑚世界（12/12）、深海世界（12/12）共 **36/48** 条鱼已为正式 16-bit 像素精灵图，并完成彩色融合描边（Sel-out）。
  - 全部 13 个容器图标（`Resources/WaterDropPlanet/Containers/*.png`，`96×48`）已重绘。
  - 4 套生态背景目前为程序化 16-bit 像素版本（`480×270`，含小草屋/宝箱/漂流瓶/珍珠贝/古堡/发光蘑菇等道具），但手绘插画质感仍可进一步升级。
- **待补齐（必做）**：
  - **传奇秘境（Fantasy）最后 12 条鱼**：目前仍是旧版粗糙的三角形扇尾占位图，需要生成 1 张 4×3 精灵表并切分为 12 张 8 帧水平精灵图，写入 `Resources/WaterDropPlanet/Fish/Fantasy/`。
- **待升级（推荐）**：
  - **4 套生态背景插画**：按 **Pixel Aquarium / Stardew Valley** 手绘 16-bit 像素插画风格生成 4 张 16:9 宽屏背景，替代当前程序化背景，写入 `Resources/WaterDropPlanet/Ecosystems/`。

---

## 2. 统一视觉规范

1. **参考风格**：Steam 独立游戏 **Pixel Aquarium** / **Stardew Valley** 风格——温暖治愈、适合“喝水 + 发呆”。
2. **前景与背景分层**：
   - **背景**：无黑描边、低对比度、通透大留白（上方 ~65% 为抖动渐变水体 + 波浪水面 + 斜向光束 + 远景建筑剪影；下方 ~35% 为 2.5D 倾斜沙地 + Voronoi 水波焦散 + 故事感小道具；中央留出 70%+ 开阔水域给鱼游动）。
   - **鱼类前景**：清晰 1px **彩色融合描边（Sel-out）**（深海蓝 / 深棕 / 深紫红，**禁止死黑纯黑描边**）、干净的 2–3 阶赛璐璐像素明暗、**全部朝向右方侧视**。
3. **像素一致性**：
   - 背景统一输出为 `480×270`（16:9），最近邻缩放（Nearest-Neighbor），不模糊。
   - 鱼类精灵图严格对齐 `Resources/WaterDropPlanet/art-manifest.json` 的宽高（每张为 **8 帧水平拼接**：4 帧游动 + 2 帧转向 + 2 帧加速/特殊动作）。

---

## 3. 任务一（必做）：生成「传奇秘境」12 条鱼 4×3 精灵表

### 3.1 原始大图保存路径
`tools/art-sources/WaterDropPlanet/fantasy_fish_sheet.png`（或 `.jpg`）

### 3.2 生图 Prompt（可直接发给图像生成模型）

```text
16-bit pixel art sprite sheet of 12 distinct real-world rare & majestic fish arranged neatly in a 4 columns x 3 rows grid on a SOLID PURE BRIGHT MAGENTA (#FF00FF) flat background.
Style: Cozy indie aquarium game like Stardew Valley / Pixel Aquarium — crisp pixel clusters, clean colored outlines (dark indigo/navy/umber, NO harsh pure black outlines), vibrant cel shading, NO text, NO labels, NO grid lines, NO drop shadows, NO water background.
EVERY fish must face RIGHT in clean side profile with generous empty magenta margin around each fish so they never touch each other.

Row 1 (left to right):
1. Blue-eye rainbowfish (translucent pale gold nano fish with bright electric blue eyes)
2. Butterfly Koi (platinum white koi with long flowing ribbon-like fins)
3. Yellow Boxfish (cute tiny bright yellow cube-shaped fish with black polka dots)
4. Leafy Seadragon (delicate golden-green seadragon with leaf-like fronds)

Row 2 (left to right):
5. Mandarin Dragonet (psychedelic blue, orange and emerald patterned small reef fish)
6. Oscar Cichlid (dark charcoal-navy cichlid with fiery orange-red marbling and tail eyespot)
7. Redtail Catfish (dark grey back, white belly, long whiskers, bright crimson-red tail)
8. Golden Crossback Arowana (sleek gleaming gold ancient dragon fish with barbels)

Row 3 (left to right):
9. Ocean Sunfish / Mola mola (iconic tall disc-shaped silver-blue gentle giant fish)
10. Coelacanth (ancient deep indigo armored fish with lobed fins and white speckles)
11. Hammerhead Shark (sleek silver-blue shark with T-shaped hammerhead)
12. Whale Shark (majestic deep-blue giant shark with starry white checkerboard spots)
```

### 3.3 12 条鱼的目标文件与严格尺寸（来自 `art-manifest.json`）

每张文件必须是透明背景 RGBA PNG，宽度为单帧宽度 × 8（水平 8 帧）：

| 网格位置 | 中文名 | 输出路径（相对于 `Resources/WaterDropPlanet/`） | 总宽 × 高 (px) | 单帧尺寸 (px) |
| --- | --- | --- | --- | --- |
| 第 1 排第 1 个 | 蓝眼灯鱼 | `Fish/Fantasy/fish_stardust-minnow.png` | `432 × 34` | `54 × 34` |
| 第 1 排第 2 个 | 蝴蝶锦鲤 | `Fish/Fantasy/fish_cloudtail-fish.png` | `512 × 40` | `64 × 40` |
| 第 1 排第 3 个 | 木瓜箱鲀 | `Fish/Fantasy/fish_glaze-bubble.png` | `432 × 38` | `54 × 38` |
| 第 1 排第 4 个 | 叶海龙 | `Fish/Fantasy/fish_laurel-fin.png` | `544 × 48` | `68 × 48` |
| 第 2 排第 1 个 | 七彩麒麟鱼 | `Fish/Fantasy/fish_mistlight-tetra.png` | `480 × 38` | `60 × 38` |
| 第 2 排第 2 个 | 地图鱼 | `Fish/Fantasy/fish_prism-carplet.png` | `528 × 42` | `66 × 42` |
| 第 2 排第 3 个 | 红尾鸭嘴鲶 | `Fish/Fantasy/fish_starring-butterfly.png` | `672 × 44` | `84 × 44` |
| 第 2 排第 4 个 | 过背金龙鱼 | `Fish/Fantasy/fish_aurora-tail.png` | `704 × 42` | `88 × 42` |
| 第 3 排第 1 个 | 翻车鱼 | `Fish/Fantasy/fish_dream-betta.png` | `576 × 60` | `72 × 60` |
| 第 3 排第 2 个 | 腔棘鱼（矛尾鱼） | `Fish/Fantasy/fish_galaxy-arowana.png` | `704 × 46` | `88 × 46` |
| 第 3 排第 3 个 | 双髻鲨 | `Fish/Fantasy/fish_eclipse-ray.png` | `800 × 48` | `100 × 48` |
| 第 3 排第 4 个 | 鲸鲨 | `Fish/Fantasy/fish_star-dragon-king.png` | `896 × 52` | `112 × 52` |

### 3.4 切图与动画合成要求
1. 从 4×3 大图按网格或连通域提取 12 条鱼，**边缘泛洪抠除品红底色（含抗锯齿紫边清理）**，确保鱼向右朝向。
2. 对暗色轮廓执行彩色融合描边（Sel-out：将低亮度像素改为相邻鱼体色相的深色版本，混合少量极光紫环境阴影，避免纯黑边）。
3. 等比缩放居中放入对应单帧画布（保留 2px 边距），基于单帧生成 8 帧水平条：
   - 帧 0–3（游动）：尾部区域轻度上下像素摆动（±1–2px），鱼头稳定。
   - 帧 4–5（转向）：水平轻微压窄（约 82%–88%），模拟转身透视。
   - 帧 6–7（冲刺/特殊）：尾鳍微展、身体微拉长或微提亮高光。

---

## 4. 任务二（推荐）：4 套 Pixel Aquarium 风格 16-bit 生态背景

### 4.1 原始大图保存路径
- `tools/art-sources/WaterDropPlanet/bg_freshwater.png`
- `tools/art-sources/WaterDropPlanet/bg_coral.png`
- `tools/art-sources/WaterDropPlanet/bg_deep.png`
- `tools/art-sources/WaterDropPlanet/bg_fantasy.png`

### 4.2 四套生图 Prompt（全部 16:9，画面中禁止画鱼与 UI）

1. **淡水世界（沉船 + 苔藓小草屋 + 宝箱）**
```text
16-bit cozy pixel art underwater aquarium background (16:9), Pixel Aquarium / Stardew Valley style.
NO fish, NO UI, NO text. Top 65% clear turquoise-cyan dithered water with scalloped surface waves, soft diagonal sunbeams, and a hazy outlineless sunken pirate ship silhouette in the far distance. Bottom 35% wide 2.5D tilted sunlit beige sand floor with organic caustic light webs. On the sand: a cozy mossy sunken stone cottage/mini-temple on the left, an open wooden treasure chest with gold coins and a yellow tube sponge on the right, lush coral-and-moss rock ledges on the far left and right edges, leaving 70% center open water for fish to swim. Outlineless dreamy background with crisp 16-bit pixel shading on foreground sand props.
```

2. **珊瑚世界（落日古遗迹 + 宝箱 + 漂流瓶 + 珍珠贝）**
```text
16-bit cozy pixel art underwater aquarium background (16:9), Pixel Aquarium / Stardew Valley style.
NO fish, NO UI, NO text. Top 65% warm golden-amber to sunset-coral pink dithered water with soft diagonal golden sunbeams and weathered ancient Greek stone columns & stepped temple ruins in the warm hazy distance. Bottom 35% wide 2.5D tilted warm orange sand floor. On the sand: a glowing purple pearl clam on the bottom-left, an open gold treasure chest and a glass ship-in-a-bottle in the foreground, colorful coral reef shelves on the far left and right edges, leaving 70% center open space.
```

3. **深海世界（午夜哥特古堡 + 发光蘑菇 + 粉水晶 + 石洞）**
```text
16-bit cozy pixel art underwater aquarium background (16:9), Pixel Aquarium / Stardew Valley style.
NO fish, NO UI, NO text. Top 65% deep midnight cobalt-indigo dithered water with a dramatic Gothic underwater castle silhouette with tall spires and tiny flags perched on a craggy dark-blue cliff in the distance. Bottom 35% wide 2.5D tilted pale lavender-pink moonlight sand floor with subtle Voronoi caustics. On the sand and side ledges: glowing bioluminescent cyan mushrooms and glowing pink crystal clusters on the left and right rocky shelves, and a small mossy blue-stone cave in the mid-right sand, leaving 70% center open space.
```

4. **传奇秘境（极光水幕 + 水晶拱门圣殿）**
```text
16-bit cozy pixel art underwater aquarium background (16:9), Pixel Aquarium / Stardew Valley style.
NO fish, NO UI, NO text. Top 65% dreamy aurora teal-to-violet dithered water with glowing diagonal aurora light curtains and three elegant distant crystal temple arches. Bottom 35% wide 2.5D tilted pale periwinkle-silver sand floor with luminous caustics. On the sand and side ledges: glowing cyan-violet crystal clusters, enchanted lavender mushrooms, and a shimmering pearl clam, leaving 70% center open space.
```

### 4.3 背景落盘尺寸与命名（来自 `art-manifest.json`）
每个生态需要 `far / mid / fg` 三张 `480×270` RGBA PNG，放在 `Resources/WaterDropPlanet/Ecosystems/`：
- `<biome>_far.png`：`480×270` 主背景（完整缩放后的 16-bit 场景）
- `<biome>_mid.png`：`480×270` 中景层（若单张整图已含全部元素，可为全透明 PNG）
- `<biome>_fg.png`：`480×270` 前景层（底部左右角落少量前景水草细丝，或全透明 PNG）

`<biome>` 取值：`freshwater`、`coral`、`deep`、`fantasy`。

---

## 5. 资源替换后的验收命令

将原图放入上文指定的位置后，用定向导入模式处理，不要裸跑全量生成器（会重绘其他正式素材）：

```zsh
python3 tools/generate-water-drop-art.py --import-fantasy
python3 tools/generate-water-drop-art.py --import-backgrounds freshwater coral deep fantasy
```

导入器读取当前清单的尺寸，只覆盖选中的资源，不改清单。先人工检查网格顺序、鱼头方向和背景留白；若个别鱼朝左，给第一条命令添加 `--flip-cell 3`（示例：第 3 格，编号按行从 1 开始，可重复指定）。原图缺失或校验不通过时，对应命令不会写出任何素材。

导入正式素材后，按顺序执行以下命令完成校验与重启：

```zsh
# 1. 校验全部 117 项美术与音效资源路径及尺寸是否严格匹配 art-manifest.json
python3 tools/verify-water-drop-art.py

# 2. 构建水滴星球插件、运行交互探针并生成最新截图到 .build/previews/water-drop/
zsh tools/verify-preview.sh water-drop

# 3. 运行全量单元测试（应全部通过）
zsh test.sh

# 4. 正常退出并重启最新构建的 dist/灯仔.app 供直接预览
zsh tools/restart-preview.sh
```
