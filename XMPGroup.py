"""Update the <crs:Group> name across Adobe Lightroom/Camera Raw .xmp presets."""

from __future__ import annotations

import argparse
import re
from pathlib import Path
from xml.sax.saxutils import escape

GROUP_BLOCK_RE = re.compile(
    r"(<crs:Group\b[^>]*>.*?<rdf:li\s+xml:lang=\"x-default\">)(.*?)(</rdf:li>.*?</crs:Group>)",
    re.DOTALL,
)


def update_xmp_group(path: Path, group_name: str, dry_run: bool) -> str:
    """Return status: 'updated', 'unchanged', or 'skipped'."""
    content = path.read_text(encoding="utf-8")
    escaped_name = escape(group_name)

    def _replace(match: re.Match[str]) -> str:
        return f"{match.group(1)}{escaped_name}{match.group(3)}"

    updated, count = GROUP_BLOCK_RE.subn(_replace, content, count=1)
    if count == 0:
        return "skipped"
    if updated == content:
        return "unchanged"

    if not dry_run:
        path.write_text(updated, encoding="utf-8")
    return "updated"


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Rename <crs:Group> in Adobe Lightroom/Camera Raw .xmp preset files."
    )
    parser.add_argument("group", help="New group name to set.")
    parser.add_argument(
        "--dir",
        type=Path,
        default=Path("."),
        help="Root directory containing .xmp files (default: current directory).",
    )
    parser.add_argument(
        "--no-recursive",
        action="store_true",
        help="Only process .xmp files directly inside --dir.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Show which files would be updated without modifying them.",
    )
    args = parser.parse_args()

    if not args.dir.is_dir():
        print(f"Error: Directory not found: {args.dir}")
        return 1

    entries = args.dir.iterdir() if args.no_recursive else args.dir.rglob("*")
    xmp_files = sorted(p for p in entries if p.is_file() and p.suffix.lower() == ".xmp")

    if not xmp_files:
        print(f"No .xmp files found in {args.dir}")
        return 0

    counts = {"updated": 0, "unchanged": 0, "skipped": 0, "error": 0}
    prefix = "[DRY RUN] " if args.dry_run else ""

    for xmp_path in xmp_files:
        try:
            status = update_xmp_group(xmp_path, args.group, args.dry_run)
        except OSError as exc:
            print(f"[ERROR] {xmp_path}: {exc}")
            counts["error"] += 1
            continue
        except UnicodeDecodeError as exc:
            print(f"[ERROR] {xmp_path}: invalid UTF-8 ({exc})")
            counts["error"] += 1
            continue

        counts[status] += 1
        if status == "updated":
            print(f"{prefix}[UPDATED] {xmp_path}")
        elif status == "skipped":
            print(f"[SKIPPED] {xmp_path} (no <crs:Group> block found)")

    print(
        f"\nDone: {counts['updated']} updated, {counts['unchanged']} unchanged, "
        f"{counts['skipped']} skipped, {counts['error']} error(s)."
    )
    return 1 if counts["error"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
