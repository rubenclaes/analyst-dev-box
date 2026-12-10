# dataden

[![ci](https://github.com/rubenclaes/dataden/actions/workflows/ci.yml/badge.svg)](https://github.com/rubenclaes/dataden/actions/workflows/ci.yml)

A cozy den for your data. One command sets up Ubuntu on WSL for SQL Server, Pulsar, CSV files,
Python notebooks and VS Code. Another keeps it all up to date.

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

**3. Open a new Ubuntu terminal and run:**

```bash
dataden windows
```

That's it. Reopen Windows Terminal and VS Code once to see the new font.

## Start a project

```bash
dataden new sales-q4
code sales-q4
```

Put your SQL Server and Pulsar details in the project's `.env` file. The project's README shows the
ready-made scripts, and `notebooks/01-start-here.ipynb` is a good first stop.

## Commands

| Command | What it does |
|---|---|
| `dataden update` | Get the latest tools and updates. The terminal tells you when there's something new. |
| `dataden doctor` | Check that everything works. |
| `dataden new NAME` | Start a new project. |
| `csvsql file.csv 'select … from t'` | Run SQL on a CSV file (the file is table `t`). |
| `csv file.csv` | Scroll through a CSV file. |
| `open .` | Open the current folder in Windows Explorer. |

## Good to know

- **SQL Server:** scripts in Ubuntu need a SQL login (username and password). Windows logins only work in Windows tools like SSMS.
- **Where to keep files:** in Ubuntu (`~/…`), not on `C:`. It's much faster. In Explorer, Ubuntu is at `\\wsl$\Ubuntu-24.04\home\<you>`.
- **Your own shell settings** go in `~/.zshrc.local`. Updates never touch that file.
- **Something not working?** Run `dataden doctor`, then `dataden update`.
- **No internet in Ubuntu while on VPN?** In `%USERPROFILE%\.wslconfig`, remove the `#` before `networkingMode=mirrored`, then run `wsl --shutdown` in PowerShell.
- **Extras:** `dataden add azure` (Azure CLI) or `dataden add dev` (Node, Java, Go). Undo everything with `dataden uninstall`.
