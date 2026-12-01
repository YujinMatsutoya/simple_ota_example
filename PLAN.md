# Plan: Learn ESP32 OTA as a firmware QA engineer (light, interview-ready)

## Context
Interview prep for Wednesday 2026-12-02 (Fuse, firmware QA). Goal: learn the core OTA concepts hands-on from a QA point of view, and be able to talk about them. Keep it light. The firmware is the system under test (SUT). Work goes **section by section**; the user runs every command and writes the QA pieces, Claude does plumbing and reviews.

**What the interview cares about (keep):**
- Predict before you observe, in a few exploratory runs.
- A fixture that resets the board to a known state before every test.
- A stable log line as the test oracle.
- One good-image test plus a parametrised bad-image test.
- A short README: what each test proves, the failure logs seen, the gaps.

## Current state
- ✅ Board: ESP32, 8MB flash, `/dev/cu.usbserial-10`. ESP-IDF v6.1.
- ✅ Repo initialised, Espressif leftovers removed, `.gitignore`. No commits.
- ✅ Firmware written (not built): manifest guard in `main/simple_ota_example.c`, `PROJECT_VER` override, `FW_VERSION=` / `FW_PARTITION=` boot logs, `OTA_RESULT=ok|fail err=<name>|skipped|manifest_error`. Server `192.168.1.177:8070`.
- ⚠️ Scripts written, not run: `scripts/make_cert.sh`, `serve.py`, `build_images.sh`, `flash_v1.sh`, `idf_env.sh`.
- `PLAN.md` in repo is the old plan → replace with this one.

## Sections

### 0. Get ready for Part 1 (Claude, right after approval)
- Replace `PLAN.md` in the repo with this plan.
- Compile-check the firmware in a scratch build dir (placeholder Wi-Fi, current cert) so Part 1 walks through code that builds; fix any errors. Don't run the user-owned steps (`make_cert.sh`, `build_images.sh`, `flash_v1.sh`).
- Stop and hand over for Part 1.

### 1. SUT walkthrough (20–30 min)
Claude explains the contract; user answers a few check questions.
- Two slots (`ota_0`/`ota_1`) + `otadata`; download goes to the inactive slot; validation in `esp_ota_end`; boot switches only after validation; the old image stays.
- Inputs: `version.json`, image, cert, network. Outputs/oracles: `FW_VERSION=`, `FW_PARTITION=`, `OTA_RESULT=`. Reset: `flash_v1.sh` rewrites otadata → known state.

### 2. Bring-up
User creates `sdkconfig.defaults.local` (Wi-Fi), runs `make_cert.sh`, `build_images.sh`, `flash_v1.sh`. Home Wi-Fi: board must join a 2.4 GHz network; laptop IP must stay 192.168.1.177 (DHCP reservation recommended).
Done when `curl --cacert certs/server_cert.pem https://192.168.1.177:8070/version.json` works and the board shows `FW_VERSION=1.0.0 FW_PARTITION=ota_0`.

### 3. Exploratory (3 runs, predict first)
Write a one-line prediction, run, note the actual log line:
1. Happy path v1 → v2.
2. Server stopped → `manifest_error`, stays on v1.
3. Wrong certificate → TLS failure, stays on v1.

### 4. TEST_PLAN.md (one page, written together)
Table: case | precondition | stimulus | expected | oracle. Plus a 3-line out-of-scope list (power cut, rollback, signed images).

### 5. Automation
- Claude: `tests/board.py` (pyserial `Board`: DTR/RTS low on open, `reset()` RTS pulse, `wait_for(regex, timeout)` raising with captured log), `tests/ota_server.py` (start/stop `serve.py`, `publish(image, version)`), `requirements-test.txt`, `.venv`.
- User: `tests/conftest.py` (board, server, `flashed_v1` reset fixture), `tests/test_ota.py`:
  - `test_good_image_boots_new_version` → `OTA_RESULT=ok`, then `FW_VERSION=2.0.0`, `FW_PARTITION=ota_1`.
  - `test_bad_image_rejected[truncated, bitflip]` → `OTA_RESULT=fail`, after reset still `1.0.0` on `ota_0`.
- Claude reviews like a PR. Garbage / wrong-chip only if time is left.

### 6. README (half page)
How to run, what each test proves, failure log per bad image, gaps, next steps (mid-transfer kill, rollback test, more bad images).

## Verification
- `pytest tests -v` passes: 1 good + 2 bad.
- Changing an expected version (e.g. `3.0.0`) makes a test fail with the captured log.
