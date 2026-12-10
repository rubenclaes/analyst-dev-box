# __PROJECT_NAME__

Analysis project created with `devbox new`.

## Layout

| Path | What goes there |
|---|---|
| `notebooks/` | Jupyter notebooks. Start with `01-start-here.ipynb`; in VS Code pick the `.venv` kernel. |
| `scripts/` | Reusable scripts, run with `uv run scripts/<name>.py` |
| `data/` | Local CSV/Excel/exports. **Git-ignored**: never committed. |
| `.env` | Connection settings and passwords. **Git-ignored.** Template: `.env.example` |
| `CLAUDE.md` | Rules for Claude Code in this project (data safety, read-only SQL/Pulsar by default). |

## Common commands

```bash
uv add polars                 # add a package
uv run scripts/query_sqlserver.py "SELECT TOP 10 * FROM dbo.MyTable" data/out.csv
uv run scripts/read_pulsar.py 20          # peek at the first 20 messages of PULSAR_TOPIC
uv run scripts/explore_csv.py data/file.csv
csvsql data/file.csv 'select count(*) from t'   # quick SQL on a CSV from the terminal
```

## Notes

- **SQL Server login types:** the example uses a SQL login from `.env`. Windows (integrated)
  authentication from WSL needs Kerberos setup. Ask your admin if your server only allows Windows logins.
  Inside VS Code you can also use the **SQL Server** extension (sidebar) to browse and query.
- **Pulsar:** `read_pulsar.py` uses a *reader*, so it never acknowledges or removes messages
  and doesn't create a subscription. It's safe to run against shared topics.
