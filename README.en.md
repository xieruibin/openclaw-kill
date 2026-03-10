# openclaw-clean 🦞→🗑️

> Remove every trace of OpenClaw from your system.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20Windows-lightgrey.svg)](#)

**🌍 Language**: [中文](README.md) | English

---

## What makes this different?

| Feature | Other scripts | openclaw-clean |
|---------|---------------|----------------|
| Scan before delete, show size of each item | ✗ | ✅ |
| `--dry-run` preview mode (look before you delete) | ✗ | ✅ |
| `-y` flag to skip confirmation (CI/script friendly) | ✗ | ✅ |
| Space freed summary at the end | ✗ | ✅ |
| Auto-discover all scheduled tasks on Windows | partial | ✅ |
| Structured timestamped log output | ✗ | ✅ |

---

## Scripts

| File | Platform | Language |
|------|----------|----------|
| `openclaw-killer.sh` | macOS / Linux | Chinese |
| `openclaw-killer.en.sh` | macOS / Linux | English |
| `openclaw-killer.zh.ps1` | Windows | Chinese |
| `openclaw-killer.ps1` | Windows | English |

---

## Quick start

### macOS / Linux

```bash
# Preview first — see exactly what will be removed
./openclaw-killer.en.sh --dry-run

# Run with confirmation prompt
./openclaw-killer.en.sh

# Run silently (useful in scripts)
./openclaw-killer.en.sh -y
```

### Windows (PowerShell)

```powershell
# Preview first
.\openclaw-killer.ps1 -DryRun

# Run with confirmation prompt
.\openclaw-killer.ps1

# Run silently
.\openclaw-killer.ps1 -Yes
```

### One-liner

```bash
# macOS/Linux
curl -fsSL https://raw.githubusercontent.com/your-repo/openclaw-kill/main/openclaw-killer.en.sh | bash
```

```powershell
# Windows
irm https://raw.githubusercontent.com/your-repo/openclaw-kill/main/openclaw-killer.ps1 | iex
```

---

## What it removes

Before deleting anything, the script scans and lists every item it found (with size):

```
13:42:05 >   Scanning...

  Found 4 item(s) to remove:
  [1] Config/state dir (~/.openclaw)        (234.1 MB)
  [2] macOS LaunchAgent (ai.openclaw)       (4.0 KB)
  [3] Extra profile: .openclaw-work         (12.3 MB)
  [4] Extra profile: .openclaw-test         (8.7 MB)

  Delete all of the above? [y/N]
```

Full cleanup scope:

- `~/.openclaw` — config, state, logs, workspace
- macOS LaunchAgent plist (including legacy `com.openclaw.*`)
- Linux systemd user service
- Windows scheduled tasks (all `OpenClaw*` tasks auto-discovered)
- Extra profile directories (`.openclaw-*`)
- CLI package (npm / pnpm / bun)
- macOS desktop app (`/Applications/OpenClaw.app`)

---

## Use as an OpenClaw Skill

If you still have the OpenClaw CLI installed, you can trigger cleanup directly from a conversation:

```bash
./install-skill.sh
# Then say in OpenClaw: "clean openclaw" or "uninstall OpenClaw"
```

---

## Options

| Shell flag | PowerShell flag | Description |
|------------|-----------------|-------------|
| `-n` / `--dry-run` | `-DryRun` | Scan and list items, delete nothing |
| `-y` / `--yes`     | `-Yes`    | Skip confirmation prompt |
| `-v` / `--verbose` | `-Verbose`| Print the full path of each deleted file |
| `-h` / `--help`    | —         | Show help text |

---

## License

[MIT](LICENSE)
