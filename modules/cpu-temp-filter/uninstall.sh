#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

install_path="${CPU_TEMP_BIN_DIR:-$HOME/.local/bin}/cpu-temp-filter"
unit_path="$HOME/.config/systemd/user/cpu-temp-filter.service"
published="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/cpu-temp/temp1_input"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh uninstall cpu-temp-filter [--dry-run]

Disables cpu-temp-filter.service and removes its unit file and binary.

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_parse_standard_args usage "$@"

if [[ ! -e "$install_path" && ! -e "$unit_path" ]]; then
    echo "cpu-temp-filter 未安装，无需卸载。"
    exit 0
fi

module_disable_user_unit cpu-temp-filter.service "$unit_path" "$install_path"
if (( ! DRY_RUN )); then
    printf '已移除 %s 与 %s\n' "$install_path" "$unit_path"
fi
printf '发布文件 %s 随服务停止由 systemd 清理。\n' "$published"
printf 'Noctalia 的 [system.monitor].cpu_temp_sensor_path 仍指向该路径；改回自动探测请删掉该键后运行 noctalia msg config-reload。\n'
