# dataden

[![ci](https://github.com/rubenclaes/dataden/actions/workflows/ci.yml/badge.svg)](https://github.com/rubenclaes/dataden/actions/workflows/ci.yml)

A cozy den for your data: one command turns Ubuntu on WSL into a ready-to-use setup for technical analysts.

![dataden: welcome screen, spec check and spec diff](docs/screenshot.png)

## Install

**In PowerShell** (restart if asked, then open **Ubuntu** from the Start menu):

```powershell
wsl --install -d Ubuntu-24.04
winget install --id Microsoft.VisualStudioCode --exact --scope user
```

**In Ubuntu:**

```bash
curl -fsSL https://raw.githubusercontent.com/rubenclaes/dataden/main/bootstrap.sh | bash
```

Questions come first, then it runs by itself (5–10 minutes). Preview with `… | bash -s -- --dry-run`.

## What's installed

- **Data:** `duckdb` (SQL on CSV/Parquet), `sqlite3`, `csvlens`, `jq`, `yq`, Python 3 with `uv`
- **API specs:** AsyncAPI CLI, `vacuum` (OpenAPI), `httpie`
- **Git:** `gh` (GitHub CLI), `lazygit`, `delta` diffs
- **Terminal:** zsh with oh-my-posh, `fzf`, `rg`, `fd`, `bat`, `eza`, `tldr`, `btop`, `zellij`, `tmux`
- **AI:** Claude Code and GitHub Copilot CLI, with MCP servers for Atlassian (Jira, Confluence) and MarkItDown
- **VS Code:** AsyncAPI/OpenAPI previews, YAML, Python, SQLite, CSV, Markdown with Mermaid diagrams, GitHub
- **Windows:** Nerd Font, VS Code WSL extension

Optional: `dataden add azure` (Azure CLI) or `dataden add dev` (Node, Java, Go, kubectl).

## Commands

| Command | What it does |
|---|---|
| `dataden update` | Update everything (the terminal tells you when). |
| `dataden doctor` | Check that everything works. |
| `dataden spec check` | Validate the AsyncAPI/OpenAPI files in this folder. |
| `dataden spec diff FILE` | Does this AsyncAPI change break consumers? |
| `dataden pulsar …` | Browse Pulsar topics and messages, read-only. |
| `csv file.csv` | Scroll through a CSV. |
| `open .` | Open this folder in Windows Explorer. |

## Good to know

- Keep projects in `~/…`, not on `C:`: it's much faster.
- Personal shell settings go in `~/.zshrc.local`; updates never touch it.
- No internet on the VPN? Uncomment `networkingMode=mirrored` in `%USERPROFILE%\.wslconfig`, then `wsl --shutdown`.
