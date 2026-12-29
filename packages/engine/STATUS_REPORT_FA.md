# گزارش وضعیت بلاک‌ها و بردها

این گزارش از `STATUS_MATRIX.csv` و نتیجه‌های تست‌ها ساخته شده است. «ساخته‌شده» یعنی کد تولیدشده کامپایل شده است؛ تست سخت‌افزاری برای هیچ ترکیبی انجام نشده است.

## خلاصه

- بلاک‌ها: 76، همه با نام در تست‌های موتور آمده‌اند (تست‌های `test/*.dart`).
- بردهای C++ (AVR، ARM، ESP، RP2040): 15؛ ترکیب‌های کامپایل‌شده: 1129 از 1140.
- بردهای Raspberry Pi (Python): 4؛ تولید کد و `py_compile` برای بلاک‌های مجاز پاس شده؛ کامپایلر ندارد.
- تست سخت‌افزاری: هیچ‌کدام انجام نشده.

## بردها

| برد | بلاک‌های کامپایل‌شده | خارج از فهرست یا ناسازگار |
|---|---|---|
| Arduino Mega 2560 (ATmega2560) (`arduino_mega`) | 76 از 76 | — |
| Arduino Nano (ATmega328P) (`arduino_nano`) | 76 از 76 | — |
| Arduino Uno (ATmega328P) (`arduino_uno`) | 76 از 76 | — |
| ESP32 DevKit V1 (ESP-WROOM-32) (`esp32_devkit_v1`) | 76 از 76 | — |
| ESP32-C3 generic dev module (`esp32c3_devkit`) | 76 از 76 | — |
| ESP32-C6 generic dev module (`esp32c6_devkit`) | 76 از 76 | — |
| ESP32-H2 generic dev module (`esp32h2_devkit`) | 76 از 76 | — |
| ESP32-S2 generic dev module (`esp32s2_devkit`) | 76 از 76 | — |
| ESP32-S3 generic dev module (`esp32s3_devkit`) | 76 از 76 | — |
| LOLIN (WeMos) D1 mini (`esp8266_d1_mini`) | 74 از 76 | analog_in, lm35 |
| NodeMCU v2 (ESP-12E) (`esp8266_nodemcu`) | 74 از 76 | analog_in, lm35 |
| Arduino Nano 33 IoT (SAMD21, 3.3 V) (`nano_33_iot`) | 74 از 76 | analog_in, lm35 |
| STM32 Nucleo-64 F401RE (STM32F401RET6) (`nucleo_f401re`) | 75 از 76 | tft_text |
| Raspberry Pi Pico (RP2040) (`rpipico`) | 74 از 76 | analog_in, lm35 |
| Raspberry Pi Pico 2 (RP2350) (`rpipico2`) | 74 از 76 | analog_in, lm35 |
| Raspberry Pi 4 Model B (`rpi4`) | Python: 72 از 76 | analog_in, ldr, lm35, ntc |
| Raspberry Pi 4 Model B + MCP3008 ADC (`rpi4_mcp3008`) | Python: 76 از 76 | — |
| Raspberry Pi 5 (`rpi5`) | Python: 72 از 76 | analog_in, ldr, lm35, ntc |
| Raspberry Pi 5 + MCP3008 ADC (`rpi5_mcp3008`) | Python: 76 از 76 | — |

یادداشت: «خارج از فهرست» یعنی بلاک برای آن برد تعریف نشده است، نه خطای کامپایل. برای Raspberry Pi پایه (بدون MCP3008) بلاک‌های `analog_in`، `ldr`، `lm35` و `ntc` به‌دلیل نداشتن ورودی آنالوگ روی برد نیستند؛ نسخهٔ MCP3008 آن‌ها موجود است. تنها خطای واقعی کامپایل `tft_text` روی Nucleo F401RE است (کتابخانهٔ ST7735 فایل `wiring_private.h` را می‌خواهد که هستهٔ STM32 ندارد).

