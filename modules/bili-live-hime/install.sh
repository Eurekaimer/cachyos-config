#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

bin_dir="${BILI_LIVE_HIME_BIN_DIR:-$HOME/.local/bin}"
install_path="$bin_dir/bili-live-hime"
project_dir="${BILI_LIVE_HIME_DIR:-$HOME/Projects/bili-live-hime}"
clone_url="https://github.com/Rsplwe/bili-live-hime.git"
binary="$project_dir/src-tauri/target/release/bili-live-hime"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh install bili-live-hime [--dry-run]

Installs the launcher into ~/.local/bin (BILI_LIVE_HIME_BIN_DIR) and keeps the
upstream checkout in ~/Projects/bili-live-hime (BILI_LIVE_HIME_DIR). The
project is cloned when missing, npm dependencies are installed when
node_modules is absent, and the release binary is built when it is missing.

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_require_linux
module_parse_standard_args usage "$@"


# 项目缺失时从上游克隆：仓库是公开的，构建产物不进快照。
if [[ ! -d "$project_dir" ]]; then
    require_command git
    printf '未找到 %s，正在从上游克隆...\n' "$project_dir"
    run mkdir -p -- "$(dirname -- "$project_dir")"
    run git clone --depth 1 "$clone_url" "$project_dir" || die "克隆 $clone_url 失败。"
fi

# 依赖与产物：缺什么补什么，已有产物不重建（用 bili-live-hime --rebuild 手动重建）。
if [[ -d "$project_dir" && ! -d "$project_dir/node_modules" ]]; then
    require_command npm
    printf '正在安装 npm 依赖...\n'
    (cd "$project_dir" && run npm install) || die "npm install 失败。"
fi

if [[ -d "$project_dir" && ! -x "$binary" ]]; then
    require_command cargo
    require_command npm
    printf '正在构建发布版（首次约需数分钟）...\n'
    (cd "$project_dir" && run npm run tauri build -- --no-bundle) || die "Tauri 构建失败。"
fi

module_install_file 0755 "$module_dir/bili-live-hime" "$install_path"
if (( ! DRY_RUN )); then
    printf '已安装 bili-live-hime 到 %s\n' "$install_path"
    printf '运行 bili-live-hime 启动；重新构建加 --rebuild。\n'
fi
