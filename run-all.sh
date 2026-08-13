#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

"$ROOT_DIR/service-points-v2/prepare.sh"
"$ROOT_DIR/gtfs-scheduled-service/prepare.sh"
"$ROOT_DIR/ist-daten-v2/prepare.sh"
"$ROOT_DIR/occupancy-forecast/prepare.sh"

echo "All datasets prepared."

