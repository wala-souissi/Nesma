// ---------------------------------------------------------------------
// Weighing: HX711 reading, trimmed-mean filter, "settled" detection,
// calibration (up to 3 points), zero of the empty scale.
// Logic taken from weighing_unit_v2.ino, but NOTHING blocks: zero and
// calibration collect their samples over several loop() passes.
//
// Serial commands (115200, newline):
//   t         zero the EMPTY scale (like TARE with no vegetable selected)
//   c<grams>  calibration point with a known mass on the cart (up to 3)
//   p         print details        r  erase the calibration
// ---------------------------------------------------------------------

static Preferences calPrefs;   // namespace "scale2" (same as weighing_unit_v2)

// ---------- filter window ----------
void pushSample(long v) {
  sampleBuf[bufIdx] = v;
  bufIdx = (bufIdx + 1) % SCALE_WIN;
  if (filled < SCALE_WIN) filled++;
}

void fillWindow(long v) {                 // fill the window with one value (after zero / calibration)
  for (int i = 0; i < SCALE_WIN; i++) sampleBuf[i] = v;
  filled = SCALE_WIN;
  bufIdx = 0;
}

// Trimmed mean of the window + lowest / highest kept sample.
bool windowStats(float &meanRaw, long &lo, long &hi) {
  if (filled < SCALE_WIN) return false;
  long s[SCALE_WIN];
  memcpy(s, sampleBuf, sizeof(s));
  for (int i = 1; i < SCALE_WIN; i++) {   // insertion sort
    long k = s[i];
    int j = i - 1;
    while (j >= 0 && s[j] > k) { s[j + 1] = s[j]; j--; }
    s[j + 1] = k;
  }
  long sum = 0;
  for (int i = SCALE_TRIM; i < SCALE_WIN - SCALE_TRIM; i++) sum += s[i];
  meanRaw = (float)sum / (SCALE_WIN - 2 * SCALE_TRIM);
  lo = s[SCALE_TRIM];
  hi = s[SCALE_WIN - 1 - SCALE_TRIM];
  return true;
}

// raw counts above zero -> grams, straight lines between the calibration points
float toGrams(float rawAboveZero) {
  float d = sgn * rawAboveZero;
  float x0 = 0, y0 = 0;
  for (int i = 0; i < nPts; i++) {
    float x1 = pts[i].d, y1 = pts[i].g;
    if (d <= x1 || i == nPts - 1) return y0 + (d - x0) * (y1 - y0) / (x1 - x0);
    x0 = x1;
    y0 = y1;
  }
  return 0;
}

// ---------- calibration storage ----------
void saveCal() {
  calPrefs.putLong("zero", zeroOffset);
  calPrefs.putInt("n", nPts);
  calPrefs.putInt("sgn", sgn);
  calPrefs.putBytes("pts", pts, sizeof(pts));
}

void loadCal() {
  zeroOffset = calPrefs.getLong("zero", 0);
  nPts = calPrefs.getInt("n", 0);
  sgn = calPrefs.getInt("sgn", 1);
  if (nPts < 0 || nPts > 3) nPts = 0;
  if (nPts > 0) calPrefs.getBytes("pts", pts, sizeof(pts));
}

// ---------- public helpers ----------
bool weightStable() {
#if DEMO_SIMULATED_WEIGHT
  return true;                                       // the generated weight needs no settling
#else
  return windowStable && filled >= SCALE_WIN && colKind == COL_NONE;
#endif
}

// Net weight since the counting started (grams). This is what the LCD shows.
uint32_t netGrams() {
  float n = wd - startW;                             // wd = weight on the cart (real, or generated in demo mode)
  return n <= 0 ? 0 : (uint32_t)lroundf(n);
}

#if DEMO_SIMULATED_WEIGHT
// ---------------------------------------------------------------------
// DEMO MODE: the load cell only tells WHEN something is on the cart.
// The weight NUMBER is generated:
//   - something is placed  -> after PRESENCE_CONFIRM_MS the weight starts to grow in steps
//                             (20-90 g every 1.2-2.6 s) toward a random value (100-500 g);
//   - it is taken off      -> the weight returns to 0 at once;
//   - more is added / part is removed -> the weight follows in proportion (the first
//     placement fixes a random "grams per count" factor).
// ---------------------------------------------------------------------
static float simRound10(float g) { return roundf(g / 10.0f) * 10.0f; }
static float simRandomTarget() {
  return (float)(random(SIM_TARGET_MIN_G / 10, SIM_TARGET_MAX_G / 10 + 1) * 10);
}

