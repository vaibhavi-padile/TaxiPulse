import sys
import duckdb

sys.stdout.reconfigure(encoding="utf-8")
con = duckdb.connect("taxipulse.duckdb", read_only=True)

def show(title, sql):
    print(f"\n### {title}")
    con.sql(sql).show(max_rows=40, max_width=220)

show("1. Top 5 pickup zones, weekdays at 08:00, 18:00, 23:00", """
    SELECT pickup_hour, demand_rank, borough, zone, trips, avg_trips_per_day
    FROM top_zones_per_hour
    WHERE day_type = 'weekday' AND pickup_hour IN (8, 18, 23)
    ORDER BY pickup_hour, demand_rank
""")

show("2. Driver recommendations", """
    SELECT day_type, time_block, rec_rank, zone, borough,
           revenue_per_trip_hour, revenue_per_mile, avg_trips_per_day
    FROM driver_recommendations
    ORDER BY day_type, block_order, rec_rank
""")

show("3. Busiest pickup zones overall (for README)", """
    SELECT z.Zone AS zone, z.Borough AS borough, COUNT(*) AS trips
    FROM clean_trips c JOIN zones z ON z.LocationID = c.pu_zone_id
    GROUP BY ALL ORDER BY trips DESC LIMIT 10
""")

show("4. Best revenue per mile by zone, zones with 1,000+ trips (for README)", """
    SELECT z.Zone AS zone, z.Borough AS borough, COUNT(*) AS trips,
           ROUND(SUM(c.driver_revenue) / SUM(c.trip_distance), 2) AS revenue_per_mile,
           ROUND(AVG(c.trip_distance), 2) AS avg_trip_miles
    FROM clean_trips c JOIN zones z ON z.LocationID = c.pu_zone_id
    GROUP BY ALL HAVING COUNT(*) >= 1000
    ORDER BY revenue_per_mile DESC LIMIT 10
""")

show("5. Airport zones", """
    SELECT z.Zone AS zone, COUNT(*) AS trips,
           ROUND(AVG(c.driver_revenue), 2) AS avg_fare,
           ROUND(AVG(c.trip_distance), 2) AS avg_miles,
           ROUND(SUM(c.driver_revenue) / SUM(c.trip_distance), 2) AS revenue_per_mile
    FROM clean_trips c JOIN zones z ON z.LocationID = c.pu_zone_id
    WHERE z.Zone ILIKE '%airport%'
    GROUP BY ALL ORDER BY trips DESC
""")