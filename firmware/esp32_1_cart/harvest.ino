// ---------------------------------------------------------------------
// Buttons and harvest logic.
//
//  TOMATO / PEPPER / ONION  choose the vegetable. The previous vegetable's
//                           weight is BANKED, the new one starts at 0.00 kg.
//  TARE (vegetable active)  bank the shown weight, the display restarts at 0,
//                           the same vegetable stays selected.
//                           The LCD shows "Taring..." then 0.00 kg.
//  TARE (nothing selected)  re-zero the EMPTY scale (see IDLE_TARE_REZERO).
//  item taken off           its weight is banked too, the display returns to 0.
//  FINISH                   bank + save every banked vegetable (name + weight):
//                           one SD row and one "load" to the phone each, then the
//                           harvest is closed ("finish"): the app makes the label.
//                           The LCD shows "Tomato completed" + weight for each one,
//                           then "Sent to app" + total.
//                           (ONE_PRESS_FINISH 0: the closing needs a second press.)
//
// Every action that reads the weight waits (up to STABLE_WAIT_MS) for a
// settled reading, without blocking the loop.
// ---------------------------------------------------------------------

const char* vegName(int v) {
  if (btnName[v][0] == 0) return VEG_NAME[v];
  int p = productFromApp(btnName[v]);
  if (p >= 0) return PRODUCTS[p].lcd;
  static char other[3][12];
  bool latin = true;
  for (const char* c = btnName[v]; *c; c++) if (*c < 32 || *c > 126 || *c == ',') latin = false;
  if (latin) strlcpy(other[v], btnName[v], sizeof(other[v]));
  else snprintf(other[v], sizeof(other[v]), "Button %d", v + 1);
  return other[v];
}

int8_t vegProduct(int v) {
  return (int8_t)(btnName[v][0] ? productFromApp(btnName[v]) : productFromLcd(VEG_NAME[v]));
}

void namesLoop() {
  if (!namesWaiting || job != JOB_NONE) return;
  for (int v = 0; v < 3; v++) {
    if (strcmp(btnName[v], btnNext[v]) == 0) continue;
    if (bankG[v] > 0 || sessG[v] > 0 || (vegIdx == v && netGrams() >= ITEM_MIN_G)) return;
  }
  namesWaiting = false;
  for (int v = 0; v < 3; v++) {
    if (strcmp(btnName[v], btnNext[v]) == 0) continue;
    strlcpy(btnName[v], btnNext[v], sizeof(btnName[v]));
    prefs.putString((String("p") + v).c_str(), btnName[v]);
    Serial.printf("Button %d = %s\n", v + 1, vegName(v));
    char l1[20];
    snprintf(l1, sizeof(l1), "Button %d:", v + 1);
    showMessage(l1, vegName(v), SHORT_MSG_MS, false);
  }
}

void makeSessionId() {
  snprintf(sessionId, sizeof(sessionId), "%s-%06lu", CART_NUMBER, (unsigned long)sessionNum);
  strlcpy(openSess.id, sessionId, sizeof(openSess.id));
  openSess.used = true;
}

void harvestBegin() {
  memset(&openSess, 0, sizeof(openSess));
  memset(pend, 0, sizeof(pend));
  sessionNum = prefs.getUInt("sess", 1);
  if (sessionNum == 0) sessionNum = 1;
  makeSessionId();
  for (int i = 0; i < 3; i++) {
    String p = prefs.getString((String("p") + i).c_str(), "");
    strlcpy(btnName[i], p.c_str(), sizeof(btnName[i]));
    strlcpy(btnNext[i], p.c_str(), sizeof(btnNext[i]));
  }
  String w = prefs.getString("worker", "-");
  strlcpy(workerName, w.c_str(), sizeof(workerName));
  Serial.printf("Session %s, worker \"%s\"\n", sessionId, workerName);
}

// ---------------- pending (closed, not yet acknowledged) sessions ----------------

