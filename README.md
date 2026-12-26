# bash-qhelp

Cisco IOS `?`-style context-sensitive help plugin for standard **Debian Bash**.

Press `?` while typing a command—without pressing Enter or losing your line—to see matching subcommands, options, short descriptions, and `<cr>` when the command is complete.

> **Status:** Early development (MVP in progress).

## Goals
- Zero heavy runtime dependencies (pure Bash + pre-compiled flat lookup data)
- Instant `?` response inside your existing terminal session
- Safe handling of literal `?` characters (globs, quotes, URLs)
- Packaged as a clean `.deb` for Debian

## Quick Start (APT on Debian)
```bash
curl -fsSL https://hemid204.github.io/bash-qhelp/bash-qhelp.gpg | sudo tee /etc/apt/keyrings/bash-qhelp.gpg >/dev/null
echo "deb [signed-by=/etc/apt/keyrings/bash-qhelp.gpg] https://hemid204.github.io/bash-qhelp stable main" | sudo tee /etc/apt/sources.list.d/bash-qhelp.list
sudo apt update
sudo apt install bash-qhelp
```
Updates arrive via `sudo apt update && sudo apt upgrade`.

For non-login shells (e.g. desktop terminal tabs), add this line to `~/.bashrc`:
```bash
[ -r /usr/share/bash-qhelp/src/bash-qhelp.sh ] && . /usr/share/bash-qhelp/src/bash-qhelp.sh
```

Or run directly from source:
```bash
git clone https://github.com/Hemid204/bash-qhelp.git
source bash-qhelp/src/bash-qhelp.sh
```
Toggle anytime with `bash-qhelp-off` and `bash-qhelp-on`.

## Included Commands (16)
- **Networking:** `ip`, `ss`, `ssh`
- **System & Services:** `systemctl`, `journalctl`, `apt`
- **Users & Groups:** `usermod`, `getent`, `passwd`, `gpasswd`
- **Files & Text:** `ls`, `df`, `grep`, `find`, `tar`
- **Version Control:** `git`

Prefixing any supported command with `sudo` works automatically.

## Project Layout
- `src/` — Bash plugin source files
- `data/` — Command help definitions and compiled lookup data
- `debian/` — Debian packaging files
- `tests/` — Test scripts
- `.github/workflows/` — CI/CD build workflows

## License
Licensed under the **GNU General Public License v3.0** (`GPL-3.0`). See [LICENSE](./LICENSE).
