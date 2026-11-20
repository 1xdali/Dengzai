#!/usr/bin/env python3
"""
High-Craft 16-Bit Pixel Art & Audio Pipeline for Droplet Planet (V2.1 — Real-World 48 Species).
- Integrates AI-generated 16-bit pixel art backgrounds (Freshwater, Legendary Sanctuary)
  and all 12 AI-generated Deep Sea fish sprites (auto-segmented, chroma-keyed, despilled,
  oriented right-facing, and animated into 8-frame sprite sheets).
- Generates high-detail 16-bit anatomical pixel art for the remaining 36 real-world fish
  (curved overlapping scales, gill plates, fin rays, predatory jaws/teeth, shark silhouettes),
  rich 320x160 layered Coral & Deep Sea backgrounds, 32 detailed 44x44 decorations,
  4 rarity egg sheets, 13 containers, 8 original 16-bit WAV SFX, art-manifest.json,
  and full QA contact sheets.
"""
import argparse, json, math, os, random, struct, wave
from collections import deque
from pathlib import Path
from PIL import Image, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "Resources" / "WaterDropPlanet"
SRC = ROOT / "tools" / "art-sources" / "WaterDropPlanet"
PREVIEW = ROOT / ".build" / "previews" / "art-sheets"

BAYER4 = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
]

def rgb(h):
    return ((h >> 16) & 255, (h >> 8) & 255, h & 255)

def scale_col(c, f):
    return (max(0, min(255, int(c[0] * f))),
            max(0, min(255, int(c[1] * f))),
            max(0, min(255, int(c[2] * f))))

def mix_col(a, b, t):
    t = max(0.0, min(1.0, t))
    return (int(a[0] + (b[0] - a[0]) * t),
            int(a[1] + (b[1] - a[1]) * t),
            int(a[2] + (b[2] - a[2]) * t))

def put(img, x, y, col):
    w, h = img.size
    ix, iy = int(round(x)), int(round(y))
    if 0 <= ix < w and 0 <= iy < h:
        if len(col) == 3:
            col = (*col, 255)
        if col[3] >= 250:
            img.putpixel((ix, iy), col)
        elif col[3] > 0:
            bg = img.getpixel((ix, iy))
            a = col[3] / 255.0
            out_a = a + (bg[3] / 255.0) * (1 - a)
            if out_a > 0:
                r = int((col[0] * a + bg[0] * (bg[3] / 255.0) * (1 - a)) / out_a)
                g = int((col[1] * a + bg[1] * (bg[3] / 255.0) * (1 - a)) / out_a)
                b = int((col[2] * a + bg[2] * (bg[3] / 255.0) * (1 - a)) / out_a)
                img.putpixel((ix, iy), (r, g, b, int(out_a * 255)))

def add_outline(img, darken=0.28):
    w, h = img.size
    px = img.load()
    to_draw = []
    for y in range(h):
        for x in range(w):
            if px[x, y][3] > 24:
                continue
            neighbors = []
            for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] > 120:
                    neighbors.append(px[nx, ny])
            if neighbors:
                r = sum(c[0] for c in neighbors) // len(neighbors)
                g = sum(c[1] for c in neighbors) // len(neighbors)
                b = sum(c[2] for c in neighbors) // len(neighbors)
                to_draw.append((x, y, (max(10, int(r * darken)), max(12, int(g * darken)), max(18, int(b * darken)), 255)))
    for x, y, c in to_draw:
        px[x, y] = c

# ---------------------------------------------------------------------------
# AI SPRITE SHEET EXTRACTOR & 8-FRAME ANIMATOR (Deep Sea 12 Real-World Fish)
# ---------------------------------------------------------------------------
def is_magenta_bg(r, g, b):
    # Generous threshold for JPEG-compressed #FF00FF magenta
    return r > 180 and b > 165 and g < 115 and (r - g) > 85 and (b - g) > 75

def chroma_key_sprite(crop_img):
    """Flood-fills magenta from edges + despills pink fringe pixels."""
    img = crop_img.convert("RGBA")
    w, h = img.size
    px = img.load()
    visited = [[False] * w for _ in range(h)]
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            r, g, b, _ = px[x, y]
            if is_magenta_bg(r, g, b):
                visited[y][x] = True; q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            r, g, b, _ = px[x, y]
            if not visited[y][x] and is_magenta_bg(r, g, b):
                visited[y][x] = True; q.append((x, y))
    while q:
        cx, cy = q.popleft()
        px[cx, cy] = (0, 0, 0, 0)
        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            nx, ny = cx + dx, cy + dy
            if 0 <= nx < w and 0 <= ny < h and not visited[ny][nx]:
                r, g, b, _ = px[nx, ny]
                if is_magenta_bg(r, g, b):
                    visited[ny][nx] = True
                    q.append((nx, ny))
    # Despill 1-2px pink fringe next to transparent pixels
    for _ in range(2):
        to_clear = []
        to_fix = []
        for y in range(h):
            for x in range(w):
                r, g, b, a = px[x, y]
                if a == 0:
                    continue
                adj_trans = any(
                    0 <= x + dx < w and 0 <= y + dy < h and px[x + dx, y + dy][3] == 0
                    for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1))
                )
                if adj_trans and (r > 130 and b > 120 and g < min(r, b) - 30):
                    if r > 175 and b > 160 and g < 110:
                        to_clear.append((x, y))
                    else:
                        to_fix.append((x, y, (max(12, int(r * 0.35)), max(14, int(g * 0.65)), max(20, int(b * 0.42)), 255)))
        for x, y in to_clear:
            px[x, y] = (0, 0, 0, 0)
        for x, y, c in to_fix:
            px[x, y] = c
    bbox = img.getbbox()
    return img.crop(bbox) if bbox else img

