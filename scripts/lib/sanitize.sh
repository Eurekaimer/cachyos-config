#!/usr/bin/env bash
# Snapshot sanitizers: strip runtime state and credentials from a captured
# configuration tree before it is committed.
#
# Every rule is expressed relative to the root of the tree being cleaned, which
# is one application tree at a time (configs/apps/<app>/). Its layout mirrors
# the paths that app owns, so the rules below apply unchanged.
#
# shellcheck disable=SC2154  # warn/run/log come from scripts/lib/common.sh

# Structured data transformations live in one Python stdlib tool; this file
# calls them instead of embedding heredocs.
SNAPSHOT_TOOLS=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/snapshot_tools.py

# Drop caches, histories and other filename-leaking runtime state.
sanitize_runtime_state() {
    local root=${1%/}

    # mpv keeps a playback cache and a history of played files.
    rm -rf -- "$root/.config/mpv/cache"
    rm -f -- "$root/.config/mpv/memo-history.log"

    # fcitx5 regenerates its keyboard-layout catalogue on every start, with the
    # layout descriptions written in the session's current locale ("键盘 - BQN"
    # versus "Keyboard - BQN"), so the file churns on its own and carries no
    # setting. It was the only reason `--check` reported drift after a restart.
    rm -f -- "$root/.config/fcitx5/conf/cached_layouts"

    # KOReader runtime state: reading history, caches and per-book databases.
    rm -rf -- "$root/.config/koreader/cache"
    rm -rf -- "$root/.config/koreader/data"
    rm -rf -- "$root/.config/koreader/clipboard"
    rm -rf -- "$root/.config/koreader/help"
    rm -rf -- "$root/.config/koreader/ota"
    rm -rf -- "$root/.config/koreader/screenshots"
    rm -f -- "$root/.config/koreader/history.lua"
    # With document_metadata_folder = "dir" KOReader keeps every book's .sdr
    # sidecar here instead of next to the file: reading position, highlights
    # and the original path of each document, i.e. the whole library history.
    rm -rf -- "$root/.config/koreader/docsettings"
    rm -f -- "$root/.config/koreader/settings/lookup_history.lua"
    # Reading statistics are telemetry about this machine's use; never publish.
    rm -f -- "$root/.config/koreader/settings/battery_stats.lua"
    # The Wikipedia lookup plugin keeps its own history: looked-up words plus the
    # book they came from, exactly the recent-file class of runtime state.
    rm -f -- "$root/.config/koreader/settings/wikipedia_history.lua"
    find "$root/.config/koreader/plugins" -mindepth 1 -maxdepth 1 \
        ! -name vimkeys.koplugin -exec rm -rf -- {} + 2>/dev/null || true
    find "$root/.config/koreader/scripts" "$root/.config/koreader/styletweaks" \
        -mindepth 1 -delete 2>/dev/null || true
    # `*.sqlite3*` also covers migration backups (`.sqlite3.bkp.<date>`) and
    # WAL/SHM sidecars; a bare `*.sqlite3` left a 0-byte backup in the snapshot.
    find "$root/.config/koreader/settings" -maxdepth 1 -name '*.sqlite3*' -delete 2>/dev/null || true
    find "$root/.config/koreader" -type f \
        \( -name '*.old' -o -name '*.bak-*' \) -delete 2>/dev/null || true

    # Plugin-generated config backups are machine-local history.
    find "$root/.config/sioyek" -maxdepth 1 -type f \
        -name '*.sioyek-ecdict-backup-*' -delete 2>/dev/null || true

    # Editor and tool backups (*.bak, *.old) are machine-local history too; a
    # restore reproduces the live file from the pristine copy, not the backup.
    find "$root" -type f \
        \( -name '*.bak' -o -name '*.bak-*' -o -name '*.old' \) -delete 2>/dev/null || true

    # Reader settings carry the last-opened book and last directory, which are
    # recent-file runtime state just like history.lua.
    if [[ -f "$root/.config/koreader/settings.reader.lua" ]]; then
        sed -i -e '/\["lastfile"\]/d' -e '/\["lastdir"\]/d' \
            "$root/.config/koreader/settings.reader.lua"
    fi

    # Wallpaper metadata written by the desktop's comment tool.
    rm -rf -- "$root/Pictures/Wallpapers/.comments"

    # pi keeps per-session transcripts (prompts, file contents, tool output) and
    # an installed dependency tree. History is not a recovery input and vendored
    # node_modules must never enter the repository, so both are pruned even if a
    # paths file ever declares the surrounding directory.
    rm -rf -- "$root/.pi/agent/sessions"
    rm -rf -- "$root/.pi/agent/npm/node_modules"
}

