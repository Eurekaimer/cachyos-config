#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

default_root="$HOME/Documents/Github/Obsidian"
root=$default_root
payload="$module_dir/payload"
vault_extras="$module_dir/vault-extras"
manifest_file="$module_dir/manifest.tsv"
backup_dir="${CACHYOS_MODULE_BACKUPS:-$HOME/.local/state/cachyos-config/module-backups}/obsidian"
shared_name=".obsidian-shared"

vault_names=(Working Math CS Research Soul Archive SocialScience)
managed_entries=(
    app.json
    appearance.json
    backlink.json
    command-palette.json
    graph.json
    hotkeys.json
    page-preview.json
    templates.json
    types.json
    webviewer.json
    plugins
    snippets
    themes
)

usage() {
    cat <<'EOF'
Usage: scripts/module.sh uninstall obsidian [OPTIONS]

安全撤销本模块的安装：
  - 有首次安装备份时，按备份恢复被覆盖的配置、资产与符号链接；
  - 没有备份或安装前不存在的路径，只删除与模块 payload/清单完全一致的文件
    与指向共享配置的符号链接；用户修改过的文件会保留并警告；
  - 不删除插件 data.json、未知插件数据、无关 .obsidian-shared 文件、笔记正文、
    workspace/workspaces、bookmarks 等任何非本模块内容。

Options:
  --root DIR  目标 Obsidian 库根目录（默认 $HOME/Documents/Github/Obsidian）
  --dry-run   只打印将执行的命令，不修改文件
  -h, --help  显示本帮助

注意：卸载前必须完全退出 Obsidian。
EOF
}

