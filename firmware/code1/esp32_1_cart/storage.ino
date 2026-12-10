// ---------------------------------------------------------------------
// Time (DS1307 RTC), SD card CSV files, restore after a restart.
//
//  /harvest.csv   time,session,worker,item,grams,source
//  /sessions.csv  time,session,worker,tomato_g,pepper_g,onion_g,total_g,sent
//
// The SD card is optional: without it the cart keeps working and the
// sessions stay in RAM until the phone acknowledges them.
// ---------------------------------------------------------------------

// =============================== time ================================

void rtcBegin() {
  rtcOk = rtc.begin();
  if (!rtcOk) {
    Serial.println("RTC: NOT found (times will be 'no-RTC' until the phone sends the time)");
    return;
  }
  rtcRunning = rtc.isrunning();
  if (!rtcRunning) Serial.println("RTC: found but NOT running (the phone will set the time)");
  else {
    DateTime t = rtc.now();
    Serial.printf("RTC: ok, %04d-%02d-%02d %02d:%02d:%02d (local)\n",
                  t.year(), t.month(), t.day(), t.hour(), t.minute(), t.second());
  }
}

// Unix time in UTC, 0 when no valid clock is available.
uint32_t unixUtcNow() {
  if (rtcOk && rtcRunning) {
    int64_t u = (int64_t)rtc.now().unixtime() - TZ_OFFSET_SEC;
    if (u >= (int64_t)MIN_VALID_UNIX) return (uint32_t)u;
  }
  time_t s = time(nullptr);                  // system clock, set from the phone
  if (s >= (time_t)MIN_VALID_UNIX) return (uint32_t)s;
  return 0;
}

// "2026-12-10 09:31:05" (local time) or "no-RTC"
void formatLocalTime(uint32_t unixUtc, char* out, size_t n) {
  if (unixUtc == 0) { snprintf(out, n, "no-RTC"); return; }
  time_t lt = (time_t)unixUtc + TZ_OFFSET_SEC;
  struct tm tmv;
  gmtime_r(&lt, &tmv);
  snprintf(out, n, "%04d-%02d-%02d %02d:%02d:%02d", tmv.tm_year + 1900, tmv.tm_mon + 1, tmv.tm_mday,
           tmv.tm_hour, tmv.tm_min, tmv.tm_sec);
}

// "2026-12-10 09:31:05" (local) -> unix UTC, 0 if it cannot be read
uint32_t parseLocalTime(const char* s) {
  int y, mo, d, h, mi, se;
  if (sscanf(s, "%d-%d-%d %d:%d:%d", &y, &mo, &d, &h, &mi, &se) != 6) return 0;
  if (y < 2024) return 0;
  int64_t u = (int64_t)DateTime(y, mo, d, h, mi, se).unixtime() - TZ_OFFSET_SEC;
  return u > 0 ? (uint32_t)u : 0;
}

// The phone sends the real time (UTC). Used for the system clock and the RTC.
void applyPhoneTime(uint32_t unixUtc) {
  if (unixUtc < MIN_VALID_UNIX) return;
  struct timeval tv = {(time_t)unixUtc, 0};
  settimeofday(&tv, nullptr);
  if (!rtcOk) return;
  uint32_t local = unixUtc + TZ_OFFSET_SEC;
  bool needSet = !rtcRunning;
  if (!needSet) {
    int64_t diff = (int64_t)rtc.now().unixtime() - (int64_t)local;
    needSet = (diff > RTC_SYNC_LIMIT_S || diff < -RTC_SYNC_LIMIT_S);
  }
  if (needSet) {
    rtc.adjust(DateTime(local));
    rtcRunning = rtc.isrunning();
    Serial.println("RTC: time set from the phone");
  }
}

// ============================== worker ===============================

// The name goes into CSV files: no commas or line breaks.
void setWorkerName(const char* name) {
  char clean[sizeof(workerName)];
  size_t j = 0;
  for (size_t i = 0; name[i] && j < sizeof(clean) - 1; i++) {
    char c = name[i];
    if (c == ',' || c == '\n' || c == '\r' || c == '"') c = ' ';
    clean[j++] = c;
  }
  clean[j] = 0;
  while (j > 0 && clean[j - 1] == ' ') clean[--j] = 0;       // trim the end
  const char* start = clean;
  while (*start == ' ') start++;
  if (*start == 0) start = "-";
  if (strcmp(start, workerName) == 0) return;
  strlcpy(workerName, start, sizeof(workerName));
  prefs.putString("worker", workerName);
}

// =============================== SD card =============================

