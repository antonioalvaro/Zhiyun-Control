#!/usr/bin/env python3
"""Idempotently injects BLE permissions and entitlements into Flutter platform files."""

from __future__ import annotations

import argparse
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent


def _read_snippet(rel_path: str, indent: str) -> str:
    raw_lines = (ROOT / rel_path).read_text(encoding="utf-8").splitlines()
    filtered = [
        line for line in raw_lines if not line.lstrip().startswith("<!-- Paste ")
    ]
    indented = [f"{indent}{line}" if line.strip() else "" for line in filtered]
    return "\n".join(indented).strip("\n") + "\n"


def _insert_before_last_dict_close(
    plist_path: Path, snippet_rel_path: str, marker: str, required: bool
) -> None:
    if not plist_path.exists():
        if required:
            raise FileNotFoundError(f"Expected file not found: {plist_path}")
        print(f"Skipping missing file: {plist_path}")
        return

    content = plist_path.read_text(encoding="utf-8")
    if marker in content:
        print(f"Already configured: {plist_path}")
        return

    close_idx = content.rfind("</dict>")
    if close_idx == -1:
        raise ValueError(f"Could not find </dict> in {plist_path}")

    line_start = content.rfind("\n", 0, close_idx) + 1
    dict_indent = content[line_start:close_idx]
    entry_indent = "\t" if "\t" in dict_indent or "<key>" in content and "\t<key>" in content else "    "
    # Plist root </dict> usually has 0 leading spaces; preserve dict_indent + 1 tab/indent.
    snippet = _read_snippet(snippet_rel_path, f"{dict_indent}{entry_indent}")

    prefix = content[:line_start]
    if prefix and not prefix.endswith("\n"):
        prefix += "\n"
    updated = prefix + snippet + content[line_start:]
    plist_path.write_text(updated, encoding="utf-8")
    print(f"Updated {plist_path}")


def configure_android(*, required: bool) -> None:
    manifest_path = ROOT / "android/app/src/main/AndroidManifest.xml"
    if not manifest_path.exists():
        if required:
            raise FileNotFoundError(f"Expected file not found: {manifest_path}")
        print(f"Skipping missing file: {manifest_path}")
        return

    content = manifest_path.read_text(encoding="utf-8")
    if "android.permission.BLUETOOTH_SCAN" in content:
        print(f"Already configured: {manifest_path}")
        return

    match = re.search(r"^([ \t]*)<application\b", content, flags=re.MULTILINE)
    if match is None:
        raise ValueError(f"Could not find <application in {manifest_path}")

    indent = match.group(1)
    snippet = _read_snippet("platform_config/android_permissions.xml", indent)
    insert_at = match.start()
    updated = content[:insert_at] + snippet + content[insert_at:]
    manifest_path.write_text(updated, encoding="utf-8")
    print(f"Updated {manifest_path}")


def configure_macos(*, required: bool) -> None:
    _insert_before_last_dict_close(
        ROOT / "macos/Runner/Info.plist",
        "platform_config/apple_info_plist_keys.xml",
        "NSBluetoothAlwaysUsageDescription",
        required=required,
    )
    for entitlements_rel in (
        "macos/Runner/DebugProfile.entitlements",
        "macos/Runner/Release.entitlements",
    ):
        _insert_before_last_dict_close(
            ROOT / entitlements_rel,
            "platform_config/macos_entitlements.xml",
            "com.apple.security.device.bluetooth",
            required=required,
        )


def configure_ios(*, required: bool) -> None:
    _insert_before_last_dict_close(
        ROOT / "ios/Runner/Info.plist",
        "platform_config/apple_info_plist_keys.xml",
        "NSBluetoothAlwaysUsageDescription",
        required=required,
    )


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(
        description="Apply BLE permissions and entitlements to generated Flutter runners."
    )
    parser.add_argument(
        "target",
        nargs="?",
        default="all",
        choices=("all", "android", "macos", "ios"),
        help="Target platform to configure (default: all).",
    )
    args = parser.parse_args(argv)

    if args.target in ("all", "android"):
        configure_android(required=args.target == "android")
    if args.target in ("all", "macos"):
        configure_macos(required=args.target == "macos")
    if args.target in ("all", "ios"):
        configure_ios(required=args.target == "ios")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
