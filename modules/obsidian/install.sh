#!/usr/bin/env bash
set -Eeuo pipefail

module_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/module-helpers.sh
source "$module_dir/../../scripts/lib/module-helpers.sh"

# 恢复 Obsidian 的配置与自写 CSS；第三方插件、主题、字体只从 --source-dir
# 按 manifest.tsv 的 SHA-256 校验后导入，不在本仓库内分发。

default_root="$HOME/Documents/Github/Obsidian"
root=$default_root
source_dir=${OBSIDIAN_SOURCE_DIR:-}
payload="$module_dir/payload"
plugin_data="$module_dir/plugin-data"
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
directory_entries=(plugins snippets themes)

usage() {
    cat <<'EOF'
Usage: scripts/module.sh install obsidian [OPTIONS]

恢复本机的 Obsidian 共享设置、自写片段、插件配置、主题、字体和社区插件资源。
默认目标是 $HOME/Documents/Github/Obsidian（多库笔记仓库根目录）。

第三方插件源码（main.js/styles.css/manifest.json 等）、主题 CSS、字体内嵌片段和
字体二进制不在本仓库内分发；安装时从 --source-dir 指定的可信 .obsidian-shared
快照按 manifest.tsv 的 SHA-256 校验后导入。目标库已存在同样的 .obsidian-shared
时可省略 --source-dir，安装器会直接从目标共享目录校验。

恢复内容：
  - 本模块 payload/ 中的共享设置、变体、4 个自写 CSS 片段和 vimrc
  - plugin-data/ 中的净化插件配置（仅在目标 data.json 不存在时写入，绝不覆盖已有）
  - manifest.tsv 中列出的第三方资产（校验 SHA-256 后导入，不删除其他文件）
  - 根库与已存在子库的 .obsidian 符号链接（Working 用 working 变体，其余 other）
  - Working 的 daily-notes.json 设置

明确不恢复：
  - 任何笔记正文
  - workspace.json / workspaces.json（窗口布局与最近打开文件）
  - bookmarks.json（个人书签）
  - 图片上传历史/加密数据（净化后的 data.json 中 uploadedImages 为空）
  - 任何账号、同步凭据或历史记录

Options:
  --root DIR         目标 Obsidian 库根目录（默认 $HOME/Documents/Github/Obsidian）
  --source-dir DIR   可信的 .obsidian-shared 快照目录（也可传包含它的库根目录）
  --dry-run          只打印将执行的命令，不修改文件
  -h, --help         显示本帮助

安装前必须完全退出 Obsidian。首次安装会把将被覆盖的旧文件备份到：
  $HOME/.local/state/cachyos-config/module-backups/obsidian
重复安装保留原始备份，不堆叠；不删除任何未知插件数据或无关的 .obsidian-shared 内容。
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
        --source-dir)
            shift
            (($#)) || die "--source-dir 需要一个目录路径"
            source_dir=$1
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

[[ -d "$root" ]] || die "目标库根目录不存在：$root。请先创建库，或用 --root DIR 指向已有目录。"
root=$(cd -- "$root" && pwd -P)
home_real=$(cd -- "$HOME" && pwd -P)
[[ "$root" != "/" && "$root" != "$home_real" ]] || die "拒绝把 $root 当作库根目录。"

[[ -f "$payload/appearance.json" ]] || die "模块 payload 不完整：$payload/appearance.json 缺失"
[[ -f "$manifest_file" ]] || die "模块缺少资产清单：$manifest_file"

if command -v pgrep >/dev/null 2>&1 && pgrep -x obsidian >/dev/null 2>&1; then
    if (( DRY_RUN )); then
        warn "Obsidian 正在运行；实际安装前必须先完全退出，否则退出时可能覆盖设置。"
    else
        die "检测到 Obsidian 正在运行。请先完全退出 Obsidian，再重新执行安装。"
    fi
fi

if [[ -z "$source_dir" ]]; then
    source_dir="$root/$shared_name"
    if [[ ! -d "$source_dir" ]]; then
        die "缺少第三方资产来源。请用 --source-dir DIR 指向可信的 .obsidian-shared 快照（或包含它的笔记库根目录）。"
    fi
fi
[[ -d "$source_dir" ]] || die "source-dir 不存在：$source_dir"
source_dir=$(cd -- "$source_dir" && pwd -P)
if [[ ! -d "$source_dir/plugins" && -d "$source_dir/$shared_name" ]]; then
    source_dir=$(cd -- "$source_dir/$shared_name" && pwd -P)
fi

sha_of() {
    sha256sum -- "$1" | awk '{print $1}'
}

manifest_line() {
    [[ -n "$1" && "$1" != \#* && -n "$2" ]]
}

# 预校验：确认源资产齐全且校验和一致，避免改动一半才发现缺文件。
verify_source_assets() {
    local sha rel src actual count=0
    while IFS=$'\t' read -r sha rel; do
        manifest_line "$sha" "$rel" || continue
        src="$source_dir/$rel"
        [[ -f "$src" ]] || die "源资产缺失：$src。请检查 --source-dir 是否指向完整且未改动的 .obsidian-shared。"
        actual=$(sha_of "$src")
        [[ "$actual" == "$sha" ]] || die "SHA-256 不匹配：$src
  期望：$sha
  实际：$actual"
        count=$((count + 1))
    done < "$manifest_file"
    (( count > 0 )) || die "manifest.tsv 没有任何资产条目"
    log "已校验 $count 个第三方资产的 SHA-256（$source_dir）"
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

is_directory_entry() {
    local entry=$1 item
    for item in "${directory_entries[@]}"; do
        [[ "$item" == "$entry" ]] && return 0
    done
    return 1
}

preflight_targets() {
    local rel target vault entry obs
    # 共享目录里的文件目标不能是真实目录（符号链接也不允许覆盖目录）。
    while IFS= read -r rel; do
        target="$root/$shared_name/$rel"
        if [[ -d "$target" && ! -L "$target" ]]; then
            die "目标路径是目录，拒绝覆盖：$target"
        fi
    done < <(cd "$payload" && find . -type f -printf '%P\n' | LC_ALL=C sort)

    while IFS=$'\t' read -r sha rel; do
        manifest_line "$sha" "$rel" || continue
        target="$root/$shared_name/$rel"
        if [[ -d "$target" && ! -L "$target" ]]; then
            die "目标路径是目录，拒绝覆盖：$target"
        fi
    done < "$manifest_file"

    while IFS= read -r rel; do
        target="$root/$shared_name/plugins/$rel/data.json"
        if [[ -d "$target" && ! -L "$target" ]]; then
            die "目标插件配置路径是目录，拒绝处理：$target"
        fi
    done < <(cd "$plugin_data" && find . -mindepth 2 -maxdepth 2 -type f -name data.json -printf '%h\n' | sed 's|^\./||' | LC_ALL=C sort -u)

    if [[ -e "$root/$shared_name" && ! -d "$root/$shared_name" ]]; then
        die "目标共享配置路径不是目录：$root/$shared_name"
    fi

    for vault in "" "${vault_names[@]}"; do
        if [[ -n "$vault" ]] && ! has_vault_dir "$vault"; then
            continue
        fi
        if [[ -n "$vault" ]]; then
            obs="$root/$vault/.obsidian"
        else
            obs="$root/.obsidian"
        fi
        if [[ -L "$obs" || ( -e "$obs" && ! -d "$obs" ) ]]; then
            die "目标 .obsidian 不是普通目录：$obs。请先手工处理，避免覆盖或转移未知配置。"
        fi
        [[ -d "$obs" ]] || continue
        for entry in "${managed_entries[@]}"; do
            target="$obs/$entry"
            if [[ -d "$target" && ! -L "$target" ]] && ! is_directory_entry "$entry"; then
                die "目标路径是目录，无法建立配置符号链接：$target"
            fi
        done
        if [[ -n "$vault" ]]; then
            if [[ -d "$root/$vault/.obsidian.vimrc" && ! -L "$root/$vault/.obsidian.vimrc" ]]; then
                die "目标 .obsidian.vimrc 是目录：$root/$vault/.obsidian.vimrc"
            fi
        fi
    done
    if [[ -d "$root/Working/.obsidian/daily-notes.json" && ! -L "$root/Working/.obsidian/daily-notes.json" ]]; then
        die "目标 Working daily-notes.json 是目录"
    fi
}

# 首次安装前备份任何将被覆盖的目标；无论文件还是符号链接都原样保存。
backup_existing() {
    local rel=$1
    local src="$root/$rel"
    local dst="$backup_dir/$rel"
    [[ -e "$src" || -L "$src" ]] || return 0
    [[ -d "$src" && ! -L "$src" ]] && return 0
    if [[ -e "$dst" || -L "$dst" ]]; then
        return 0
    fi
    run mkdir -p -- "$(dirname -- "$dst")"
    run cp -a -- "$src" "$dst"
}

backup_all_before_changes() {
    local rel target vault obs entry expected
    # 本模块自写的共享配置
    while IFS= read -r rel; do
        target="$root/$shared_name/$rel"
        [[ -e "$target" || -L "$target" ]] || continue
        if [[ ! -L "$target" && -f "$target" ]] && cmp -s -- "$payload/$rel" "$target"; then
            continue
        fi
        backup_existing "$shared_name/$rel"
    done < <(cd "$payload" && find . -type f -printf '%P\n' | LC_ALL=C sort)

    # 第三方资产（只备份内容不同的现有文件）
    while IFS=$'\t' read -r sha rel; do
        manifest_line "$sha" "$rel" || continue
        target="$root/$shared_name/$rel"
        [[ -e "$target" || -L "$target" ]] || continue
        if [[ ! -L "$target" && -f "$target" ]] && [[ "$(sha_of "$target")" == "$sha" ]]; then
            continue
        fi
        backup_existing "$shared_name/$rel"
    done < "$manifest_file"

    # 各库的符号链接/普通文件与 Working 日记设置
    for vault in "" "${vault_names[@]}"; do
        if [[ -n "$vault" ]] && ! has_vault_dir "$vault"; then
            continue
        fi
        if [[ -n "$vault" ]]; then
            obs="$root/$vault/.obsidian"
        else
            obs="$root/.obsidian"
        fi
        variant=$(variant_for "$vault")
        for entry in "${managed_entries[@]}" community-plugins.json core-plugins.json; do
            target="$obs/$entry"
            [[ -e "$target" || -L "$target" ]] || continue
            [[ -d "$target" && ! -L "$target" ]] && continue
            expected=$(vault_link_expected "$vault" "$entry" "$variant")
            if [[ -L "$target" ]] && [[ "$(readlink -- "$target" 2>/dev/null || true)" == "$expected" ]]; then
                continue
            fi
            if [[ -n "$vault" ]]; then
                backup_existing "$vault/.obsidian/$entry"
            else
                backup_existing ".obsidian/$entry"
            fi
        done
        expected=$(vimrc_link_expected "$vault")
        if [[ -n "$vault" ]]; then
            target="$root/$vault/.obsidian.vimrc"
            rel="$vault/.obsidian.vimrc"
        else
            target="$root/.obsidian.vimrc"
            rel=".obsidian.vimrc"
        fi
        if [[ -e "$target" || -L "$target" ]]; then
            if [[ -d "$target" && ! -L "$target" ]]; then
                :
            elif [[ -L "$target" ]] && [[ "$(readlink -- "$target" 2>/dev/null || true)" == "$expected" ]]; then
                :
            else
                backup_existing "$rel"
            fi
        fi
    done
    if [[ -f "$root/Working/.obsidian/daily-notes.json" ]] && \
       ! cmp -s -- "$vault_extras/Working/daily-notes.json" "$root/Working/.obsidian/daily-notes.json"; then
        backup_existing "Working/.obsidian/daily-notes.json"
    fi
}

replace_with_link() {
    local target=$1
    local link_target=$2
    if [[ -d "$target" && ! -L "$target" ]]; then
        warn "保留目标已有的真实目录，不替换为共享符号链接：$target"
        return 0
    fi
    if [[ -L "$target" ]]; then
        local current
        current=$(readlink -- "$target" 2>/dev/null || true)
        if [[ "$current" == "$link_target" ]]; then
            return 0
        fi
    fi
    run rm -f -- "$target"
    run mkdir -p -- "$(dirname -- "$target")"
    run ln -s -- "$link_target" "$target"
}

install_shared_payload() {
    local rel target src
    while IFS= read -r rel; do
        target="$root/$shared_name/$rel"
        src="$payload/$rel"
        if [[ ! -L "$target" && -f "$target" ]] && cmp -s -- "$src" "$target"; then
            continue
        fi
        run mkdir -p -- "$(dirname -- "$target")"
        run rm -f -- "$target"
        run cp -a -- "$src" "$target"
    done < <(cd "$payload" && find . -type f -printf '%P\n' | LC_ALL=C sort)
}

install_plugin_data_if_absent() {
    local id target src
    while IFS= read -r id; do
        target="$root/$shared_name/plugins/$id/data.json"
        src="$plugin_data/$id/data.json"
        if [[ -e "$target" || -L "$target" ]]; then
            log "保留已有插件配置（不覆盖）：$target"
            continue
        fi
        [[ -f "$src" ]] || continue
        run mkdir -p -- "$(dirname -- "$target")"
        run cp -a -- "$src" "$target"
    done < <(cd "$plugin_data" && find . -mindepth 2 -maxdepth 2 -type f -name data.json -printf '%h\n' | sed 's|^\./||' | LC_ALL=C sort -u)
}

install_assets() {
    local sha rel src target actual
    while IFS=$'\t' read -r sha rel; do
        manifest_line "$sha" "$rel" || continue
        src="$source_dir/$rel"
        target="$root/$shared_name/$rel"
        if [[ ! -L "$target" && -f "$target" ]]; then
            actual=$(sha_of "$target")
            if [[ "$actual" == "$sha" ]]; then
                continue
            fi
        fi
        if [[ "$src" == "$target" ]]; then
            die "源资产与目标为同一文件但校验不一致：$target"
        fi
        run mkdir -p -- "$(dirname -- "$target")"
        run rm -f -- "$target"
        run cp -a -- "$src" "$target"
    done < "$manifest_file"
}

wire_vaults() {
    local vault obs variant entry target expected
    for vault in "" "${vault_names[@]}"; do
        if [[ -n "$vault" ]] && ! has_vault_dir "$vault"; then
            continue
        fi
        if [[ -n "$vault" ]]; then
            obs="$root/$vault/.obsidian"
        else
            obs="$root/.obsidian"
        fi
        run mkdir -p -- "$obs"
        variant=$(variant_for "$vault")

        for entry in "${managed_entries[@]}"; do
            target="$obs/$entry"
            if [[ -d "$target" && ! -L "$target" ]] && is_directory_entry "$entry"; then
                warn "保留已有的本地目录：$target（该库暂不链接共享 $entry）"
                continue
            fi
            expected=$(vault_link_expected "$vault" "$entry" "$variant")
            replace_with_link "$target" "$expected"
        done

        expected=$(vault_link_expected "$vault" "community-plugins.json" "$variant")
        replace_with_link "$obs/community-plugins.json" "$expected"
        expected=$(vault_link_expected "$vault" "core-plugins.json" "$variant")
        replace_with_link "$obs/core-plugins.json" "$expected"

        if [[ -n "$vault" ]]; then
            target="$root/$vault/.obsidian.vimrc"
        else
            target="$root/.obsidian.vimrc"
        fi
        replace_with_link "$target" "$(vimrc_link_expected "$vault")"
    done
    if has_vault_dir Working; then
        run mkdir -p -- "$root/Working/.obsidian"
        run cp -a -- "$vault_extras/Working/daily-notes.json" \
            "$root/Working/.obsidian/daily-notes.json"
    fi
}

verify_source_assets
preflight_targets

first_install=0
if [[ ! -d "$backup_dir" ]]; then
    first_install=1
    run mkdir -p -- "$backup_dir"
fi
if (( first_install )); then
    backup_all_before_changes
else
    log "检测到已有安装备份，保留原始备份：$backup_dir"
fi

install_shared_payload
install_plugin_data_if_absent
install_assets
wire_vaults

if (( ! DRY_RUN )); then
    [[ -f "$root/$shared_name/appearance.json" ]] || die "写入共享配置失败：$root/$shared_name/appearance.json 不存在"
    [[ -L "$root/.obsidian/appearance.json" ]] || die "写入根库符号链接失败：$root/.obsidian/appearance.json"
    log "Obsidian 配置已恢复到 $root"
    printf '%s\n' \
        "已恢复：共享设置、自写片段、插件配置（仅缺失时）、按 SHA-256 校验的第三方资产和库符号链接。" \
        "已保留：未知插件数据、无关 .obsidian-shared 文件、笔记正文、workspace/workspaces、bookmarks。" \
        "接下来：启动 Obsidian 打开各库；首次打开需信任库并把「第三方插件」切到可用状态。" \
        "旧配置备份：$backup_dir（首次安装创建，重复安装不覆盖）。"
else
    warn "Dry run 完成：未修改任何文件。"
fi
