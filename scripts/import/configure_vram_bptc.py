#!/usr/bin/env python3
"""
Kami no Kuni: Sengoku Legends 4K — VRAM Compression (.import) Configurator
Run BEFORE `godot --headless --path godot_remaster --import` to stamp optimal
Godot 4.7.2 texture import settings:
  - assets/textures_4k/**/*.{png,webp}:
      compress/mode=2 (VRAM Compressed S3TC/BPTC — 4x-8x VRAM reduction!)
      compress/high_quality=false (default fast BC1/BC3/BC5; pass --bc7 for BPTC/BC7)
      compress/hdr_compression=1
      compress/normal_map=1 for *normal.{png,webp} (RGTC/BC5 2-channel normals), else 0
      compress/channel_pack=0 (preserves RGBA team-color alpha & comic_mask channels)
      mipmaps/generate=true
      process/fix_alpha_border=true ONLY for foliage albedo (tree_*, res_berry_bush),
      false elsewhere so 0 A.D. alpha=0 team-color RGB pixels are never overwritten!
  - assets/icons/*.{png,webp}:
      compress/mode=0 (Lossless crisp 2D UI)
      compress/normal_map=0
      mipmaps/generate=false
      process/fix_alpha_border=true
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path

EXTS = {".png", ".webp"}
FOLIAGE_PREFIXES = ("tree_", "res_berry_bush")


def target_params_for_4k_texture(path: Path, high_quality_bc7: bool) -> dict[str, str]:
    name = path.name.lower()
    stem = path.stem.lower()
    parent_name = path.parent.name.lower()
    is_normal = stem == "normal" or stem.endswith("_normal")
    is_foliage_albedo = (
        (stem == "albedo" or stem.endswith("_albedo"))
        and any(parent_name.startswith(p) for p in FOLIAGE_PREFIXES)
    )
    return {
        "compress/mode": "2",
        "compress/high_quality": "true" if high_quality_bc7 else "false",
        "compress/hdr_compression": "1",
        "compress/normal_map": "1" if is_normal else "0",
        "compress/channel_pack": "0",
        "mipmaps/generate": "true",
        "process/fix_alpha_border": "true" if is_foliage_albedo else "false",
    }


def target_params_for_icon() -> dict[str, str]:
    return {
        "compress/mode": "0",
        "compress/high_quality": "false",
        "compress/hdr_compression": "1",
        "compress/normal_map": "0",
        "compress/channel_pack": "0",
        "mipmaps/generate": "false",
        "process/fix_alpha_border": "true",
    }


def build_new_import_text(params: dict[str, str]) -> str:
    lines = [
        "[remap]",
        "",
        'importer="texture"',
        'type="CompressedTexture2D"',
        "",
        "[params]",
        "",
    ]
    for key, val in params.items():
        lines.append(f"{key}={val}")
    return "\n".join(lines) + "\n"


def patch_existing_import_text(text: str, params: dict[str, str]) -> tuple[str, bool]:
    """Update only keys inside [params], preserving existing [remap]/uid/[deps]."""
    changed = False
    if "[params]" not in text:
        extra = "\n[params]\n\n" + "\n".join(f"{k}={v}" for k, v in params.items()) + "\n"
        return text.rstrip() + "\n" + extra, True

    head, params_body = text.split("[params]", 1)
    # Check if another section follows [params]
    next_sec = re.search(r"\n\[[^\]]+\]", params_body)
    if next_sec:
        body = params_body[: next_sec.start()]
        tail = params_body[next_sec.start() :]
    else:
        body = params_body
        tail = ""

    body_lines = body.splitlines()
    found_keys: set[str] = set()
    new_lines: list[str] = []

    for line in body_lines:
        m = re.match(r"^([a-zA-Z0-9_./-]+)\s*=(.*)$", line)
        if m and m.group(1) in params:
            key = m.group(1)
            desired = f"{key}={params[key]}"
            found_keys.add(key)
            if line.strip() != desired:
                changed = True
            new_lines.append(desired)
        else:
            new_lines.append(line)

    for key, val in params.items():
        if key not in found_keys:
            new_lines.append(f"{key}={val}")
            changed = True

    updated = head + "[params]" + "\n".join(new_lines) + tail
    if not updated.endswith("\n"):
        updated += "\n"
    return updated, changed


def process_texture(tex_path: Path, params: dict[str, str], dry_run: bool) -> str:
    import_path = tex_path.with_name(tex_path.name + ".import")
    if import_path.exists():
        old_text = import_path.read_text(encoding="utf-8")
        new_text, changed = patch_existing_import_text(old_text, params)
        if not changed:
            return "unchanged"
        if not dry_run:
            import_path.write_text(new_text, encoding="utf-8")
        return "updated"
    else:
        new_text = build_new_import_text(params)
        if not dry_run:
            import_path.write_text(new_text, encoding="utf-8")
        return "created"


def main() -> int:
    parser = argparse.ArgumentParser(description="Configure Godot 4.7.2 VRAM texture .import params")
    parser.add_argument(
        "--project",
        type=Path,
        default=Path(__file__).resolve().parents[2],
        help="Path to godot_remaster project directory",
    )
    parser.add_argument("--bc7", action="store_true", help="Enable compress/high_quality=true (BPTC/BC7)")
    parser.add_argument("--dry-run", action="store_true", help="Report changes without writing files")
    args = parser.parse_args()

    proj: Path = args.project
    tex_root = proj / "assets" / "textures_4k"
    icons_root = proj / "assets" / "icons"

    stats_4k = {"created": 0, "updated": 0, "unchanged": 0}
    stats_icons = {"created": 0, "updated": 0, "unchanged": 0}

    if tex_root.exists():
        for p in sorted(tex_root.rglob("*")):
            if p.is_file() and p.suffix.lower() in EXTS:
                status = process_texture(p, target_params_for_4k_texture(p, args.bc7), args.dry_run)
                stats_4k[status] += 1

    if icons_root.exists():
        for p in sorted(icons_root.rglob("*")):
            if p.is_file() and p.suffix.lower() in EXTS:
                status = process_texture(p, target_params_for_icon(), args.dry_run)
                stats_icons[status] += 1

    mode_label = "DRY-RUN" if args.dry_run else "APPLIED"
    qual_label = "BPTC/BC7 (high_quality=true)" if args.bc7 else "VRAM S3TC/RGTC (high_quality=false)"
    print(f"[VRAM Configurator | {mode_label} | {qual_label}]")
    print(f"  assets/textures_4k: created={stats_4k['created']}, updated={stats_4k['updated']}, unchanged={stats_4k['unchanged']}")
    print(f"  assets/icons (UI):  created={stats_icons['created']}, updated={stats_icons['updated']}, unchanged={stats_icons['unchanged']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