bool sdMount() {
  spiSD.begin(PIN_SD_SCK, PIN_SD_MISO, PIN_SD_MOSI, PIN_SD_CS);
  return SD.begin(PIN_SD_CS, spiSD, SD_FREQ_HZ);
}

void sdBegin() {
  sdOk = sdMount();
  if (sdOk) {
    sdEverOk = true;
    Serial.printf("SD: ok, %llu MB\n", SD.cardSize() / (1024 * 1024));
    // a power cut during a rewrite of sessions.csv leaves only the .tmp file
    if (!SD.exists(SESSIONS_CSV) && SD.exists(SESSIONS_TMP)) SD.rename(SESSIONS_TMP, SESSIONS_CSV);
  } else {
    Serial.println("SD: NOT found (FAT32 card in the slot? CS=16, SCK=18, MOSI=17, MISO=35). Records will not be saved.");
  }
}

// After a write error the card is re-mounted every 10 s (card re-inserted, loose wire).
void sdFailed() {
  if (!sdOk) return;
  sdOk = false;
  sdRetryAt = millis() + 10000;
  SD.end();
  Serial.println("SD: write error -> will retry");
  showMessage("SD card error", "check the card", SHORT_MSG_MS, false);
}

void storageLoop() {
  if (sdOk || !sdEverOk || (int32_t)(millis() - sdRetryAt) < 0) return;
  sdRetryAt = millis() + 10000;
  if (sdMount()) {
    sdOk = true;
    Serial.println("SD: back");
  }
}

// Appends one line (LF only); writes the header first for a new file.
bool csvAppend(const char* path, const char* header, const char* line) {
  if (!sdOk) return false;
  bool isNew = !SD.exists(path);
  File f = SD.open(path, FILE_APPEND);
  if (!f) { sdFailed(); return false; }
  bool good = true;
  if (isNew) { good &= (f.print(header) > 0); f.write('\n'); }
  good &= (f.print(line) > 0);
  f.write('\n');
  f.close();
  if (!good) { sdFailed(); return false; }
  return true;
}

void writeHarvestRow(uint8_t veg, uint32_t grams, uint32_t ts) {
  char tbuf[24], line[160];
  formatLocalTime(ts, tbuf, sizeof(tbuf));
  snprintf(line, sizeof(line), "%s,%s,%s,%s,%lu,%s", tbuf, sessionId, workerName, vegName(veg),
           (unsigned long)grams, "MEASURED");
  if (!csvAppend(HARVEST_CSV, "time,session,worker,item,grams,source", line)) {
    Serial.println("SD: harvest row NOT saved");
  } else {
    DBG("SD: %s\n", line);
  }
}

void writeSessionRow(uint32_t ts, uint32_t total) {
  char tbuf[24], line[200];
  formatLocalTime(ts, tbuf, sizeof(tbuf));
  snprintf(line, sizeof(line), "%s,%s,%s,%lu,%lu,%lu,%lu,0", tbuf, sessionId, workerName,
           (unsigned long)sessG[0], (unsigned long)sessG[1], (unsigned long)sessG[2], (unsigned long)total);
  if (!csvAppend(SESSIONS_CSV, "time,session,worker,tomato_g,pepper_g,onion_g,total_g,sent", line)) {
    Serial.println("SD: session row NOT saved");
  } else {
    DBG("SD: %s\n", line);
  }
}

// Reads one line (without CR/LF). Returns false at the end of the file.
bool readLine(File& f, char* buf, size_t n) {
  size_t len = 0;
  bool any = false;
  while (f.available()) {
    int c = f.read();
    if (c < 0) break;
    any = true;
    if (c == '\n') break;
    if (c != '\r' && len < n - 1) buf[len++] = (char)c;
  }
  buf[len] = 0;
  return any;
}

int splitFields(char* line, char** fields, int maxFields) {
  int n = 0;
  fields[n++] = line;
  for (char* p = line; *p && n < maxFields; p++) {
    if (*p == ',') { *p = 0; fields[n++] = p + 1; }
  }
  return n;
}

// Opens a CSV and skips to the last RESTORE_TAIL_BYTES (start of a line).
bool openTail(const char* path, File& f) {
  if (!sdOk || !SD.exists(path)) return false;
  f = SD.open(path, FILE_READ);
  if (!f) return false;
  size_t size = f.size();
  if (size > RESTORE_TAIL_BYTES) {
    f.seek(size - RESTORE_TAIL_BYTES);
    char skip[200];
    readLine(f, skip, sizeof(skip));          // drop the partial first line
  }
  return true;
}