SessionRec* allocPending() {
  for (int i = 0; i < MAX_PENDING; i++) if (!pend[i].used) return &pend[i];
  Serial.println("Pending list full: the oldest session is only on the SD card now");
  for (int i = 1; i < MAX_PENDING; i++) pend[i - 1] = pend[i];
  memset(&pend[MAX_PENDING - 1], 0, sizeof(SessionRec));
  return &pend[MAX_PENDING - 1];
}

SessionRec* findSession(const char* id) {
  if (strcmp(openSess.id, id) == 0) return &openSess;
  for (int i = 0; i < MAX_PENDING; i++) if (pend[i].used && strcmp(pend[i].id, id) == 0) return &pend[i];
  return nullptr;
}

int pendingCount() {
  int n = 0;
  for (int i = 0; i < MAX_PENDING; i++) if (pend[i].used) n++;
  return n;
}

// The phone has the session in the cloud: forget it (sent=1 on the SD card).
void acknowledgeSession(const char* id) {
  for (int i = 0; i < MAX_PENDING; i++) {
    if (pend[i].used && strcmp(pend[i].id, id) == 0) {
      for (int j = i + 1; j < MAX_PENDING; j++) pend[j - 1] = pend[j];
      memset(&pend[MAX_PENDING - 1], 0, sizeof(SessionRec));
      break;
    }
  }
  sessionsMarkSent(id);
}

// ---------------- saving ----------------

// One vegetable saved: SD row + phone message.
void addLoad(uint8_t veg, uint32_t grams) {
  if (grams == 0) return;
  uint32_t ts = unixUtcNow();
  sessLoads++;                                    // seq of this load
  sessG[veg] += grams;
  if (openSess.nLoads < MAX_LOADS) openSess.loads[openSess.nLoads++] = {veg, grams, ts, vegProduct(veg)};
  else Serial.println("Warning: more loads than MAX_LOADS in RAM (all are on the SD card)");
  writeHarvestRow(veg, grams, ts);
  bleOnLoad(sessionId, sessLoads, veg, grams, ts);
}

void bankCurrent() {
  if (vegIdx >= 0) bankG[vegIdx] += netGrams();
}

void resetOpenSession() {
  memset(&openSess, 0, sizeof(openSess));
  sessLoads = 0;
  for (int i = 0; i < 3; i++) { sessG[i] = 0; bankG[i] = 0; }
}

// ---------------- the three actions ----------------

void doVegetable(int v) {
  if (vegIdx >= 0) bankCurrent();                 // keep what the previous vegetable got
  weightRebase();                                 // the new one starts at 0.00 kg
  vegIdx = v;
  DBG("Vegetable: %s\n", vegName(v));
}

void doTare() {
  bankCurrent();
  if (vegIdx >= 0) DBG("TARE: %s banked = %lu g\n", vegName(vegIdx), (unsigned long)bankG[vegIdx]);
  weightRebase();
}

void closeSession() {
  uint32_t total = sessG[0] + sessG[1] + sessG[2];
  uint32_t ts = unixUtcNow();
  writeSessionRow(ts, total);

  SessionRec* p = allocPending();                 // kept until the phone acknowledges it
  *p = openSess;
  p->used = true;
  p->closedTs = ts;
  bool toPhone = bleOnFinish(p, sessLoads);

  Serial.printf("HARVEST CLOSED: %s total %lu g (T %lu, P %lu, O %lu) %s\n", sessionId, (unsigned long)total,
                (unsigned long)sessG[0], (unsigned long)sessG[1], (unsigned long)sessG[2],
                toPhone ? "-> sent to the phone" : "-> pending (phone not connected)");

  sessionNum++;                                   // never reused (saved after the row is on the SD card)
  prefs.putUInt("sess", sessionNum);
  for (int i = 0; i < 3; i++) { finalG[i] = sessG[i]; strlcpy(finalName[i], vegName(i), sizeof(finalName[i])); }
  finalG[3] = total;
  finalNext = 0;
  finalSent = toPhone;
  ackWaiting = false;
  resetOpenSession();
  makeSessionId();

  nextFinalScreen();                              // "Tomato completed" ... then "Sent to app"
}

