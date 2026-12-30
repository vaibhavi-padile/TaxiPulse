# TaxiPulse: NYC Taxi Demand in SQL

**Where and when should a yellow-taxi driver be to earn the most?**

I cleaned one month of NYC yellow taxi trips (4.37 million rows) with DuckDB and SQL, ranked pickup zones for every hour of the week, and turned the results into driver recommendations and a Tableau dashboard.

**Tableau dashboard:** [add your Tableau Public link here]

![Dashboard](tableau/screenshots/dashboard.png)

## Key findings

- **Data quality:** 10 validation rules removed 228,329 of 4,366,094 rows (5.2%), leaving **4,137,765 trips** to analyse.
- **Busiest zones:** Upper East Side South (194,341 trips), Upper East Side North (172,503) and Midtown Center (164,632) lead the month. JFK Airport is fourth with 146,576. The top 10 zones account for 33.5% of all trips.
- **Peak demand:** Thursday at 21:00 is the busiest hour, averaging about 10,341 pickups per day. Weekend small hours are far busier than weekday ones: Saturday 00:00 averages 8,365 pickups per day, against 2,037 on Monday 00:00.
- **The busiest hours are not the best-paying hours.** Fare per hour of driving is highest in the small hours (peak: Monday 04:00 at $107) and lowest in the afternoon (Thursday 16:00 at $60), because quiet roads make trips faster.
- **Best zones for a driver (excluding airports):** Midtown Center on weekday overnights ($92 per driving hour), Lower East Side on weekday mornings ($88), East Williamsburg on weekend overnights ($105), and Financial District North on weekday and weekend nights ($82 and $79).
- **Airports look best, with a catch.** With airports included, JFK ranks first in 9 of 10 time blocks, at up to $120.66 per driving hour (weekday overnight). That figure cannot see airport queues or the empty drive back, so it is an upper bound.
- **A hidden data issue:** 37% of trips (cash and flex-fare) have no recorded tip, so tips would favour card-heavy zones. Earnings are measured on the metered fare only.

## What the project does

| Step | SQL file | Output |
|---|---|---|
| Explore the schema | `00_explore_schema.sql` | Columns, date range, sample rows |
| Data quality report | `01_data_quality_report.sql` | `outputs/data_quality_report.csv` |
| Clean trips table | `02_clean_trips_view.sql` | Validated, de-duplicated table with derived columns |
| Demand by zone and hour | `03_demand_by_zone_hour.sql` | `outputs/top_zones_per_hour.csv` (top 5 zones per hour) |
| Revenue per mile | `04_revenue_per_mile.sql` | `outputs/revenue_per_mile.csv`, Tableau inputs in `data/processed/` |
| Driver recommendations | `05_driver_recommendations.sql` | `outputs/driver_recommendations.csv` (60 rows) |

**SQL techniques:** CTEs, window functions (`RANK`, `LAG`, `ROW_NUMBER`, `QUANTILE_CONT`), conditional aggregation with `FILTER`, joins, `UNION ALL`, and Parquet queries with `read_parquet`.

## Data

NYC Taxi and Limousine Commission, Yellow Taxi Trip Records for October 2026 (Parquet), plus the Taxi Zone Lookup table.
Source: https://www.nyc.gov/site/tlc/about/tlc-trip-record-data.page

The raw files are not in this repository. Download them into `data/raw/` (see below).

## How to run

1. Download `yellow_tripdata_YYYY-MM.parquet` and `taxi_zone_lookup.csv` into `data/raw/`.
2. Install the dependency: `pip install -r requirements.txt`
3. Run the pipeline: `python run_pipeline.py`

The runner executes `sql/00` to `sql/05` in order against `taxipulse.duckdb` and writes the CSVs. The month is read from the Parquet file name; add `--month YYYY-MM` to set it yourself, or `--min-trips 100` to change the minimum sample size.

## Data cleaning

Each rule flags rows; a row is dropped if it fails any of them. The rules overlap, so the counts below add up to more than the 228,329 rows removed.

| Rule | Rows flagged |
|---|---|
| Zero or negative trip distance | 153,865 |
| Dropoff at or before pickup | 53,808 |
| Non-positive fare | 18,260 |
| Non-positive total amount | 16,902 |
| Unknown pickup zone (264/265 or not in lookup) | 6,410 |
| Implied speed above 80 mph | 1,410 |
| Distance above 100 miles | 173 |
| Pickup outside the chosen month | 35 |
| Trip longer than 24 hours | 35 |
| Null pickup/dropoff time or zone | 0 |
| Exact duplicate rows | 0 |

Kept but reported: 1,324,730 rows (30.3%) with no passenger count, which is not used in the analysis.

## Method and decisions

- **Driver revenue is the metered fare, not fare plus tip.** About 62% of trips are card payments, with an average tip of $4.45 on a $20.03 fare. Cash trips record a $0 tip, and flex-fare trips (29% of trips) almost none. Including tips would reward card-heavy zones for how people pay.
- **Fare per driving hour** is fare divided by loaded driving time. It does not include waiting or driving empty, which the data cannot show.
- **Weekdays are compared per day, not in total.** October 2026 has five Thursdays, Fridays and Saturdays and four of every other weekday, so raw totals made those days look about 25% busier than they were. The heatmap export divides by the number of days.
- **Recommendation rule:** for each day type and time block, keep zones in the top quartile of trip volume (so a driver can find fares), rank them by fare per driving hour, and keep the top 3. Zones need at least 50 trips in the block. This is done twice: for all zones, and excluding the three airport zones.

## Limitations

- One month cannot show seasonality, and it may include holidays or weather events.
- Demand shows where fares started, not how many other drivers compete for them.
- `revenue_per_mile.csv` contains a few implausible slices (for example South Ozone Park, above $30 per mile). They appear to be JFK-area pickups with badly recorded distance. I have not confirmed the cause, and they do not enter the recommendations.
- Revenue per mile favours short Manhattan trips because of the fixed starting charge.

## Project structure

```
sql/            00 explore, 01 data quality, 02 clean table, 03 demand, 04 revenue, 05 recommendations
outputs/        final CSVs
data/raw/       Parquet and zone lookup (gitignored)
data/processed/ CSVs for Tableau
tableau/        workbook and screenshots
run_pipeline.py runs the SQL files in order with DuckDB
```

## Tools

DuckDB, SQL, Python, Tableau Public.
