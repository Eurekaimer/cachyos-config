#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

data_dir="${VENERAPLUS_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/com.github.veneraworks.veneraplus}"
manifest_file="$module_dir/sources.tsv"
backup_dir="${VENERAPLUS_BACKUP_DIR:-$HOME/.local/state/cachyos-config/module-backups/veneraplus}"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh uninstall veneraplus [--dry-run]

Removes only the ten book source scripts listed in sources.tsv whose current
SHA-256 still matches the pinned manifest. A script edited by the user or
updated inside VeneraPlus is kept with a warning. Settings, user data, .data
sidecars and module backups are deliberately left untouched.
EOF
}

while (($#)); do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        -h|--help)
            usage
            exit 0
            ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

module_require_linux
require_command sha256sum
[[ -f "$manifest_file" ]] || die "Missing source manifest: $manifest_file"

entries=()
while IFS=$'\t' read -r key _ _ dest _ _ _ sha; do
    [[ -z "${key//[[:space:]]/}" || "$key" == \#* ]] && continue
    [[ -n "$dest" && -n "$sha" ]] || die "Incomplete sources.tsv row for key '$key'"
    [[ "$dest" != */* && "$dest" != "." && "$dest" != ".." ]] \
        || die "Invalid destination filename for $key: $dest"
    [[ "$sha" =~ ^[0-9a-f]{64}$ ]] || die "Invalid SHA-256 for $key: $sha"
    entries+=("$key"$'\t'"$dest"$'\t'"$sha")
done <"$manifest_file"

if command -v pgrep >/dev/null 2>&1 && \
    pgrep -f 'venera-plus_pkg/venera-plus([[:space:]]|$)|/venera-plus([[:space:]]|$)' >/dev/null 2>&1; then
    if (( DRY_RUN )); then
        warn "VeneraPlus is running; exit it before a real uninstall."
    else
        die "VeneraPlus is running. Exit it completely before removing source scripts."
    fi
fi

removed=0
kept=0
for entry in "${entries[@]}"; do
    IFS=$'\t' read -r key dest sha <<<"$entry"
    target="$data_dir/comic_source/$dest"
    if [[ ! -e "$target" && ! -L "$target" ]]; then
        continue
    fi
    if [[ ! -f "$target" ]]; then
        warn "Keeping non-regular path: $target"
        kept=$((kept + 1))
        continue
    fi
    actual=$(sha256sum -- "$target")
    actual=${actual%% *}
    if [[ "$actual" == "$sha" ]]; then
        run rm -f -- "$target"
        removed=$((removed + 1))
    else
        warn "Keeping modified or updated source: $dest"
        kept=$((kept + 1))
    fi
done

if (( DRY_RUN )); then
    log "Would remove $removed module-managed source(s) and keep $kept other(s)"
    exit 0
fi
log "Removed $removed module-managed source(s); kept $kept other(s)"
log "Settings and user data untouched; pre-install backup remains at $backup_dir"
