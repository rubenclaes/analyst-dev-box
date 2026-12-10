"""Quick look at a CSV (or Parquet/Excel) file with DuckDB: columns, row count, first rows.

Usage:
    uv run scripts/explore_csv.py data/file.csv
    uv run scripts/explore_csv.py data/file.csv "select region, count(*) from t group by all"

In the optional query the file is available as table `t`.
"""

import sys

import duckdb


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    path = sys.argv[1]
    con = duckdb.connect()
    reader = "read_parquet" if path.endswith(".parquet") else "read_csv_auto"
    if path.endswith(".xlsx"):
        con.execute("install excel; load excel")
        reader = "read_xlsx"
    quoted = "'" + path.replace("'", "''") + "'"
    con.execute(f"create view t as select * from {reader}({quoted})")

    if len(sys.argv) > 2:
        con.sql(sys.argv[2]).show(max_rows=50)
        return

    print(f"\n{path}")
    con.sql("select column_name, column_type from (describe t)").show(max_rows=200)
    print(f"Rows: {con.execute('select count(*) from t').fetchall()[0][0]:,}\n")
    con.sql("select * from t limit 10").show()


if __name__ == "__main__":
    main()
