#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

require_non_root_user
start_now=0
while (($#)); do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --now) start_now=1 ;;
        -h|--help)
            cat <<'EOF'
Usage: scripts/restore-services.sh [--dry-run] [--now]

Enables captured system and user units that exist on the target machine.
--now also starts them immediately; without it, they start on next boot/login.
EOF
            exit 0
            ;;
        *) die "Unknown option: $1" ;;
    esac
    shift
done

enable_unit() {
    local scope=$1 unit=$2
    local -a list_command=(systemctl) enable_command=(sudo systemctl)
    if [[ "$scope" == user ]]; then
        list_command=(systemctl --user)
        enable_command=(systemctl --user)
    fi
    if ! grep -Fxq -- "$unit" \
        < <("${list_command[@]}" list-unit-files --no-legend "$unit" 2>/dev/null | awk '{print $1}'); then
        warn "${scope^} unit unavailable, skipped: $unit"
        return 0
    fi
    if (( start_now )); then
        run "${enable_command[@]}" enable --now "$unit"
    else
        run "${enable_command[@]}" enable "$unit"
    fi
}

log "Restoring system service enablement"
while IFS= read -r unit; do
    enable_unit system "$unit"
done < <(read_list "$REPO_ROOT/packages/services/system.txt")

log "Restoring user service enablement"
while IFS= read -r unit; do
    enable_unit user "$unit"
done < <(read_list "$REPO_ROOT/packages/services/user.txt")

log "Service enablement restored"
