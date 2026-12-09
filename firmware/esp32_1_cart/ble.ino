// ---------------------------------------------------------------------
// Bluetooth (BLE, NimBLE) link to the NESMA app. Protocol v1, exactly
// what the app already implements (lib/services/cart/cart_protocol.dart):
//
//  cart -> phone (TX, notify, one JSON per message, '\n' at the end)
//    hello         {"type":"hello","cart":"NESMA-CART-0142","fw":"1.0","pending":1}
//    weight_update {"type":"weight_update","session":"0142-000012","product":0,"kg":1.250}
//    load          {"type":"load","session":"0142-000012","seq":1,"product":0,"name":"..","kg":1.250,"ts":1765190000}
//    finish        {"type":"finish","session":"0142-000012","seq":3,"loads":2,"ts":1765190600}
//  phone -> cart (RX, write)
//    config {"type":"config","products":["..","..",".."],"time":1765190000,"worker":"Amira"}
//    ack    {"type":"ack","session":"0142-000012"}      session is published: sent=1
//    resend {"type":"resend","session":"0142-000012"}   send all its messages again
//
// The cart works without a phone. When the phone (re)connects, the cart
// sends hello and then every session that was not acknowledged.
// ---------------------------------------------------------------------

#if ENABLE_BLE

static String bleProducts[3];              // names received from the app (UTF-8)

class BleServerCallbacks : public NimBLEServerCallbacks {
  void onConnect(NimBLEServer* server, NimBLEConnInfo& info) override {
    Serial.println("BLE: phone connected");
  }
  void onDisconnect(NimBLEServer* server, NimBLEConnInfo& info, int reason) override {
    bleSubscribed = false;
    bleMtu = 23;
    Serial.printf("BLE: phone disconnected (reason %d), advertising again\n", reason);
  }
  void onMTUChange(uint16_t mtu, NimBLEConnInfo& info) override {
    bleMtu = mtu;
    Serial.printf("BLE: MTU %u\n", mtu);
  }
};

class BleTxCallbacks : public NimBLECharacteristicCallbacks {
  // The app enables notifications as the LAST step of its connection: only
  // now is it ready to receive hello and the stored sessions.
  void onSubscribe(NimBLECharacteristic* c, NimBLEConnInfo& info, uint16_t subValue) override {
    bleSubscribed = (subValue != 0);
    if (bleSubscribed) bleHelloPending = true;
  }
};

class BleRxCallbacks : public NimBLECharacteristicCallbacks {
  // Runs in the BLE task: copy the message, handle it in loop().
  void onWrite(NimBLECharacteristic* c, NimBLEConnInfo& info) override {
    RxMsg m;
    NimBLEAttValue v = c->getValue();
    size_t n = v.length() < sizeof(m.data) - 1 ? v.length() : sizeof(m.data) - 1;
    memcpy(m.data, v.data(), n);
    m.data[n] = 0;
    xQueueSend(bleRxQueue, &m, 0);
  }
};

static BleServerCallbacks bleServerCb;
static BleTxCallbacks bleTxCb;
static BleRxCallbacks bleRxCb;

void bleBegin() {
  for (int i = 0; i < 3; i++) bleProducts[i] = prefs.getString((String("p") + i).c_str(), "");
  bleRxQueue = xQueueCreate(8, sizeof(RxMsg));

  if (!NimBLEDevice::init(CART_ID)) {
    Serial.println("BLE: init FAILED (the cart works without the phone)");
    return;
  }
  NimBLEDevice::setMTU(BLE_MTU);
  NimBLEServer* server = NimBLEDevice::createServer();
  server->setCallbacks(&bleServerCb);
  server->advertiseOnDisconnect(true);                    // reconnects need no reboot

  NimBLEService* service = server->createService(BLE_SERVICE_UUID);
  txChar = service->createCharacteristic(BLE_TX_UUID, NIMBLE_PROPERTY::NOTIFY);
  txChar->setCallbacks(&bleTxCb);
  NimBLECharacteristic* rx = service->createCharacteristic(BLE_RX_UUID, NIMBLE_PROPERTY::WRITE);
  rx->setCallbacks(&bleRxCb);
  service->start();

  // The app finds the cart by NAME: it is in the advertisement itself, the
  // 128-bit service UUID goes in the scan response (not both in 31 bytes).
  NimBLEAdvertising* adv = NimBLEDevice::getAdvertising();
  adv->enableScanResponse(true);
  NimBLEAdvertisementData advData;
  advData.setFlags(BLE_HS_ADV_F_DISC_GEN | BLE_HS_ADV_F_BREDR_UNSUP);
  advData.setName(CART_ID);
  adv->setAdvertisementData(advData);
  NimBLEAdvertisementData scanData;
  scanData.setCompleteServices(NimBLEUUID(BLE_SERVICE_UUID));
  adv->setScanResponseData(scanData);
  adv->start();
  Serial.printf("BLE: advertising as %s\n", CART_ID);
}

