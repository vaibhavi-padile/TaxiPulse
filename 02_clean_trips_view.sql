-- 02_clean_trips_view.sql
-- Keep only rows that pass every hard rule, remove exact duplicates, add derived columns.
-- Stored as a table (not a view) so the window queries downstream run fast.

CREATE OR REPLACE TABLE clean_trips AS
SELECT DISTINCT
    tpep_pickup_datetime                                              AS pickup_ts,
    tpep_dropoff_datetime                                             AS dropoff_ts,
    PULocationID                                                      AS pu_zone_id,
    DOLocationID                                                      AS do_zone_id,
    passenger_count,
    payment_type,
    trip_distance,
    fare_amount,
    tip_amount,
    tolls_amount,
    total_amount,
    -- Driver income: fare only; tips are not recorded for cash or flex-fare trips
    fare_amount                                          AS driver_revenue,
    fare_amount + tip_amount                                          AS revenue_with_tip,
    date_diff('second', tpep_pickup_datetime, tpep_dropoff_datetime) / 60.0 AS duration_min,
    hour(tpep_pickup_datetime)                                        AS pickup_hour,
    isodow(tpep_pickup_datetime)                                      AS dow,            -- 1 = Mon ... 7 = Sun
    CASE WHEN isodow(tpep_pickup_datetime) >= 6 THEN 'weekend' ELSE 'weekday' END AS day_type
FROM trips_flagged
WHERE NOT hard_fail;

-- Before / after check
SELECT
    (SELECT COUNT(*) FROM raw_trips)    AS raw_rows,
    (SELECT COUNT(*) FROM clean_trips)  AS clean_rows,
    ROUND(100.0 * (SELECT COUNT(*) FROM clean_trips) / (SELECT COUNT(*) FROM raw_trips), 2) AS pct_kept;
