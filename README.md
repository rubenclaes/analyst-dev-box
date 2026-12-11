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
- **Cloud and development:** Azure CLI (`az`), Node with `pnpm`, Java 21 with Maven, Go, `kubectl`
- **AI:** Claude Code and GitHub Copilot CLI, with MCP servers for Atlassian (Jira, Confluence) and MarkItDown
- **VS Code:** AsyncAPI/OpenAPI previews, YAML, Python, Java, Go, SQLite, CSV, Markdown with Mermaid diagrams, GitHub
- **Windows:** Nerd Font, VS Code WSL extension

## Commands

| Command | What it does |
|---|---|
| `dataden spec check` | Validate the AsyncAPI/OpenAPI files in this folder. |
| `dataden spec diff FILE` | Does this AsyncAPI change break consumers? |
| `dataden pulsar topics\|peek\|stats` | Browse Pulsar, read-only. |
| `dataden convert FILE` | Word, Excel, PowerPoint or PDF to Markdown. |
| `dataden login` | Sign in to GitHub, Azure, Jira and Pulsar. |
| `dataden jira [KEY-123]` | Your open Jira work items, or one of them. |
| `dataden share FILE` | Copy a file to your Windows Downloads. |
| `dataden update` | Update everything. |
| `dataden doctor` | Check that everything works. |
| `dataden net` | Check your connections; says what to fix. |
| `dataden certs` | Trust your company's certificates (behind a proxy). |
| `dataden clean` | Free disk space (`--compact` gives it back to Windows). |
| `dataden memory [8GB]` | Memory use, and WSL's limit. |
| `dataden backup` | Back up your projects and settings to Documents. |
| `dataden report` | A zip for IT, on your Desktop. |

Run `dataden help` for everything.

## In action

**`dataden doctor`**

![dataden doctor](docs/screenshots/doctor.png)

**`dataden spec check`**

![dataden spec check](docs/screenshots/spec-check.png)

**`dataden spec diff`**

![dataden spec diff](docs/screenshots/spec-diff.png)

**`dataden pulsar`**

![dataden pulsar](docs/screenshots/pulsar.png)

**`dataden convert`**

![dataden convert](docs/screenshots/convert.png)

**`dataden net`**

![dataden net](docs/screenshots/net.png)

**`dataden login`**

![dataden login](docs/screenshots/login.png)

**`dataden memory`**

![dataden memory](docs/screenshots/memory.png)

## Good to know

- Keep projects in `~/…`, not on `C:`: it's much faster.
- Your own shell settings go in `~/.zshrc.local`; updates never touch it.
- Something not working? `dataden doctor`, then `dataden net`.
