
## Round: servo on ESP32, blink on WS2812, SBC MCP3008 boards

- `servo`, `esc_servo`: ESP32Servo 6.0.0 installed. Both blocks pick `ESP32Servo.h` on `ARDUINO_ARCH_ESP32` and `Servo.h` otherwise. Compiled on all ESP32 variants (C3/C6/H2 after retry; C3 had one transient `ld` kill), AVR, RP2040, ESP8266, Nucleo F401RE, Nano 33 IoT.
- `blink`: loop calls `rgbLedWrite` when the pin equals `PIN_RGB_LED` (S3, C3, C6, H2), `digitalWrite` otherwise. Compiled on all boards in the matrix.
- `rpi4_mcp3008`, `rpi5_mcp3008`: copied from `sbc_staging/` into `boards/` (17 boards total). Staging only, not hardware-tested.
- Verification: `dart analyze lib bin` clean; `dart test` 375/375; `phase5_python_test.dart` 7/7; `phase5_python_batch10_test.dart` 8/8; `tool_status_matrix.py` regenerated; `sync_assets.sh` 77 blocks, 17 boards.
- Open: ESP32 `analog_in` and `lm35` still invalid; `tft_text` on Nucleo F401RE still invalid (`wiring_private.h`). SBC Python block scope (full set vs. first subset) still awaiting the user.

## Round: all blocks on Raspberry Pi (Python)

- Survey: all 76 blocks have a Python template. Blocks with an empty `boards` list run on every board, including the Pi packages.
- New sweep `test/phase5_python_all_blocks_test.dart`: every block with a Python template, on rpi4, rpi5, rpi4_mcp3008, rpi5_mcp3008, placed alone with defaults. Checks: validation, no placeholders, `py_compile`. Plus 8 explicit-pin cases (pwm and dc_motor on BCM 18/23; ldr and ntc on the MCP3008 variants).
- Result: all sweep cases pass. 12 pairs are rejected by the validator on default pins, which is intended: `pwm`/`dc_motor` default pins are not hardware PWM on a Pi, and `ldr`/`ntc` need an ADC the bare Pi does not have.
- Fix: `goertzel` default `sample_time` changed 0.01 → 0.002 s. With 0.01 s the default 50 Hz target sat exactly at Nyquist and was rejected on every board. Explicit-parameter tests unaffected.
- `rpi4.json` and `rpi5.json` copied from `sbc_staging/` into `boards/` (blocks already referenced `rpi4`/`rpi5`, which had no board file). `boards/` now has 19 packages; sync reports 19 boards.
- Verification: `dart test` 683/683; `dart analyze lib bin` clean; app `flutter test` 22/22 (run with `XDG_CONFIG_HOME=/tmp/xdgcfg` because `/home/user/.config` is a file, not a directory); `tool_status_matrix.py` regenerated.
- Not hardware-tested.

## Round: ESP32 support for analog_in and lm35

- `analog_in`, `lm35`: ESP32 variants (DevKit V1, S2, S3, C3, C6, H2) added to the board lists. The ESP32 core has no `analogReference()`, so both setups use `analogReadResolution(12)` on `ARDUINO_ARCH_ESP32` and keep `analogReference` otherwise.
- `lm35` loop on ESP32: divides by 4095 and uses 3.3 V full scale. The reference option has no effect on ESP32. ESP32 ADC is nonlinear above about 2.5 V, so readings are approximate. Not hardware-tested.
- Compile check (compile only): both blocks compile on all six ESP32 variants, Arduino UNO, and Nucleo F401RE.
- `dart test` 683/683. `dart analyze lib bin` clean. Status matrix regenerated; assets synced.

## Check: Persian documentation (spec "completeness" criterion)

- All 76 blocks: Persian and English name, description, parameter labels, and full guide (purpose, inputs, outputs, params, formula, wiring, example, errors) present and non-empty.
- Boards: `memory_note_*` is optional. Only the Raspberry Pi packages have it. The app does not read it, so the 15 other boards are unchanged.

## Report: status table (Persian)

