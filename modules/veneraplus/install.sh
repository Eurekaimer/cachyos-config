#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

data_dir="${VENERAPLUS_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/com.github.veneraworks.veneraplus}"
settings_dir="$module_dir/settings"
manifest_file="$module_dir/sources.tsv"
merge_helper="$module_dir/merge_settings.py"
backup_dir="${VENERAPLUS_BACKUP_DIR:-$HOME/.local/state/cachyos-config/module-backups/veneraplus}"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh install veneraplus [OPTIONS]

Restores portable VeneraPlus settings and the ten pinned book sources into
~/.local/share/com.github.veneraworks.veneraplus (or $XDG_DATA_HOME):

  settings/appdata.json      merged into existing appdata.json
  settings/syncdata.json     merged into existing syncdata.json
  settings/implicitData.json merged into existing implicitData.json
  sources.tsv                ten source scripts fetched from pinned upstream
                             commits, each verified by SHA-256

Only portable keys are merged. Existing search history, favorites, reading
progress, Bangumi credentials, WebDAV/remote-storage accounts, deviceId and
source .data sidecars are preserved. A fresh data directory is created from the
sanitized snapshots. Managed files are backed up first to
~/.local/state/cachyos-config/module-backups/veneraplus (one generation).

Options:
  --dry-run          Print the commands that would run; change nothing
  --check            Verify installed source hashes and settings JSON; nonzero
                     on missing or mismatched files
  --source-dir DIR   Use local source scripts from DIR (named by the
                     destination column in sources.tsv) instead of downloading;
                     every file is still checked against its pinned SHA-256
  -h, --help         Show this help

Close VeneraPlus completely before a real restore; the installer refuses to
run while a venera-plus process is running so appdata.json cannot be overwritten
by the application on exit.
EOF
}

