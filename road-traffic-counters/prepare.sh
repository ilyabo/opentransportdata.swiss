#!/usr/bin/env bash

set -euo pipefail

DATASET_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$DATASET_DIR/.." && pwd)"
source "$ROOT_DIR/common.sh"

require_command curl
require_command duckdb
require_command xmllint
require_command xsltproc

BUCKET_MINUTES="${BUCKET_MINUTES:-15}"
USE_SAMPLE_DATA="${USE_SAMPLE_DATA:-0}"

if ! [[ "$BUCKET_MINUTES" =~ ^[0-9]+$ ]] || (( BUCKET_MINUTES < 1 || BUCKET_MINUTES > 1440 )); then
  echo "BUCKET_MINUTES must be an integer from 1 through 1440." >&2
  exit 1
fi

cd "$DATASET_DIR"
mkdir -p data/input/snapshots data/output

download_if_missing \
  "https://data.opentransportdata.swiss/de/dataset/trafficcounters/permalink" \
  "data/input/measurement-sites.xml"

xmllint --noout data/input/measurement-sites.xml

if [[ -n "${OTD_API_KEY:-}" ]]; then
  request_time="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  snapshot_stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  request_file="$(mktemp "${TMPDIR:-/tmp}/otd-road-request.XXXXXX.xml")"
  snapshot_file="data/input/snapshots/measured-data-${snapshot_stamp}.xml"
  partial_file="${snapshot_file}.part"
  trap 'rm -f "$request_file" "$partial_file"' EXIT

  sed "s/__PUBLICATION_TIME__/${request_time}/" pull-measured-data.xml > "$request_file"

  echo "Collecting current road-counter snapshot: $snapshot_file"
  curl \
    --fail \
    --location \
    --retry 4 \
    --retry-delay 2 \
    --connect-timeout 30 \
    --compressed \
    --header "Authorization: Bearer ${OTD_API_KEY}" \
    --header "User-Agent: flowmap-city-opentransportdata-prep/1.0" \
    --header "Content-Type: application/xml" \
    --header "SoapAction: http://opentransportdata.swiss/TDP/Soap_Datex2/Pull/v1/pullMeasuredData" \
    --data-binary "@${request_file}" \
    --output "$partial_file" \
    "https://api.opentransportdata.swiss/TDP/Soap_Datex2/Pull"

  xmllint --noout "$partial_file"
  fault_count="$(xmllint --xpath 'count(//*[local-name()="Fault"])' "$partial_file")"
  if [[ "$fault_count" != "0" ]]; then
    echo "The road-counter API returned a SOAP fault; snapshot was not saved." >&2
    xmllint --xpath 'string(//*[local-name()="Fault"])' "$partial_file" >&2 || true
    exit 1
  fi
  mv "$partial_file" "$snapshot_file"
fi

shopt -s nullglob
dynamic_files=(data/input/snapshots/*.xml)
source_mode="live_snapshots"

if (( ${#dynamic_files[@]} == 0 )); then
  if [[ "$USE_SAMPLE_DATA" != "1" ]]; then
    cat >&2 <<'EOF'
No live road-counter snapshots are available.

Set OTD_API_KEY and rerun to collect the current minute:
  OTD_API_KEY=... ./road-traffic-counters/prepare.sh

Or validate the pipeline with the official example response:
  USE_SAMPLE_DATA=1 ./road-traffic-counters/prepare.sh
EOF
    exit 1
  fi

  require_command unzip
  download_if_missing \
    "https://opentransportdata.swiss/wp-content/uploads/2024/09/examples_road_traffic_counters.zip" \
    "data/input/examples-road-traffic-counters.zip"
  extract_zip_if_needed \
    "data/input/examples-road-traffic-counters.zip" \
    "data/input/examples-road-traffic-counters"
  dynamic_files=(data/input/examples-road-traffic-counters/Example_MeasuredData_filtered_response.xml)
  source_mode="official_example"
fi

echo "Extracting DATEX II master data."
xsltproc xslt/sites-to-psv.xsl data/input/measurement-sites.xml \
  > data/input/measurement-sites.psv
xsltproc xslt/characteristics-to-psv.xsl data/input/measurement-sites.xml \
  > data/input/measurement-characteristics.psv

echo "Extracting ${#dynamic_files[@]} DATEX II measurement snapshot(s)."
first_file=1
for dynamic_file in "${dynamic_files[@]}"; do
  xmllint --noout "$dynamic_file"
  if (( first_file == 1 )); then
    xsltproc xslt/measured-data-to-psv.xsl "$dynamic_file" \
      > data/input/measured-data.psv
    first_file=0
  else
    xsltproc xslt/measured-data-to-psv.xsl "$dynamic_file" \
      | tail -n +2 >> data/input/measured-data.psv
  fi
done

duckdb \
  -cmd "SET VARIABLE bucket_minutes = ${BUCKET_MINUTES}; SET VARIABLE source_mode = '${source_mode}';" \
  < transform.sql

print_parquet_summary "data/output/locations.parquet"
print_parquet_summary "data/output/flows.parquet"
