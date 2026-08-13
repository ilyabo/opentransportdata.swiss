.bail on

SET threads = 4;
SET preserve_insertion_order = false;

CREATE OR REPLACE TEMP VIEW service_points_raw AS
SELECT *
FROM read_csv_auto(
  'data/input/service-points.csv',
  header = true,
  all_varchar = true,
  sample_size = -1,
  null_padding = true,
  ignore_errors = true
);

COPY (
  SELECT DISTINCT
    trim(number)::VARCHAR AS id,
    trim(designationOfficial)::VARCHAR AS name,
    TRY_CAST(replace(trim(wgs84North), ',', '.') AS DOUBLE) AS lat,
    TRY_CAST(replace(trim(wgs84East), ',', '.') AS DOUBLE) AS lon,
    trim(sloid)::VARCHAR AS sloid,
    trim(abbreviation)::VARCHAR AS abbreviation,
    trim(cantonAbbreviation)::VARCHAR AS canton,
    trim(municipalityName)::VARCHAR AS municipality,
    trim(meansOfTransport)::VARCHAR AS means_of_transport,
    trim(businessOrganisationAbbreviationDe)::VARCHAR AS operator,
    lower(trim(stopPoint)) IN ('true', '1') AS is_stop,
    lower(trim(operatingPoint)) IN ('true', '1') AS is_operating_point
  FROM service_points_raw
  WHERE
    trim(number) <> ''
    AND TRY_CAST(replace(trim(wgs84North), ',', '.') AS DOUBLE) BETWEEN -90 AND 90
    AND TRY_CAST(replace(trim(wgs84East), ',', '.') AS DOUBLE) BETWEEN -180 AND 180
) TO 'data/output/locations.parquet'
(FORMAT PARQUET, COMPRESSION ZSTD);
