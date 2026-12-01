#!/usr/bin/env bash
# Build firmware v1 (build_v1/) and v2 (build_v2/), and copy v2 to images/fw_v2.bin.
# Each build gets its own sdkconfig, regenerated from sdkconfig.defaults + sdkconfig.defaults.local.
cd "$(dirname "$0")/.."
source scripts/idf_env.sh
set -euo pipefail

CREDS_FILE="${CREDS_FILE:-sdkconfig.defaults.local}"
if [ ! -f "$CREDS_FILE" ]; then
    echo "Missing $CREDS_FILE. Copy sdkconfig.defaults.local.example and set your Wi-Fi SSID/password." >&2
    exit 1
fi
if grep -q "CN=ESP" <(openssl x509 -in server_certs/ca_cert.pem -noout -subject); then
    echo "server_certs/ca_cert.pem is still Espressif's placeholder. Run scripts/make_cert.sh first." >&2
    exit 1
fi

DEFAULTS="$PWD/sdkconfig.defaults;$PWD/$CREDS_FILE"
for version in 1.0.0 2.0.0; do
    build_dir="build_v${version%%.*}"
    rm -f "$build_dir/sdkconfig"   # always regenerate from the defaults files
    idf.py -B "$build_dir" \
        -D SDKCONFIG="$PWD/$build_dir/sdkconfig" \
        -D SDKCONFIG_DEFAULTS="$DEFAULTS" \
        -D PROJECT_VER="$version" \
        build
done

mkdir -p images
cp build_v2/simple_ota.bin images/fw_v2.bin
echo "Built build_v1 (1.0.0) and build_v2 (2.0.0); copied images/fw_v2.bin."
