"""Set a random desktop wallpaper on Windows from a chosen folder."""

from __future__ import annotations

import argparse
import ctypes
import os
import random
import sys
from pathlib import Path

IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}
SPI_SETDESKWALLPAPER = 20
SPIF_UPDATEINIFILE = 0x01
SPIF_SENDCHANGE = 0x02


def find_images(folder: Path, recursive: bool) -> list[Path]:
    entries = folder.rglob("*") if recursive else folder.iterdir()
    return [p for p in entries if p.is_file() and p.suffix.lower() in IMAGE_EXTENSIONS]


def set_wallpaper(image_path: Path) -> bool:
    result = ctypes.windll.user32.SystemParametersInfoW(
        SPI_SETDESKWALLPAPER,
        0,
        str(image_path.resolve()),
        SPIF_UPDATEINIFILE | SPIF_SENDCHANGE,
    )
    return bool(result)


def main() -> int:
    default_dir = Path(
        os.environ.get("WALLPAPER_DIR", Path.home() / "Pictures" / "Wallpapers")
    )
    parser = argparse.ArgumentParser(
        description="Set a random Windows desktop wallpaper from a directory."
    )
    parser.add_argument(
        "--dir",
        type=Path,
        default=default_dir,
        help=f"Directory containing wallpaper images (default: {default_dir})",
    )
    parser.add_argument(
        "--recursive",
        action="store_true",
        help="Search subdirectories for images.",
    )
    args = parser.parse_args()

    if sys.platform != "win32":
        print("Error: PyWall.py only supports Windows.", file=sys.stderr)
        return 1

    if not args.dir.is_dir():
        print(f"Error: Wallpaper directory not found: {args.dir}", file=sys.stderr)
        print("Pass --dir <path> or set the WALLPAPER_DIR environment variable.", file=sys.stderr)
        return 1

    images = find_images(args.dir, args.recursive)
    if not images:
        exts = ", ".join(sorted(IMAGE_EXTENSIONS))
        print(f"Error: No supported images ({exts}) found in {args.dir}", file=sys.stderr)
        return 1

    chosen = random.choice(images)
    if not set_wallpaper(chosen):
        print(f"Error: Failed to apply wallpaper: {chosen}", file=sys.stderr)
        return 1

    print(f"Wallpaper set to: {chosen}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
