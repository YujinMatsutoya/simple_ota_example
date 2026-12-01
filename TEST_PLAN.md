# OTA Test Plan

**Scope:** the firmware's OTA update path on ESP32 (`main/simple_ota_example.c`): manifest version check, HTTPS download into the inactive slot, image validation, and the boot switch.
**Setup:** ESP32 on `/dev/cu.usbserial-10`. HTTPS server `scripts/serve.py` on `192.168.1.177:8070` serving `images/` (`version.json` and firmware images). Oracles are log lines read from UART0.

**Common precondition (every test):** run `flash_v1.sh` (v1 in `ota_0`, fresh `otadata`), and the first boot must show `FW_VERSION=1.0.0` and `FW_PARTITION=ota_0`. The server is set up per test, and that per-test server state is the only thing that differs between cases.
**Oracle order:** the `OTA_RESULT=` line, then **a reset**, then the boot lines. The boot lines on the first boot are printed before the OTA attempt, so they prove only the precondition. Only the second boot proves the outcome.

| ID | Case | Precondition (server) | Stimulus | Expected | Oracle |
|---|---|---|---|---|---|
| T1 | Good image updates | Real cert; manifest `2.0.0` → `fw_v2.bin` | Reset board | Downloads to `ota_1`, validates, switches `otadata`, reboots into v2. v1 stays in `ota_0` | `OTA_RESULT=ok` → (auto reboot) `FW_VERSION=2.0.0`, `FW_PARTITION=ota_1` |
| T2 | Already up to date | Real cert; manifest `1.0.0` | Reset board | No download: no `Writing to <ota_1>` line; server logs only `GET /version.json` | `OTA_RESULT=skipped` → reset → `FW_VERSION=1.0.0`, `FW_PARTITION=ota_0` |
| T3 | Untrusted server cert | Server uses a decoy cert (same CN/SAN, different key) | Reset board | TLS handshake rejected by the device; manifest never read; nothing written | `OTA_RESULT=manifest_error` plus detail `mbedtls_ssl_handshake returned -0x2700` → reset → `1.0.0` / `ota_0` |
| T4 | Server unreachable | Server stopped | Reset board | Connection rejected immediately (~100 ms, not a timeout); nothing written | `OTA_RESULT=manifest_error` plus detail `Connection reset by peer` → reset → `1.0.0` / `ota_0` |
| T5 | Corrupt image (bit flip) | Real cert; manifest `2.0.0` → copy of v2 with one byte flipped mid-image | Reset board | Download completes, SHA-256 check in `esp_ota_end` fails, `otadata` not switched, no reboot (board idles) | `OTA_RESULT=fail err=ESP_ERR_OTA_VALIDATE_FAILED`* → reset → `1.0.0` / `ota_0` |
| T6 | Truncated image | Real cert; manifest `2.0.0` → v2 cut to half its size | Reset board | Download "completes" (server sends the short length), validation fails, `otadata` not switched | `OTA_RESULT=fail err=ESP_ERR_OTA_VALIDATE_FAILED`* → reset → `1.0.0` / `ota_0` |
| T7 | Malformed manifest version (**known issue**) | Real cert; manifest `"2.0"` | Reset board | Should be rejected as invalid. **Actual:** treated as "not newer" and skipped silently | Expected `OTA_RESULT=manifest_error`; actual `OTA_RESULT=skipped`. Not automated |

\* Predicted error code; confirm in Part 5. T1, T5 and T6 are automated in `tests/test_ota.py` (T5 and T6 as one test with two parameters). T2–T4 were verified by hand in the exploratory runs.

**Timeouts:** measured reset → `OTA_RESULT=ok` ≈ 32 s, including one Wi-Fi retry; tests allow 120 s.

## Out of scope
- **Power loss mid-update:** needs controllable power to the board. The two-slot design should protect against it, but this plan doesn't test that.
- **Rollback / self-test of new firmware:** app rollback isn't enabled (`CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE`), so a v2 that boots but is broken is never reverted.
- **Signed images / secure boot:** TLS and SHA-256 cover transport and integrity only. Authenticity (who built the image) is out of scope.

## Known gaps found
- `manifest_error` covers several causes (T3 and T4 log the same oracle). Proposal: `OTA_RESULT=manifest_error reason=<connect|tls|parse>`.
- No retry: a server that is unreachable at boot means no update until the next reboot.
- A Wi-Fi join failure aborts in `example_connect()`, causing a reboot loop with no `OTA_RESULT` line.
