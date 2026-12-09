// NESMA - VL53L0X test for ESP32 #2 (sensor only, nothing else).
// Library: "VL53L0X" by Pololu.   SDA = GPIO 21, SCL = GPIO 4, sensor on 3V3.
// Upload to ESP32 #2, Serial Monitor 115200.
//
// Link check at several speeds, then sensor reset + start at the safe speed (20 kHz).
// If the start fails, it prints at WHICH STEP, then checks if the sensor can measure at all.
// Everything is repeated every 2 s until the sensor works.
#include <VL53L0X.h>
#include "softwire.h"

const uint32_t SAFE_HZ = 20000;
SoftWire bus(21, 4);
VL53L0X lox;
bool ok = false;

void linkTest(uint32_t hz) {
  bus.setClock(hz);
  bus.retries = 0;                                 // count every lost message
  int good = 0;
  for (int i = 0; i < 200; i++) {
    bus.beginTransmission(0x29);
    bus.write(0xC0);                               // model ID register: must contain 0xEE
    if (bus.endTransmission() == 0 && bus.requestFrom(0x29, 1) == 1 && bus.read() == 0xEE) good++;
  }
  bus.retries = 3;
  Serial.printf("  link at about %3lu kHz: %d/200 good\n", (unsigned long)(hz / 1000), good);
}

// Writes 200 different values in an unused threshold register and reads them back.
void writeTest() {
  int good = 0;
  for (int i = 0; i < 200; i++) {
    uint16_t v = (uint16_t)(i * 40503u + 12345u);
    lox.writeReg16Bit(0x0C, v);
    if (lox.readReg16Bit(0x0C) == v) good++;
  }
  Serial.printf("  write + read back: %d/200 good\n", good);
}

void resetSensor() {                               // EN restarts the ESP32 only, this restarts the sensor
  lox.writeReg(0xFF, 0x00);
  lox.writeReg(0x80, 0x00);
  lox.writeReg(0xBF, 0x00); delay(10);
  lox.writeReg(0xBF, 0x01); delay(10);
}

// The library writes a different value in register 0x01 at each stage of init().
void printFailedStep() {
  lox.writeReg(0xFF, 0x00);
  lox.writeReg(0x80, 0x00);
  uint8_t s = lox.readReg(0x01);
  const char* step = s == 0xFF ? "A (reading the factory data)"
                   : s == 0x01 ? "B (first measurement: voltage calibration)"
                   : s == 0x02 ? "C (second measurement: laser calibration)" : "unknown";
  Serial.printf("  failed at step %s, register 0x01 = 0x%02X\n", step, s);
}

// Without calibration: does the sensor ever finish a measurement?
void rawMeasure() {
  lox.writeReg(0x00, 0x00);
  lox.writeReg(0x0B, 0x01);
  lox.writeReg(0x01, 0xE8);
  lox.startContinuous(0);
  int done = 0;
  uint32_t t0 = millis();
  while (millis() - t0 < 1000) {
    if (lox.readReg(0x13) & 0x07) {
      uint8_t st = (lox.readReg(0x14) >> 3) & 0x0F;
      uint16_t mm = lox.readReg16Bit(0x1E);
      lox.writeReg(0x0B, 0x01);
      if (done < 3) Serial.printf("  raw measurement: %u mm (status %u)\n", mm, st);
      done++;
    }
    delay(5);
  }
  lox.stopContinuous();
  Serial.printf("  measurements finished in 1 s: %d\n", done);
}

void tryStart() {
  Serial.println("-----------------------------");
  bus.beginPins();
  linkTest(100000);
  linkTest(50000);
  linkTest(SAFE_HZ);
  bus.setClock(SAFE_HZ);
  resetSensor();
  writeTest();
  lox.setTimeout(500);
  int tries = 0;
  for (ok = false; tries < 5 && !ok; tries++) {
    resetSensor();
    bus.errors = bus.retried = 0;
    ok = lox.init();
  }
  Serial.printf("  init at 20 kHz: %s after %d tries (lost messages %lu, repeated %lu)\n", ok ? "ok" : "FAILED", tries,
                (unsigned long)bus.errors, (unsigned long)bus.retried);
  if (ok) { lox.startContinuous(50); return; }
  printFailedStep();
  rawMeasure();
}

void setup() {
  Serial.begin(115200);
  delay(500);
  Serial.println("\nVL53L0X test 7, slow software I2C (SDA 21, SCL 4)");
  lox.setBus(&bus);
  tryStart();
}

// Same reading method as the cart (esp32_2_follow): one lost message is ignored,
// the sensor is "lost" only after 1 s without any measurement.
void loop() {
  static uint32_t lastGood = 0, lastPrint = 0;
  static int count = 0, mm = -1, status = -1;
  static bool running = false;
  if (!ok) { running = false; delay(2000); tryStart(); return; }
  if (!running) { running = true; lastGood = lastPrint = millis(); count = 0; mm = -1; bus.errors = bus.retried = 0; }

  uint32_t before = bus.errors;
  uint8_t ready = lox.readReg(0x13);
  if (bus.errors == before && (ready & 0x07)) {
    int st = (lox.readReg(0x14) >> 3) & 0x0F;      // 11 = valid measurement
    int d = lox.readReg16Bit(0x1E);
    lox.writeReg(0x0B, 0x01);                      // ready for the next one
    if (bus.errors == before) { mm = d; status = st; count++; lastGood = millis(); }
  }

  if (millis() - lastPrint >= 500) {
    lastPrint = millis();
    if (count == 0) Serial.print("no measurement");
    else if (status == 11 && mm < 2000) Serial.printf("distance %4d mm", mm);
    else Serial.printf("nothing in range (status %d)", status);
    Serial.printf("   [%d measurements, %lu lost, %lu repeated]\n", count, (unsigned long)bus.errors, (unsigned long)bus.retried);
    count = 0; bus.errors = bus.retried = 0;
  }

  if (millis() - lastGood > 1000) {
    before = bus.errors;
    lox.writeReg(0xFF, 0x00);
    uint8_t id = lox.readReg(0xC0), seq = lox.readReg(0x01);
    Serial.printf("LOST the sensor: no measurement for 1 s (ID 0x%02X, register 0x01 = 0x%02X)\n", id, seq);
    if (bus.errors != before) Serial.println("  -> it does not answer any more: wire or power");
    else if (seq == 0xFF)     Serial.println("  -> the sensor RESTARTED by itself: its power drops when it measures");
    else                      Serial.println("  -> it answers and kept its settings, but does not measure");
    ok = false;
  }
  delay(10);
}
