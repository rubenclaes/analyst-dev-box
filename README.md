# dataden

[![ci](https://github.com/rubenclaes/dataden/actions/workflows/ci.yml/badge.svg)](https://github.com/rubenclaes/dataden/actions/workflows/ci.yml)

A cozy den for your data. One command sets up Ubuntu on WSL with VS Code, AsyncAPI/OpenAPI tools
and a read-only Pulsar browser. Another keeps it all up to date.

![dataden demo](docs/demo.gif)

## Install

**1. In PowerShell:**

```powershell
wsl --install -d Ubuntu-24.04
winget install --id Microsoft.VisualStudioCode --exact --scope user
```

Restart if asked. Then open **Ubuntu** from the Start menu and pick a username and password.

**2. In Ubuntu:**

```bash
curl -fsSL https://raw.githubusercontent.com/rubenclaes/dataden/main/bootstrap.sh | bash
```

It checks your system, asks a few questions up front (your name and email, optionally your Pulsar
connection), then sets everything up by itself, including the Windows side. When it's done, open a
new Ubuntu terminal.

Want to see what it would do first? Add `-s -- --dry-run` after `bash`: nothing gets changed.

## Commands

| Command | What it does |
|---|---|
| `dataden update` | Get the latest tools and updates. The terminal tells you when there's something new. |
| `dataden doctor` | Check that everything works. |
| `dataden pulsar topics TENANT/NAMESPACE` | List the topics in a namespace. |
| `dataden pulsar peek TOPIC [N]` | Show the first N messages of a topic (`--latest` for the newest). Read-only. |
| `dataden pulsar stats TOPIC` | Message count, size and backlog per subscription. |
| `dataden spec check` | Validate every AsyncAPI and OpenAPI file in this folder. |
| `dataden spec diff FILE` | What changed in an AsyncAPI spec compared with main, and whether it breaks consumers. |
| `csv file.csv` | Scroll through a CSV file. |
| `tldr COMMAND` | Practical examples for any command. |
| `uv venv` | Create an isolated Python environment in the current folder. |
| `open .` | Open the current folder in Windows Explorer. |

## Good to know

- **Where to keep files:** in Ubuntu (`~/…`), not on `C:`. It's much faster. In Explorer, Ubuntu is at `\\wsl$\Ubuntu-24.04\home\<you>`.
- **Specs in VS Code:** open an AsyncAPI or OpenAPI file and use the preview button at the top right.
- **Python and data:** Python and `uv` are included, with VS Code Python/Pylance and SQLite support.
  Run `uv venv` in a project to create a `.venv`; use `uv pip install --python .venv/bin/python PACKAGE`
  to install packages there instead of into system Python.
- **VS Code defaults:** the WSL settings disable the minimap, enable font ligatures and show whitespace
  changes in diffs. Existing settings win; files containing comments are left untouched. Autosave and
  format-on-save are not changed.
- **Your own shell settings** go in `~/.zshrc.local`. Updates never touch that file.
- **Welcome screen:** the first terminal of the day shows the logo, a greeting and a tip. In
  `~/.zshrc.local`, set `DATADEN_LOGO=always`, `static` (no animation) or `never`. Any key skips the animation.
- **Something not working?** Run `dataden doctor`, then `dataden update`.
- **No internet in Ubuntu while on VPN?** In `%USERPROFILE%\.wslconfig`, remove the `#` before `networkingMode=mirrored`, then run `wsl --shutdown` in PowerShell.
- **Extras:** `dataden add azure` (Azure CLI) or `dataden add dev` (Node, Java, Go). Undo everything with `dataden uninstall`.
