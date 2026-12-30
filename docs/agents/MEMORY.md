# MEMORY — durable knowledge for agents

Load this before changing the repository. It records what is true, why, and
what will bite you. Directory layout and data flow live in `ARCHITECTURE.md`;
open gaps live in `TASKS.md`.

## Four layers, one entry point each

| Layer | Source of truth | Single entry point |
|---|---|---|
| Packages | `packages/profiles/*.txt` (install input) | `scripts/profile.sh` |
| Configuration | `configs/apps/<app>/` | `scripts/sync-configs.sh` |
| Optional modules | `modules/<name>/` | `scripts/module.sh` |
| Recovery | `scripts/` + `manifests/` | `scripts/restore-all.sh` |

## Invariants

- **`configs/apps/<app>/` is the only copy of the managed configuration.**
  `scripts/restore-user.sh` reads it back directly; there is no generated
  `configs/home/` install tree, and `scripts/audit.sh` fails if one reappears.
- **`manifests/home-paths.txt` is generated** from `configs/apps/*/paths` by the
  same script; `scripts/audit.sh` fails when the two disagree.
- **`packages/inventory/explicit.txt` records pacman's explicit install
  reasons**, from repositories and foreign sources, without dependencies.
  It is capture output, not a package-install input. Package installation reads
  `packages/profiles/` and `packages/required-extra.txt`; captured services and
  toolchains are also used during recovery.
- **Core software is protected.** Never uninstall a package in
  `packages/core.txt` or remove it from the full profile unless the user first
  explicitly changes its tier. Other packages remain unclassified, not
  automatically removable; ask before any package operation.
- **Publishing is capture → audit → commit.** `scripts/capture.sh` rewrites the
  snapshot from the live machine, `scripts/audit.sh` refuses to publish when a
  secret, a runtime path or a stale backup leaked in, and only then does the
  operator `git add/commit/push`. Nothing else tracks sync position, and no
  per-machine state file is committed; `scripts/sync-configs.sh --check` is the
  only way to ask whether the live `$HOME` still matches.
- **`niri`, `noctalia`, `zsh`, `nodejs` must be listed in every profile.**
  Profile membership and pacman's explicit/dependency install reasons differ.
- **The desktop shell is native `/usr/bin/noctalia`**, observed as
  `v5.2.1 (5.2.1-1-dirty)` on 2026-10-10 and `v5.4.1 (5.4.1-1-dirty)` on
  2026-11-01. Use `noctalia msg`, not QuickShell IPC.
  Profiles do not explicitly install `noctalia-shell` or `noctalia-qs`; leave
  the CachyOS meta package and existing system packages alone.
- **`~/.local/state/noctalia/settings.toml` must open with a `config_version`
  the installed package accepts.** `noctalia 5.4.1` accepts `14` and rejects
  `15` with “Config Error: version 15 is newer than version 14”; a snapshot
  captured under an older binary can therefore break a restore. Check the first
  line after restoring it. Observed 2026-11-07: this workstation runs
  `noctalia 5.4.0-1.1` and accepts `config_version = 16`, so a snapshot taken
  here can be rejected by an older laptop build — the shell then falls back to
  default bar/tray layout, which looks like "the config did not sync".
- **Wallpaper and transitions are declarative.** `[wallpaper.default].path` and
  `[wallpaper.last].path` are both
  `Pictures/Wallpapers/project_mifeng.png`. `transition` is a candidate pool,
  so a single entry pins the effect: `[wallpaper]` and `[lockscreen]` each hold
  `transition = ["fade"]`; the lock screen has its own duration and edge
  smoothness and does not inherit from `[wallpaper]`.
- **`/etc/vconsole.conf` must name a keymap `kbd` actually ships.** `KEYMAP=cn`
  does not exist (`/usr/share/kbd/keymaps` has no `cn`/`zh`), so the initramfs
  stage of `systemd-vconsole-setup` fails with `loadkeys: Unable to open file:
  cn` three times before plymouth hides it — that is the "failed to open" line
  seen at boot, and it is a virtual console unit, not a virtual machine. The
  console is pinned to `us`; `XKBLAYOUT=cn` stays because it only drives X11
  (`/etc/X11/xorg.conf.d/00-keyboard.conf` reads it too). The `sd-vconsole` hook
  embeds the file into the initramfs, so editing it requires
  `update-initramfs` (`limine-mkinitcpio`; images land in
  `/boot/<machine-id>/<kernel>/initramfs`, not `/boot/initramfs-*.img`).
