.bail on

SET threads = 4;
SET preserve_insertion_order = false;
SET memory_limit = '8GB';

CREATE OR REPLACE TEMP TABLE stops AS
SELECT * FROM read_csv_auto('data/input/gtfs/stops.txt', header=true, all_varchar=true, sample_size=-1);

CREATE OR REPLACE TEMP TABLE routes AS
SELECT * FROM read_csv_auto('data/input/gtfs/routes.txt', header=true, all_varchar=true, sample_size=-1);

CREATE OR REPLACE TEMP TABLE trips AS
SELECT * FROM read_csv_auto('data/input/gtfs/trips.txt', header=true, all_varchar=true, sample_size=-1);

CREATE OR REPLACE TEMP TABLE stop_times AS
SELECT
  *,
  TRY_CAST(stop_sequence AS INTEGER) AS stop_sequence_num,
  TRY_CAST(split_part(departure_time, ':', 1) AS INTEGER) * 3600
    + TRY_CAST(split_part(departure_time, ':', 2) AS INTEGER) * 60
    + TRY_CAST(split_part(departure_time, ':', 3) AS INTEGER) AS departure_seconds
FROM read_csv_auto('data/input/gtfs/stop_times.txt', header=true, all_varchar=true, sample_size=-1);

CREATE OR REPLACE TEMP TABLE calendar AS
SELECT
  *,
  strptime(start_date, '%Y%m%d')::DATE AS start_date_value,
  strptime(end_date, '%Y%m%d')::DATE AS end_date_value
FROM read_csv_auto('data/input/gtfs/calendar.txt', header=true, all_varchar=true, sample_size=-1);

CREATE OR REPLACE TEMP TABLE calendar_dates AS
SELECT
  *,
  strptime(date, '%Y%m%d')::DATE AS service_date_value
FROM read_csv_auto('data/input/gtfs/calendar_dates.txt', header=true, all_varchar=true, sample_size=-1);

CREATE OR REPLACE TEMP TABLE agencies AS
SELECT * FROM read_csv_auto('data/input/gtfs/agency.txt', header=true, all_varchar=true, sample_size=-1);

CREATE OR REPLACE TEMP TABLE parameters AS
WITH bounds AS (
  SELECT
    least(min(start_date_value), (SELECT min(service_date_value) FROM calendar_dates)) AS min_date,
    greatest(max(end_date_value), (SELECT max(service_date_value) FROM calendar_dates)) AS max_date
  FROM calendar
), requested AS (
  SELECT
    TRY_CAST(getvariable('start_date') AS DATE) AS requested_start,
    TRY_CAST(getvariable('days') AS INTEGER) AS days,
    min_date,
    max_date
  FROM bounds
)
SELECT
  coalesce(
    requested_start,
    greatest(
      min_date,
      least(date_trunc('week', current_date)::DATE, max_date - (days - 1) * INTERVAL 1 DAY)
    )
  )::DATE AS window_start,
  days,
  min_date,
  max_date
FROM requested;

CREATE OR REPLACE TEMP TABLE requested_dates AS
SELECT d::DATE AS service_date
FROM parameters p,
generate_series(
  p.window_start,
  p.window_start + (p.days - 1) * INTERVAL 1 DAY,
  INTERVAL 1 DAY
) AS dates(d)
WHERE d::DATE BETWEEN p.min_date AND p.max_date;

