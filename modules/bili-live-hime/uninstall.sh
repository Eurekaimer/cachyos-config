#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

project_dir="${BILI_LIVE_HIME_DIR:-$HOME/Projects/bili-live-hime}"
install_path="${BILI_LIVE_HIME_BIN_DIR:-$HOME/.local/bin}/bili-live-hime"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh uninstall bili-live-hime [--dry-run]

Removes the launcher only. The project checkout and its build artifacts stay
in BILI_LIVE_HIME_DIR (default ~/Projects/bili-live-hime).

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_parse_standard_args usage "$@"

if [[ ! -e "$install_path" && ! -L "$install_path" ]]; then
    echo "bili-live-hime 启动器未安装，无需卸载。"
    exit 0
fi

run rm -f -- "$install_path"
if (( ! DRY_RUN )); then
    printf '已移除 %s\n' "$install_path"
fi
printf '项目目录与构建产物保留在 %s。\n' "$project_dir"