- `STATUS_REPORT_FA.md` added: per-board and per-block status. Columns: compile counts, test-name coverage, hardware (not tested for all).
- Simulator value check added to `STATUS_REPORT_FA.md`: 67 of 76 blocks have a value assertion (`valueOf`/`closeTo`). The 9 output-device blocks (blink, buzzer, lcd_num, neopixel, oled_text, relay, servo, seven_seg, tft_text) are covered by code-generation tests. Heuristic, not a coverage tool run.

## Attempt: line coverage (not completed)

- `dart test --coverage` hung in this sandbox. Even `test/engine_test.dart` alone ran past 7 minutes at ~0% CPU, and the first full run stopped after 19 tests. Killed. No coverage output was kept (`coverage/` removed).
- Static check: `lib/src/simulator.dart` has 32 `case` labels. Block `sim.type` values (9 families) all have a case. Operation-level labels map to blocks only partly (the `op` key is not used consistently), so the per-block answer stays the heuristic in `STATUS_REPORT_FA.md`.
- Sandbox note: memory was nearly exhausted during this attempt (orphan `python3 -I -` processes, ~150 MB each).

## Result: line coverage (completed)

- Coverage works when run as a background process with enough memory. Earlier hang was from memory pressure.
- Full suite with coverage: 691 tests passed. Library line coverage 2148/2208 = 97.3%. Simulator 98.8%, all 32 `case` labels reached.
- New test: `test/model_coverage_test.dart` (language labels and fallback, data-type mapping, block JSON round trip). `model.dart` coverage 57.7% → 100%.
- `dart analyze lib bin test/model_coverage_test.dart`: no issues.
- Coverage output: `coverage/lcov.info` (raw data in `coverage/raw`).

## App output status

- Web build (release) rebuilt from current `app/` and copied to `deliverables/app_web/` (persistent; `app/build/` is excluded from snapshots). Built with `--no-wasm-dry-run` because the default dry run stalled memory on this 2 GB sandbox.
- Android (APK): not built. The `app/` project has no `android/` platform folder yet; the Android SDK is not installed; free disk is about 2 GB, and the sandbox memory is too small for Gradle. Spec says the first version targets Android.

## Android APK: attempt result (not produced)

