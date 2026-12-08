#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

bin_dir="${CAMPUS_BIN_DIR:-$HOME/.local/bin}"
install_path="$bin_dir/campus-login"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh install campus-login [--dry-run]

Installs the campus-login launcher into ~/.local/bin (CAMPUS_BIN_DIR). The
launcher opens the campus portal in a private Zen profile in direct mode.

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_require_linux
module_parse_standard_args usage "$@"

module_install_file 0755 "$module_dir/campus-login" "$install_path"
if (( ! DRY_RUN )); then
    printf '已安装 campus-login 到 %s\n' "$install_path"
    printf '运行 campus-login 以直连模式打开校园网认证页。\n'
fi
