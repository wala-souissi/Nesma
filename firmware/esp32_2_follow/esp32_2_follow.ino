#include <Arduino.h>
#include "driver/gpio.h"
#include "config.h"
#if USE_VL53L0X
  #include <VL53L0X.h>
  #include "softwire.h"
  VL53L0X lox;
  SoftWire frontBus(PIN_SDA, PIN_SCL);
#endif

enum State : uint8_t { ST_SEARCH, ST_FOLLOW, ST_HOLD, ST_OBSTACLE, ST_ERROR, ST_WAIT, ST_PATH, ST_DONE };
const char* const STATE_NAME[] = {"SEARCH", "FOLLOW", "HOLD", "OBSTACLE", "ERROR", "WAIT", "PATH", "DONE"};
State state = FIXED_PATH ? ST_WAIT : ST_SEARCH;

volatile uint32_t irEdges[3] = {0, 0, 0};
volatile uint32_t irLastUs[3] = {0, 0, 0};
uint32_t irPrev[3] = {0, 0, 0};
int      irCount[3] = {0, 0, 0};
float    irSmooth[3] = {0, 0, 0};
uint32_t irWindowAt = 0;
uint32_t lastSeenMs = 0;
bool     everSeen = false;
float    lastErr = 0;

void IRAM_ATTR irIsr(int i) {
  uint32_t t = micros();
  if (t - irLastUs[i] > IR_GLITCH_US) { irEdges[i]++; irLastUs[i] = t; }
}
void IRAM_ATTR irIsrL() { irIsr(0); }
void IRAM_ATTR irIsrC() { irIsr(1); }
void IRAM_ATTR irIsrR() { irIsr(2); }

volatile uint32_t sonarRise[2] = {0, 0}, sonarFall[2] = {0, 0};
volatile bool     sonarDone[2] = {false, false};
int      sonarHist[2][3] = {{NO_ECHO_CM, NO_ECHO_CM, NO_ECHO_CM}, {NO_ECHO_CM, NO_ECHO_CM, NO_ECHO_CM}};
int      sonarIdx[2] = {0, 0};
int      distSide[2] = {NO_ECHO_CM, NO_ECHO_CM};
int      sonarTurn = 0;
bool     sonarBusy = false;
uint32_t sonarTrigUs = 0, sonarLastTrigMs = 0;

void IRAM_ATTR sonarIsr(int i, int pin) {
  uint32_t t = micros();
  if (gpio_get_level((gpio_num_t)pin)) { sonarRise[i] = t; }
  else if (sonarRise[i] != 0) { sonarFall[i] = t; sonarDone[i] = true; }
}
void IRAM_ATTR sonarIsrL() { sonarIsr(0, PIN_SONAR_L_ECHO); }
void IRAM_ATTR sonarIsrR() { sonarIsr(1, PIN_SONAR_R_ECHO); }

bool     vl53Ok = false;
int      frontHist[3] = {NO_ECHO_CM, NO_ECHO_CM, NO_ECHO_CM};
int      frontIdx = 0;
int      distFront = NO_ECHO_CM;
uint32_t lastFrontMs = 0;

bool     obsL = false, obsR = false, obsF = false, holdLatched = false;
int      cmdL = 0, cmdR = 0;
bool     pathActive = false, pathFinished = false, pathArmed = true;
uint32_t pathStartAt = AUTO_START_MS, pathMs = 0, pathTick = 0;
bool     startRaw = false, startStable = false;
uint32_t startChange = 0;
uint32_t lastLoopMs = 0, lastCmdMs = 0, lastDebugMs = 0;

static int median3(const int* v) {
  int a = v[0], b = v[1], c = v[2];
  if (a > b) { int t = a; a = b; b = t; }
  if (b > c) { int t = b; b = c; c = t; }
  if (a > b) { int t = a; a = b; b = t; }
  return b;
}