- Added `app/android/` (Flutter scaffold, applicationId `com.microblock.microblock_app`). `pubspec.yaml` and `lib/` unchanged. `analysis_options.yaml` gained android/web exclusions (Flutter's change).
- Android SDK installed in `~/Android/Sdk` (platform-36, build-tools 36.0.0, platform-tools; about 430 MB).
- `flutter build apk --release` ran Gradle 9.5 but was killed by the kernel for memory (exit 137). The sandbox has about 2 GB RAM and 2.4 GB free disk after cleanup. Gradle needs more of both.
- Cleanup: removed `~/.arduino15/staging` (download cache, 544 MB), `dart-sdk.zip`, `app/build`, `coverage/`, and `~/.gradle` (1.2 GB regenerable cache).
- To build: on a machine with at least 8 GB RAM and 6 GB free disk, run `flutter build apk --release` in `app/` with `ANDROID_HOME` set. Release is currently signed with the debug key; a real release needs a keystore.

## Multi-board links (added)
- Blocks: `link_value_tx`, `link_value_rx`, `link_cmd_tx`, `link_cmd_rx` (C++ only). Params: `channel`, `transport` (uart|i2c), `address` (I2C), `period_ms` (tx).
- Engine: `lib/src/multiboard.dart` (`BoardSlot`, `validateMulti`, `generateMultiCode`, `MultiSimulator`). Board bus pins are set once per board (`uart_rx/uart_tx`, `i2c_sda/i2c_scl`) and are required on ESP32 and RP2040.
- Validation: one sender and at least one receiver per channel, on different boards; same mode and transport on both ends; one I2C role per board; bus must exist on both boards.
- Output: one sketch per board with a generated link runtime. `tools/multiboard_demo.dart` builds the ESP32 + UNO demo.
- Tests: `test/multiboard_test.dart` (7 tests). Full suite: 698 passed. Block count is now 80.
- Not covered yet: Python/SBC link code, I2C runtime compile check on real cores, command-mode compile check, Flutter UI for multi-board.

## Multi-board: UART refusal and I2C demo (update)
- UART links are refused on AVR (UNO/Nano/Mega), ESP8266 (NodeMCU), and ESP32 GPIO1/GPIO3 (USB serial). Codes: `uart_usb_shared`, `uart_usb_pin`.
- Demo is now ESP32 I2C master (GPIO21/22) sending SPD to UNO I2C slave at address 8. Files: `deliverables/multiboard_demo/esp32_master.ino`, `uno_slave.ino`, `README.txt`, ZIP `deliverables/multiboard_demo.zip`.
- Limit: one I2C direction per board pair (one master, one slave). A sensor return path from UNO to ESP32 needs a master-read (requestFrom) protocol, which is not implemented.
- Full suite: 700 passed.

## Multi-board: two-way I2C (update)
- Board `i2c_address` (set once per board) marks the I2C slave. Other boards are masters.
- Master writes to the slave (tx) and polls it with requestFrom every 50 ms (rx). Slave receives writes via onReceive and answers reads via onRequest from an outgoing buffer.
- Validation: each I2C pair needs exactly one slave (`i2c_no_slave`, `i2c_two_slaves`), link addresses must match the slave (`i2c_address_mismatch`), a master polls one slave address (`i2c_poll_address`).
- Demo: ESP32 master (GPIO21/22) and UNO slave at 8. SENS goes UNO→ESP32, SPD goes ESP32→UNO through a moving average.
- Tests: `test/multiboard_test.dart` (11). Two sketches compile against a shim (`g++ -fsyntax-only`), not a real core.

## Round: remaining-items sweep
- Link blocks are refused in single-board projects (`link_needs_multiboard`). `validate()` takes `allowMultiBoardLinks`; multi-board validation and `MultiSimulator` pass `true`.
- `tool_status_matrix.py` marks `link_*` blocks as "multi-board only" instead of "built, not run".
- Matrix regenerated: 80 blocks, 23 boards, 1840 rows.
- Full suite: 703 passed. `dart analyze lib tools` clean. Remaining analyzer infos are in older test files (unused locals), not in this round.
- Open: command-mode demo (no text source block yet); compile check of multi-board sketches on real cores (no arduino-cli in this sandbox); Flutter UI for multi-board; Python/SBC link code; Android APK (needs 8 GB RAM machine).

## App: multi-board UI (Flutter)
- `AppState` holds board slots (own nodes, wires, layout, bus pins, I2C address, sim inputs). Existing API refers to the active slot.
- New "Boards" tab: add/remove boards, active board, UART/I2C pins, I2C address (empty = master), link list.
- Validation uses `validateMulti`; code view shows the active board's sketch with the link runtime.
- Simulation runs `MultiSimulator` over all boards.
- Assets synced (81 blocks, 19 boards). App tests: 31 passed (22 existing + 9 `multiboard_state_test.dart`).
- Web build rebuilt into `deliverables/app_web/` (README kept).

## Command mode (text blocks)
- New blocks: `text_const` (string source, sim `text_const`) and `text_equals` (string compare with a value, sim `text_equals`). Blocks: 82 in engine, 83 synced to the app (includes `link_*`... see sync output).
- Demo: ESP32 sends the command "RUN" over I2C every 200 ms (`link_cmd_tx`). UNO receives it (`link_cmd_rx`), compares with "RUN", and drives pin 8.
- Sketch compile check (shim, `g++ -fsyntax-only`) passes for both sketches.
- Engine suite: 703 passed. App suite: 31 passed. Web build and demo ZIP refreshed.

## Real-core compile check (arduino-cli 1.6.1)
- `arduino:avr:uno` (arduino:avr 1.8.8): `uno_slave.ino` compiles. 7812 B flash (24%), 309 B RAM.
- `esp32:esp32:esp32` (esp32:esp32 3.3.12): `esp32_master.ino` compiles. 292088 B flash (22%), 23644 B RAM.
- Compiled but not flashed or run on hardware.

## Round: Python/SBC link support (Raspberry Pi)
- The four link blocks (`link_value_tx`, `link_value_rx`, `link_cmd_tx`, `link_cmd_rx`) have Python templates. Transport options have Python codes (`uart`, `i2c`).
- New text blocks `text_const` and `text_equals` have Python templates (`setup` / `loop`).
- `generateBoardCode` generates Python for `sbc*` boards (Raspberry Pi). The Python runtime is inserted before `_ms()`. `mb_begin()` is called in `setup()`, `mb_poll()` in `loop()`.
- Runtime: same `CHANNEL|value\n` frames as the Arduino runtime. UART uses `/dev/serial0` (pyserial, GPIO14/15). I2C uses bus 1 (smbus2, GPIO2/3) as master only. Reads keep only text bytes, so 0x00/0xFF padding is dropped. A missing slave (`OSError`) does not stop the program.
- Validation: a Raspberry Pi cannot be an I2C slave (`sbc_i2c_slave`).
- Tests: `test/multiboard_python_test.dart` (5). Generated programs run against fake smbus2/pyserial in `test/python_link_harness.py` (I2C send/receive, UART send/receive, no slave). `phase5_python_all_blocks_test.dart` skips `link_*` (multi-board only).
- Libraries checked against the real APIs: smbus2 0.6.1 (`i2c_msg.write/read`, `SMBus.i2c_rdwr`, `bytes(msg)`), pyserial 3.5.
- Not tested on a Pi: no hardware here. Enable the serial port on the Pi for UART. I2C slave on a Pi is out of scope.
- Full engine suite: 716 passed.

## Matrix re-run after the text/link changes (partial)
- `tool_block_matrix.py` on arduino_uno: all 76 smoke sketches compiled (no errors in the log).
- esp32c6_devkit: 6 of 76 compiled before the run was stopped. A full run takes hours on this sandbox (2 CPUs, ~1 min per ESP32 compile). None of the 76 smoke projects uses `text_*` or `link_*`, so their C++ output should not change.
- esp32h2_devkit and nucleo_f401re: not re-run in this round.
- Open: finish the C6/H2/Nucleo matrix on a faster machine. Android APK (needs 8 GB RAM). `memory_note_fa` decision (the user has not decided).

## Round: memory_note_fa shown in the app; matrix resumed
- Decision (user): keep `memory_note_fa` in the Raspberry Pi packages and show it in the app. `BoardDef.memoryNoteFa` is read from `memory_note_fa`. The board panel shows the Persian note in Persian mode and the English note otherwise. Test: `test/board_memory_note_test.dart`.
- App tests: 31 passed. Web app rebuilt into `deliverables/app_web/`. Sync: 83 blocks, 19 boards, 4 projects.
- Matrix for esp32c6_devkit, esp32h2_devkit and nucleo_f401re runs in the background into `matrix_results/rerun_resume/` (log: `run.log`). The first 3 C6 sketches were logged in `matrix_results/rerun_c6_h2_nucleo/run.log`. `results.json` is written only when the run finishes.
- Timing: about one ESP32 sketch per minute on this sandbox, so 224 sketches need several hours. Check `run.log` for progress.
- Open: final C6/H2/Nucleo matrix result. Android APK (needs 8 GB RAM).

## Round: phone usability (app)
- Problem: on a phone, tapping a block did not show its settings, and the app lagged while the simulator ran.
- Cause 1: the Inspector is a tab. Selecting a block on the canvas did not switch to it, so nothing visible changed.
- Cause 2: the simulator timer notified app-wide listeners every 50 ms, rebuilding the whole screen.
- Fix: selecting a block switches to the Inspector (`AppState.selectTick`, `_TabArea` in `ui/home.dart`). Simulator ticks use `AppState.simTick`; only the simulator panel rebuilds. The timer runs every 100 ms.
- Tabs now have icons.
- Tests: `app/test/phone_usability_test.dart` (tap a block on a 400x800 screen, Inspector shows), `app/test/simulator_notify_test.dart` (ticks do not notify app-wide listeners). App suite: 33 passed.
- Note: a widget test and a plain test in the same file hung in this harness (not in the app), so the simulator test is in its own file.
- Note: `.pub-cache` was removed earlier in the workspace cleanup; `flutter pub get` restored it.

## Round: canvas drag fix
- Problem: after the canvas was panned or zoomed, a block could not be moved, selected or wired.
- Cause: the canvas background (pan/zoom recognizer) was the parent of the cards, so its scale recognizer fought with the card gestures.
- Fix: the background is now a sibling below the cards (`ui/canvas.dart`). Cards handle their own taps and drags.
- Test: `app/test/canvas_drag_test.dart` (drag block, select, pan canvas, move block, wire). It fails on the old structure and passes on the new one.
- App suite: 34 passed.