// ---------------- message builders ----------------

static String kgText(uint32_t grams) { return String(grams / 1000.0, 3); }

static String finishJson(JsonDocument& d) {
  String out;
  serializeJson(d, out);
  out += '\n';
  return out;
}

static String msgHello() {
  JsonDocument d;
  d["type"] = "hello";
  d["cart"] = CART_ID;
  d["fw"] = FW_VERSION;
  d["pending"] = pendingCount();
  return finishJson(d);
}

static String msgLoad(const char* id, int seq, uint8_t veg, uint32_t grams, uint32_t ts) {
  JsonDocument d;
  d["type"] = "load";
  d["session"] = id;
  d["seq"] = seq;
  d["product"] = veg;
  if (bleProducts[veg].length() > 0) d["name"] = bleProducts[veg];
  d["kg"] = serialized(kgText(grams));
  if (ts >= MIN_VALID_UNIX) d["ts"] = ts;
#if DEMO_SIMULATED_WEIGHT
  d["sim"] = true;                                        // ignored by the app; marks simulated data
#endif
  return finishJson(d);
}

static String msgFinish(const char* id, int loads, uint32_t ts) {
  JsonDocument d;
  d["type"] = "finish";
  d["session"] = id;
  d["seq"] = loads + 1;
  d["loads"] = loads;
  if (ts >= MIN_VALID_UNIX) d["ts"] = ts;
  return finishJson(d);
}

static String msgWeight() {
  JsonDocument d;
  d["type"] = "weight_update";
  if (vegIdx >= 0 || sessLoads > 0) d["session"] = sessionId;
  if (vegIdx >= 0) d["product"] = vegIdx;
  d["kg"] = serialized(kgText(netGrams()));
  return finishJson(d);
}

// ---------------- queue ----------------

static void bleEnqueue(const String& s) {
  if (!bleSubscribed) return;
  if (bleQueue.size() >= BLE_QUEUE_MAX) bleQueue.pop_front();   // the replay at the next connection covers it
  bleQueue.push_back(s);
}

// All loads of a session, then (for a closed session) its finish.
static void enqueueSession(const SessionRec& s, bool closed) {
  for (int i = 0; i < s.nLoads; i++) bleEnqueue(msgLoad(s.id, i + 1, s.loads[i].veg, s.loads[i].grams, s.loads[i].ts));
  if (closed) bleEnqueue(msgFinish(s.id, s.nLoads, s.closedTs));
}

void bleOnLoad(const char* id, int seq, uint8_t veg, uint32_t grams, uint32_t ts) {
  if (!bleSubscribed) return;                              // it is on the SD card / in RAM: replayed later
  bleEnqueue(msgLoad(id, seq, veg, grams, ts));
}

// Returns true when the phone is connected (the finish is on its way).
bool bleOnFinish(SessionRec* s, int loadCount) {
  if (!bleSubscribed) return false;
  bleEnqueue(msgFinish(s->id, loadCount, s->closedTs));
  return true;
}

// hello + everything not acknowledged, oldest first, then the open session.
static void startReplay() {
  bleEnqueue(msgHello());
  for (int i = 0; i < MAX_PENDING; i++) {
    if (pend[i].used && pend[i].nLoads > 0) enqueueSession(pend[i], true);
  }
  if (openSess.nLoads > 0) enqueueSession(openSess, false);
  DBG("BLE: hello + replay queued (%d pending)\n", pendingCount());
}

