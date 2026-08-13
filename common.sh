#!/usr/bin/env bash

set -euo pipefail

require_command() {
  local command_name="$1"
  if ! command -v "$command_name" >/dev/null 2>&1; then
    echo "Required command not found: $command_name" >&2
    exit 1
  fi
}

ensure_duckdb_extension() {
  local extension_name="$1"

  if duckdb -c "LOAD ${extension_name};" >/dev/null 2>&1; then
    return
  fi

  echo "Installing DuckDB extension: $extension_name"
  duckdb -c "INSTALL ${extension_name}; LOAD ${extension_name};"
}

download_if_missing() {
  local url="$1"
  local destination="$2"
  local partial="${destination}.part"

  mkdir -p "$(dirname "$destination")"
  if [[ -s "$destination" ]]; then
    echo "Using existing download: $destination"
    return
  fi

  echo "Downloading: $url"
  curl \
    --fail \
    --location \
    --retry 4 \
    --retry-delay 2 \
    --connect-timeout 30 \
    --output "$partial" \
    "$url"
  mv "$partial" "$destination"
}

extract_zip_if_needed() {
  local archive="$1"
  local destination="$2"
  local marker="$destination/.extracted-complete"

  if [[ -f "$marker" ]]; then
    echo "Using existing extraction: $destination"
    return
  fi

  mkdir -p "$destination"
  echo "Extracting: $archive"
  unzip -oq "$archive" -d "$destination"
  touch "$marker"
}

print_parquet_summary() {
  local parquet_file="$1"
  duckdb -c "SELECT '$parquet_file' AS file, count(*) AS rows FROM read_parquet('$parquet_file');"
}
