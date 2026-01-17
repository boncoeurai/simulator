#!/usr/bin/env python3
"""
Merge ASCII STL files into a multi-solid ASCII STL, using each filename stem as the solid name.

Usage:
  python3 merge_stl_solids.py --out merged.stl part1.stl part2.stl
"""
import argparse
from pathlib import Path


def is_binary_stl(path: Path) -> bool:
    head = path.read_bytes()[:512]
    return b"\x00" in head


def strip_solid_wrappers(lines):
    out = []
    for line in lines:
        stripped = line.strip()
        if not stripped:
            continue
        if stripped.startswith("solid") or stripped.startswith("endsolid"):
            continue
        out.append(stripped)
    return out


def main():
    ap = argparse.ArgumentParser(description="Merge ASCII STL files into a multi-solid ASCII STL.")
    ap.add_argument("--out", required=True, help="Output multi-solid STL path")
    ap.add_argument("inputs", nargs="+", help="Input ASCII STL files")
    args = ap.parse_args()

    out_path = Path(args.out)
    parts = []
    for item in args.inputs:
        path = Path(item)
        if not path.is_file():
            print(f"[warn] missing STL: {path}")
            continue
        if is_binary_stl(path):
            raise SystemExit(f"Binary STL not supported: {path}")
        text = path.read_text(encoding="utf-8", errors="ignore")
        lines = strip_solid_wrappers(text.splitlines())
        if not lines:
            print(f"[warn] no facets found in {path}, skipping")
            continue
        parts.append((path.stem, lines))

    if not parts:
        raise SystemExit("No ASCII STL inputs with facets; nothing to merge.")

    out_path.parent.mkdir(parents=True, exist_ok=True)
    merged = []
    for name, lines in parts:
        merged.append(f"solid {name}")
        merged.extend(lines)
        merged.append(f"endsolid {name}")
    out_path.write_text("\n".join(merged))
    print(f"Wrote multi-solid STL: {out_path}")


if __name__ == "__main__":
    main()
