#!/usr/bin/env python3
"""Validates Resources/WaterDropPlanet/art-manifest.json and every referenced PNG/WAV file."""
import json, sys, wave
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "Resources" / "WaterDropPlanet"
MANIFEST = RES / "art-manifest.json"

def main():
    if not MANIFEST.exists():
        sys.exit(f"Missing manifest: {MANIFEST}")
    data = json.loads(MANIFEST.read_text())
    assets = data.get("assets", [])
    counts = {}
    errors = []
    for entry in assets:
        kind = entry["kind"]
        counts[kind] = counts.get(kind, 0) + 1
        p = RES / entry["path"]
        if not p.exists():
            errors.append(f"Missing file: {entry['path']}")
            continue
        if kind == "audio":
            with wave.open(str(p), "rb") as wf:
                if wf.getnframes() == 0:
                    errors.append(f"Empty WAV: {entry['path']}")
        else:
            img = Image.open(p)
            if img.mode != "RGBA":
                errors.append(f"Non-RGBA image ({img.mode}): {entry['path']}")
            if img.size != (entry["width"], entry["height"]):
                errors.append(f"Size mismatch {entry['path']}: {img.size} != {(entry['width'], entry['height'])}")
            if kind in ("fish", "decoration", "egg", "container"):
                alpha = img.getchannel("A")
                lo, hi = alpha.getextrema()
                if hi == 0:
                    errors.append(f"Blank transparent image: {entry['path']}")
                if lo == 255:
                    errors.append(f"Missing transparent background: {entry['path']}")
    expected = {"fish": 48, "ecosystem": 12, "decoration": 32, "egg": 4, "container": 13, "audio": 8}
    for k, v in expected.items():
        if counts.get(k, 0) < v:
            errors.append(f"Insufficient {k} assets: got {counts.get(k, 0)}, expected >= {v}")
    if errors:
        for e in errors:
            print("ERROR:", e, file=sys.stderr)
        sys.exit(1)
    print("PASS: art-manifest verified:", counts)

if __name__ == "__main__":
    main()
