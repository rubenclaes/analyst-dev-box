# Notes for Claude Code

This is a data analysis project created with analyst-dev-box.

## Tooling
- Python is managed by **uv**: `uv add <package>`, `uv run <script>`. Don't use `pip` directly.
- Large CSV/Parquet/Excel files: prefer **DuckDB** (`duckdb.sql(...)`) over loading everything into pandas.
- Notebooks live in `notebooks/` and run with the project's `.venv` kernel; the working directory is the project root.

## Data safety
- `.env` holds connection settings and passwords. Never print, log, copy or commit its values.
- `data/` is git-ignored and may contain sensitive exports. Don't commit, upload or paste its contents;
  show summaries (counts, schemas, aggregates) rather than raw rows with personal data.

## SQL Server
- Use `scripts/query_sqlserver.py` (`query(sql)` returns a DataFrame; importable from notebooks).
- Default to **read-only** queries. Ask before running anything that writes or changes schema
  (INSERT, UPDATE, DELETE, MERGE, CREATE, ALTER, DROP, TRUNCATE, EXEC of unknown procedures).
- Add `TOP` / `WHERE` limits while exploring big tables.

## Pulsar
- `scripts/read_pulsar.py` uses a **Reader**: read-only, no subscription, nothing acknowledged.
- Don't create consumers/subscriptions or produce messages unless explicitly asked.