DRY_RUN=${DRY_RUN:-0}
while (($#)); do
    case "$1" in
        --root)
            shift
            (($#)) || die "--root 需要一个目录路径"
            root=$1
            ;;
        --dry-run) DRY_RUN=1 ;;
        -h|--help)
            usage
            exit 0
            ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
    shift
done

require_non_root_user
module_require_linux
require_command sha256sum

[[ -d "$root" ]] || die "目标库根目录不存在：$root"
root=$(cd -- "$root" && pwd -P)

if command -v pgrep >/dev/null 2>&1 && pgrep -x obsidian >/dev/null 2>&1; then
    if (( DRY_RUN )); then
        warn "Obsidian 正在运行；实际卸载前请先完全退出。"
    else
        die "检测到 Obsidian 正在运行。请先完全退出 Obsidian，再重新执行卸载。"
    fi
fi

[[ -f "$manifest_file" ]] || die "模块缺少资产清单：$manifest_file"

sha_of() {
    sha256sum -- "$1" | awk '{print $1}'
}

manifest_line() {
    [[ -n "$1" && "$1" != \#* && -n "$2" ]]
}

has_vault_dir() {
    local vault=$1
    [[ -d "$root/$vault" ]]
}

variant_for() {
    local vault=$1
    if [[ "$vault" == Working ]]; then
        printf 'working\n'
    else
        printf 'other\n'
    fi
}

vault_link_expected() {
    local vault=$1 entry=$2 variant=$3
    local up
    if [[ -n "$vault" ]]; then
        up="../.."
    else
        up=".."
    fi
    if [[ "$entry" == community-plugins.json || "$entry" == core-plugins.json ]]; then
        local base="${entry%.json}"
        printf '%s/%s/variants/%s.%s.json\n' "$up" "$shared_name" "$base" "$variant"
    else
        printf '%s/%s/%s\n' "$up" "$shared_name" "$entry"
    fi
}

vimrc_link_expected() {
    local vault=$1
    if [[ -n "$vault" ]]; then
        printf '../%s/vimrc\n' "$shared_name"
    else
        printf '%s/vimrc\n' "$shared_name"
    fi
}

backup_has() {
    local rel=$1
    [[ -e "$backup_dir/$rel" || -L "$backup_dir/$rel" ]]
}

restore_backup_path() {
    local rel=$1
    local src="$backup_dir/$rel"
    local dst="$root/$rel"
    if [[ -d "$dst" && ! -L "$dst" ]]; then
        warn "保留目标目录，不用备份文件覆盖：$dst"
        return 0
    fi
    run mkdir -p -- "$(dirname -- "$dst")"
    run rm -f -- "$dst"
    run cp -a -- "$src" "$dst"
}

remove_managed_link() {
    local target=$1
    local expected=$2
    if [[ -L "$target" ]]; then
        local actual
        actual=$(readlink -- "$target" 2>/dev/null || true)
        if [[ "$actual" == "$expected" ]]; then
            run rm -f -- "$target"
        else
            warn "保留非本模块的符号链接：$target -> $actual"
        fi
    elif [[ -d "$target" ]]; then
        : # 真实目录属于用户或目标库已有内容，保留
    elif [[ -e "$target" ]]; then
        warn "保留非符号链接文件：$target"
    fi
}

remove_payload_if_matches() {
    local rel=$1
    local target="$root/$shared_name/$rel"
    local src="$payload/$rel"
    if [[ -L "$target" || -d "$target" ]]; then
        warn "保留非本模块文件/目录：$target"
        return 0
    fi
    [[ -f "$target" ]] || return 0
    if cmp -s -- "$src" "$target"; then
        run rm -f -- "$target"
    else
        warn "保留内容已变化的文件：$target"
    fi
}

remove_asset_if_matches() {
    local sha=$1
    local rel=$2
    local target="$root/$shared_name/$rel"
    if [[ -L "$target" || -d "$target" ]]; then
        warn "保留非本模块文件/目录：$target"
        return 0
    fi
    [[ -f "$target" ]] || return 0
    if [[ "$(sha_of "$target")" == "$sha" ]]; then
        run rm -f -- "$target"
    else
        warn "保留内容已变化的资产：$target"
    fi
}

uninstall_vault() {
    local vault=$1
    local variant obs entry target expected rel vimrc_target vimrc_rel
    variant=$(variant_for "$vault")
    if [[ -n "$vault" ]]; then
        obs="$root/$vault/.obsidian"
    else
        obs="$root/.obsidian"
    fi

    if [[ -d "$obs" && ! -L "$obs" ]]; then
        for entry in "${managed_entries[@]}" community-plugins.json core-plugins.json; do
            target="$obs/$entry"
            if [[ -n "$vault" ]]; then
                rel="$vault/.obsidian/$entry"
            else
                rel=".obsidian/$entry"
            fi
            if backup_has "$rel"; then
                restore_backup_path "$rel"
            else
                expected=$(vault_link_expected "$vault" "$entry" "$variant")
                remove_managed_link "$target" "$expected"
            fi
        done
        if [[ -d "$obs" ]]; then
            run rmdir --ignore-fail-on-non-empty -- "$obs" || true
        fi
    elif [[ -L "$obs" || -e "$obs" ]]; then
        warn "目标 .obsidian 不是普通目录，跳过：$obs"
    fi

    if [[ -n "$vault" ]]; then
        vimrc_target="$root/$vault/.obsidian.vimrc"
        vimrc_rel="$vault/.obsidian.vimrc"
    else
        vimrc_target="$root/.obsidian.vimrc"
        vimrc_rel=".obsidian.vimrc"
    fi
    if backup_has "$vimrc_rel"; then
        restore_backup_path "$vimrc_rel"
    else
        remove_managed_link "$vimrc_target" "$(vimrc_link_expected "$vault")"
    fi
}

had_backup=0
if [[ -d "$backup_dir" ]]; then
    had_backup=1
else
    warn "未找到安装备份：$backup_dir。将只移除与模块内容完全一致的受管文件。"
fi

# 先处理各库符号链接与 Working 日记设置。
uninstall_vault ""
for vault in "${vault_names[@]}"; do
    has_vault_dir "$vault" || continue
    uninstall_vault "$vault"
done

if [[ -f "$root/Working/.obsidian/daily-notes.json" || -L "$root/Working/.obsidian/daily-notes.json" ]]; then
    if backup_has "Working/.obsidian/daily-notes.json"; then
        restore_backup_path "Working/.obsidian/daily-notes.json"
    elif [[ -f "$root/Working/.obsidian/daily-notes.json" ]] && \
         cmp -s -- "$vault_extras/Working/daily-notes.json" "$root/Working/.obsidian/daily-notes.json"; then
        run rm -f -- "$root/Working/.obsidian/daily-notes.json"
    else
        warn "保留已修改的 Working/.obsidian/daily-notes.json"
    fi
fi

# 再处理共享配置与第三方资产；未知文件与插件 data.json 一律不动。
if [[ -d "$root/$shared_name" ]]; then
    while IFS= read -r rel; do
        if backup_has "$shared_name/$rel"; then
            restore_backup_path "$shared_name/$rel"
        else
            remove_payload_if_matches "$rel"
        fi
    done < <(cd "$payload" && find . -type f -printf '%P\n' | LC_ALL=C sort)

    while IFS=$'\t' read -r sha rel; do
        manifest_line "$sha" "$rel" || continue
        if backup_has "$shared_name/$rel"; then
            restore_backup_path "$shared_name/$rel"
        else
            remove_asset_if_matches "$sha" "$rel"
        fi
    done < "$manifest_file"
else
    warn "未找到共享配置目录：$root/$shared_name（可能已卸载）"
fi

if (( had_backup )); then
    run rm -rf -- "$backup_dir"
fi

if (( ! DRY_RUN )); then
    log "Obsidian 模块已卸载；插件 data.json、未知插件数据、无关共享文件与笔记正文均保持不变。"
else
    warn "Dry run 完成：未修改任何文件。"
fi
