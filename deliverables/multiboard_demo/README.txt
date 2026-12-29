MicroBlock - ESP32 + Arduino UNO multi-board demo (two-way I2C)
========================================================

Files
-----
esp32_master.ino  ESP32 (I2C master): reads SENS from the UNO, smooths it, writes SPD every 100 ms, and sends the command "RUN" every 200 ms.


Wiring (I2C, both boards)
-------------------------
  ESP32 GPIO21 (SDA) <-> UNO A4 (SDA)
  ESP32 GPIO22 (SCL) <-> UNO A5 (SCL)
  GND must be common.
  Level shift: ESP32 is 3.3 V, UNO is 5 V. I2C pull-ups must go to 3.3 V on the ESP32 side
  (use a level shifter for SDA and SCL).

Upload
------
Arduino IDE: put each .ino in a folder with the same name, then upload it to its board.
Board: ESP32 Dev Module / Arduino UNO.

Notes
-----
- Frames are text lines "CHANNEL|value". Channel names: A-Z and 0-9, up to 8 characters.
- I2C sends at most 28 bytes per transfer; the slave appends bytes to a line buffer.
- UART links are refused on UNO, Nano, Mega, ESP8266 and on ESP32 GPIO1/GPIO3 (USB serial pins).
- I2C pair rule: one master and one slave. The slave answers the master's reads (requestFrom) from an outgoing buffer.
- The master polls the slave every 50 ms, so values arrive with that delay plus the send period.
- Generated sketches include a small link runtime. Do not edit it by hand; change the blocks instead.
