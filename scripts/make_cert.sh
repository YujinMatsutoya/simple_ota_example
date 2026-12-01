#!/usr/bin/env bash
# Generate a self-signed certificate for the laptop's OTA server and install it as the
# certificate the firmware trusts (server_certs/ca_cert.pem, embedded at build time).
# Rebuild both images after running this.
set -euo pipefail
cd "$(dirname "$0")/.."

OTA_HOST_IP="${OTA_HOST_IP:-192.168.1.177}"

mkdir -p certs
openssl req -x509 -newkey rsa:2048 -nodes -days 365 \
    -keyout certs/server_key.pem -out certs/server_cert.pem \
    -subj "/CN=${OTA_HOST_IP}" \
    -addext "subjectAltName=IP:${OTA_HOST_IP}"
cp certs/server_cert.pem server_certs/ca_cert.pem

echo "Certificate for ${OTA_HOST_IP} written to certs/ and copied to server_certs/ca_cert.pem."
echo "Rebuild the firmware (scripts/build_images.sh) so it embeds the new certificate."
