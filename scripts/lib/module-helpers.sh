#!/usr/bin/env bash
# Shared helpers for modules/<name>/{install,uninstall}.sh.
#
# They keep module scripts small and predictable: every command goes through
# run(), so --dry-run prints the exact command instead of executing it, and
# messages and error handling come from scripts/lib/common.sh.

# shellcheck source=scripts/lib/common.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/common.sh"

module_require_linux() {
    [[ "$(uname -s)" == Linux ]] || die "目前只支持 Linux。"
}

# Parse the flags every module shares: --dry-run and -h/--help. The caller
# passes its usage function name; anything else is rejected.
module_parse_standard_args() {
    local usage_fn=$1
    shift
    while (($#)); do
        case "$1" in
            --dry-run) DRY_RUN=1 ;;
            -h|--help)
                "$usage_fn"
                exit 0
                ;;
            *) die "Unknown option: $1 (see --help)" ;;
        esac
        shift
    done
}

# Back up an existing file or symlink to CACHYOS_MODULE_BACKUPS, keyed by
# basename so repeated installs keep exactly one generation. Missing targets
# are not an error: a first install has nothing to back up.
module_backup_path() {
    local target=$1
    [[ -e "$target" || -L "$target" ]] || return 0
    local backup_dir=${CACHYOS_MODULE_BACKUPS:-$HOME/.local/state/cachyos-config/module-backups}
    local backup_path
    backup_path="$backup_dir/$(basename -- "$target")"
    run mkdir -p -- "$backup_dir"
    run rm -rf -- "$backup_path"
    run cp -a -- "$target" "$backup_path" || die "备份 $target 失败"
    if (( ! DRY_RUN )); then
        printf '已备份旧版本到 %s\n' "$backup_path"
    fi
}

# Back up any existing destination, create its parent, then install the module
# payload with the requested mode.
module_install_file() {
    local mode=$1
    local src=$2
    local dst=$3
    [[ -e "$src" || -L "$src" ]] || die "模块缺少文件：$src"
    module_backup_path "$dst"
    run mkdir -p -- "$(dirname -- "$dst")"
    run install -m "$mode" -- "$src" "$dst"
}

# Reload, enable and start a user unit, then verify it is really active. The
# short settle delay covers units that fail during their first start.
module_enable_user_unit() {
    local unit=$1
    run systemctl --user daemon-reload
    run systemctl --user enable --now "$unit"
    if (( DRY_RUN )); then
        return 0
    fi
    sleep 2
    systemctl --user is-active --quiet "$unit" \
        || die "$unit 未能启动，查看 journalctl --user -u $unit"
}

# Disable and stop a user unit, remove the given files, then reload the daemon.
# A unit that is not enabled makes disable fail; that is expected on uninstall.
module_disable_user_unit() {
    local unit=$1
    shift
    run systemctl --user disable --now "$unit" 2>/dev/null || true
    if (($#)); then
        run rm -f -- "$@"
    fi
    run systemctl --user daemon-reload
}
