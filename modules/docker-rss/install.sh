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
Usage: scripts/module.sh install docker-rss [--dry-run]

Installs the personal RSS stack files under ~/Services/rss, the rss-read
helper under ~/.local/bin, and the systemd user units under
~/.config/systemd/user. It enables rss-proxy.socket and
rss-custom-feeds.timer, but never creates .env or starts Docker containers.

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_require_linux
module_parse_standard_args usage "$@"

module_install_file 0644 "$module_dir/compose.yaml" "$rss_dir/compose.yaml"
module_install_file 0644 "$module_dir/.env.example" "$rss_dir/.env.example"
module_install_file 0644 "$module_dir/nginx-autologin.conf.template" "$rss_dir/nginx-autologin.conf.template"
module_install_file 0644 "$module_dir/subscriptions.opml" "$rss_dir/subscriptions.opml"
module_install_file 0644 "$module_dir/miniflux-custom.css" "$rss_dir/miniflux-custom.css"
module_install_file 0644 "$module_dir/miniflux-custom.js" "$rss_dir/miniflux-custom.js"
module_install_file 0755 "$module_dir/scripts/generate_sutton_feed.py" "$rss_dir/scripts/generate_sutton_feed.py"
module_install_file 0755 "$module_dir/scripts/generate_knuth_feed.py" "$rss_dir/scripts/generate_knuth_feed.py"
run mkdir -p -- "$rss_dir/custom-feeds"

module_install_file 0755 "$module_dir/bin/rss-read" "$bin_dir/rss-read"

module_install_file 0644 "$module_dir/systemd/rss-proxy.socket" "$unit_dir/rss-proxy.socket"
module_install_file 0644 "$module_dir/systemd/rss-proxy.service" "$unit_dir/rss-proxy.service"
module_install_file 0644 "$module_dir/systemd/rss-custom-feeds.service" "$unit_dir/rss-custom-feeds.service"
module_install_file 0644 "$module_dir/systemd/rss-custom-feeds.timer" "$unit_dir/rss-custom-feeds.timer"

module_enable_user_unit rss-proxy.socket
module_enable_user_unit rss-custom-feeds.timer

if (( ! DRY_RUN )); then
    printf '已安装 docker-rss 到 %s\n' "$rss_dir"
    printf '后续步骤：\n'
    printf '  1. cp %s/.env.example %s/.env 并填写密码、Token 与 RSS_PROXY_SOCKET_DIR\n' "$rss_dir" "$rss_dir"
    printf '  2. cd %s && docker compose up -d --wait\n' "$rss_dir"
    printf '  3. 在 Miniflux 中导入 %s/subscriptions.opml\n' "$rss_dir"
fi