- **`libvirtd.service` is deliberately not enabled.** Only the libvirt sockets
  (`libvirtd{,-ro,-admin}.socket`, `virtlockd{,-admin}.socket`,
  `virtlogd{,-admin}.socket`) are enabled, so the daemon starts on the first real
  client connection. `QEMU-win10` lives in `qemu:///session`, has no autostart
  link, and is started by hand with `manage.sh start`; `virbr0` therefore appears
  only when system-level libvirt is first used. `restore-services.sh` only
  enables, so a machine that already had the daemon enabled needs
  `sudo systemctl disable --now libvirtd.service` after restoring.
- **TeX Live is exactly four packages**: `texlive-basic texlive-latex
  texlive-latexrecommended texlive-langchinese`. `xelatex` and its
  `xelatex.ini` format definition ship in `texlive-basic`; `texlive-xetex`
  adds only Arabic/Persian font mappings and is deliberately absent.
- **`configs/apps/micro/.config/micro/syntax` must not exist.** The 146 vendored
  YAML files shadow micro's built-in syntax definitions. `scripts/audit.sh`
  asserts its absence.
- **Recovery writes only `configs/system/portable/`.** No disk UUIDs,
  `/etc/machine-id`, `/etc/fstab`, or `/etc/hostname` are read or written, and
  location-generated files such as `mirrorlist` are never restored.
- **Module state is declared, not guessed.** A module's `installed-check` file
  lists the absolute paths (with `$HOME`) that must exist after install;
  `scripts/module.sh list` reports `unknown` when the file is missing.
- **`modules/campus-login` installs `~/.local/bin/campus-login`** on THIS
  workstation (`./scripts/module.sh install campus-login`; `installed-check`
  is `$HOME/.local/bin/campus-login`). It refuses to run unless
  `xdg-settings get default-web-browser` returns `zen.desktop` and
  `zen-browser` is on `PATH`; any other default browser, a failed query or a
  missing binary prints a Chinese error and exits non-zero — it must never
  start a different browser or fall back to plain `xdg-open`. On success it
  clears every proxy variable, creates a private `mktemp -d` profile
  (`umask 077`, parent overridable via `TMPDIR`) holding only
  `user_pref("network.proxy.type", 0);`, and runs
  `zen-browser --no-remote --profile <tmp> --new-window` on the Nankai portal;
  an EXIT trap removes that directory once the child exits, so no normal Zen
  profile is ever written. It cannot bypass Clash TUN mode, which intercepts at
  the network layer, and a reachable portal is not proof that authentication
  succeeded. The network needs web authentication before any node works; see
  `modules/campus-login/README.md`.
- **Desktop QQ and any QQ bot deployment are separate concerns.** `linuxqq` is
  core tier, lives in `/opt/QQ`, and keeps its account data under
  `~/.config/QQ/nt_qq_*` / `~/.config/QQEX`. The full profile installs the
  client, but a restore never carries chat history, media, databases or
  logins: those are personal data, and only regenerable
  `Cache`/`Code Cache`/`GPUCache` directories are ever cleaned on this
  machine (re-opening the client recreates them). The Docker Compose bot stack
  that once ran here (NapCat + AstrBot containers, its volumes, network and
  project images) was retired deliberately; no profile, manifest, module or
  snapshot may reintroduce it, and its container/volume IDs are never
  committed. A server-side NTQQ deployment is outside this repository's
  recovery scope.

## This machine — `komarilover`

The snapshot is captured on this laptop, and live state drifts away from it
between captures. These are the facts that cost time on 2026-11-27; confirm them
before deploying snapshot files by hand.

- **One output.** `eDP-1` 1920x1200 at scale 1.0 (Chimei Innolux 0x162B, chassis
  laptop). `settings.toml` can still carry `[wallpaper.monitors.DP-3]` from an
  earlier capture; that output does not exist here and needs no action.
- **Versions observed 2026-11-27:** niri 26.04, `noctalia v5.6.0
  (5.6.0-1-dirty)`, kitty 0.51.0, yazi 26.9.1, nvim v0.12.6. This shell rewrites
  `settings.toml` to `config_version = 20` and adds a
  `lockscreen-login-box@eDP-1` widget on start, so a snapshot without that
  widget restores fine and then grows it — not a failed restore.
