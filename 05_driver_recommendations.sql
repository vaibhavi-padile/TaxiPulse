-- 05_driver_recommendations.sql
-- Turn the numbers into a decision: for each day type and time block, where should a driver be?
-- Rule: keep zones whose demand is in the top quartile for that block (so there are enough fares),
-- then rank them by earnings per hour of driving and keep the top 3.
-- Two scopes are produced: all zones, and excluding the three airport zones (1 Newark, 132 JFK, 138 LaGuardia).
-- Airports rank high on earnings per driving hour, but the metric cannot see queue time or the empty ride back.

CREATE OR REPLACE TABLE driver_recommendations AS
WITH day_counts AS (
    SELECT day_type, COUNT(DISTINCT CAST(pickup_ts AS DATE)) AS n_days
    FROM clean_trips
    GROUP BY day_type
),
blocked AS (
    SELECT
        pu_zone_id,
        day_type,
        CASE
            WHEN pickup_hour BETWEEN 0  AND 5  THEN '1 Overnight (00-05)'
            WHEN pickup_hour BETWEEN 6  AND 9  THEN '2 Morning rush (06-09)'
            WHEN pickup_hour BETWEEN 10 AND 15 THEN '3 Midday (10-15)'
            WHEN pickup_hour BETWEEN 16 AND 19 THEN '4 Evening rush (16-19)'
            ELSE                                    '5 Night (20-23)'
        END AS time_block,
        driver_revenue,
        trip_distance,
        duration_min
    FROM clean_trips
),
zone_block AS (
    SELECT
        b.pu_zone_id,
        b.day_type,
        b.time_block,
        COUNT(*)                                                           AS trips,
        ROUND(COUNT(*) * 1.0 / d.n_days, 1)                                AS avg_trips_per_day,
        ROUND(SUM(b.driver_revenue) / NULLIF(SUM(b.trip_distance), 0), 2)  AS revenue_per_mile,
        ROUND(SUM(b.driver_revenue) / NULLIF(SUM(b.duration_min), 0) * 60, 2) AS revenue_per_trip_hour,
        ROUND(AVG(b.driver_revenue), 2)                                    AS avg_revenue_per_trip
    FROM blocked b
    JOIN day_counts d USING (day_type)
    GROUP BY b.pu_zone_id, b.day_type, b.time_block, d.n_days
    HAVING COUNT(*) >= {{MIN_TRIPS}}
),
scoped AS (
    SELECT 'All zones' AS scope, * FROM zone_block
    UNION ALL
    SELECT 'Excluding airports' AS scope, * FROM zone_block WHERE pu_zone_id NOT IN (1, 132, 138)
),
busy_enough AS (
    SELECT
        *,
        QUANTILE_CONT(trips, 0.75) OVER (PARTITION BY scope, day_type, time_block) AS demand_p75
    FROM scoped
),
ranked AS (
    SELECT
        *,
        ROW_NUMBER() OVER (PARTITION BY scope, day_type, time_block
                           ORDER BY revenue_per_trip_hour DESC) AS rec_rank
    FROM busy_enough
    WHERE trips >= demand_p75
)
SELECT
    r.scope,
    r.day_type,
    SUBSTR(r.time_block, 3)  AS time_block,
    CAST(SUBSTR(r.time_block, 1, 1) AS INTEGER) AS block_order,
    r.rec_rank,
    z.Borough                AS borough,
    z.Zone                   AS zone,
    r.pu_zone_id             AS LocationID,
    r.trips,
    r.avg_trips_per_day,
    r.revenue_per_mile,
    r.revenue_per_trip_hour,
    r.avg_revenue_per_trip,
    'On a ' || r.day_type || ' ' || lower(SUBSTR(r.time_block, 3)) || ', pick up in ' || z.Zone
        || ' (' || z.Borough || '): about $' || CAST(r.revenue_per_trip_hour AS VARCHAR)
        || ' per driving hour, ~' || CAST(r.avg_trips_per_day AS VARCHAR) || ' trips per day in that block.' AS recommendation
FROM ranked r
LEFT JOIN zones z ON z.LocationID = r.pu_zone_id
WHERE r.rec_rank <= 3;

SELECT scope, day_type, time_block, rec_rank, zone, revenue_per_trip_hour, avg_trips_per_day
FROM driver_recommendations
ORDER BY scope, day_type, block_order, rec_rank;

COPY (SELECT * EXCLUDE (block_order) FROM driver_recommendations ORDER BY scope, day_type, block_order, rec_rank)
TO '{{OUT_DIR}}/driver_recommendations.csv' (HEADER, DELIMITER ',');