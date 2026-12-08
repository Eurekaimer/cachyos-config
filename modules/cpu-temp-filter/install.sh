#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

bin_dir="${CPU_TEMP_BIN_DIR:-$HOME/.local/bin}"
unit_dir="$HOME/.config/systemd/user"
install_path="$bin_dir/cpu-temp-filter"
unit_path="$unit_dir/cpu-temp-filter.service"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh install cpu-temp-filter [--dry-run]

Installs ~/.local/bin/cpu-temp-filter (CPU_TEMP_BIN_DIR for the binary) and
~/.config/systemd/user/cpu-temp-filter.service, then enables the unit. The
filter publishes a de-noised CPU temperature that Noctalia can read.

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_require_linux
module_parse_standard_args usage "$@"
command -v python3 >/dev/null 2>&1 || die "缺少 python3（过滤器是 python3 脚本）。"


module_install_file 0755 "$module_dir/cpu-temp-filter" "$install_path"
module_install_file 0644 "$module_dir/cpu-temp-filter.service" "$unit_path"
if (( ! DRY_RUN )); then
    printf '已安装 %s\n' "$install_path"
    printf '已安装 %s\n' "$unit_path"
fi

module_enable_user_unit cpu-temp-filter.service

if (( DRY_RUN )); then
    exit 0
fi

published="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/cpu-temp/temp1_input"
[[ -r "$published" ]] || die "服务已启动但 $published 还不存在，稍等 1 秒再检查"
printf '已发布过滤温度：%s（当前 %s）\n' "$published" "$(cat "$published")"

# Noctalia 只接受 temp*_input 文件名，且直接读绝对路径、不做 ~ 展开。
if command -v noctalia >/dev/null 2>&1; then
    configured="$(noctalia msg config-get system.monitor.cpu_temp_sensor_path 2>/dev/null || true)"
    printf 'Noctalia cpu_temp_sensor_path = %s\n' "${configured:-<未设置>}"
    if [[ "$configured" != *"/cpu-temp/temp1_input"* ]]; then
        printf '提示：把 ~/.config/noctalia/config.toml 的 [system.monitor].cpu_temp_sensor_path 指向 %s 后运行 noctalia msg config-reload。\n' "$published"
    fi
fi
