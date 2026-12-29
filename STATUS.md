# MicroBlock — Status & Completeness Matrix

Legend: **built** = implemented · **sim-tested** = verified in simulator · **hw-tested** = verified on real hardware · **compiled** = generated code compiles with the board toolchain · — = not started

## Engine (pure Dart, `packages/engine`)
| Component | Status | Evidence |
|---|---|---|
| Data model (blocks, ports, params, code templates, guides) | built | `lib/src/model.dart` |
| Block loader (one JSON per block, runtime) | built | `lib/src/registry.dart`; 15 files in `blocks/` |
| Board package loader (pin map, limits, upload) | built | `lib/src/board.dart`, `boards/arduino_uno.json` |
| Graph + topological order (algebraic-loop detection) | built | `lib/src/graph.dart` |
| Pre-code validation (see list below) | built | `lib/src/validator.dart` |
| IR (resolved, language-specific, execution order) | built | `lib/src/ir.dart` |
| C++ / Arduino code generator | built | `lib/src/codegen_cpp.dart` |
| Template engine (refuses unresolved placeholders) | built | `lib/src/template.dart` |
| Unit tests | 20 passing (`dart test`) | `test/engine_test.dart` (`dart test`) |
| Compile check of generated code | compiled | `tool_compile_check.sh` (arduino-cli, arduino:avr 1.8.8) |
| Simulator | partial | simavr harness `packages/engine/tools/avr_sim/pin_trace.c` (Uno only, pin trace); full in-app simulator = Phase 2 |
| MicroPython / Python / C# generators | — | Phases 4–5 (blocks have no such templates yet; validator reports it) |
| Multi-language block templates | — | only C++ written so far |
| RAM / Flash estimate in validator | — | not implemented; the spec's limit check is outstanding |
| Timer-conflict check | — | not implemented |
| Flutter web app (canvas, palette, inspector, code view, Farsi/English, themes, autosave) | built | `app/`; `flutter test` 9/9 (incl. widget tests for Undo and code highlight); browser-checked: add, wire, drag, param edit, theme, language, reload persistence |
| Flutter app: Undo/Redo | built | Browser-verified (Playwright): Undo reverts add and parameter edit, Redo restores. In Persian (RTL) the toolbar order is mirrored: Undo is the right-hand of the pair (x≈180 at 1280 px), Redo at x≈140. Earlier 'bug' was wrong click coordinates |
| Flutter app: upload from the app | — | not implemented |

## Validator rules implemented
unknown block · unsupported language · unsupported board · unknown / invalid parameter · pin not on board / wrong capability · duplicate pin · enum / range / type of parameter · duplicate node id · wire to missing block or port · input wired twice · type mismatch · required input unconnected · algebraic loop · AVR pull-down warning · `lang_not_implemented`.

## Blocks × Boards (Phase 1: 15 base blocks, Arduino Uno)
Phase-1 = 15 base blocks (spec: "۱۵ بلوک پایه: چشمک‌زن، ورودی و خروجی، LM35، ریاضی، If"). Current set: Clock, Digital In, Digital Out, Analog In, PWM, Timer (TON), Constant, LM35, Math (+ − × ÷), Gain, Abs, Min/Max, Map, Comparison, If. The spec's named core is Blink, Digital Out/In, Analog In, LM35, Math, Comparison, If; the other 7 are the remaining count of 15.

| Block | Uno: generated C++ | Uno: compiled (arduino-cli, `tool_smoke_compile.sh`) | Uno: sim-tested | Uno: hw-tested |
|---|---|---|---|---|
| Clock / Blink (`blink`) | yes | yes (848 B) | yes: simavr PB5 = pin 13, 1 Hz @ 50% | pending (no board) |
| Digital In (`digital_in`) | yes | yes (830 B) | no | pending |
| Digital Out (`digital_out`) | yes | yes (822 B) | no | pending |
| Analog In (`analog_in`) | yes | yes (610 B) | no | pending |
| PWM (`pwm`) | yes | yes (986 B) | no | pending |
| Timer TON (`timer`) | yes | yes (948 B) | no | pending |
| Constant (`constant`) | yes | yes (444 B) | no | pending |
| LM35 (`lm35`) | yes | yes (620 B) | no | pending |
| Math (`math`) | yes | yes (484 B) | no | pending |
| Gain (`gain`) | yes | yes (468 B) | no | pending |
| Abs (`abs`) | yes | yes (468 B) | no | pending |
| Min/Max (`minmax`) | yes | yes (468 B) | no | pending |
| Map (`map`) | yes | yes (468 B) | no | pending |
| Comparison (`comparison`) | yes | yes (484 B) | no | pending |
| If (`if`) | yes | yes (846 B) | no | pending |

Compile results are from `packages/engine/tool_smoke_compile.sh` (one smoke project per block: `projects/smoke/`). Only Blink has been run in the simulator.
Engine unit tests: `dart test` → 20 passing.

Other boards: 0 of ~40 required board packages (only Uno exists). Upload: not implemented; Uno upload path is `avrdude`/STK500 via `arduino-cli`, not yet wired into the app.

## Honest notes
- Simulation (simavr) verifies the MCU firmware's pin behaviour. It does not verify wiring, LED, or the upload step.
- No hardware has been tested. "compiled" means `arduino-cli compile` succeeded for arduino:avr:uno; it does not mean the LED blinks.
- Phone upload for Uno is marked `phone_uploadable: false` in the board package with a reason and alternative (download .hex, upload on computer).

## Phase 2 (simulator, scope, guides)
| Item | Status | Evidence |
|---|---|---|
| Engine simulator (fixed-step, runs the same graph/validation as codegen) | built, tested | `packages/engine/lib/src/simulator.dart`; `test/simulator_test.dart` (16 tests) |
| Simulated blocks | built | clock, constant, digital in/out, analog in, PWM, LM35, math (add/sub/mul/div), gain, abs, map, min/max, comparison, If, TON timer |
| Virtual inputs (digital pins, ADC counts) and virtual outputs (LED, PWM duty) | built | `SimInputs`, `pinLevels`, `pwmDuty` |
| Scope (recording per output, capped at 2000 samples) | built | `Simulator.scope`; app shows channel dropdown + line plot |
| Simulator tab in app (run/pause, step 100 ms, reset, inputs, outputs, values, scope) | built, browser-checked | `app/lib/ui/simulator_view.dart`; app tests in `test/simulator_app_test.dart`; browser run to 1250 ms |
| Block guides (? dialog, Farsi + English) | built | every block JSON has `guide.fa/en`; inspector shows it |
| Simulator vs hardware cross-check | partial | Blink only: simavr trace (500 ms toggles) vs simulator (toggles at 500 ms) |
| Simulator limits | — | sampling guards are not modelled (blocks evaluate every 1 ms step); serial monitor and live plot not built; LCD/motor visuals not built |

## Phase 3, group 1 (actuators and simple control)
| Block (`id`) | Uno: compiled (arduino-cli) | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Servo (`servo`), Servo.h include | yes (1908 B; needs `arduino-cli lib install Servo`) | codegen includes Servo.h once; angle clamp; default 90 | yes | pending (no board) |
| Relay (`relay`), active high/low, 2 safety warnings | yes (726 B) | active-low polarity; warnings | yes (virtual pin level) | pending |
| On/off with hysteresis (`hysteresis`), heat/cool | yes (538 B) | heat and cool transitions, band hold | yes | pending |
| PID (`pid`), output limits, anti-windup, sample period | yes (1656 B) | P-only, clamp, anti-windup, sample period | yes | pending |

- Engine: `block.includes` (C++ `#include` lines, deduplicated per sketch) and `block.safety` (bilingual warnings → validator warning code `safety`) were added to the model.
- Engine tests: `dart test` 49 passed. App tests: `flutter test` 17 passed. Web build: OK, no page errors.
- Remaining Phase 3 items: sensors (DHT, HC-SR04, ...), motor drivers, filters, signal generators, other control types. Not started.

## Phase 3, group 2 (motor, sensor, filter)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| DC motor with H-bridge driver (`dc_motor`), 1 safety warning | yes (864 B) | duty/direction, clamp, codegen, warning | yes (PWM duty + direction level) | pending |
| Moving average (`moving_average`), fixed ring buffer | yes (1118 B) | averaging sequence, buffer codegen | yes | pending |
| Ultrasonic HC-SR04 (`ultrasonic`) | yes (1128 B) | virtual distance, no echo = -1, codegen | yes (virtual distance by echo pin) | pending |

- Known exception: `ultrasonic` uses `delayMicroseconds` for the 10 µs trigger pulse and `pulseIn` with a timeout (default 25 ms). This is the only bounded wait; it is stated in the block guide. A non-blocking state machine is a follow-up.
- Engine tests: `dart test` 58 passed. App tests: 17 passed. Web build OK.
- Remaining Phase 3: DHT (needs external library, not yet done), other sensors, signal generators, other filters, PI/fuzzy/other control. Not started.

## Phase 3, group 3 (filters and signals)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Low-pass filter (`low_pass`), first order | yes (1234 B) | init + alpha step, codegen | yes | pending |
| Wave generator (`wave_gen`): sine, square, triangle | yes (558 B) | sine/square/triangle at a known phase, codegen | yes | pending |
| Edge detector (`edge_detector`), rising/falling | yes (536 B) | rising pulse (one sample), falling edge | yes | pending |

- Engine tests: `dart test` 65 passed. App tests: 17 passed. Web build OK, no page errors.
- Not done in phase 3: DHT (needs an external library and a blocking read), other sensors, motor driver variants, further control blocks (PI-only, fuzzy, LQR, MPC), FFT/RMS and other filters.

## Phase 3, group 4 (statistics and conditioning)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| RMS over a window (`rms`) | yes (1466 B) | filling sequence, alternating square, codegen | yes | pending |
| Peak hold with decay (`peak_hold`) | yes (1068 B) | hold and decay per sample, instant rise | yes | pending |
| Deadband (`deadband`) | yes (444 B) | inside/outside band, codegen | yes | pending |

- Known limit: `peak_hold` has no reset input yet (stated in its guide).
- Engine tests: `dart test` 72 passed. App tests: 17 passed. Web build OK, no page errors.
- Still open in phase 3: DHT and other external-library sensors, FFT, zero-crossing, Kalman/Madgwick, PI-only/fuzzy/LQR/MPC, other signal blocks.

## Phase 3, group 5 (filter, zero-crossing, PI)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Median filter (`median`), window 1–31 | yes (668 B) | spike removal, even-window average, codegen sort | yes | pending |
| Zero-crossing detector (`zero_cross`), rising/falling/both | yes (536 B) | rising pulse, falling-only, both, codegen | yes | pending |
| PI controller (`pi`), output limits, anti-windup | yes (1116 B) | P-only (Ki=0), integral step, anti-windup, codegen | yes | pending |

- Known limits: `zero_cross` has no hysteresis band, so noise near the threshold gives false crossings (stated in its guide). `pi` has no derivative term; use `pid` for that.
- Engine tests: `dart test` 83 passed. Uno smoke compile: 31/31. App tests: 17 passed.
- Web build: first attempt ran out of memory on this 2 GB sandbox. Verified in group 7 with `flutter build web --release --no-wasm-dry-run` (exit 0).
- Still open in phase 3: DHT and other external-library sensors, FFT, Kalman/Madgwick, fuzzy/LQR/MPC, other signal blocks (FIR/IIR, notch, band-pass, sawtooth/ramp/step/noise sources).

