#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_non_root_user
require_command pacman

captured_home=${HOME:?}
config_root="$REPO_ROOT/configs"
packages_root="$REPO_ROOT/packages"
manifest_root="$REPO_ROOT/manifests"

while (($#)); do
    case "$1" in
        -h|--help)
            cat <<'EOF'
Usage: scripts/capture.sh [--help]

Rebuilds the managed snapshot from the CURRENT machine into this repository:

  configs/apps/    per-application configuration under $HOME (source of truth)
  configs/system/  portable /etc snapshots
  configs/dconf/   desktop settings database export
  packages/        explicit pacman/AUR packages, toolchains, enabled services
  manifests/       portable path lists and the captured home directory

The $HOME layer is delegated to scripts/sync-configs.sh --to-snapshot, which
copies every path declared in configs/apps/<app>/paths, scrubs runtime state
and credentials, and regenerates manifests/home-paths.txt.

Run as the desktop user. Readable /etc files are copied directly; protected
ones are copied through sudo. Missing paths are reported and skipped; paths
that cannot be read keep their previous snapshot copy with a warning. If the
capture fails midway, the previous snapshot is restored unchanged.

After capture, review with scripts/audit.sh, then publish to sync other
machines:

  git add -A && git commit -m "sync: refresh snapshot" && git push

The snapshot is machine-portable: only configs/system/portable/ is restored,
and absolute paths referencing the captured home are rewritten for the target
user at restore time.
EOF
            exit 0
            ;;
        *) die "Unknown option: $1" ;;
    esac
    shift
done


copy_one() {
    local source=$1 destination=$2
    [[ -e "$source" || -L "$source" ]] || return 1
    mkdir -p -- "$(dirname -- "$destination")"
    if [[ -r "$source" ]]; then
        cp -a -- "$source" "$destination"
    elif sudo cp -a -- "$source" "$destination"; then
        sudo chown -R -- "$(id -u):$(id -g)" "$destination"
    else
        return 2
    fi
}

# Copy an allowlisted /etc tree. $HOME is handled by sync-configs.sh because it
# is derived from the application layer rather than captured directly.
capture_group() {
    local source_root=$1 destination_root=$2 manifest=$3
    local relative
    while IFS= read -r relative; do
        if ! copy_one "${source_root%/}/$relative" "${destination_root%/}/$relative"; then
            if [[ -e "$backup_root/${destination_root#"$config_root/"}/$relative" || -L "$backup_root/${destination_root#"$config_root/"}/$relative" ]]; then
                mkdir -p -- "$(dirname -- "${destination_root%/}/$relative")"
                cp -a -- "$backup_root/${destination_root#"$config_root/"}/$relative" "${destination_root%/}/$relative"
                warn "Kept previous snapshot (could not refresh): $relative"
            else
                warn "Skipped missing path: ${source_root%/}/$relative"
            fi
        fi
    done < <(read_list "$manifest")
}

log "Refreshing managed snapshots"
backup_root=$(mktemp -d)
capture_complete=0
# The /etc and dconf layers are moved aside first, so a failure halfway leaves
# the previous published snapshot intact. configs/apps and
# manifests/home-paths.txt are owned by sync-configs.sh, which keeps its own
# backup and rollback.
snapshot_dirs=(system dconf)
restore_previous() {
    local dir
    if (( capture_complete )); then
        rm -rf -- "$backup_root"
        return 0
    fi
    for dir in "${snapshot_dirs[@]}"; do
        [[ -e "$backup_root/$dir" || -L "$backup_root/$dir" ]] || continue
        rm -rf -- "${config_root:?}/$dir"
        mv -- "$backup_root/$dir" "$config_root/$dir"
    done
    rm -rf -- "$backup_root"
    die "Capture failed; previous snapshot restored"
}
trap restore_previous EXIT

for dir in "${snapshot_dirs[@]}"; do
    [[ -e "$config_root/$dir" || -L "$config_root/$dir" ]] || continue
    mv -- "$config_root/$dir" "$backup_root/$dir"
done
mkdir -p -- "$config_root/system/portable" "$config_root/dconf" \
    "$packages_root/inventory" "$packages_root/services" \
    "$packages_root/toolchains" "$manifest_root"

# The application layer lives in configs/apps/ (the only copy of the managed
# configuration); manifests/home-paths.txt is regenerated from it, with runtime
# state and credentials scrubbed (scripts/lib/sanitize.sh).
"$SCRIPT_DIR/sync-configs.sh" --to-snapshot

