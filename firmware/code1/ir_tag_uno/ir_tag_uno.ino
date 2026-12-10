const int IR_PIN = 11;
const int LED_PIN = 13;

void carrier(bool on) {
  if (on) {
    TCCR2A = _BV(COM2A0) | _BV(WGM21);
    TCCR2B = _BV(CS21);
  } else {
    TCCR2A = _BV(WGM21);
    PORTB &= ~_BV(PB3);
  }
}

void setup() {
  pinMode(IR_PIN, OUTPUT);
  pinMode(LED_PIN, OUTPUT);
  OCR2A = 25;
  carrier(false);
}

void loop() {
  static uint8_t frames = 0;
  for (int i = 0; i < 8; i++) {
    carrier(true);
    delayMicroseconds(600);
    carrier(false);
    delayMicroseconds(600);
  }
  delay(20);
  if (++frames >= 15) {
    frames = 0;
    digitalWrite(LED_PIN, !digitalRead(LED_PIN));
  }
}
