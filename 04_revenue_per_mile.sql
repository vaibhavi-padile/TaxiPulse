-- 04_revenue_per_mile.sql
-- Earning efficiency per pickup zone, hour and day type.
-- Slices with fewer than {{MIN_TRIPS}} trips are dropped so tiny samples cannot top the ranking.

CREATE OR REPLACE TABLE zone_hour_earnings AS
SELECT
    pu_zone_id,
    day_type,
    pickup_hour,
    COUNT(*)                                                       AS trips,
    ROUND(SUM(driver_revenue) / NULLIF(SUM(trip_distance), 0), 2)  AS revenue_per_mile,
    -- income per hour of loaded driving (waiting for the next fare is not in the data)
    ROUND(SUM(driver_revenue) / NULLIF(SUM(duration_min), 0) * 60, 2) AS revenue_per_trip_hour,
    ROUND(AVG(driver_revenue), 2)                                  AS avg_revenue_per_trip,
    ROUND(AVG(trip_distance), 2)                                   AS avg_trip_miles
FROM clean_trips
GROUP BY pu_zone_id, day_type, pickup_hour
HAVING COUNT(*) >= {{MIN_TRIPS}};

CREATE OR REPLACE TABLE revenue_per_mile_export AS
SELECT
    z.Borough AS borough,
    z.Zone    AS zone,
    e.*
FROM zone_hour_earnings e
LEFT JOIN zones z ON z.LocationID = e.pu_zone_id;

-- Preview: best revenue per mile on weekday evenings
SELECT borough, zone, pickup_hour, trips, revenue_per_mile, revenue_per_trip_hour
FROM revenue_per_mile_export
WHERE day_type = 'weekday' AND pickup_hour BETWEEN 16 AND 19
ORDER BY revenue_per_mile DESC
LIMIT 10;

COPY (SELECT * FROM revenue_per_mile_export ORDER BY day_type, pickup_hour, revenue_per_mile DESC)
TO '{{OUT_DIR}}/revenue_per_mile.csv' (HEADER, DELIMITER ',');

-- Tableau inputs (data/processed)
-- 1) Heatmap: day of week x hour, whole city
COPY (
    SELECT
        dow,
        CASE dow WHEN 1 THEN 'Mon' WHEN 2 THEN 'Tue' WHEN 3 THEN 'Wed' WHEN 4 THEN 'Thu'
                 WHEN 5 THEN 'Fri' WHEN 6 THEN 'Sat' ELSE 'Sun' END AS dow_name,
        pickup_hour,
        COUNT(*)                                                         AS trips,
        ROUND(SUM(driver_revenue) / NULLIF(SUM(trip_distance), 0), 2)    AS revenue_per_mile,
        ROUND(SUM(driver_revenue) / NULLIF(SUM(duration_min), 0) * 60, 2) AS revenue_per_trip_hour
    FROM clean_trips
    GROUP BY dow, pickup_hour
    ORDER BY dow, pickup_hour
) TO '{{PROCESSED_DIR}}/heatmap_dow_hour.csv' (HEADER, DELIMITER ',');

-- 2) Zone level metrics for the map (join to the TLC taxi zone shapefile on LocationID in Tableau)
COPY (
    SELECT
        d.pu_zone_id AS LocationID,
        z.Borough    AS borough,
        z.Zone       AS zone,
        d.day_type,
        d.pickup_hour,
        d.trips,
        d.avg_trips_per_day,
        d.demand_rank,
        e.revenue_per_mile,
        e.revenue_per_trip_hour,
        e.avg_revenue_per_trip
    FROM zone_hour_demand d
    LEFT JOIN zone_hour_earnings e USING (pu_zone_id, day_type, pickup_hour)
    LEFT JOIN zones z ON z.LocationID = d.pu_zone_id
    ORDER BY d.day_type, d.pickup_hour, d.demand_rank
) TO '{{PROCESSED_DIR}}/zone_hour_metrics.csv' (HEADER, DELIMITER ',');
