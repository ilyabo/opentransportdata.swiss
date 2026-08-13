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
TRANSPORT_MODES="${TRANSPORT_MODES:-rail}"

cd "$DATASET_DIR"
download_if_missing \
  "https://data.opentransportdata.swiss/de/dataset/timetable-2026-gtfs2020/permalink" \
  "data/input/gtfs.zip"
extract_zip_if_needed "data/input/gtfs.zip" "data/input/gtfs"

duckdb \
  -cmd "SET VARIABLE start_date = '$START_DATE'; SET VARIABLE days = $DAYS; SET VARIABLE transport_modes = '$TRANSPORT_MODES';" \
  < transform.sql

print_parquet_summary "data/output/locations.parquet"
print_parquet_summary "data/output/flows.parquet"
