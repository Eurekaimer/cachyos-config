#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

unit_dir="$HOME/.config/systemd/user"
unit_path="$unit_dir/noctalia.service"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh install noctalia-service [--dry-run]

Installs ~/.config/systemd/user/noctalia.service and enables it, so Noctalia is
supervised by systemd and restarted two seconds after a crash. Remove any
spawn-at-startup "noctalia" line from niri's autostart.kdl to avoid a second
instance after the next login.

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

module_require_linux
module_parse_standard_args usage "$@"
command -v noctalia >/dev/null 2>&1 || die "缺少 /usr/bin/noctalia（原生 Noctalia v5 包）。"

module_install_file 0644 "$module_dir/noctalia.service" "$unit_path"
if (( ! DRY_RUN )); then
    printf '已安装 %s\n' "$unit_path"
fi

module_enable_user_unit noctalia.service

# niri 的 spawn-at-startup 若仍拉起 noctalia，下次登录会出现两个实例
autostart="$HOME/.config/niri/cfg/autostart.kdl"
if [[ -f "$autostart" ]] && grep -qE '^[[:space:]]*spawn-at-startup[[:space:]]+"noctalia"' "$autostart"; then
    printf '警告：%s 仍含 spawn-at-startup "noctalia"，请删除该行，否则重新登录会出现双实例。\n' "$autostart"
fi

if (( ! DRY_RUN )); then
    printf 'Noctalia 现由 systemd 托管：崩溃后 2 秒自动重生，手动重启用 systemctl --user restart noctalia.service。\n'
fi