void irService(uint32_t now) {
  if (now - irWindowAt < IR_WINDOW_MS) return;
  irWindowAt = now;
  bool good = false;
  for (int i = 0; i < 3; i++) {
    uint32_t e = irEdges[i];
    irCount[i] = (int)(e - irPrev[i]);
    irPrev[i] = e;
    irSmooth[i] = 0.6f * irCount[i] + 0.4f * irSmooth[i];
    if (irCount[i] >= IR_MIN_EDGES) good = true;
  }
  if (good) { lastSeenMs = now; everSeen = true; }
}

float steeringError() {
  float L = irSmooth[0], C = irSmooth[1], R = irSmooth[2];
  float sum = L + C + R;
  if (sum < 1.0f) return lastErr;
  float err;
  if (C >= L && C >= R) err = 0;
  else err = (R - L) / sum;
#if !PROPORTIONAL_STEER
  err = (err > STEER_DEADBAND) ? 1.0f : (err < -STEER_DEADBAND) ? -1.0f : 0.0f;
#endif
  lastErr = err;
  return err;
}

void sonarService(uint32_t nowMs) {
#if USE_SIDE_SONARS
  uint32_t nowUs = micros();
  if (sonarBusy) {
    int i = sonarTurn;
    int cm = -1;
    if (sonarDone[i]) {
      uint32_t us = sonarFall[i] - sonarRise[i];
      cm = (int)(us / 58);
      if (cm < 2 || cm > 400) cm = NO_ECHO_CM;
    } else if (nowUs - sonarTrigUs > SONAR_TIMEOUT_US) {
      cm = NO_ECHO_CM;
    }
    if (cm >= 0) {
      sonarHist[i][sonarIdx[i]] = cm;
      sonarIdx[i] = (sonarIdx[i] + 1) % 3;
      distSide[i] = median3(sonarHist[i]);
      sonarBusy = false;
    }
  }
  if (!sonarBusy && nowMs - sonarLastTrigMs >= SONAR_GAP_MS) {
    sonarTurn ^= 1;
    int i = sonarTurn;
    int trig = i == 0 ? PIN_SONAR_L_TRIG : PIN_SONAR_R_TRIG;
    sonarDone[i] = false;
    sonarRise[i] = 0;
    digitalWrite(trig, HIGH);
    delayMicroseconds(10);
    digitalWrite(trig, LOW);
    sonarTrigUs = micros();
    sonarLastTrigMs = nowMs;
    sonarBusy = true;
  }
#endif
}

#if USE_VL53L0X
bool frontStart() {
  frontBus.setClock(VL53_I2C_HZ);
  frontBus.beginPins();

  lox.writeReg(0xFF, 0x00); lox.writeReg(0x80, 0x00);
  lox.writeReg(0xBF, 0x00); delay(5); lox.writeReg(0xBF, 0x01); delay(5);
  if (!lox.init()) return false;
  lox.startContinuous(VL53_PERIOD_MS);
  return true;
}
#endif

void frontService(uint32_t nowMs) {
#if USE_VL53L0X

  static uint32_t lastRetry = 0;
  if ((!vl53Ok || nowMs - lastFrontMs > FRONT_TIMEOUT_MS) && state == ST_ERROR && cmdL == 0 && cmdR == 0) {
    if (nowMs - lastRetry < FRONT_RETRY_MS) return;
    vl53Ok = frontStart();
    lastRetry = millis();
    if (vl53Ok) Serial.println("VL53L0X: started again");
    return;
  }
  if (!vl53Ok) return;
  static uint32_t lastPoll = 0;
  if (nowMs - lastPoll < 10) return;
  lastPoll = nowMs;
  uint32_t errBefore = frontBus.errors;
  uint8_t ready = lox.readReg(VL53L0X::RESULT_INTERRUPT_STATUS);
  if (frontBus.errors != errBefore) return;
  if ((ready & 0x07) != 0) {
    uint8_t status = (lox.readReg(VL53L0X::RESULT_RANGE_STATUS) >> 3) & 0x0F;
    uint16_t mm = lox.readRangeContinuousMillimeters();
    if (frontBus.errors != errBefore || lox.timeoutOccurred()) return;
    lastFrontMs = nowMs;
    int cm = (status == 11 && mm < 2000) ? (int)(mm / 10) : NO_ECHO_CM;
    frontHist[frontIdx] = cm;
    frontIdx = (frontIdx + 1) % 3;
    distFront = median3(frontHist);
  }
#else
  distFront = NO_ECHO_CM;
  lastFrontMs = nowMs;
#endif
}