CREATE OR REPLACE TEMP TABLE service_dates AS
WITH regular_service AS (
  SELECT c.service_id, d.service_date
  FROM calendar c
  JOIN requested_dates d
    ON d.service_date BETWEEN c.start_date_value AND c.end_date_value
  WHERE CASE extract(isodow FROM d.service_date)
    WHEN 1 THEN c.monday
    WHEN 2 THEN c.tuesday
    WHEN 3 THEN c.wednesday
    WHEN 4 THEN c.thursday
    WHEN 5 THEN c.friday
    WHEN 6 THEN c.saturday
    WHEN 7 THEN c.sunday
  END = '1'
), additions AS (
  SELECT service_id, service_date_value AS service_date
  FROM calendar_dates
  WHERE exception_type = '1'
    AND service_date_value IN (SELECT service_date FROM requested_dates)
), removals AS (
  SELECT service_id, service_date_value AS service_date
  FROM calendar_dates
  WHERE exception_type = '2'
    AND service_date_value IN (SELECT service_date FROM requested_dates)
)
SELECT DISTINCT candidate.service_id, candidate.service_date
FROM (
  SELECT * FROM regular_service
  UNION ALL
  SELECT * FROM additions
) candidate
WHERE NOT EXISTS (
  SELECT 1 FROM removals r
  WHERE r.service_id = candidate.service_id
    AND r.service_date = candidate.service_date
);

CREATE OR REPLACE TEMP TABLE trip_stops AS
SELECT
  sd.service_date,
  t.trip_id,
  t.route_id,
  t.direction_id,
  t.trip_headsign,
  st.stop_id,
  st.stop_sequence_num,
  st.departure_seconds,
  r.agency_id,
  r.route_short_name,
  r.route_long_name,
  r.route_type,
  coalesce(a.agency_name, r.agency_id, 'Unknown') AS agency_name,
  CASE
    WHEN TRY_CAST(r.route_type AS INTEGER) IN (0, 900) OR TRY_CAST(r.route_type AS INTEGER) BETWEEN 901 AND 999 THEN 'tram'
    WHEN TRY_CAST(r.route_type AS INTEGER) = 1 OR TRY_CAST(r.route_type AS INTEGER) BETWEEN 400 AND 699 THEN 'metro'
    WHEN TRY_CAST(r.route_type AS INTEGER) = 2 OR TRY_CAST(r.route_type AS INTEGER) BETWEEN 100 AND 399 THEN 'rail'
    WHEN TRY_CAST(r.route_type AS INTEGER) IN (3, 11) OR TRY_CAST(r.route_type AS INTEGER) BETWEEN 700 AND 899 THEN 'bus'
    WHEN TRY_CAST(r.route_type AS INTEGER) = 4 OR TRY_CAST(r.route_type AS INTEGER) BETWEEN 1000 AND 1299 THEN 'water'
    WHEN TRY_CAST(r.route_type AS INTEGER) = 5 THEN 'cable_tram'
    WHEN TRY_CAST(r.route_type AS INTEGER) = 6 OR TRY_CAST(r.route_type AS INTEGER) BETWEEN 1300 AND 1399 THEN 'aerial_lift'
    WHEN TRY_CAST(r.route_type AS INTEGER) = 7 OR TRY_CAST(r.route_type AS INTEGER) BETWEEN 1400 AND 1499 THEN 'funicular'
    WHEN TRY_CAST(r.route_type AS INTEGER) BETWEEN 1500 AND 1599 THEN 'taxi'
    ELSE 'other'
  END AS transport_mode,
  sd.service_date::TIMESTAMP + st.departure_seconds * INTERVAL 1 SECOND AS departure_timestamp
FROM trips t
JOIN service_dates sd USING (service_id)
JOIN stop_times st USING (trip_id)
JOIN routes r USING (route_id)
LEFT JOIN agencies a ON a.agency_id = r.agency_id
WHERE st.stop_id IS NOT NULL
  AND st.departure_seconds IS NOT NULL;

CREATE OR REPLACE TEMP VIEW trip_stops_enriched AS
SELECT
  *,
  row_number() OVER (
    PARTITION BY service_date, trip_id ORDER BY stop_sequence_num
  ) AS stop_rank,
  count(*) OVER (
    PARTITION BY service_date, trip_id
  ) AS stop_count,
  lead(stop_id) OVER (
    PARTITION BY service_date, trip_id ORDER BY stop_sequence_num
  ) AS next_stop_id
FROM trip_stops;