## Phase 3, group 6 (filters and signal sources)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Wave generator (`wave_gen`), now also sawtooth, step, ramp, noise | yes (558 B, smoke uses triangle; all shape branches generated) | sawtooth, ramp, step levels, noise range and variety, codegen branch | yes (noise is a fixed LCG sequence in the simulator; random() on the board) | pending |
| IIR biquad (`iir`), direct form I, custom b0..b2, a1, a2 | yes (1372 B) | pass-through, feedback gain 2 step response, state codegen | yes | pending |
| FIR filter (`fir`), 4 taps | yes (618 B) | default moving average, single tap, shift-register codegen | yes | pending |

- Known limits: the filter coefficients are entered by hand (no design helper yet). `iir` does not warn about unstable coefficients (stated in its guide). `fir` has a fixed four taps. Noise on the board and in the simulator are different sequences.
- The `wave_gen` codegen now uses `if` branches on the shape code instead of nested ternaries. The group 3 test was updated to match.
- Engine tests: `dart test` 94 passed. Uno smoke compile: 33/33. App tests: 17 passed.
- Still open in phase 3: DHT and other external-library sensors, FFT, Kalman/Madgwick, fuzzy/LQR/MPC, band-pass/notch/high-pass filters, the remaining statistics blocks (mean, variance, regression, interpolation), and the rest of the sensor list.

## Phase 3, group 7 (statistics)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Window statistics (`window_stats`): mean, population variance, std dev, window 1–64 | yes (668 B, smoke uses stddev, window 8) | mean 2.5, variance 1.25, std dev, constant input, sliding window, codegen | yes | pending |

- Engine tests: `dart test` 99 passed. Uno smoke compile: 34/34 (window_stats 668 B). App tests: 17 passed.
- Web build: `flutter build web --release --no-wasm-dry-run` exit 0; `p3_check.py` no page errors.
- Environment note: `/home/user/.config` is a root-owned unreadable file, so Flutter runs need `HOME=/home/user/.flutter_home PUB_CACHE=/home/user/.pub-cache`.
- Still open in phase 3: DHT and other library-based sensors, the rest of the sensor list (HC-SR04 is done; the spec lists about 30 more), FFT, Kalman/Madgwick/Mahony/EKF, fuzzy, LQR, MPC, band-pass/notch/high-pass filters, the remaining statistics (regression, interpolation, lookup table, random), and the remaining actuators and display blocks.

## Phase 3, group 8 (preset filters)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Preset filter (`filter_preset`): low-pass, high-pass, band-pass, notch; cutoff and Q | yes (1578 B) | DC gain of low-pass and high-pass, band-pass centre gain, notch null, codegen (compute-once and clamp) | yes | pending |

- Coefficients use the RBJ cookbook formulas, computed once on the first sample from the sample period. Cutoff is clamped to 0.49 of the sample rate. Sample period is 10 ms, so content above 50 Hz is not representable.
- Engine tests: `dart test` 104 passed. Uno smoke compile: 35/35. App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: DHT and other library-based sensors, the rest of the sensor list, FFT, Kalman/EKF/Madgwick/Mahony, fuzzy, LQR, MPC, regression, interpolation, lookup table, random, and the remaining actuator and display blocks.

## Phase 3, group 9 (regression, interpolation, random)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Linear regression over a window (`linreg`): slope, intercept, next prediction | yes (668 B) | 1..5 gives slope 1, intercept 1, prediction 6; constant gives 0 slope; sliding window; codegen order | yes | pending |
| Two-point linear interpolation (`interp`): clamp or extend the line, equal-x guard | yes (444 B) | ADC 511.5 → 50; clamp; extrapolate; equal x points | yes | pending |
| Random number (`random_num`), uniform between bounds | yes (1094 B) | range and variety; codegen scaling | yes (fixed LCG sequence) | pending |

- Known limits: `interp` takes two points only (no table; the block format has no list parameter yet, so a lookup table is still open). `linreg` uses sample index as x, so the slope is per sample. `random_num` is not for security use.
- Engine tests: `dart test` 114 passed. Uno smoke compile: 38/38. App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: lookup table (needs list parameters), DHT and other library-based sensors, the rest of the sensor list, FFT, Kalman/EKF/Madgwick/Mahony, fuzzy, LQR, MPC, and the remaining actuator and display blocks.

## Phase 3, group 10 (filtering for noisy inputs and switches)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| 1-D Kalman filter (`kalman1d`), Q and R | yes (1608 B) | first sample = estimate, gain P/(P+R) at the second sample, convergence, R smoothing effect, codegen | yes | pending |
| Debounce (`debounce`), stable time in ms | yes (570 B) | short bounce ignored, held press turns on after the stable time, codegen uses millis() | yes | pending |

- Kalman uses one state (no process model beyond random walk). First sample is taken as the estimate, with no update on that sample, in both the simulator and the generated code.
- Debounce tracks the time since the input last changed; sample time 0 (every loop pass). Its stable time uses millis() on the board and timeMs in the simulator.
- Engine tests: `dart test` 121 passed. Uno smoke compile: 40/40. App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: lookup table (needs list parameters), click-type detection (short/long/double press), DHT and other library-based sensors, the rest of the sensor list, FFT, Kalman variants (EKF), Madgwick/Mahony, fuzzy, LQR, MPC, and the remaining actuator and display blocks.

## Phase 3, group 11 (input events, integration, rate and delay)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Press type (`press_type`): click, long press, double click | yes (614 B) | short click after the gap, long press, double click, codegen (millis, outputs) | yes | pending |
| Integrator (`integrator`), trapezoidal, initial value, saturation, reset | yes (1450 B) | sum of constant 2 over 100 samples, initial value, saturation, reset input | yes | pending |
| Rate limiter (`rate_limit`) | yes (1170 B) | step at 10 units/s moves 0.1 per sample; codegen limit | yes | pending |
| Unit delay (`unit_delay`) | yes (460 B) | previous input (0 then 1) | yes | pending |

- Press type gives one-sample pulses. A short click is emitted after the double-click gap, so it is slightly late by design (documented in the guide).
- Integrator uses the trapezoidal rule and does not add on the first sample. Reset is an optional input (default off).
- Engine tests: `dart test` 132 passed. Uno smoke compile: 44/44. App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3 (as of this group; later groups are listed in their own sections): lookup table (needs list parameters), DHT and other library-based sensors, the rest of the sensor list, FFT, EKF, Madgwick/Mahony, fuzzy, MPC.

## Phase 3, group 12 (derivative and state space)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Derivative with noise filter (`derivative`), τ and gain | yes (1526 B) | ramp gives 10 with τ = 0, step through filter gives 100/11, constant gives 0, codegen | yes | pending |
| Discrete state space, 2 states (`state_space2`), A, B, C, D | yes (1314 B) | defaults give 0, 1, 1.5, 1.75; D passes through; codegen uses old states | yes | pending |

- Transfer functions: a discrete transfer function of order 2 (b0, b1, b2, a1, a2) is the same as the `iir` block (group 6). Continuous transfer functions are not built yet; they need a discretisation step (for example bilinear), which is open.
- Engine tests: `dart test` 139 passed. Uno smoke compile: 46/46. App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: lookup table (needs list parameters), continuous transfer functions (discretisation), state space with more than 2 states, DHT and other library-based sensors, the rest of the sensor list, FFT, EKF, Madgwick/Mahony, fuzzy, LQR, MPC, and the remaining actuator and display blocks.

## Phase 3, group 13 (resistive sensors without a library)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| LDR light sensor (`ldr`), lux from power-law approximation | yes (580 B) | 852.5 counts gives 10 lux; brighter light gives more lux; codegen (pow, log10) | yes | pending |
| NTC thermistor (`ntc`), beta equation | yes (580 B) | 511.5 counts gives 25 C; hotter/colder direction; codegen (298.15 K, log, 273.15) | yes | pending |

- Wiring for both: the sensor sits between the analog pin and ground; a fixed resistor sits between Vref and the analog pin. Sensor resistance R = R_fixed·V ÷ (Vref − V).
- Bug found and fixed in this group: the LDR power law had the wrong sign (brighter gave lower lux). Corrected in the generated code, the simulator, and the guide: lux = 10^(1 − (log10 R − log10 R₁₀) ÷ γ).
- Both blocks use `pin`, `reference` (5 V or 1.1 V) and the averaging count from `lm35`. Their accuracy depends on the actual part; two-point calibration with `interp` is the recommended correction.
- Engine tests: `dart test` 145 passed. Uno smoke compile: 48/48. App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: lookup table (needs list parameters), continuous transfer functions (discretisation), state space with more than 2 states, DHT and other library-based sensors, other non-library sensors from the list (potentiometer is covered by `interp`), FFT, EKF, Madgwick/Mahony, fuzzy, LQR, MPC, and the remaining actuator and display blocks.

## Phase 3, group 14 (continuous transfer function, LQR feedback)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Continuous transfer function (`tf_continuous`), order 2, bilinear | yes (1578 B) | DC gain 1 (3/(s+3)), DC gain 2 (2/(s+1)), s/(s+1) blocks DC, codegen (compute once) | yes | pending |
| LQR state feedback (`lqr2`), 2 states, reference, limits | yes (536 B) | u = −k1·x1 − k2·x2, limits, reference term | yes | pending |

- Gains for `lqr2` are computed outside the block (for example by solving the Riccati equation in MATLAB or Python). The block does not estimate states.
- `tf_continuous` uses bilinear discretisation at the block's sample period; the discrete coefficients are computed once on the first sample.
- Engine tests: `dart test` 152 passed. Uno smoke compile: 50/50. App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3 (not done): lookup table (needs list parameters in the block format), state space with more than 2 states (needs matrix parameters), DHT and other library-based sensors (need a library and a blocking read; no hardware to test), the rest of the non-library sensor list, FFT, EKF, Madgwick/Mahony (need IMU input design), fuzzy control, MPC, and the remaining actuator and display blocks (LED, RGB, NeoPixel, 7-segment, LCD, OLED, TFT, buzzer, stepper, ESC, solenoid).

## Phase 3, group 15 (actuators and displays without a library)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| RGB LED (`rgb_led`), three PWM channels | yes (798 B) | red 255 gives 100 % duty on the red pin; values above 255 clamp; codegen calls analogWrite on the three pins | yes | pending |
| Buzzer (`buzzer`), tone at a set frequency | yes (1038 B) | on gives tone at the set frequency, off stops it; codegen uses tone() and noTone() | yes | pending |
| Seven-segment display (`seven_seg`), common cathode, digit 0–9 | yes (836 B) | digit 8 lights all segments; digit 1 lights only b and c; out of range is blank; codegen has the digit table | yes | pending |
| Stepper motor (`stepper`), 4-wire, half-step | yes (1204 B) | one half-step per sample until the target, then stops; first half-step energises IN1 and IN2; negative target reverses; codegen keeps position and phase as state | yes | pending |

- Bug found and fixed in this group: the simulator advanced the stepper every millisecond, but the generated code (and the guide) takes one half-step per `sample_time`. The simulator now uses the same sample timer, so both agree.
- Still open after this group: NeoPixel (needs a library), LCD and OLED and TFT (need library drivers), buzzer melodies, ESC (needs the Servo library), solenoid driver design, lookup table, state space with more than 2 states, DHT and other library sensors, FFT, EKF, Madgwick/Mahony, fuzzy control, MPC.
- Engine tests: `dart test` 165 passed. Uno smoke compile: 54/54. App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.

