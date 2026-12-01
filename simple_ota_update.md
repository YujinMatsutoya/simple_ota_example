
Detailed steps
0. Check the board (10 min)
* Run esptool.py flash_id and confirm at least 4MB of flash.
* Check that your laptop and the board can share a network. A phone hotspot can change IPs, so a router with a DHCP reservation for your laptop is easier.
1. Create the project (20 min)
* Copy examples/system/ota/simple_ota_example into a new git repo, and record your ESP-IDF version in the README.
* Run idf.py set-target esp32, then idf.py menuconfig.
* Under Example Connection Configuration, set the Wi-Fi SSID and password.
* Under Partition Table, choose the two-OTA option.
* Under Example Configuration, set Firmware Upgrade URL to https://<laptop-ip>:8070/fw_v2.bin.
2. Fix the boot behaviour (30-45 min)
* Open app_main and find out when the OTA task starts.
* If it runs on every boot, add a guard so it only runs when needed. The simplest options are a version comparison (see how native_ota_example does it) or a Kconfig flag.
* Set the app version with PROJECT_VER in CMakeLists.txt, or a version.txt file in the project root.
* Add a stable log line at boot, for example FW_VERSION=<version>, using esp_app_get_description()->version. Your test will match on this string.
3. Set up the HTTPS server and certificate (30 min)
* From the build directory, run openssl req -x509 -newkey rsa:2048 -keyout ca_key.pem -out ca_cert.pem -days 365 -nodes.
* When it prompts for Common Name, enter your laptop's IP. The README says the CN must match the host in the URL.
* Copy ca_cert.pem into the example's server_certs/ folder. It's embedded in the firmware, so do this before building v1.
* Serve files with python pytest_simple_ota.py <bin_dir> 8070 (the example's script), or openssl s_server -WWW -key ca_key.pem -cert ca_cert.pem -port 8070.
* The openssl server doesn't support partial downloads, and Windows builds can corrupt binaries, so prefer the Python server.
* Fallback if TLS fights you: serve plain HTTP with python -m http.server 8070, enable CONFIG_ESP_HTTPS_OTA_ALLOW_HTTP (under Component config → ESP HTTPS OTA), and use an http:// URL. Treat that as a test-only shortcut.
4. Build two images (20 min)
* Build with version 1.0.0 and keep it as build_v1/ (use idf.py -B build_v1 build).
* Change the version to 2.0.0, then build to build_v2/ and copy build_v2/<project>.bin to images/fw_v2.bin.
* Flash v1 with idf.py -B build_v1 -p PORT flash. The README says this restores ota_data to its initial state, so every reflash gives you a clean start.
5. Run it by hand first (30-60 min, the likely time sink)
* Serve images/ on port 8070 and watch idf.py monitor.
* Expected: Wi-Fi connects, the image downloads, the board reboots, and FW_VERSION=2.0.0 appears.
* If it fails, work through the README's troubleshooting list: ping the board, check the firewall for port 8070, run curl -v https://<ip>:8070/fw_v2.bin, and check the CN.
* Error 0x104 from ota_begin means the flash is too small for the partition table. Fix the table, then run idf.py erase-flash.
6. Build the pytest helpers (1-2 hours)
* Serial helper: open the port with pyserial, a reset() that pulses RTS (on most dev boards RTS drives EN), and a wait_for(pattern, timeout) that reads lines, logs everything, and raises with the captured log on timeout.
* Server fixture: start the HTTPS server in a thread or subprocess pointed at a temp directory, and stop it afterwards.
* Flash fixture: run idf.py -B build_v1 -p PORT flash before each test and wait for FW_VERSION=1.0.0.
* Write test_good_image_boots_new_version: copy fw_v2.bin into the served directory, reset, wait for FW_VERSION=2.0.0 with a generous timeout (a minute or two).
* For a stronger assertion, check which slot is running. Espressif's otatool.py has a Python API that can read otadata, though I haven't tried it here.
7. Add the bad-image cases (1-2 hours)
* Generate three bad files from fw_v2.bin: truncated (cut the last N bytes), bit-flipped (flip one byte in the middle), and wrong-chip or garbage (random bytes).
* Parametrise one test over them: serve the bad file, reset, wait for the update to fail, and assert the device still reports 1.0.0.
* Expect the truncated file to fail at download or validation, and the bit-flip to fail at esp_ota_end()(ESP_ERR_OTA_VALIDATE_FAILED). Note what each actually logs, since you'll be asked what the failures looked like.
8. Write the README (30 min)
* Include how to run it, what each test proves, what is not covered (power cut, rollback), and what you'd do next.
9. Only if time remains
* Mid-transfer kill: stop the server mid-download and assert the device recovers.
* Rollback test: enable CONFIG_BOOTLOADER_APP_ROLLBACK_ENABLE, build a v3 that never calls esp_ota_mark_app_valid_cancel_rollback(), and assert the next reset returns to the previous version.

## Questions

### Q1. Slots and otadata
A freshly flashed board runs v1, updates to v2, then updates to v3. Which slot is it running from at each step, and what's in each slot?

- **My answer:** (1) ota_0; ota_0 = v1, ota_1 = v2. (2) ota_1; ota_0 = v1, ota_1 = v2. (3) ota_0; ota_0 = v3, ota_1 = v2.
- **Correct:**

  | Step | Running | ota_0 | ota_1 |
  |---|---|---|---|
  | After flashing v1 | ota_0 | v1 | empty (or stale from an earlier run) |
  | After update to v2 | ota_1 | v1 | v2 |
  | After update to v3 | ota_0 | v3 | v2 |
- **Takeaways:**
  - A new image always goes to the inactive slot.
  - otadata decides which slot boots; it's written only after validation (the commit).
  - Flashing v1 resets otadata but doesn't erase ota_1. The known state is "v1 in ota_0 + otadata reset", not a blank flash.

### Q2. Where do bad images fail?
Where do (a) a truncated image and (b) a bit-flipped image fail, and what does the board show after a reset?

- **My answer:** Both fail at step 4, full-image validation. otadata isn't set, so the board stays on v1 in ota_0.
- **Correct:** Yes.
- **Takeaways:**
  - Download stages and their failures:
    1. TLS handshake: wrong certificate.
    2. Header check: wrong magic byte or chip ID.
    3. Write the inactive slot.
    4. `esp_ota_end()` validation: truncated or bit-flipped image (SHA-256 mismatch).
    5. Commit otadata.
  - Both bad images likely report the same `ESP_ERR_OTA_VALIDATE_FAILED`. The log lines just before it show what actually failed, so record them as evidence.

### Q3. Version guard
The board runs 1.0.0. Predict `OTA_RESULT=` for each manifest version.

| Manifest | My answer | Correct | Why |
|---|---|---|---|
| `"1.0.0"` | skipped | skipped | Equal, so not newer. |
| `"0.9.0"` | skipped | skipped | Downgrades are blocked. Write this down as a requirement. |
| `"1.10.0"` | ok | ok, if the image is valid | Compared numerically, 10 > 0. The guard only decides whether to try. |
| `"2.0"` | skipped | skipped (the trap) | Not three parts, so `is_newer()` returns false. The log says "not needed", which is misleading. **Finding:** should report `manifest_error`. |
| Server stopped | fail | **manifest_error** | The manifest fetch fails before any download. `fail` means a download was attempted and rejected. |

- **Takeaway:** separate result codes tell you which layer broke: the server/network or the image.

### Q4. Oracles for the good-image test
Which log lines prove v1 → v2, in what order? Why isn't `FW_VERSION=2.0.0` enough?

- **My answer:** `FW_VERSION=2.0.0`, `FW_PARTITION=ota_1`, `OTA_RESULT=ok`. FW_VERSION alone doesn't show that the manifest was read or that otadata was set.
- **Correct order:**
  1. `FW_VERSION=1.0.0` + `FW_PARTITION=ota_0` (precondition)
  2. `OTA_RESULT=ok`, printed by v1 before the reboot
  3. `FW_VERSION=2.0.0`
  4. `FW_PARTITION=ota_1`
- **Takeaways:**
  - Oracles match exactly: `FW_VERSION`, not `FW_Version`; `OTA_RESULT=ok`, not `OTA_Result = ok`.
  - FW_PARTITION proves otadata was set.
  - The main risk of FW_VERSION alone is a **false pass**: if the board was already on v2 from an earlier run, it prints 2.0.0 with no update. Requiring `ok` followed by the slot change proves the update happened during this test.

### Q5. State leaking between tests
Test 1 (good image) has finished, and the server still serves 2.0.0 with a good image. Test 2's reset fixture flashes v1, and the board boots before test 2 publishes its bad image. What happens, and how do you prevent it?

- **My answer:** Test 2's board grabs the good image. The server needs setup and teardown for each test.
- **Correct:** Yes. The precondition (`FW_VERSION=1.0.0`) passes, then the board quietly updates to v2, so test 2 checks the wrong state.
- **Fix:**
  - Use a per-test server fixture with an empty temporary folder, so the board logs `OTA_RESULT=manifest_error` and stays idle.
  - Make the precondition wait for `FW_VERSION=1.0.0`, `FW_PARTITION=ota_0` and `OTA_RESULT=manifest_error`.

### Clarifications
- **Where are the server and version.json?**
  - The server is `scripts/serve.py`, running on the laptop at `192.168.1.177:8070`. It serves a folder: `images/` by hand, or a temporary folder per test.
  - `version.json` isn't committed, because it's test data. You write it by hand in Part 3; the test fixture's `publish(image, version)` writes it in Part 5.
  - The server is part of the test fixture, not the product.
- **What tests?**
  - The pytest tests from Part 5: `test_good_image_boots_new_version`, `test_bad_image_rejected[truncated]` and `test_bad_image_rejected[bitflip]`.
  - Each test: reset fixture (flash v1, check the precondition) → publish → reset the board → wait for the oracles.

### Interview takeaways
1. Two slots plus otadata: the update writes to the inactive slot, and the boot switch is one commit after validation.
2. Bad images fail at different stages (TLS, header, full validation). otadata is never touched, so the old version keeps running.
3. The guard decides whether to try; a malformed version is silently skipped (a finding).
4. Oracles are exact `KEY=value` lines. Check the sequence to avoid false passes.
5. Reset to a known state, verify the precondition, and isolate server state per test.


NOTES

That's Part 1 done. Five takeaways you could say in an interview:

Two slots plus otadata. The update writes to the inactive slot, and the boot switch is a single commit after validation.
Bad images fail at different stages: the TLS handshake, the header (magic byte and chip ID), or full validation (the SHA-256 hash). A failure never touches otadata, so the board keeps running the old version.
The guard decides whether to try. A malformed version is silently skipped, which is a finding I'd report.
Oracles are exact KEY=value lines. Check the sequence (ok, then a new version on a new slot) to avoid false passes.
Reset to a known state, verify the precondition, and isolate server state per test.

## Oracles

The firmware prints fixed `KEY=value` lines. Tests match them exactly (case and spacing included).

| Log line | Printed when | Proves |
|---|---|---|
| `FW_VERSION=x.y.z` | start of every boot | which firmware is running |
| `FW_PARTITION=ota_0` / `ota_1` | start of every boot | which slot the bootloader chose (proves otadata) |
| `OTA_RESULT=ok` | after validation + otadata commit, just before reboot | the image was accepted |
| `OTA_RESULT=fail err=<name>` | download or validation failed | the image was rejected, and why |
| `OTA_RESULT=skipped` | manifest version isn't newer (or isn't `x.y.z`) | the guard stopped it |
| `OTA_RESULT=manifest_error` | `version.json` couldn't be fetched or parsed | server/network side broke |