CREATE OR REPLACE TEMP TABLE raw_flows AS
WITH segments AS (
  SELECT
    stop_id::VARCHAR AS origin,
    next_stop_id::VARCHAR AS dest,
    date_trunc('hour', departure_timestamp)::TIMESTAMP AS time,
    service_date,
    NULL::VARCHAR AS agency_id,
    NULL::VARCHAR AS agency_name,
    NULL::VARCHAR AS route_id,
    NULL::VARCHAR AS route_short_name,
    NULL::VARCHAR AS route_long_name,
    NULL::VARCHAR AS route_type,
    transport_mode,
    NULL::VARCHAR AS direction_id,
    NULL::VARCHAR AS trip_headsign,
    'scheduled_stop_segment'::VARCHAR AS flow_type
  FROM trip_stops_enriched
  WHERE next_stop_id IS NOT NULL AND stop_id <> next_stop_id
), journey_od AS (
  SELECT
    first_stop.stop_id::VARCHAR AS origin,
    last_stop.stop_id::VARCHAR AS dest,
    date_trunc('hour', first_stop.departure_timestamp)::TIMESTAMP AS time,
    first_stop.service_date,
    first_stop.agency_id,
    first_stop.agency_name,
    first_stop.route_id,
    first_stop.route_short_name,
    first_stop.route_long_name,
    first_stop.route_type,
    first_stop.transport_mode,
    first_stop.direction_id,
    first_stop.trip_headsign,
    'scheduled_journey_od'::VARCHAR AS flow_type
  FROM trip_stops_enriched first_stop
  JOIN trip_stops_enriched last_stop
    ON last_stop.service_date = first_stop.service_date
    AND last_stop.trip_id = first_stop.trip_id
    AND last_stop.stop_rank = last_stop.stop_count
  WHERE first_stop.stop_rank = 1
    AND first_stop.stop_id <> last_stop.stop_id
)
SELECT * FROM segments
UNION ALL
SELECT * FROM journey_od;

COPY (
  SELECT
    origin,
    dest,
    count(*)::DOUBLE AS count,
    time,
    service_date,
    strftime(service_date, '%A') AS weekday,
    CASE WHEN extract(isodow FROM service_date) IN (6, 7) THEN 'weekend' ELSE 'weekday' END AS day_type,
    extract(hour FROM time)::INTEGER AS departure_hour,
    CASE
      WHEN extract(hour FROM time) < 6 THEN 'night'
      WHEN extract(hour FROM time) < 9 THEN 'morning_peak'
      WHEN extract(hour FROM time) < 16 THEN 'daytime'
      WHEN extract(hour FROM time) < 19 THEN 'evening_peak'
      ELSE 'evening'
    END AS time_period,
    agency_id,
    agency_name,
    route_id,
    route_short_name,
    route_long_name,
    route_type,
    transport_mode,
    direction_id,
    trip_headsign,
    flow_type
  FROM raw_flows
  WHERE
    lower(getvariable('transport_modes')) = 'all'
    OR transport_mode IN (
      SELECT trim(mode)
      FROM unnest(string_split(lower(getvariable('transport_modes')), ',')) AS modes(mode)
    )
  GROUP BY ALL
) TO 'data/output/flows.parquet'
(FORMAT PARQUET, COMPRESSION ZSTD);

COPY (
  WITH used_locations AS (
    SELECT origin AS id FROM read_parquet('data/output/flows.parquet')
    UNION
    SELECT dest AS id FROM read_parquet('data/output/flows.parquet')
  )
  SELECT DISTINCT
    s.stop_id::VARCHAR AS id,
    s.stop_name::VARCHAR AS name,
    TRY_CAST(s.stop_lat AS DOUBLE) AS lat,
    TRY_CAST(s.stop_lon AS DOUBLE) AS lon,
    s.location_type,
    s.parent_station,
    s.platform_code
  FROM stops s
  JOIN used_locations u ON u.id = s.stop_id
  WHERE TRY_CAST(s.stop_lat AS DOUBLE) BETWEEN -90 AND 90
    AND TRY_CAST(s.stop_lon AS DOUBLE) BETWEEN -180 AND 180
) TO 'data/output/locations.parquet'
(FORMAT PARQUET, COMPRESSION ZSTD);

SELECT * FROM parameters;
