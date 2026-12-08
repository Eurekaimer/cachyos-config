#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/common.sh
source "$module_dir/../../scripts/lib/common.sh"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh install sddm [OPTIONS]

Installs the managed Sugar Candy Qt6 SDDM theme and its configuration by
delegating to scripts/sync-sddm-theme.sh. By default the wallpaper recorded in
modules/sddm/wallpaper.path is used (--from-snapshot), which is exactly what
restore-all.sh stage 4 does.

Options:
  --live               Use the current Noctalia wallpaper instead of the snapshot
  --wallpaper FILE     Install FILE as the theme background
  --dry-run            Validate inputs and print changes; change nothing
  -h, --help           Show this help

The sugar-candy submodule must be initialized first:
  git submodule update --init --recursive
EOF
}

from_snapshot=1
wallpaper=""
while (($#)); do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --live) from_snapshot=0 ;;
        --wallpaper)
            shift
            (($#)) || die "--wallpaper requires a file path"
            wallpaper=$1
            from_snapshot=0
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *) die "Unknown option: $1" ;;
    esac
    shift
done

sync_args=()
if (( from_snapshot )); then
    sync_args+=(--from-snapshot)
fi
if [[ -n "$wallpaper" ]]; then
    sync_args+=(--wallpaper "$wallpaper")
fi
if (( DRY_RUN )); then
    sync_args+=(--dry-run)
fi

exec "$REPO_ROOT/scripts/sync-sddm-theme.sh" ${sync_args[@]+"${sync_args[@]}"}