## Phase 3, lookup table (new parameter kind `list`)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Lookup table (`lookup_table`), piecewise linear, clamped at the ends | yes (444 B) | 256 on 0..512 gives 12.5; breakpoint exact; clamp at both ends; custom multi-segment table; codegen emits constant arrays; validation: not increasing, length mismatch, non-numeric text | yes | pending |

- New parameter kind `list`: a comma-separated list of numbers (for example `0, 512, 1023`). The engine parses it with `parseList` (`lib/src/listparam.dart`). Codegen emits it as a `const float` array. The validator checks that the values are numbers, that `xs` has at least 2 points, is strictly increasing, and has the same length as `ys`. The inspector shows it as a text field.
- Outside the table the output stays at the first or last value (clamp only; there is no extrapolation option).
- Engine tests: `dart test` 173 passed. Uno smoke compile: 55/55. Sync: 56 entries (56 blocks). App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: state space with more than 2 states (the `list` kind can carry a matrix flattened row by row, so this is now feasible), DHT and other library sensors, FFT, EKF, Madgwick/Mahony, fuzzy control, MPC, NeoPixel, LCD, OLED, TFT, buzzer melodies, ESC, solenoid.

## Phase 3, state space with N states (`state_space_n`)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Discrete state space, 1 to 8 states (`state_space_n`) | yes (1440 B for 3 states) | 3 decoupled states with input 1 settle at 6; same output as `state_space2` sample by sample (2 states); validation: wrong size of A or C, more than 8 states; codegen declares the state and matrices | yes | pending |

- Matrices use the `list` parameter kind: `a` is the N×N matrix row by row, `b` and `c` are N-vectors, `d` is a number. The number of states N is taken from the length of `b`.
- The state update runs at the block's sample period (default 10 ms), in both the simulator and the generated code.
- Engine tests: `dart test` 178 passed. Uno smoke compile: 56/56. Sync: reports 57 entries (57 = 56 blocks plus one other entry, the same pattern as in earlier groups). App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: DHT and other library sensors, FFT, EKF, Madgwick/Mahony, fuzzy control, MPC, NeoPixel, LCD, OLED, TFT, buzzer melodies, ESC, solenoid.

## Phase 3, fuzzy control (two inputs, Takagi-Sugeno)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Fuzzy controller (`fuzzy2`), inputs e and de, triangular sets, rule table | yes (536 B) | at the midpoint between two sets the output is the average; weighted 0.75 example gives 7.5; clamp beyond the outer sets; corner rule averaged to 2.5; output stays inside the rule range; codegen has centres and rules; validation of rule count, order, and number of sets | yes | pending |

- Sets are triangular and form a partition of unity (weights sum to 1). Rules combine the two inputs with a product, and the output is the weighted average of the singleton rule values (Takagi-Sugeno, order zero).
- Parameters use the `list` kind: `ce` and `cd` are the set centres, and `rules` is the table row by row (rows = e sets, columns = de sets).
- Engine tests: `dart test` 186 passed. Uno smoke compile: 57/57. Sync: 58 entries (57 blocks plus one other entry). App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: DHT and other library sensors, FFT, EKF, Madgwick/Mahony, MPC, NeoPixel, LCD, OLED, TFT, buzzer melodies, ESC, solenoid.

## Phase 3, state observer (Luenberger, N states)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| State observer (`observer_n`), 1 to 8 states, estimates ŷ from u and measured y | yes (1360 B for 2 states) | one state with A = 1, L = 0.5 converges to a constant y = 1 (first output 0); two states track y = 2 through C = [1 1]; with L = 0 it matches a `state_space_n` plant sample by sample; validation of L length; codegen declares the state and gain | yes | pending |

- Matrices use the `list` kind: `a` is N×N row by row, `b` and `c` are N-vectors, `l` is the N-vector gain L, `d` is a number. N is the length of `b`.
- Timing matches `state_space_n`: the output is ŷ = C·x̂ + D·u from the state before this sample's correction, then x̂ ← A·x̂ + B·u + L·(y − ŷ).
- Gain L is not designed by the block; compute it outside (for example by pole placement or a Kalman design) and check that A − L·C is stable.
- Engine tests: `dart test` 191 passed. Uno smoke compile: 58/58. Sync: 59 entries (58 blocks plus one other entry). App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: DHT and other library sensors, FFT, EKF, Madgwick/Mahony, MPC, NeoPixel, LCD, OLED, TFT, buzzer melodies, ESC, solenoid.

## Phase 3, LQG: state feedback with observer (N states)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| LQG controller (`lqg_n`), 1 to 8 states, input y and reference r, command limits | yes (1430 B for 1 state) | closed loop with a hand-driven plant (x' = 0.9x + u) decays to zero in 100 samples; command stays inside limits; with r = 1 settles at 1/0.6; validation of K length; codegen has state, gains, and limits | yes | pending |

- The block includes the state estimator: e = y − C·x̂; x̂c = x̂ + L·e; u = clamp(r − K·x̂c); x̂ ← A·x̂c + B·u. Only the measured output y and the reference r are inputs, so any number of states works without a port per state.
- There is no integral action; a steady error remains with a reference or load (stated in the guide).
- The closed loop with a real plant runs through hardware, so the simulator test drives the plant by hand in Dart.
- Gains L and K are not designed by the block (use LQR, Kalman, or pole placement outside).
- Engine tests: `dart test` 196 passed. Uno smoke compile: 59/59. Sync: 60 entries (59 blocks plus one other entry). App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: DHT and other library sensors, FFT, EKF, Madgwick/Mahony, MPC, NeoPixel, LCD, OLED, TFT, buzzer melodies, ESC, solenoid.

## Phase 3, Kalman filter (N states, one measurement)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Kalman filter (`kalman_n`), 1 to 8 states, one measurement y, optional input u | yes (1702 B for 1 state) | constant measurement 2 gives 2 after 300 samples; alternating 1 and 3 gives mean near 2 with ripple below 0.5; two states with A = [1 1; 0 1] and C = [1 0] settle near 4; validation of R > 0 and Q length; codegen has state, covariance, and Q | yes | pending |

- Predict: x⁻ = A·x + B·u, P⁻ = A·P·Aᵀ + Q. Update: S = C·P⁻·Cᵀ + R, K = P⁻·Cᵀ ÷ S, x = x⁻ + K·(y − C·x⁻), P = P⁻ − K·C·P⁻. The output is C·x after the update with this sample's y.
- Parameters: `a` (N×N), `b` (N), `c` (N), `q` (diagonal of Q, N numbers), `r` (scalar R > 0), `p0` (N×N initial covariance).
- Q and R must be chosen from the real sensor noise; they are not estimated by the block.
- Engine tests: `dart test` 202 passed. Uno smoke compile: 60/60. Sync: 61 entries (60 blocks plus one other entry). App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: DHT and other library sensors, FFT, EKF, Madgwick/Mahony, MPC, NeoPixel, LCD, OLED, TFT, buzzer melodies, ESC, solenoid.

## Phase 3, attitude filter (Mahony, roll and pitch from IMU)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Mahony filter (`mahony`), inputs ax, ay, az (any unit) and gx, gy, gz (°/s); outputs roll and pitch (°) | yes (3118 B) | gyro only: 90°/s for 1 s gives roll 90 and pitch 0; static tilt (roll 10, pitch −20) is found after 30 s with accelerometer correction; zero acceleration skips the correction; codegen has the quaternion state and both outputs | yes | pending |

- Algorithm: the Mahony complementary filter on a quaternion (Kp for proportional and Ki for integral gyro-bias correction), integrated with the block sample period and normalised. Euler angles are read from the quaternion.
- Yaw is not estimated (no magnetometer). Gyro units are °/s; accelerometer units are free (normalised).
- The block does not read the sensor. An IMU sensor block (for example MPU6050 over I2C) needs a driver and hardware, so it is still pending. The six inputs can come from any source.
- Engine tests: `dart test` 206 passed. Uno smoke compile: 61/61. Sync: 62 entries (61 blocks plus one other entry). App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: EKF (needs a safe way to write nonlinear model expressions), Madgwick (same IMU design; can follow Mahony), MPC (needs an optimiser), DHT and other library sensors, FFT, fuzzy membership types beyond triangular, NeoPixel, LCD, OLED, TFT, buzzer melodies, ESC, solenoid.

## Phase 3, attitude filter (Madgwick, roll and pitch from IMU)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Madgwick filter (`madgwick`), same six inputs and two outputs as `mahony`, one parameter β | yes (3414 B) | gyro only: 90°/s for 1 s gives roll 90 and pitch 0; static tilt (roll 10, pitch −20) found after 30 s with β = 0.5; zero acceleration skips the correction; codegen has the quaternion state and the gradient step | yes | pending |

- Algorithm: one gradient-descent step per sample on the accelerometer error (∇f = Jᵀf, normalised), weighted by β, added to the gyro quaternion rate; then integration and normalisation. Euler angles are read from the quaternion, as in the Mahony block.
- No gyro-bias term (use `mahony` with Ki for bias correction). Yaw is not estimated.
- The block does not read the sensor; the inputs come from any source (an IMU sensor block is still pending).
- Engine tests: `dart test` 210 passed. Uno smoke compile: 62/62. Sync: 63 entries (62 blocks plus one other entry). App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: EKF (needs a safe way to write nonlinear model expressions), MPC (needs an optimiser), DHT and other library sensors, FFT, IMU sensor block (needs driver and hardware), fuzzy membership types beyond triangular, NeoPixel, LCD, OLED, TFT, buzzer melodies, ESC, solenoid.

## Phase 3, buzzer melody (note list)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Buzzer melody (`buzzer_melody`): note list (Hz, 0 = rest) and durations (ms), start on rising edge of play, optional repeat, playing output | yes (2642 B) | two notes in order then silence; 0 Hz rest; repeat restarts; no start without a rising edge; codegen uses tone(), noTone(), and the note table; validation of equal lengths and durations > 0 | yes | pending |

- Notes and durations use the `list` kind (the two lists must have the same length). The generated code calls `tone()` or `noTone()` only when the note changes, so the tone is not restarted every loop pass.
- A new rising edge of `play` restarts the melody from the first note.
- Engine tests: `dart test` 217 passed. Uno smoke compile: 63/63. Sync: 64 entries (63 blocks plus one other entry). App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: EKF (needs a safe way to write nonlinear model expressions), MPC (needs an optimiser), DHT and other library sensors, FFT, IMU sensor block (needs driver and hardware), fuzzy membership types beyond triangular, NeoPixel, LCD, OLED, TFT, ESC, solenoid.

## Phase 3, safe expressions and EKF (nonlinear model, up to 4 states)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| EKF (`ekf_n`), model f and measurement h as safe expressions, numerical Jacobians | yes (3840 B for 2 states) | parser precedence and right-associative power; functions and constants; rejects unknown names, extra tokens, `;` inside an expression, and an injection attempt; random walk converges to 2; h = x0² started at 1 gives output 4; constant-velocity model gives 1; validation of expressions, state count, and vector lengths; codegen has model functions and the Jacobian step | yes | pending |

