# Rail station boarding and alighting activity

## Project details for Flowmap City

**Title**

Boarding and alighting activity at Swiss rail stations

**Description**

Compare average daily boarding and alighting activity at Swiss rail stations
over time. Explore differences between weekday and non-weekday demand using the
[Ein- und Aussteigende dataset from
opentransportdata.swiss](https://data.opentransportdata.swiss/de/dataset/einundaus).

These are station totals, not origin–destination passenger journeys.

## Source datasets

- [Ein- und Aussteigende an
  Bahnhöfen](https://data.opentransportdata.swiss/de/dataset/einundaus): average
  daily, weekday and non-weekday boarding and alighting figures by rail station
  and year.
- [Dienststellen (v2)](https://data.opentransportdata.swiss/de/dataset/service-point-v2):
  station identifiers, names and WGS84 coordinates.

## Prepared outputs

- `data/output/locations.parquet`: stations represented in the source.
- `data/output/flows.parquet`: one station self-flow per available year.

The current prepared output contains 1,177 locations and 5,722 flow rows.

The current source contains 2018 and 2022–2025; the gap is present in the
published source rather than introduced by this pipeline.

## Flow construction and filtering decisions

- Records are joined exactly to Dienststellen by their seven-digit UIC number.
  No approximate name matching is used.
- Each station-year becomes a self-flow (`origin = dest`). This preserves the
  fact that the source measures station activity and does not contain origins
  or destinations.
- `count` is `DTV/TJM/TGM`: average daily boarding and alighting traffic.
- Average weekday and non-weekday figures are retained as
  `average_weekday_traffic` and `average_non_weekday_traffic`, instead of being
  emitted as extra flow rows that would be incorrectly summed together.
- `weekday_to_daily_ratio` is added for convenient comparison.
- Rows with zero or missing average daily traffic are excluded.
- Infrastructure manager, railway undertakings, canton and the multilingual
  source remarks are retained.

Transfers count once as an alighting and once as a boarding. The figures omit
passengers merely passing through a station and omit bus, tram, ship and other
non-rail services.

Self-flows are the least misleading Flowmap representation, but they do not
form inter-station lines. Use this project for station totals and location
comparison, not as an OD or through-traffic map.

## Time bucketing

The source has annual granularity. `time` is set to 1 January 00:00 of the
corresponding calendar year, and the original year is retained in `year`. It
must not be interpreted as the date on which the passengers travelled.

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

Useful filters include `year`, `infrastructure_manager`,
`railway_undertakings`, `source_canton` and `weekday_to_daily_ratio`.

## Run

```bash
./einundaus/prepare.sh
```

The XLSX download is reused on reruns. Delete
`einundaus/data/input/einundaus.xlsx` when you intentionally want to download a
new annual release.
