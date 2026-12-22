#!/usr/bin/env python3
"""Merge a portable VeneraPlus settings snapshot into an existing data file.

Usage: merge_settings.py SNAPSHOT TARGET

For appdata.json/syncdata.json snapshots (objects with a "settings" map), only
the keys from the snapshot's settings map are merged into the target. Existing
keys outside the snapshot -- search history, favorites, Bangumi credentials,
folder bindings and other local state -- are preserved.

For implicitData.json snapshots (a flat object), each snapshot key is written
while unknown target keys such as syncDeviceId are preserved. A missing target
is created from the snapshot. The target is replaced atomically; an existing
target that is not valid JSON or lacks a settings object is never overwritten.
"""

import json
import os
import sys
import tempfile


def fail(message: str) -> None:
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def load_object(path: str, label: str) -> dict:
    try:
        with open(path, "r", encoding="utf-8") as handle:
            value = json.load(handle)
    except FileNotFoundError:
        fail(f"{label} does not exist: {path}")
    except (OSError, json.JSONDecodeError) as exc:
        fail(f"cannot read {label} {path}: {exc}")
    if not isinstance(value, dict):
        fail(f"{label} root must be a JSON object: {path}")
    return value


def main() -> int:
    if len(sys.argv) != 3:
        fail("usage: merge_settings.py SNAPSHOT TARGET")
    snapshot_path, target_path = sys.argv[1], sys.argv[2]
    snapshot = load_object(snapshot_path, "snapshot")

    if os.path.lexists(target_path):
        merged = load_object(target_path, "target")
        if "settings" in snapshot:
            snapshot_settings = snapshot["settings"]
            if not isinstance(snapshot_settings, dict):
                fail(f"snapshot settings must be a JSON object: {snapshot_path}")
            target_settings = merged.get("settings")
            if not isinstance(target_settings, dict):
                fail(
                    f"existing target settings must be a JSON object: {target_path}"
                )
            target_settings.update(snapshot_settings)
        else:
            merged.update(snapshot)
    else:
        merged = snapshot

    target_dir = os.path.dirname(os.path.abspath(target_path))
    os.makedirs(target_dir, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".veneraplus-settings-", dir=target_dir)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(merged, handle, ensure_ascii=False, separators=(",", ":"))
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, target_path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
