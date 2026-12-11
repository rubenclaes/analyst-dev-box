# dataden

[![ci](https://github.com/rubenclaes/dataden/actions/workflows/ci.yml/badge.svg)](https://github.com/rubenclaes/dataden/actions/workflows/ci.yml)

A cozy den for your data: one command turns Ubuntu on WSL into a ready-to-use analyst setup.

![dataden: welcome screen, spec check and spec diff](docs/screenshot.png)

## Install

**In PowerShell**, then restart if asked and open **Ubuntu** from the Start menu:

```powershell
wsl --install -d Ubuntu-24.04
winget install --id Microsoft.VisualStudioCode --exact --scope user
```

**In Ubuntu:**

```bash
curl -fsSL https://raw.githubusercontent.com/rubenclaes/dataden/main/bootstrap.sh | bash
```

It asks a few questions first, then runs by itself (5–10 minutes). To preview without changing
anything, end the command with `bash -s -- --dry-run`.

## What you get

- **Terminal:** zsh with a clean prompt, fuzzy history (Ctrl-R), `rg`, `fd`, `bat`, `eza`, `jq`, `yq`, `httpie`, `csvlens`, `tldr`
- **API specs:** AsyncAPI and vacuum CLIs (usage tracking off), previews in VS Code
- **Python:** Python 3 and `uv`
- **VS Code in WSL:** extensions for specs, YAML, Markdown, Python, SQLite, CSV and Git
- **AI:** Claude Code, plus MCP servers for Atlassian (Jira, Confluence) and MarkItDown (PDF/Office to Markdown)

## Commands

| Command | What it does |
|---|---|
| `dataden update` | Update everything. The terminal tells you when there's something new. |
| `dataden doctor` | Check that everything works. |
| `dataden spec check` | Validate every AsyncAPI/OpenAPI file in this folder. |
| `dataden spec diff FILE` | Compare an AsyncAPI spec with main: does it break consumers? |
| `dataden pulsar …` | Browse Pulsar topics and messages, read-only (`dataden pulsar help`). |
| `csv file.csv` | Scroll through a CSV. |
| `open .` | Open this folder in Windows Explorer. |

## Good to know

- Keep projects in Ubuntu (`~/…`), not on `C:`: it's much faster.
- Your own shell settings go in `~/.zshrc.local`; updates never touch it. Set `DATADEN_LOGO=never`, `static` or `always` there to change the welcome screen.
- No internet on a VPN? In `%USERPROFILE%\.wslconfig`, uncomment `networkingMode=mirrored`, then run `wsl --shutdown`.
- Extras: `dataden add azure` or `dataden add dev`. Remove everything with `dataden uninstall`.
