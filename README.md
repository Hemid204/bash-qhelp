# bash-qhelp

Cisco IOS `?`-style context-sensitive help plugin for standard **Debian Bash**.

Press `?` while typing a command—without pressing Enter or losing your line—to see matching subcommands, options, short descriptions, and `<cr>` when the command is complete.

> **Status:** Early development (MVP in progress).

## Goals
- Zero heavy runtime dependencies (pure Bash + pre-compiled flat lookup data)
- Instant `?` response inside your existing terminal session
- Safe handling of literal `?` characters (globs, quotes, URLs)
- Packaged as a clean `.deb` for Debian

## Planned MVP Commands
`ip`, `ss`, `systemctl`, `journalctl`, `apt`, `ls`, `df`, `grep`

## Project Layout
- `src/` — Bash plugin source files
- `data/` — Command help definitions and compiled lookup data
- `debian/` — Debian packaging files
- `tests/` — Test scripts
- `.github/workflows/` — CI/CD build workflows

## License
Licensed under the **GNU General Public License v3.0** (`GPL-3.0`). See [LICENSE](./LICENSE).
