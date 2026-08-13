CREATE OR REPLACE TEMP TABLE raw_sites AS
SELECT *
FROM read_csv(
  'data/input/measurement-sites.psv',
  delim = '|',
  header = true,
  all_varchar = true,
  null_padding = true
);

CREATE OR REPLACE TEMP TABLE raw_characteristics AS
SELECT *
FROM read_csv(
  'data/input/measurement-characteristics.psv',
  delim = '|',
  header = true,
  all_varchar = true,
  null_padding = true
);

CREATE OR REPLACE TEMP TABLE raw_measures AS
SELECT *
FROM read_csv(
  'data/input/measured-data.psv',
  delim = '|',
  header = true,
  all_varchar = true,
  null_padding = true
);

CREATE OR REPLACE TEMP TABLE sites AS
SELECT
  trim(site_id) AS id,
  concat('Road counter ', trim(site_id)) AS name,
  try_cast(latitude AS DOUBLE) AS lat,
  try_cast(longitude AS DOUBLE) AS lon,
  split_part(trim(site_id), ':', 1) AS provider,
  regexp_replace(trim(site_id), '\.[^.]+$', '') AS counter_group,
  regexp_extract(trim(site_id), '\.([^.]+)$', 1) AS detector,
  try_cast(site_version AS INTEGER) AS site_version,
  try_cast(number_of_lanes AS INTEGER) AS number_of_lanes,
  nullif(trim(carriageway), '') AS carriageway,
  nullif(trim(lane), '') AS lane,
  nullif(trim(tmc_direction), '') AS tmc_direction,
  nullif(trim(tmc_location_code), '') AS tmc_location_code,
  nullif(trim(tmc_table_number), '') AS tmc_table_number,
  nullif(trim(tmc_table_version), '') AS tmc_table_version
FROM raw_sites
WHERE try_cast(latitude AS DOUBLE) BETWEEN -90 AND 90
  AND try_cast(longitude AS DOUBLE) BETWEEN -180 AND 180;

CREATE OR REPLACE TEMP TABLE characteristics AS
SELECT DISTINCT
  trim(site_id) AS site_id,
  try_cast(measurement_index AS INTEGER) AS measurement_index,
  try_cast(period_seconds AS DOUBLE) AS period_seconds,
  trim(measurement_type) AS measurement_type,
  trim(vehicle_type) AS vehicle_type
FROM raw_characteristics
WHERE try_cast(measurement_index AS INTEGER) IS NOT NULL;

CREATE OR REPLACE TEMP TABLE measures AS
SELECT DISTINCT
  trim(measure.site_id) AS site_id,
  try_cast(measure.measurement_time AS TIMESTAMPTZ) AT TIME ZONE 'UTC' AS measurement_time,
  try_cast(measure.measurement_index AS INTEGER) AS measurement_index,
  try_cast(measure.vehicle_flow_rate AS DOUBLE) AS vehicle_flow_rate,
  try_cast(measure.average_speed_kmh AS DOUBLE) AS average_speed_kmh,
  try_cast(measure.input_values AS BIGINT) AS input_values,
  nullif(trim(measure.data_error), '') AS data_error,
  characteristic.period_seconds,
  characteristic.measurement_type,
  characteristic.vehicle_type
FROM raw_measures AS measure
JOIN characteristics AS characteristic
  ON characteristic.site_id = trim(measure.site_id)
 AND characteristic.measurement_index = try_cast(measure.measurement_index AS INTEGER)
WHERE try_cast(measure.measurement_time AS TIMESTAMPTZ) IS NOT NULL;

CREATE OR REPLACE TEMP TABLE minute_counts AS
WITH paired AS (
  SELECT
    site_id,
    measurement_time,
    vehicle_type,
    max(vehicle_flow_rate) FILTER (WHERE measurement_type = 'trafficFlow') AS flow_rate,
    max(average_speed_kmh) FILTER (WHERE measurement_type = 'trafficSpeed') AS average_speed,
    max(input_values) FILTER (WHERE measurement_type = 'trafficSpeed') AS input_count,
    max(period_seconds) FILTER (WHERE measurement_type = 'trafficFlow') AS period_seconds,
    string_agg(DISTINCT data_error, ', ') FILTER (WHERE data_error IS NOT NULL) AS data_errors
  FROM measures
  GROUP BY site_id, measurement_time, vehicle_type
)
SELECT
  site_id,
  measurement_time,
  CASE vehicle_type
    WHEN 'car' THEN 'light'
    WHEN 'lorry' THEN 'heavy'
    WHEN 'anyVehicle' THEN 'unclassified'
    ELSE lower(vehicle_type)
  END AS vehicle_class,
  vehicle_type,
  CAST(
    greatest(
      0,
      round(coalesce(input_count, flow_rate * coalesce(period_seconds, 60) / 3600))
    ) AS BIGINT
  ) AS vehicle_count,
  flow_rate,
  average_speed,
  data_errors
FROM paired
WHERE input_count IS NOT NULL OR flow_rate IS NOT NULL;

CREATE OR REPLACE TEMP TABLE prepared_flows AS
WITH bucketed AS (
  SELECT
    site_id,
    time_bucket(
      CAST(concat(getvariable('bucket_minutes'), ' minutes') AS INTERVAL),
      measurement_time
    ) AS time,
    vehicle_class,
    vehicle_type,
    sum(vehicle_count)::BIGINT AS vehicle_count,
    count(DISTINCT measurement_time)::INTEGER AS observed_minutes,
    avg(flow_rate) AS average_flow_rate,
    sum(average_speed * vehicle_count) FILTER (WHERE average_speed IS NOT NULL)
      / nullif(sum(vehicle_count) FILTER (WHERE average_speed IS NOT NULL), 0)
      AS weighted_average_speed,
    string_agg(DISTINCT data_errors, ', ') FILTER (WHERE data_errors IS NOT NULL) AS data_errors
  FROM minute_counts
  GROUP BY site_id, time, vehicle_class, vehicle_type
)
SELECT
  site.id AS origin,
  site.id AS dest,
  bucketed.vehicle_count AS count,
  bucketed.time,
  bucketed.vehicle_class,
  bucketed.vehicle_type AS datex_vehicle_type,
  round(bucketed.weighted_average_speed, 1) AS average_speed_kmh,
  round(bucketed.average_flow_rate, 1) AS average_flow_rate_vehicles_per_hour,
  bucketed.observed_minutes,
  getvariable('bucket_minutes')::INTEGER AS expected_minutes,
  round(bucketed.observed_minutes::DOUBLE / getvariable('bucket_minutes'), 3) AS coverage_fraction,
  site.provider,
  site.counter_group,
  site.detector,
  site.number_of_lanes,
  site.carriageway,
  site.lane,
  site.tmc_direction,
  site.tmc_location_code,
  bucketed.data_errors,
  getvariable('source_mode')::VARCHAR AS source_mode,
  'road_counter_self_flow' AS flow_type
FROM bucketed
JOIN sites AS site ON site.id = bucketed.site_id
WHERE bucketed.vehicle_count > 0;

COPY (
  SELECT *
  FROM sites
  WHERE id IN (SELECT origin FROM prepared_flows)
  ORDER BY id
) TO 'data/output/locations.parquet' (FORMAT PARQUET, COMPRESSION ZSTD);

COPY (
  SELECT *
  FROM prepared_flows
  ORDER BY time, origin, vehicle_class
) TO 'data/output/flows.parquet' (FORMAT PARQUET, COMPRESSION ZSTD);
