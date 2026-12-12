#!/usr/bin/env python3
"""Incremental multi-core swiftc driver for fast local preview & test builds."""
import hashlib
import json
import os
import subprocess
import sys


def main() -> int:
    if len(sys.argv) < 5 or "--" not in sys.argv:
        sys.stderr.write("usage: incremental-swiftc.py <cache_dir> <output_bin> <swiftc_flags...> -- <sources...>\n")
        return 2

    sep = sys.argv.index("--")
    cache_dir = os.path.abspath(sys.argv[1])
    output_bin = os.path.abspath(sys.argv[2])
    flags = sys.argv[3:sep]
    sources = [os.path.abspath(s) for s in sys.argv[sep + 1 :]]

    os.makedirs(cache_dir, exist_ok=True)
    os.makedirs(os.path.dirname(output_bin), exist_ok=True)

    obj_dir = os.path.join(cache_dir, "objs")
    os.makedirs(obj_dir, exist_ok=True)

    ofm = {
        "": {
            "swift-dependencies": os.path.join(cache_dir, "master.swiftdeps"),
            "dependencies": os.path.join(cache_dir, "master.d"),
        }
    }
    used_stems = set()
    for src in sources:
        rel = os.path.relpath(src, os.getcwd())
        digest = hashlib.sha1(rel.encode("utf-8")).hexdigest()[:10]
        stem = f"{os.path.splitext(os.path.basename(src))[0]}_{digest}"
        used_stems.add(stem)
        ofm[src] = {
            "object": os.path.join(obj_dir, f"{stem}.o"),
            "dependencies": os.path.join(obj_dir, f"{stem}.d"),
            "swiftmodule": os.path.join(obj_dir, f"{stem}~partial.swiftmodule"),
            "swift-dependencies": os.path.join(obj_dir, f"{stem}.swiftdeps"),
        }

    # Prune stale object artifacts from deleted/renamed sources.
    for entry in os.listdir(obj_dir):
        stem = entry.split(".")[0].split("~")[0]
        if stem not in used_stems:
            try:
                os.remove(os.path.join(obj_dir, entry))
            except OSError:
                pass

    ofm_path = os.path.join(cache_dir, "output-file-map.json")
    with open(ofm_path, "w", encoding="utf-8") as f:
        json.dump(ofm, f, indent=2)

    jobs = str(os.cpu_count() or 8)
    cmd = [
        "swiftc",
        "-incremental",
        "-Onone",
        "-j",
        jobs,
        "-output-file-map",
        ofm_path,
        *flags,
        *sources,
        "-o",
        output_bin,
    ]
    return subprocess.call(cmd)


if __name__ == "__main__":
    raise SystemExit(main())
