# sddm: Sugar Candy Qt6 login theme

Builds the Sugar Candy Qt6 theme from the `sugar-candy` submodule, applies
`qt6.patch`, pins the local `theme.conf.user` overrides, installs the selected
wallpaper as `Backgrounds/Eurekaimer.png`, and writes both the theme and
`/etc/sddm.conf.d/10-eurekaimer-theme.conf`.

Entry point: `scripts/module.sh install sddm`. It delegates to
`scripts/sync-sddm-theme.sh`, the same script `restore-all.sh` stage 4 calls.

## Prerequisite

The theme source is a Git submodule. Initialize it once per checkout:

```bash
git submodule update --init --recursive
```

Without it the installer stops with `Sugar Candy submodule is missing`.

## Install

```bash
./scripts/module.sh install sddm --dry-run        # preview, changes nothing
./scripts/module.sh install sddm                  # snapshot wallpaper
./scripts/module.sh install sddm --live           # current Noctalia wallpaper
./scripts/module.sh install sddm --wallpaper FILE # explicit image
```

The default uses `modules/sddm/wallpaper.path`, so a module install matches the
snapshot restore. `--live` and `--wallpaper FILE` also copy the selected image
into the `wallpapers` application tree and update `wallpaper.path`.

## Verify

```bash
./scripts/module.sh list          # sddm reports installed or missing
./scripts/module.sh status sddm   # per-path detail
sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/sugar-candy-qt6
```

Do not restart SDDM from an active graphical session unless you are ready to
log out.

## Uninstall

```bash
./scripts/module.sh uninstall sddm --dry-run
./scripts/module.sh uninstall sddm
```

This removes `/usr/share/sddm/themes/sugar-candy-qt6` and
`/etc/sddm.conf.d/10-eurekaimer-theme.conf`; SDDM falls back to its configured
default theme. The repository payload stays, so the module can be reinstalled.
