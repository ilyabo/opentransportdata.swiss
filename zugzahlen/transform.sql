LOAD excel;

CREATE OR REPLACE TEMP TABLE raw_zugzahlen AS
SELECT *
FROM read_xlsx(
  'data/input/zugzahlen.xlsx',
  sheet = '2021-2025',
  header = true,
  normalize_names = true
);

CREATE OR REPLACE TEMP TABLE service_points AS
SELECT *
FROM read_parquet('../service-points-v2/data/output/locations.parquet');

CREATE OR REPLACE TEMP TABLE prepared_flows AS
WITH typed AS (
  SELECT
    trim(pid_abschnitt) AS section_id,
    trim(isb) AS infrastructure_manager,
    CAST(CAST(strecke_nummer AS BIGINT) AS VARCHAR) AS route_number,
    trim(strecke_bezeichnung) AS route_name,
    CASE upper(trim(strecke_art))
      WHEN 'STRECKE' THEN 'route'
      WHEN 'KNOTEN' THEN 'node'
      ELSE lower(trim(strecke_art))
    END AS route_type,
    trim(bp_von_abschnitt) AS listed_from_code,
    trim(bp_von_abschnitt_bezeichnung) AS listed_from_name,
    trim(bp_bis_abschnitt) AS listed_to_code,
    trim(bp_bis_abschnitt_bezeichnung) AS listed_to_name,
    in_richtung AS follows_listed_direction,
    CASE trim(geschaeftscode)
      WHEN 'Personenverkehr' THEN 'passenger'
      WHEN 'Gueterverkehr' THEN 'freight'
      ELSE lower(trim(geschaeftscode))
    END AS traffic_type,
    CAST(jahr AS BIGINT) AS year,
    CAST(round(anzahl_zuege) AS BIGINT) AS train_count,
    gesamtbelastung_bruttotonnen::DOUBLE AS gross_tonnes,
    trassenkilometer::DOUBLE AS track_km,
    stromverbrauch_auf_abschnitt::DOUBLE AS traction_energy_kwh
  FROM raw_zugzahlen
  WHERE anzahl_zuege > 0
), directed AS (
  SELECT
    CASE WHEN follows_listed_direction THEN listed_from_code ELSE listed_to_code END AS origin_code,
    CASE WHEN follows_listed_direction THEN listed_to_code ELSE listed_from_code END AS dest_code,
    CASE WHEN follows_listed_direction THEN listed_from_name ELSE listed_to_name END AS source_origin_name,
    CASE WHEN follows_listed_direction THEN listed_to_name ELSE listed_from_name END AS source_dest_name,
    *
  FROM typed
)
SELECT
  origin_location.id AS origin,
  dest_location.id AS dest,
  train_count AS count,
  make_timestamp(year, 1, 1, 0, 0, 0) AS time,
  year,
  traffic_type,
  infrastructure_manager,
  route_number,
  route_name,
  route_type,
  section_id,
  CASE WHEN follows_listed_direction THEN 'as_listed' ELSE 'reverse' END AS direction,
  origin_code AS source_origin_code,
  source_origin_name,
  dest_code AS source_dest_code,
  source_dest_name,
  gross_tonnes,
  track_km,
  traction_energy_kwh,
  round(gross_tonnes / train_count, 2) AS average_train_weight_tonnes,
  round(track_km / train_count, 4) AS approximate_section_length_km,
  round(traction_energy_kwh / train_count, 2) AS average_energy_kwh_per_train,
  'rail_section_through_traffic' AS flow_type
FROM directed
JOIN service_points AS origin_location
  ON upper(origin_location.abbreviation) = upper(origin_code)
JOIN service_points AS dest_location
  ON upper(dest_location.abbreviation) = upper(dest_code);

COPY (
  SELECT
    id,
    name,
    lat,
    lon,
    sloid,
    abbreviation,
    canton,
    municipality,
    means_of_transport,
    operator,
    is_stop,
    is_operating_point
  FROM service_points
  WHERE id IN (
    SELECT origin FROM prepared_flows
    UNION
    SELECT dest FROM prepared_flows
  )
  ORDER BY id
) TO 'data/output/locations.parquet' (FORMAT PARQUET, COMPRESSION ZSTD);

COPY (
  SELECT *
  FROM prepared_flows
  ORDER BY time, section_id, traffic_type, direction
) TO 'data/output/flows.parquet' (FORMAT PARQUET, COMPRESSION ZSTD);