// The phone acknowledged a session: sent=1 in sessions.csv (rewritten through a temp file).
void sessionsMarkSent(const char* id) {
  if (!sdOk || !SD.exists(SESSIONS_CSV)) return;
  File in = SD.open(SESSIONS_CSV, FILE_READ);
  if (!in) return;
  SD.remove(SESSIONS_TMP);
  File out = SD.open(SESSIONS_TMP, FILE_WRITE);
  if (!out) { in.close(); sdFailed(); return; }
  char line[220], copy[220];
  char key[40];
  snprintf(key, sizeof(key), ",%s,", id);
  bool changed = false;
  while (readLine(in, line, sizeof(line))) {
    size_t len = strlen(line);
    if (len > 2 && line[len - 2] == ',' && line[len - 1] == '0' && strstr(line, key) != nullptr) {
      line[len - 1] = '1';
      changed = true;
    }
    strlcpy(copy, line, sizeof(copy));
    out.print(copy);
    out.write('\n');
  }
  in.close();
  out.close();
  if (!changed) { SD.remove(SESSIONS_TMP); return; }
  SD.remove(SESSIONS_CSV);
  SD.rename(SESSIONS_TMP, SESSIONS_CSV);
  DBG("SD: session %s marked sent=1\n", id);
}

// ====================== restore after a restart ======================
// Rebuilds the open session and the sessions the phone has not
// acknowledged (sent=0) from the two CSV files. Without an SD card
// nothing can be restored (RAM is lost at a reset).

static int vegFromName(const char* s) {
  for (int i = 0; i < 3; i++) if (strcmp(s, vegName(i)) == 0) return i;
  for (int i = 0; i < 3; i++) if (strcmp(s, VEG_NAME[i]) == 0) return i;
  return productFromLcd(s) >= 0 ? 0 : -1;
}

static void addLoadTo(SessionRec* s, int veg, uint32_t g, uint32_t ts, int8_t product) {
  if (s->nLoads < MAX_LOADS) {
    s->loads[s->nLoads++] = {(uint8_t)veg, g, ts, product};
  }
  if (ts) s->closedTs = ts;
}

void restoreFromSd() {
  if (!sdOk) return;
  char line[220];
  char* f[10];

  // 1) sessions.csv: closed sessions and which of them are still sent=0
  char ids[MAX_PENDING][24];
  int nIds = 0;
  bool currentClosed = false;
  File sf;
  if (openTail(SESSIONS_CSV, sf)) {
    while (readLine(sf, line, sizeof(line))) {
      int n = splitFields(line, f, 10);
      if (n < 8 || strcmp(f[0], "time") == 0) continue;
      if (strcmp(f[1], sessionId) == 0) currentClosed = true;
      if (f[7][0] == '0') {
        if (nIds == MAX_PENDING) {                      // keep the newest ones
          for (int i = 1; i < MAX_PENDING; i++) strcpy(ids[i - 1], ids[i]);
          nIds--;
        }
        strlcpy(ids[nIds++], f[1], sizeof(ids[0]));
      }
    }
    sf.close();
  }
  if (currentClosed) {                                  // power cut after the row was written
    sessionNum++;
    prefs.putUInt("sess", sessionNum);
    makeSessionId();
  }
  for (int i = 0; i < nIds; i++) {
    memset(&pend[i], 0, sizeof(SessionRec));
    pend[i].used = true;
    strlcpy(pend[i].id, ids[i], sizeof(pend[i].id));
  }

  // 2) harvest.csv: the loads of those sessions and of the open session
  File hf;
  if (openTail(HARVEST_CSV, hf)) {
    while (readLine(hf, line, sizeof(line))) {
      int n = splitFields(line, f, 10);
      if (n < 6 || strcmp(f[0], "time") == 0) continue;
      int veg = vegFromName(f[3]);
      int8_t product = (int8_t)productFromLcd(f[3]);
      uint32_t g = strtoul(f[4], nullptr, 10);
      if (veg < 0 || g == 0) continue;
      uint32_t ts = parseLocalTime(f[0]);
      if (strcmp(f[1], sessionId) == 0) {
        sessLoads++;
        sessG[veg] += g;
        addLoadTo(&openSess, veg, g, ts, product);
        continue;
      }
      for (int i = 0; i < nIds; i++) {
        if (strcmp(f[1], pend[i].id) == 0) { addLoadTo(&pend[i], veg, g, ts, product); break; }
      }
    }
    hf.close();
  }
  if (nIds > 0 || sessLoads > 0) {
    Serial.printf("Restored from SD: %d pending session(s), open session %s with %d load(s)\n", nIds, sessionId, sessLoads);
  }
}