// Called at every HX711 sample.
void simUpdateFromLoad() {
  float m;
  long lo, hi;
  if (!windowStats(m, lo, hi)) return;                // window not full yet
  uint32_t now = millis();
  if (!zeroReady) {                                   // the cart is empty at power-up
    emptyRaw = m;
    zeroReady = true;
    Serial.printf("Demo: empty-cart reference = %.0f counts (power up with the cart EMPTY)\n", emptyRaw);
    return;
  }
  simDelta = fabsf(m - emptyRaw);                     // slow, filtered change (used for the weight value)
  lastSpread = (float)(hi - lo);
  bool settled = lastSpread < SIM_STABLE_COUNTS;
  // Presence is judged on the last 3 samples (median) so placing / removing is seen quickly.
  long s1 = sampleBuf[(bufIdx + SCALE_WIN - 1) % SCALE_WIN];
  long s2 = sampleBuf[(bufIdx + SCALE_WIN - 2) % SCALE_WIN];
  long s3 = sampleBuf[(bufIdx + SCALE_WIN - 3) % SCALE_WIN];
  long med = max(min(s1, s2), min(max(s1, s2), s3));
  float fastDelta = fabsf((float)med - emptyRaw);

  if (!simLoaded) {
    if (fastDelta >= PRESENCE_ON_COUNTS) {
      if (simSince == 0) simSince = now;
      if (now - simSince >= PRESENCE_CONFIRM_MS) {    // something was placed on the cart
        simLoaded = true;
        simSince = 0;
        simKReady = false;
        simTarget1 = simRandomTarget();
        simGoal = simTarget1;
        simStepAt = now + SIM_START_DELAY_MS;
        DBG("[DEMO] load detected (%.0f counts): weight grows toward %.0f g\n", fastDelta, simTarget1);
      }
    } else {
      simSince = 0;
      if (settled && simDelta < PRESENCE_OFF_COUNTS) emptyRaw += (m - emptyRaw) * EMPTY_TRACK_ALPHA;   // drift
    }
  } else {
    if (fastDelta < PRESENCE_OFF_COUNTS) {
      if (simSince == 0) simSince = now;
      if (now - simSince >= PRESENCE_CONFIRM_MS) {    // taken off
        simLoaded = false;
        simSince = 0;
        simGoal = 0;
        DBG("[DEMO] load removed: weight back to 0\n");
      }
    } else {
      simSince = 0;
      if (settled) {
        if (!simKReady) { simK = simTarget1 / simDelta; simKReady = true; }
        float g = simRound10(simK * simDelta);        // follows more weight added / part removed
        if (fabsf(g - simGoal) >= SIM_GOAL_SNAP_G) simGoal = g;
      }
    }
  }
}

// Moves the displayed weight toward the goal: up in steps, down at once.
void simAnimate() {
  if (wd > simGoal) {
    wd = simGoal;
  } else if (wd < simGoal && (int32_t)(millis() - simStepAt) >= 0) {
    float step = (float)(random(SIM_STEP_MIN_G / 10, SIM_STEP_MAX_G / 10 + 1) * 10);
    if (simGoal - wd < 60) step = simGoal - wd;       // smooth landing on the goal
    wd += step;
    if (wd > simGoal) wd = simGoal;
    simStepAt = millis() + random(SIM_INTERVAL_MIN_MS, SIM_INTERVAL_MAX_MS + 1);
    DBG("[DEMO] simulated weight: %.0f g\n", wd);
  }
  if (wd < startW) startW = wd;                       // cart emptied: counting restarts from the lower level
}
#endif

// The displayed weight restarts at 0 (nothing is lost: the caller banked it first).
void weightRebase() {
  startW = wd;
  unstableSince = 0;
}

// ---------- setup ----------
void scaleBegin() {
#if DEMO_SIMULATED_WEIGHT
  randomSeed(esp_random());
  scale.begin(PIN_HX_DT, PIN_HX_SCK);                 // only to see WHEN something is on the cart
  lastOk = millis();
  Serial.println("Scale: DEMO - the HX711 only detects a load, the weight number is SIMULATED. Power up with the cart EMPTY.");
#else
  scale.begin(PIN_HX_DT, PIN_HX_SCK);
  calPrefs.begin("scale2", false);
  loadCal();
  lastOk = millis();
  if (nPts > 0) {
    Serial.printf("Scale: calibration loaded (%d point(s)). Zero the EMPTY cart with TARE (nothing selected) or 't'.\n", nPts);
  } else {
    Serial.println("Scale: NOT calibrated. Zero the empty cart ('t'), put a known mass, send c<grams>.");
  }
#endif
}

