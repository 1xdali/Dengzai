#!/usr/bin/env python3
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent

def main():
    with tempfile.TemporaryDirectory(prefix="water-drop-art-") as temporary:
        root = Path(temporary)
        sources = root / "tools/art-sources/WaterDropPlanet"
        resources = root / "Resources/WaterDropPlanet"
        sources.mkdir(parents=True)
        resources.mkdir(parents=True)
        script = root / "tools/generate-water-drop-art.py"
        shutil.copyfile(ROOT / "tools" / script.name, script)
        manifest = (ROOT / "Resources/WaterDropPlanet/art-manifest.json").read_bytes()
        (resources / "art-manifest.json").write_bytes(manifest)
        assets = json.loads(manifest)["assets"]
        fish = [asset for asset in assets if asset["kind"] == "fish" and asset["biome"] == "fantasy"]
        backgrounds = [asset for asset in assets if asset["kind"] == "ecosystem"]
        for asset in fish + backgrounds:
            (resources / asset["path"]).parent.mkdir(parents=True, exist_ok=True)

        grid = Image.new("RGB", (400, 300), (255, 0, 255))
        draw = ImageDraw.Draw(grid)
        for index in range(12):
            left, top = (index % 4) * 100, (index // 4) * 100
            draw.polygon([(left + xx, top + yy) for xx, yy in
                          ((15, 32), (35, 45), (60, 34), (82, 45), (82, 55), (60, 64), (35, 55), (15, 68))],
                         fill=(20, 158, 98 + index), outline=(0, 0, 0))
        grid.save(sources / "fantasy_fish_sheet.png")

        command = [sys.executable, str(script), "--import-fantasy", "--flip-cell", "1", "--import-backgrounds"]
        missing = subprocess.run(command, capture_output=True, text=True)
        assert missing.returncode != 0 and "bg_freshwater" in missing.stderr
        assert not list(resources.rglob("*.png"))
        for index, biome in enumerate(("freshwater", "coral", "deep", "fantasy")):
            Image.new("RGB", (960, 540), (30, 120 + index, 180)).save(sources / f"bg_{biome}.png")
        subprocess.run(command, check=True)
        assert (resources / "art-manifest.json").read_bytes() == manifest
        assert len(list(resources.rglob("*.png"))) == 24
        for asset in fish + backgrounds:
            with Image.open(resources / asset["path"]) as image:
                assert image.mode == "RGBA" and image.size == (asset["width"], asset["height"])
                alpha = image.getchannel("A")
                if asset["kind"] == "ecosystem":
                    assert alpha.getextrema() == ((255, 255) if asset["layer"] == "far" else (0, 0))
                    continue
                width, height = asset["frameWidth"], asset["frameHeight"]
                frames = [image.crop((frame * width, 0, (frame + 1) * width, height)) for frame in range(8)]
                for frame in frames:
                    left, top, right, bottom = frame.getchannel("A").getbbox()
                    assert min(left, top, width - right, height - bottom) >= 2
                    assert (255, 0, 255, 255) not in frame.getdata()
                assert len({frame.tobytes() for frame in frames[:4]}) == 4
        print("PASS: isolated art import, missing-source safety, eight-frame margins and background layers")

if __name__ == "__main__":
    main()
