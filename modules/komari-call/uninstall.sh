#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

bin_dir="${KOMARI_BIN_DIR:-$HOME/.local/bin}"
link_path="$bin_dir/komari-call"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh uninstall komari-call [--dry-run]

Removes the ~/.local/bin/komari-call link (KOMARI_BIN_DIR) and uninstalls the
cargo-built binary when cargo installed it.

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_parse_standard_args usage "$@"

run rm -f -- "$link_path"
if (( DRY_RUN )); then
    exit 0
fi

if cargo uninstall komari-call >/dev/null 2>&1; then
    printf '已卸载 komari-call（~/.cargo/bin）。\n'
else
    printf 'komari-call 未通过 cargo 安装，已跳过（仅移除符号链接）。\n'
fi
