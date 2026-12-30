-- 03_demand_by_zone_hour.sql
-- Demand per pickup zone, hour and day type, with RANK (busiest zones) and LAG (hour-over-hour change).

CREATE OR REPLACE TABLE zone_hour_demand AS
WITH day_counts AS (
    -- number of distinct calendar days per day type, so weekday and weekend are comparable
    SELECT day_type, COUNT(DISTINCT CAST(pickup_ts AS DATE)) AS n_days
    FROM clean_trips
    GROUP BY day_type
),
zone_hour AS (
    SELECT
        c.pu_zone_id,
        c.day_type,
        c.pickup_hour,
        COUNT(*)                                   AS trips,
        ROUND(COUNT(*) * 1.0 / d.n_days, 2)        AS avg_trips_per_day
    FROM clean_trips c
    JOIN day_counts d USING (day_type)
    GROUP BY c.pu_zone_id, c.day_type, c.pickup_hour, d.n_days
),
with_lag AS (
    SELECT
        *,
        LAG(trips)       OVER w AS prev_hour_trips,
        LAG(pickup_hour) OVER w AS prev_hour
    FROM zone_hour
    WINDOW w AS (PARTITION BY pu_zone_id, day_type ORDER BY pickup_hour)
)
SELECT
    pu_zone_id,
    day_type,
    pickup_hour,
    trips,
    avg_trips_per_day,
    RANK() OVER (PARTITION BY day_type, pickup_hour ORDER BY trips DESC) AS demand_rank,
    -- only compare with the previous hour when it is really the adjacent hour
    CASE WHEN prev_hour = pickup_hour - 1 THEN prev_hour_trips END       AS prev_hour_trips,
    CASE WHEN prev_hour = pickup_hour - 1 AND prev_hour_trips > 0
         THEN ROUND(100.0 * (trips - prev_hour_trips) / prev_hour_trips, 1) END AS pct_change_vs_prev_hour
FROM with_lag;

CREATE OR REPLACE TABLE top_zones_per_hour AS
SELECT
    d.day_type,
    d.pickup_hour,
    d.demand_rank,
    z.Borough   AS borough,
    z.Zone      AS zone,
    d.pu_zone_id,
    d.trips,
    d.avg_trips_per_day,
    d.prev_hour_trips,
    d.pct_change_vs_prev_hour
FROM zone_hour_demand d
LEFT JOIN zones z ON z.LocationID = d.pu_zone_id
WHERE d.demand_rank <= 5;

-- Preview: top 5 zones for the weekday evening rush hour
SELECT * FROM top_zones_per_hour
WHERE day_type = 'weekday' AND pickup_hour = 18
ORDER BY demand_rank;

COPY (SELECT * FROM top_zones_per_hour ORDER BY day_type, pickup_hour, demand_rank)
TO '{{OUT_DIR}}/top_zones_per_hour.csv' (HEADER, DELIMITER ',');
