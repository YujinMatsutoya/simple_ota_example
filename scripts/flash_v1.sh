#!/usr/bin/env bash
# Flash firmware v1 with esptool. Writes ota_data_initial.bin, so the board boots ota_0 (v1).
cd "$(dirname "$0")/.."
source scripts/idf_env.sh
set -euo pipefail

PORT="${1:-${ESPPORT:-/dev/cu.usbserial-10}}"
cd build_v1
python -m esptool --chip esp32 -p "$PORT" -b 460800 \
    --before default-reset --after hard-reset write-flash @flash_args
