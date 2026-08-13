# Operated Public Transport Flows in Switzerland

## Project details for Flowmap City

**Title**

Operated public transport flows in Switzerland

**Description**

Explore public transport journeys operated across Switzerland on the latest
available day, including complete journey origin–destination flows and through
traffic between consecutive stops. Filter the movements by hour, mode,
operator, line, prediction status and delay. Source: Ist-Daten v2 from
opentransportdata.swiss:
https://data.opentransportdata.swiss/dataset/ist-daten-v2

The flows represent vehicle journeys, not passenger journeys. Some source times
are final forecasts rather than directly measured actual times, and journeys
without realtime information can be absent.

## Source datasets

- [Ist-Daten v2](https://data.opentransportdata.swiss/dataset/ist-daten-v2):
  one row per reported stop of an operated journey.
- [Dienststellen (v2)](https://data.opentransportdata.swiss/dataset/service-point-v2):
  identifiers, names and WGS84 coordinates used to locate stops.

The stable `permalink` endpoint selects the latest daily Ist-Daten CSV when the
input is first downloaded.

## Prepared outputs

- `data/output/locations.parquet`: referenced, geocoded service points.
- `data/output/flows.parquet`: aggregated operated movements.

The current prepared output represents the operating day 12 August 2026,
including after-midnight services through 02:00 on 13 August. It contains
23,286 locations and 1,394,677 flow rows.

## Flow construction

Rows are grouped into journeys using `BETRIEBSTAG` and `FAHRT_BEZEICHNER` and
ordered by their best available event timestamp. Two `flow_type` values are
created:

- `operated_journey_od`: first to last located stop of a journey.
- `operated_stop_segment`: every pair of consecutive located stops.

`count` is the number of vehicle journeys represented by an aggregated row. It
must not be interpreted as a passenger count.

## Location and filtering decisions

- SLOID is preferred for the location join. Numeric BPUIC values are normalised
  to their first seven digits and used as a fallback DiDok join.
- Rows that cannot be matched to a geocoded service point are excluded.
- Cancelled journeys (`FAELLT_AUS_TF`) are excluded.
- Rows without a valid operating day or usable timestamp are excluded.
- Consecutive self-loops and journeys with the same first and last location are
  excluded.
- Only locations used by the final flows are written to `locations.parquet`.

## Timestamp and delay decisions

The event timestamp uses this priority:

1. forecast/actual departure (`AB_PROGNOSE`),
2. scheduled departure (`ABFAHRTSZEIT`),
3. forecast/actual arrival (`AN_PROGNOSE`),
4. scheduled arrival (`ANKUNFTSZEIT`).

Forecast timestamps are accepted only when they fall within one day of the
operating day and within six hours of the corresponding scheduled time when
that time exists. This removes source sentinel values such as 1 January 1970.
Reported delays outside −120 to +360 minutes are treated as unknown outliers.

`time` is truncated to the start of the hour. Part-of-day buckets are:

- `night`: before 06:00
- `morning_peak`: 06:00–08:59
- `daytime`: 09:00–15:59
- `evening_peak`: 16:00–18:59
- `evening`: 19:00–23:59

Delay buckets are:

- `early`: less than −1 minute
- `on_time_0_2m`: −1 through +2 minutes
- `delay_3_5m`: more than 2 through 5 minutes
- `delay_6_15m`: more than 5 through 15 minutes
- `delay_over_15m`: more than 15 minutes
- `unknown`: no plausible comparison available

## Additional flow attributes

The table retains `service_date`, `weekday`, `day_type`, `departure_hour`,
`time_period`, operator ID/name/abbreviation, `transport_mode`, line ID/name,
`vehicle_type`, `prediction_status`, `delay_bucket`,
`average_delay_minutes` and `flow_type`.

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

Start with a `flow_type` filter so complete journey OD and segment through
traffic are not displayed together unintentionally.

## Run

```bash
./ist-daten-v2/prepare.sh
```

The latest downloaded daily CSV is reused on reruns. Delete
`data/input/ist-daten.csv` intentionally to fetch a newer day.