def animate_sprite_to_8_frames(base_rgba, target_w, target_h, glow_col=None):
    """Fits a clean transparent sprite into (target_w, target_h) and builds 8 crisp animation frames."""
    bw, bh = base_rgba.size
    pad = 4
    scale = min((target_w - pad * 2) / max(1, bw), (target_h - pad * 2) / max(1, bh))
    nw, nh = max(8, int(round(bw * scale))), max(6, int(round(bh * scale)))
    fitted = base_rgba.resize((nw, nh), Image.Resampling.NEAREST)
    # Place on canvas
    canvas = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    ox, oy = (target_w - nw) // 2, (target_h - nh) // 2
    canvas.paste(fitted, (ox, oy), fitted)

    sheet = Image.new("RGBA", (target_w * 8, target_h), (0, 0, 0, 0))
    cpx = canvas.load()
    for f in range(8):
        frame = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
        fpx = frame.load()
        if f < 4:
            phase = [0.0, 1.0, 0.0, -1.0][f]
            for y in range(target_h):
                for x in range(target_w):
                    col = cpx[x, y]
                    if col[3] == 0:
                        continue
                    # Rear 60% of fish (left side) undulates vertically for realistic swimming tail wave
                    t_rear = max(0.0, (target_w * 0.65 - x) / max(1.0, target_w * 0.65))
                    dy = int(round(phase * (t_rear ** 1.35) * 2.2))
                    ny = y + dy
                    if 0 <= ny < target_h:
                        fpx[x, ny] = col
        elif f in (4, 5):
            # Foreshortened turn frames
            sx = 0.72 if f == 4 else 0.54
            tw = max(6, int(round(nw * sx)))
            turned = fitted.resize((tw, nh), Image.Resampling.NEAREST)
            frame.paste(turned, ((target_w - tw) // 2, oy), turned)
        elif f == 6:
            # Idle frame (gentle 1px vertical bob)
            frame.paste(fitted, (ox, min(target_h - nh, oy + 1)), fitted)
        else:
            # Special frame (energetic tail + bioluminescent/rarity sparkle)
            frame.paste(fitted, (ox, max(0, oy - 1)), fitted)
            if glow_col:
                gc = rgb(glow_col)
                for sx, sy in [(ox + 3, oy + 2), (ox + nw - 3, oy + 2), (ox + nw // 2, max(1, oy - 2))]:
                    put(frame, sx, sy, (*gc, 235))
                    for ddx, ddy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                        put(frame, sx + ddx, sy + ddy, (*gc, 120))
        sheet.paste(frame, (f * target_w, 0))
    return sheet, canvas

def extract_ai_deep_sea_fish(manifest, previews):
    """Slices the 12 real AI-generated deep sea fish from Resources/WaterDropPlanet/Sources/deep_sea_fish_sheet.jpg."""
    sheet_path = SRC / "deep_sea_fish_sheet.jpg"
    if not sheet_path.exists():
        return False
    src = Image.open(sheet_path).convert("RGB")
    W, H = src.size
    # Exact normalized crop boxes (x0, y0, x1, y1) matching our inspected deep_sea_fish_sheet.jpg
    ai_specs = [
        ("silver-lanternfish", "灯笼鱼", "common", (56, 36), (0.00, 0.02, 0.25, 0.23), False, 0x7AF7FF),
        ("crystal-fish", "深海斧头鱼", "common", (56, 36), (0.26, 0.02, 0.49, 0.23), False, 0xA8F7FF),
        ("deep-chimaera", "银鲛（幽灵鲨）", "common", (64, 40), (0.50, 0.02, 0.75, 0.24), True, 0x8DE8FF),
        ("slender-abyss", "带鱼", "common", (68, 36), (0.75, 0.01, 1.00, 0.25), True, 0x69D4FF),
        ("blueflame-goby", "水滴鱼", "common", (56, 36), (0.00, 0.26, 0.25, 0.48), False, 0xFFB0C8),
        ("blacksand-ray", "蓝点鳐", "common", (64, 40), (0.25, 0.26, 0.50, 0.48), False, 0x4AF2FF),
        ("redlip-angler", "深海鮟鱇", "rare", (72, 44), (0.50, 0.25, 0.75, 0.49), True, 0x7CF7FF),
        ("barreleye", "管眼鱼（桶眼鱼）", "rare", (68, 42), (0.75, 0.26, 1.00, 0.48), False, 0x6BFFB8),
        ("striped-viperfish", "蝰鱼", "rare", (72, 40), (0.00, 0.52, 0.26, 0.72), False, 0x6EF7FF),
        ("abyss-gulper", "吞噬鳗（宽咽鱼）", "epic", (84, 48), (0.26, 0.51, 0.52, 0.74), False, 0xFF5C7A),
        ("starlight-eel", "皱鳃鲨", "epic", (88, 44), (0.61, 0.51, 1.00, 0.72), False, 0xA87AFF),
        ("abyss-emperor", "皇带鱼（地震鱼）", "legendary", (112, 48), (0.50, 0.73, 1.00, 0.99), False, 0xFF5252),
    ]
    out_dir = RES / "Fish" / "DeepSea"
    out_dir.mkdir(parents=True, exist_ok=True)
    for sid, name, rarity, (tw, th), (x0, y0, x1, y1), flip, glow in ai_specs:
        crop = src.crop((int(x0 * W), int(y0 * H), int(x1 * W), int(y1 * H)))
        clean = chroma_key_sprite(crop)
        if flip:
            clean = clean.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        sheet, prev = animate_sprite_to_8_frames(clean, tw, th, glow_col=glow)
        rel = f"Fish/DeepSea/fish_{sid}.png"
        sheet.save(RES / rel)
        previews.append((name, rarity, "DeepSea", prev))
        manifest["assets"].append({
            "assetID": f"fish.{sid}",
            "kind": "fish",
            "speciesID": sid,
            "biome": "deep",
            "rarity": rarity,
            "path": rel,
            "width": tw * 8,
            "height": th,
            "frameWidth": tw,
            "frameHeight": th,
            "frames": 8,
            "frameDuration": 0.14,
            "anchor": [0.5, 0.5],
            "scale": 1.0,
        })
    return True

# ---------------------------------------------------------------------------
# HIGH-CRAFT 16-BIT ANATOMICAL REAL-WORLD FISH RENDERER (Freshwater, Coral, Legendary = 36)
# ---------------------------------------------------------------------------
HANDCRAFT_FISH = [
    # === FRESHWATER (12) ===
    ("blue-dot-tetra", "霓虹灯鱼", "Freshwater", "common", (56, 36), "tetra", 0x2682D9, 0xD8F4FF, 0x45F7FF, 0xF03E3E, "neonTetra", {}),
    ("orange-moonfish", "孔雀鱼", "Freshwater", "common", (56, 36), "guppy", 0xE89535, 0xFFE3B3, 0xFF476F, 0xFF7B29, "guppyFan", {}),
    ("glass-fin", "玻璃拉拉鱼", "Freshwater", "common", (56, 36), "tetra", 0xA8DEE8, 0xEBFBFF, 0x6299AD, 0xCCF4FA, "glassSpine", {"alpha": 180}),
    ("gold-bubble", "兰寿金鱼", "Freshwater", "common", (56, 38), "goldfish", 0xFF7B29, 0xFFF2DE, 0xFFFFFF, 0xFF9C47, "ranchu", {}),
    ("cyan-carplet", "虎皮鱼", "Freshwater", "common", (56, 36), "barb", 0xF0BA46, 0xFFF0C2, 0x1D222B, 0xEB4438, "tigerBars", {}),
    ("silver-dart", "斑马鱼", "Freshwater", "common", (56, 34), "slender", 0xCBD8E6, 0xF2F8FC, 0x264A85, 0x99B5CC, "zebraStripes", {}),
    ("violet-butterfly", "七彩神仙鱼", "Freshwater", "rare", (68, 48), "discus", 0x2692C4, 0x8CE3F5, 0xD95B38, 0x4CE3F0, "discusWaves", {}),
    ("red-crown", "红腹食人鱼", "Freshwater", "rare", (72, 46), "piranha", 0x5B6E82, 0xE62E2E, 0xB8C8D6, 0xD93838, "piranha", {"teeth": True}),
    ("moon-betta", "半月斗鱼", "Freshwater", "rare", (72, 48), "betta", 0x2644A8, 0x5C7DE6, 0xFF4766, 0x3D6BFF, "bettaVeil", {}),
    ("silver-koi", "红白锦鲤", "Freshwater", "epic", (84, 48), "koi", 0xF5F7FA, 0xFFFFFF, 0xEB3B28, 0xE3EAF2, "kohakuKoi", {"whiskers": True}),
    ("glaze-guppy", "鳄雀鳝", "Freshwater", "epic", (96, 40), "gar", 0x637A48, 0xD9D4B0, 0x2E3B21, 0x8C9E5E, "garSpots", {"teeth": True}),
    ("aurora-ray", "巨骨舌鱼", "Freshwater", "legendary", (104, 46), "arapaima", 0x546B66, 0xC4CFC8, 0xEB3838, 0xD94538, "arapaima", {"teeth": True, "glow": 0xFF5252}),

    # === CORAL REEF (12) ===
    ("coral-clownfish", "眼斑小丑鱼", "Coral", "common", (56, 36), "clown", 0xFF6B1A, 0xFFA65C, 0xFFFFFF, 0x1E191B, "clownBands", {}),
    ("blue-damselfish", "蓝魔鬼雀鲷", "Coral", "common", (56, 36), "barb", 0x1A6BFF, 0x5CA8FF, 0xFFE338, 0x144CC4, "damsel", {}),
    ("yellow-butterfly", "黄火箭蝶鱼", "Coral", "common", (60, 42), "butterfly", 0xFFE03D, 0xFFF7B8, 0x1E2430, 0xFFB81C, "longnose", {}),
    ("pearl-cardinal", "泗水玫瑰鱼", "Coral", "common", (60, 44), "cardinal", 0xDFE8F0, 0xFFFFFF, 0x1A202C, 0xB8C7D6, "banggai", {}),
    ("green-parrotfish", "翠绿鹦嘴鱼", "Coral", "common", (62, 38), "carp", 0x1FB88A, 0x99F0CF, 0xFF7B9C, 0x2EE6C2, "parrot", {}),
    ("redspot-goby", "雷达虾虎鱼", "Coral", "common", (60, 38), "goby", 0xF2EDE4, 0xFFFFFF, 0xF03E2E, 0xFF6338, "firefish", {}),
    ("flame-angelfish", "火焰神仙鱼", "Coral", "rare", (68, 46), "discus", 0xFF471A, 0xFF9638, 0x1E182E, 0x2E6BFF, "flameBars", {}),
    ("purple-anthias", "刺河豚", "Coral", "rare", (64, 46), "puffer", 0xD9B37C, 0xFAF0DC, 0x5C4226, 0xE6CCA3, "pufferSpots", {}),
    ("spotted-lionfish", "狮子鱼（魔鬼蓑鲉）", "Coral", "rare", (74, 52), "lionfish", 0xCC3329, 0xFFF0DE, 0x4A1414, 0xFF7A66, "lionStripes", {}),
    ("moonlight-butterfly", "蓝吊（拟刺尾鲷）", "Coral", "epic", (76, 46), "tang", 0x1A4FD6, 0x458CFF, 0xFFE62E, 0x121C38, "blueTang", {}),
    ("sapphire-tang", "绿裸胸鳝（大海鳗）", "Coral", "epic", (92, 44), "moray", 0x3D9E45, 0x8CD96E, 0x225C29, 0x62BF54, "moray", {"teeth": True}),
    ("coral-crownfish", "黑鳍礁鲨", "Coral", "legendary", (104, 48), "shark", 0x7A8B9C, 0xEBF2F7, 0x141A24, 0x5D6E80, "blacktip", {"teeth": True}),

    # === LEGENDARY WATERS (12) ===
    ("stardust-minnow", "蓝眼灯鱼", "Fantasy", "common", (54, 34), "tetra", 0xE6C76E, 0xFFF5D1, 0x38D6FF, 0xFFE07D, "blueEye", {"glow": 0x38D6FF}),
    ("cloudtail-fish", "蝴蝶锦鲤", "Fantasy", "common", (64, 40), "betta", 0xF2F5FA, 0xFFFFFF, 0xFFD966, 0xDCE8F7, "platinum", {}),
    ("glaze-bubble", "木瓜箱鲀", "Fantasy", "common", (54, 38), "boxfish", 0xFFE038, 0xFFF5A8, 0x1E222B, 0xFFC226, "boxSpots", {}),
    ("laurel-fin", "叶海龙", "Fantasy", "common", (68, 48), "seadragon", 0xC49C38, 0xE6CF75, 0x4AA852, 0x69CC6E, "leafy", {}),
    ("mistlight-tetra", "七彩麒麟鱼", "Fantasy", "common", (60, 38), "goby", 0x1E7AE6, 0xFF8029, 0x2EE68A, 0xFF5C38, "mandarin", {}),
    ("prism-carplet", "地图鱼", "Fantasy", "common", (66, 42), "piranha", 0x2E313B, 0x4A4E5E, 0xFF5226, 0x22252E, "oscar", {}),
    ("starring-butterfly", "红尾鸭嘴鲶", "Fantasy", "rare", (84, 44), "catfish", 0x2E3540, 0xF2F5F7, 0xEB3B2E, 0xFF4F38, "redtailCat", {"whiskers": True}),
    ("aurora-tail", "过背金龙鱼", "Fantasy", "rare", (88, 42), "arowana", 0xE6B02E, 0xFFF2B3, 0xFFDF5C, 0xCC7A1F, "goldArowana", {"whiskers": True, "glow": 0xFFE066}),
    ("dream-betta", "翻车鱼", "Fantasy", "rare", (72, 60), "sunfish", 0x99ADBF, 0xE6EEF5, 0x62778A, 0x7A90A6, "sunfish", {}),
    ("galaxy-arowana", "腔棘鱼（矛尾鱼）", "Fantasy", "epic", (88, 46), "coelacanth", 0x26447D, 0x6B8CC4, 0xDCEBFF, 0x3B5E9E, "coelacanth", {}),
    ("eclipse-ray", "双髻鲨", "Fantasy", "epic", (100, 48), "hammerhead", 0x687E96, 0xE3ECF5, 0x4A5E73, 0x566C82, "hammerhead", {"teeth": True}),
    ("star-dragon-king", "鲸鲨", "Fantasy", "legendary", (112, 52), "whaleshark", 0x24426E, 0xE6F0FA, 0xF5FAFF, 0x365C91, "whaleshark", {"glow": 0xA8E8FF}),
]

def draw_fin_with_rays(img, x0, y0, x1, y1, base_col, ray_col, alpha=240):
    """Draws a shaded triangular/trapezoid fin with distinct 16-bit pixel fin rays."""
    steps = max(4, int(max(abs(x1 - x0), abs(y1 - y0))))
    for s in range(steps + 1):
        t = s / steps
        x = x0 + (x1 - x0) * t
        y = y0 + (y1 - y0) * t
        c = ray_col if (s % 2 == 0) else base_col
        put(img, x, y, (*c, alpha))

def draw_real_fish_frame(spec, frame_idx):
    sid, name, biome, rarity, (W, H), arch, c_body, c_belly, c_acc, c_fin, pat, ex = spec
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    body_c = rgb(c_body)
    body_hi = scale_col(body_c, 1.24)
    body_lo = scale_col(body_c, 0.72)
    belly_c = rgb(c_belly)
    acc_c = rgb(c_acc)
    fin_c = rgb(c_fin)
    fin_ray = scale_col(fin_c, 0.74)
    alpha = ex.get("alpha", 255)
    cx, cy = W * 0.52, H * 0.50

    if frame_idx < 4:
        wag = [0.0, 1.8, 0.0, -1.8][frame_idx]
        bob = [0.0, -0.5, 0.0, 0.5][frame_idx]
        xs = 1.0; special = False
    elif frame_idx in (4, 5):
        wag = 1.0 if frame_idx == 4 else -1.0
        bob = 0.0; xs = 0.72 if frame_idx == 4 else 0.54; special = False
    elif frame_idx == 6:
        wag, bob, xs, special = 0.4, 0.6, 1.0, False
    else:
        wag, bob, xs, special = 2.0, -0.8, 1.03, True
    cy += bob

    if arch in ("shark", "hammerhead", "whaleshark"):
        # Authentic sleek predatory shark anatomy: heterocercal tail, tall dorsal fin, pectoral wings, 5 gill slits
        bl = int(W * 0.62 * xs)
        bh = int(H * (0.30 if arch == "whaleshark" else 0.26))
        bx0 = int(cx - bl * 0.42)
        # Heterocercal shark tail (longer swept upper lobe)
        tl = int(W * 0.22)
        for k in range(tl):
            t = k / max(1, tl - 1)
            tx = bx0 - k
            up_y = cy - bh * 0.15 - t * (bh * 1.15) + wag * t * 1.5
            lo_y = cy + bh * 0.15 + t * (bh * 0.62) + wag * t * 1.5
            for dy in range(int(up_y), int(cy - t * bh * 0.25) + 1):
                c = acc_c if (arch == "shark" and t > 0.65 and dy < up_y + 4) else fin_c
                put(img, tx, dy, c)
            if t < 0.72:
                for dy in range(int(cy + t * bh * 0.15), int(lo_y) + 1):
                    c = acc_c if (arch == "shark" and t > 0.48 and dy > lo_y - 3) else fin_c
                    put(img, tx, dy, c)
        # Tall curved dorsal fin
        for i in range(int(bl * 0.34), int(bl * 0.62)):
            t = max(0.0, min(1.0, (i - bl * 0.34) / max(1, bl * 0.28)))
            fh = int(bh * 0.95 * max(0.0, math.sin(math.pi * (t ** 0.72))))
            for fy in range(fh):
                px = bx0 + i - int(fy * 0.35)
                py = cy - bh * 0.45 - fy
                c = acc_c if (arch == "shark" and fy > fh - 4 and t > 0.25) else (body_hi if fy < fh * 0.4 else fin_c)
                put(img, px, py, c)
        # Fusiform shark body
        for i in range(bl):
            t = i / max(1, bl - 1)
            px = bx0 + i
            prof = (math.sin(math.pi * (0.06 + 0.88 * t)) ** 0.58) * (0.45 + 0.55 * min(1.0, t * 1.9))
            half = max(1.5, bh * 0.5 * prof)
            y0, y1 = int(cy - half), int(cy + half)
            for y in range(y0, y1 + 1):
                v = (y - y0) / max(1, y1 - y0)
                if v > 0.62:
                    c = belly_c
                elif v < 0.22:
                    c = body_lo
                else:
                    c = body_c
                if arch == "whaleshark" and v < 0.60 and ((i % 4 == 0 and y % 3 == 0) or (i % 8 == 0 and v < 0.55)):
                    c = acc_c
                put(img, px, y, c)
        # Hammerhead T-cephalofoil
        hx = bx0 + bl - 2
        if arch == "hammerhead":
            for dy in range(-5, 6):
                for dx in range(-2, 4):
                    put(img, hx + dx, cy - 1 + dy, body_c if abs(dy) < 4 else body_lo)
            put(img, hx + 2, cy - 5, (255, 255, 255))
            put(img, hx + 3, cy - 5, (10, 14, 22))
        else:
            ex_x = int(bx0 + bl * 0.84)
            put(img, ex_x, cy - 2, (255, 255, 255))
            put(img, ex_x + 1, cy - 2, (10, 14, 22))
        # Swept pectoral fin
        for k in range(int(bh * 0.9)):
            px = bx0 + int(bl * 0.62) - k * 0.8
            py = cy + bh * 0.30 + k * 0.85
            for w_f in range(max(1, 5 - k // 3)):
                c = acc_c if (arch == "shark" and k > bh * 0.58) else fin_c
                put(img, px - w_f, py, c)
        # 5 Gill slits
        for g in range(5):
            gx = int(bx0 + bl * 0.64 + g * 2)
            for gy in range(-2, 3):
                put(img, gx, cy + gy, body_lo)
        # Shark mouth + teeth
        if ex.get("teeth"):
            for m in range(6):
                put(img, hx - 3 - m, cy + bh * 0.24, (28, 18, 24))
                if m % 2 == 0:
                    put(img, hx - 3 - m, cy + bh * 0.24 - 1, (250, 252, 255))

    elif arch == "moray":
        # Thick sinuous emerald green moray eel with dorsal crest and predatory open jaws
        length = int(W * 0.78 * xs)
        x0 = cx - length * 0.48
        for i in range(length):
            t = i / max(1, length - 1)
            px = x0 + i
            py = cy + math.sin(t * 5.0 + wag * 0.65) * 4.5
            r = max(2.0, H * 0.17 * (0.45 + 0.55 * math.sin(math.pi * (0.1 + 0.8 * t)) ** 0.5))
            # Continuous dorsal fin crest
            for fy in range(1, 5):
                put(img, px, py - r - fy, fin_c if (i % 2 == 0) else body_hi)
            for dy in range(-int(r), int(r) + 1):
                v = (dy + r) / max(1, 2 * r)
                c = belly_c if v > 0.70 else (body_hi if v < 0.25 else body_c)
                if (i + dy) % 6 == 0 and abs(dy) < r * 0.6:
                    c = acc_c
                put(img, px, py + dy, c)
        hx = x0 + length - 2
        hy = cy + math.sin(5.0 + wag * 0.65) * 4.5
        # Open predatory jaws + teeth
        for j in range(6):
            put(img, hx + j, hy - 3, body_c)
            put(img, hx + j, hy + 3, belly_c)
            if j % 2 == 1:
                put(img, hx + j, hy - 2, (255, 255, 255))
                put(img, hx + j, hy + 2, (255, 255, 255))
        put(img, hx - 1, hy - 2, (255, 240, 90))
        put(img, hx, hy - 2, (12, 16, 22))

    elif arch == "sunfish":
        # Iconic Ocean Sunfish (Mola Mola): huge round disc + symmetrical tall dorsal/anal fins
        rx, ry = W * 0.28 * xs, H * 0.25
        # Tall symmetrical dorsal & anal fins
        for fy in range(int(H * 0.28)):
            w_f = max(2, int(8 * (1 - fy / (H * 0.30))))
            for dx in range(-w_f, w_f + 1):
                c = fin_ray if dx % 2 == 0 else fin_c
                put(img, cx - 5 + dx - fy * 0.18 + wag * 0.3, cy - ry - fy, c)
                put(img, cx - 5 + dx - fy * 0.18 - wag * 0.3, cy + ry + fy, c)
        # Round disc body + scalloped clavus rear edge
        for dy in range(-int(ry), int(ry) + 1):
            for dx in range(-int(rx), int(rx) + 1):
                if (dx * dx) / (rx * rx) + (dy * dy) / (ry * ry) <= 1.0:
                    v = (dy + ry) / (2 * ry)
                    c = belly_c if v > 0.65 else (body_lo if v < 0.22 else body_c)
                    if dx < -rx * 0.65 and (dy % 3 == 0):
                        c = acc_c
                    put(img, cx + dx, cy + dy, c)
        put(img, cx + rx * 0.55, cy - 3, (255, 255, 255))
        put(img, cx + rx * 0.55 + 1, cy - 3, (12, 16, 24))

    elif arch == "seadragon":
        # Ornate Leafy Seadragon with curved body and delicate kelp-leaf appendages
        pts = [(cx - 18 * xs, cy + 5), (cx - 10 * xs, cy + 2), (cx - 2 * xs, cy - 4),
               (cx + 6 * xs, cy - 2), (cx + 12 * xs, cy - 6), (cx + 18 * xs, cy - 5)]
        for i in range(len(pts) - 1):
            x0, y0 = pts[i]; x1, y1 = pts[i + 1]
            for s in range(12):
                t = s / 11.0
                px, py = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t + math.sin(t * 3 + wag) * 0.8
                r = 3 if 1 <= i <= 3 else 1.6
                for dy in range(-int(r), int(r) + 1):
                    for dx in range(-int(r), int(r) + 1):
                        if dx * dx + dy * dy <= r * r:
                            put(img, px + dx, py + dy, body_hi if dy < 0 else body_c)
                if s in (3, 8) and i <= 3:
                    # Leafy kelp fronds sprouting up and down
                    for l in range(8):
                        put(img, px - l * 0.5, py - r - l + wag * 0.4, fin_c if l % 2 == 0 else acc_c)
                        put(img, px - l * 0.5 + 1, py - r - l + wag * 0.4, acc_c)
                        put(img, px - l * 0.4, py + r + l - wag * 0.3, fin_c)
        put(img, cx + 13 * xs, cy - 7, (255, 255, 255))
        put(img, cx + 14 * xs, cy - 7, (12, 16, 24))

    else:
        # High-Craft 16-bit Anatomical Teleost Fish (with scales, gill plate, fin rays, & species-specific silhouettes)
        profiles = {
            "tetra":      (0.46, 0.24, 0.22, 0.30, True),
            "guppy":      (0.36, 0.22, 0.34, 0.42, False),
            "goldfish":   (0.46, 0.38, 0.24, 0.36, False),
            "barb":       (0.46, 0.34, 0.22, 0.32, True),
            "slender":    (0.54, 0.20, 0.20, 0.26, True),
            "discus":     (0.46, 0.56, 0.16, 0.24, False),
            "piranha":    (0.50, 0.42, 0.20, 0.34, True),
            "betta":      (0.36, 0.24, 0.36, 0.48, False),
            "koi":        (0.54, 0.28, 0.24, 0.36, True),
            "gar":        (0.68, 0.20, 0.14, 0.24, False),
            "arapaima":   (0.68, 0.26, 0.16, 0.28, False),
            "clown":      (0.48, 0.34, 0.20, 0.30, False),
            "butterfly":  (0.46, 0.46, 0.16, 0.26, False),
            "cardinal":   (0.40, 0.34, 0.24, 0.36, True),
            "carp":       (0.52, 0.30, 0.22, 0.32, True),
            "goby":       (0.50, 0.24, 0.22, 0.26, False),
            "puffer":     (0.48, 0.44, 0.18, 0.24, False),
            "lionfish":   (0.42, 0.32, 0.24, 0.36, False),
            "tang":       (0.52, 0.42, 0.20, 0.32, False),
            "boxfish":    (0.46, 0.38, 0.18, 0.22, False),
            "catfish":    (0.56, 0.26, 0.22, 0.34, True),
            "arowana":    (0.66, 0.24, 0.16, 0.26, False),
            "coelacanth": (0.56, 0.32, 0.22, 0.36, False),
        }
        bl_f, bh_f, tl_f, ts_f, forked = profiles.get(arch, (0.48, 0.30, 0.22, 0.30, True))
        bl = max(14, int(W * bl_f * xs))
        bh = max(9, int(H * bh_f))
        tl = max(5, int(W * tl_f * (0.75 if xs < 0.8 else 1.0)))
        ts = max(4, int(H * ts_f * (1.12 if special else 1.0)))
        bx0 = int(cx - bl * 0.34)

        # 1. Caudal (Tail) Fin with crisp 16-bit fin rays
        for k in range(tl):
            t = k / max(1, tl - 1)
            tx = bx0 - k
            sp = max(1, int(1.5 + ts * (t ** 0.82)))
            w_off = wag * t * 1.4
            for dy in range(-sp, sp + 1):
                if forked and abs(dy) < int(sp * 0.36 * t):
                    continue
                is_ray = (abs(dy) % 2 == 0)
                if pat == "guppyFan":
                    c = acc_c if (k > tl * 0.45 and is_ray) else fin_c
                elif pat == "blueTang":
                    c = acc_c if is_ray else scale_col(acc_c, 0.82)
                elif pat == "redtailCat":
                    c = acc_c if is_ray else fin_c
                else:
                    c = fin_ray if is_ray else fin_c
                put(img, tx, cy + dy + w_off, (*c, min(255, alpha)))

        # 2. Dorsal & Anal Fins with fin rays (omitted on Ranchu goldfish which famously has no dorsal fin!)
        if arch != "goldfish":
            dorsal_h = int(bh * (0.75 if arch in ("betta", "lionfish", "cardinal", "butterfly", "discus") else 0.42))
            if special:
                dorsal_h += 2
            for i in range(int(bl * 0.14), int(bl * 0.76)):
                t = (i - bl * 0.14) / max(1, bl * 0.62)
                px = bx0 + i
                prof = math.sin(math.pi * (0.10 + 0.80 * ((i) / max(1, bl)))) ** 0.55
                half = bh * 0.5 * prof
                h_cur = int(dorsal_h * max(0.0, math.sin(math.pi * t)) ** 0.65)
                if arch == "lionfish":
                    if i % 3 != 0:
                        h_cur = h_cur // 2
                    else:
                        h_cur += 5
                elif arch == "goby" and pat == "firefish" and 0.45 < t < 0.65:
                    h_cur += 7  # Tall firefish antenna dorsal fin!
                for fy in range(1, max(1, h_cur) + 1):
                    c = fin_ray if (i % 2 == 0) else fin_c
                    if arch == "lionfish" and fy % 3 == 0:
                        c = belly_c
                    put(img, px, cy - half - fy + wag * 0.2, (*c, 235))
                    if arch in ("betta", "discus", "butterfly", "cardinal", "lionfish", "coelacanth"):
                        put(img, px, cy + half + fy * 0.78 - wag * 0.2, (*c, 230))

        # 3. Main Body with anatomical contour, curved pixel scales, & distinct gill plate
        gill_x = int(bx0 + bl * 0.68)
        for i in range(bl):
            t = i / max(1, bl - 1)
            px = bx0 + i
            if arch == "boxfish":
                prof = 0.88 if 0.10 < t < 0.90 else 0.62
            elif arch in ("discus", "butterfly"):
                prof = math.sin(math.pi * t) ** 0.68
            elif arch == "gar":
                prof = (0.32 if t > 0.72 else 0.92 * math.sin(math.pi * (0.08 + 0.84 * t)) ** 0.45)
            elif arch == "piranha":
                prof = (math.sin(math.pi * (0.06 + 0.88 * t)) ** 0.52) * (0.65 + 0.35 * min(1.0, t * 1.5))
            else:
                prof = (math.sin(math.pi * (0.08 + 0.84 * t)) ** 0.52) * (0.55 + 0.45 * min(1.0, t * 1.7))
            half = max(1.5, bh * 0.5 * prof)
            y0, y1 = int(round(cy - half)), int(round(cy + half))
            for y in range(y0, y1 + 1):
                v = (y - y0) / max(1, y1 - y0)
                # Base 4-stop shading (top highlight, midtone, lower shadow, belly)
                if v < 0.18:
                    c = body_lo
                elif v < 0.34:
                    c = body_hi
                elif v > 0.68:
                    c = belly_c
                else:
                    c = body_c

                # Curved 16-bit overlapping pixel scales on trunk (behind gill plate!)
                if 0.14 < t < 0.66 and 0.18 < v < 0.76 and arch not in ("puffer", "boxfish", "catfish"):
                    sx = (px + (y // 3) * 2) % 4
                    sy = y % 3
                    if sx == 0 and sy in (0, 1):
                        c = scale_col(c, 0.76)

                # Species-specific real-world markings
                if pat == "neonTetra":
                    if 0.24 < v < 0.44: c = acc_c
                    elif t < 0.55 and v >= 0.44 and v < 0.74: c = fin_c
                elif pat == "tigerBars" and (0.18 < t < 0.28 or 0.40 < t < 0.50 or 0.62 < t < 0.70 or 0.78 < t < 0.85):
                    c = acc_c
                elif pat == "zebraStripes" and (y % 3 == 0) and v < 0.76:
                    c = acc_c
                elif pat == "discusWaves" and ((int(t * 14 + math.sin(v * 9) * 1.4)) % 3 == 0):
                    c = acc_c if v > 0.5 else fin_c
                elif pat == "piranha":
                    if v > 0.50: c = belly_c
                    elif (px + y) % 5 == 0 and v < 0.45: c = acc_c
                elif pat == "kohakuKoi" and ((0.18 < t < 0.44 and v < 0.58) or (0.56 < t < 0.78 and v < 0.52)):
                    c = acc_c
                elif pat == "garSpots" and ((px * 3 + y * 5) % 11 < 2) and v < 0.65:
                    c = acc_c
                elif pat == "arapaima" and t < 0.44 and v > 0.25 and ((px + y) % 3 == 0):
                    c = acc_c
                elif pat == "clownBands" and (0.20 < t < 0.30 or 0.48 < t < 0.60 or 0.74 < t < 0.82):
                    c = acc_c if (0.22 < t < 0.28 or 0.50 < t < 0.58 or 0.76 < t < 0.80) else (20, 16, 18)
                elif pat == "longnose" and 0.68 < t < 0.82:
                    c = acc_c
                elif pat == "banggai" and (0.22 < t < 0.32 or 0.50 < t < 0.60 or 0.74 < t < 0.82):
                    c = acc_c
                elif pat == "firefish" and t < 0.45:
                    c = mix_col(acc_c, body_c, t / 0.45)
                elif pat == "flameBars" and (0.28 < t < 0.36 or 0.46 < t < 0.54 or 0.64 < t < 0.70):
                    c = acc_c
                elif pat == "pufferSpots" and ((px * 2 + y * 3) % 9 < 2) and v < 0.65:
                    c = acc_c
                elif pat == "lionStripes" and (i % 4 < 2):
                    c = belly_c if (i % 8 < 4) else acc_c
                elif pat == "blueTang" and ((t > 0.42 and v < 0.42) or (0.26 < t < 0.48 and 0.36 < v < 0.66)):
                    c = fin_c
                elif pat == "boxSpots" and ((px % 5 == 0) and (y % 4 == 0)):
                    c = acc_c
                elif pat == "mandarin" and ((int(px * 0.5 + math.sin(y * 0.7) * 2)) % 3 == 0):
                    c = acc_c if (y % 4 < 2) else belly_c
                elif pat == "oscar" and ((0.25 < t < 0.68 and 0.25 < v < 0.75 and (px + y) % 4 < 2) or (0.12 < t < 0.22 and abs(v - 0.5) < 0.16)):
                    c = acc_c
                elif pat == "redtailCat":
                    c = body_c if v < 0.50 else belly_c
                elif pat == "goldArowana" and (px % 4 == 0 or y % 3 == 0) and v < 0.75:
                    c = acc_c
                elif pat == "coelacanth" and ((px * 3 + y * 2) % 10 == 0):
                    c = acc_c
                elif pat == "ranchu" and (t > 0.62 or (0.25 < t < 0.50 and v < 0.55)):
                    c = body_c if t > 0.72 else acc_c

                # Curved dark gill plate (operculum)
                if px == gill_x and 0.22 < v < 0.78:
                    c = scale_col(c, 0.52)
                elif px == gill_x + 1 and 0.28 < v < 0.72:
                    c = scale_col(c, 1.15)
                put(img, px, y, (*c, alpha))

        # 4. Pectoral side fin (overlaps body right behind gill!)
        for k in range(5):
            put(img, gill_x - 2 - k, cy + 2 + k // 2, (*fin_c, 225))
            put(img, gill_x - 2 - k, cy + 3 + k // 2, (*fin_ray, 225))

        # 5. Predatory teeth, whiskers, & expressive multi-pixel eye
        hx = bx0 + bl - 2
        if ex.get("teeth"):
            for m in range(5):
                put(img, hx - m, cy + 2, (28, 16, 20))
                if m % 2 == 0:
                    put(img, hx - m, cy + 1, (255, 255, 255))
        if ex.get("whiskers"):
            for k in range(7):
                put(img, hx + 1 + k, cy + 2 + k * 0.45, (*belly_c, 235))
                if arch == "catfish":
                    put(img, hx + k, cy - 1 + k * 0.3, (*belly_c, 220))
        eye_x = int(bx0 + bl * 0.80)
        eye_y = int(cy - bh * 0.14)
        put(img, eye_x - 1, eye_y, (255, 255, 255))
        put(img, eye_x, eye_y, (12, 16, 26))
        put(img, eye_x - 1, eye_y + 1, (220, 235, 250))
        put(img, eye_x, eye_y + 1, (12, 16, 26))
        if pat == "blueEye":
            put(img, eye_x - 1, eye_y, (60, 220, 255))

    add_outline(img, darken=0.25)

    if special and ex.get("glow"):
        gc = rgb(ex["glow"])
        for sx, sy in [(W * 0.22, H * 0.20), (W * 0.78, H * 0.18), (W * 0.60, H * 0.82)]:
            put(img, sx, sy, (*gc, 240))
            for ddx, ddy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                put(img, sx + ddx, sy + ddy, (*gc, 125))
    return img

def generate_all_fish(manifest):
    previews = []
    # 1. Freshwater, Coral, Legendary (36 real-world handcrafted high-detail fish)
    for spec in HANDCRAFT_FISH:
        sid, name, biome, rarity, (W, H), *_ = spec
        out_dir = RES / "Fish" / biome
        out_dir.mkdir(parents=True, exist_ok=True)
        sheet = Image.new("RGBA", (W * 8, H), (0, 0, 0, 0))
        for f in range(8):
            frame = draw_real_fish_frame(spec, f)
            sheet.paste(frame, (f * W, 0))
            if f == 0:
                previews.append((name, rarity, biome, frame))
        rel = f"Fish/{biome}/fish_{sid}.png"
        sheet.save(RES / rel)
        manifest["assets"].append({
            "assetID": f"fish.{sid}",
            "kind": "fish",
            "speciesID": sid,
            "biome": biome.lower() if biome != "DeepSea" else "deep",
            "rarity": rarity,
            "path": rel,
            "width": W * 8,
            "height": H,
            "frameWidth": W,
            "frameHeight": H,
            "frames": 8,
            "frameDuration": 0.14,
            "anchor": [0.5, 0.5],
            "scale": 1.0,
        })
    # 2. Deep Sea (12 AI-generated real-world fish sprites!)
    extract_ai_deep_sea_fish(manifest, previews)

    # Contact sheet of all 48 fish (8 cols x 6 rows)
    cell_w, cell_h = 122, 76
    board = Image.new("RGBA", (cell_w * 8, cell_h * 6), (10, 20, 36, 255))
    draw = ImageDraw.Draw(board)
    for idx, (name, rarity, biome, frame) in enumerate(previews):
        col_i, row_i = idx % 8, idx // 8
        ox, oy = col_i * cell_w, row_i * cell_h
        rc = {"common": (160, 185, 205), "rare": (94, 180, 255), "epic": (194, 124, 255), "legendary": (255, 201, 77)}[rarity]
        draw.rectangle([ox + 3, oy + 3, ox + cell_w - 4, oy + cell_h - 4], fill=(16, 36, 62, 255), outline=rc)
        fw, fh = frame.size
        board.alpha_composite(frame, (ox + (cell_w - fw) // 2, oy + (cell_h - fh) // 2))
    PREVIEW.mkdir(parents=True, exist_ok=True)
    board.save(PREVIEW / "fish_48_overview.png")

# ---------------------------------------------------------------------------
# 4 LAYERED 320x160 ECOSYSTEM BACKGROUNDS (2 AI-Generated + 2 Rich Layered 16-bit)
# ---------------------------------------------------------------------------
def process_ai_bg(src_path, W, H):
    """Crops 16:9 AI pixel art to 2:1 and downsamples cleanly to crisp 16-bit resolution."""
    im = Image.open(src_path).convert("RGBA")
    sw, sh = im.size
    target_h = int(sw / 2.0)
    top = max(0, (sh - target_h) // 2)
    cropped = im.crop((0, top, sw, min(sh, top + target_h)))
    # Box/lanczos downscale to 320x160 then mild palette quantization for crisp 16-bit feel
    small = cropped.resize((W, H), Image.Resampling.LANCZOS).quantize(colors=96, method=Image.Quantize.FASTOCTREE).convert("RGBA")
    return small

def synthesize_coral_bg(W, H):
    """Crafts a rich 16-bit tropical coral reef background by transforming green flora to reef corals while keeping turquoise water intact."""
    fw_path = SRC / "freshwater_bg.jpg"
    base = process_ai_bg(fw_path, W, H).transpose(Image.Transpose.FLIP_LEFT_RIGHT) if fw_path.exists() else Image.new("RGBA", (W, H), (22, 110, 150, 255))
    out = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    bpx, opx = base.load(), out.load()
    for y in range(H):
        for x in range(W):
            r, g, b, _ = bpx[x, y]
            # True green foliage has G significantly higher than BOTH R and B (turquoise water has B >= G!)
            greenness = g - max(r, b)
            is_sand = (y > H * 0.72 and r > 140 and g > 110 and r > b + 35)
            is_wood = (not is_sand and r > b + 18 and r > g - 12 and y > H * 0.32)
            if greenness > 14 and y > H * 0.06:
                # Smoothly map green plants into pink/coral-red/violet reef corals based on x position
                lum = (r * 0.25 + g * 0.6 + b * 0.15) / 255.0
                wave_t = (math.sin(x * 0.065 + y * 0.02) + 1.0) * 0.5
                c_pink = mix_col((135, 28, 78), (255, 118, 162), min(1.0, lum * 1.35))
                c_orange = mix_col((158, 54, 24), (255, 168, 72), min(1.0, lum * 1.35))
                c = mix_col(c_pink, c_orange, wave_t)
            elif is_wood:
                # Driftwood -> purple-rose coral reef arch rock
                lum = (r + g + b) / (3.0 * 255.0)
                c = mix_col((58, 36, 78), (168, 102, 148), min(1.0, lum * 1.25))
            elif is_sand:
                # Golden river sand -> bright cream-white coral sand
                lum = (r + g + b) / (3.0 * 255.0)
                c = mix_col((198, 172, 132), (255, 244, 210), min(1.0, lum * 1.12))
            else:
                # Water and grey rocks: shift slightly warmer turquoise-sapphire
                c = (min(255, int(r * 0.95 + 8)), min(255, int(g * 1.02)), min(255, int(b * 1.08 + 10)))
            opx[x, y] = (*c, 255)
    return out.quantize(colors=96, method=Image.Quantize.FASTOCTREE).convert("RGBA")

def synthesize_deep_bg(W, H):
    """Crafts a rich 16-bit deep-sea bioluminescent abyss background preserving full architectural & rock detail."""
    fn_path = SRC / "fantasy_bg.jpg"
    base = process_ai_bg(fn_path, W, H).transpose(Image.Transpose.FLIP_LEFT_RIGHT) if fn_path.exists() else Image.new("RGBA", (W, H), (8, 18, 38, 255))
    out = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    bpx, opx = base.load(), out.load()
    rng = random.Random(90210)
    for y in range(H):
        wy = y / max(1, H - 1)
        for x in range(W):
            r, g, b, _ = bpx[x, y]
            # Smooth continuous palette transform: preserve all stone arch shading, shift water to abyssal midnight blue,
            # and shift warm gold crystals to deep-sea bioluminescent cyan & electric blue!
            if r > g + 15 and g > 90:
                # Golden crystal -> bioluminescent electric blue/violet crystal
                c = (int(b * 0.55), min(255, int(g * 1.15)), min(255, int(r * 1.15)))
            else:
                depth_darken = 0.62 - 0.18 * wy
                nr = int(r * depth_darken * 0.55)
                ng = int(g * (0.78 if g > b else depth_darken * 0.85))
                nb = min(255, int(b * 0.88 + g * 0.18))
                c = (max(4, nr), max(8, ng), max(18, nb))
            opx[x, y] = (*c, 255)
    for _ in range(45):
        gx, gy = rng.randint(6, W - 6), rng.randint(10, H - 18)
        gc = (76, 247, 255, 210) if rng.random() < 0.7 else (168, 118, 255, 200)
        put(out, gx, gy, gc)
    return out.quantize(colors=96, method=Image.Quantize.FASTOCTREE).convert("RGBA")

def generate_ecosystems(manifest):
    W, H = 320, 160
    out_dir = RES / "Ecosystems"
    out_dir.mkdir(parents=True, exist_ok=True)
    overview = Image.new("RGBA", (W * 2 + 12, H * 2 + 12), (8, 16, 28, 255))

    ai_bgs = {"freshwater": SRC / "freshwater_bg.jpg", "fantasy": SRC / "fantasy_bg.jpg"}

    for bi, bid in enumerate(["freshwater", "coral", "deep", "fantasy"]):
        mid = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        fg = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        if bid in ai_bgs and ai_bgs[bid].exists():
            far = process_ai_bg(ai_bgs[bid], W, H)
        elif bid == "coral":
            far = synthesize_coral_bg(W, H)
        else:
            far = synthesize_deep_bg(W, H)

        for layer_name, img in (("far", far), ("mid", mid), ("fg", fg)):
            rel = f"Ecosystems/{bid}_{layer_name}.png"
            img.save(RES / rel)
            manifest["assets"].append({
                "assetID": f"biome.{bid}.{layer_name}",
                "kind": "ecosystem",
                "biome": bid,
                "layer": layer_name,
                "path": rel,
                "width": W,
                "height": H,
                "frames": 1,
                "frameDuration": 0,
                "anchor": [0.0, 0.0],
                "scale": 1.0,
            })
        comp = far.copy(); comp.alpha_composite(mid); comp.alpha_composite(fg)
        overview.paste(comp, ((bi % 2) * (W + 8) + 2, (bi // 2) * (H + 8) + 2))
    overview.save(PREVIEW / "ecosystems_4_overview.png")

# ---------------------------------------------------------------------------
# 32 HIGH-DETAIL 44x44 DECORATIONS (4 Biomes × 8)
# ---------------------------------------------------------------------------
DECO_SPECS = [
    ("fw-vallisneria", "苦草丛", "freshwater", "plant", 0x2A8F4A, 0x62E082, 0),
    ("fw-anubias", "水榕石", "freshwater", "bush", 0x267545, 0x56C775, 5),
    ("fw-driftwood", "沉木枝", "freshwater", "wood", 0x7A4B2A, 0xB37B4E, 8),
    ("fw-moss-rock", "青苔溪石", "freshwater", "rock", 0x5A6B78, 0x52C264, 6),
    ("fw-stone-cave", "溪石洞穴", "freshwater", "cave", 0x667785, 0x8C9EAA, 12),
    ("fw-lotus-pad", "睡莲叶", "freshwater", "lotus", 0x35A35E, 0xFF94BA, 15),
    ("fw-bamboo", "水竹林", "freshwater", "bamboo", 0x45A854, 0x94F59C, 10),
    ("fw-lantern-stone", "石灯笼", "freshwater", "lantern", 0x7D8C99, 0xFFE680, 20),
    ("co-staghorn", "鹿角珊瑚", "coral", "coralBranch", 0xFF6382, 0xFFB0C0, 0),
    ("co-brain", "脑纹珊瑚", "coral", "brain", 0xFF943D, 0xFFD97D, 8),
    ("co-sea-fan", "紫海扇", "coral", "fan", 0xA85CE6, 0xE6BAFF, 10),
    ("co-anemone", "海葵花", "coral", "anemone", 0xFF52C8, 0xFFE675, 12),
    ("co-giant-clam", "珍珠巨蚌", "coral", "clam", 0xD47A8A, 0xFFF9E0, 15),
    ("co-kelp", "黄金海藻", "coral", "plant", 0xD9A32E, 0xFFE675, 6),
    ("co-reef-arch", "珊瑚礁拱门", "coral", "cave", 0xB86278, 0xE08FA3, 18),
    ("co-starfish-rock", "海星礁石", "coral", "starRock", 0x7A7085, 0xFF5E45, 12),
    ("dp-glow-kelp", "荧光海带", "deep", "plant", 0x22B5D4, 0x80FAFF, 0),
    ("dp-vent", "深海热泉", "deep", "vent", 0x3B465E, 0xFF783D, 12),
    ("dp-tube-worms", "发光管虫", "deep", "anemone", 0x5275FF, 0x8CF7FF, 10),
    ("dp-abyss-crystal", "深渊蓝晶", "deep", "crystal", 0x2E82FF, 0x94F7FF, 16),
    ("dp-sunken-anchor", "沉船铁锚", "deep", "anchor", 0x5C6E82, 0x94A8BF, 18),
    ("dp-jelly-bell", "灯笼水母柱", "deep", "lantern", 0x6B5CE6, 0xB5A8FF, 15),
    ("dp-basalt-cave", "玄武岩洞", "deep", "cave", 0x364054, 0x566480, 14),
    ("dp-glow-mushroom", "荧光海菌", "deep", "bush", 0x228F88, 0x70F7DC, 12),
    ("fn-aurora-crystal", "极光晶簇", "fantasy", "crystal", 0x70F7D4, 0xFF8CE6, 0),
    ("fn-moon-arch", "海底古堡", "fantasy", "castle", 0x6B758A, 0x9BA6BD, 18),
    ("fn-star-lotus", "星辉睡莲", "fantasy", "lotus", 0x6E66FF, 0xFFE678, 14),
    ("fn-float-lantern", "星海浮灯", "fantasy", "lantern", 0x9970FF, 0xFFF299, 20),
    ("fn-prism-coral", "棱镜珊瑚", "fantasy", "coralBranch", 0x62E8FF, 0xFF94E8, 16),
    ("fn-cloud-kelp", "云雾水草", "fantasy", "plant", 0x8FC0FF, 0xFFFFFF, 10),
    ("fn-rune-stone", "星纹符石", "fantasy", "starRock", 0x4A508C, 0x7CF7FF, 15),
    ("fn-nebula-shell", "海盗宝箱", "fantasy", "chest", 0x8C5426, 0xFFE052, 22),
]

def draw_deco(spec):
    did, name, biome, shape, c1, c2, cost = spec
    W, H = 44, 44
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    p1, p2 = rgb(c1), rgb(c2)
    p1_hi, p1_lo = scale_col(p1, 1.28), scale_col(p1, 0.68)
    cx, base = W // 2, H - 3

    if shape == "castle":
        # Sunken stone castle with twin battlements & arched gate (inspired by user's reference!)
        for bx, bw, bh in [(cx - 14, 9, 24), (cx - 5, 10, 18), (cx + 5, 9, 24)]:
            for y in range(base - bh, base + 1):
                for x in range(bx, bx + bw):
                    brick = p1_lo if ((y % 4 == 0) or ((x + (y // 4) * 3) % 5 == 0)) else (p1_hi if x < bx + 3 else p1)
                    put(img, x, y, brick)
            # Battlement merlons
            for mx in range(bx, bx + bw, 3):
                for my in range(3):
                    put(img, mx, base - bh - my, p2); put(img, mx + 1, base - bh - my, p1_hi)
        # Arched dark gate
        for dy in range(-9, 1):
            for dx in range(-4, 5):
                if dx * dx / 16.0 + (dy + 2) ** 2 / 49.0 <= 1.0:
                    put(img, cx + dx, base + dy, (18, 24, 38))
    elif shape == "chest":
        # Open pirate treasure chest overflowing with gold coins!
        for y in range(base - 14, base + 1):
            for x in range(cx - 12, cx + 13):
                c = p1_lo if (y % 4 == 0) else (p1_hi if y < base - 10 else p1)
                if abs(x - cx) in (10, 11) or y in (base - 14, base):
                    c = (110, 118, 132)
                put(img, x, y, c)
        # Overflowing gold coins & lid
        for dy in range(-8, 1):
            w_g = 11 - abs(dy) // 2
            for dx in range(-w_g, w_g + 1):
                put(img, cx + dx, base - 13 + dy, scale_col(p2, 1.15) if (dx + dy) % 2 == 0 else scale_col(p2, 0.85))
        # Gold lock plate
        for dy in range(-3, 2):
            for dx in range(-2, 3):
                put(img, cx + dx, base - 10 + dy, p2)
    elif shape == "cave":
        # Layered cracked stone arch
        for dy in range(-24, 1):
            for dx in range(-18, 19):
                outer = (dx * dx) / 324.0 + (dy * dy) / 576.0 <= 1.0
                inner = (dx * dx) / 81.0 + ((dy + 2) ** 2) / 196.0 <= 1.0 and dy > -14
                if outer and not inner:
                    c = p2 if dy < -15 else (p1_hi if dx < -4 else (p1_lo if (dx + dy) % 7 == 0 else p1))
                    put(img, cx + dx, base + dy, c)
                elif inner:
                    put(img, cx + dx, base + dy, (14, 22, 36, 210))
    elif shape == "clam":
        # Open scalloped pearl clam shell with gleaming pearl
        for dy in range(-12, 1):
            for dx in range(-14, 15):
                if (dx * dx) / 196.0 + (dy * dy) / 144.0 <= 1.0:
                    ridge = p1_hi if (abs(dx) % 4 < 2) else p1
                    put(img, cx + dx, base + dy, ridge)
        for dy in range(-10, -2):
            for dx in range(-11, 12):
                if (dx * dx) / 121.0 + ((dy + 6) ** 2) / 25.0 <= 1.0:
                    put(img, cx + dx, base - 8 + dy, scale_col(p1, 1.32))
        for dy in range(-4, 2):
            for dx in range(-4, 5):
                if dx * dx + dy * dy <= 16:
                    put(img, cx + dx, base - 7 + dy, (255, 255, 255) if (dx < 0 and dy < -1) else p2)
    elif shape == "plant":
        for bx in (cx - 10, cx - 4, cx + 2, cx + 8):
            h = 24 + (bx % 9)
            for dy in range(h):
                x = bx + int(math.sin(dy * 0.22 + bx) * 2.5)
                put(img, x, base - dy, p1_lo); put(img, x + 1, base - dy, p1); put(img, x + 2, base - dy, p2 if dy % 3 == 0 else p1_hi)
    elif shape == "bush":
        for rx, ry, r in [(cx - 7, base - 7, 8), (cx + 7, base - 7, 8), (cx, base - 13, 10)]:
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    if dx * dx + dy * dy <= r * r:
                        c = p2 if dy < -3 else (p1_lo if dy > 4 else p1)
                        put(img, rx + dx, ry + dy, c)
    elif shape == "wood":
        for i in range(30):
            x = 7 + i
            y = base - 5 - int(math.sin(i * 0.11) * 11)
            for t in range(-3, 4):
                c = p2 if t < -1 else (p1_lo if t > 1 else p1)
                put(img, x, y + t, c)
            if i == 16:
                for b in range(12):
                    put(img, x + b, y - b, p2); put(img, x + b, y - b + 1, p1); put(img, x + b, y - b + 2, p1_lo)
    elif shape in ("rock", "starRock"):
        for dy in range(-18, 1):
            for dx in range(-16, 17):
                if (dx * dx) / 256.0 + (dy * dy) / 324.0 <= 1.0:
                    c = p2 if (shape == "rock" and dy < -9) else (p1_hi if dx < -3 and dy < -5 else (p1_lo if (dx + dy) % 8 == 0 else p1))
                    put(img, cx + dx, base + dy, c)
        if shape == "starRock":
            for dx, dy in [(0, -10), (-4, -7), (4, -7), (-3, -3), (3, -3), (0, -7), (-1, -7), (1, -7)]:
                put(img, cx + dx, base + dy, p2); put(img, cx + dx, base + dy + 1, p2)
    elif shape == "lotus":
        for dy in range(-5, 6):
            for dx in range(-15, 16):
                if (dx * dx) / 225.0 + (dy * dy) / 25.0 <= 1.0:
                    put(img, cx + dx, base - 6 + dy, p1_hi if dy < 0 else p1)
        for dy in range(-10, 1):
            w_p = max(1, 9 - abs(dy + 5))
            for dx in range(-w_p, w_p + 1):
                put(img, cx + dx, base - 9 + dy, scale_col(p2, 1.15) if dy < -5 else p2)
    elif shape == "bamboo":
        for bx in (cx - 8, cx - 1, cx + 6):
            for dy in range(32):
                c = p2 if dy % 7 == 0 else (p1_hi if dy % 7 == 1 else p1)
                put(img, bx, base - dy, p1_lo); put(img, bx + 1, base - dy, c); put(img, bx + 2, base - dy, p1_hi)
    elif shape == "lantern":
        for dy in range(22):
            for dx in (-2, -1, 0, 1, 2):
                put(img, cx + dx, base - dy, p1_hi if dx < 0 else p1_lo)
        for dy in range(-12, -2):
            for dx in range(-6, 7):
                put(img, cx + dx, base - 15 + dy, p2 if abs(dx) <= 4 and -10 <= dy <= -4 else p1)
        for dx in range(-10, 11):
            put(img, cx + dx, base - 28, p1_hi); put(img, cx + dx, base - 27, p1_lo)
    elif shape == "coralBranch":
        for branch in (-11, -4, 3, 11):
            for dy in range(26):
                x = cx + int(branch * (dy / 22.0)) + int(math.sin(dy * 0.3) * 1.2)
                put(img, x - 1, base - dy, p1_lo); put(img, x, base - dy, p1); put(img, x + 1, base - dy, p2 if dy > 16 else p1_hi)
    elif shape == "brain":
        for dy in range(-15, 1):
            for dx in range(-15, 16):
                if dx * dx + dy * dy <= 225:
                    put(img, cx + dx, base + dy, p2 if (dx + dy) % 4 == 0 else (p1_hi if dy < -8 else p1))
    elif shape == "fan":
        for dy in range(28):
            sp = int(dy * 0.68)
            for dx in range(-sp, sp + 1):
                if (dx + dy) % 3 == 0 or abs(dx) == sp:
                    put(img, cx + dx, base - dy, p2 if dy > 18 else p1)
    elif shape == "anemone":
        for dx in range(-10, 11):
            for dy in range(-6, 1):
                put(img, cx + dx, base + dy, p1_hi if dy < -3 else p1)
        for t in range(-9, 10, 2):
            for dy in range(18):
                put(img, cx + t + int(math.sin(dy * 0.35 + t) * 2), base - 6 - dy, p2 if dy > 12 else p1)
    elif shape == "crystal":
        for ox, ch, cw in [(-9, 20, 4), (0, 32, 5), (9, 23, 4)]:
            for dy in range(ch):
                w_c = max(1, cw - dy // 8)
                for dx in range(-w_c, w_c + 1):
                    put(img, cx + ox + dx, base - dy, p2 if dx >= 0 else p1)
    elif shape == "vent":
        for dy in range(26):
            w_v = max(4, 12 - dy // 3)
            for dx in range(-w_v, w_v + 1):
                put(img, cx + dx, base - dy, p2 if (dy > 20 and abs(dx) <= 3) else (p1_hi if dx < -2 else p1))
    elif shape == "anchor":
        for dy in range(30):
            put(img, cx - 1, base - dy, p1_lo); put(img, cx, base - dy, p1); put(img, cx + 1, base - dy, p2)
        for dx in range(-9, 10):
            put(img, cx + dx, base - 22, p1); put(img, cx + dx, base - 21, p1_lo)
        for dx in range(-11, 12):
            y = base - 2 - (abs(dx) * abs(dx)) // 14
            put(img, cx + dx, y, p1); put(img, cx + dx, y - 1, p2)

    add_outline(img, darken=0.35)
    return img

def generate_decorations(manifest):
    board = Image.new("RGBA", (52 * 8, 52 * 4), (10, 20, 36, 255))
    for idx, spec in enumerate(DECO_SPECS):
        did, name, biome, shape, c1, c2, cost = spec
        out_dir = RES / "Decorations" / biome
        out_dir.mkdir(parents=True, exist_ok=True)
        img = draw_deco(spec)
        rel = f"Decorations/{biome}/deco_{did}.png"
        img.save(RES / rel)
        manifest["assets"].append({
            "assetID": f"deco.{did}",
            "kind": "decoration",
            "decorationID": did,
            "biome": biome,
            "path": rel,
            "width": 44,
            "height": 44,
            "frames": 1,
            "frameDuration": 0,
            "anchor": [0.5, 0.0],
            "scale": 1.0,
        })
        board.alpha_composite(img, ((idx % 8) * 52 + 4, (idx // 8) * 52 + 4))
    board.save(PREVIEW / "decorations_32_overview.png")

# ---------------------------------------------------------------------------
# 4 RARITY EGGS, 13 CONTAINERS, 8 ORIGINAL WAV SFX
# ---------------------------------------------------------------------------
def generate_eggs(manifest):
    out_dir = RES / "Eggs"
    out_dir.mkdir(parents=True, exist_ok=True)
    egg_themes = [
        ("common",    0xFFFDF5, 0xE8DEC8, 0x6FD3F5),
        ("rare",      0xE3F5FF, 0x9AD2F5, 0x3B96FF),
        ("epic",      0xF5E8FF, 0xC99EFF, 0xA84EFF),
        ("legendary", 0xFFF8D6, 0xFFD966, 0xFF9B26),
    ]
    W, H = 24, 28
    board = Image.new("RGBA", (W * 4 + 16, H * 4 + 16), (10, 20, 36, 255))
    cracks = [[], [(11, 11), (12, 12), (11, 13)], [(9, 12), (10, 11), (13, 13), (14, 12), (12, 14)],
              [(7, 13), (8, 12), (15, 13), (16, 14), (11, 16), (10, 9), (14, 10)]]
    for ei, (rarity, hi, lo, acc) in enumerate(egg_themes):
        sheet = Image.new("RGBA", (W * 4, H), (0, 0, 0, 0))
        for stage in range(4):
            f = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            for y in range(2, H - 2):
                t = (y - 2) / float(H - 5)
                half = 9.5 * math.sqrt(max(0, math.sin(math.pi * (0.04 + 0.92 * t)))) * (0.76 + 0.24 * t)
                x0, x1 = int(round(W / 2 - half)), int(round(W / 2 + half)) - 1
                for x in range(x0, x1 + 1):
                    # Curved elliptical specular highlight on upper-left + soft lower-right shadow
                    d_hi = ((x - W * 0.36) / 4.8) ** 2 + ((y - H * 0.34) / 6.2) ** 2
                    d_lo = ((x - W * 0.64) / 6.5) ** 2 + ((y - H * 0.68) / 7.5) ** 2
                    if d_hi <= 1.0:
                        col = rgb(hi)
                    elif d_lo <= 1.0:
                        col = scale_col(rgb(lo), 0.86)
                    else:
                        col = mix_col(rgb(hi), rgb(lo), 0.65)
                    put(f, x, y, col)
            for sx, sy in [(8, 9), (15, 11), (10, 17), (16, 19), (7, 15), (13, 7)]:
                put(f, sx, sy, rgb(acc))
                if rarity in ("epic", "legendary"):
                    put(f, sx + 1, sy, rgb(acc))
            add_outline(f, darken=0.4)
            for s in range(stage + 1):
                for cx_p, cy_p in cracks[s]:
                    put(f, cx_p, cy_p, (45, 36, 28, 255))
            sheet.paste(f, (stage * W, 0))
        rel = f"Eggs/egg_{rarity}.png"
        sheet.save(RES / rel)
        manifest["assets"].append({
            "assetID": f"egg.{rarity}", "kind": "egg", "rarity": rarity, "path": rel,
            "width": W * 4, "height": H, "frameWidth": W, "frameHeight": H, "frames": 4, "frameDuration": 0.25, "anchor": [0.5, 0.5], "scale": 1.0,
        })
        board.alpha_composite(sheet, (8, ei * (H + 2) + 4))
    board.save(PREVIEW / "eggs_4_overview.png")

CONTAINERS = [
    ("glass", 1), ("ceramic-cup", 2), ("ceramic-bowl", 3), ("clear-jar", 4),
    ("nano-cube", 5), ("desk-tank", 6), ("small-eco", 7), ("medium-eco", 8),
    ("large-tank", 9), ("aquascape", 10), ("theme-eco", 11), ("multi-tank", 12), ("panorama-wall", 13),
]

def generate_containers(manifest):
    out_dir = RES / "Containers"
    out_dir.mkdir(parents=True, exist_ok=True)
    W, H = 96, 48
    board = Image.new("RGBA", (W * 4 + 20, H * 4 + 20), (10, 20, 36, 255))
    for idx, (cid, lvl) in enumerate(CONTAINERS):
        img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        if lvl == 1:
            d.rectangle([34, 8, 62, 42], fill=(64, 175, 210, 205), outline=(200, 240, 255, 255), width=2)
            d.line([38, 12, 38, 36], fill=(255, 255, 255, 190))
        elif lvl == 2:
            d.rectangle([30, 12, 60, 42], fill=(224, 214, 196, 255), outline=(145, 134, 118, 255), width=2)
            d.arc([56, 17, 70, 35], -90, 90, fill=(224, 214, 196, 255), width=3)
            d.line([33, 15, 57, 15], fill=(120, 215, 240, 255), width=2)
        elif lvl == 3:
            d.pieslice([18, 10, 78, 46], 0, 180, fill=(214, 186, 148, 255), outline=(138, 112, 82, 255), width=2)
            d.line([22, 27, 74, 27], fill=(120, 215, 240, 255), width=2)
        elif lvl == 4:
            d.rectangle([30, 12, 66, 43], fill=(56, 165, 205, 205), outline=(200, 240, 255, 255), width=2)
            d.rectangle([36, 6, 60, 12], fill=(180, 232, 250, 220), outline=(220, 248, 255, 255), width=1)
        else:
            span = min(44, 15 + (lvl - 5) * 4)
            x0, x1 = W // 2 - span, W // 2 + span
            y0, y1 = 6, 42
            # Wooden or metallic cabinet stand base + top LED hood
            d.rectangle([x0 - 1, y1, x1 + 1, y1 + 3], fill=(42, 54, 78, 255), outline=(22, 30, 46, 255))
            if lvl >= 7:
                d.rectangle([x0 + 4, 2, x1 - 4, 5], fill=(58, 72, 98, 255), outline=(140, 220, 255, 220))
            if lvl == 13:
                # Panorama Aquarium Wall: 3 distinct biome bays (Coral, Freshwater, Legendary) with gold mullions
                w_bay = (x1 - x0) // 3
                bays = [
                    (x0, x0 + w_bay, (28, 148, 178, 235), (242, 220, 172, 255), (255, 112, 142, 255)),
                    (x0 + w_bay, x0 + w_bay * 2, (36, 138, 182, 235), (210, 178, 116, 255), (76, 218, 122, 255)),
                    (x0 + w_bay * 2, x1, (38, 46, 118, 235), (68, 62, 118, 255), (124, 247, 212, 255)),
                ]
                for bx0, bx1, wc, sc, fc in bays:
                    d.rectangle([bx0, y0, bx1, y1], fill=wc)
                    d.rectangle([bx0 + 1, y1 - 6, bx1 - 1, y1 - 1], fill=sc)
                    for px in range(bx0 + 4, bx1 - 3, 6):
                        d.line([px, y1 - 6, px, y1 - 14 - (px % 5)], fill=fc, width=2)
                d.rectangle([x0, y0, x1, y1], outline=(255, 210, 92, 255), width=2)
                for div in (x0 + w_bay, x0 + w_bay * 2):
                    d.line([div, y0, div, y1], fill=(24, 36, 58, 255), width=3)
                    d.line([div, y0, div, y1], fill=(255, 210, 92, 235), width=1)
            else:
                d.rectangle([x0, y0, x1, y1], fill=(32, 132, 174, 230), outline=(175, 230, 250, 255), width=2)
                d.rectangle([x0 + 2, y1 - 6, x1 - 2, y1 - 2], fill=(210, 178, 118, 255))
                d.line([x0 + 2, y0 + 3, x1 - 2, y0 + 3], fill=(195, 246, 255, 230))
                # Miniature aquatic plants & rocks inside container preview
                for px in range(x0 + 6, x1 - 5, 8):
                    ph = 7 + (px % 7)
                    d.line([px, y1 - 6, px, y1 - 6 - ph], fill=(72, 210, 118, 240), width=2)
                if lvl >= 9:
                    d.ellipse([W // 2 - 6, y1 - 12, W // 2 + 6, y1 - 5], fill=(72, 88, 106, 255))
                # Specular diagonal glass reflection
                d.line([x0 + 5, y0 + 6, x0 + 11, y0 + 16], fill=(255, 255, 255, 130), width=1)
                if lvl == 12:
                    d.line([W // 2, y0, W // 2, y1], fill=(28, 42, 66, 255), width=2)
        rel = f"Containers/container_{cid}.png"
        img.save(RES / rel)
        manifest["assets"].append({
            "assetID": f"container.{cid}", "kind": "container", "level": lvl, "path": rel,
            "width": W, "height": H, "frames": 1, "frameDuration": 0, "anchor": [0.5, 0.5], "scale": 1.0,
        })
        board.alpha_composite(img, ((idx % 4) * (W + 4) + 4, (idx // 4) * (H + 4) + 4))
    board.save(PREVIEW / "containers_13_overview.png")

def write_wav(path, samples, rate=22050):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "w") as wf:
        wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(rate)
        wf.writeframes(b"".join(struct.pack("<h", max(-32767, min(32767, int(s * 32767)))) for s in samples))

def synth_tone(freqs, dur, rate=22050, vol=0.22, square=False):
    n = int(rate * dur)
    out = []
    for i in range(n):
        t = i / rate; p = i / max(1, n - 1)
        f = freqs[min(len(freqs) - 1, int(p * len(freqs)))]
        env = min(1.0, p * 18) * ((1.0 - p) ** 1.3)
        s = math.sin(2 * math.pi * f * t)
        if square:
            s = 0.65 * s + 0.35 * (1.0 if s >= 0 else -1.0)
        out.append(s * env * vol)
    return out

def generate_audio(manifest):
    sounds = {
        "drop": synth_tone([520, 680, 960], 0.14, vol=0.20),
        "bubble": synth_tone([380, 560, 740], 0.12, vol=0.16),
        "crack": synth_tone([240, 180, 320], 0.10, vol=0.22, square=True),
        "hatch": synth_tone([523, 659, 784, 1046], 0.38, vol=0.22, square=True),
        "levelup": synth_tone([440, 554, 659, 880, 1108], 0.48, vol=0.24, square=True),
        "rare": synth_tone([587, 740, 880, 1175], 0.42, vol=0.22, square=True),
        "legendary": synth_tone([523, 659, 784, 988, 1046, 1318, 1568], 0.68, vol=0.25, square=True),
        "biome": synth_tone([392, 494, 587, 784, 988], 0.52, vol=0.22),
    }
    for key, samples in sounds.items():
        rel = f"Audio/{key}.wav"
        write_wav(RES / rel, samples)
        manifest["assets"].append({"assetID": f"audio.{key}", "kind": "audio", "path": rel, "frames": 1, "frameDuration": 0, "scale": 1.0})

FANTASY_GRID = (
    "stardust-minnow", "cloudtail-fish", "glaze-bubble", "laurel-fin",
    "mistlight-tetra", "prism-carplet", "starring-butterfly", "aurora-tail",
    "dream-betta", "galaxy-arowana", "eclipse-ray", "star-dragon-king",
)
BIOMES = ("freshwater", "coral", "deep", "fantasy")

def brief_source(stem):
    for extension in ("png", "jpg", "jpeg"):
        path = SRC / f"{stem}.{extension}"
        if path.is_file():
            with Image.open(path) as image:
                return image.convert("RGBA")
    raise ValueError(f"Missing source: {SRC / stem}.{{png,jpg,jpeg}}")

def fantasy_outline(sprite):
    result = sprite.copy()
    for yy in range(1, sprite.height - 1):
        for xx in range(1, sprite.width - 1):
            red, green, blue, alpha = sprite.getpixel((xx, yy))
            if not alpha or max(red, green, blue) >= 65:
                continue
            neighbors = [sprite.getpixel((nx, ny)) for nx, ny in
                         ((xx - 1, yy), (xx + 1, yy), (xx, yy - 1), (xx, yy + 1))]
            if not any(color[3] == 0 for color in neighbors):
                continue
            body = [color for color in neighbors if color[3] > 128 and max(color[:3]) >= 65]
            tint = tuple(sum(color[channel] for color in body) // len(body) for channel in range(3)) if body else (62, 48, 92)
            result.putpixel((xx, yy), (*mix_col(scale_col(tint, 0.43), (43, 28, 70), 0.24), alpha))
    return result

def fantasy_frames(sprite, size):
    width, height = size
    fitted = ImageOps.contain(sprite, (width - 10, height - 8), Image.Resampling.NEAREST)
    base = Image.new("RGBA", size)
    base.paste(fitted, ((width - fitted.width) // 2, (height - fitted.height) // 2))
    base = fantasy_outline(base)
    fitted = base.crop(base.getchannel("A").getbbox())
    sheet = Image.new("RGBA", (width * 8, height))
    for index in range(8):
        frame = Image.new("RGBA", size)
        if index < 4:
            phase = (0, 2, -1, -2)[index]
            offset = (width - fitted.width) // 2
            for column in range(fitted.width):
                rear = max(0, 1 - column / max(1, fitted.width * 0.65))
                strip = fitted.crop((column, 0, column + 1, fitted.height))
                frame.paste(strip, (offset + column, (height - fitted.height) // 2 + round(phase * rear)))
        else:
            stretch = (0.88, 0.82, 1.03, 1.06)[index - 4]
            posed = fitted.resize((min(width - 4, max(1, round(fitted.width * stretch))), fitted.height), Image.Resampling.NEAREST)
            frame.paste(posed, ((width - posed.width) // 2, (height - posed.height) // 2))
        bounds = frame.getchannel("A").getbbox()
        if not bounds or bounds[0] < 2 or bounds[1] < 2 or bounds[2] > width - 2 or bounds[3] > height - 2:
            raise ValueError(f"Frame {index} is blank or exceeds its two-pixel safe margin")
        sheet.paste(frame, (index * width, 0))
    return sheet

def import_fantasy(assets, flipped):
    source = brief_source("fantasy_fish_sheet")
    width, height = source.size
    entries = {asset["speciesID"]: asset for asset in assets if asset["kind"] == "fish" and asset["biome"] == "fantasy"}
    outputs = {}
    for index, species in enumerate(FANTASY_GRID):
        col, row = index % 4, index // 4
        cell = source.crop((col * width // 4, row * height // 3, (col + 1) * width // 4, (row + 1) * height // 3))
        alpha = cell.getchannel("A")
        if alpha.getextrema()[0] < 255:
            bounds = alpha.getbbox()
            sprite = cell.crop(bounds) if bounds else cell
        else:
            sprite = chroma_key_sprite(cell)
        if not sprite.getchannel("A").getbbox() or sprite.width >= cell.width or sprite.height >= cell.height:
            raise ValueError(f"Grid cell {index + 1} ({species}) is empty or lacks transparent margins")
        if index + 1 in flipped:
            sprite = ImageOps.mirror(sprite)
        entry = entries[species]
        size = (entry["frameWidth"], entry["frameHeight"])
        sheet = fantasy_frames(sprite, size)
        if entry["frames"] != 8 or sheet.size != (entry["width"], entry["height"]):
            raise ValueError(f"Manifest frame dimensions do not match {species}")
        outputs[entry["path"]] = sheet
    return outputs

def import_backgrounds(assets, biomes):
    outputs = {}
    for biome in biomes:
        entries = {asset["layer"]: asset for asset in assets if asset["kind"] == "ecosystem" and asset["biome"] == biome}
        if set(entries) != {"far", "mid", "fg"} or any((asset["width"], asset["height"]) != (480, 270) for asset in entries.values()):
            raise ValueError(f"Manifest must declare three 480×270 layers for {biome}")
        source = brief_source(f"bg_{biome}")
        if source.getchannel("A").getextrema() != (255, 255):
            raise ValueError(f"The {biome} background must be an opaque scene")
        outputs[entries["far"]["path"]] = ImageOps.fit(source, (480, 270), Image.Resampling.NEAREST)
        for layer in ("mid", "fg"):
            outputs[entries[layer]["path"]] = Image.new("RGBA", (480, 270))
    return outputs

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--import-fantasy", action="store_true")
    parser.add_argument("--flip-cell", action="append", type=int, choices=range(1, 13), default=[])
    parser.add_argument("--import-backgrounds", nargs="*", choices=BIOMES, metavar="BIOME")
    args = parser.parse_args()
    if args.flip_cell and not args.import_fantasy:
        parser.error("--flip-cell requires --import-fantasy")
    if args.import_fantasy or args.import_backgrounds is not None:
        assets = json.loads((RES / "art-manifest.json").read_text())["assets"]
        outputs = {}
        try:
            if args.import_fantasy:
                outputs.update(import_fantasy(assets, set(args.flip_cell)))
            if args.import_backgrounds is not None:
                outputs.update(import_backgrounds(assets, args.import_backgrounds or BIOMES))
        except (ValueError, OSError, KeyError) as error:
            parser.error(str(error))
        for path, image in outputs.items():
            image.save(RES / path)
        print(f"Imported {len(outputs)} art assets without regenerating the rest")
        return
    RES.mkdir(parents=True, exist_ok=True)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    manifest = {"version": 2, "assets": []}
    generate_all_fish(manifest)
    generate_ecosystems(manifest)
    generate_decorations(manifest)
    generate_eggs(manifest)
    generate_containers(manifest)
    generate_audio(manifest)
    (RES / "art-manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False))
    print(f"Generated {len(manifest['assets'])} V2.1 real-world pixel assets into {RES}")

if __name__ == "__main__":
    main()