- Expression language (`lib/src/expr.dart`): numbers, `x0..x3` (states), `u` (input), `p0..p7` (constants from list `p`), `pi`, operators `+ - * / ^` (power is right-associative), and functions `sin cos sqrt abs exp`. Any other token is a parse error. The C++ is generated from the parsed tree only; no raw text is copied into the sketch.
- Parameter kinds: `exprlist` (expressions separated by `;`, one per state) and `expr` (one expression). Both are edited in a text field in the inspector.
- Algorithm: x⁻ = f(x, u); F = ∂f/∂x by central differences (step 0.001) at x; P⁻ = F·P·Fᵀ + Q; H = ∂h/∂x at x⁻; S = H·P⁻·Hᵀ + R; K = P⁻·Hᵀ ÷ S; x = x⁻ + K·(y − h(x⁻)). The output is h(x) after the update.
- Model presets (in the guide, not separate blocks): constant velocity (default), pendulum, and DC-motor speed.
- Engine tests: `dart test` 226 passed (EKF was 217 + 9). Uno smoke compile: 64/64. Sync: `synced: 65 blocks`. App tests: 17 passed. Web build: exit 0 with `--no-wasm-dry-run`; `p3_check.py` no page errors.
- Still open in phase 3: MPC (needs an optimiser), DHT and other library sensors, FFT, IMU sensor block (needs driver and hardware), NeoPixel, OLED, TFT, ESC, solenoid.

## Phase 3, 16×2 LCD without library (`lcd_num`)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| LCD 16×2 number with label, HD44780 4-bit, no library (`lcd_num`) | yes (4438 B) | init and pin writes in generated code; label + number from column 0 padded to 16; row 1 and column offset leave the other row unchanged; overflow cut at the right edge; value change shown on the next update; non-ASCII label is a validation error (`lcd_text`) | yes (row buffer `lcdRow`) | pending |

- Driver: 4-bit HD44780 written with `digitalWrite`, init sequence (0x28, 0x0C, 0x01, 0x06); numbers formatted with `dtostrf` and `snprintf` (both in avr-libc, so no library).
- Limits: one label+number per block; a standard HD44780 character set has only Latin characters, so the label must be ASCII. Not yet tested on a real module.
- Engine `dart test` 232 passed. Uno smoke compile 65/65. Sync: `synced: 66 blocks`. App tests 17 passed. Web build exit 0 with `--no-wasm-dry-run`. `p3_check.py` no page errors.
- Next Phase 3 items to choose from: MPC (needs an optimiser), DHT/library sensors, FFT, IMU (needs driver and hardware), NeoPixel, OLED, TFT, ESC, solenoid.

## Phase 3, frequency detector (Goertzel, `goertzel`)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Frequency detector, Goertzel (one target frequency, window of N samples) | yes (2672 B) | 5 Hz sine of amplitude 1 gives about 1 at 5 Hz; gives almost nothing at 10 Hz (whole cycles in window); weak at 4 Hz; constant input gives 0; output zero before first window and held between windows; validation of frequency (must be below half the sample rate) and window (8 to 200); codegen has recursion and window check | yes | pending |

- Chosen instead of a full FFT: Goertzel finds the amplitude of one frequency with two state variables per sample, so it fits on an Uno. A full FFT (many bins, buffer of N samples) is still open.
- Parameters: `freq` (Hz, below half the sample rate), `n` (window length, 8 to 200 samples), `sample_time`. Output `out` is the amplitude, updated at the end of each window and held until the next.
- Limit: a frequency between two DFT bins gives a slightly low amplitude (leakage). Not tested with a real signal.
- Engine `dart test` 239 passed. Uno smoke compile 66/66. Sync: `synced: 67 blocks`. App tests 17 passed. Web build exit 0 with `--no-wasm-dry-run`. `p3_check.py` no page errors.

## Phase 3, Gaussian fuzzy controller (`fuzzy2_gauss`)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Two-input fuzzy controller with normalised Gaussian sets (σ per input) | yes (536 B, no wires; same size as `fuzzy2`, probably because the unused output lets the compiler drop the loop) | hand-checked value at e = 0.5 (0.486); memberships sum to 1 so constant rules give that constant; narrow σ picks the nearest rule; input far from all centres gives 0; validation of σ, centre order and rule size; codegen has Gaussian loop and σ | yes | pending |

- Same inputs, outputs and rule table as `fuzzy2`. The triangular `fuzzy2` is unchanged.
- Limit: an input far from all centres (memberships sum to about 0) gives output 0.
- Engine `dart test` 245 passed. Uno smoke compile 67/67. Sync: `synced: 68 blocks`. App tests 17 passed. Web build exit 0 with `--no-wasm-dry-run`. `p3_check.py` no page errors.
- NeoPixel is not done: it is library-based in the plan and needs exact timing to verify on hardware, so no no-library version was made.

## Phase 3, full FFT peak (`fft_peak`)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| FFT peak: frequency and amplitude of the strongest bin (DC excluded), window N = 8 to 64 (power of 2) | yes (3518 B, with wave source in smoke project) | 12.5 Hz sine (bin 8 of 32) gives peak 12.5 Hz and amplitude about 1; 6.25 Hz (bin 4) gives 6.25 Hz; constant input gives 0 Hz and 0 amplitude; zero before the first window and held after; validation (power of 2, 8 to 64); codegen has the bit reversal, butterflies and the window size | yes | pending |

- Radix-2 iterative FFT, in place. Two float arrays of length N (for N = 64, about 512 bytes of RAM on the Uno).
- Outputs: `freq` (Hz = k·fs/N) and `amp` (= 2|X_k|/N), updated at the end of each window and held until the next.
- Parameter `hann` (bool, default false): periodic Hann window w_k = 0.5(1 − cos(2πk/N)) before the FFT; amplitude corrected by 4/N instead of 2/N (coherent gain 0.5). Smoke project uses `hann: true`.
- Limit: without the window a frequency between bins reads a little low (leakage). With Hann the leakage is smaller but the peak is still an estimate. Not tested with a real signal.
- Hann window added: engine `dart test` 254 passed (Hann: amplitude of bin-centred sine about 1; off-bin 13.5 Hz within one bin with and without the window; codegen for `hann` false and true). Uno smoke compile 68/68 (3656 B with Hann). Sync: `synced: 69 blocks`. App tests 17 passed. Web build exit 0 with `--no-wasm-dry-run`. `p3_check.py` no page errors.
- Still open in phase 3: MPC (needs an optimiser), DHT and other library sensors, IMU (needs driver and hardware), NeoPixel, OLED, TFT (library-based), ESC (Servo library), solenoid driver design.

## Phase 3, linear MPC (`mpc_1`)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Linear MPC: 2 states, 1 input, horizon 1 to 20, input limits, projected gradient | yes (536 B; output not wired in the smoke project, so the optimiser code is removed by the compiler; compile checks the syntax only) | horizon 1 with no effort weight gives the exact u = 5; horizon 1 with effort weight gives u = 2.5; upper limit clamps to 2; closed loop with horizon 5 brings the output to 0.5 within 0.05 after 150 steps; validation of model sizes, horizon, iterations, limits and weights; codegen has the arrays, horizon and iteration count | yes | pending |

- Model: x' = A·x + B·u, y = C·x, with A given as 4 numbers (row-major 2×2), B and C as 2 numbers each. Inputs `x0`, `x1` (states, measured or estimated, e.g. from `observer_n`) and `ref`.
- Solver: the cost Σ wq(y_k − r)² + wr·u_k² is quadratic in the input sequence. Projected gradient with step 1/L, L = 2(wq‖G‖²_F + wr) (a valid bound, so it converges). Only the first move is output (receding horizon). Warm start is zero at every step.
- Limits: 2 states and 1 input only; the model stability is not checked; the number of iterations may not reach the exact optimum (exact for horizon 1 in one step). Not tested with hardware.
- Engine `dart test` 260 passed. Uno smoke compile 69/69. Sync: `synced: 70 blocks`. App tests 17 passed. Web build exit 0 with `--no-wasm-dry-run`. `p3_check.py` no page errors.
- Still open in phase 3: DHT and other library sensors, IMU (needs driver and hardware), NeoPixel, OLED, TFT (library-based), ESC (Servo library), solenoid driver design.

## Phase 3, solenoid driver design and control (`solenoid_pwm`)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| Solenoid driver on a PWM pin (MOSFET), pull-in at 100% then hold duty I_hold·R/V, safety cut-off after max_on_ms with latch | yes (770 B) | pull-in duty 1.0 then hold duty 0.4 (V 12, R 48, I 0.1 A); cut-off after max_on_ms, latched until input goes low; re-energise pulls in again; validation (duty above 100%, max_on_ms not above pull_ms, positive values); codegen uses analogWrite on the driver pin and the cut-off latch | yes | pending |

- Design rules in the block guide: hold duty = I_hold·R_coil ÷ V; pull-in current ≈ V ÷ R_coil; average hold power = V·I_hold·D. Flyback diode across the coil and a logic-level MOSFET with 100 Ω gate resistor and 10 kΩ pull-down are required (safety notes in the block).
- Outputs: `duty` (0 to 1) and `tripped`. Driver pin must be a PWM pin (3, 5, 6, 9, 10 or 11).
- Limits: duty is set by the hold-current formula; the actual coil temperature is not measured, only the on-time is limited. No real coil tested. Pull-in uses the full supply voltage.
- Engine `dart test` 265 passed. Uno smoke compile 70/70. Sync: `synced: 71 blocks`. App tests 17 passed. Web build exit 0 with `--no-wasm-dry-run`. `p3_check.py` no page errors.
- Still open in phase 3: DHT and other library sensors, IMU (needs driver and hardware), NeoPixel, OLED, TFT (library-based), ESC (Servo library).

## Phase 3, ESC for brushless motors with arming (`esc_servo`)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| ESC via Servo.h: pulse 1000 to 2000 µs, minimum pulse while disabled and during arming time, throttle 0 to 1 clamped | yes (1524 B, Servo.h is built into the Arduino AVR core) | minimum pulse while disabled; minimum during arming even with full throttle, then live; throttle 0.5 gives 1500 µs; input clamped; disable stops at once and re-enable re-arms; validation of pulse range and arming time; codegen includes Servo.h and the arming check | yes | pending |

- Requires a separate battery for the ESC; the Uno and the ESC must share ground. Propeller off for the first tests (safety notes in the block).
- Bug found by the smoke compile and fixed: the internal state name `_armed` clashed with output `armed`. Renamed to `_ok`. A scan of all blocks found no other output/state clashes.
- Engine `dart test` 271 passed. Uno smoke compile 71/71 (ESC 1524 B). Sync: `synced: 72 blocks`. App tests 17 passed. Web build exit 0 with `--no-wasm-dry-run`. `p3_check.py` no page errors.
- Still open in phase 3: DHT (library), IMU (needs driver and hardware), NeoPixel and OLED and TFT (need Adafruit/other libraries not yet in the build), solenoid and ESC hardware tests.

## Phase 3, IMU MPU-6050 over I2C (`imu_mpu6050`)
| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| MPU-6050 accelerometer and gyro over I2C (Wire.h, no extra library): ax, ay, az (g), gx, gy, gz (°/s), ok | yes (4280 B; Wire.h is built into the Arduino AVR core) | values quantised to the sensor LSB (1/16384 g at ±2 g; 0.02 °/s at ±500); clamp to int16 range; 4 g range quantisation; I2C failure keeps last values and sets ok = false; integration: resting IMU into Mahony gives roll and pitch about 0; validation of address (104 or 105), accel range (2, 4, 8, 16 g), gyro range (250 to 2000 °/s); codegen includes Wire.h, wake-up and range registers | yes (`SimInputs.imu`, `SimInputs.imuOk`) | pending |

