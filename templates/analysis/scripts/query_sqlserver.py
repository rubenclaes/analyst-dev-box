"""Run a SQL Server query and print the result, or save it as CSV / Excel.

Usage:
    uv run scripts/query_sqlserver.py "SELECT TOP 10 * FROM dbo.MyTable"
    uv run scripts/query_sqlserver.py "SELECT ..." data/result.csv
    uv run scripts/query_sqlserver.py queries/report.sql data/report.xlsx

Connection settings come from .env (see .env.example).
"""

import os
import sys
from pathlib import Path

import pandas as pd
import pyodbc
from dotenv import load_dotenv


def setting(name: str) -> str:
    value = os.getenv(name)
    if not value:
        sys.exit(f"{name} is not set. Fill it in your .env file (see .env.example).")
    return value


def connect() -> pyodbc.Connection:
    load_dotenv()

    def braced(value: str) -> str:
        # Braces let passwords contain ; = and other special characters.
        return "{" + value.replace("}", "}}") + "}"

    parts = {
        "DRIVER": "{ODBC Driver 18 for SQL Server}",
        "SERVER": setting("SQLSERVER_HOST"),
        "DATABASE": setting("SQLSERVER_DATABASE"),
        "UID": setting("SQLSERVER_USER"),
        "PWD": braced(setting("SQLSERVER_PASSWORD")),
        "Encrypt": "yes",
        "TrustServerCertificate": os.getenv("SQLSERVER_TRUST_CERT", "no"),
    }
    return pyodbc.connect(";".join(f"{k}={v}" for k, v in parts.items()), timeout=15)


def query(sql: str) -> pd.DataFrame:
    with connect() as conn:
        cursor = conn.cursor()
        cursor.execute(sql)
        columns = [col[0] for col in cursor.description]
        return pd.DataFrame.from_records(cursor.fetchall(), columns=columns)


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    sql = sys.argv[1]
    if sql.endswith(".sql") and Path(sql).is_file():
        sql = Path(sql).read_text()

    try:
        df = query(sql)
    except pyodbc.Error as err:
        sys.exit(
            f"SQL Server error: {err}\n"
            "Check the SQLSERVER_* values in .env, your VPN, and the query itself. "
            "Certificate error on an internal server? Set SQLSERVER_TRUST_CERT=yes."
        )

    if len(sys.argv) > 2:
        out = Path(sys.argv[2])
        out.parent.mkdir(parents=True, exist_ok=True)
        if out.suffix == ".xlsx":
            df.to_excel(out, index=False)
        else:
            df.to_csv(out, index=False)
        print(f"Saved {len(df):,} rows to {out}")
    else:
        print(df.to_string(max_rows=50))
        print(f"\n{len(df):,} rows")


if __name__ == "__main__":
    main()
