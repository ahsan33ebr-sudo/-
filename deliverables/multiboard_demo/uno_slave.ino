// MicroBlock generated code. Do not edit by hand: change the blocks instead.
// Board: Arduino Uno (ATmega328P)
// Blocks are marked with "@block <id>" so the code view can link back to them.

// @block sens
int sens_value = 0;
unsigned long sens_t = 0;
// @block tx_sens
unsigned long tx_sens_t = 0;
// @block rx_spd
float rx_spd_value = 0.0;
// @block motor
unsigned long motor_t = 0;
// @block rx_cmd
String rx_cmd_value = "";
// @block is_run
bool is_run_out = false;
// @block enable
unsigned long enable_t = 0;

// ---- multi-board link runtime (generated; do not edit) ----
#include <string.h>
#include <Wire.h>
struct MbChan { const char* name; bool isNum; float n; String s; };
static MbChan mb_rx_tbl[] = {
  {"SPD", true, 0.0f, String("")},
  {"CMD", false, 0.0f, String("")},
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
#define MB_I2C_SDA 0
#define MB_I2C_SCL 0
static String mb_out;
static void mb_tx_i2c(const char* ch, String v, int addr) {
  (void)addr; mb_out += String(ch) + "|" + v + "\n";
  if (mb_out.length() > 200) mb_out = mb_out.substring(mb_out.length() - 200);
}
static void mb_on_req() {
  int n = mb_out.length() < 32 ? (int)mb_out.length() : 32;
  Wire.write((const uint8_t*)mb_out.c_str(), (size_t)n); mb_out.remove(0, n);
}
static void mb_on_i2c(int n) {
  (void)n; while (Wire.available()) { char c = (char)Wire.read(); if (c != '\r') mb_linebuf += c; }
}
static void mb_begin() {
#if defined(ESP32)
  Wire.begin(8, MB_I2C_SDA, MB_I2C_SCL);
#elif defined(ARDUINO_ARCH_RP2040)
  Wire.setSDA(MB_I2C_SDA); Wire.setSCL(MB_I2C_SCL);
  Wire.begin(8);
#else
  Wire.begin(8);
#endif
  Wire.onReceive(mb_on_i2c);
  Wire.onRequest(mb_on_req);
}
static void mb_poll() {
  mb_pump();
}
// ---- end of link runtime ----

void setup() {
  mb_begin();
  // @block sens
  #if defined(ARDUINO_ARCH_ESP32)
  analogReadResolution(12);
  #else
  analogReference(DEFAULT);
  #endif
  // @block motor
  pinMode(9, OUTPUT);
  // @block enable
  pinMode(8, OUTPUT);
}

void loop() {
  mb_poll();
  // @block sens
  if ((unsigned long)(millis() - sens_t) >= 10UL) {
    sens_t = millis();
    { long s_ = 0; for (int i = 0; i < 1; i++) { s_ += analogRead(0); } sens_value = (int)(s_ / 1); }
  }
  // @block tx_sens
  { if ((millis() - tx_sens_t) >= (unsigned long)100) { tx_sens_t = millis(); mb_tx_i2c("SENS", String(sens_value), 8); } }
  // @block rx_spd
  rx_spd_value = mb_rx_num("SPD");
  // @block motor
  if ((unsigned long)(millis() - motor_t) >= 10UL) {
    motor_t = millis();
    { float d_ = rx_spd_value; if (d_ < 0.0) { d_ = 0.0; } if (d_ > 100.0) { d_ = 100.0; } analogWrite(9, (int)(d_ * 255.0 / 100.0)); }
  }
  // @block rx_cmd
  rx_cmd_value = mb_rx_str("CMD");
  // @block is_run
  is_run_out = (String(rx_cmd_value) == String("RUN"));
  // @block enable
  if ((unsigned long)(millis() - enable_t) >= 10UL) {
    enable_t = millis();
    digitalWrite(8, (is_run_out) ? HIGH : LOW);
  }
}
