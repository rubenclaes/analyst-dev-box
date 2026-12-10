# analyst-dev-box

[![ci](https://github.com/rubenclaes/analyst-dev-box/actions/workflows/ci.yml/badge.svg)](https://github.com/rubenclaes/analyst-dev-box/actions/workflows/ci.yml)

One-command setup for a data analyst workstation on **Windows + WSL (Ubuntu 24.04)**:
SQL Server, Apache Pulsar, CSV/Excel, Python notebooks and VS Code, with one command to keep it all updated.

**Quick start** (details in [Install](#install-about-15-minutes-once)): in an Ubuntu terminal on WSL, run

```bash
curl -fsSL https://raw.githubusercontent.com/rubenclaes/analyst-dev-box/main/bootstrap.sh | bash
```

Then, day to day (Tab completes the commands):

```
devbox update     # get the latest tools, patches and settings
devbox doctor     # check everything works
devbox new NAME   # start a new analysis project
devbox uninstall  # undo the shell/git setup and restore your previous ~/.zshrc
```

## What you get

| Area | Tools |
|---|---|
| **SQL Server** | Microsoft ODBC Driver 18, `sqlcmd`/`bcp`, the VS Code *SQL Server* extension, `pyodbc` in projects ([which login works where](#sql-server-logins)) |
| **Pulsar** | `pulsar-client` in projects + a read-only script to peek at topics |
| **CSV / Excel** | DuckDB (`csvsql file.csv 'select ...'`), `csvlens` viewer, Rainbow CSV + Data Wrangler in VS Code |
| **Python** | `uv` (Python 3.13, per-project virtualenvs), Jupyter, Ruff, Pylance |
| **Shell** | zsh + oh-my-zsh, oh-my-posh prompt, `eza`, `bat`, `fzf` (Ctrl-R), `ripgrep` |
| **Git** | GitHub CLI `gh`, readable diffs with `delta` |
| **AI** | Claude Code CLI + VS Code extension |
| **Optional** | `azure` profile (Azure CLI), `dev` profile (Node, Java, Go, kubectl + dev extensions) |

## Install (about 15 minutes, once)

### 1. Windows: install WSL and VS Code

In **PowerShell**:

```powershell
wsl --install -d Ubuntu-24.04
winget install --id Microsoft.VisualStudioCode --exact --scope user
```

Restart if asked. Open **Ubuntu** from the Start menu and choose a Linux username and password.

### 2. Ubuntu: one command

In the **Ubuntu** terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/rubenclaes/analyst-dev-box/main/bootstrap.sh | bash
```

It downloads this repo to `~/analyst-dev-box` and runs the installer. It asks for your Linux password once
(for `sudo`) and your name/email for git commits. Takes about 5–10 minutes.

Want the optional extras? Add a profile: `... | bash -s -- --profile azure` (or `azure,dev`).

### 3. Windows side: font, VS Code WSL extension

Open a **new** Ubuntu terminal (you now get zsh and the new prompt), then:

```bash
devbox windows
```

This installs the JetBrainsMono Nerd Font and selects it in Windows Terminal and the VS Code terminal,
unless you already picked a font yourself. It saves a backup of each settings file before changing it.
Reopen Windows Terminal and VS Code afterwards; without the font, icons show as boxes.

### 4. Check

```bash
devbox doctor
gh auth login     # optional: only needed to work with GitHub repos
```

## Daily use

```bash
devbox new sales-q4          # new project: starter notebook, SQL Server / Pulsar / CSV scripts, CLAUDE.md
cd sales-q4 && code .        # opens VS Code connected to WSL
```

Inside a project (see its README):

```bash
uv run scripts/query_sqlserver.py "SELECT TOP 10 * FROM dbo.Orders" data/orders.csv
uv run scripts/read_pulsar.py 20
uv run scripts/explore_csv.py data/orders.csv
```

Handy shell commands:

| Command | Does |
|---|---|
| `csvsql file.csv 'select ... from t'` | SQL on a CSV, right in the terminal |
| `csv file.csv` | scroll through a CSV |
| `open .` / `open report.xlsx` | open the folder in Explorer, or the file in Excel |
| `... \| clip` | copy output to the Windows clipboard |
| Ctrl-R | fuzzy search your command history |

**Keep your files inside Ubuntu** (`~/...`), not on `C:\` (`/mnt/c/...`). It's many times faster.
From Windows Explorer you reach them at `\\wsl$\Ubuntu-24.04\home\<you>`.

## SQL Server logins

| Your login | From Windows (SSMS, Excel, Power BI) | From Ubuntu (Python, `sqlcmd`, VS Code in WSL) |
|---|---|---|
| **SQL login** (user + password) | ✅ | ✅ put it in the project's `.env` |
| **Windows login** (your Windows account) | ✅ | ❌ needs Kerberos, which this repo deliberately doesn't set up |

If your servers only allow Windows logins, keep querying them from Windows tools.
To use the data in Python, export it from SSMS (or Excel) to CSV, put the file in the project's `data/` folder,
and continue with DuckDB/pandas. You can reach Ubuntu files from Windows at `\\wsl$\Ubuntu-24.04\home\<you>`.
Ask for a read-only SQL login if you need queries straight from Python.

## Updating

```bash
devbox update
```

This downloads the latest version of this repo and re-runs the installer:
Ubuntu security updates, Homebrew tools, oh-my-zsh, VS Code extensions and settings.
It only prints what changed (the full output goes to `~/.cache/analyst-dev-box/install.log`).
Your own changes are kept (see below). You don't need to remember: once a day the terminal
checks in the background and shows *"N update(s) available. Run: devbox update"* when there's something new.

## Your own settings

| File | Owned by | Notes |
|---|---|---|
| `~/.zshrc` | devbox | symlink into this repo, replaced on update |
| `~/.zshrc.local` | **you** | aliases, exports, anything personal; never touched |
| `~/.gitconfig` | **you** | your name/email; devbox only adds one `include` line |
| VS Code WSL settings | shared | devbox adds missing defaults; values you change are kept |
| `.env` in a project | **you** | passwords/tokens; git-ignored, never committed |

If you already had a `~/.zshrc`, the installer moved it to `~/.zshrc.pre-devbox.<date>`;
`devbox uninstall` puts it back.

## Troubleshooting

| Problem | Fix |
|---|---|
| Icons look like boxes `□` | Run `devbox windows`, then reopen Windows Terminal / VS Code |
| `code: command not found` | Install VS Code on Windows, open a new Ubuntu terminal, `devbox update` |
| No internet inside Ubuntu on VPN | Uncomment `networkingMode=mirrored` in `%USERPROFILE%\.wslconfig`, then `wsl --shutdown` |
| SQL Server: certificate error | Set `SQLSERVER_TRUST_CERT=yes` in the project's `.env` (internal servers) |
| SQL Server: only Windows logins allowed | Query from Windows tools and export to CSV, or ask for a SQL login. See [SQL Server logins](#sql-server-logins) |
| Anything else | `devbox doctor`, then `devbox update` |

## For maintainers

- Add a tool: edit `packages/Brewfile.base` (or `apt.txt`, `vscode-extensions.base.txt`), commit, push.
  Everyone gets it on their next `devbox update`.
- Everything must be **re-runnable**: check before changing.
- CI (`.github/workflows/ci.yml`) runs on every push and weekly: installs through `bootstrap.sh` in a clean
  Ubuntu 24.04 container, re-runs it, tests the project template and `devbox uninstall`, and tests the
  Windows settings scripts on PowerShell 5.1 and 7.
- **This repo is public.** Never commit personal or company data: no names, emails, hostnames, server
  names, tokens or internal URLs. Connection details belong in each project's git-ignored `.env`.
