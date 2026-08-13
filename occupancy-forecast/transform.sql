.bail on

SET threads = 4;
SET preserve_insertion_order = false;
SET memory_limit = '8GB';

CREATE OR REPLACE TEMP TABLE service_points AS
SELECT * FROM read_parquet('../service-points-v2/data/output/locations.parquet');

CREATE OR REPLACE TEMP TABLE occupancy_files AS
SELECT *
FROM read_json_auto(
  'data/input/occupancy-forecast/**/*.json',
  union_by_name = true,
  maximum_object_size = 268435456
);

CREATE OR REPLACE TEMP TABLE parameters AS
WITH bounds AS (
  SELECT min(TRY_CAST(opDate AS DATE)) AS min_date, max(TRY_CAST(opDate AS DATE)) AS max_date
  FROM occupancy_files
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
    greatest(min_date, least(current_date, max_date - (days - 1) * INTERVAL 1 DAY))
  )::DATE AS window_start,
  days,
  min_date,
  max_date
FROM requested;

CREATE OR REPLACE TEMP TABLE occupancy_sections AS
SELECT
  cast(f.operatorRef AS VARCHAR) AS operator_id,
  CASE cast(f.operatorRef AS VARCHAR)
    WHEN '11' THEN 'SBB'
    WHEN '33' THEN 'BLS'
    WHEN '65' THEN 'Thurbo'
    WHEN '82' THEN 'SOB'
    WHEN '86' THEN 'Zentralbahn'
    ELSE 'Other'
  END AS operator_name,
  TRY_CAST(f.opDate AS DATE) AS service_date,
  cast(train.trainNumber AS VARCHAR) AS train_number,
  cast(section.departureStationId AS VARCHAR) AS origin,
  cast(section.destinationStationId AS VARCHAR) AS dest,
  TRY_STRPTIME(
    cast(f.opDate AS VARCHAR) || ' ' || cast(section.departureTime AS VARCHAR),
    '%Y-%m-%d %H:%M:%S'
  ) + coalesce(TRY_CAST(section.departureDayShift AS INTEGER), 0) * INTERVAL 1 DAY AS departure_timestamp,
  (
    SELECT occ.occupancyLevel
    FROM unnest(section.expectedDepartureOccupancies) AS occupancy(occ)
    WHERE occ.fareClass = 'firstClass'
    LIMIT 1
  ) AS first_class_occupancy,
  (
    SELECT occ.occupancyLevel
    FROM unnest(section.expectedDepartureOccupancies) AS occupancy(occ)
    WHERE occ.fareClass = 'secondClass'
    LIMIT 1
  ) AS second_class_occupancy
FROM occupancy_files f,
unnest(f.trains) AS trains(train),
unnest(train.sections) AS sections(section)
CROSS JOIN parameters p
WHERE TRY_CAST(f.opDate AS DATE)
  BETWEEN p.window_start AND p.window_start + (p.days - 1) * INTERVAL 1 DAY;

COPY (
  SELECT
    s.origin,
    s.dest,
    count(*)::DOUBLE AS count,
    date_trunc('hour', s.departure_timestamp)::TIMESTAMP AS time,
    s.service_date,
    strftime(s.service_date, '%A') AS weekday,
    CASE WHEN extract(isodow FROM s.service_date) IN (6, 7) THEN 'weekend' ELSE 'weekday' END AS day_type,
    extract(hour FROM s.departure_timestamp)::INTEGER AS departure_hour,
    CASE
      WHEN extract(hour FROM s.departure_timestamp) < 6 THEN 'night'
      WHEN extract(hour FROM s.departure_timestamp) < 9 THEN 'morning_peak'
      WHEN extract(hour FROM s.departure_timestamp) < 16 THEN 'daytime'
      WHEN extract(hour FROM s.departure_timestamp) < 19 THEN 'evening_peak'
      ELSE 'evening'
    END AS time_period,
    s.operator_id,
    s.operator_name,
    s.first_class_occupancy,
    s.second_class_occupancy,
    greatest(
      CASE s.first_class_occupancy
        WHEN 'manySeatsAvailable' THEN 1
        WHEN 'fewSeatsAvailable' THEN 2
        WHEN 'standingRoomOnly' THEN 3
        ELSE 0
      END,
      CASE s.second_class_occupancy
        WHEN 'manySeatsAvailable' THEN 1
        WHEN 'fewSeatsAvailable' THEN 2
        WHEN 'standingRoomOnly' THEN 3
        ELSE 0
      END
    ) AS max_occupancy_score,
    'forecast_stop_segment'::VARCHAR AS flow_type
  FROM occupancy_sections s
  JOIN service_points origin_location ON origin_location.id = s.origin
  JOIN service_points dest_location ON dest_location.id = s.dest
  WHERE s.origin <> s.dest AND s.departure_timestamp IS NOT NULL
  GROUP BY ALL
) TO 'data/output/flows.parquet'
(FORMAT PARQUET, COMPRESSION ZSTD);

COPY (
  WITH used_locations AS (
    SELECT origin AS id FROM read_parquet('data/output/flows.parquet')
    UNION
    SELECT dest AS id FROM read_parquet('data/output/flows.parquet')
  )
  SELECT sp.*
  FROM service_points sp
  JOIN used_locations u USING (id)
) TO 'data/output/locations.parquet'
(FORMAT PARQUET, COMPRESSION ZSTD);

SELECT * FROM parameters;
