// ---------------------------------------------------------------------
// Driving: drive commands from ESP32 #2 (UART) -> L298N.
//
//  UART line (115200 baud, from GPIO 17 of ESP32 #2 to GPIO 34 here):
//      M,<left>,<right>*<CS>\n        left/right = -255..255, CS = 2 hex digits
//  CS = XOR of every character from 'M' up to (not including) '*'.
//  The same line without "*CS" is accepted on the USB serial (bench test).
//
//  Fail-safe: no valid command for DRIVE_TIMEOUT_MS -> motors stop.
//  Speed ramp: accelerating is gradual, stopping is immediate.
// ---------------------------------------------------------------------

#if ENABLE_MOTORS

// Parses "M,<l>,<r>" with an optional "*CS". Returns false for anything else.
bool parseDriveLine(const char* s, bool needChecksum, int& l, int& r) {
  if (s[0] != 'M' || s[1] != ',') return false;
  const char* star = strchr(s, '*');
  size_t bodyLen = star ? (size_t)(star - s) : strlen(s);
  if (star) {
    uint8_t cs = 0;
    for (size_t i = 0; i < bodyLen; i++) cs ^= (uint8_t)s[i];
    char* end;
    long given = strtol(star + 1, &end, 16);
    if (end == star + 1 || cs != (uint8_t)given) return false;
  } else if (needChecksum) {
    return false;
  }
  char body[32];
  if (bodyLen >= sizeof(body)) return false;
  memcpy(body, s, bodyLen);
  body[bodyLen] = 0;
  char* p1 = body + 2;
  char* end1;
  long a = strtol(p1, &end1, 10);
  if (end1 == p1 || *end1 != ',') return false;
  char* p2 = end1 + 1;
  char* end2;
  long b = strtol(p2, &end2, 10);
  if (end2 == p2 || *end2 != 0) return false;
  if (a < -255 || a > 255 || b < -255 || b > 255) return false;
  l = (int)a;
  r = (int)b;
  return true;
}

void setDriveCommand(int l, int r) {
  driveTargetL = l;
  driveTargetR = r;
  driveLastCmd = millis();
  if (driveFailsafe) {
    driveFailsafe = false;
    DBG("Drive: commands received\n");
  }
}

// value -255..255 -> direction pins + PWM duty on the enable pin
static void motorWrite(int pinIn1, int pinIn2, int pinEn, int value, bool invert) {
  if (invert) value = -value;
  int mag = abs(value);
  if (mag < MOTOR_DEADBAND) {
    digitalWrite(pinIn1, LOW);
    digitalWrite(pinIn2, LOW);
    ledcWrite(pinEn, 0);
    return;
  }
  if (mag > 255) mag = 255;
  int duty = MOTOR_MIN_DUTY + (mag * (255 - MOTOR_MIN_DUTY)) / 255;   // minimum duty overcomes friction
  digitalWrite(pinIn1, value > 0 ? HIGH : LOW);
  digitalWrite(pinIn2, value > 0 ? LOW : HIGH);
  ledcWrite(pinEn, duty);
}

static int rampTo(int cur, int target) {
  if (target == 0) return 0;                                  // stop at once
  if (cur != 0 && ((cur > 0) != (target > 0))) return 0;      // reversing: stop first
  int step = (abs(target) > abs(cur)) ? MOTOR_RAMP_UP : MOTOR_RAMP_DOWN;
  if (target > cur) return min(target, cur + step);
  return max(target, cur - step);
}

void motorApply() {
#if SWAP_SIDES
  motorWrite(PIN_IN1, PIN_IN2, PIN_ENA, driveCurR, INVERT_LEFT);
  motorWrite(PIN_IN3, PIN_IN4, PIN_ENB, driveCurL, INVERT_RIGHT);
#else
  motorWrite(PIN_IN1, PIN_IN2, PIN_ENA, driveCurL, INVERT_LEFT);
  motorWrite(PIN_IN3, PIN_IN4, PIN_ENB, driveCurR, INVERT_RIGHT);
#endif
}

void motorBegin() {
  pinMode(PIN_IN1, OUTPUT); pinMode(PIN_IN2, OUTPUT);
  pinMode(PIN_IN3, OUTPUT); pinMode(PIN_IN4, OUTPUT);
  digitalWrite(PIN_IN1, LOW); digitalWrite(PIN_IN2, LOW);
  digitalWrite(PIN_IN3, LOW); digitalWrite(PIN_IN4, LOW);
  bool a = ledcAttach(PIN_ENA, MOTOR_PWM_HZ, 8);
  bool b = ledcAttach(PIN_ENB, MOTOR_PWM_HZ, 8);
  if (!a || !b) Serial.println("Motors: LEDC attach FAILED");
  ledcWrite(PIN_ENA, 0);
  ledcWrite(PIN_ENB, 0);
  // GPIO 34 is input only: RX only, no TX pin
  Serial2.begin(115200, SERIAL_8N1, PIN_UART_RX, -1);
  driveLastCmd = millis();
  Serial.println("Motors: ready (stop if no command for 300 ms). Link: ESP32 #2 GPIO17 -> GPIO34.");
}

void driveLoop() {
  // ---- UART from ESP32 #2 ----
  while (Serial2.available()) {
    char ch = (char)Serial2.read();
    if (ch == '\r') continue;
    if (ch == '\n') {
      uartBuf[uartLen] = 0;
      uartLen = 0;
      int l, r;
      if (parseDriveLine(uartBuf, DRIVE_REQUIRE_CHECKSUM, l, r)) setDriveCommand(l, r);
      else if (uartBuf[0] != 0) DBG("Drive: bad line ignored: %s\n", uartBuf);
    } else if (uartLen < (int)sizeof(uartBuf) - 1) {
      uartBuf[uartLen++] = ch;
    } else {
      uartLen = 0;                                            // garbage: start again
    }
  }

  uint32_t now = millis();
  // ---- fail-safe ----
  if (now - driveLastCmd > DRIVE_TIMEOUT_MS) {
    if (!driveFailsafe) {
      driveFailsafe = true;
      DBG("Drive: no command for %lu ms -> STOP\n", (unsigned long)DRIVE_TIMEOUT_MS);
    }
    driveTargetL = driveTargetR = 0;
  }

  // ---- ramp + outputs ----
  if (now - driveLastStep >= MOTOR_STEP_MS) {
    driveLastStep = now;
    int nl = rampTo(driveCurL, driveTargetL);
    int nr = rampTo(driveCurR, driveTargetR);
    if (nl != driveCurL || nr != driveCurR) {
      driveCurL = nl;
      driveCurR = nr;
      motorApply();
    }
  }
}

#else  // ---------------- motors disabled ----------------

bool parseDriveLine(const char* s, bool needChecksum, int& l, int& r) { return false; }
void setDriveCommand(int l, int r) {}
void motorBegin() {}
void driveLoop() {}

#endif