## بلاک‌ها

ستون «بررسی خروجی در شبیه‌ساز»: «بله» یعنی یک تست با `valueOf` یا `closeTo` مقدار خروجی بلاک را بررسی می‌کند. «خیر» برای بلاک‌هایی است که خروجی فیزیکی دارند؛ پوشش آن‌ها با تست‌های تولید کد است (فایل‌های `phase3_*` و `phase5_python_*`).

| بلاک | بررسی خروجی در شبیه‌ساز | در فایل‌های تست | کامپایل روی بردهای C++ | تست سخت‌افزار |
|---|---|---|---|---|
| `abs` | بله | engine_test.dart, phase5_python_blocks_test.dart, simulator_test.dart | 15 از 15 | انجام نشده |
| `analog_in` | بله | engine_test.dart, phase3_ekf_test.dart, phase3_esc_test.dart … | 10 از 15 | انجام نشده |
| `blink` | خیر | engine_test.dart, phase4_boards2_test.dart, phase4_boards_test.dart … | 15 از 15 | انجام نشده |
| `buzzer` | خیر | phase3_group15_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `buzzer_melody` | بله | phase3_melody_test.dart, phase5_python_batch9_test.dart | 15 از 15 | انجام نشده |
| `comparison` | بله | engine_test.dart, simulator_test.dart | 15 از 15 | انجام نشده |
| `constant` | بله | engine_test.dart, phase3_fft_test.dart, phase3_goertzel_test.dart … | 15 از 15 | انجام نشده |
| `dc_motor` | بله | phase3_group2_test.dart, phase5_python_all_blocks_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `deadband` | بله | phase3_group4_test.dart, phase5_python_blocks_test.dart | 15 از 15 | انجام نشده |
| `debounce` | بله | phase3_group10_test.dart, phase5_python_batch3_test.dart | 15 از 15 | انجام نشده |
| `derivative` | بله | phase3_group12_test.dart, phase5_python_batch4_test.dart | 15 از 15 | انجام نشده |
| `dht_sensor` | بله | phase3_libs_test.dart, phase5_python_batch10_test.dart | 15 از 15 | انجام نشده |
| `digital_in` | بله | engine_test.dart, phase3_esc_test.dart, phase3_group10_test.dart … | 15 از 15 | انجام نشده |
| `digital_out` | بله | engine_test.dart, phase5_python_test.dart, simulator_test.dart | 15 از 15 | انجام نشده |
| `edge_detector` | بله | phase3_group3_test.dart, phase5_python_batch3_test.dart | 15 از 15 | انجام نشده |
| `ekf_n` | بله | phase3_ekf_test.dart, phase5_python_batch8_test.dart, phase5_python_test.dart | 15 از 15 | انجام نشده |
| `esc_servo` | بله | phase3_esc_test.dart, phase5_python_batch9_test.dart | 15 از 15 | انجام نشده |
| `fft_peak` | بله | phase3_fft_test.dart, phase5_python_batch8_test.dart | 15 از 15 | انجام نشده |
| `filter_preset` | بله | phase3_group8_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `fir` | بله | phase3_group6_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `fuzzy2` | بله | phase3_fuzzy_test.dart, phase5_python_batch8_test.dart | 15 از 15 | انجام نشده |
| `fuzzy2_gauss` | بله | phase3_fuzzy_gauss_test.dart, phase5_python_batch8_test.dart | 15 از 15 | انجام نشده |
| `gain` | بله | engine_test.dart, phase3_group12_test.dart, phase5_python_batch4_test.dart … | 15 از 15 | انجام نشده |
| `goertzel` | بله | phase3_goertzel_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `hysteresis` | بله | phase3_group1_test.dart, phase5_python_batch3_test.dart | 15 از 15 | انجام نشده |
| `if` | بله | engine_test.dart, simulator_test.dart | 15 از 15 | انجام نشده |
| `iir` | بله | phase3_group6_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `imu_mpu6050` | بله | phase3_imu_test.dart, phase5_python_batch10_test.dart, phase5_python_test.dart | 15 از 15 | انجام نشده |
| `integrator` | بله | phase3_group11_test.dart, phase5_python_batch4_test.dart | 15 از 15 | انجام نشده |
| `interp` | بله | phase3_group9_test.dart, phase5_python_blocks_test.dart | 15 از 15 | انجام نشده |
| `kalman1d` | بله | phase3_group10_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `kalman_n` | بله | phase3_kalman_n_test.dart, phase5_python_batch8_test.dart | 15 از 15 | انجام نشده |
| `lcd_num` | خیر | phase3_lcd_test.dart, phase5_python_batch9_test.dart | 15 از 15 | انجام نشده |
| `ldr` | بله | phase3_group13_test.dart, phase5_python_all_blocks_test.dart, phase5_python_batch10_test.dart | 15 از 15 | انجام نشده |
| `linreg` | بله | phase3_group9_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `lm35` | بله | engine_test.dart, phase4_nano33_test.dart, phase5_python_batch10_test.dart … | 10 از 15 | انجام نشده |
| `lookup_table` | بله | phase3_lookup_test.dart, phase5_python_expr_test.dart | 15 از 15 | انجام نشده |
| `low_pass` | بله | phase3_group3_test.dart, phase5_python_batch4_test.dart | 15 از 15 | انجام نشده |
| `lqg_n` | بله | phase3_lqg_test.dart, phase5_python_batch8_test.dart | 15 از 15 | انجام نشده |
| `lqr2` | بله | phase3_group14_test.dart, phase5_python_expr_test.dart | 15 از 15 | انجام نشده |
| `madgwick` | بله | phase3_madgwick_test.dart, phase5_python_batch8_test.dart | 15 از 15 | انجام نشده |
| `mahony` | بله | phase3_imu_test.dart, phase3_mahony_test.dart, phase5_python_batch8_test.dart | 15 از 15 | انجام نشده |
| `map` | بله | engine_test.dart, phase5_python_blocks_test.dart, simulator_test.dart | 15 از 15 | انجام نشده |
| `math` | بله | engine_test.dart, phase5_python_test.dart, simulator_test.dart | 15 از 15 | انجام نشده |
| `median` | بله | phase3_group5_test.dart, phase5_python_batch4_test.dart | 15 از 15 | انجام نشده |
| `minmax` | بله | engine_test.dart, phase5_python_blocks_test.dart, simulator_test.dart | 15 از 15 | انجام نشده |
| `moving_average` | بله | phase3_group2_test.dart, phase5_python_batch4_test.dart | 15 از 15 | انجام نشده |
| `mpc_1` | بله | phase3_mpc_test.dart, phase5_python_batch10_test.dart | 15 از 15 | انجام نشده |
| `neopixel` | خیر | phase3_libs_test.dart, phase5_python_batch10_test.dart | 15 از 15 | انجام نشده |
| `ntc` | بله | phase3_group13_test.dart, phase5_python_all_blocks_test.dart, phase5_python_batch10_test.dart | 15 از 15 | انجام نشده |
| `observer_n` | بله | phase3_observer_test.dart, phase5_python_batch8_test.dart | 15 از 15 | انجام نشده |
| `oled_text` | خیر | phase3_libs_test.dart, phase5_python_batch10_test.dart | 15 از 15 | انجام نشده |
| `peak_hold` | بله | phase3_group4_test.dart, phase5_python_batch3_test.dart | 15 از 15 | انجام نشده |
| `pi` | بله | phase3_group5_test.dart, phase5_python_batch4_test.dart | 15 از 15 | انجام نشده |
| `pid` | بله | phase3_group1_test.dart, phase5_python_batch4_test.dart | 15 از 15 | انجام نشده |
| `press_type` | بله | phase3_group11_test.dart, phase5_python_batch5_test.dart | 15 از 15 | انجام نشده |
| `pwm` | بله | engine_test.dart, phase4_boards_test.dart, phase4_remap_test.dart … | 15 از 15 | انجام نشده |
| `random_num` | بله | phase3_group9_test.dart, phase5_python_batch5_test.dart | 15 از 15 | انجام نشده |
| `rate_limit` | بله | phase3_group11_test.dart, phase5_python_batch3_test.dart | 15 از 15 | انجام نشده |
| `relay` | خیر | phase3_group1_test.dart, phase5_python_blocks_test.dart | 15 از 15 | انجام نشده |
| `rgb_led` | بله | phase3_group15_test.dart, phase5_python_batch9_test.dart | 15 از 15 | انجام نشده |
| `rms` | بله | phase3_group4_test.dart, phase5_python_batch4_test.dart | 15 از 15 | انجام نشده |
| `servo` | خیر | phase3_group1_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `seven_seg` | خیر | phase3_group15_test.dart, phase5_python_batch9_test.dart | 15 از 15 | انجام نشده |
| `solenoid_pwm` | بله | phase3_solenoid_test.dart, phase5_python_batch9_test.dart | 15 از 15 | انجام نشده |
| `state_space2` | بله | phase3_group12_test.dart, phase3_state_space_n_test.dart, phase5_python_expr_test.dart | 15 از 15 | انجام نشده |
| `state_space_n` | بله | phase3_observer_test.dart, phase3_state_space_n_test.dart, phase5_python_batch8_test.dart | 15 از 15 | انجام نشده |
| `stepper` | بله | phase3_group15_test.dart, phase5_python_batch9_test.dart | 15 از 15 | انجام نشده |
| `tf_continuous` | بله | phase3_group14_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `tft_text` | خیر | phase3_libs_test.dart, phase5_python_batch10_test.dart | 14 از 15 | انجام نشده |
| `timer` | بله | engine_test.dart, phase5_python_batch3_test.dart, phase5_python_batch5_test.dart … | 15 از 15 | انجام نشده |
| `ultrasonic` | بله | phase3_group2_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `unit_delay` | بله | phase3_group11_test.dart, phase5_python_batch3_test.dart | 15 از 15 | انجام نشده |
| `wave_gen` | بله | phase3_fft_test.dart, phase3_goertzel_test.dart, phase3_group3_test.dart … | 15 از 15 | انجام نشده |
| `window_stats` | بله | phase3_group7_test.dart, phase5_python_batch7_test.dart | 15 از 15 | انجام نشده |
| `zero_cross` | بله | phase3_group5_test.dart, phase5_python_batch4_test.dart | 15 از 15 | انجام نشده |

