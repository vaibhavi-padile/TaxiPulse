import sys
import duckdb

sys.stdout.reconfigure(encoding="utf-8")  # avoids table-border errors on Windows

con = duckdb.connect("taxipulse.duckdb", read_only=True)

con.sql("""
    SELECT
        payment_type,
        passenger_count IS NULL     AS null_pax,
        COUNT(*)                    AS trips,
        ROUND(AVG(tip_amount), 2)   AS avg_tip,
        ROUND(AVG(fare_amount), 2)  AS avg_fare
    FROM clean_trips
    GROUP BY ALL
    ORDER BY trips DESC
""").show()