capture_group / "$config_root/system/portable" "$manifest_root/system-portable-paths.txt"

if command -v dconf >/dev/null 2>&1; then
    dconf dump / | python3 -c '
import sys

section = ""
for line in sys.stdin:
    if line.startswith("[") and line.rstrip().endswith("]"):
        section = line.rstrip()
    if section.startswith("[org/gnome/portal/filechooser/"):
        continue
    # gthumb records the last opened file and folder under both its browser
    # and its top-level section; both are runtime paths, not settings.
    if section.startswith("[org/gnome/gthumb") and line.startswith(
        (
            "startup-current-file=",
            "startup-location=",
            "session-current-file=",
            "session-location=",
        )
    ):
        continue
    sys.stdout.write(line)
' >"$config_root/dconf/user.ini"
else
    warn "dconf is unavailable; desktop dconf settings were not captured"
fi

log "Capturing package and service state"
# Record the current explicitly installed packages, regardless of source.
inventory_tmp=$(mktemp "$packages_root/inventory/.explicit.XXXXXXXX")
if ! pacman -Qqe | LC_ALL=C sort -u >"$inventory_tmp"; then
    rm -f -- "$inventory_tmp"
    die "Could not capture the explicitly installed package list"
fi
mv -- "$inventory_tmp" "$packages_root/inventory/explicit.txt"

if command -v rustup >/dev/null 2>&1; then
    rustup toolchain list | sed -E 's/[[:space:]]+\([^)]*\)//g' | LC_ALL=C sort -u >"$packages_root/toolchains/rustup.txt"
else
    : >"$packages_root/toolchains/rustup.txt"
fi

if [[ -f "$captured_home/.bun/install/global/package.json" ]]; then
    python3 - "$captured_home/.bun/install/global/package.json" "$packages_root/toolchains/bun.txt" <<'PY'
import json
import sys

source, destination = sys.argv[1:]
with open(source, encoding="utf-8") as handle:
    package = json.load(handle)
entries = {}
for section in ("dependencies", "devDependencies", "optionalDependencies"):
    entries.update(package.get(section, {}))
with open(destination, "w", encoding="utf-8") as handle:
    for name in sorted(entries):
        handle.write(f"{name}@{entries[name]}\n")
PY
    if command -v omp >/dev/null 2>&1; then
        omp_version=$(omp --version)
        omp_version=${omp_version#omp/}
        python3 - "$packages_root/toolchains/bun.txt" "$omp_version" <<'PY'
import sys

path, version = sys.argv[1:]
with open(path, encoding="utf-8") as handle:
    packages = handle.readlines()
with open(path, "w", encoding="utf-8") as handle:
    for package in packages:
        if package.startswith("@oh-my-pi/pi-coding-agent@"):
            package = f"@oh-my-pi/pi-coding-agent@{version}\n"
        handle.write(package)
PY
    fi
else
    : >"$packages_root/toolchains/bun.txt"
fi

# A service snapshot is not an install list. Only units provided by an installed
# package belong here: module- and hand-installed units (one-off experiments)
# exist only after their installer runs and would make restore-services.sh warn
# on every machine that never ran it.
capture_package_owned_units() {
    local scope=$1 unit path
    while IFS= read -r unit; do
        [[ -n "$unit" ]] || continue
        if [[ "$scope" == user ]]; then
            path=$(systemctl --user show -p FragmentPath --value "$unit" 2>/dev/null)
        else
            path=$(systemctl show -p FragmentPath --value "$unit" 2>/dev/null)
        fi
        [[ -n "$path" ]] || continue
        pacman -Qo "$path" >/dev/null 2>&1 || continue
        printf '%s\n' "$unit"
    done
}

capture_package_owned_units system < <(systemctl list-unit-files --state=enabled --no-legend | awk '$1 !~ /@\./ {print $1}') \
    | LC_ALL=C sort -u >"$packages_root/services/system.txt"
capture_package_owned_units user < <(systemctl --user list-unit-files --state=enabled --no-legend | awk '{print $1}') \
    | LC_ALL=C sort -u >"$packages_root/services/user.txt"

# restore-user.sh rewrites this path when the target home differs.
printf '%s\n' "$captured_home" >"$manifest_root/captured-home.txt"

capture_complete=1
log "Snapshot complete: $REPO_ROOT"
warn "Deliberately excluded: passwords, SSH/GPG keys, browser profiles, Clash profiles, NetworkManager connections, cookies, logs, caches, and .omp runtime state."
log "Next: ./scripts/audit.sh, then 'git add -A && git commit && git push' to sync other machines."
