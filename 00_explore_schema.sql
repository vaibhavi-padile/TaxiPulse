-- 00_explore_schema.sql
-- Register the raw data and take a first look. Nothing is modified here.
-- Placeholders like {{RAW_GLOB}} are filled in by run_pipeline.py.

CREATE OR REPLACE VIEW raw_trips AS
SELECT * FROM read_parquet('{{RAW_GLOB}}');

CREATE OR REPLACE TABLE zones AS
SELECT * FROM read_csv_auto('{{ZONES_CSV}}');

-- Column names and types of the trip file
DESCRIBE SELECT * FROM raw_trips;

-- Size and time span
SELECT
    COUNT(*)                         AS total_rows,
    MIN(tpep_pickup_datetime)        AS first_pickup,
    MAX(tpep_pickup_datetime)        AS last_pickup,
    COUNT(DISTINCT PULocationID)     AS distinct_pickup_zones
FROM raw_trips;

-- Peek at a few rows from each source
SELECT * FROM raw_trips LIMIT 5;
SELECT * FROM zones LIMIT 5;