- **The wallpaper is cycled by hand, not pinned.** Snapshots name whatever was
  live when they were captured (`project_mifeng.png`, `rina.jpg`); this machine
  moved through `car_girl.jpg` and `yuri_photo.jpg` inside one session. Never
  hardcode a wallpaper path, and never assume a captured palette is current.
- **`swaybg` and `neovide` are not installed.** The watcher warns
  `swaybg is missing` and the overview backdrop stays the black from
  `cfg/misc.kdl`; `.zshrc`'s `nv` prints a hint and returns 127. Both are
  expected here, not regressions.
- **`cachyos-iw-set-regdomain.service` fails only when `zone.tab` is absent.**
  It died on 2026-11-23 with `/usr/share/zoneinfo/zone.tab: No such file`,
  because `tzdata` did not have the file on disk at that moment; `Asia/Shanghai`
  resolves to `CN` today and the unit is `static` (triggered by a `.path` unit
  on timezone change, never enabled by hand). Clear it with
  `sudo systemctl start cachyos-iw-set-regdomain.service`, which also writes
  `/etc/iw-regdomain`.
- **noctalia's `[weather]` `download failed … curl=28` lines are network
  noise.** `api.open-meteo.com` answers `200` in under 2 s once the campus
  network is authenticated, and the warnings stop on their own. Do not disable
  `[weather]` to silence them.

### Generated colour files: regenerate, never copy

`~/.config/niri/cfg/wallpaper-colors.kdl`,
`~/.config/kitty/wallpaper-colors.conf` and `~/.config/yazi/theme.toml` are
output of `~/.local/bin/niri-wallpaper-sync`, which derives a Material You
palette from the live wallpaper via
`noctalia theme <path> --dark --scheme m3-tonal-spot`.

- Copying the snapshot's copies leaves every border, terminal colour and yazi
  highlight on another wallpaper's palette — observed as `#bec2ff` (rina.jpg)
  rendered while `car_girl.jpg` was live.
- Deploy by running the script instead: `niri-wallpaper-sync --check` once, or
  `--watch` (already in `cfg/autostart.kdl`; `flock` makes a second instance
  exit silently). It reloads niri itself and sends `SIGUSR1` to kitty, and
  reacts to `settings.toml` writes through inotify, so a wallpaper change
  re-colours the session without a restart.
- Prove it with pixels, not with the file: the focused border is two 2px lines
  of `active-color` at the window edges (`grim` + a hex histogram); a matching
  `.kdl` alone does not prove niri reloaded.
- These three files therefore diverge from the committed snapshot by design and
  agree again only after `capture.sh`.

### Deploying snapshot files onto this machine

- **Three-way merge, do not overwrite.** Compare live against the *previous*
  commit (`git show <base>:<path>`), not against `HEAD`: where live still equals
  the base, copy `HEAD`; where it differs, merge (`git merge-file -p live base
  new`) so local choices survive. Drift this protected on 2026-11-27:
  `mimeapps.list` (live maps PE/exe to `cafestella-cn.desktop` and drops the
  readest handlers, the snapshot says `wine.desktop` plus readest),
  `.omp/agent/config.yml` (live has no `modelRoles.default`),
  `koreader/settings/battery_stats.lua` (live held real telemetry, the snapshot
  zeros — copying it destroyed that data).
- **`~/.config/noctalia` and `~/.local/state/noctalia` share a basename.**
  `cp -a` both into one directory and they merge into a single unusable backup;
  back them up under separate parents (`backup/home/config/` and
  `backup/home/local-state/`).
- **`Projects/ASS/config/ani.v2.json` is not the container's config.** The
  `ani-rss` container mounts `Projects/ASS/data/ani-rss` at `/config` (currently
  the two-byte `[]`), and nothing mounts `Projects/ASS/config/`. Syncing the
  manifest path is a file copy with no runtime effect; only `data/ani-rss/`
  needs the container stopped first.
- **Reloading kitty from an agent shell.** `pkill -USR1 -x kitty` is the
  documented path, but when the calling shell's own terminal is that kitty the
  signal is refused ("refusing to signal the shell process"). Appending to
  `~/.config/kitty/kitty.conf` (`: >> file`) leaves content untouched and wakes
  `kitten __watch_conf__`, which reloads every window.

## Per-application configuration notes

Everything below lives under `configs/apps/<app>/`, mirroring paths relative to
`$HOME`. "Hand-written" means the file is ours and should be edited; "vendored"
means upstream code that must stay untouched.

