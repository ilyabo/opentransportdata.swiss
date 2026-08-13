#!/usr/bin/env bash

set -euo pipefail

DATASET_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$DATASET_DIR/.." && pwd)"
source "$ROOT_DIR/common.sh"

require_command curl
require_command unzip
require_command duckdb

START_DATE="${START_DATE:-}"
DAYS="${DAYS:-7}"

"$ROOT_DIR/service-points-v2/prepare.sh"

cd "$DATASET_DIR"
download_if_missing \
  "https://data.opentransportdata.swiss/de/dataset/occupancy-forecast-json-dataset/permalink" \
  "data/input/occupancy-forecast.zip"
extract_zip_if_needed "data/input/occupancy-forecast.zip" "data/input/occupancy-forecast"

duckdb \
  -cmd "SET VARIABLE start_date = '$START_DATE'; SET VARIABLE days = $DAYS;" \
  < transform.sql

print_parquet_summary "data/output/locations.parquet"
print_parquet_summary "data/output/flows.parquet"