void sendDrive(int l, int r) {
  char body[24];
  snprintf(body, sizeof(body), "M,%d,%d", l, r);
  uint8_t cs = 0;
  for (const char* p = body; *p; p++) cs ^= (uint8_t)*p;
  char line[32];
  snprintf(line, sizeof(line), "%s*%02X\n", body, cs);
  Serial2.print(line);
}

void setRgb(bool r, bool g, bool b) {
  bool on = RGB_ACTIVE_HIGH;
  digitalWrite(PIN_RGB_R, r ? on : !on);
  digitalWrite(PIN_RGB_G, g ? on : !on);
  digitalWrite(PIN_RGB_B, b ? on : !on);
}

void updateLeds(uint32_t now) {
  switch (state) {
    case ST_SEARCH:   setRgb(false, false, true); break;
    case ST_WAIT:     setRgb(false, false, (now / 250) % 2); break;
    case ST_PATH:     setRgb(false, true, false); break;
    case ST_DONE:     setRgb(false, false, true); break;
    case ST_FOLLOW:   setRgb(false, true, false); break;
    case ST_HOLD:     setRgb(true, true, false); break;
    case ST_OBSTACLE: setRgb(true, false, false); break;
    case ST_ERROR:    { bool blink = (now / 250) % 2; setRgb(blink, false, false); break; }
  }
  digitalWrite(PIN_LED_STOP, state == ST_OBSTACLE ? HIGH : LOW);
}

void startButton(uint32_t now) {
  bool raw = digitalRead(PIN_START) == LOW;
  if (raw != startRaw) { startRaw = raw; startChange = now; }
  if (now - startChange < 40 || raw == startStable) return;
  startStable = raw;
  if (!raw) return;
  if (pathActive) {
    pathActive = false;
    pathFinished = true;
    Serial.println("[S2] path stopped by the button");
  } else {
    pathArmed = true;
    pathFinished = false;
    pathStartAt = now + BUTTON_WAIT_MS;
    Serial.println("[S2] path starts in 3 s");
  }
}

State pathState(uint32_t now) {
  if (pathArmed && (int32_t)(now - pathStartAt) >= 0) {
    pathArmed = false;
    pathActive = true;
    pathMs = 0;
  }
  if (distFront <= FRONT_STOP_CM) holdLatched = true;
  else if (distFront >= FRONT_GO_CM) holdLatched = false;
  if (pathActive && pathMs >= PATH_TIME_MS) {
    pathActive = false;
    pathFinished = true;
  }
  if (!pathActive) return pathFinished ? ST_DONE : ST_WAIT;
  return holdLatched ? ST_HOLD : ST_PATH;
}

void pathDrive() {
  uint32_t end = 0;
  int turn = 0;
  for (int i = 0; i < PATH_STEPS; i++) {
    end += PATH_TIME_MS * PATH[i].percent / 100;
    turn = PATH[i].turn;
    if (pathMs < end) break;
  }
  cmdL = constrain(PATH_SPEED + PATH_TRIM + turn, 0, SPEED_MAX);
  cmdR = constrain(PATH_SPEED - PATH_TRIM - turn, 0, SPEED_MAX);
}

