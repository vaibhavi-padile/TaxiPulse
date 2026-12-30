"""Run the TaxiPulse SQL scripts in order with DuckDB.

Usage:
    python run_pipeline.py                  # month is read from the Parquet file name
    python run_pipeline.py --month 2025-01  # or set it yourself
    python run_pipeline.py --min-trips 100  # change the minimum sample size
"""
import argparse
import re
import sys
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parent
RAW_DIR = ROOT / "data" / "raw"
PROCESSED_DIR = ROOT / "data" / "processed"
OUT_DIR = ROOT / "outputs"
SQL_DIR = ROOT / "sql"
DB_PATH = ROOT / "taxipulse.duckdb"

SHOW_FIRST_WORDS = {"SELECT", "DESCRIBE", "SHOW", "WITH", "SUMMARIZE", "FROM"}


def split_statements(sql_text: str):
    """Drop -- comments, then split on semicolons."""
    no_comments = re.sub(r"--[^\n]*", "", sql_text)
    return [s.strip() for s in no_comments.split(";") if s.strip()]


def main():
    # Windows consoles often default to a codepage that cannot print DuckDB's table borders.
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")

    parser = argparse.ArgumentParser()
    parser.add_argument("--month", help="YYYY-MM of the trip file (default: from file name)")
    parser.add_argument("--min-trips", type=int, default=50, help="minimum trips per slice (default 50)")
    args = parser.parse_args()

    parquet_files = sorted(RAW_DIR.glob("yellow_tripdata_*.parquet"))
    zones_csv = RAW_DIR / "taxi_zone_lookup.csv"
    if not parquet_files:
        sys.exit(f"No yellow_tripdata_*.parquet file found in {RAW_DIR}")
    if not zones_csv.exists():
        sys.exit(f"Missing {zones_csv}")

    month = args.month
    if not month:
        m = re.search(r"(\d{4}-\d{2})", parquet_files[0].name)
        if not m:
            sys.exit("Could not read the month from the file name. Pass --month YYYY-MM")
        month = m.group(1)

    OUT_DIR.mkdir(exist_ok=True)
    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)

    params = {
        "{{RAW_GLOB}}": (RAW_DIR / "yellow_tripdata_*.parquet").as_posix(),
        "{{ZONES_CSV}}": zones_csv.as_posix(),
        "{{OUT_DIR}}": OUT_DIR.as_posix(),
        "{{PROCESSED_DIR}}": PROCESSED_DIR.as_posix(),
        "{{MONTH_START}}": f"{month}-01",
        "{{MIN_TRIPS}}": str(args.min_trips),
    }

    con = duckdb.connect(str(DB_PATH))
    for sql_file in sorted(SQL_DIR.glob("*.sql")):
        print(f"\n=== {sql_file.name} ===")
        for stmt in split_statements(sql_file.read_text(encoding="utf-8")):
            for key, value in params.items():
                stmt = stmt.replace(key, value)
            rel = con.sql(stmt)
            first_word = stmt.split(None, 1)[0].upper()
            if rel is not None and first_word in SHOW_FIRST_WORDS:
                rel.show(max_rows=20, max_width=200)
    con.close()
    print("\nDone. CSVs are in outputs/ and data/processed/")


if __name__ == "__main__":
    main()