// ---------- weight update (display only changes when settled) ----------
void updateWeight() {
  if (nPts == 0) { windowStable = false; return; }
  float m;
  long lo, hi;
  if (!windowStats(m, lo, hi)) { windowStable = false; return; }
  float wf = toGrams(m - zeroOffset);
  float spreadG = fabsf(toGrams(hi - zeroOffset) - toGrams(lo - zeroOffset));
  if (fabsf(wf) < DEAD_G) wf = 0;
  lastTotal = wf;
  lastSpread = spreadG;
  windowStable = spreadG < STABLE_G;
  if (windowStable) {
    unstableSince = 0;
    if (fabsf(wf - wd) >= SNAP_G) wd = roundf(wf);
  } else {
    if (unstableSince == 0) unstableSince = millis();
    if (millis() - unstableSince > UNSTABLE_FORCE_MS && millis() - lastForce > 500) {
      wd = roundf(wf);                    // never settles: show something anyway
      lastForce = millis();
    }
  }
  if (wd < startW) startW = wd;           // cart emptied: counting restarts from the lower level
}

// ---------- asynchronous measurements (zero / calibration) ----------
void collectStart(uint8_t kind, int target, float mass) {
  colKind = kind;
  colGot = 0;
  colTarget = target;
  colSum = 0;
  colStart = millis();
  colMass = mass;
}

void finishZero(long v) {
#if DEMO_SIMULATED_WEIGHT
  emptyRaw = (float)v;                                // new "empty cart" reference
  zeroReady = true;
  fillWindow(v);
  simLoaded = false; simSince = 0; simGoal = 0; wd = 0; startW = 0;
  Serial.printf("Demo: empty-cart reference = %ld counts\n", v);
  showMessage("Zero done", "Weight: 0.00 kg", SHORT_MSG_MS, false);
  return;
#endif
  zeroOffset = v;
  saveCal();
  fillWindow(v);
  wd = 0; startW = 0; lastTotal = 0; lastSpread = 0;
  unstableSince = 0;
  windowStable = true;
  Serial.printf("ZERO ok, zero raw = %ld\n", zeroOffset);
  showMessage("Zero done", "Weight: 0.00 kg", SHORT_MSG_MS, false);
}

void finishCal(long v, float mass) {
  float draw = (float)(v - zeroOffset);
  int newSgn = (nPts == 0) ? ((draw >= 0) ? 1 : -1) : sgn;
  float d = newSgn * draw;
  if (d < 50) {
    Serial.println("Calibration failed: no change from zero. Is the mass on the cart? Zero the empty cart first ('t').");
    return;
  }
  CalPt tmp[4];
  int n = 0;
  bool replaced = false;
  CalPt np = {d, mass};
  for (int i = 0; i < nPts; i++) {
    if (fabsf(pts[i].g - mass) < 0.15f * mass) {
      if (!replaced) { tmp[n++] = np; replaced = true; }
    } else {
      tmp[n++] = pts[i];
    }
  }
  if (!replaced) {
    if (n >= 3) {                           // table full: replace the closest point
      int k = 0;
      float best = 1e9;
      for (int i = 0; i < n; i++) {
        if (fabsf(tmp[i].g - mass) < best) { best = fabsf(tmp[i].g - mass); k = i; }
      }
      tmp[k] = np;
    } else {
      tmp[n++] = np;
    }
  }
  for (int i = 1; i < n; i++) {             // sort by grams
    CalPt k = tmp[i];
    int j = i - 1;
    while (j >= 0 && tmp[j].g > k.g) { tmp[j + 1] = tmp[j]; j--; }
    tmp[j + 1] = k;
  }
  bool ok = true;
  for (int i = 0; i < n; i++) {
    if (tmp[i].d <= 0) ok = false;
    if (i > 0 && (tmp[i].d <= tmp[i - 1].d || tmp[i].g <= tmp[i - 1].g)) ok = false;
  }
  if (!ok) {
    Serial.println("Calibration refused: the points are not consistent. Send r, zero the empty cart and start again.");
    return;
  }
  sgn = newSgn;
  nPts = n;
  for (int i = 0; i < n; i++) pts[i] = tmp[i];
  saveCal();
  fillWindow(v);
  wd = roundf(toGrams(v - zeroOffset));
  startW = 0;
  unstableSince = 0;
  Serial.printf("CALIBRATED with %d point(s):\n", nPts);
  for (int i = 0; i < nPts; i++) Serial.printf("  %.0f g -> %.0f counts\n", pts[i].g, pts[i].d);
  showMessage("Calibrated", "see Serial", SHORT_MSG_MS, false);
}

void collectFeed(long v) {
  if (colKind == COL_NONE) return;
  colSum += v;
  colGot++;
  if (colGot < colTarget) return;
  long avg = (long)(colSum / colGot);
  uint8_t kind = colKind;
  colKind = COL_NONE;
  if (kind == COL_ZERO) finishZero(avg);
  else finishCal(avg, colMass);
}

bool scaleBusy() { return colKind != COL_NONE; }

