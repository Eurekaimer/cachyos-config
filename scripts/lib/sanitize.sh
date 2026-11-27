#!/usr/bin/env bash
# Snapshot sanitizers: strip runtime state and credentials from a captured
# configuration tree before it is committed.
#
# Every rule is expressed relative to the root of the tree being cleaned, which
# is one application tree at a time (configs/apps/<app>/). Its layout mirrors
# the paths that app owns, so the rules below apply unchanged.
#
# shellcheck disable=SC2154  # warn/run/log come from scripts/lib/common.sh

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

    # Qt records recently visited paths in its project settings.
    if [[ -f "$root/.config/QtProject.conf" ]]; then
        sed -i -E '/^(history|lastVisited|qtVersion)=/d' \
            "$root/.config/QtProject.conf"
    fi

    # ani-rss snapshot must not publish downloader/API credentials or the
    # instance UUID (public repo); blank them like QtProject above.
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
    if [[ -f "$pi_settings" ]] && command -v python3 >/dev/null 2>&1; then
        python3 - "$pi_settings" <<'PY'
import json
import sys

path = sys.argv[1]
with open(path, encoding="utf-8") as handle:
    settings = json.load(handle)
settings.pop("deviceId", None)
with open(path, "w", encoding="utf-8") as handle:
    json.dump(settings, handle, indent=2, ensure_ascii=False)
    handle.write("\n")
PY
    fi
}

# Zen (Firefox-derived) keeps configuration and personal data in one profile.
# Only a fixed preference allowlist is portable; sync IDs, account identifiers,
# telemetry GUIDs and session/bookmark state must never be published.
sanitize_zen_config() {
    local root=${1%/}
    local prefs
    local profiles
    [[ -d "$root/.config/zen" ]] || return 0

    while IFS= read -r prefs; do
        [[ -n "$prefs" ]] || continue
        python3 - "$prefs" <<'PY'
import re
import sys

allowed = {
    "browser.contentblocking.category",
    "browser.fullscreen.autohide",
    "browser.toolbars.bookmarks.visibility",
    "browser.uiCustomization.state",
    "intl.locale.requested",
    "media.eme.enabled",
    "network.dns.disablePrefetch",
    "network.http.speculative-parallel-limit",
    "network.prefetch-next",
    "nimbus.rollouts.enabled",
    "privacy.clearOnShutdown_v2.formdata",
    "privacy.clearSiteData.browsingHistoryAndDownloads",
    "privacy.clearSiteData.cache",
    "privacy.clearSiteData.cookiesAndStorage",
    "privacy.globalprivacycontrol.was_ever_enabled",
    "sidebar.visibility",
    "zen.library.media.enabled",
    "zen.view.compact.enable-at-startup",
    "zen.view.use-single-toolbar",
}

path = sys.argv[1]
kept = []
with open(path, encoding="utf-8", errors="surrogateescape") as handle:
    for line in handle:
        match = re.match(r'user_pref\("([^"]+)",', line)
        if match and match.group(1) in allowed:
            kept.append(line.rstrip("\n"))

with open(path, "w", encoding="utf-8", errors="surrogateescape") as handle:
    handle.write("// Mozilla User Preferences\n")
    handle.write("// Filtered by scripts/lib/sanitize.sh: portable configuration keys only.\n")
    for line in kept:
        handle.write(line + "\n")
PY
    done < <(find "$root/.config/zen" -mindepth 2 -maxdepth 2 -name prefs.js -print)

    profiles="$root/.config/zen/profiles.ini"
    [[ -f "$profiles" ]] || return 0
    python3 - "$profiles" <<'PY'
import configparser
import sys
from pathlib import Path

path = Path(sys.argv[1])
parser = configparser.ConfigParser(interpolation=None)
parser.optionxform = str
parser.read(path, encoding="utf-8")
name = parser.get("Profile0", "Name", fallback="Default")
profile_path = parser.get("Profile0", "Path", fallback="")
if not profile_path:
    raise SystemExit(f"profiles.ini has no [Profile0] Path: {path}")
path.write_text(
    "[General]\n"
    "StartWithLastProfile=1\n"
    "Version=2\n"
    "\n"
    "[Profile0]\n"
    f"Name={name}\n"
    "IsRelative=1\n"
    f"Path={profile_path}\n"
    "Default=1\n",
    encoding="utf-8",
)
PY
}

# Full sanitizer for one tree root.
sanitize_tree() {
    sanitize_runtime_state "$1"
    sanitize_credentials "$1"
    sanitize_zen_config "$1"
}
