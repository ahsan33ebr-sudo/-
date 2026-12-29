// MicroBlock generated code. Do not edit by hand: change the blocks instead.
// Board: Arduino Uno (ATmega328P)
// Blocks are marked with "@block <id>" so the code view can link back to them.

// @block temp
float temp_celsius = 0.0;
unsigned long temp_t = 0;
// @block hot
bool hot_out = false;
// @block fan
unsigned long fan_t = 0;

void setup() {
  // @block temp
  analogReference(INTERNAL);
  // @block fan
  pinMode(8, OUTPUT);
}

void loop() {
  // @block temp
  if ((unsigned long)(millis() - temp_t) >= 500UL) {
    temp_t = millis();
    { long s_ = 0; for (int i = 0; i < 8; i++) { s_ += analogRead(0); } float v_ = ((float)s_ / 8) * 1.1 / 1023.0; temp_celsius = v_ * 100.0; }
  }
  // @block hot
  hot_out = (temp_celsius > 30.0);
  // @block fan
  if ((unsigned long)(millis() - fan_t) >= 100UL) {
    fan_t = millis();
    digitalWrite(8, (hot_out) ? HIGH : LOW);
  }
}
