// ---------------------------------------------------------------------
// LCD 16x2. Normal screens are exactly two lines:
//   "Select Veg:"   / "Weight: 0.00 kg"
//   "Tomato"        / "Weight: 1.25 kg"
// ---------------------------------------------------------------------

// Writes a line only when its text changed (no flicker, less I2C traffic).
void lcdLine(uint8_t row, const char* s) {
  char b[17];
  snprintf(b, sizeof(b), "%-16s", s);
  if (strcmp(b, lcdShown[row]) == 0) return;
  strcpy(lcdShown[row], b);
  lcd.setCursor(0, row);
  lcd.print(b);
}

// A temporary two-line message that replaces the normal screen.
// "final" messages (end of harvest) are dismissed by the next button press.
void showMessage(const char* l1, const char* l2, uint32_t ms, bool isFinal) {
  strlcpy(msg0, l1, sizeof(msg0));
  strlcpy(msg1, l2, sizeof(msg1));
  msgUntil = millis() + ms;
  msgActive = true;
  msgFinal = isFinal;
}

void clearMessage() { msgActive = false; msgFinal = false; finalNext = -1; ackWaiting = false; }

// After FINISH: "Tomato completed", "Pepper completed"..., "Sent to app" + total, then
// "Label published" if the phone already confirmed. Returns false when there is nothing left.
bool nextFinalScreen() {
  if (finalNext < 0) return false;
  while (finalNext < 3 && finalG[finalNext] == 0) finalNext++;
  if (finalNext <= 3) {
    char l1[20], l2[20];
    bool last = (finalNext == 3);
    if (last) {
      strlcpy(l1, finalSent ? "Sent to app" : "Saved, no phone", sizeof(l1));
      snprintf(l2, sizeof(l2), "Total: %.2f kg", finalG[3] / 1000.0);
    } else {                                     // long names: "Strawberry done"
      snprintf(l1, sizeof(l1), "%s %s", finalName[finalNext], strlen(finalName[finalNext]) <= 6 ? "completed" : "done");
      weightText(l2, sizeof(l2), finalG[finalNext]);
    }
    finalNext++;
    showMessage(l1, l2, last ? HARVEST_MSG_MS : FINAL_ITEM_MS, true);
    return true;
  }
  finalNext = -1;
  if (!ackWaiting) return false;
  ackWaiting = false;
  showMessage("Label published", "on the phone", SHORT_MSG_MS, false);
  return true;
}

// "Weight: 1.25 kg"
void weightText(char* out, size_t n, uint32_t grams) {
  snprintf(out, n, "Weight: %.2f kg", grams / 1000.0);
}

void drawScreen() {
  if (msgActive && (int32_t)(millis() - msgUntil) >= 0) nextFinalScreen();
  if (msgActive && (int32_t)(millis() - msgUntil) < 0) {
    lcdLine(0, msg0);
    lcdLine(1, msg1);
    return;
  }
  msgActive = false;

  char l1[20], l2[20];
  if ((!hxEverOk && millis() > 3000) ||          // the HX711 never answered, or stopped
      (hxEverOk && millis() - rawPushAt > HX_LOST_MS)) {
    lcdLine(0, "HX711 ERROR");
    lcdLine(1, "check wiring");
    return;
  }
  if (nPts == 0) {                               // numbers would be meaningless
    lcdLine(0, "NOT CALIBRATED");
    lcdLine(1, "send c<grams>");
    return;
  }
  if (filled < SCALE_WIN) {
    lcdLine(0, "Starting...");
    lcdLine(1, "");
    return;
  }
  weightText(l2, sizeof(l2), netGrams());
  if (colKind == COL_ZERO || job == JOB_TARE) {
    lcdLine(0, "Taring...");
    lcdLine(1, l2);
    return;
  }
  if (job != JOB_NONE) {
    lcdLine(0, "Measuring...");
    lcdLine(1, l2);
    return;
  }
  const char* title = (vegIdx < 0) ? "Select Veg:" : vegName(vegIdx);
#if LCD_SHOW_BLE_MARK && ENABLE_BLE
  snprintf(l1, sizeof(l1), "%-15s%c", title, bleSubscribed ? '*' : ' ');
#else
  snprintf(l1, sizeof(l1), "%s", title);
#endif
  lcdLine(0, l1);
  lcdLine(1, l2);
}

// One status line per second on the USB serial.
void debugLine() {
  DBG("[cart] veg=%s net=%lu g total=%.0f g spread=%.1f stable=%d | bank T/P/O=%lu/%lu/%lu | session %s loads=%d | sd=%d rtc=%d ble=%d | drive %d,%d\n",
      vegIdx < 0 ? "-" : vegName(vegIdx), (unsigned long)netGrams(), wd, lastSpread, (int)weightStable(),
      (unsigned long)bankG[0], (unsigned long)bankG[1], (unsigned long)bankG[2],
      sessionId, sessLoads, (int)sdOk, (int)rtcRunning,
#if ENABLE_BLE
      (int)bleSubscribed,
#else
      0,
#endif
      driveCurL, driveCurR);
}
