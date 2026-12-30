#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"

failures=0

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    failures=$((failures + 1))
}

log "Checking shell syntax"
while IFS= read -r -d '' script; do
    bash -n "$script" || fail "Invalid shell syntax: ${script#"$REPO_ROOT/"}"
done < <(find "$REPO_ROOT/scripts" -type f -name '*.sh' -print0)

log "Checking module shell syntax"
while IFS= read -r -d '' script; do
    bash -n "$script" || fail "Invalid shell syntax: ${script#"$REPO_ROOT/"}"
done < <(find "$REPO_ROOT/modules" -mindepth 2 -maxdepth 2 -type f \
    \( -name 'install.sh' -o -name 'uninstall.sh' \) -print0)

log "Checking ShellCheck warnings"
if command -v shellcheck >/dev/null 2>&1; then
    shellcheck_targets=()
    while IFS= read -r -d '' script; do
        shellcheck_targets+=("$script")
    done < <(
        find "$REPO_ROOT/scripts" -type f -name '*.sh' -print0
        find "$REPO_ROOT/modules" -mindepth 2 -maxdepth 2 -type f \
            \( -name 'install.sh' -o -name 'uninstall.sh' \) -print0
    )
    if ((${#shellcheck_targets[@]})); then
        shellcheck -S warning "${shellcheck_targets[@]}" \
            || fail "ShellCheck reported warnings"
    fi
else
    warn "shellcheck is unavailable; ShellCheck gate skipped"
fi

log "Checking package profiles"
if [[ -d "$REPO_ROOT/packages/profiles" ]]; then
    # Every profile entry must resolve to a repository package or an AUR name.
    # Names that resolve nowhere are typos that would abort a restore halfway.
    while IFS= read -r profile_file; do
        while IFS= read -r package; do
            if ! pacman -Si -- "$package" >/dev/null 2>&1 && \
               ! pacman -Qq -- "$package" >/dev/null 2>&1 && \
               ! paru -Si --aur -- "$package" >/dev/null 2>&1; then
                fail "Could not verify repository, installed or AUR package: ${package} (${profile_file#"$REPO_ROOT/"})"
            fi
        done < <(read_list "$profile_file")
    done < <(find "$REPO_ROOT/packages/profiles" -type f -name '*.txt' | sort)
fi
# These were removed deliberately: model runtimes are a profile decision now.
# Match real entries only; a comment naming them is fine.
for banned in llama-cpp shelly; do
    banned_entries=$(grep -rIh --exclude-dir='.git' \
        -E "^[[:space:]]*${banned}[[:space:]]*(#.*)?$" \
        "$REPO_ROOT/packages/profiles" || true)
    [[ -z "$banned_entries" ]] || fail "Removed entry reappeared in a profile: $banned"
done

log "Checking protected core packages"
core_packages="$REPO_ROOT/packages/core.txt"
if [[ ! -s "$core_packages" ]]; then
    fail "Missing or empty core package list: packages/core.txt"
else
    while IFS= read -r package; do
        if ! grep -Fxq -- "$package" "$REPO_ROOT/packages/profiles/full.txt"; then
            fail "Core package missing from full profile: $package"
        fi
    done < <(read_list "$core_packages")
fi

log "Checking generated home manifest"
if [[ -d "$REPO_ROOT/configs/apps" ]]; then
    generated=$(mktemp)
    # shellcheck source=scripts/lib/profile.sh
    source "$REPO_ROOT/scripts/lib/profile.sh"
    apps_manifest "$REPO_ROOT" | cut -f2 | LC_ALL=C sort -u >"$generated"
    declared=$(mktemp)
    read_list "$REPO_ROOT/manifests/home-paths.txt" | LC_ALL=C sort -u >"$declared"
    if ! diff -q -- "$generated" "$declared" >/dev/null; then
        fail "manifests/home-paths.txt is out of date; run scripts/sync-configs.sh --to-snapshot"
    fi
    rm -f -- "$generated" "$declared"
    # One $HOME path, one owning app: two declarations would make restore order
    # decide which application's configuration survives.
    duplicates=$(apps_manifest "$REPO_ROOT" | cut -f2 | LC_ALL=C sort | uniq -d)
    [[ -z "$duplicates" ]] || fail "Path declared by more than one application: ${duplicates//$'\n'/, }"
fi

# configs/apps/ is the only copy of the managed configuration. The generated
# configs/home/ tree was a second copy of the same bytes and must not return.
[[ ! -e "$REPO_ROOT/configs/home" ]] || fail "configs/home must not exist; configs/apps/ is the only copy"

log "Checking pinned media defaults"
mimeapps="$REPO_ROOT/configs/apps/mimeapps/.config/mimeapps.list"
for mime in video/x-matroska video/mkv audio/flac audio/mpeg; do
    grep -qx -- "$mime=mpv.desktop" "$mimeapps" \
        || fail "mimeapps.list must pin $mime to mpv.desktop"
done

log "Checking forbidden private/runtime paths"
for forbidden in .ssh .gnupg .aws .kube google-chrome mozilla NetworkManager/system-connections com.rsplwe.bili-live-hime; do
    forbidden_path=$(find "$REPO_ROOT/configs" -path "*/$forbidden*" -print -quit || true)
    [[ -z "$forbidden_path" ]] || fail "Forbidden snapshot path found: $forbidden"
done
# The application layer mirrors $HOME, so the same rules apply to configs/apps/.
# The vendored micro syntax tree shadows micro's built-in definitions and must
# never come back.
if [[ -e "$REPO_ROOT/configs/apps/micro/.config/micro/syntax" ]]; then
    fail "configs/apps/micro/.config/micro/syntax must not exist (it shadows micro's built-in syntax definitions)"
fi
# Only the credential-free global routing script is portable; subscriptions,
# generated configurations, credentials and runtime state remain forbidden.
clash_rel=".local/share/io.github.clash-verge-rev.clash-verge-rev/profiles/Script.js"
clash_authored="$REPO_ROOT/configs/apps/clash-verge/$clash_rel"
clash_path=$(find "$REPO_ROOT/configs" -path '*/io.github.clash-verge-rev*' ! -type d \
    ! -path "$clash_authored" -print -quit || true)
[[ -z "$clash_path" ]] || fail "Forbidden snapshot path found: Clash Verge private/runtime data"
# .omp holds runtime state (agent db, logs, install-id, sessions) and stays forbidden.
# The portable set is secret-free configuration: frontend preferences, model/provider
# metadata (API keys must be env-var references), and custom theme JSON.
omp_path=$(find "$REPO_ROOT/configs" -path '*/.omp/*' ! -type d \
    ! -path '*/.omp/agent/config.yml' \
    ! -path '*/.omp/agent/models.yml' \
    ! -path '*/.omp/agent/themes/*.json' -print -quit || true)
[[ -z "$omp_path" ]] || fail "Forbidden snapshot path found: .omp"
# .pi (the pi coding agent) holds auth.json (live OAuth tokens and API keys),
# per-session transcripts, and an installed dependency tree; none are portable.
# The allowlist is the secret-free configuration set: provider/model preferences,
# the model catalog, and the dependency declaration (never node_modules).
pi_path=$(find "$REPO_ROOT/configs" -path '*/.pi/*' ! -type d \
    ! -path '*/.pi/agent/settings.json' \
    ! -path '*/.pi/agent/models-store.json' \
    ! -path '*/.pi/agent/npm/package.json' -print -quit || true)
[[ -z "$pi_path" ]] || fail "Forbidden snapshot path found: .pi"

# configs/apps/ is the single copy of every managed path, so the runtime paths
# the sanitizer drops are checked there directly.
for runtime_path in \
    configs/apps/mpv/.config/mpv/cache \
    configs/apps/mpv/.config/mpv/memo-history.log \
    configs/apps/koreader/.config/koreader/cache \
    configs/apps/koreader/.config/koreader/data \
    configs/apps/koreader/.config/koreader/clipboard \
    configs/apps/koreader/.config/koreader/help \
    configs/apps/koreader/.config/koreader/ota \
    configs/apps/koreader/.config/koreader/screenshots \
    configs/apps/koreader/.config/koreader/history.lua \
    configs/apps/koreader/.config/koreader/settings/battery_stats.lua \
    configs/apps/koreader/.config/koreader/settings/wikipedia_history.lua \
    configs/apps/koreader/.config/koreader/settings/bookinfo_cache.sqlite3 \
    configs/apps/koreader/.config/koreader/settings/statistics.sqlite3 \
    configs/apps/koreader/.config/koreader/settings/vocabulary_builder.sqlite3; do
    [[ ! -e "$REPO_ROOT/$runtime_path" ]] || fail "Runtime snapshot path found: $runtime_path"
done
# Editor and tool backups are machine-local history, never configuration.
backup_file=$(find "$REPO_ROOT/configs/apps" -type f \
    \( -name '*.bak' -o -name '*.bak-*' -o -name '*.old' \) -print -quit || true)
[[ -z "$backup_file" ]] || fail "Stale backup file found under configs/apps (the capture sanitizer deletes *.bak, *.bak-*, *.old)"

log "Checking stray build artifacts"
tracked_bytecode=$(git -C "$REPO_ROOT" ls-files -- '*__pycache__*' '*.pyc' '*.pyo' '*.pyd' || true)
[[ -z "$tracked_bytecode" ]] || fail "Tracked Python bytecode found: ${tracked_bytecode//$'\n'/, }"
configs_bytecode=$(find "$REPO_ROOT/configs" \( -type d -name __pycache__ -o -type f -name '*.py[cod]' \) -print -quit || true)
[[ -z "$configs_bytecode" ]] || fail "Python bytecode found under configs/: ${configs_bytecode#"$REPO_ROOT/"}"
while IFS= read -r -d '' module_dir; do
    [[ -f "$module_dir/install.sh" ]] || fail "Non-conforming module directory (missing install.sh): ${module_dir#"$REPO_ROOT/"}"
done < <(find "$REPO_ROOT/modules" -mindepth 1 -maxdepth 1 -type d -print0)
stray_archive=$(find "$REPO_ROOT" -maxdepth 1 -type f -name '*.tar.gz' -print -quit || true)
[[ -z "$stray_archive" ]] || fail "Stray archive at repository root: ${stray_archive#"$REPO_ROOT/"}"

log "Checking secret-shaped content"
secret_pattern="BEGIN (OPENSSH|RSA|EC|DSA) PRIVATE KEY|AKIA[0-9A-Z]{16}|Authorization:[[:space:]]*Bearer|(^|[^[:alnum:]])(password|passwd|api[_-]?key|access[_-]?token|client[_-]?secret)[[:space:]]*[:=][[:space:]]*[\"']?[^[:space:]\"']{8,}"
# Vendored uosc (mpv) ships its own public OpenSubtitles API key as a built-in
# default. Tolerate exactly that value; user overrides live in
# script-opts/uosc.conf and stay fully scanned, as does everything else.
uosc_public_key="b0rd16N0bp7DETMpO4pYZwIqmQkZbYQr"
# A template value that is nothing but an ${ENV_VAR} reference is not a secret.
env_ref_value='^[^:]+:[0-9]+:[[:space:]]*[^:=]*(password|passwd|api[_-]?key|access[_-]?token|client[_-]?secret)[[:space:]]*[:=][[:space:]]*["'"'"']?\$\{[A-Za-z_][A-Za-z0-9_]*\}["'"'"']?[[:space:]]*$'
while IFS= read -r match; do
    [[ -n "$match" ]] || continue
    fail "Potential secret: ${match#"$REPO_ROOT/"}"
done < <(grep -RInE -i --exclude='audit.sh' --exclude='PolkitWindow.qml' --exclude-dir='.git' --exclude-dir='.venv' --exclude-dir='__pycache__' --binary-files=without-match "$secret_pattern" "$REPO_ROOT" \
    | grep -vF -- "$uosc_public_key" \
    | grep -viE '^[^:]+:[0-9]+:[[:space:]]*api[_-]?key:[[:space:]]*[A-Z][A-Z0-9_]{7,}[[:space:]]*$' \
    | grep -viE -- "$env_ref_value" || true)

log "Checking escaping symlinks"
while IFS= read -r -d '' link; do
    target=$(readlink -f -- "$link" || true)
    [[ -z "$target" || "$target" == "$REPO_ROOT"/* ]] || fail "Symlink leaves repository: ${link#"$REPO_ROOT/"} -> $target"
done < <(find "$REPO_ROOT/configs" -type l -print0)

log "Checking GitHub file-size limit"
while IFS= read -r -d '' file; do
    size=$(stat -c %s "$file")
    (( size < 90000000 )) || fail "File is 90 MB or larger: ${file#"$REPO_ROOT/"}"
done < <(
    find "$REPO_ROOT" \
        -path "$REPO_ROOT/.git" -prune -o \
        -path '*/.venv' -prune -o \
        -type f -print0
)

if (( failures )); then
    die "$failures audit check(s) failed; do not publish this snapshot"
fi
log "Audit passed"
