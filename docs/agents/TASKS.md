# TASKS — open gaps and planned work

Known gaps, with enough context to act on them without re-deriving the
situation. Durable facts belong in `MEMORY.md`.

## Verification

- **`manifests/home-paths.txt`, ShellCheck, and the single-copy rule are
  enforced by `scripts/audit.sh`** (shell syntax for `scripts/` and `modules/`,
  `shellcheck -S warning`, profile resolvability, generated-manifest equality,
  duplicate declared paths, no `configs/home/`, no stale `*.bak`, no
  `__pycache__`/`*.pyc`/root `*.tar.gz`, forbidden paths). The first run after a
  large refactor needs a rebuilt baseline: run
  `scripts/sync-configs.sh --to-snapshot` before auditing.

## Deferred

- **`micro/syntax` removal leaves a live `~/.config/micro/syntax` backup only.**
  No further action needed; recorded because the deleted tree was byte-identical
  to what the machine had, and restoring it would shadow micro's built-in
  syntax definitions.

- **Native `noctalia` is the active desktop shell** (2026-10-10), not merely
  an unused dependency. Both profiles retain `noctalia` and the unmodified
  `cachyos-niri-noctalia` meta package, but no longer explicitly request the
  retired `noctalia-shell`/`noctalia-qs` stack. Do not uninstall system packages
  as part of configuration cleanup.
