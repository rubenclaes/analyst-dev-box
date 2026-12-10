# dataden

[![ci](https://github.com/rubenclaes/dataden/actions/workflows/ci.yml/badge.svg)](https://github.com/rubenclaes/dataden/actions/workflows/ci.yml)

A cozy den for your data: one command sets up Ubuntu on WSL for data work
(SQL Server, Pulsar, CSV, Python notebooks, VS Code), and one command keeps it updated.

![dataden demo](docs/demo.gif)

## Install

1. **PowerShell** (restart if asked, then open Ubuntu once to create your user):
   ```powershell
   wsl --install -d Ubuntu-24.04
   winget install --id Microsoft.VisualStudioCode --exact --scope user
   ```
2. **Ubuntu:**
   ```bash
   curl -fsSL https://raw.githubusercontent.com/rubenclaes/dataden/main/bootstrap.sh | bash
   ```
3. **New Ubuntu terminal**, then set up the Windows side (font, VS Code WSL extension):
   ```bash
   dataden windows
   ```

## Use

| Command | |
|---|---|
| `dataden update` | latest tools, Ubuntu patches and settings (the terminal tells you when there's news) |
| `dataden doctor` | check everything works |
| `dataden new NAME` | new project: notebook, SQL Server / Pulsar / CSV scripts, `.env` for credentials |
| `dataden add azure` / `dev` | optional extras: Azure CLI / Node, Java, Go |
| `dataden uninstall` | restore your previous `~/.zshrc` (tools stay installed) |
| `csvsql file.csv 'select … from t'` | SQL on a CSV |
| `csv file.csv` | scroll through a CSV |
| `open .` · `… \| clip` | open in Explorer · copy to Windows clipboard |

## What's inside

- **Data:** DuckDB, uv (Python 3.13), Jupyter, ODBC Driver 18 + `sqlcmd`, `pyodbc`, `pulsar-client`
- **VS Code (WSL):** Python, Jupyter, Data Wrangler, SQL Server, Rainbow CSV, Ruff, Claude Code
- **Shell:** zsh, oh-my-posh, fzf (Ctrl-R), eza, bat, ripgrep, delta, gh, Claude Code CLI

SQL Server from Ubuntu needs a **SQL login**. Windows logins only work from Windows tools (SSMS, Excel).

## Good to know

- Your own shell settings go in `~/.zshrc.local`; updates never touch it.
- Keep projects in Ubuntu (`~/…`), not on `C:` (`/mnt/c/…`): much faster. Explorer: `\\wsl$\Ubuntu-24.04\home\<you>`.
- The logo plays in the first terminal of the day. `export DATADEN_LOGO=never` (or `always`) in `~/.zshrc.local`.
- Something off? `dataden doctor`, then `dataden update`. Full log: `~/.cache/dataden/install.log`.
- No internet in Ubuntu on a VPN? Uncomment `networkingMode=mirrored` in `%USERPROFILE%\.wslconfig`, then `wsl --shutdown`.

## Contributing

Add a tool to `packages/Brewfile.base` (or `apt.txt`, `vscode-extensions.base.txt`) and push; everyone gets it
on their next update. CI installs from scratch on a clean Ubuntu on every push and weekly.
This repo is public: never commit names, emails, server names, tokens or internal URLs.
Regenerate the demo with `uv run --with pyte --with pillow docs/make-demo.py`.
