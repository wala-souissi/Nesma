// NESMA - I2C scanner for ESP32 #2 (VL53L0X wiring test).
// Upload to ESP32 #2, open the Serial Monitor at 115200.
// A VL53L0X must appear at address 0x29.  SDA = GPIO 21, SCL = GPIO 4.
#include <Wire.h>

void setup() {
  Serial.begin(115200);
  delay(500);
  Wire.begin(21, 4);
  Serial.println("I2C scanner (SDA 21, SCL 4)");
}

void loop() {
  int found = 0;
  for (uint8_t addr = 1; addr < 127; addr++) {
    Wire.beginTransmission(addr);
    if (Wire.endTransmission() == 0) {
      Serial.printf("  device found at 0x%02X%s\n", addr, addr == 0x29 ? "  <- VL53L0X" : "");
      found++;
    }
  }
  if (found == 0) Serial.println("  NOTHING found: check 3V3, GND, SDA (21), SCL (4), and that the wires are firmly connected");
  else Serial.printf("  %d device(s)\n", found);
  Serial.println("---");
  delay(2000);
}
