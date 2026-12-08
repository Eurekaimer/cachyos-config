#!/usr/bin/env python3
"""Structured snapshot operations for capture, sanitize and restore.

The shell scripts own control flow and user-facing reporting; this tool owns the
data transformations that are clearer as Python than as inline heredocs.
"""

from __future__ import annotations

import argparse
import configparser
import json
import re
import sys
from pathlib import Path
from typing import Iterable, TextIO

OMP_PACKAGE = "@oh-my-pi/pi-coding-agent"
BUN_SECTIONS = ("dependencies", "devDependencies", "optionalDependencies")

DCONF_DROP_SECTION_PREFIXES = ("[org/gnome/portal/filechooser/",)
GTHUMB_RUNTIME_PREFIXES = (
    "startup-current-file=",
    "startup-location=",
    "session-current-file=",
    "session-location=",
)

KOREADER_DICT = ".config/koreader/data/dict"

ZEN_PREFS_HEADER = (
    "// Mozilla User Preferences\n"
    "// Filtered by scripts/lib/sanitize.sh: portable configuration keys only.\n"
)
ZEN_PREF_RE = re.compile(r'user_pref\("([^"]+)",')
ZEN_ALLOWED_PREFS = frozenset(
    {
        "browser.contentblocking.category",
        "browser.fullscreen.autohide",
        "browser.toolbars.bookmarks.visibility",
        "browser.uiCustomization.state",
        "intl.locale.requested",
        "media.eme.enabled",
        "network.dns.disablePrefetch",
        "network.http.speculative-parallel-limit",
        "network.prefetch-next",
        "nimbus.rollouts.enabled",
        "privacy.clearOnShutdown_v2.formdata",
        "privacy.clearSiteData.browsingHistoryAndDownloads",
        "privacy.clearSiteData.cache",
        "privacy.clearSiteData.cookiesAndStorage",
        "privacy.globalprivacycontrol.was_ever_enabled",
        "sidebar.visibility",
        "zen.library.media.enabled",
        "zen.view.compact.enable-at-startup",
        "zen.view.use-single-toolbar",
    }
)


def filter_dconf(source: Iterable[str], destination: TextIO) -> None:
    """Drop file-chooser sections and gthumb's last-opened runtime keys."""
    section = ""
    for line in source:
        if line.startswith("[") and line.rstrip().endswith("]"):
            section = line.rstrip()
        if section.startswith(DCONF_DROP_SECTION_PREFIXES):
            continue
        # gthumb records the last opened file and folder under both its browser
        # and its top-level section; both are runtime paths, not settings.
        if section.startswith("[org/gnome/gthumb") and line.startswith(
            GTHUMB_RUNTIME_PREFIXES
        ):
            continue
        destination.write(line)


def export_bun(
    package_json: Path, output: Path, omp_version: str | None = None
) -> None:
    """Write sorted `name@version` lines for the global bun packages."""
    package = json.loads(package_json.read_text(encoding="utf-8"))
    entries: dict[str, str] = {}
    for section in BUN_SECTIONS:
        entries.update(package.get(section, {}))
    # The installed omp binary is authoritative; the recorded bun dependency
    # often lags behind it, so override in the same pass that writes the list.
    if omp_version is not None:
        entries[OMP_PACKAGE] = omp_version
    output.write_text(
        "".join(f"{name}@{entries[name]}\n" for name in sorted(entries)),
        encoding="utf-8",
    )


def sanitize_pi(settings_json: Path) -> None:
    """Strip pi's per-machine deviceId, keeping every other setting."""
    settings = json.loads(settings_json.read_text(encoding="utf-8"))
    settings.pop("deviceId", None)
    with settings_json.open("w", encoding="utf-8") as handle:
        json.dump(settings, handle, indent=2, ensure_ascii=False)
        handle.write("\n")


def _zen_pref_allowed(line: str) -> bool:
    match = ZEN_PREF_RE.match(line)
    return match is not None and match.group(1) in ZEN_ALLOWED_PREFS


def _filter_zen_prefs(prefs: Path) -> None:
    with prefs.open(encoding="utf-8", errors="surrogateescape") as handle:
        kept = [line for line in handle if _zen_pref_allowed(line)]
    with prefs.open("w", encoding="utf-8", errors="surrogateescape") as handle:
        handle.write(ZEN_PREFS_HEADER)
        for line in kept:
            handle.write(line.rstrip("\n") + "\n")


