// MicroBlock generated code. Do not edit by hand: change the blocks instead.
// Board: Arduino Uno (ATmega328P)
// Blocks are marked with "@block <id>" so the code view can link back to them.

// @block btn
bool btn_value = false;
unsigned long btn_t = 0;
// @block sel
float sel_out = 0.0;
// @block scale
float scale_out = 0.0;

void setup() {
  // @block btn
  pinMode(2, INPUT_PULLUP);
}

void loop() {
  // @block btn
  if ((unsigned long)(millis() - btn_t) >= 10UL) {
    btn_t = millis();
    btn_value = (digitalRead(2) == HIGH);
  }
  // @block sel
  sel_out = (btn_value) ? (5.0) : (2.0);
  // @block scale
  scale_out = (sel_out * 1.5);
}
