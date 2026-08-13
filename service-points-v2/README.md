# Swiss Public Transport Service Points

Supporting location reference for the Flowmap City projects in this repository.
This folder does not produce `flows.parquet` and is not intended to be uploaded
as a standalone flow project.

## Source dataset

[Dienststellen (v2)](https://data.opentransportdata.swiss/dataset/service-point-v2)
is the current atlas export of public-transport service points, stops and
operating points relevant to Switzerland. It includes official identifiers,
names, classifications, organisations and geographic coordinates.

## Prepared output

`data/output/locations.parquet` contains one row per distinct, geocoded service
point. The current prepared file contains 57,818 locations.

### Selected columns

| Output column | Source/derivation | Purpose |
| --- | --- | --- |
| `id` | `number` | Seven-digit DiDok/BPUIC identifier used by flows |
| `name` | `designationOfficial` | Official display name |
| `lat` | `wgs84North` | WGS84 latitude |
| `lon` | `wgs84East` | WGS84 longitude |
| `sloid` | `sloid` | Swiss Location ID for joining newer feeds |
| `abbreviation` | `abbreviation` | Operational abbreviation |
| `canton` | `cantonAbbreviation` | Canton filter/context |
| `municipality` | `municipalityName` | Municipality filter/context |
| `means_of_transport` | `meansOfTransport` | Supported modes |
| `operator` | `businessOrganisationAbbreviationDe` | Responsible organisation |
| `is_stop` | `stopPoint` | Whether the point is a passenger stop |
| `is_operating_point` | `operatingPoint` | Whether it is an operating point |

## Preparation decisions

- Only records with a non-empty DiDok/BPUIC `number` are retained.
- Only valid numeric WGS84 coordinates are retained.
- Decimal commas are normalised before coordinates are cast to numbers.
- The output is deduplicated and compressed as Zstandard Parquet.
- `ist-daten-v2` and `occupancy-forecast` join this table by SLOID or by the
  first seven digits of BPUIC, then keep only locations referenced by flows.

## Run

```bash
./service-points-v2/prepare.sh
```

The source CSV is downloaded only when `data/input/service-points.csv` is not
already present and non-empty.

