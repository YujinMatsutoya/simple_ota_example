# ESP32 OTA: a firmware QA exercise

A hands-on look at over-the-air (OTA) updates on an ESP32, from a test engineer's point of view. Based on ESP-IDF's `simple_ota_example`, with a version guard and stable log lines added so the update can be tested.

## How it works
- **Two app slots** (`ota_0`, `ota_1`) plus `otadata`, which tells the bootloader which slot to boot. The update downloads into the inactive slot and is checked (SHA-256) in `esp_ota_end`. `otadata` switches only after that check passes, so a failed update leaves the old firmware booting.
- **Version guard:** on boot the device fetches `version.json` (`{"version", "url"}`) over HTTPS. It updates only if the server's version is numerically newer than its own (`PROJECT_VER`).
- **Oracles:** tests match exact log lines on the serial console:
  `FW_VERSION=<x.y.z>`, `FW_PARTITION=<ota_0|ota_1>`, `OTA_RESULT=ok | fail err=<name> | skipped | manifest_error`

## Run it
```sh
cp sdkconfig.defaults.local.example sdkconfig.defaults.local   # add 2.4 GHz Wi-Fi credentials
OTA_HOST_IP=<laptop-ip> ./scripts/make_cert.sh                 # self-signed cert, pinned into the firmware
./scripts/build_images.sh                                      # builds v1.0.0 and v2.0.0
./scripts/flash_v1.sh                                          # reset to known state: v1 in ota_0
python3 scripts/serve.py                                       # HTTPS server for images/ on :8070
```
`images/version.json` controls what the device sees. Update the server URLs in `sdkconfig.defaults` if your laptop IP differs.

## What was tested
See [TEST_PLAN.md](TEST_PLAN.md) for all cases. Exploratory results (every run started from `flash_v1.sh`):

| Case | Result | Key log line |
|---|---|---|
| Good image v1 → v2 | ✅ `OTA_RESULT=ok`, reboots into `2.0.0` on `ota_1` | `Writing to <ota_1> partition at offset 0x1d0000` |
| Server stopped | ✅ `manifest_error`, stays on v1 | `esp-tls: delayed connect error: Connection reset by peer` |
| Wrong server cert | ✅ `manifest_error`, stays on v1 | `mbedtls_ssl_handshake returned -0x2700` (cert verify failed) |

Timing: reset → `OTA_RESULT=ok` ≈ 32 s, of which ≈ 16 s is the download of the 906 KB image.

## Findings
- **`manifest_error` hides the cause.** "Server down" and "untrusted cert" log the same oracle; only the detail line tells them apart. Proposal: `OTA_RESULT=manifest_error reason=<connect|tls|parse>`.
- **A malformed version (`"2.0"`) is skipped silently.** It logs `skipped` when it should log `manifest_error`.
- **No retry.** If the server is unreachable at boot, the device doesn't update until the next reboot.
- **A Wi-Fi failure causes a reboot loop** (`ESP_ERROR_CHECK(example_connect())`) and no `OTA_RESULT` line is ever logged.

## Next steps
- Automate T1 (good image) and T5/T6 (bit-flipped and truncated images) with pytest and pyserial. Each test resets with `flash_v1.sh`, then resets again afterwards to confirm the board still boots `1.0.0` / `ota_0`.
- Kill the server mid-download; cut power mid-write.
- Enable app rollback and test a v2 that boots but fails its self-test.
- Signed images (authenticity), on top of TLS (transport) and SHA-256 (integrity).