// Zero of the empty scale (TARE with nothing selected, or serial 't').
void startHardwareZero() {
#if DEMO_SIMULATED_WEIGHT
  if (simLoaded) {                                    // zeroing with a load would break the detection
    Serial.println("Demo: take the load off the cart before TARE (zero)");
    showMessage("Remove the load", "then press TARE", SHORT_MSG_MS, false);
    return;
  }
#endif
  collectStart(COL_ZERO, ZERO_SAMPLES, 0);
  Serial.println("Zeroing the empty scale...");
}

// ---------- main scale loop ----------
void scaleLoop() {
  if (hxRestartAt != 0) {                  // second half of a power cycle (no delay())
    if ((int32_t)(millis() - hxRestartAt) >= 0) {
      scale.power_up();
      hxRestartAt = 0;
      lastOk = millis();
    }
    return;
  }
  if (scale.is_ready()) {
    long v = (long)scale.read();
    pushSample(v);
    lastOk = millis();
    hxEverOk = true;
#if DEMO_SIMULATED_WEIGHT
    simUpdateFromLoad();
#else
    updateWeight();
#endif
    collectFeed(v);
  } else if (millis() - lastOk > HX_STALL_MS) {
    Serial.println("HX711 not ready -> power cycle");
    scale.power_down();
    hxRestartAt = millis() + 100;
    filled = 0;
    windowStable = false;
    if (colKind != COL_NONE) { colKind = COL_NONE; Serial.println("Measurement cancelled"); }
  }
  if (colKind != COL_NONE && millis() - colStart > COLLECT_TIMEOUT_MS) {
    colKind = COL_NONE;
    Serial.println("Measurement failed: HX711 not responding");
    showMessage("TARE FAILED", "check HX711", SHORT_MSG_MS, false);
  }
#if DEMO_SIMULATED_WEIGHT
  simAnimate();
#endif
}

// ---------- USB serial commands ----------
void printScaleInfo() {
#if DEMO_SIMULATED_WEIGHT
  Serial.printf("DEMO: empty=%.0f counts, change=%.0f counts (on>=%.0f, off<%.0f), loaded=%d, goal=%.0f g, shown=%.0f g, net=%lu g\n",
                emptyRaw, simDelta, PRESENCE_ON_COUNTS, PRESENCE_OFF_COUNTS, (int)simLoaded, simGoal, wd, (unsigned long)netGrams());
  return;
#endif
  Serial.printf("zero=%ld points=%d total=%.1f g net=%lu g spread=%.1f g stable=%d\n",
                zeroOffset, nPts, lastTotal, (unsigned long)netGrams(), lastSpread, (int)weightStable());
  for (int i = 0; i < nPts; i++) Serial.printf("  %.0f g -> %.0f counts\n", pts[i].g, pts[i].d);
}

void handleSerialLine(char* line) {
  while (*line == ' ') line++;
  if (*line == 0) return;
  char cmd = line[0];
#if DEMO_SIMULATED_WEIGHT
  // Demo mode: the weight is generated, so there is nothing to calibrate ('t' re-zeroes the empty cart).
  if (cmd == 'c' || cmd == 'r') {
    Serial.println("Demo mode: weights are generated, calibration commands are ignored");
    return;
  }
#endif
  if (cmd == 'M') {
#if BENCH_SERIAL_MOTOR && ENABLE_MOTORS
    int l, r;
    if (parseDriveLine(line, false, l, r)) setDriveCommand(l, r);
    else Serial.println("Bad drive line. Example: M,120,120");
#else
    Serial.println("Bench motor commands are disabled in config.h");
#endif
  } else if (cmd == 't') {
    if (scaleBusy()) Serial.println("Busy"); else startHardwareZero();
  } else if (cmd == 'c') {
    float mass = atof(line + 1);
    if (mass < 20) Serial.println("Give the mass in grams, for example c1000");
    else if (scaleBusy()) Serial.println("Busy");
    else { collectStart(COL_CAL, CAL_SAMPLES, mass); Serial.printf("Calibrating with %.0f g, keep it still...\n", mass); }
  } else if (cmd == 'r') {
    nPts = 0; sgn = 1; saveCal(); wd = 0; startW = 0;
    Serial.println("Calibration erased");
  } else if (cmd == 'p') {
    printScaleInfo();
  } else if (cmd == 'w') {
    setWorkerName(line + 1);
    Serial.printf("Worker name: %s\n", workerName);
  } else {
    Serial.println("Commands: t | c<grams> | p | r | w<name> | M,<left>,<right>");
  }
}

// Non-blocking line reader (never uses readStringUntil, which waits up to 1 s).
void serialLoop() {
  while (Serial.available()) {
    char ch = (char)Serial.read();
    if (ch == '\r') continue;
    if (ch == '\n') {
      serBuf[serLen] = 0;
      serLen = 0;
      handleSerialLine(serBuf);
    } else if (serLen < (int)sizeof(serBuf) - 1) {
      serBuf[serLen++] = ch;
    }
  }
}
