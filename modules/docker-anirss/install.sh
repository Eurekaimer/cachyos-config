#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

bin_dir="${DOCKER_ASS_BIN_DIR:-$HOME/.local/bin}"
install_path="$bin_dir/docker-ass"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh install docker-anirss [--dry-run]

Installs the docker-ass helper into ~/.local/bin (DOCKER_ASS_BIN_DIR). It
manages the ani-rss compose stack in ~/Projects/ASS/docker-compose.yml, which
ANI_RSS_COMPOSE_FILE can override.

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_require_linux
module_parse_standard_args usage "$@"

module_install_file 0755 "$module_dir/docker-ass" "$install_path"
if (( ! DRY_RUN )); then
    printf '已安装 docker-ass 到 %s\n' "$install_path"
    printf '默认 compose 文件：$HOME/Projects/ASS/docker-compose.yml（可用 ANI_RSS_COMPOSE_FILE 覆盖）\n'
fi
