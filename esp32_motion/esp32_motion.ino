// Nesma - ESP32 #1: person following and safety.
// Plan (docs/handoff.md section 2.3): coded IR tag + 3x TSOP1838 (left/
// centre/right), HC-SR04 distance with 60/40 cm dead band, tag-loss stop,
// latching E-stop, motor driver. No Wi-Fi/SD/weighing code here, ever.

void setup() {
  Serial.begin(115200);
  Serial.println("Nesma motion: placeholder sketch");
}

void loop() {}
