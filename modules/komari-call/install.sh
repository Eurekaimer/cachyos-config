#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

repo_url="https://github.com/Eurekaimer/KOMABELIKA.git"
bin_dir="${KOMARI_BIN_DIR:-$HOME/.local/bin}"
cargo_home="${CARGO_HOME:-$HOME/.cargo}"
cargo_bin="$cargo_home/bin/komari-call"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh install komari-call [--dry-run]

Builds and installs komari-call from the KOMABELIKA repository with cargo,
then links it into ~/.local/bin (KOMARI_BIN_DIR). CARGO_HOME selects the cargo
install prefix (default ~/.cargo).

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_require_linux
module_parse_standard_args usage "$@"
command -v cargo >/dev/null 2>&1 || die "缺少 cargo。请先安装 Rust 工具链（rustup 或发行版 rust 包）。"
command -v git >/dev/null 2>&1 || die "请安装 git。"

printf '从 %s 构建安装 komari-call（首次构建需要几分钟）...\n' "$repo_url"
run cargo install --git "$repo_url" --locked --force komari-call
if (( ! DRY_RUN )); then
    [[ -x "$cargo_bin" ]] || die "构建完成但找不到 $cargo_bin，请检查 CARGO_HOME 设置。"
fi

run mkdir -p -- "$bin_dir"
run ln -sfn -- "$cargo_bin" "$bin_dir/komari-call"
if (( ! DRY_RUN )); then
    printf '已安装 komari-call：%s -> %s\n' "$bin_dir/komari-call" "$cargo_bin"
fi
