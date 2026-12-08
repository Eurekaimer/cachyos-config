#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

install_path="${CAMPUS_BIN_DIR:-$HOME/.local/bin}/campus-login"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh uninstall campus-login [--dry-run]

Removes the campus-login launcher from ~/.local/bin (CAMPUS_BIN_DIR).

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_parse_standard_args usage "$@"

if [[ ! -e "$install_path" && ! -L "$install_path" ]]; then
    echo "campus-login 未安装，无需卸载。"
    exit 0
fi

run rm -f -- "$install_path"
if (( ! DRY_RUN )); then
    printf '已移除 %s\n' "$install_path"
fi
