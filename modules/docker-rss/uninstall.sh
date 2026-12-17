#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

rss_dir="$HOME/Services/rss"
bin_dir="$HOME/.local/bin"
unit_dir="$HOME/.config/systemd/user"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh uninstall docker-rss [--dry-run]

Disables the rss-proxy.socket and rss-custom-feeds.timer user units, removes
the installed unit files and ~/.local/bin/rss-read. The ~/Services/rss stack
directory and Docker data are preserved.

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_parse_standard_args usage "$@"

module_disable_user_unit rss-proxy.socket \
    "$unit_dir/rss-proxy.socket" "$unit_dir/rss-proxy.service"
module_disable_user_unit rss-custom-feeds.timer \
    "$unit_dir/rss-custom-feeds.timer" "$unit_dir/rss-custom-feeds.service"
run rm -f -- "$bin_dir/rss-read"

if (( ! DRY_RUN )); then
    printf '已卸载 docker-rss 用户级单元与 rss-read。\n'
    printf '%s 与 Docker 数据保持不变。\n' "$rss_dir"
fi