| App | Paths | Hand-written | Vendored — do not edit | Watch out for |
|---|---|---|---|---|
| ani-rss | `Projects/ASS/config/{ani,config}.v2.json` | both | — | `config.v2.json` carries downloader/API credentials, the login password and the instance UUID; `sanitize.sh` blanks them |
| clash-verge | `.config/autostart/Clash Verge.desktop`, `.local/share/io.github.clash-verge-rev.clash-verge-rev/profiles/Script.js` | both | — | `Script.js` is the only portable Clash file; subscriptions and credentials are excluded and rejected by `audit.sh` |
| fastfetch | `.config/fastfetch/` | yes | — | — |
| fcitx5 | `.config/fcitx5/`, `.local/bin/fcitx5-toggle-japanese` | `conf/`, the helper script | `pinyin/`, caches | `conf/cached_layouts` is a cache and pruned by `sanitize.sh` |
| fontconfig | `.config/fontconfig/fonts.conf` | yes | — | — |
| git | `.gitconfig` | yes | — | `user.email` is stripped from the public snapshot |
| go-musicfox | `.config/go-musicfox/config.toml` | yes | — | — |
| gtk | `.config/gtk-3.0/settings.ini` | yes | — | GTK4 config and empty `bookmarks` are not snapshotted |
| kitty | `.config/kitty/` | `kitty.conf` | `themes/shorin.conf` | — |
| koreader | `.config/koreader/` | `defaults.custom.lua`, `settings/*.lua`, `patches/*.lua` | `plugins/vimkeys.koplugin/` | Two runtime layers are pruned by `sanitize.sh`: histories/caches/data/`settings/battery_stats.lua`, and `lastfile`/`lastdir` inside `settings.reader.lua`. `settings/*.sqlite3*` never ship |
| lektra | `.config/lektra/` | yes | — | — |
| micro | `.config/micro/settings.json`, `.config/micro/colorschemes/` | settings | vendored colorschemes | `syntax/` was deliberately deleted — never restore it |
| mimeapps | `.config/mimeapps.list` | yes | — | Pin every `audio/*` and `video/*` MIME that mpv declares (including `audio/flac`, `audio/mpeg`, `video/x-matroska`, `video/mkv`) to `mpv.desktop`. Tern's `tern register` rewrites its own `so.stencil.tern.open.desktop` and user `mimeinfo.cache`, but not `[Default Applications]`; without these lines Tern wins over mpv for media. `audio/midi` stays unset because mpv cannot decode it. `scripts/audit.sh` checks representative media entries. |
| mpv | `.config/mpv/` | `mpv.conf`, `input.conf`, `profiles.conf`, `script-opts/*.conf`, `scripts/memo.lua` | `scripts/uosc/` + `fonts/` + `scripts/{autoload,evafast,inputevent,thumbfast}.lua` + `script-opts/uosc.conf`'s upstream defaults | `memo.lua` is ours; `script-opts/uosc.conf` is locally tuned; the playback cache and `memo-history.log` are runtime state |
| niri | `.config/niri/`, `.local/bin/niri-{hotkeys-zh,screenshot-window,stack-column,wallpaper-sync}`, `.local/share/niri/hotkeys-zh.txt` | all | — | `cfg/display.kdl` output scaling is machine-specific and re-applied by `post-restore-tweaks.sh`. `niri-stack-column` requires `jq`; opaque window screenshots require Python, ImageMagick and `wl-clipboard`, all in `required-extra.txt`. `niri-wallpaper-sync` is a standalone stdlib Python 3 script. Niri writes PNGs asynchronously; the screenshot helper waits for IEND before conversion |
| noctalia | `.config/noctalia/`, `.local/state/noctalia/settings.toml`, `.local/share/noctalia/plugins/storage-gb` | `config.toml`, `widgets.toml`, GUI overrides, local `storage_gb` plugin | native plugin files | GUI settings override config defaults; the local storage widget displays Chinese labels and decimal GB. History/cache/private state are excluded. No backup backfill |
| nvim | `.config/nvim/`, `.local/share/applications/neovim-markdown.desktop` | `init.lua`, `lua/**` | `doc/` | Lazy-lock pins plugin revisions; `clangd` comes from the system `clang` package, not Mason. Required extras also include `fd`, `tree-sitter-cli` and `curl`. `lua/plugins/markdown.lua` replaces `image.nvim`'s `from_url` with an in-config downloader (exit-code checked, retries, JPEG-trailing-data detection) and enables remote images only for Kitty's graphics protocol; `lua/plugins/lsp.lua` drives `vim.lsp.config`/`vim.lsp.enable` with the system `clangd` and a self-managed `jdtls`. Both are live configuration, not plugin churn — leave them in place |
| obs-studio | `.config/obs-studio/{global.ini,user.ini,basic/scenes,basic/profiles,plugin_manager/modules.json}` | all | profiler logs (excluded) | `basic/profiles/*/service.json` holds the stream key and is deleted before publishing |
| omp | `.omp/agent/config.yml`, `.omp/agent/models.yml`, `.omp/agent/themes/` | all three | everything else in `.omp/` | Only secret-free configuration is portable: `models.yml` must reference API keys by env var, custom themes stay JSON; `audit.sh` rejects any other `.omp` content |
| pi | `.pi/agent/settings.json`, `.pi/agent/models-store.json`, `.pi/agent/npm/package.json` | all three | `auth.json`, `agent/sessions/`, `npm/node_modules/` | `auth.json` holds live OAuth tokens and an API key and is deleted by `sanitize.sh`; `deviceId` is stripped from `settings.json` as a machine identifier; the npm tree is a declaration only, never vendored; `audit.sh` rejects any other `.pi` content |
| shell | `.zshrc`, `.zshenv`, `.bashrc`, `.bash_profile` | all | — | Values of `*KEY*`/`*TOKEN*`/`*SECRET*`/`*PASSWORD*` exports are blanked; variable names stay so a restore reproduces the structure. `.zshenv` is captured because every zsh invocation reads it and it is where agent API keys are exported |
| starship | `.config/starship.toml` | yes | — | — |
| steam | `.local/share/applications/steam.desktop` | `Exec=` overrides | — | Keep the main entry and all desktop actions in sync with the local Clash proxy. Preserve `%U` and the action URLs when refreshing from the `multilib/steam` package. |
| wallpapers | `Pictures/Wallpapers/` | images | — | `.comments/` metadata is runtime state; `sync-sddm-theme.sh` copies one into the SDDM theme |
| wechat | `.local/share/applications/wechat.desktop` | yes | — | — |
| xdg-user-dirs | `.config/user-dirs.dirs`, `.config/user-dirs.locale` | both | — | Renaming directories on an old install is a manual step; no script rewrites XDG dirs |
| yazi | `.config/yazi/` | `yazi.toml`, `keymap.toml`, `init.lua`, `plugins/dirsize.yazi/` | — | Both TOMLs hold only overrides over the shipped presets (`prepend_*`/`append_*`), never full copies. `y` also writes `text/uri-list` to the Wayland clipboard through `wl-copy` (`wl-clipboard`). `[open].prepend_rules` pins `*.{toml,json,jsonc,json5,jsonl,ndjson}` to `neovim-open` ahead of every MIME rule (first match wins): libmagic reports a TOML that mentions markup in a comment or value as `text/html`, which would launch the browser, plain JSON as `application/json`, which falls to the preset `edit` opener, and `.ndjson` as `application/x-ndjson`, which no preset rule covers. HTML/XHTML is opened by the `default-browser` opener (`run = 'gio open %s'`, `orphan = true`), i.e. whatever `xdg-mime` / `mimeapps.list` names as the system default — currently `zen.desktop` — so no browser binary path or Chrome flag is hard-coded and changing the default needs no Yazi edit. The markdown, HTML and PDF rules are otherwise unchanged |
| zed | `.config/zed/settings.json`, `.config/zed/keymap.json` | both | — | `ui_font_family` is `Monaspace Radon`, provided by `otf-monaspace` in `packages/profiles/`; `ui_font_size` 22 applies to chrome only, buffers stay on `buffer_font_*`. The keymap exists to undo two Linux defaults: vim mode binds `ctrl-v` (`vim::PushLiteral` when inserting, `vim::ToggleVisualBlock` in normal mode) and `Editor && extension == md` binds `ctrl-shift-v` to `markdown::OpenPreview`, so `ctrl-v` is rebound to `editor::Paste` and the Markdown preview stays on `ctrl-k v`. `LOCAL_NOTEBOOK_DEV=1` is exported from `cfg/misc.kdl` for the niri session and from `.zshrc`; it unlocks Zed's native notebook editor and needs a Zed restart |
| zen | `.config/zen/profiles.ini`, `.config/zen/<profile>/prefs.js`, `.config/zen/<profile>/zen-themes.json` | `prefs.js` (filtered) | `zen-themes.json` | Stage only these three files in a 0700 temporary directory. `sanitize_zen_config` filters preferences to an allowlist and rewrites `profiles.ini` to one default profile before updating the snapshot. If Zen generates a new profile path, update `paths`; never capture raw preferences, bookmarks, history, cookies, logins, sessions or extension storage. Both profiles install the core-protected `zen-browser-bin`, available from the `cachyos` repository without an AUR build. It supplies `zen.desktop` and the `zen-browser` launcher. |

