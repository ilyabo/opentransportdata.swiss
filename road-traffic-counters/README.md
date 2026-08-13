# Live road traffic at Swiss counting stations

## Project details for Flowmap City

**Title**

Live road traffic at Swiss counting stations

**Description**

Explore light- and heavy-vehicle traffic measured at directional road counters
along major Swiss roads. Compare traffic volume, speed, direction and data
coverage in 15-minute buckets using live DATEX II data from the Federal Roads
Office FEDRO.

These are through-traffic observations at fixed points, not vehicle
origin–destination journeys.

## Source datasets and API

- [Traffic counters – static
  data](https://data.opentransportdata.swiss/de/dataset/trafficcounters):
  detector identifiers, coordinates, lane details and TMC direction metadata.
- [Traffic counters – live
  data](https://data.opentransportdata.swiss/de/dataset/trafficcountersrealtime):
  current minute-level vehicle flow and average speed measurements.
- [Official road-counter
  cookbook](https://opentransportdata.swiss/de/cookbook/road-traffic-cookbook/rt-road-traffic-counters/):
  DATEX II definitions, update behaviour, quality notes and examples.

Live access requires a personal key from the [opentransportdata.swiss API
Manager](https://api-manager.opentransportdata.swiss/). The key is read from
`OTD_API_KEY` and is never written to the project.

## Prepared outputs

- `data/output/locations.parquet`: directional detector locations referenced by
  the collected measurements.
- `data/output/flows.parquet`: vehicle counts aggregated into time buckets by
  detector and vehicle class.

Validation with the official example produces 4 locations and 5 non-zero flow
rows. Live output size depends on the snapshots collected locally.

## Collection behaviour

The API publishes only the preceding full minute and does not offer historical
data. Each authenticated run therefore saves a new raw XML response under
`data/input/snapshots/`; existing snapshots are retained and reused. To build a
useful time series, run the collector regularly, ideally once per minute.

Repeated responses for the same detector, minute and measurement index are
deduplicated during preparation. The static detector table is downloaded only
when `data/input/measurement-sites.xml` is absent.

The request deliberately omits detector filters so the API can return all
currently available providers and stations. If the service imposes a response
size restriction, add `siteRequestReference` filters to
`pull-measured-data.xml` following the official cookbook.

## Flow construction and filtering decisions

- Each directional `MeasurementSiteRecord` becomes a location.
- Each time bucket and vehicle class becomes a self-flow (`origin = dest`). A
  point measurement has no downstream destination, so connecting counters
  would invent routes not present in the source.
- DATEX `car` is labelled `light`, `lorry` is labelled `heavy`, and
  `anyVehicle` is labelled `unclassified`, following the source categories.
- `count` is the observed number of vehicles. It uses
  `numberOfInputValuesUsed` when available and otherwise converts the
  annualised `vehicleFlowRate` using the measurement period.
- Zero-count rows are omitted.
- Average speed is weighted by observed vehicle count.
- `tmc_direction`, carriageway, lane, provider and detector information remain
  available as filter attributes.
- Source error indicators are retained in `data_errors`; FEDRO notes that these
  live data undergo only minimal plausibility checks and are not equivalent to
  validated official statistics.

## Time bucketing and coverage

The default `time` bucket is 15 minutes in UTC. Override it with
`BUCKET_MINUTES`. Because a bucket may contain only some of its minutes, the
output includes:

- `observed_minutes`
- `expected_minutes`
- `coverage_fraction`

Filter for adequate coverage before comparing volumes. A single collected
minute in a 15-minute bucket has a coverage fraction of approximately 0.067.

## Flowmap City column mapping

| Flowmap field | Column |
| --- | --- |
| Location ID | `id` |
| Location name | `name` |
| Latitude | `lat` |
| Longitude | `lon` |
| Origin | `origin` |
| Destination | `dest` |
| Count | `count` |
| Time | `time` |

Useful filters include `vehicle_class`, `provider`, `tmc_direction`,
`carriageway`, `coverage_fraction`, `average_speed_kmh` and `data_errors`.

## Run with live data

```bash
cd /Users/ilya/Data/opentransportdata.swiss
OTD_API_KEY='your-key' ./road-traffic-counters/prepare.sh
BUCKET_MINUTES=60 OTD_API_KEY='your-key' ./road-traffic-counters/prepare.sh
```

The key must include the `trafficcountersrealtime` API subscription. Do not add
it to the script or commit it to version control.

## Validate without a key

```bash
USE_SAMPLE_DATA=1 ./road-traffic-counters/prepare.sh
```

This downloads and processes the official September 2024 example response. Its
flows are marked `source_mode=official_example` and must not be presented as
current observations.

This credential-dependent pipeline is intentionally not invoked by
`run-all.sh`.
