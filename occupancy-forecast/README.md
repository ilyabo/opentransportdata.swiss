# Forecast Train Occupancy in Switzerland

## Project details for Flowmap City

**Title**

Forecast train occupancy in Switzerland

**Description**

Explore forecast train occupancy between consecutive stations across the Swiss
rail network. Compare first- and second-class occupancy by operator, day and
time of day using daily forecasts from opentransportdata.swiss:
https://data.opentransportdata.swiss/dataset/occupancy-forecast-json-dataset

Flow width represents the number of scheduled train sections in each aggregate;
occupancy is a categorical forecast and not a passenger count.

## Source datasets

- [Occupancy Forecast JSON Dataset](https://data.opentransportdata.swiss/dataset/occupancy-forecast-json-dataset):
  daily section-level forecasts for approximately the next three months.
- [Dienststellen (v2)](https://data.opentransportdata.swiss/dataset/service-point-v2):
  station names and WGS84 coordinates.

## Prepared outputs

- `data/output/locations.parquet`: stations referenced by the selected flows.
- `data/output/flows.parquet`: aggregated station-to-station forecast sections.

With the default settings, the current prepared output covers 13–19 August
2026 and contains 974 locations and 401,596 flow rows.

## Flow construction and filtering decisions

- Every source section from `departureStationId` to `destinationStationId`
  becomes a candidate `forecast_stop_segment` flow.
- The default window is seven days, starting on the current date when it lies
  within the downloaded forecast horizon. `START_DATE` and `DAYS` can override
  this selection.
- Departure day shifts are applied before timestamps are bucketed.
- Sections without usable departure timestamps are excluded.
- Self-loops are excluded.
- Origin and destination must both match geocoded Dienststellen records; flows
  with unmatched stations are excluded.
- The operator codes are labelled as SBB, BLS, Thurbo, SOB and Zentralbahn;
  unknown codes are labelled `Other`.

`count` is the number of train sections represented by an aggregated row. It
must not be interpreted as passengers or as the occupancy value.

## Time and occupancy bucketing

`time` is the section departure timestamp truncated to the start of the hour.
The output also includes `service_date`, `weekday`, `day_type`,
`departure_hour` and `time_period`.

Part-of-day buckets are:

- `night`: before 06:00
- `morning_peak`: 06:00–08:59
- `daytime`: 09:00–15:59
- `evening_peak`: 16:00–18:59
- `evening`: 19:00–23:59

The original categorical forecasts are retained separately in
`first_class_occupancy` and `second_class_occupancy`:

- `manySeatsAvailable`
- `fewSeatsAvailable`
- `standingRoomOnly`
- unknown/missing

`max_occupancy_score` provides a convenient ordinal filter using the busier of
the two classes:

- `0`: unknown
- `1`: many seats available
- `2`: few seats available
- `3`: standing room only

This score is ordinal, not a continuous load factor, and should not be summed as
if it represented passengers.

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

Useful filters include `operator_name`, `first_class_occupancy`,
`second_class_occupancy`, `max_occupancy_score`, `weekday`, `day_type` and
`time_period`.

## Run and customise

```bash
./occupancy-forecast/prepare.sh
START_DATE=2026-08-17 DAYS=7 ./occupancy-forecast/prepare.sh
```

The ZIP and extracted JSON files are reused on reruns.

