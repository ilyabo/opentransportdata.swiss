# Scheduled Railway Flows in Switzerland

## Project details for Flowmap City

**Title**

Scheduled railway flows in Switzerland

**Description**

Explore scheduled railway movements across Switzerland by time of day, weekday
and route. The project includes both complete journey origin–destination flows
and through traffic between consecutive stops, derived from the official 2026
GTFS timetable published by opentransportdata.swiss:
https://data.opentransportdata.swiss/dataset/timetable-2026-gtfs2020

The flows represent scheduled vehicle services, not passenger journeys.

## Source dataset

[Fahrplan 2026 (GTFS2020)](https://data.opentransportdata.swiss/dataset/timetable-2026-gtfs2020)
contains the national public-transport timetable in GTFS format. The preparation
uses `agency.txt`, `routes.txt`, `trips.txt`, `stop_times.txt`, `stops.txt`,
`calendar.txt` and `calendar_dates.txt`.

## Prepared outputs

- `data/output/locations.parquet`: stops referenced by the selected flows.
- `data/output/flows.parquet`: aggregated scheduled movements.

With the default settings, the current prepared output covers rail services for
10–16 August 2026 and contains 4,850 locations and 881,290 flow rows.

## Flow construction

Two values of `flow_type` are produced:

- `scheduled_journey_od`: the first and last stop of each `trip_id` on each
  active service date. These rows retain agency, route, direction and headsign.
- `scheduled_stop_segment`: every pair of consecutive stops in a trip. To keep
  the through-traffic result compact, these rows are aggregated without agency,
  route, direction or headsign; those fields are `NULL` for segment flows.

`count` is the number of scheduled vehicle journeys represented by an
aggregated row. It must not be interpreted as a passenger count.

## Filtering decisions

- The default selection is `rail` only. Extended GTFS route types are mapped to
  `rail`, `tram`, `metro`, `bus`, `water`, `cable_tram`, `aerial_lift`,
  `funicular`, `taxi` or `other`.
- The default duration is seven consecutive service dates.
- If `START_DATE` is omitted, the current calendar week is used when it lies
  within the feed; otherwise the closest valid seven-day window is selected.
- Regular calendar service is combined with additions and removals from
  `calendar_dates.txt`.
- Trips whose first and last stops are identical are excluded from journey OD.
- Consecutive self-loops are excluded from segment flows.
- Locations without valid coordinates are excluded from `locations.parquet`;
  flows are retained only when their stop identifiers exist in the prepared
  location set.

## Time and attribute columns

| Column | Meaning |
| --- | --- |
| `time` | Departure timestamp truncated to the start of the hour |
| `service_date` | GTFS service date |
| `weekday` | English weekday name |
| `day_type` | `weekday` or `weekend` |
| `departure_hour` | Integer hour, 0–23 |
| `time_period` | Meaningful part-of-day bucket |
| `transport_mode` | Normalised GTFS mode |
| `agency_id`, `agency_name` | Operator attributes for journey OD |
| `route_id`, `route_short_name`, `route_long_name` | Route attributes for journey OD |
| `direction_id`, `trip_headsign` | Direction attributes for journey OD |
| `flow_type` | Complete journey OD or consecutive-stop segment |

Part-of-day buckets are:

- `night`: before 06:00
- `morning_peak`: 06:00–08:59
- `daytime`: 09:00–15:59
- `evening_peak`: 16:00–18:59
- `evening`: 19:00–23:59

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

Start with a `flow_type` filter so journey OD and segment through traffic are
not displayed together unintentionally.

## Run and customise

```bash
./gtfs-scheduled-service/prepare.sh
START_DATE=2026-09-07 DAYS=7 ./gtfs-scheduled-service/prepare.sh
TRANSPORT_MODES=rail,tram,bus ./gtfs-scheduled-service/prepare.sh
TRANSPORT_MODES=all ./gtfs-scheduled-service/prepare.sh
```

The GTFS ZIP and extracted files are reused on reruns.

