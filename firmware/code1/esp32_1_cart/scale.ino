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
  lo = s[SPREAD_TRIM];
  hi = s[SCALE_WIN - 1 - SPREAD_TRIM];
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
  return windowStable && filled >= SCALE_WIN && colKind == COL_NONE;
}

// Net weight since the counting started (grams). This is what the LCD shows.
uint32_t netGrams() {
  float n = wd - startW;                             // wd = weight on the cart (g)
  return n <= 0 ? 0 : (uint32_t)lroundf(n);
}


// The displayed weight restarts at 0 (nothing is lost: the caller banked it first).
void weightRebase() {
  startW = wd;
  lastNet = 0;
  unstableSince = 0;
}

// ---------- setup ----------
void scaleBegin() {
  scale.begin(PIN_HX_DT, PIN_HX_SCK);
  calPrefs.begin("scale2", false);
  loadCal();
  lastOk = millis();
  if (nPts > 0) {
    Serial.printf("Scale: calibration loaded (%d point(s)). Zero the EMPTY cart with TARE (nothing selected) or 't'.\n", nPts);
  } else {
    Serial.println("Scale: NOT calibrated. Zero the empty cart ('t'), put a known mass, send c<grams>.");
  }
}

// ---------- weight update (display only changes when settled) ----------
void keepRemovedItem() {
  if (vegIdx < 0) { lastNet = 0; return; }
  float net = wd - startW;
  if (lastNet >= ITEM_MIN_G && net <= max(REMOVED_G, lastNet * REMOVED_PART)) {
    bankG[vegIdx] += (uint32_t)lroundf(lastNet);
    DBG("Item taken off: %.0f g saved, %s total = %lu g\n", lastNet, vegName(vegIdx), (unsigned long)bankG[vegIdx]);
    startW = wd;
    net = 0;
  }
  lastNet = max(net, 0.0f);
}

float trimmedMean(long* a, int n) {
  for (int i = 1; i < n; i++) {
    long k = a[i];
    int j = i - 1;
    while (j >= 0 && a[j] > k) { a[j + 1] = a[j]; j--; }
    a[j + 1] = k;
  }
  int cut = n / 5;
  int64_t sum = 0;
  for (int i = cut; i < n - cut; i++) sum += a[i];
  return (float)((double)sum / (n - 2 * cut));
}

float windowMove() {
  const int half = SCALE_WIN / 2;
  long a[half], b[half];
  for (int i = 0; i < half; i++) {
    a[i] = sampleBuf[(bufIdx + i) % SCALE_WIN];
    b[i] = sampleBuf[(bufIdx + half + i) % SCALE_WIN];
  }
  return fabsf(trimmedMean(b, half) - trimmedMean(a, half));
}

float countsToGrams(float counts) {
  return nPts == 0 ? 0 : fabsf(counts) * pts[nPts - 1].g / pts[nPts - 1].d;
}

void lockReset() { lockN = 0; changeN = 0; unstableSince = 0; }

void updateWeight() {
  if (nPts == 0) { windowStable = false; return; }
  float m;
  long lo, hi;
  if (!windowStats(m, lo, hi)) { windowStable = false; return; }
  float wf = toGrams(m - zeroOffset);
  float move = countsToGrams(windowMove());
  lastSpread = countsToGrams((float)(hi - lo));
  windowStable = move < MOVE_G && lastSpread < NOISE_G;
  if (windowStable && fabsf(wf) < DEAD_G) zeroOffset += lroundf((m - zeroOffset) * ZERO_TRACK);
  if (wf < DEAD_G) wf = 0;
  lastTotal = wf;

  if (windowStable) {
    unstableSince = 0;
    float band = max(LOCK_G, fabsf(lockW) * LOCK_PART);
    bool changed = fabsf(wf - lockW) > band || (wf == 0 && lockW != 0);
    changeN = changed ? changeN + 1 : 0;
    if (lockN == 0 || changeN >= CHANGE_SAMPLES || fabsf(wf - lockW) > 3 * band) {
      changeN = 0;
      lockW = wf;
      lockN = 1;
      wd = roundf(wf);
    } else if (!changed && lockN < LOCK_SAMPLES) {
      lockN++;
      lockW += (wf - lockW) / lockN;
      if (lockN == LOCK_SAMPLES) wd = roundf(lockW);
    }
    if (changeN == 0) keepRemovedItem();
    else windowStable = false;
  } else {
    changeN = 0;
    uint32_t now = millis();
    if (unstableSince == 0) unstableSince = now;
    if (now - unstableSince > UNSTABLE_FORCE_MS && now - lastForce > FORCE_GAP_MS &&
        move < FORCE_MOVE_G && fabsf(wf - wd) > FORCE_MOVE_G) {
      lastForce = now;
      lockN = 0;
      wd = roundf(wf);
      keepRemovedItem();
    }
  }
  if (wd < startW) startW = wd;
}