void decide(uint32_t now) {
  uint32_t dt = now - pathTick;
  pathTick = now;
  if (state == ST_PATH) pathMs += dt;

  bool sensorError = false;
#if USE_VL53L0X
  if (!vl53Ok || now - lastFrontMs > FRONT_TIMEOUT_MS) sensorError = true;
#endif

#if USE_SIDE_SONARS
  if (distSide[0] <= SIDE_STOP_CM) obsL = true; else if (distSide[0] >= SIDE_GO_CM) obsL = false;
  if (distSide[1] <= SIDE_STOP_CM) obsR = true; else if (distSide[1] >= SIDE_GO_CM) obsR = false;
#endif
  if (distFront <= FRONT_EMERGENCY_CM) obsF = true; else if (distFront >= FRONT_EMERGENCY_GO_CM) obsF = false;
  bool obstacle = obsL || obsR || obsF;

  State prev = state;
  if (sensorError) {
    state = ST_ERROR;
  } else if (obstacle) {
    state = ST_OBSTACLE;
  } else if (FIXED_PATH) {
    state = pathState(now);
  } else {
    if (state == ST_ERROR || state == ST_OBSTACLE) state = ST_SEARCH;
    bool tagRecent = everSeen && (now - lastSeenMs) < IR_SEEN_HOLD_MS;
    if (state == ST_SEARCH) {
      if (tagRecent) state = ST_FOLLOW;
    } else if (!everSeen || (now - lastSeenMs) > TAG_LOST_MS) {
      state = ST_SEARCH;
    }
    if (state == ST_FOLLOW || state == ST_HOLD) {
      if (distFront <= FRONT_STOP_CM) holdLatched = true;
      else if (distFront >= FRONT_GO_CM) holdLatched = false;
      state = holdLatched ? ST_HOLD : ST_FOLLOW;
    } else {
      holdLatched = false;
    }
  }

  cmdL = cmdR = 0;
  if (state == ST_PATH) pathDrive();
  if (state == ST_FOLLOW) {
    int base = SPEED_BASE;
    if (distFront < SLOW_ZONE_CM) {
      float k = (float)(distFront - FRONT_GO_CM) / (SLOW_ZONE_CM - FRONT_GO_CM);
      if (k < 0) k = 0;
      base = SPEED_NEAR + (int)((SPEED_BASE - SPEED_NEAR) * k);
    }
    if ((now - lastSeenMs) > IR_SEEN_HOLD_MS) base = base * DROPOUT_SPEED_PCT / 100;
    float err = steeringError();
    if (fabsf(err) < STEER_DEADBAND) err = 0;
#if STEER_INVERT
    err = -err;
#endif
    int turn = (int)(err * STEER_GAIN * SPEED_TURN_MAX);
    cmdL = constrain(base + turn, 0, SPEED_MAX);
    cmdR = constrain(base - turn, 0, SPEED_MAX);
    if (cmdL > 0 && cmdL < SPEED_MIN_CMD) cmdL = SPEED_MIN_CMD;
    if (cmdR > 0 && cmdR < SPEED_MIN_CMD) cmdR = SPEED_MIN_CMD;
  }

  if (state != prev) {
    Serial.printf("[S2] state %s -> %s\n", STATE_NAME[prev], STATE_NAME[state]);
  }
}

