#!/usr/bin/env python3
"""Sync canonical assets from shared/ to platform build resource directories.

Usage:
    python3 scripts/sync_shared.py --platform ios
    python3 scripts/sync_shared.py --platform android
    python3 scripts/sync_shared.py --platform all
    python3 scripts/sync_shared.py --check
"""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SHARED = ROOT / "shared"
MANIFEST_PATH = SHARED / "manifest.json"
IOS_RESOURCES = ROOT / "ios/Luminous/Resources"
ANDROID_ASSETS = ROOT / "android/app/src/main/assets/shared"
SERVER_EMBEDDED = ROOT / "server/internal/session/embedded"

SHARED_VERSION = "1.0.0"

SERVER_SYNC_MAP = [
    (SHARED / "inspiration/prompts.json", SERVER_EMBEDDED / "prompts.json"),
    (SHARED / "inspiration/weights.json", SERVER_EMBEDDED / "weights.json"),
    (SHARED / "inspiration/themes/half_frame.json", SERVER_EMBEDDED / "half_frame.json"),
    (SHARED / "inspiration/themes/double_exposure.json", SERVER_EMBEDDED / "double_exposure.json"),
]

IOS_SYNC_MAP = [
    (SHARED / "inspiration/prompts.json", IOS_RESOURCES / "prompts.json"),
    (SHARED / "film/profiles/sx70.json", IOS_RESOURCES / "Profiles/sx70.json"),
    (SHARED / "film/profiles/polaroid600.json", IOS_RESOURCES / "Profiles/polaroid600.json"),
    (SHARED / "film/profiles/spectra.json", IOS_RESOURCES / "Profiles/spectra.json"),
    (SHARED / "film/profiles/type669.json", IOS_RESOURCES / "Profiles/type669.json"),
    (SHARED / "paper/auto_paper.json", IOS_RESOURCES / "auto_paper.json"),
    (SHARED / "config/seasonal_development.json", IOS_RESOURCES / "seasonal_development.json"),
    (SHARED / "config/across_time.json", IOS_RESOURCES / "across_time.json"),
    (SHARED / "config/chroma_analysis.json", IOS_RESOURCES / "chroma_analysis.json"),
    (SHARED / "colors/chroma_palette.json", IOS_RESOURCES / "chroma_palette.json"),
    (SHARED / "inspiration/themes/half_frame.json", IOS_RESOURCES / "half_frame.json"),
    (SHARED / "inspiration/themes/double_exposure.json", IOS_RESOURCES / "double_exposure.json"),
    (SHARED / "time_exception/quotes.json", IOS_RESOURCES / "time_exception_quotes.json"),
]

ANDROID_SYNC_DIRS = [
    SHARED / "inspiration",
    SHARED / "film",
    SHARED / "paper",
    SHARED / "design",
    SHARED / "config",
    SHARED / "colors",
    SHARED / "time_exception",
]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def validate_shared() -> None:
    prompts_path = SHARED / "inspiration/prompts.json"
    prompts = json.loads(prompts_path.read_text(encoding="utf-8"))
    if not isinstance(prompts, list) or len(prompts) != 980:
        raise ValueError(f"Expected 980 prompts in {prompts_path}, got {len(prompts) if isinstance(prompts, list) else 'non-list'}")

    for json_path in sorted((SHARED / "film/profiles").glob("*.json")):
        profile = json.loads(json_path.read_text(encoding="utf-8"))
        for key in ("id", "version", "name", "toneCurvePoints", "paperTemplate"):
            if key not in profile:
                raise ValueError(f"Missing required key '{key}' in {json_path}")

    seasonal_path = SHARED / "config/seasonal_development.json"
    seasonal = json.loads(seasonal_path.read_text(encoding="utf-8"))
    for key in ("schemaVersion", "algorithmVersion", "coldProfile", "heatProfile", "filmResponses"):
        if key not in seasonal:
            raise ValueError(f"Missing required key '{key}' in {seasonal_path}")

    for filename in ("half_frame.json", "double_exposure.json"):
        p = SHARED / "inspiration/themes" / filename
        items = json.loads(p.read_text(encoding="utf-8"))
        if not isinstance(items, list) or len(items) != 100:
            raise ValueError(f"Expected 100 paired prompts in {p}")
        if len({x["id"] for x in items}) != 100:
            raise ValueError(f"Duplicate paired prompt IDs in {p}")

    palette_path = SHARED / "colors/chroma_palette.json"
    palette = json.loads(palette_path.read_text(encoding="utf-8"))
    if not isinstance(palette, list) or len(palette) != 256:
        raise ValueError(f"Expected 256 chroma colors in {palette_path}")
    if len({x["id"] for x in palette}) != 256 or len({x["hex"] for x in palette}) != 256:
        raise ValueError(f"Duplicate IDs or HEX in {palette_path}")


