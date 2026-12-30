-- 01_data_quality_report.sql
-- Flag every row against a set of validation rules, then summarise.
-- "hard" rules remove a row from the analysis. "soft" rules are reported only.

CREATE OR REPLACE VIEW trips_flagged AS
WITH flagged AS (
    SELECT
        t.*,
        -- HARD RULES
        (t.tpep_pickup_datetime IS NULL OR t.tpep_dropoff_datetime IS NULL
         OR t.PULocationID IS NULL OR t.DOLocationID IS NULL)                      AS f_null_key,
        COALESCE(t.tpep_pickup_datetime <  DATE '{{MONTH_START}}'
              OR t.tpep_pickup_datetime >= DATE '{{MONTH_START}}' + INTERVAL 1 MONTH, FALSE)
                                                                                   AS f_pickup_outside_month,
        COALESCE(t.tpep_dropoff_datetime <= t.tpep_pickup_datetime, FALSE)         AS f_nonpositive_duration,
        COALESCE(date_diff('second', t.tpep_pickup_datetime, t.tpep_dropoff_datetime) > 86400, FALSE)
                                                                                   AS f_duration_over_24h,
        COALESCE(t.trip_distance <= 0, FALSE)                                      AS f_zero_distance,
        COALESCE(t.trip_distance > 100, FALSE)                                     AS f_distance_over_100mi,
        COALESCE(t.fare_amount <= 0, FALSE)                                        AS f_nonpositive_fare,
        COALESCE(t.total_amount <= 0, FALSE)                                       AS f_nonpositive_total,
        COALESCE(date_diff('second', t.tpep_pickup_datetime, t.tpep_dropoff_datetime) > 0
                 AND t.trip_distance
                     / (date_diff('second', t.tpep_pickup_datetime, t.tpep_dropoff_datetime) / 3600.0) > 80,
                 FALSE)                                                            AS f_speed_over_80mph,
        (t.PULocationID IN (264, 265)
         OR t.PULocationID NOT IN (SELECT LocationID FROM zones))                  AS f_unknown_pickup_zone,
        -- SOFT RULES (kept in the data)
        (t.passenger_count IS NULL)                                                AS s_null_passenger_count,
        COALESCE(t.passenger_count = 0 OR t.passenger_count > 6, FALSE)            AS s_passenger_count_out_of_range
    FROM raw_trips t
)
SELECT
    *,
    (f_null_key OR f_pickup_outside_month OR f_nonpositive_duration OR f_duration_over_24h
     OR f_zero_distance OR f_distance_over_100mi OR f_nonpositive_fare OR f_nonpositive_total
     OR f_speed_over_80mph OR f_unknown_pickup_zone)                               AS hard_fail
FROM flagged;

CREATE OR REPLACE TABLE data_quality_report AS
WITH agg AS (
    SELECT
        COUNT(*)                                               AS total_rows,
        COUNT(*) FILTER (WHERE f_null_key)                     AS n_null_key,
        COUNT(*) FILTER (WHERE f_pickup_outside_month)         AS n_outside_month,
        COUNT(*) FILTER (WHERE f_nonpositive_duration)         AS n_nonpos_duration,
        COUNT(*) FILTER (WHERE f_duration_over_24h)            AS n_over_24h,
        COUNT(*) FILTER (WHERE f_zero_distance)                AS n_zero_distance,
        COUNT(*) FILTER (WHERE f_distance_over_100mi)          AS n_over_100mi,
        COUNT(*) FILTER (WHERE f_nonpositive_fare)             AS n_nonpos_fare,
        COUNT(*) FILTER (WHERE f_nonpositive_total)            AS n_nonpos_total,
        COUNT(*) FILTER (WHERE f_speed_over_80mph)             AS n_speed,
        COUNT(*) FILTER (WHERE f_unknown_pickup_zone)          AS n_unknown_zone,
        COUNT(*) FILTER (WHERE s_null_passenger_count)         AS n_null_pax,
        COUNT(*) FILTER (WHERE s_passenger_count_out_of_range) AS n_bad_pax,
        COUNT(*) FILTER (WHERE hard_fail)                      AS n_hard_fail
    FROM trips_flagged
),
dups AS (
    SELECT (SELECT COUNT(*) FROM raw_trips) - COUNT(*) AS n_dups
    FROM (SELECT DISTINCT * FROM raw_trips)
),
rules AS (
    SELECT 1  AS sort_order, 'raw_rows' AS rule, 'Total rows in the raw file' AS description, total_rows AS rows_flagged, 'info' AS action FROM agg
    UNION ALL SELECT 2,  'null_key_columns',        'Null pickup/dropoff time or zone id',                 n_null_key,      'dropped' FROM agg
    UNION ALL SELECT 3,  'pickup_outside_month',    'Pickup timestamp outside the chosen month',           n_outside_month, 'dropped' FROM agg
    UNION ALL SELECT 4,  'nonpositive_duration',    'Dropoff at or before pickup',                         n_nonpos_duration,'dropped' FROM agg
    UNION ALL SELECT 5,  'duration_over_24h',       'Trip longer than 24 hours',                           n_over_24h,      'dropped' FROM agg
    UNION ALL SELECT 6,  'zero_distance',           'trip_distance is zero or negative',                   n_zero_distance, 'dropped' FROM agg
    UNION ALL SELECT 7,  'distance_over_100mi',     'trip_distance above 100 miles',                       n_over_100mi,    'dropped' FROM agg
    UNION ALL SELECT 8,  'nonpositive_fare',        'fare_amount is zero or negative',                     n_nonpos_fare,   'dropped' FROM agg
    UNION ALL SELECT 9,  'nonpositive_total',       'total_amount is zero or negative',                    n_nonpos_total,  'dropped' FROM agg
    UNION ALL SELECT 10, 'speed_over_80mph',        'Implied average speed above 80 mph',                  n_speed,         'dropped' FROM agg
    UNION ALL SELECT 11, 'unknown_pickup_zone',     'Pickup zone is 264/265 (unknown) or not in lookup',   n_unknown_zone,  'dropped' FROM agg
    UNION ALL SELECT 12, 'null_passenger_count',    'passenger_count is null',                             n_null_pax,      'kept (not used in analysis)' FROM agg
    UNION ALL SELECT 13, 'passenger_count_out_of_range', 'passenger_count is 0 or above 6',               n_bad_pax,       'kept (not used in analysis)' FROM agg
    UNION ALL SELECT 14, 'exact_duplicate_rows',    'Rows identical to another row in every column',       n_dups,          'dropped' FROM agg, dups
    UNION ALL SELECT 15, 'rows_failing_any_hard_rule', 'Rows failing at least one dropped rule (before deduplication)', n_hard_fail, 'dropped' FROM agg
)
SELECT
    r.sort_order,
    r.rule,
    r.description,
    r.rows_flagged,
    ROUND(100.0 * r.rows_flagged / a.total_rows, 3) AS pct_of_raw_rows,
    r.action
FROM rules r CROSS JOIN agg a;

SELECT * FROM data_quality_report ORDER BY sort_order;

COPY (SELECT * FROM data_quality_report ORDER BY sort_order)
TO '{{OUT_DIR}}/data_quality_report.csv' (HEADER, DELIMITER ',');
