.bail on

SET threads = 4;
SET preserve_insertion_order = false;
SET memory_limit = '8GB';

CREATE OR REPLACE TEMP TABLE service_points AS
SELECT * FROM read_parquet('../service-points-v2/data/output/locations.parquet');

CREATE OR REPLACE TEMP TABLE actual_raw AS
SELECT row_number() OVER () AS source_row_id, *
FROM read_csv_auto(
  'data/input/ist-daten.csv',
  header = true,
  all_varchar = true,
  sample_size = -1,
  null_padding = true,
  ignore_errors = true
);

CREATE OR REPLACE TEMP TABLE actual_normalized AS
WITH timestamp_fields AS (
  SELECT
    r.*,
    TRY_STRPTIME(BETRIEBSTAG, '%d.%m.%Y')::DATE AS service_date,
    coalesce(TRY_STRPTIME(AB_PROGNOSE, '%d.%m.%Y %H:%M:%S'), TRY_STRPTIME(AB_PROGNOSE, '%d.%m.%Y %H:%M')) AS forecast_departure,
    TRY_STRPTIME(ABFAHRTSZEIT, '%d.%m.%Y %H:%M') AS planned_departure,
    coalesce(TRY_STRPTIME(AN_PROGNOSE, '%d.%m.%Y %H:%M:%S'), TRY_STRPTIME(AN_PROGNOSE, '%d.%m.%Y %H:%M')) AS forecast_arrival,
    TRY_STRPTIME(ANKUNFTSZEIT, '%d.%m.%Y %H:%M') AS planned_arrival,
    coalesce(
      nullif(trim(SLOID), ''),
      CASE WHEN trim(BPUIC) LIKE 'ch:%' THEN trim(BPUIC) END
    ) AS join_sloid,
    CASE
      WHEN regexp_full_match(trim(BPUIC), '[0-9]{7,9}') THEN substr(trim(BPUIC), 1, 7)
    END AS join_number
  FROM actual_raw r
), parsed AS (
  SELECT
    *,
    coalesce(
      CASE
        WHEN forecast_departure::DATE BETWEEN service_date - INTERVAL 1 DAY AND service_date + INTERVAL 1 DAY
          AND (planned_departure IS NULL OR abs(date_diff('minute', planned_departure, forecast_departure)) <= 360)
        THEN forecast_departure
      END,
      planned_departure,
      CASE
        WHEN forecast_arrival::DATE BETWEEN service_date - INTERVAL 1 DAY AND service_date + INTERVAL 1 DAY
          AND (planned_arrival IS NULL OR abs(date_diff('minute', planned_arrival, forecast_arrival)) <= 360)
        THEN forecast_arrival
      END,
      planned_arrival
    ) AS event_timestamp,
    coalesce(planned_departure, planned_arrival) AS planned_timestamp
  FROM timestamp_fields
), located AS (
  SELECT
    p.*,
    coalesce(by_sloid.id, by_number.id) AS location_id
  FROM parsed p
  LEFT JOIN service_points by_sloid ON by_sloid.sloid = p.join_sloid
  LEFT JOIN service_points by_number ON by_number.id = p.join_number
)
SELECT
  *,
  CASE
    WHEN date_diff('minute', planned_timestamp, event_timestamp) BETWEEN -120 AND 360
    THEN date_diff('minute', planned_timestamp, event_timestamp)
  END AS delay_minutes,
  row_number() OVER (
    PARTITION BY service_date, FAHRT_BEZEICHNER
    ORDER BY event_timestamp NULLS LAST, source_row_id NULLS LAST
  ) AS stop_rank,
  count(*) OVER (
    PARTITION BY service_date, FAHRT_BEZEICHNER
  ) AS stop_count,
  lead(location_id) OVER (
    PARTITION BY service_date, FAHRT_BEZEICHNER
    ORDER BY event_timestamp NULLS LAST, source_row_id NULLS LAST
  ) AS next_location_id
FROM located
WHERE location_id IS NOT NULL
  AND service_date IS NOT NULL
  AND event_timestamp IS NOT NULL
  AND lower(coalesce(FAELLT_AUS_TF, 'false')) NOT IN ('true', '1');

CREATE OR REPLACE TEMP TABLE raw_flows AS
WITH segments AS (
  SELECT
    location_id::VARCHAR AS origin,
    next_location_id::VARCHAR AS dest,
    date_trunc('hour', event_timestamp)::TIMESTAMP AS time,
    service_date,
    BETREIBER_ID AS operator_id,
    BETREIBER_ABK AS operator_abbreviation,
    BETREIBER_NAME AS operator_name,
    PRODUKT_ID AS transport_mode,
    LINIEN_ID AS line_id,
    LINIEN_TEXT AS line_name,
    VERKEHRSMITTEL_TEXT AS vehicle_type,
    AB_PROGNOSE_STATUS AS prediction_status,
    delay_minutes,
    'operated_stop_segment'::VARCHAR AS flow_type
  FROM actual_normalized
  WHERE next_location_id IS NOT NULL AND location_id <> next_location_id
), journey_od AS (
  SELECT
    first_stop.location_id::VARCHAR AS origin,
    last_stop.location_id::VARCHAR AS dest,
    date_trunc('hour', first_stop.event_timestamp)::TIMESTAMP AS time,
    first_stop.service_date,
    first_stop.BETREIBER_ID AS operator_id,
    first_stop.BETREIBER_ABK AS operator_abbreviation,
    first_stop.BETREIBER_NAME AS operator_name,
    first_stop.PRODUKT_ID AS transport_mode,
    first_stop.LINIEN_ID AS line_id,
    first_stop.LINIEN_TEXT AS line_name,
    first_stop.VERKEHRSMITTEL_TEXT AS vehicle_type,
    first_stop.AB_PROGNOSE_STATUS AS prediction_status,
    first_stop.delay_minutes,
    'operated_journey_od'::VARCHAR AS flow_type
  FROM actual_normalized first_stop
  JOIN actual_normalized last_stop
    ON last_stop.service_date = first_stop.service_date
    AND last_stop.FAHRT_BEZEICHNER = first_stop.FAHRT_BEZEICHNER
    AND last_stop.stop_rank = last_stop.stop_count
  WHERE first_stop.stop_rank = 1
    AND first_stop.location_id <> last_stop.location_id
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
    operator_id,
    operator_abbreviation,
    operator_name,
    transport_mode,
    line_id,
    line_name,
    vehicle_type,
    coalesce(nullif(prediction_status, ''), 'PROGNOSE') AS prediction_status,
    CASE
      WHEN delay_minutes IS NULL THEN 'unknown'
      WHEN delay_minutes < -1 THEN 'early'
      WHEN delay_minutes <= 2 THEN 'on_time_0_2m'
      WHEN delay_minutes <= 5 THEN 'delay_3_5m'
      WHEN delay_minutes <= 15 THEN 'delay_6_15m'
      ELSE 'delay_over_15m'
    END AS delay_bucket,
    round(avg(delay_minutes), 1) AS average_delay_minutes,
    flow_type
  FROM raw_flows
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