Order within a boot: `FW_VERSION` → `FW_PARTITION` → (Wi-Fi connects) → `OTA_RESULT`. Exactly one `OTA_RESULT` per boot, **except** when Wi-Fi fails: `example_connect()` aborts and the board reboot-loops with no `OTA_RESULT` (known gap).

### Expected sequences

| Scenario | Sequence |
|---|---|
| Happy path (server: 2.0.0 + good image) | `FW_VERSION=1.0.0`, `FW_PARTITION=ota_0`, `OTA_RESULT=ok` → reboot → `FW_VERSION=2.0.0`, `FW_PARTITION=ota_1`, `OTA_RESULT=skipped` |
| Same or older version | `FW_VERSION=1.0.0`, `FW_PARTITION=ota_0`, `OTA_RESULT=skipped` |
| Server down / no version.json | `FW_VERSION=1.0.0`, `FW_PARTITION=ota_0`, `OTA_RESULT=manifest_error` |
| Bad image (truncated, bit-flip) | `FW_VERSION=1.0.0`, `FW_PARTITION=ota_0`, `OTA_RESULT=fail err=...` → after reset still `1.0.0` on `ota_0` |
| Wrong certificate | TLS error lines, then `OTA_RESULT=manifest_error` (the manifest fetch is the first HTTPS request) |

### Evidence, not oracles
- **Detail lines above `OTA_RESULT`** say *why* (e.g. `Connection reset by peer`, hash mismatch). Record them for the report.
- **Server log** (`GET /version.json 200`, `GET /fw_v2.bin 200`) proves what was *requested*, not the outcome.
- **Timestamps** in the board log give real durations, used to set test timeouts.