def _normalize_zen_profiles(profiles: Path) -> None:
    parser = configparser.ConfigParser(interpolation=None)
    parser.optionxform = str
    parser.read(profiles, encoding="utf-8")
    if not parser.has_section("Profile0"):
        raise SystemExit(f"profiles.ini has no [Profile0] section: {profiles}")
    name = parser.get("Profile0", "Name", fallback="Default")
    profile_path = parser.get("Profile0", "Path", fallback="")
    if not profile_path:
        raise SystemExit(f"profiles.ini has no [Profile0] Path: {profiles}")
    profiles.write_text(
        "[General]\n"
        "StartWithLastProfile=1\n"
        "Version=2\n"
        "\n"
        "[Profile0]\n"
        f"Name={name}\n"
        "IsRelative=1\n"
        f"Path={profile_path}\n"
        "Default=1\n",
        encoding="utf-8",
    )


def sanitize_zen(zen_root: Path) -> None:
    """Reduce every Zen profile to the portable preference allowlist."""
    zen = zen_root / ".config/zen"
    if not zen.is_dir():
        return
    for prefs in sorted(zen.glob("*/prefs.js")):
        _filter_zen_prefs(prefs)
    profiles = zen / "profiles.ini"
    if profiles.is_file():
        _normalize_zen_profiles(profiles)


def rewrite_home(target_home: Path, captured_home: str, manifest: Path) -> None:
    """Replace the captured home with the target home in managed text files."""
    old = captured_home.encode()
    new = str(target_home).encode()
    # Dictionary definitions are data, not configuration, even when plain text.
    dictionary_root = target_home / KOREADER_DICT
    dictionary_resolved = dictionary_root.resolve()

    for raw in manifest.read_text(encoding="utf-8").splitlines():
        relative = raw.split("#", 1)[0].strip()
        if not relative:
            continue
        root = target_home / relative
        paths = root.rglob("*") if root.is_dir() else (root,)
        for path in paths:
            if path == dictionary_root or dictionary_root in path.parents:
                continue
            if not path.is_file() or path.is_symlink():
                continue
            resolved = path.resolve()
            if resolved == dictionary_resolved or dictionary_resolved in resolved.parents:
                continue
            data = path.read_bytes()
            if b"\0" not in data and old in data:
                path.write_bytes(data.replace(old, new))


def _cmd_filter_dconf(_args: argparse.Namespace) -> None:
    filter_dconf(sys.stdin, sys.stdout)


def _cmd_export_bun(args: argparse.Namespace) -> None:
    export_bun(args.package_json, args.output, args.omp_version)


def _cmd_sanitize_pi(args: argparse.Namespace) -> None:
    sanitize_pi(args.settings_json)


def _cmd_sanitize_zen(args: argparse.Namespace) -> None:
    sanitize_zen(args.zen_root)


def _cmd_rewrite_home(args: argparse.Namespace) -> None:
    rewrite_home(args.target_home, args.captured_home, args.manifest_path)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="snapshot_tools.py", description=__doc__.splitlines()[0]
    )
    commands = parser.add_subparsers(dest="command", required=True)

    dconf = commands.add_parser(
        "filter-dconf", help="filter a dconf dump on stdin to stdout"
    )
    dconf.set_defaults(handler=_cmd_filter_dconf)

    bun = commands.add_parser(
        "export-bun", help="write the global bun package list as name@version"
    )
    bun.add_argument("package_json", type=Path)
    bun.add_argument("output", type=Path)
    bun.add_argument(
        "--omp-version",
        help=f"override {OMP_PACKAGE} with this installed version",
    )
    bun.set_defaults(handler=_cmd_export_bun)

    pi = commands.add_parser(
        "sanitize-pi", help="strip pi's deviceId from settings.json"
    )
    pi.add_argument("settings_json", type=Path)
    pi.set_defaults(handler=_cmd_sanitize_pi)

    zen = commands.add_parser(
        "sanitize-zen", help="filter Zen prefs.js and normalize profiles.ini"
    )
    zen.add_argument("zen_root", type=Path)
    zen.set_defaults(handler=_cmd_sanitize_zen)

    rewrite = commands.add_parser(
        "rewrite-home", help="rewrite captured-home paths in managed text files"
    )
    rewrite.add_argument("target_home", type=Path)
    rewrite.add_argument("captured_home")
    rewrite.add_argument("manifest_path", type=Path)
    rewrite.set_defaults(handler=_cmd_rewrite_home)

    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    args.handler(args)
    return 0


if __name__ == "__main__":
    sys.exit(main())
