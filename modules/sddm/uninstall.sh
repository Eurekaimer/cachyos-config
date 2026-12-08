#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/common.sh
source "$module_dir/../../scripts/lib/common.sh"

theme_target="/usr/share/sddm/themes/sugar-candy-qt6"
config_target="/etc/sddm.conf.d/10-eurekaimer-theme.conf"

usage() {
    cat <<'EOF'
Usage: scripts/module.sh uninstall sddm [--dry-run]

Removes the installed Sugar Candy Qt6 theme and
/etc/sddm.conf.d/10-eurekaimer-theme.conf. The repository payload is kept, so
the theme can be reinstalled with scripts/module.sh install sddm.

Options:
  --dry-run   Print the commands that would run; change nothing
  -h, --help  Show this help
EOF
}

while (($#)); do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        -h|--help)
            usage
            exit 0
            ;;
        *) die "Unknown option: $1" ;;
    esac
    shift
done

require_non_root_user

found=0
for target in "$theme_target" "$config_target"; do
    if [[ -e "$target" || -L "$target" ]]; then
        found=1
        run sudo rm -rf -- "$target"
        if (( ! DRY_RUN )); then
            printf '已移除 %s\n' "$target"
        fi
    else
        printf '未找到 %s，跳过。\n' "$target"
    fi
done

if (( found == 0 )); then
    printf 'SDDM 主题未安装，无需卸载。\n'
fi