void doFinish() {
  if (vegIdx >= 0) {
    bankCurrent();
    uint32_t saved = 0;
    int nSaved = 0, lastVeg = 0;
    for (int v = 0; v < 3; v++) {
      if (bankG[v] == 0) continue;
      addLoad(v, bankG[v]);
      saved += bankG[v];
      bankG[v] = 0;
      nSaved++;
      lastVeg = v;
    }
    vegIdx = -1;
    weightRebase();                               // deep tare: counters cleared, next vegetable starts at 0
#if ONE_PRESS_FINISH
    if (sessLoads > 0) { closeSession(); return; }
#endif
    if (nSaved == 0) {
      Serial.println("FINISH: nothing to save (0 g)");
      showMessage("Nothing to save", "Weight: 0.00 kg", SHORT_MSG_MS, false);
    } else if (SAVED_MSG_MS > 0) {
      char l1[20], l2[20];
      if (nSaved == 1) snprintf(l1, sizeof(l1), "Saved %s", vegName(lastVeg));
      else snprintf(l1, sizeof(l1), "Saved %d items", nSaved);
      snprintf(l2, sizeof(l2), "Weight: %.2f kg", saved / 1000.0);
      showMessage(l1, l2, SAVED_MSG_MS, false);
    }
  } else if (sessLoads > 0) {
    closeSession();
  } else {
    Serial.println("FINISH: nothing saved in this session");
    showMessage("Nothing to send", "pick a vegetable", SHORT_MSG_MS, false);
  }
}

// ---------------- jobs waiting for a settled weight ----------------

void startJob(uint8_t kind, int arg) {
  job = kind;
  jobArg = arg;
  jobStart = millis();
}

void jobLoop() {
  if (job == JOB_NONE) return;
  if (!weightStable() && millis() - jobStart < STABLE_WAIT_MS) return;
  if (!weightStable()) Serial.println("Warning: weight not settled, using the displayed value");
  uint8_t kind = job;
  job = JOB_NONE;
  if (kind == JOB_VEG) doVegetable(jobArg);
  else if (kind == JOB_TARE) doTare();
  else if (kind == JOB_FINISH) doFinish();
}

// ---------------- buttons ----------------

void onButton(int i) {
  if (msgActive && msgFinal) {                    // end-of-harvest screen: any button dismisses it
    clearMessage();
    if (i == B_FINISH || i == B_TARE) return;     // do not act on that press
  }
  if (job != JOB_NONE || scaleBusy()) {           // busy: remember the press, do it right after
    bool same = (job == JOB_VEG && jobArg == i) || (i == B_TARE && (job == JOB_TARE || scaleBusy()));
    if (job != JOB_FINISH && !same) btnQueued = i;
    return;
  }
  // The zero of the empty scale (TARE, nothing selected) is needed BEFORE calibrating.
  bool isZero = (i == B_TARE && vegIdx < 0);
  if (nPts == 0 && !isZero) { Serial.println("Not calibrated: zero the empty cart (TARE), then send c<grams>"); return; }
  if (i <= B_ONION) {
    if (vegIdx == i) return;                      // same vegetable: ignore
    startJob(JOB_VEG, i);
  } else if (i == B_TARE) {
    if (vegIdx >= 0) { clearMessage(); startJob(JOB_TARE, 0); }
    else {
#if IDLE_TARE_REZERO
      startHardwareZero();
#endif
    }
  } else if (i == B_FINISH) {
    startJob(JOB_FINISH, 0);
  }
}

void checkButtons() {                             // debounced, one action per press
  uint32_t now = millis();
  if (btnQueued >= 0 && job == JOB_NONE && !scaleBusy()) {
    int i = btnQueued;
    btnQueued = -1;
    onButton(i);
  }
  for (int i = 0; i < N_BUTTONS; i++) {
    bool raw = (digitalRead(BTN_PINS[i]) == LOW);
    if (raw != btnRaw[i]) { btnRaw[i] = raw; btnChange[i] = now; }
    if (now - btnChange[i] >= DEBOUNCE_MS && raw != btnStable[i]) {
      btnStable[i] = raw;
      if (raw) { onButton(i); lastLcd = 0; }      // only on the press; the LCD is redrawn at once
    }
  }
}