check_mode=0
source_dir=""
while (($#)); do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --check) check_mode=1 ;;
        --source-dir)
            (($# >= 2)) || die "--source-dir requires a directory"
            source_dir=$2
            shift
            ;;
        --source-dir=*) source_dir=${1#*=} ;;
        -h|--help)
            usage
            exit 0
            ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

module_require_linux
require_command python3
require_command sha256sum
if (( ! check_mode && ! DRY_RUN )) && [[ -z "$source_dir" ]]; then
    require_command curl
fi
[[ -f "$manifest_file" ]] || die "Missing source manifest: $manifest_file"
[[ -d "$settings_dir" ]] || die "Missing settings snapshot directory: $settings_dir"
if [[ -n "$source_dir" ]]; then
    [[ -d "$source_dir" ]] || die "Offline source directory does not exist: $source_dir"
fi

# Parse and validate sources.tsv once; every entry is then a record with
# eight tab-separated fields.
manifest_entries=()
while IFS=$'\t' read -r key name version dest repo commit upstream sha; do
    [[ -z "${key//[[:space:]]/}" || "$key" == \#* ]] && continue
    [[ -n "$name" && -n "$version" && -n "$dest" && -n "$repo" && -n "$commit" && -n "$upstream" && -n "$sha" ]] \
        || die "Incomplete sources.tsv row for key '$key'"
    [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "Invalid source key: $key"
    [[ "$dest" != */* && "$dest" != "." && "$dest" != ".." ]] \
        || die "Invalid destination filename for $key: $dest"
    [[ "$repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "Invalid repository for $key: $repo"
    [[ "$commit" =~ ^[0-9a-f]{40}$ ]] || die "Invalid pinned commit for $key: $commit"
    [[ "$upstream" != /* && "$upstream" != *..* && "$upstream" =~ ^[A-Za-z0-9_./-]+$ ]] \
        || die "Invalid upstream path for $key: $upstream"
    [[ "$sha" =~ ^[0-9a-f]{64}$ ]] || die "Invalid SHA-256 for $key: $sha"
    manifest_entries+=("$key"$'\t'"$name"$'\t'"$version"$'\t'"$dest"$'\t'"$repo"$'\t'"$commit"$'\t'"$upstream"$'\t'"$sha")
done <"$manifest_file"
(( ${#manifest_entries[@]} > 0 )) || die "No book sources found in $manifest_file"

verify_sha() {
    local file=$1 expected=$2 actual
    actual=$(sha256sum -- "$file")
    actual=${actual%% *}
    [[ "$actual" == "$expected" ]]
}

verify_json_object() {
    python3 -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    value = json.load(handle)
raise SystemExit(0 if isinstance(value, dict) else 1)
' "$1"
}

app_running() {
    command -v pgrep >/dev/null 2>&1 || return 1
    pgrep -f 'venera-plus_pkg/venera-plus([[:space:]]|$)|/venera-plus([[:space:]]|$)' >/dev/null 2>&1
}

ensure_app_closed() {
    app_running || return 0
    if (( DRY_RUN )); then
        warn "VeneraPlus is running; exit it completely before a real restore."
        return 0
    fi
    die "VeneraPlus is running. Exit it completely before restoring appdata.json."
}

# --check is read-only: report source hashes and settings JSON validity.
if (( check_mode )); then
    failures=0
    for entry in "${manifest_entries[@]}"; do
        IFS=$'\t' read -r key _name _version dest _repo _commit _upstream sha <<<"$entry"
        target="$data_dir/comic_source/$dest"
        if [[ ! -f "$target" ]]; then
            printf 'missing   %-24s %s\n' "$key" "$dest"
            failures=$((failures + 1))
        elif verify_sha "$target" "$sha"; then
            printf 'ok        %-24s %s\n' "$key" "$dest"
        else
            printf 'MISMATCH  %-24s %s\n' "$key" "$dest"
            failures=$((failures + 1))
        fi
    done
    for settings_name in appdata.json syncdata.json implicitData.json; do
        target="$data_dir/$settings_name"
        if [[ -f "$target" ]] && verify_json_object "$target" >/dev/null 2>&1; then
            printf 'ok        settings                 %s\n' "$settings_name"
        else
            printf 'missing/invalid settings        %s\n' "$settings_name"
            failures=$((failures + 1))
        fi
    done
    (( failures == 0 )) || die "$failures VeneraPlus check(s) failed"
    log "VeneraPlus settings and all ${#manifest_entries[@]} book sources verified"
    exit 0
fi

# Validate snapshots before touching the live directory.
for settings_name in appdata.json syncdata.json implicitData.json; do
    snapshot="$settings_dir/$settings_name"
    [[ -f "$snapshot" ]] || die "Missing settings snapshot: $snapshot"
    verify_json_object "$snapshot" || die "Invalid JSON snapshot: $snapshot"
done

ensure_app_closed

stage_dir=""
backup_stage=""
cleanup_stage() {
    [[ -n "$stage_dir" ]] && rm -rf -- "$stage_dir"
    [[ -n "$backup_stage" ]] && rm -rf -- "$backup_stage"
    return 0
}
trap cleanup_stage EXIT

run mkdir -p -- "$data_dir" "$data_dir/comic_source"
if (( ! DRY_RUN )); then
    stage_dir=$(mktemp -d "$data_dir/.veneraplus-restore.XXXXXXXX")
fi

# Download and verify every source before changing live files. A network,
# license/hash or key mismatch aborts with the live tree untouched.
for entry in "${manifest_entries[@]}"; do
    IFS=$'\t' read -r key _name version dest repo commit upstream sha <<<"$entry"
    url="https://raw.githubusercontent.com/$repo/$commit/$upstream"
    if (( DRY_RUN )); then
        if [[ -n "$source_dir" ]]; then
            print_cmd cp -- "$source_dir/$dest" "$data_dir/comic_source/$dest"
        else
            print_cmd curl -fsSL -o "$data_dir/comic_source/$dest" "$url"
        fi
        printf '    %s key=%s sha256=%s\n' "$dest" "$key" "$sha"
        continue
    fi
    staged="$stage_dir/$dest"
    if [[ -n "$source_dir" ]]; then
        [[ -f "$source_dir/$dest" ]] || die "Offline source file missing: $source_dir/$dest"
        cp -- "$source_dir/$dest" "$staged"
        log "Using local source $dest"
    else
        log "Downloading $key $version from $repo@${commit:0:12}"
        curl -fsSL --retry 2 --retry-delay 1 --connect-timeout 15 --max-time 120 \
            -o "$staged" "$url" \
            || die "Failed to download $url"
    fi
    verify_sha "$staged" "$sha" \
        || die "SHA-256 mismatch for $dest (expected $sha from $repo@$commit:$upstream)"
    grep -Eq "(^|[^A-Za-z0-9_])key[[:space:]]*=[[:space:]]*[\"']${key}[\"']" "$staged" \
        || die "Downloaded $dest does not declare the expected source key '$key'"
    chmod 0644 -- "$staged"
done

# Back up exactly the managed files (not caches, databases, logs or user data)
# into a single generation.
managed_files=(appdata.json syncdata.json implicitData.json)
for entry in "${manifest_entries[@]}"; do
    IFS=$'\t' read -r _key _name _version dest _repo _commit _upstream _sha <<<"$entry"
    managed_files+=("comic_source/$dest")
done
if (( DRY_RUN )); then
    log "Would back up existing managed files to $backup_dir (one generation)"
else
    run mkdir -p -- "$(dirname -- "$backup_dir")"
    backup_stage=$(mktemp -d "$(dirname -- "$backup_dir")/.veneraplus-backup.XXXXXXXX")
    for relative in "${managed_files[@]}"; do
        if [[ -e "$data_dir/$relative" || -L "$data_dir/$relative" ]]; then
            run mkdir -p -- "$backup_stage/$(dirname -- "$relative")"
            run cp -a -- "$data_dir/$relative" "$backup_stage/$relative"
        fi
    done
    run rm -rf -- "$backup_dir"
    run mv -- "$backup_stage" "$backup_dir"
    backup_stage=""
    log "Backed up existing managed files to $backup_dir"
fi

# Merge portable settings only; preserve every existing user-data key.
for settings_name in appdata.json syncdata.json implicitData.json; do
    snapshot="$settings_dir/$settings_name"
    target="$data_dir/$settings_name"
    run python3 "$merge_helper" "$snapshot" "$target"
    if (( ! DRY_RUN )); then
        log "Merged portable settings: $settings_name"
    fi
done

# Move staged sources into place atomically.
for entry in "${manifest_entries[@]}"; do
    IFS=$'\t' read -r key _name _version dest _repo _commit _upstream _sha <<<"$entry"
    target="$data_dir/comic_source/$dest"
    if (( DRY_RUN )); then
        log "Would install source $key -> $target"
    else
        run mv -f -- "$stage_dir/$dest" "$target"
    fi
done

if (( DRY_RUN )); then
    warn "Dry run only; no files were changed."
    exit 0
fi

failures=0
for entry in "${manifest_entries[@]}"; do
    IFS=$'\t' read -r key _name _version dest _repo _commit _upstream sha <<<"$entry"
    verify_sha "$data_dir/comic_source/$dest" "$sha" \
        || { warn "Post-install hash check failed for $key ($dest)"; failures=$((failures + 1)); }
done
for settings_name in appdata.json syncdata.json implicitData.json; do
    verify_json_object "$data_dir/$settings_name" \
        || { warn "Post-install JSON check failed for $settings_name"; failures=$((failures + 1)); }
done
(( failures == 0 )) || die "$failures post-install check(s) failed; inspect $backup_dir"

app_found=0
for candidate in \
    /usr/bin/venera-plus_pkg/venera-plus \
    "$HOME/.local/opt/venera-plus/usr/bin/venera-plus_pkg/venera-plus"; do
    [[ -x "$candidate" ]] && app_found=1
done
if command -v venera-plus >/dev/null 2>&1; then
    app_found=1
fi
if (( ! app_found )); then
    warn "VeneraPlus binary not found; settings and sources were written to $data_dir and will load after the app is installed."
fi

log "Restored ${#manifest_entries[@]} book sources and portable settings in $data_dir"