def build_manifest() -> dict:
    tracked_files = sorted(
        p for p in SHARED.rglob("*.json")
        if p != MANIFEST_PATH
    )
    entries = {
        p.relative_to(SHARED).as_posix(): {
            "sha256": sha256_file(p),
            "bytes": p.stat().st_size,
        }
        for p in tracked_files
    }
    return {
        "schemaVersion": 1,
        "sharedVersion": SHARED_VERSION,
        "files": entries,
    }


def copy_if_changed(src: Path, dst: Path) -> bool:
    if dst.exists() and sha256_file(src) == sha256_file(dst):
        return False
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, dst)
    return True


def sync_mapped(sync_map: list[tuple[Path, Path]], label: str, check_only: bool) -> int:
    drifted = []
    updated = 0
    for src, dst in sync_map:
        if not src.exists():
            raise FileNotFoundError(f"Missing shared source: {src}")
        if check_only:
            if not dst.exists() or sha256_file(src) != sha256_file(dst):
                drifted.append((src.relative_to(ROOT), dst.relative_to(ROOT)))
        else:
            if copy_if_changed(src, dst):
                updated += 1

    if check_only:
        if drifted:
            for src_rel, dst_rel in drifted:
                print(f"DRIFT: {dst_rel} differs from {src_rel}", file=sys.stderr)
            return 1
        print(f"{label} resources are in sync with shared/.")
        return 0

    print(f"{label} sync complete ({updated} file(s) updated).")
    return 0


def sync_server(check_only: bool) -> int:
    return sync_mapped(SERVER_SYNC_MAP, "Server", check_only)


def sync_ios(check_only: bool) -> int:
    return sync_mapped(IOS_SYNC_MAP, "iOS", check_only)


def sync_android(check_only: bool) -> int:
    if not (ROOT / "android/app").exists():
        print("Android app module not initialized yet; skipping Android asset sync.")
        return 0

    drifted = []
    updated = 0
    for src_dir in ANDROID_SYNC_DIRS:
        for src in sorted(src_dir.rglob("*.json")):
            rel = src.relative_to(SHARED)
            dst = ANDROID_ASSETS / rel
            if check_only:
                if not dst.exists() or sha256_file(src) != sha256_file(dst):
                    drifted.append((src.relative_to(ROOT), dst.relative_to(ROOT)))
            else:
                if copy_if_changed(src, dst):
                    updated += 1

    if check_only:
        if drifted:
            for src_rel, dst_rel in drifted:
                print(f"DRIFT: {dst_rel} differs from {src_rel}", file=sys.stderr)
            return 1
        print("Android assets are in sync with shared/.")
        return 0

    print(f"Android sync complete ({updated} file(s) updated).")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate and sync shared/ assets.")
    parser.add_argument(
        "--platform",
        choices=("ios", "android", "server", "all"),
        default="all",
        help="Target platform to sync (default: all)",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="Verify manifest and platform copies match shared/ without modifying files",
    )
    args = parser.parse_args()

    validate_shared()
    manifest = build_manifest()
    manifest_text = json.dumps(manifest, ensure_ascii=False, indent=2) + "\n"

    if args.check:
        if not MANIFEST_PATH.exists() or MANIFEST_PATH.read_text(encoding="utf-8") != manifest_text:
            print("DRIFT: shared/manifest.json is out of date. Run python3 scripts/sync_shared.py", file=sys.stderr)
            return 1
    else:
        if not MANIFEST_PATH.exists() or MANIFEST_PATH.read_text(encoding="utf-8") != manifest_text:
            MANIFEST_PATH.write_text(manifest_text, encoding="utf-8")
            print("Updated shared/manifest.json")

    exit_code = 0
    if args.platform in ("ios", "all"):
        exit_code |= sync_ios(args.check)
    if args.platform in ("android", "all"):
        exit_code |= sync_android(args.check)
    if args.platform in ("server", "all"):
        exit_code |= sync_server(args.check)
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