- Register map used: wake-up 0x6B = 0; accel range 0x1C (bits 4:3); gyro range 0x1B (bits 4:3); data from 0x3B, 14 bytes (ax, ay, az, temp, gx, gy, gz, big-endian int16). LSB = 32768 ÷ range.
- I2C wiring on Uno: SDA = A4, SCL = A5. Pull-ups 4.7 kΩ if the module has none (in the guide).
- Limits: the internal temperature is not read; no calibration or bias removal; the simulator models only the ideal sensor plus quantisation and I2C failure.
- Engine `dart test` 278 passed. Uno smoke compile 72/72 (IMU 4280 B). Sync: `synced: 73 blocks`. App tests 17 passed. Web build exit 0 with `--no-wasm-dry-run`. `p3_check.py` no page errors. Name-clash scan of all blocks: none.
- Still open in phase 3: DHT (library), NeoPixel, OLED and TFT (need libraries not in the build), hardware tests for all Phase 3 blocks.

## Phase 3, library blocks (DHT, NeoPixel, OLED, TFT)

Libraries installed in the build environment with `arduino-cli lib install`: DHT sensor library 1.4.7, Adafruit NeoPixel 1.16.0, Adafruit GFX Library 2.0.1, Adafruit SSD1306 2.5.18, Adafruit ST7735 and ST7789 Library 1.12.0, Adafruit BusIO 1.17.4, Adafruit Unified Sensor 1.2.0.

| Block (`id`) | Uno: compiled | Engine tests | Simulator | Hardware |
|---|---|---|---|---|
| DHT11 / DHT22 temperature and humidity (DHT sensor library): temp, hum, ok | yes (3994 B) | DHT22 0.1 steps; DHT11 whole steps; failed read holds last values and sets ok = false; validation of type (11 or 22) and period ≥ 2 s; codegen has DHT.h, sensor object and NaN check | yes (`SimInputs.dht`, `SimInputs.dhtOk`; default 25 °C, 50 %RH) | pending |
| NeoPixel, one pixel (Adafruit_NeoPixel, GRB, 800 kHz) | yes (2290 B) | only the chosen pixel is set and the others stay off; r, g, b clipped to 0..255; validation of count (1..60) and index; codegen has the strip object and setPixelColor | yes (`pixelColor`) | pending |
| OLED 128×64 text (SSD1306 via Adafruit GFX/SSD1306): label + value on a row | yes (16800 B) | value formatted with decimals; line cut to 21 characters; validation of address (60/61), row (0..7), col (0..20); codegen has SSD1306 init at the address and display() | yes (`displayText`) | pending |
| TFT 128×160 text (ST7735 via Adafruit ST7735 library): label + value on a row | yes (16286 B) | value formatted; text cut to 10 characters at size 2; validation of row (0..9), col (0..9); codegen has initR(INITR_BLACKTAB), pins and setTextWrap(false) | yes (`displayText`) | pending |

- DHT: the state names were first `_t` and `_h`, which clashed with the sample-timer name `_t` in the generated code (`conflicting declaration 'float under_test_t'`). The smoke compile caught it; the states are now `_tc` and `_hm`. Lesson: check state names against the timer and output names in smoke compile.
- Limits: the DHT read is blocking and is run only at the sample time; the OLED and TFT show one value per block (use one block per row); the NeoPixel block sets one pixel, so a strip needs one block per pixel.
- Engine `dart test` 292 passed (14 new in `test/phase3_libs_test.dart`). Uno smoke compile 76/76. Sync: `synced: 77 blocks`. App tests 17 passed (HOME=/tmp/fh). Web build exit 0 with `--no-wasm-dry-run`. `p3_check.py` errors []. Name-clash check of all block outputs against state names: none.
- Hardware: none of these blocks has been tested on a real sensor or display. Status pending.

# Phase 3 roll-up

Done (26 new blocks, all with engine tests, Uno smoke compile, sync, app tests, web build, p3_check; hardware pending for every block):
- Group 15 (4): rgb_led, buzzer, seven_seg, stepper
- Tables and state space: lookup_table, state_space_n
- Fuzzy: fuzzy2 (triangular), fuzzy2_gauss (Gaussian sets)
- Observers and control: observer_n, lqg_n, kalman_n, ekf_n (restricted expression language), mpc_1 (linear MPC, 2 states)
- Attitude: mahony, madgwick, imu_mpu6050 (MPU-6050 over I2C, Wire.h)
- Signal: goertzel (one frequency), fft_peak (full FFT peak, optional Hann window)
- Sound and display: buzzer_melody, lcd_num (HD44780, no library), oled_text (SSD1306, Adafruit GFX), tft_text (ST7735, Adafruit library)
- Sensors and LEDs: dht_sensor (DHT sensor library), neopixel (Adafruit_NeoPixel, one pixel per block)
- Actuators: solenoid_pwm (pull-in and hold, cut-off), esc_servo (Servo.h, arming)

Not done: none in the Phase 3 block list. Hardware tests for every Phase 3 block are still pending.

Totals at this point: engine `dart test` 292 passed; Uno smoke compile 76/76; sync `synced: 77 blocks`; app tests 17 passed; web build exit 0 with `--no-wasm-dry-run`; `p3_check.py` errors []; name-clash check clean.

Hardware: no block in phase 3 has been tested on hardware. All hardware status is pending.

# Board packages (spec: mandatory, before the other sections)

Status per board. "Compiled" means the smoke project was remapped to the board's pins and built with that board's FQBN (`tool_block_matrix.py`). "Hardware" is pending for every row.

| Board (`id`) | Family | Pin map source | Compiled (valid smoke entries, current fixtures) | Blocks excluded | Upload | Hardware |
|---|---|---|---|---|---|---|
| Arduino Uno (`arduino_uno`) | AVR | existing package | 76/76 | none | avrdude (Uno) | pending |
| Arduino Nano (`arduino_nano`), ATmega328P | AVR | official pinout; A6, A7 analogue only | 76/76 | none | avrdude, stk500v1, 115200 (old-bootloader clones need `cpu=atmega328old`) | pending |
| Arduino Mega 2560 (`arduino_mega`) | AVR | official pinout PDF A000067 | 76/76 | none | avrdude, stk500v2, 115200 | pending |
| Nucleo-64 F401RE (`nucleo_f401re`) | ARM Cortex-M4 (STM32 core 3.1.0) | core `variants/NUCLEO_F401RE` and `PeripheralPins.c` (names only, channels not checked) | 75/75 | `tft_text` (library needs `wiring_private.h`) | ST-Link (drag-and-drop or `STM32CubeProgrammer`) | pending |
| ESP32 DevKit V1 (`esp32_devkit_v1`) | Espressif (esp32 core 3.3.12) | core `variants/esp32/pins_arduino.h`; GPIO6–11 and input-only pins removed | 72/72 | `analog_in`, `lm35` (`analogReference` is AVR-only; ESP32 ADC is 12-bit by default), `servo`, `esc_servo` (AVR Servo library) | esptool (serial) | pending |
| Arduino Nano 33 IoT (`nano_33_iot`), SAMD21, 3.3 V | ARM Cortex-M0+ (samd core 1.8.14) | core `variants/nano_33_iot/variant.cpp` (pin table) | 71/71 | `analog_in` (AVR reference labels, 10-bit scale), `lm35` (12-bit ADC), `lcd_num`, `oled_text`, `tft_text` (`dtostrf` is not in the SAMD core) | bossac over USB (1200-bps touch, SAM-BA) | pending |


Fixture regression (must read first):
- At 13:03 (UTC) an accidental run of `tool_gen_smoke.py` overwrote all 76 `projects/smoke/*.json`. The generator writes only pin params and adds `src_*` input feeders. The original hand-made fixtures had other params and inputs (for example `goertzel` used `freq` 5 and `sample_time` 0.02). 55 of 76 projects now generate different code. The originals were not recoverable: no copy exists in the workspace or `out/`.
- `goertzel` was restored to `freq` 5 and `sample_time` 0.02, the values read from the old sketch. The other projects are now generator output and all validate on Uno.
- The table above is from the current fixtures. Uno was compiled in full on them. The other boards were compiled in one run (Nano, Mega, Nucleo, Nano 33 IoT) and in a retry (ESP32 and Nano 33 IoT entries that failed on the full disk). Logs: `/tmp/final.log`, `/tmp/retry.log` (not persistent).
- Disk full during the matrix: the Arduino sketch cache (`~/.cache/arduino/sketches`, 3.2 GB) filled the 20 GB home volume. The failed entries were re-run and are in the table. The cache was cleared. `/tmp` is not persistent across sessions.
- Do not run `tool_gen_smoke.py` again unless the output is meant to replace the fixtures.