// ---------------- messages from the phone ----------------

static bool validId(const char* s) {
  size_t n = strlen(s);
  if (n == 0 || n >= sizeof(openSess.id)) return false;
  for (size_t i = 0; i < n; i++) {
    if (!isalnum((unsigned char)s[i]) && s[i] != '-' && s[i] != '_') return false;
  }
  return true;
}

static void handlePhoneMessage(const char* raw) {
  JsonDocument d;
  if (deserializeJson(d, raw)) {
    DBG("BLE: bad message ignored: %s\n", raw);
    return;
  }
  const char* type = d["type"] | "";

  if (strcmp(type, "config") == 0) {
    JsonArrayConst list = d["products"];
    if (list.size() == 3) {
      for (int i = 0; i < 3; i++) {
        bleProducts[i] = String((const char*)(list[i] | ""));
        prefs.putString((String("p") + i).c_str(), bleProducts[i]);
      }
    }
    uint32_t t = d["time"] | 0UL;
    if (t >= MIN_VALID_UNIX) applyPhoneTime(t);
    const char* w = d["worker"] | "";
    if (w[0] != 0) setWorkerName(w);
    Serial.printf("BLE config: products %s | %s | %s, worker \"%s\"\n", bleProducts[0].c_str(),
                  bleProducts[1].c_str(), bleProducts[2].c_str(), workerName);
    return;
  }

  const char* id = d["session"] | "";
  if (!validId(id)) return;
  if (strcmp(type, "ack") == 0) {
    acknowledgeSession(id);
    Serial.printf("BLE: ACK %s (published)\n", id);
    if (finalNext >= 0) ackWaiting = true;                 // the final weights are on the LCD: show it after them
    else showMessage("Label published", "on the phone", SHORT_MSG_MS, false);
  } else if (strcmp(type, "resend") == 0) {
    SessionRec* s = findSession(id);
    Serial.printf("BLE: RESEND %s%s\n", id, s ? "" : " (unknown)");
    if (s) enqueueSession(*s, s != &openSess);
  }
}

// ---------------- main loop part ----------------

void bleLoop() {
  RxMsg m;
  while (xQueueReceive(bleRxQueue, &m, 0) == pdTRUE) handlePhoneMessage(m.data);

  if (bleHelloPending) {
    bleHelloPending = false;
    if (bleSubscribed) startReplay();
  }
  if (!bleSubscribed || txChar == nullptr) {
    if (!bleQueue.empty() || bleCur.length() > 0) { bleQueue.clear(); bleCur = ""; bleCurOff = 0; }
    return;
  }

  uint32_t now = millis();
  if (now - bleLastSend < BLE_NOTIFY_GAP_MS) return;

  if (bleCurOff >= bleCur.length()) {                      // nothing in progress: take the next message
    bleCur = "";
    bleCurOff = 0;
    if (!bleQueue.empty()) {
      bleCur = bleQueue.front();
      bleQueue.pop_front();
    } else if (now - bleLastWeight >= BLE_WEIGHT_MS) {     // idle: live weight (display only, never saved)
      bleLastWeight = now;
      bleCur = msgWeight();
    } else {
      return;
    }
  }

  size_t payload = bleMtu > 23 ? (size_t)bleMtu - 3 : 20;  // longer messages are sent in chunks
  if (payload > 240) payload = 240;
  size_t n = bleCur.length() - bleCurOff;
  if (n > payload) n = payload;
  txChar->setValue((const uint8_t*)bleCur.c_str() + bleCurOff, n);
  if (txChar->notify()) {
    bleCurOff += n;
    bleLastSend = now;
  }                                                        // else: try again on the next pass
}

#else  // ---------------- Bluetooth disabled ----------------

void bleBegin() {}
void bleLoop() {}
void bleOnLoad(const char* id, int seq, uint8_t veg, uint32_t grams, uint32_t ts) {}
bool bleOnFinish(SessionRec* s, int loadCount) { return false; }

#endif