// ---------- asynchronous measurements (zero / calibration) ----------
void collectStart(uint8_t kind, int target, float mass) {
  colKind = kind;
  colGot = 0;
  colTry = 0;
  colTarget = target;
  colStart = millis();
  colMass = mass;
}

void finishZero(long v) {
  zeroOffset = v;
  saveCal();
  fillWindow(v);
  lockReset();
  wd = 0; startW = 0; lastNet = 0; lastTotal = 0; lastSpread = 0;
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
  lockReset();
  wd = roundf(toGrams(v - zeroOffset));
  startW = 0;
  lastNet = 0;
  unstableSince = 0;
  Serial.printf("CALIBRATED with %d point(s):\n", nPts);
  for (int i = 0; i < nPts; i++) Serial.printf("  %.0f g -> %.0f counts\n", pts[i].g, pts[i].d);
  showMessage("Calibrated", "see Serial", SHORT_MSG_MS, false);
}

void collectFeed(long v) {
  if (colKind == COL_NONE) return;
  colBuf[colGot++] = v;
  if (colGot < colTarget) return;
  int half = colGot / 2;
  float drift = fabsf(trimmedMean(colBuf + half, colGot - half) - trimmedMean(colBuf, half));
  long avg = lroundf(trimmedMean(colBuf, colGot));
  bool moving = (colKind == COL_CAL) ? drift > fabsf((float)(avg - zeroOffset)) * CAL_DRIFT_PART
                                     : countsToGrams(drift) > ZERO_DRIFT_G;
  if (moving) {
    if (++colTry < COLLECT_TRIES) {
      Serial.println("Still moving, measuring again...");
      colGot = 0;
      colStart = millis();
      return;
    }
    colKind = COL_NONE;
    Serial.println("Measurement failed: the cart is not still. Try again.");
    showMessage("Not stable", "try again", SHORT_MSG_MS, false);
    return;
  }
  uint8_t kind = colKind;
  colKind = COL_NONE;
  if (kind == COL_ZERO) finishZero(avg);
  else finishCal(avg, colMass);
}

bool scaleBusy() { return colKind != COL_NONE; }

// Zero of the empty scale (TARE with nothing selected, or serial 't').
void startHardwareZero() {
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
    rawSum += (long)scale.read();
    rawN++;
    lastOk = millis();
    hxEverOk = true;
    if (lastOk - rawPushAt < SAMPLE_MS) return;
    rawPushAt = lastOk;
    long v = (long)(rawSum / rawN);
    rawSum = 0;
    rawN = 0;
    pushSample(v);
    updateWeight();
    collectFeed(v);
  } else if (millis() - lastOk > HX_STALL_MS) {
    Serial.println("HX711 not ready -> power cycle");
    scale.power_down();
    hxRestartAt = millis() + 100;
    filled = 0;
    windowStable = false;
    if (colKind != COL_NONE) { colKind = COL_NONE; Serial.printf("Measurement cancelled: the HX711 stopped after %d of %d readings (check its wires)\n", colGot, colTarget); }
  }
  if (colKind != COL_NONE && millis() - colStart > COLLECT_TIMEOUT_MS) {
    colKind = COL_NONE;
    Serial.printf("Measurement failed: only %d of %d readings from the HX711\n", colGot, colTarget);
    showMessage("TARE FAILED", "check HX711", SHORT_MSG_MS, false);
  }
}

// ---------- USB serial commands ----------
void printScaleInfo() {
  Serial.printf("zero=%ld points=%d total=%.1f g net=%lu g spread=%.1f g stable=%d\n",
                zeroOffset, nPts, lastTotal, (unsigned long)netGrams(), lastSpread, (int)weightStable());
  for (int i = 0; i < nPts; i++) Serial.printf("  %.0f g -> %.0f counts\n", pts[i].g, pts[i].d);
}

void handleSerialLine(char* line) {
  while (*line == ' ') line++;
  if (*line == 0) return;
  char cmd = line[0];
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
    nPts = 0; sgn = 1; saveCal(); lockReset(); wd = 0; startW = 0;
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