## Common traps and how they are handled

- **Steam Community times out only from the desktop launcher.** On this
  machine, `steamwebhelper` launched from the desktop lacked proxy variables
  and stalled in `SYN-SENT` on a direct connection. Starting `steam` from a
  terminal with the proxy environment loaded the profile. The user desktop
  entry sets both cases of `http_proxy`, `https_proxy`, `all_proxy` and
  `no_proxy` via `/usr/bin/env`, without requiring TUN or a session-wide change.
  Steam children can inherit these variables. If Clash's mixed port changes,
  update every `Exec=` line to match the terminal and recapture the override.
  Fully exit Steam before testing a desktop launch: an existing client keeps
  its original environment. Never capture Steam account data or caches.

- **`local a=$1 b="$a/…"` is broken in bash.** All names are declared unset
  before any assignment runs, so `b` sees an empty `a` and `set -u` kills the
  script. Declare them as separate `local` statements. This has already bitten
  `scripts/lib/profile.sh` twice.
- **A `trap … EXIT` handler's last command sets the script's exit status.**
  End cleanup functions with `return 0`, or a successful run reports failure
  when the last `[[ -n "" ]]` test fails.
- **Variables read inside an EXIT trap must be file-scope.** A `local clone_dir`
  inside the function that created it is already out of scope when the trap
  fires, and the temp directory leaks.