## جمع‌بندی پوشش شبیه‌ساز

- 67 بلاک از 76 خروجی‌شان در شبیه‌ساز با مقدار عددی بررسی شده است.
- 9 بلاک (خروجی فیزیکی) با تست تولید کد پوشش دارند.
- این بررسی بر پایهٔ نزدیکی نام بلاک و دستور `expect` در فایل‌های تست است، نه اجرای ابزار پوشش کد. بنابراین عدد دقیق پوشش خط‌به‌خط نیست.

## پوشش کد (خط‌به‌خط) با `dart test --coverage`

- کل کتابخانهٔ موتور: **2148 از 2208 خط (97.3٪)**.
- شبیه‌ساز (`simulator.dart`): 98.8٪؛ همهٔ ۳۲ برچسب `case` شبیه‌ساز اجرا شده‌اند.
- تولید کد C++ و Python: 100٪. `model.dart`: 100٪ (بعد از افزودن `test/model_coverage_test.dart`).
- کمترین پوشش: `listparam.dart` (78.6٪) و `template.dart` (77.8٪).
- این عدد خط‌به‌خط است، نه بلاک‌به‌بلاک. چون رفتار بلاک‌ها در داده (JSON) است، پوشش هر بلاک با تست‌های مقداری (بخش بالا) سنجیده می‌شود.