# Remove credentials and machine-identifying values while keeping the structure.
sanitize_credentials() {
    local root=${1%/} rc_file rc_path

    # OBS profiles contain reusable scene and encoder settings, but service.json
    # stores live-stream keys. Keep credentials out of the portable snapshot.
    local obs_profiles="$root/.config/obs-studio/basic/profiles"
    if [[ -d "$obs_profiles" ]]; then
        find "$obs_profiles" -type f \
            \( -name 'service.json' -o -name 'service.json.bak' \) -delete
    fi

    # Shell rc files export credentials for CLI tools (agent API keys, tokens).
    # Blank the values while keeping the variable names, so a restore reproduces
    # the structure and the user re-adds the secret from the password manager.
    # .zshenv is in this list because it is read by every zsh invocation and is
    # where this machine exports agent API keys.
    for rc_file in .zshrc .zshenv .bashrc .bash_profile; do
        rc_path="$root/$rc_file"
        [[ -f "$rc_path" ]] || continue
        sed -i -E \
            '/^[[:space:]]*(export[[:space:]]+)?[A-Za-z0-9_]*(KEY|TOKEN|SECRET|PASSWORD|PASSWD)[A-Za-z0-9_]*=/I s/=.*$/='"''"'/' \
            "$rc_path"
    done

    # ani-rss snapshot must not publish downloader/API credentials or the
    # instance UUID (public repo); blank them in place.
    if [[ -f "$root/Projects/ASS/config/config.v2.json" ]]; then
        sed -i -E \
            -e 's/("downloadToolPassword":)[[:space:]]*"[^"]*"/\1 ""/' \
            -e 's/("apiKey":)[[:space:]]*"[^"]*"/\1 ""/' \
            -e 's/("uuid":)[[:space:]]*"[^"]*"/\1 ""/' \
            -e 's/("password":)[[:space:]]*"[^"]*"/\1 ""/' \
            "$root/Projects/ASS/config/config.v2.json"
    fi

    # Keep the public snapshot useful without publishing the account email.
    if [[ -f "$root/.gitconfig" ]]; then
        git config --file "$root/.gitconfig" --unset-all user.email || true
    fi

    # pi (the pi coding agent) stores provider credentials in auth.json and a
    # per-machine identifier in settings.json. Neither is a recovery input:
    # drop auth.json (it holds live OAuth tokens and API keys) and strip only
    # the deviceId key, keeping providers, models and thinking levels.
    local pi_dir="$root/.pi/agent"
    rm -f -- "$pi_dir/auth.json"
    local pi_settings="$pi_dir/settings.json"
    if [[ -f "$pi_settings" ]]; then
        python3 "$SNAPSHOT_TOOLS" sanitize-pi "$pi_settings"
    fi
}

# Zen (Firefox-derived) keeps configuration and personal data in one profile.
# Only a fixed preference allowlist is portable; sync IDs, account identifiers,
# telemetry GUIDs and session/bookmark state must never be published.
sanitize_zen_config() {
    local root=${1%/}
    [[ -d "$root/.config/zen" ]] || return 0
    python3 "$SNAPSHOT_TOOLS" sanitize-zen "$root"
}

# Full sanitizer for one tree root.
sanitize_tree() {
    sanitize_runtime_state "$1"
    sanitize_credentials "$1"
    sanitize_zen_config "$1"
}