Notes:
- Board ids: `nucleo_f401re` and `esp32_devkit_v1` (not `stm32_...` / `espressif_...`).
- Limits (from the core, checked against compiler output): Nano 30720 B flash, 2048 B RAM; Mega 253952 B flash, 8192 B RAM; Nucleo F401RE 524288 B flash, 98304 B RAM; ESP32 DevKit V1 1310720 B flash, 327680 B RAM.
- Pins: Mega PWM D2–D13, D44–D46; interrupts D2, D3, D18–D21; UART D0/D1, D14–D19; I2C D20/D21; SPI D50–D53; A0–A15 = D54–D69. Nucleo: user LED D13 (PA_5), button D23 (PC_13), serial via ST-Link on D0/D1. ESP32: LED GPIO2 (check the clone's silkscreen), I2C 21/22, SPI MOSI 23 / MISO 19 / SCK 18 / SS 5, UART2 RX 4 / TX 25, DAC 25 and 26.
- The `boards` list in a block JSON (empty = every board) is the way to exclude a block. Excluded combinations show as `board_unsupported` in the validator. Excluded ones are the same ones that failed to compile, so every remaining (block, board) pair was compiled.
- Board-specific block code (for example an ESP32 ADC branch or a Nucleo TFT setup) was not written. Those blocks are excluded instead, so they can be added later.
- Upload from the phone is not implemented for any board (`phone_uploadable: false`). The `.hex`/`.bin` file is the alternative. Each board's `upload` section has Persian and English instructions.

Tests: `phase4_remap_test.dart` 6/6. `phase4_boards2_test.dart` 11/11 (ESP32 pins, flash pins, input-only pins, I2C/SPI/UART defaults, DAC, ADC1, memory limits; Nucleo D13 LED, PWM, A0–A15 codes, D52 rejected, memory limits). App `flutter test` 22 passed (run with `HOME=/home/user/.fhome`, because `/home/user/.config` is a file in this sandbox).

Tools:
- `packages/engine/bin/mbmatrix.dart`: remaps and validates every smoke project for the listed boards, writes code to `<dir>/<board>/<name>/<name>.ino` and `manifest.json`.
- `packages/engine/tool_block_matrix.py`: compiles each valid manifest entry with its board's FQBN (`MX_JOBS` sets concurrency; default 1).
- `packages/engine/tool_smoke_compile.sh [boardId]`: one board end to end (default `arduino_uno`). Uno run: 76/76.
- `packages/engine/tool_board_smoke.sh`: compiles `projects/smoke_boards/*.json` with the board from each file.

Sync: `sync_assets.sh` copied 77 blocks, 6 boards, 4 project files. Web build: `flutter build web --no-wasm-dry-run` exit 0 (about 25 min in the background on this 2-CPU sandbox). The build includes all 6 boards. `p3_check.py` errors []. App `flutter test` 22 passed. Engine `dart test` 322 passed.

Still open for the board requirement (not done):
- The app board dropdown now lists all six boards. Hardware and phone flashing are not tested.
- Other families are not done: nRF52, RP2040/RP2350, Teensy, Renesas RA, ESP8266, PIC, 8051/STC, MSP430, CH32V, GD32, Raspberry Pi and similar. Their cores are not installed.
- The board `libraries` list (required by the spec) is not in the board format yet. Library installs are per block only.
- Pin expanders (74HC595, PCF8574, MCP23017, CD74HC4067, ADS1115) are not done.
- Board-specific block code for ESP32 and Nucleo (see the exclusions above).

Hardware: no board tested. All hardware status is pending.

# Espressif variants (S2, S3, C3, C6, H2)

Packages: `packages/engine/boards/esp32s2_devkit.json`, `esp32s3_devkit.json`, `esp32c3_devkit.json`, `esp32c6_devkit.json`, `esp32h2_devkit.json` (generator: the chip rules from the core's SoC headers `soc_caps.h`, plus the variant `pins_arduino.h` bus pins). Test: `test/phase4_espvariants_test.dart` 6/6 passed.

| Board (`id`) | Flash pins removed | USB pins removed | Other removed | Default SPI / I2C / UART | DAC | ADC | Blink compiled | Full matrix |
|---|---|---|---|---|---|---|---|---|
| ESP32-S2 (`esp32s2_devkit`) | 26–32 | 19, 20 | 22–25 (not bonded), 46 (input only) | SPI 34/35/36/37, I2C 8/9, UART 43/44 | 17, 18 | 1–10 (ADC1), 11–18 (ADC2, not usable with Wi-Fi) | yes | queued |
| ESP32-S3 (`esp32s3_devkit`) | 26–32 (octal flash 33–37 not removed: default module assumed) | 19, 20 | 22–25 | SPI 10/11/12/13, I2C 8/9, UART 43/44 | none | 1–10, 11–18 | yes | queued |
| ESP32-C3 (`esp32c3_devkit`) | 12–17 | 18, 19 | — | SPI 7/6/5/4, I2C 8/9, UART 21/20 | none | 0–4 | yes | queued |
| ESP32-C6 (`esp32c6_devkit`) | 24–30 | 12, 13 | — | SPI 18/19/20/21, I2C 23/22, UART 16/17 | none | 0–6 | yes | queued |
| ESP32-H2 (`esp32h2_devkit`) | none listed (not verified) | 26, 27 | — | SPI 0/25/11/10, I2C 12/22, UART 24/23 | none | 0–4 | yes | queued |

Limits: flash = the compiler's default app partition (1310720 B, same as ESP32 DevKit); RAM = datasheet values (S2 320 KB, S3 512 KB, C3 400 KB, C6 512 KB, H2 256 KB).

Known gaps for these boards (must be read before testing on hardware):
- **Onboard LED**: S3, C3, C6 and H2 have an RGB (WS2812) LED on GPIO 48 or 8 (`PIN_RGB_LED`). `digitalWrite` does not drive it, so the Blink project compiles but the LED does not blink. The Phase 1 acceptance (LED blinks on pin 13) is not met for these boards. Fix needed: a Blink block variant that uses `rgbLedWrite` for RGB boards. Not done.
- S2 DevKit: the `led_pin` is 18 (`PIN_RGB_LED` in the core). Whether this board has a plain LED or an RGB LED needs checking on the board.
- H2: flash pins not verified (the chip rules say no GPIO flash pins listed); USB pins 26/27 are from memory, not from the core headers. Verify before use.
- Blocks excluded for these boards (same reasons as ESP32 DevKit): `analog_in`, `lm35` (ESP32 core has no `analogReference`; ADC is 12 bit), `servo`, `esc_servo` (AVR Servo library). `lcd_num`, `oled_text`, `tft_text` are allowed (they compiled on ESP32).
- Upload: esptool over the native USB port (USB-Serial/JTAG). Not phone-uploadable.

Compile status: Blink compiled on all 5 boards. Full 72-entry matrix per board is queued in `/tmp/queue_esp.sh` (log `/tmp/queue_esp.done`); the results land in `packages/engine/matrix_results/<board>.json`. Each board takes about 1.5–2 hours on this sandbox, so about 9 hours for all five.

# ESP8266 (NodeMCU v2, WeMos D1 mini)

Packages: `boards/esp8266_nodemcu.json`, `boards/esp8266_d1_mini.json`. Core `esp8266:esp8266` 3.1.2 installed (index `arduino.esp8266.com` added to the CLI config).

- Usable GPIO: 0–5, 12–16. GPIO 6–11 are the internal flash (excluded). GPIO 16 (D0) has no PWM and no interrupt.
- A0 is the only ADC input (10 bit). The NodeMCU/D1 mini board divides the input; the bare chip accepts 0–1.0 V.
- I2C: SDA GPIO4 (D2), SCL GPIO5 (D1). SPI: SS GPIO15 (D8), MOSI GPIO13 (D7), MISO GPIO12 (D6), SCK GPIO14 (D5). UART0: TX GPIO1, RX GPIO3.
- Limits from the compiler output: program flash 1048576 B (IROM), RAM 81920 B (DRAM and IRAM as the core reports).
- Onboard LED: GPIO2 (D4) is active-LOW. A blink program still blinks, but HIGH turns the LED off. This must be checked on the board.
- Blocks excluded: `analog_in` and `lm35` (the core has no analogReference path matching the blocks). `lcd_num`, `oled_text`, `tft_text`, `servo`, `esc_servo` were allowed and are being verified by the matrix.
- Upload: esptool over USB-serial. Not phone-uploadable.

Compile status: Blink compiled on both boards. Full matrix queued after the ESP32 queue (`/tmp/queue_esp8266.sh`, log `/tmp/queue_esp8266.done`), results in `packages/engine/matrix_results/`.

# Families not started (spec requires them; not done)

- nRF52 (Adafruit or Arduino mbed), Teensy, Renesas RA (`arduino:renesas_uno`), other STM32 series and boards, other SAMD boards, Arduino Leonardo, ATmega and ATtiny (USBasp / Arduino as ISP), 8051 and STC, MSP430, CH32V, GD32.
- Raspberry Pi and Orange Pi (SBC): the user chose Python over SSH. Requires Python code for every block (the blocks have only C++ code today) and a Python runtime. Not started.
- PIC and dsPIC: excluded by the user's instruction.
- Each family needs its own board packages, validated pins, and a full matrix (about 1.5–2 h per board on this sandbox).

# RP2040 / RP2350 (Raspberry Pi Pico, Pico 2)

Packages: `boards/rpipico.json` (FQBN `rp2040:rp2040:rpipico`), `boards/rpipico2.json` (FQBN `rp2040:rp2040:rpipico2`). Generator: `packages/engine/tools/gen_rp2040.py`. Core `rp2040:rp2040` 6.5.0 installed (arduino-pico, index added to the CLI config).

- Pin map from `variants/rpipico/pins_arduino.h` (same header for Pico 2): 27 GPIO in the package = GP0–GP22, GP25 (onboard LED, `led_pin` 25), GP26–GP28. GP23, GP24 and GP29 are internal and not in the package.
- Analog: A0–A2 = GP26–GP28 (12-bit ADC). A3 (GP29) is internal and excluded.
- Default buses (from the core header): I2C0 SDA4/SCL5, I2C1 SDA26/SCL27; SPI0 MISO16/CS17/SCK18/MOSI19, SPI1 MISO12/CS13/SCK14/MOSI15; UART0 TX0/RX1, UART1 TX8/RX9. Only the default pins are marked for each bus. Other pins can be assigned in code, but the package does not list them.
- PWM and interrupts: every GPIO in the package.
- Limits: program size from the core's default (no filesystem): 2093056 B on Pico (2 MB flash), 4186112 B on Pico 2 (4 MB flash). RAM from the datasheets: 264 KiB (RP2040, `ram_bytes` 270336) and 520 KiB (RP2350, `ram_bytes` 532480). The core's `upload.maximum_data_size` (262144 / 524288) is a picotool limit, not RAM.
- Upload: UF2. Hold BOOTSEL, copy the `.uf2` to the RPI-RP2 drive, or use picotool/Arduino IDE. Not phone-uploadable. The package says so, and gives the UF2 path as the alternative.
- Blink compiled on both: Pico 54304 B (2%), Pico 2 51548 B (1%).
- Blocks excluded: `analog_in` and `lm35`. The RP2040 core has no `analogReference()` (only `analogReadResolution()`). `lcd_num`, `oled_text`, `tft_text`, `servo`, `esc_servo` are allowed and verified by the matrix. Matrix before the full run: 74/76 valid on each board.
- Not hardware-tested. The onboard LED on both boards is a plain LED on GP25, so Blink should blink (hardware check needed).
- Power and ground pins (3V3, VBUS, VSYS, GND) are not in the package. The same applies to every other package in this project.

Compile status: full matrix queued in `/tmp/queue_rp2040.sh` (starts after `/tmp/queue_esp8266.done` QUEUE_DONE; log `/tmp/queue_rp2040.done`). Results land in `packages/engine/matrix_results/rpipico.json` and `rpipico2.json`.

# Corrections to earlier sections

- ESP8266 NodeMCU FQBN is `esp8266:esp8266:nodemcuv2` ("NodeMCU 1.0 (ESP-12E Module)"). This is correct and in the board list. The earlier note that it was missing was wrong. `esp8266:esp8266:nodemcu` is "NodeMCU 0.9 (ESP-12 Module)", a different board. Blink compiled with `nodemcuv2`: 232148 B (22%).

- Library install: the Arduino libraries used by the blocks were not installed (`Adafruit GFX Library`, `Adafruit NeoPixel`, `Adafruit SSD1306`, `Adafruit ST7735 and ST7789 Library`, `DHT sensor library`). The matrix showed `No such file` errors for `oled_text`, `tft_text`, `neopixel`, and `dht_sensor` on the first ESP32-S2 run. They are now installed. Entries that failed before the install are re-compiled by `/tmp/retry_lib_failures.py` (chained in `/tmp/finalize.sh`, log `/tmp/finalize.log`), and their `matrix_results/<board>.json` entries are replaced with the retry result. Until that runs, those entries show `compile_error`.
- ESP32 variant RGB LEDs (S3, C3, C6, H2): Blink compiles but does not blink the onboard RGB (WS2812) LED. This is a known gap in the Phase 1 Blink criterion for these boards. Not fixed yet.
- Matrix result, ESP32-S2 DevKit (`matrix_results/esp32s2_devkit.json`): 72 compiled, 4 excluded by the package (`analog_in`, `lm35`, `servo`, `esc_servo`). The 3 library blocks (`dht_sensor`, `neopixel`, `oled_text`) failed on the first run because the libraries were missing. They were re-compiled after the install and now pass (246693, 246249 and 284289 B). Not hardware-tested.

# Single-board computers (Raspberry Pi, SSH and Python), in progress
- Staging packages: `packages/engine/sbc_staging/rpi4.json`, `rpi5.json`, generated by `gen_rpi.py`. They are not in `boards/` yet, because the compile queue reads that folder and the matrix compiles C++ only.
- Pin map: 26 GPIO from the 40-pin header (same on Pi 4 and 5). PWM on BCM 12, 13, 18, 19. I2C1 BCM 2/3, UART0 BCM 14/15, SPI0 BCM 7–11. ID_SD/ID_SC are excluded.
- Upload: SSH to the board, copy `.py`, run with python3. Phone upload needs an SSH app on the same network, so `phone_uploadable` is false and the alternative is stated.
- Not done: Python code for the blocks (77 blocks have C++ only), the Orange Pi packages, and the static checks. Not hardware-tested.

## SBC Python: first step (6 blocks)
- Generator: `packages/engine/lib/src/codegen_python.dart` (`generatePython`). It writes module-level state, `setup()` and `loop()` with `global` statements, the same sample-time wrapper as C++, and a `main` loop that calls `GPIO.cleanup()` on exit. `bin/mbgen.dart` uses it when the project language is `python`.
- `ir.dart`: literals, zero values and declarations depend on the language. Expression parameters (`expr`, `exprlist`) are rejected for Python, so a block with them fails with an error and never emits C syntax.
- Python templates added to 6 blocks: `constant`, `digital_out`, `digital_in`, `math`, `comparison`, `blink`. Enum codes for `math.op`, `comparison.op` and `digital_in.pull` have Python entries. The 71 other blocks have no Python template and are refused for Python.
- `validator.dart`: Python is allowed. Python on a board with an FQBN is refused (`python_needs_sbc`), and C++ on a board without an FQBN is refused (`cpp_needs_compiler`).
- `board.dart`: flash, RAM, LED pin, and FQBN are now optional, because SBCs have none of them. `memory_note_en` shows the RAM note in the app (`app/lib/ui/board_view.dart`).
- Tests: `test/phase5_python_test.dart`, 6 tests. Checks: board package loads, validation, generated code content, `python3 -m py_compile`, and a dry run with a fake `RPi.GPIO` module. The dry run does not touch hardware.
- Not done: Python for the other 71 blocks, the Orange Pi packages, the SSH upload path in the app, and any run on a real Raspberry Pi. The RPi packages stay in `sbc_staging/` and are not in `boards/`, because the app does not offer Python yet.
- Batch 2 (Python templates, 8 more blocks): `abs`, `deadband`, `gain`, `if`, `interp`, `map`, `minmax`, `relay`. Enum codes added for `minmax.op`, `relay.active`, `interp.range`. The 14 Python-capable blocks are now `constant`, `digital_in`, `digital_out`, `blink`, `comparison`, `math`, `abs`, `deadband`, `gain`, `if`, `interp`, `map`, `minmax`, `relay`.
- Test: `test/phase5_python_blocks_test.dart` runs the chain constant → abs → gain → map → deadband → minmax → interp, plus relay, against a fake RPi.GPIO. Expected values are hand-worked: 3, 6, 60, 60, 30, 100. Relay output is LOW (unwired input defaults to False, active high). Not hardware.
- Still no Python for the other 63 blocks (state-based filters, controllers, sensors, libraries, and expression blocks).
- Batch 3 (Python templates, 7 more blocks): `unit_delay`, `hysteresis` (enum `mode`), `edge_detector` (enum `mode`), `rate_limit`, `peak_hold`, `debounce`, `timer`. Now 21 blocks have Python templates.
- Test: `test/phase5_python_batch3_test.dart`. Numeric dry run for `unit_delay`, `hysteresis`, `edge_detector`, `rate_limit`, `peak_hold` and `debounce`, with the driver changing inputs between steps. The `timer` block is compile-tested only; its delay is 1 s and the test does not wait that long. Not hardware.
- Python is still missing for 56 blocks.
- Batch 4 (Python templates, 9 more blocks): `integrator`, `low_pass`, `moving_average`, `median`, `derivative`, `pi`, `pid`, `rms`, `zero_cross` (enum `mode`). Now 30 blocks have Python templates.
- Test: `test/phase5_python_batch4_test.dart`. Numeric dry run over 6 steps; each step records all outputs and the expected sequences are worked out by hand. `pid` runs with `kd = 0`, so it matches `pi`. Not hardware.
- Not yet: `press_type` (3 outputs, multi-state), `random_num` (needs the random module), `timer` with a real delay, and the blocks with expression parameters, library blocks, or sensor drivers. 47 blocks still have no Python template.
- Full engine suite after batch 4: 352 tests, all passed.
- Batch 5 (Python templates): `press_type` (click, long press, double click), `random_num`. `timer` now has a numeric test with a real 0.2 s delay. 32 blocks have Python templates, 45 do not.
- Test: `test/phase5_python_batch5_test.dart`. Button levels per step: a single click fires at step 5, a double click at step 10, a long press (0.6 s) at step 18. The timer output is False, False, True, True, False. The random output stays in 2–5. These checks depend on wall-clock timing, with about 60 ms margin per step. Under heavy CPU load they could fail. Not hardware.
- Full engine suite: 355 tests, all passed.
- Expression translator for Python: `exprToPy` in `lib/src/expr.dart`. `buildIR` uses it for `expr` and `exprlist` parameters when the project language is `python`. The Python generator always emits `import math`, so `sin`, `cos`, `sqrt` and `exp` work. The C++ path is unchanged.
- Batch 6 (Python templates, 3 blocks): `lookup_table`, `state_space2`, `lqr2`. The nine expression blocks (EKF, MPC, observers, fuzzy) are still without Python templates. Their templates need matrix loops in Python, which are a separate piece of work.
- Test: `test/phase5_python_expr_test.dart`. The translated expressions are run in Python and agree with the Dart evaluator to 1e-9 (7 expressions). The dry run checks lookup (0, 12.5, 62.57, 100), state space (0, 1, 0.5, 0.25) and LQR (6, 255, 6, 6) per step. Not hardware.
- Full engine suite: 358 tests, all passed. `dart analyze lib bin`: no issues.

# Correction: block count and status matrix
- The project has **76** blocks (`packages/engine/blocks/*.json`). Earlier notes said 77 because the sync script counts `index.json` too. Python-capable blocks: **35 of 76**. The Raspberry Pi packages build 35 blocks, 34 have no Python template, and 7 are excluded by the block itself. Earlier counts of "45" or "41 left" should be read as 41 left.
- `packages/engine/tool_status_matrix.py` writes `STATUS_MATRIX.csv` (1292 rows: 17 boards × 76 blocks) and `STATUS_MATRIX.md`. Build and compile come from data. Engine-test is a weak signal, a name found in a test file. Hardware is "not tested" for every row.

## Python batch 7 (Raspberry Pi, static checks only; not hardware)

- Added Python templates for 13 blocks: fir, iir, kalman1d, linreg, goertzel, window_stats, filter_preset, tf_continuous, pwm, buzzer, dc_motor, servo (software PWM at 50 Hz), ultrasonic.
- `servo` now lists rpi4 and rpi5 in `boards`. Enum options of `linreg.mode`, `window_stats.mode`, and `filter_preset.ftype` got `code.python`.
- Test `test/phase5_python_batch7_test.dart`: 3/3 passed (project validation, py_compile, numeric and fake-GPIO dry run). Hand-worked values: FIR, IIR, Kalman first steps, linear regression slope and prediction, window mean, DC gain of the low-pass filter and of the transfer function, PWM duty, DC motor direction, servo duty 7.5 % at 90 degrees, buzzer start and stop, ultrasonic timeout returns -1.
- rpi4 and rpi5 now have 48 of 76 blocks buildable with Python. 28 blocks remain without a Python template (see STATUS_MATRIX.md).
- Not tested on hardware. Software PWM (RPi.GPIO) is not jitter-free; servo and ultrasonic timing on a real Pi must be checked.

## Python batches 8 and 9 (Raspberry Pi, static checks only; not hardware)

- Batch 8 (10 blocks): state_space_n, observer_n, kalman_n, lqg_n, ekf_n, fuzzy2, fuzzy2_gauss, fft_peak, madgwick, mahony. Test `test/phase5_python_batch8_test.dart` 3/3. Checks: hand-worked steps for state space, observer, Kalman, LQG and fuzzy; the EKF with a linear model equals kalman_n to 1e-9; FFT peak of a 25 Hz tone at 100 Hz sampling gives 25.0 Hz and amplitude 1.0; Madgwick and Mahony give 45.0 degrees roll after 0.5 s of 90 deg/s gyro rotation.
- Batch 9 (8 blocks): stepper, solenoid_pwm, wave_gen, seven_seg, rgb_led, buzzer_melody, lcd_num (4-bit HD44780, bit-banged), esc_servo. Test `test/phase5_python_batch9_test.dart` 3/3. Checks use a fake RPi.GPIO: stepper phase sequence, solenoid pull-in and hold duty, seven-segment pattern, RGB duty, melody frequencies, LCD text, ESC arming and pulse.
- `esc_servo` and `lcd_num` now list rpi4 and rpi5 in `boards`.
- Status of the Raspberry Pi packages (rpi4 and rpi5 are the same): 66 of 76 blocks buildable with Python.
  - Excluded by the block's own `boards` list (no Raspberry Pi version written): analog_in, lm35, oled_text, tft_text.
  - No Python template yet: dht_sensor, imu_mpu6050, neopixel, mpc_1.
  - Needs an analog input, which the Raspberry Pi does not have: ldr, ntc. An external ADC (for example MCP3008 over SPI) is needed. Not decided.
- Not hardware-tested. Software PWM on the Raspberry Pi has jitter; servo, ESC, LCD and stepper timing must be checked on a real board.
- Test change: `test/phase5_python_test.dart` had a test that expected `ekf_n` to be refused for Python. That was true only before batch 8. It is replaced by two tests: a block with no Python template (`imu_mpu6050`) is refused, and the EKF Python output is Python (no C `float` declarations or `;`).
- Full engine suite after batches 8 and 9: 368/368 passed (`/tmp/engine_full_test10.log`). `dart analyze lib bin`: no issues.

## Python batch 10 (Raspberry Pi, static checks only; not hardware)

- Raspberry Pi has no analog input. Added external **MCP3008** (10-bit SPI ADC, 8 channels) as separate board packages `rpi4_mcp3008` and `rpi5_mcp3008` (`packages/engine/sbc_staging/`, generated by `gen_rpi_mcp3008.py`). Channels CH0–CH7 are analogIn pins. Vref and VDD must be 3.3 V, because the Pi GPIO are 3.3 V only. SPI0 (BCM 7–11) is used by the ADC, so those pins are not free.
- The MCP3008 packages support every block the bare Pi supports, plus the analog blocks.
- Python templates added for 8 blocks: `analog_in`, `lm35`, `ldr`, `ntc` (spidev), `imu_mpu6050` (smbus2, I2C bus 1), `dht_sensor` (adafruit_dht), `neopixel` (rpi_ws281x), `mpc_1` (projected gradient, pure Python), and `oled_text` (luma.oled, SSD1306 over I2C) and `tft_text` (luma.lcd ST7735 over SPI, software chip-select). Every block in the registry now has a Python template.
- Reference options (`analog_in`, `lm35`, `ldr`, `ntc`): the Python path always uses the MCP3008 Vref of **3.3 V**. The 5 V and 1.1 V options apply only to the C++ path. This is a known limit: the option label is not used on the SBC.
- Board lists: `ntc`, `ldr`, `imu_mpu6050`, `dht_sensor`, `neopixel`, `mpc_1` have an empty `boards` list (= all boards). `analog_in` and `lm35` list the Arduino boards plus both MCP3008 packages. Every block list that included `rpi4`/`rpi5` also includes the `_mcp3008` variant.
- Matrix fix: `tool_status_matrix.py` now marks a block as `no <type> pin on board` when a pin parameter needs a pin type (for example analogIn) that the board does not have. The bare Pi therefore shows `ntc` and `ldr` as not buildable. Only Raspberry Pi rows changed.
- Status (matrix): rpi4 and rpi5: 72 of 76 buildable with Python. Excluded by block list: analog_in, lm35 (no ADC on the bare Pi). No analogIn pin: ntc, ldr. rpi4_mcp3008 and rpi5_mcp3008: 76 of 76 buildable.
- Library and API checks: luma.oled 3.16.0, luma.lcd 2.13.0 and luma.core 2.6.0 were downloaded and read. Confirmed: `i2c(port, address)`, `ssd1306(serial, width, height)`, `st7735(serial, width, height)`, `gpio_cs_spi(...gpio_CS=...)`. The other libraries (spidev, smbus2, adafruit_dht, rpi_ws281x) were not verified against source in this session.
- Known issues and conditions to check on hardware:
  - TFT defaults `cs`=10, `dc`=9, `rst`=8 are SPI0 pins on the Pi (MOSI, MISO, CE0). They must be changed to free GPIO. The validator does not check this yet.
  - NeoPixel on the Pi (rpi_ws281x) needs a PWM or PCM pin (BCM 12, 13, 18 or 19) and root. The `pin` default is not checked.
  - DHT on Pi 5 goes through Blinka and may fail. Check the `ok` output.
  - The OLED and TFT text uses the PIL default font, not the C++ bitmap font. Row height differs, so rows 8 px apart may overlap on the OLED.
  - Software PWM and bit-banged timing (DHT, LCD) need checks on a real board.
- Tests: `test/phase5_python_batch10_test.dart` 5/5 (validation on each board, an analog block refused on the bare Pi and accepted with the MCP3008, py_compile, numeric dry runs for the MCP3008 blocks (AIN 300, LM35 32.2581, LDR 99.3838, NTC 24.956), DHT/NeoPixel/IMU (1.0, -1.0, 100.0061), closed-loop MPC (|x0| < 0.05 after 60 steps), OLED and TFT text (fake luma and PIL)). `test/phase5_python_test.dart`: the "no Python template" test now uses a temporary copy of `imu_mpu6050` with its Python code removed.
- Full engine suite: 374/374 (`/tmp/engine_full_test13.log`). `dart analyze lib bin`: no issues. App: `flutter test` 22/22 (`/tmp/app_test10.log`). `sync_assets.sh`: 77 blocks, 15 boards, 4 project files. The SBC packages stay in `sbc_staging/` and are not synced to the app.
- Not hardware-tested.

## SPI pin warning (Python projects)

- `validate` now gives a warning, `spi_pin`, when a Python project puts a block pin on a board SPI pin (for example BCM 8–11 on the Raspberry Pi). Warnings do not block generation.
- The default TFT pins (cs=10, dc=9, rst=8) therefore produce three warnings on the Raspberry Pi. The defaults are not changed, because they are the C++ defaults. The user must choose free GPIO pins for the Python path.
- Test: `phase5_python_batch10_test.dart` (now 7 tests, all passed). Engine suite: 375/375 (`/tmp/engine_full_test14.log`). `dart analyze lib bin`: no issues. App tests: 22/22 (`/tmp/app_test11.log`).

## ESP32 matrix results (compile only; not hardware)

- Finished and read: `esp32s2_devkit` 72 compiled, 4 invalid; `esp32c3_devkit` 72 compiled, 4 invalid; `esp32c6_devkit` 72 compiled, 4 invalid. The 4 invalid are the block exclusions (analog_in, lm35, servo, esc_servo). No compile errors in these three files. Note: the S2 log `/tmp/mxq_esp32s2_devkit.log` ends at 69 compiled; the saved `matrix_results/esp32s2_devkit.json` (72) comes from the retry run and is the reference.
- Still running at the time of writing: `esp32h2_devkit`, `esp32s3_devkit` (queue `/tmp/queue_esp.sh`), plus the ESP8266 and RP2040 queues. `finalize` has not been run.
- ESP32 `servo`/`esc_servo`: the ESP32 core (`esp32:esp32`) does not include `Servo.h` (checked on disk). The STM32, ESP8266 and RP2040 cores do. Decision pending: install an ESP32-specific servo library and compile-test it on one board, or keep these two blocks excluded for ESP32. Not decided.
- WS2812 onboard LED on S3, C3, C6 and H2 is not driven by `digitalWrite`. Blink compiles but does not blink. This is still open (phase 1 acceptance not met for those boards).
- Disk at the time of writing: about 3.0 GB free of 20 GB. Each new core family needs several GB. Renesas RA, Teensy, nRF52, more STM32/SAMD, 8051, MSP430, CH32V, GD32 and the SBC matrices are not started on this basis.
- ESP32-H2 finished: 72 compiled, 4 invalid (the same four exclusions). No compile errors. Compile-only result. ESP32-S3 is now running; ESP8266 and RP2040 queues follow after it.
- ESP32-S3 finished: 72 compiled, 4 invalid (same exclusions). The ESP32 queue is done: S2, C3, C6, H2 and S3 each 72 compiled. No compile errors in any of the five. Compile-only; WS2812 Blink issue above still open for S3, C3, C6, H2.

## ESP8266 NodeMCU matrix (compile only; not hardware)

- `esp8266_nodemcu`: 74 compiled, 2 invalid (`analog_in`, `lm35`, reason `board_unsupported`). No compile errors.
- Reason for the two exclusions, checked against the core (`esp8266:esp8266` 3.1.2): the board has A0 as an analogIn pin, so this is not a missing pin. It is a list and a voltage problem. `analogReference()` in `core_esp8266_wiring_analog.cpp` accepts only `DEFAULT`; the ADC input is 0–1.0 V. The 5 V and 1.1 V options in `analog_in`/`lm35` would give wrong values. Keeping both excluded for ESP8266 is correct until a divider and a 1.0 V scaling are added. This replaces the earlier "unverified" note.
- `esp8266_d1_mini`: same result: 74 compiled, 2 invalid (`analog_in`, `lm35`), no compile errors.

## RP2040 Pico matrix (compile only; not hardware)

- `rpipico`: 74 compiled, 2 invalid (`analog_in`, `lm35`, reason `board_unsupported`). No compile errors.
- Reason, from the core `rp2040:rp2040` 6.5.0 (grep, not a compile test): the core has no `analogReference()` function. The `analog_in` C++ template calls `analogReference(...)` in setup, so it would not compile on RP2040 as written. `lm35` shares the same reference options. The Pico ADC input is 0–3.3 V with `analogReadResolution` set by the sketch. Keeping both excluded is correct until a Pico-specific template (no `analogReference`, 3.3 V scaling) is written and compile-tested. Not done.

## Compile matrix status after this round (compile only; not hardware)

- Full matrix results (no compile errors in any file): ESP32-S2, C3, C6, H2, S3 (72 compiled, 4 invalid each); ESP8266 NodeMCU and D1 mini (74 compiled, 2 invalid each); RP2040 Pico and Pico 2 (74 compiled, 2 invalid each). `finalize` ran after all queues were done; it found no `compile_error` to retry.
- Still "not run" for compile (no full matrix result file): `arduino_uno`, `arduino_nano`, `arduino_mega`, `esp32_devkit_v1`, `nano_33_iot`, `nucleo_f401re`. These need a matrix run before they can be called compiled. Not done in this round.
- Not started: Renesas RA, Teensy, nRF52, more STM32 and SAMD, 8051/STC, MSP430, CH32V, GD32, and the SBC families beyond Raspberry Pi 4/5. The disk had about 3 GB free at the last check.
- Open decisions: ESP32 `servo`/`esc_servo` (core has no `Servo.h`); WS2812 Blink for S3, C3, C6, H2; ESP8266 and RP2040 `analog_in`/`lm35` (technical reasons recorded above).
- Hardware: nothing is hardware-tested.

## Compile matrix round (compile only; not hardware)

- Arduino AVR (Uno, Nano, Mega): 76 of 76 compiled. The `servo` and `esc_servo` blocks first failed with "Servo.h: No such file". The AVR core does not include the Servo library, so `Servo` 1.3.0 was installed with `arduino-cli lib install Servo` and the two blocks were re-compiled (retry).
- Arduino Nano 33 IoT (SAMD): 74 of 76 compiled. Excluded: `analog_in`, `lm35`. Reason checked in the core (`arduino:samd` 1.8.14): `AR_INTERNAL` selects about 2.23 V and `AR_DEFAULT` about 1.65 V, not the 5 V and 1.1 V of the block options, and the C++ template uses names that the SAMD core does not define. Both stay excluded until a SAMD template is written and compile-tested.
- `lcd_num`, `oled_text`, `tft_text`: the C++ templates used `dtostrf`, which SAMD does not provide (compile error on Nano 33 IoT). The templates now use `mb_dtostrf`, a small function in the block includes with the same output (sign, integer part, rounded decimals). Re-compiled on every board that lists these blocks. The LCD test (which checks for the text `dtostrf(`) still passes because `mb_dtostrf(` contains it. An earlier version used `#if defined(ARDUINO_ARCH_SAMD)`; that broke the UNO build (Arduino's prototype generator mis-handled it), so it was removed.
- Nucleo F401RE: 75 of 76 compiled. `tft_text` is excluded: the Adafruit ST7735 library 1.12.0 includes `wiring_private.h` unless the board is one of a few named boards, and the STM32 core does not provide that header. Not fixed by a fake board define; stays excluded.
- ESP32 DevKit V1: 72 compiled, 4 excluded (analog_in, lm35, servo, esc_servo). One block (`integrator`) failed at link time with "ld terminated with signal 9" during the parallel run; a direct re-compile succeeded (transient, memory pressure).
- Transient results recorded as retries: `nucleo_f401re` `pi` (compile error without message on the parallel run; compiles on a direct run); `esp32s2_devkit` `oled_text` (same pattern; compiles on re-check).
- Matrix status now: no compile errors on any of the 16 C++ boards in `matrix_results/`. Remaining exclusions are the ones listed above, each with a recorded reason.
- Still open: ESP32 `servo`/`esc_servo` (the Arduino `Servo` library 1.3.0 is for AVR and similar cores; ESP32 needs its own library or stays excluded); WS2812 Blink for S3, C3, C6, H2; SAMD template for `analog_in`/`lm35`; RP2040 `analog_in`/`lm35` template (no `analogReference` in core).
- Not started: Renesas RA, Teensy, nRF52, more STM32 and SAMD, 8051/STC, MSP430, CH32V, GD32, and SBC families beyond Raspberry Pi 4 and 5.
- Engine suite: 375/375 (`/tmp/engine_full_test16.log`). `dart analyze lib bin`: no issues. App tests: 22/22 (`/tmp/app_test12.log`). `sync_assets.sh`: 77 blocks, 15 boards, 4 project files.
- Not hardware-tested.
