# opentransportdata.swiss → Flowmap City

Reproducible shell and DuckDB pipelines that download selected datasets from
opentransportdata.swiss and prepare Flowmap City compatible Parquet files.

Each main dataset writes:

- `data/output/locations.parquet` with `id`, `name`, `lat`, and `lon`.
- `data/output/flows.parquet` with `origin`, `dest`, `count`, and `time`, plus
  useful filter attributes.

Downloads are cached. A non-empty file in `data/input` is reused on subsequent
runs. Delete a particular input file or extracted directory intentionally when
you want to refresh that source.

## Requirements

- Bash
- DuckDB 1.5 or newer
- curl
- unzip

## Run everything

```bash
./run-all.sh
```

The first run downloads several large source files and can take a while.
Individual pipelines can be run independently; they automatically prepare the
shared service-point reference first when needed.

## Datasets

### [`gtfs-scheduled-service`](gtfs-scheduled-service/README.md)

Prepares scheduled railway journey OD and consecutive-stop through traffic from
the national 2026 GTFS timetable.

### [`ist-daten-v2`](ist-daten-v2/README.md)

Prepares operated journey OD and consecutive-stop through traffic from the
latest daily Ist-Daten feed, with useful service and delay attributes.

### [`occupancy-forecast`](occupancy-forecast/README.md)

Prepares station-to-station train sections with first- and second-class
occupancy forecasts for a selected seven-day window.

### [`zugzahlen`](zugzahlen/README.md)

Prepares annual passenger- and freight-train traffic in both directions on
railway infrastructure sections from 2021 through 2025.

### [`einundaus`](einundaus/README.md)

Prepares annual station activity as self-flows using average daily, weekday and
non-weekday boarding and alighting figures.

### [`road-traffic-counters`](road-traffic-counters/README.md)

Collects live directional road-counter snapshots and prepares vehicle volumes
and speeds in coverage-aware time buckets. This optional pipeline requires an
opentransportdata.swiss API key and is not included in `run-all.sh`.

### [`service-points-v2`](service-points-v2/README.md)

Prepares the shared geocoded Swiss public-transport location reference used by
the other pipelines.

The linked dataset READMEs contain the Flowmap City project title and
description, source links, column mapping and full preparation decisions.
