# Train traffic on the Swiss rail network, 2021–2025

## Project details for Flowmap City

**Title**

Passenger and freight train traffic on the Swiss rail network, 2021–2025

**Description**

Explore annual passenger- and freight-train volumes in both directions on
Swiss railway infrastructure sections. Compare routes, infrastructure managers
and years using the [Zugzahlen dataset from
opentransportdata.swiss](https://data.opentransportdata.swiss/de/dataset/zugzahlen).

Flow width represents the annual number of trains, not passengers.

## Source datasets

- [Anzahl Züge auf den Abschnitten des
  Eisenbahnstreckennetzes](https://data.opentransportdata.swiss/de/dataset/zugzahlen):
  annual directional train counts and operational metrics by rail section.
- [Dienststellen (v2)](https://data.opentransportdata.swiss/de/dataset/service-point-v2):
  operating-point identifiers, names and WGS84 coordinates.

## Prepared outputs

- `data/output/locations.parquet`: operating points referenced by the flows.
- `data/output/flows.parquet`: one row per source section, direction, traffic
  type and year.

The current prepared output contains 1,454 locations and 30,328 flow rows.

The source currently covers 2021–2025. It includes infrastructure operated by
BLS, DB, the Swiss port railways, SBB, SOB, STB and parts of TRAVYS; it is not a
complete representation of every Swiss railway infrastructure manager.

## Flow construction and filtering decisions

- `In_Richtung=true` is mapped from `BP_Von_Abschnitt` to
  `BP_Bis_Abschnitt`; `false` reverses origin and destination.
- Operating points are joined exactly by their official abbreviations. No
  approximate name matching is used.
- Rows with zero or missing train counts are excluded.
- Passenger and freight trains remain separate through `traffic_type`.
- Source rows are not aggregated. This preserves the source's route, section,
  direction and infrastructure attributes.
- `count` is `Anzahl_Zuege`, the annual number of trains on the section in the
  specified direction.
- `gross_tonnes`, `track_km` and `traction_energy_kwh` are retained. The three
  derived per-train values are convenient comparison attributes; the section
  length is approximate because it is calculated as track-km divided by trains.
- Negative traction energy values are retained: on descending sections,
  regenerative braking can return more power than the trains consume in that
  direction.

## Time bucketing

The source has annual granularity. `time` is set to 1 January 00:00 of the
corresponding calendar year, and the original year is retained in `year`. It
must not be interpreted as an actual departure timestamp.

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

Useful filters include `year`, `traffic_type`, `infrastructure_manager`,
`route_type`, `route_number`, `route_name` and `direction`.

## Run

```bash
./zugzahlen/prepare.sh
```

The XLSX download is reused on reruns. Delete
`zugzahlen/data/input/zugzahlen.xlsx` when you intentionally want to download a
new annual release.
