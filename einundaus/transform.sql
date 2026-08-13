LOAD excel;

CREATE OR REPLACE TEMP TABLE raw_station_activity AS
SELECT *
FROM read_xlsx(
  'data/input/einundaus.xlsx',
  sheet = 'data',
  header = true,
  normalize_names = true
);

CREATE OR REPLACE TEMP TABLE service_points AS
SELECT *
FROM read_parquet('../service-points-v2/data/output/locations.parquet');

CREATE OR REPLACE TEMP TABLE prepared_flows AS
SELECT
  location.id AS origin,
  location.id AS dest,
  CAST(round(source.dtv_tjm_tgm) AS BIGINT) AS count,
  make_timestamp(CAST(source.jahr_annee_anno AS BIGINT), 1, 1, 0, 0, 0) AS time,
  CAST(source.jahr_annee_anno AS BIGINT) AS year,
  'average_daily_boardings_and_alightings' AS metric,
  'station_activity_self_flow' AS flow_type,
  trim(source.code_codice) AS station_abbreviation,
  trim(source.bahnhof_gare_stazione) AS source_station_name,
  trim(source.kt_ct_cantone) AS source_canton,
  trim(source.isb_gi) AS infrastructure_manager,
  trim(source.evu_ef_itf) AS railway_undertakings,
  CAST(round(source.dwv_tmjo_tfm) AS BIGINT) AS average_weekday_traffic,
  CAST(round(source.dnwv_tmjno_tmgnl) AS BIGINT) AS average_non_weekday_traffic,
  round(source.dwv_tmjo_tfm / source.dtv_tjm_tgm, 3) AS weekday_to_daily_ratio,
  nullif(trim(source.bemerkungen), '') AS remarks_de,
  nullif(trim(source.remarques), '') AS remarks_fr,
  nullif(trim(source.note), '') AS remarks_it,
  nullif(trim(source.remarks), '') AS remarks_en
FROM raw_station_activity AS source
JOIN service_points AS location
  ON location.id = CAST(CAST(source.uic AS BIGINT) AS VARCHAR)
WHERE source.dtv_tjm_tgm > 0;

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
  WHERE id IN (SELECT origin FROM prepared_flows)
  ORDER BY id
) TO 'data/output/locations.parquet' (FORMAT PARQUET, COMPRESSION ZSTD);

COPY (
  SELECT *
  FROM prepared_flows
  ORDER BY time, origin
) TO 'data/output/flows.parquet' (FORMAT PARQUET, COMPRESSION ZSTD);