- **Never call a helper that assigns a global inside `$(…)`.** The subshell
  gets the assignment; the caller keeps the old value. `fetch_original` in
  `modules/koreader/install.sh` was restructured for this reason.
- **`comm` must run under the same collation as the preceding `sort`.** Pair
  `LC_ALL=C sort -u` with `LC_ALL=C comm`, or it reports "input is not in sorted
  order" on perfectly sorted UTF-8 input.
- **A profile is not a package list of the machine.** `pacman -Qqe` excludes
  dependency-installed packages even when a profile lists them.
- **`pacman -Qm` output changes when models are added.** The old capture deleted
  `llama-cpp`/`ollama` by name; that special case is gone — a profile decides
  whether a model runtime is installed.
- **A service snapshot is not an install list.** `capture.sh` records only
  enabled units whose `FragmentPath` belongs to an installed package
  (`pacman -Qo`), for both buses. Module-installed and hand-written units
  (`sioyek-ecdict.service`, one-off experiments such as `tp-ab-*.service`) are
  excluded: they exist only after
  their installer runs, and recording them would make `restore-services.sh`
  warn on every machine that never ran it. The module's own `install.sh`
  enables its unit.
- **`koreader-bin` overwrites the patched Lua files on upgrade.** The module
  must be re-run after every upgrade; `scripts/install-packages.sh` does it
  automatically whenever the package is present.
- **`audit.sh`'s `google-chrome` entry is a path blacklist, not a dependency.**
  It rejects a `google-chrome` directory inside the snapshot; deleting the name
  would let a Chrome profile back into `configs/`. A package name appearing in
  general-purpose statistics tooling is likewise not a runtime dependency, so
  neither is removed just because the browser is no longer installed.
- **Capture prunes by pattern, so a near-miss filename ships.** The koreader
  rule matched `*.sqlite3` only and let `statistics.sqlite3.bkp.0-to-20221111`
  through; it now matches `*.sqlite3*`. The dconf filter skipped gthumb's
  `startup-*` keys in `[org/gnome/gthumb/browser]` only, while the same runtime
  paths appear as `session-*` in `[org/gnome/gthumb]`; it now covers every
  `[org/gnome/gthumb…]` section and both key families. Extend the pattern, not
  the allowlist, when a new runtime file appears.
- **Sudo may be unavailable to an agent.** `ensure_sudo` warns instead of
  hanging; unattended runs need a temporary NOPASSWD entry, removed afterwards.