void setup() {
  Serial.begin(115200);
  delay(100);
  Serial.println();
  Serial.println("=== NESMA cart - ESP32 #2 (follow + obstacles) ===");

  pinMode(PIN_LED_STOP, OUTPUT); digitalWrite(PIN_LED_STOP, LOW);
  pinMode(PIN_RGB_R, OUTPUT); pinMode(PIN_RGB_G, OUTPUT); pinMode(PIN_RGB_B, OUTPUT);
  setRgb(false, false, true);

  pinMode(PIN_IR_L, INPUT); pinMode(PIN_IR_C, INPUT); pinMode(PIN_IR_R, INPUT);
  attachInterrupt(digitalPinToInterrupt(PIN_IR_L), irIsrL, FALLING);
  attachInterrupt(digitalPinToInterrupt(PIN_IR_C), irIsrC, FALLING);
  attachInterrupt(digitalPinToInterrupt(PIN_IR_R), irIsrR, FALLING);

#if USE_SIDE_SONARS
  pinMode(PIN_SONAR_L_TRIG, OUTPUT); digitalWrite(PIN_SONAR_L_TRIG, LOW);
  pinMode(PIN_SONAR_R_TRIG, OUTPUT); digitalWrite(PIN_SONAR_R_TRIG, LOW);
  pinMode(PIN_SONAR_L_ECHO, INPUT); pinMode(PIN_SONAR_R_ECHO, INPUT);
  attachInterrupt(digitalPinToInterrupt(PIN_SONAR_L_ECHO), sonarIsrL, CHANGE);
  attachInterrupt(digitalPinToInterrupt(PIN_SONAR_R_ECHO), sonarIsrR, CHANGE);
  Serial.println("HC-SR04: left TRIG22/ECHO23, right TRIG18/ECHO19 (ECHO needs a 1k+2k divider: 5 V -> 3.3 V)");
#endif

#if USE_VL53L0X
  lox.setBus(&frontBus);
  lox.setTimeout(200);
  for (int attempt = 1; attempt <= 3 && !vl53Ok; attempt++) {
    vl53Ok = frontStart();
    if (!vl53Ok) { Serial.printf("VL53L0X: init attempt %d failed (I2C status %u)\n", attempt, lox.last_status); delay(100); }
  }
  if (vl53Ok) {
    Serial.println("VL53L0X: ok (continuous mode)");
  } else {
    Serial.println("VL53L0X: start-up FAILED (SDA 21, SCL 4, 3V3). The cart will NOT move: ERROR state.");
  }
#else
  Serial.println("VL53L0X: disabled in config.h (front treated as clear)");
#endif
  lastFrontMs = millis();

  Serial2.begin(115200, SERIAL_8N1, -1, PIN_UART_TX);
  Serial.println("UART: TX2 on GPIO 17 -> GPIO 34 of ESP32 #1");
#if FIXED_PATH
  pinMode(PIN_START, INPUT_PULLUP);
  pathStartAt = millis() + AUTO_START_MS;
  Serial.println("Mode: FIXED PATH, starts in 8 s. BOOT button = start again / stop");
#else
  Serial.println("State: SEARCH (waiting for the IR tag)");
#endif
}

void loop() {
  uint32_t now = millis();
  irService(now);
  sonarService(now);
  frontService(now);

  if (now - lastLoopMs >= LOOP_PERIOD_MS) {
    lastLoopMs = now;
#if FIXED_PATH
    startButton(now);
#endif
    decide(now);
    updateLeds(now);
  }

  if (now - lastCmdMs >= CMD_PERIOD_MS) {
    lastCmdMs = now;
    sendDrive(cmdL, cmdR);
  }

  if (NESMA_DEBUG && now - lastDebugMs >= DEBUG_PERIOD_MS) {
    lastDebugMs = now;
    if (state == ST_ERROR) {
      Serial.printf("[S2] ERROR reason: %s\n", !vl53Ok ? "VL53L0X does not start (check VIN 3V3, GND, SDA 21, SCL 4), trying again every 2 s"
                                                       : "VL53L0X stopped giving readings (wire loose or power dip?)");
    }
    Serial.printf("[S2] %-8s IR L=%2d C=%2d R=%2d seen %4lums ago | cm L=%3d R=%3d F=%3d | obs L%d R%d F%d hold%d | path %lu/%lu ms | M,%d,%d\n",
                  STATE_NAME[state], irCount[0], irCount[1], irCount[2],
                  everSeen ? (unsigned long)(now - lastSeenMs) : 99999UL,
                  distSide[0], distSide[1], distFront, (int)obsL, (int)obsR, (int)obsF, (int)holdLatched, (unsigned long)pathMs, (unsigned long)PATH_TIME_MS, cmdL, cmdR);
  }
}
