// MicroBlock generated code. Do not edit by hand: change the blocks instead.
// Board: Arduino Uno (ATmega328P)
// Blocks are marked with "@block <id>" so the code view can link back to them.

// @block blink1
bool blink1_state = false;
unsigned long blink1_t = 0;

void setup() {
  // @block blink1
  pinMode(13, OUTPUT);
}

void loop() {
  // @block blink1
  if ((millis() - blink1_t) >= (blink1_state ? (unsigned long)(1000.0 / 1.0 * 50.0 / 100.0) : (unsigned long)(1000.0 / 1.0 * (100.0 - 50.0) / 100.0))) { blink1_t = millis(); blink1_state = !blink1_state; digitalWrite(13, blink1_state ? HIGH : LOW); }
}
