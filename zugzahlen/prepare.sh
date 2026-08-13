#!/usr/bin/env bash

set -euo pipefail

DATASET_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$DATASET_DIR/.." && pwd)"
source "$ROOT_DIR/common.sh"

require_command curl
require_command duckdb
ensure_duckdb_extension excel

"$ROOT_DIR/service-points-v2/prepare.sh"

cd "$DATASET_DIR"
download_if_missing \
  "https://data.opentransportdata.swiss/de/dataset/zugzahlen/permalink" \
  "data/input/zugzahlen.xlsx"

duckdb < transform.sql

print_parquet_summary "data/output/locations.parquet"
print_parquet_summary "data/output/flows.parquet"
