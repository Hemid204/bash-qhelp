# bash-qhelp

Cisco IOS `?`-style context-sensitive help plugin for standard **Debian Bash**.

Press `?` while typing a command—without pressing Enter or losing your line—to see matching subcommands, options, short descriptions, and `<cr>` when the command is complete.

> **Status:** Early development (MVP in progress).

## Goals
- Zero heavy runtime dependencies (pure Bash + flat tab-separated lookup data)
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

## Included Commands (71)
- **Networking:** `ip`, `ss`, `netstat`, `ping`, `dig`, `ssh`
- **System, Services & Hardware:** `systemctl`, `journalctl`, `apt`, `uname`, `hostname`, `uptime`, `date`, `free`, `du`, `df`, `lsblk`, `lscpu`, `lshw`, `lsusb`, `ps`
- **Users, Groups & Privileges:** `useradd`, `userdel`, `adduser`, `usermod`, `groupadd`, `groupdel`, `passwd`, `chage`, `gpasswd`, `getent`, `chsh`, `id`, `groups`, `su`, `sudo`
- **Help & Lookup:** `man`, `whatis`, `apropos`, `info`, `which`, `whereis`
- **Files & Directories:** `ls`, `mkdir`, `rm`, `cp`, `mv`, `touch`, `find`, `locate`
- **Text & Content:** `cat`, `nl`, `head`, `tail`, `less`, `wc`, `sort`, `cut`, `tr`, `grep`, `file`
- **Archives:** `tar`, `gzip`, `bzip2`, `zip`, `unzip`
- **Shell & Environment:** `history`, `alias`, `env`, `printenv`
- **Version Control:** `git`

Prefixing any supported command with `sudo` works automatically.

## Roadmap
- Expand command definitions from 71 core commands to the full set of common GNU/Linux commands
- Improve context-sensitive `?` help after combined/chained `-` option flags and option arguments
- Submit `bash-qhelp` to the official Debian archive via `mentors.debian.net`

## Project Layout
- `src/` — Bash plugin source files
- `data/` — Command help definitions (tab-separated `.tsv` files)
- `debian/` — Debian packaging files
- `tests/` — Test scripts
- `.github/workflows/` — CI/CD build workflows

## License
Licensed under the **GNU General Public License v3.0** (`GPL-3.0`). See [LICENSE](./LICENSE).
