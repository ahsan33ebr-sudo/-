// MicroBlock generated code. Do not edit by hand: change the blocks instead.
// Board: ESP32 DevKit V1 (ESP-WROOM-32)
// Blocks are marked with "@block <id>" so the code view can link back to them.

// @block rx_sens
float rx_sens_value = 0.0;
// @block avg
float avg_out = 0.0;
unsigned long avg_t = 0;
float avg_buf[8] = {0};
int avg_idx = 0;
float avg_sum = 0.0;
// @block tx_spd
unsigned long tx_spd_t = 0;
// @block run_txt
String run_txt_value = "";
// @block tx_cmd
unsigned long tx_cmd_t = 0;

// ---- multi-board link runtime (generated; do not edit) ----
#include <string.h>
#include <Wire.h>
struct MbChan { const char* name; bool isNum; float n; String s; };
static MbChan mb_rx_tbl[] = {
  {"SENS", true, 0.0f, String("")},
  {nullptr, false, 0.0f, String("")}
};
static String mb_linebuf;
static MbChan* mb_find(const char* ch) {
  for (MbChan* c = mb_rx_tbl; c->name; ++c) { if (strcmp(c->name, ch) == 0) return c; }
  return nullptr;
}
float mb_rx_num(const char* ch) { MbChan* c = mb_find(ch); return c ? c->n : 0.0f; }
String mb_rx_str(const char* ch) { MbChan* c = mb_find(ch); return c ? c->s : String(""); }
static void mb_on_line(String line) {
  line.trim(); int p = line.indexOf('|'); if (p < 0) return;
  MbChan* c = mb_find(line.substring(0, p).c_str()); if (!c) return;
  String v = line.substring(p + 1);
  if (c->isNum) c->n = v.toFloat(); else c->s = v;
}
static void mb_pump() {
  int nl; while ((nl = mb_linebuf.indexOf('\n')) >= 0) { mb_on_line(mb_linebuf.substring(0, nl)); mb_linebuf.remove(0, nl + 1); }
}
#define MB_I2C_SDA 21
#define MB_I2C_SCL 22
static void mb_tx_i2c(const char* ch, String v, int addr) {
  String f = String(ch) + "|" + v + "\n";
  for (unsigned int i = 0; i < f.length(); i += 28) {
    Wire.beginTransmission(addr); Wire.print(f.substring(i, i + 28)); Wire.endTransmission();
  }
}
static unsigned long mb_last_poll = 0;
static void mb_poll_i2c() {
  if (millis() - mb_last_poll < 50) return;
  mb_last_poll = millis();
  Wire.requestFrom((uint8_t)8, (uint8_t)32);
  while (Wire.available()) { char c = (char)Wire.read(); if (c != '\r') mb_linebuf += c; }
}
static void mb_begin() {
#if defined(ESP32)
  Wire.begin(MB_I2C_SDA, MB_I2C_SCL);
#elif defined(ARDUINO_ARCH_RP2040)
  Wire.setSDA(MB_I2C_SDA); Wire.setSCL(MB_I2C_SCL);
  Wire.begin();
#else
  Wire.begin();
#endif
}
static void mb_poll() {
  mb_poll_i2c();
  mb_pump();
}
// ---- end of link runtime ----

void setup() {
  mb_begin();
  // @block run_txt
  run_txt_value = "RUN";
}

void loop() {
  mb_poll();
  // @block rx_sens
  rx_sens_value = mb_rx_num("SENS");
  // @block avg
  if ((unsigned long)(millis() - avg_t) >= 50UL) {
    avg_t = millis();
    { avg_sum -= avg_buf[avg_idx]; avg_buf[avg_idx] = rx_sens_value; avg_sum += rx_sens_value; avg_idx = (avg_idx + 1) % 8; avg_out = avg_sum / 8.0; }
  }
  // @block tx_spd
  { if ((millis() - tx_spd_t) >= (unsigned long)100) { tx_spd_t = millis(); mb_tx_i2c("SPD", String(avg_out), 8); } }
  // @block tx_cmd
  { if ((millis() - tx_cmd_t) >= (unsigned long)200) { tx_cmd_t = millis(); mb_tx_i2c("CMD", run_txt_value, 8); } }
}
