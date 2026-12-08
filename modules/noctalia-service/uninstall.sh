#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

unit_path="$HOME/.config/systemd/user/noctalia.service"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh uninstall noctalia-service [--dry-run]

Disables noctalia.service and removes its unit file. Noctalia keeps running
until the next logout; niri's spawn-at-startup is not restored automatically.

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_parse_standard_args usage "$@"

if [[ ! -e "$unit_path" ]]; then
    echo "noctalia-service 未安装，无需卸载。"
    exit 0
fi

module_disable_user_unit noctalia.service "$unit_path"
if (( ! DRY_RUN )); then
    printf '已移除 %s\n' "$unit_path"
fi
printf 'niri 的 spawn-at-startup 不会自动恢复；需要 Noctalia 开机自启请在 autostart.kdl 手工加回。\n'
