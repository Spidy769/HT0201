// ═══════════════════════════════════════════════════════════
//  HT0201 — BIFROST LINK FIRMWARE v1.3
//  Phone (BIFROST app) --Wi-Fi/UDP--> this ESP32 --SBUS--> ESP-FC ESP32
//
//  v1.3 (2026-12-12), after the first pull test:
//    - Arming needs a STABLE link: packets with no gap over 250 ms for
//      the last 2 s. A stale "M,FLY" delivered late in a burst after a
//      Wi-Fi stall (seen: a 3 s lag) is refused with ERR,LINK_UNSTABLE.
//    - Arm request expires after 1.5 s (was 3 s).
//    - Throttle shaping (cap + rise limit) is built in but switched OFF
//      (THR_CAP_US / THR_RISE_US_PER_S); throttle behaves as in v1.2.
//    - Link monitor: every second prints packets/s, longest gap, gaps over
//      100 ms and the phone's signal (dBm). Boot scans nearby Wi-Fi
//      channels. Radio at full TX power.
//
//  v1.2 (2026-12-11) = v1.1 + one change: no data byte of an SBUS frame
//    may equal 0x0F. ESP-FC v0.2.1 syncs only on the 0x0F start byte (no
//    gap or end-byte check), so a 0x0F inside the frame made it lock
//    mid-frame forever (garbage channels + failsafe). safeFrame() flips
//    the lowest-weight bit that removes it: at most 1 unit (0.6 us) on
//    R/P/Y, 4 units (2.5 us) on throttle. Verified on 300k random frames.
//
//  Built from VALKYRIE firmware v3.2. Stripped to the flight link only.
//  Same Wi-Fi name, password, port and packet format, so the app
//  works unchanged.
//
//  ARMING (new):
//    - App "FLIGHT" switch sends M,FLY  -> arm is REQUESTED
//    - Drone arms only when the next F packet has throttle <= 1050
//    - App "DRIVE" switch sends M,DRIVE -> disarm (motors stop, even in the air)
//    - E-stop (E)                       -> disarm + lock until next M,FLY
//    - Armed but no F packet for 800 ms -> disarm (app left the flight screen)
//    - No packets at all for 800 ms     -> disarm + SBUS failsafe flag
//  Opening the app no longer arms anything by itself.
//
//  ESP-FC setup expected:
//    Receiver: SBUS on UART2 (GPIO 32), channel map AETR1234
//    Modes:    ARM   on AUX1 1700-2100
//              ANGLE on AUX2 1700-2100 (AUX2 is always sent high)
//    Failsafe: stage 2 = DROP (for the first hovers)
// ═══════════════════════════════════════════════════════════

#include <WiFi.h>
#include <WiFiUdp.h>
#include <esp_system.h>
#include <esp_wifi.h>

// ── PINS ────────────────────────────────────────────────────
#define PIN_SBUS_TX   17   // -> ESP-FC GPIO 32 (UART2 RX)
#define PIN_SBUS_RX   16   // unused, required by Serial2.begin
#define PIN_BATT_ADC  34   // battery divider midpoint
#define PIN_LED        2   // onboard LED

// ── CONFIG ──────────────────────────────────────────────────
const char* AP_SSID     = "VALKYRIE_AP";   // kept so the app's Wi-Fi screen still works
#include "secrets.h"                        // AP password lives here (git-ignored); see secrets.example.h
const char* AP_PASSWORD = BIFROST_AP_PASSWORD;
const int   UDP_PORT    = 4210;

// If the ESP-FC Receiver tab shows no stick movement, flip this.
const bool SBUS_INVERT = true;

const unsigned long LINK_TIMEOUT_MS   = 800;   // no packets this long = link lost (300 was too strict for phone Wi-Fi)
const unsigned long ARM_PENDING_MS    = 1500;  // arm request expires after this (v1.3: was 3000)
const unsigned long LINK_JITTER_MS    = 250;   // a packet gap longer than this = link not stable
const unsigned long ARM_STABLE_MS     = 2000;  // link must be stable this long before arming
// Throttle shaping is built in but SWITCHED OFF for now (owner's call, 2026-12-12):
// 2000 / 1e6 = throttle passes through exactly as in v1.2.
// To switch on: THR_CAP_US 1700, THR_RISE_US_PER_S 500.
const int           THR_CAP_US        = 2000;  // app 100% -> this
const float         THR_RISE_US_PER_S = 1e6f;  // max throttle increase rate (us per second)
const int           AP_CHANNEL        = 1;     // Wi-Fi channel (1, 6 or 11). 2026-12-12: ch6 shares a -49 dBm RVCE AP; ch1 strongest is -78 dBm
const unsigned long STATS_MS          = 1000;  // link monitor print interval
const unsigned long SBUS_INTERVAL_MS  = 14;
const unsigned long TELEMETRY_MS      = 200;
const unsigned long BATT_SAMPLE_MS    = 50;
const int           ARM_MAX_THROTTLE  = 1050;

// Battery divider: R_TOP from battery + to GPIO34, R_BOT from GPIO34 to GND.
// Measured values: 10k on top, two 1k in series on the bottom.
// A full 3S (12.6 V) gives about 2.1 V on the pin.
const float R_TOP    = 9900.0f;
const float R_BOT    = 1976.0f;
const float BATT_CAL = 1.00f;    // adjust until the app matches your multimeter
const int   BATT_LOW_MV  = 10500; // 3.5 V/cell -> land now
const int   BATT_CRIT_MV =  9900; // 3.3 V/cell -> should already be on the ground

#define SBUS_MIN  172
#define SBUS_MID  992
#define SBUS_MAX  1811

// ── STATE ───────────────────────────────────────────────────
enum ArmState { DISARMED, ARM_PENDING, ARMED };
ArmState      armState        = DISARMED;
unsigned long armRequestedAt  = 0;
bool          emergencyLatched = false;

int flightThrottle = 1000;
int flightYaw      = 1500;
int flightPitch    = 1500;
int flightRoll     = 1500;

WiFiUDP       udp;
char          rxBuf[256];
IPAddress     remoteIP;
uint16_t      remotePort   = 0;
bool          linkUp       = false;
unsigned long lastPacketMs = 0;
unsigned long linkStableSince = 0;   // time of the last gap > LINK_JITTER_MS
float         thrOut       = 1000;   // throttle actually sent (scaled + rise-limited)
// link monitor (v1.3)
unsigned long statPkts = 0, statMaxGap = 0, statGaps100 = 0, lastStats = 0;
unsigned long statMaxLoopUs = 0, lastLoopUs = 0;   // longest pause of BIFROST's own loop
unsigned long lastFlightMs = 0;   // last valid F packet

float battMvFilt = 0;
int   battMv     = 0;
bool  battLow    = false;

HardwareSerial sbusSerial(2);
uint16_t ch[16];
uint8_t  frame[25];

// ── HELPERS ─────────────────────────────────────────────────
void sendToApp(const String& msg) {
  if (remotePort == 0) return;
  udp.beginPacket(remoteIP, remotePort);
  udp.print(msg);
  udp.endPacket();
}

void disarm(const char* reason) {
  if (armState != DISARMED) Serial.printf("[ARM] DISARMED (%s)\n", reason);
  armState       = DISARMED;
  flightThrottle = 1000;
  flightYaw = flightPitch = flightRoll = 1500;
}

uint16_t toSBUS(int us) {
  return (uint16_t)constrain(map(us, 1000, 2000, SBUS_MIN, SBUS_MAX), SBUS_MIN, SBUS_MAX);
}

bool inRange(int v) { return v >= 900 && v <= 2100; }

// ── PACKETS ─────────────────────────────────────────────────
void handleFlight(const String& line) {
  int c1 = line.indexOf(',');
  int c2 = line.indexOf(',', c1 + 1);
  int c3 = line.indexOf(',', c2 + 1);
  int c4 = line.indexOf(',', c3 + 1);
  if (c1 < 0 || c2 < 0 || c3 < 0 || c4 < 0) return;

  int thr   = line.substring(c1 + 1, c2).toInt();
  int yaw   = line.substring(c2 + 1, c3).toInt();
  int pitch = line.substring(c3 + 1, c4).toInt();
  int roll  = line.substring(c4 + 1).toInt();
  if (!inRange(thr) || !inRange(yaw) || !inRange(pitch) || !inRange(roll)) return;
  if (emergencyLatched) return;
  lastFlightMs = millis();

  if (armState == ARM_PENDING) {
    if (thr <= ARM_MAX_THROTTLE) {
      armState = ARMED;
      lastFlightMs = millis();
      Serial.println("[ARM] ARMED");
    } else {
      return;  // wait for throttle to come down; pending request expires on its own
    }
  }

  if (armState == ARMED) {
    flightThrottle = thr;
    flightYaw      = yaw;
    flightPitch    = pitch;
    flightRoll     = roll;
  }
}

void handleMode(const String& line) {
  String m = line.substring(2);
  m.trim();

  if (m == "FLY") {
    // v1.3: refuse to arm unless packets have flowed without a stall for
    // ARM_STABLE_MS. Blocks a late, buffered "M,FLY" from arming the drone.
    if (armState == DISARMED && millis() - linkStableSince < ARM_STABLE_MS) {
      sendToApp("ERR,LINK_UNSTABLE\n");
      Serial.printf("[ARM] Refused: link stable only %lu ms (need %lu)\n",
                    millis() - linkStableSince, ARM_STABLE_MS);
      return;   // E-stop latch (if any) stays set
    }
    emergencyLatched = false;
    if (armState == DISARMED) {
      armState       = ARM_PENDING;
      armRequestedAt = millis();
      Serial.println("[ARM] Arm requested — waiting for throttle at zero");
    }
  } else if (m == "DRIVE" || m == "IDLE") {
    // The app switches screens without waiting for a reply, so refusing here
    // would leave the drone armed with nobody controlling it. Always disarm.
    disarm("app switch");
  } else if (m == "DEMO") {
    sendToApp("ERR,DEMO_DISABLED\n");          // autonomous demo removed on purpose
  }
}

void parseLine(const String& line) {
  if (line.length() == 0) return;
  switch (line.charAt(0)) {
    case 'F': handleFlight(line); break;
    case 'M': handleMode(line);   break;
    case 'E':
      emergencyLatched = true;
      disarm("EMERGENCY STOP");
      break;
    case 'D':
      // The app keeps sending D packets for ~0.5 s while it animates the
      // DRIVE -> FLIGHT switch, so only an ARMED drone is disarmed here.
      // A pending arm request must survive that animation.
      if (armState == ARMED) disarm("app is on the drive screen");
      break;
    default: break;   // P (keepalive), A (lights): link-alive only
  }
}

void readPackets() {
  int sz;
  while ((sz = udp.parsePacket()) > 0) {
    int len = udp.read(rxBuf, sizeof(rxBuf) - 1);
    if (len <= 0) continue;
    rxBuf[len]   = '\0';
    remoteIP     = udp.remoteIP();
    remotePort   = udp.remotePort();
    unsigned long now = millis();
    if (linkUp) {
      unsigned long gap = now - lastPacketMs;
      if (gap > statMaxGap) statMaxGap = gap;
      if (gap > 100) statGaps100++;
    }
    statPkts++;
    if (!linkUp || now - lastPacketMs > LINK_JITTER_MS) linkStableSince = now;  // v1.3
    lastPacketMs = now;
    if (!linkUp) { linkUp = true; Serial.println("[LINK] App connected"); }

    String raw(rxBuf);
    int start = 0;
    for (int i = 0; i <= (int)raw.length(); i++) {
      if (i == (int)raw.length() || raw[i] == '\n') {
        String line = raw.substring(start, i);
        line.trim();
        parseLine(line);
        start = i + 1;
      }
    }
  }
}

// ── SAFETY CHECKS ───────────────────────────────────────────
void checkLink() {
  if (linkUp && millis() - lastPacketMs > LINK_TIMEOUT_MS) {
    linkUp = false;
    Serial.println("[LINK] LOST");
    disarm("link lost");
  }
  if (armState == ARMED && millis() - lastFlightMs > LINK_TIMEOUT_MS) {
    disarm("no stick packets");
  }
  if (armState == ARM_PENDING && millis() - armRequestedAt > ARM_PENDING_MS) {
    armState = DISARMED;
    sendToApp("ERR,THROTTLE_NOT_ZERO\n");
    Serial.println("[ARM] Arm request expired — throttle was not at zero");
  }
}

// ── BATTERY ─────────────────────────────────────────────────
unsigned long lastBattSample = 0;

void readBattery() {
  if (millis() - lastBattSample < BATT_SAMPLE_MS) return;
  lastBattSample = millis();
  // Average 16 readings: the ESP32 ADC is noisy, especially with Wi-Fi on
  uint32_t sum = 0;
  for (int i = 0; i < 16; i++) sum += analogReadMilliVolts(PIN_BATT_ADC);
  float pinMv = sum / 16.0f;
  float mv    = pinMv * (R_TOP + R_BOT) / R_BOT * BATT_CAL;
  if (battMvFilt == 0) battMvFilt = mv;
  battMvFilt += 0.04f * (mv - battMvFilt);   // ~1.2 s smoothing: steady display, still tracks a draining pack
  battMv  = (int)battMvFilt;
  battLow = battMv > 3000 && battMv < BATT_LOW_MV;   // <3 V means no battery (USB only)
}

// ── SBUS ────────────────────────────────────────────────────
unsigned long lastSbus = 0;

void packFrame(bool failsafe) {
  frame[0]  = 0x0F;
  frame[1]  =  (ch[0]        & 0xFF);
  frame[2]  =  (ch[0] >>  8) | (ch[1] << 3);
  frame[3]  =  (ch[1] >>  5) | (ch[2] << 6);
  frame[4]  =  (ch[2] >>  2);
  frame[5]  =  (ch[2] >> 10) | (ch[3] << 1);
  frame[6]  =  (ch[3] >>  7) | (ch[4] << 4);
  frame[7]  =  (ch[4] >>  4) | (ch[5] << 7);
  frame[8]  =  (ch[5] >>  1);
  frame[9]  =  (ch[5] >>  9) | (ch[6] << 2);
  frame[10] =  (ch[6] >>  6) | (ch[7] << 5);
  frame[11] =  (ch[7] >>  3);
  frame[12] =  (ch[8]        & 0xFF);
  frame[13] =  (ch[8] >>  8) | (ch[9] << 3);
  frame[14] =  (ch[9] >>  5) | (ch[10] << 6);
  frame[15] =  (ch[10] >> 2);
  frame[16] =  (ch[10] >> 10) | (ch[11] << 1);
  frame[17] =  (ch[11] >> 7)  | (ch[12] << 4);
  frame[18] =  (ch[12] >> 4)  | (ch[13] << 7);
  frame[19] =  (ch[13] >> 1);
  frame[20] =  (ch[13] >> 9)  | (ch[14] << 2);
  frame[21] =  (ch[14] >> 6)  | (ch[15] << 5);
  frame[22] =  (ch[15] >> 3);
  frame[23] =  failsafe ? 0x0C : 0x00;   // frame-lost + failsafe bits
  frame[24] =  0x00;
}

void updateSbus() {
  unsigned long now = millis();
  if (now - lastSbus < SBUS_INTERVAL_MS) return;
  float dt = (now - lastSbus) / 1000.0f;
  lastSbus = now;

  bool armed = (armState == ARMED) && linkUp && !emergencyLatched;

  // v1.3 throttle: scale app 1000..2000 to 1000..THR_CAP_US, limit the rise
  // rate, never slow a decrease. Disarmed = 1000 immediately.
  if (armed) {
    float target = 1000.0f + (flightThrottle - 1000) * (THR_CAP_US - 1000) / 1000.0f;
    if (dt > 0.1f) dt = 0.1f;   // after a stall, do not jump either
    if (target > thrOut) thrOut = min(target, thrOut + THR_RISE_US_PER_S * dt);
    else                 thrOut = target;
  } else {
    thrOut = 1000.0f;
  }

  for (int i = 0; i < 16; i++) ch[i] = SBUS_MID;
  ch[0] = toSBUS(armed ? flightRoll     : 1500);   // A  roll
  ch[1] = toSBUS(armed ? flightPitch    : 1500);   // E  pitch
  ch[2] = toSBUS((int)thrOut);                     // T  throttle (v1.3: scaled + rise-limited)
  ch[3] = toSBUS(armed ? flightYaw      : 1500);   // R  yaw
  ch[4] = armed ? SBUS_MAX : SBUS_MIN;             // AUX1 = ARM
  ch[5] = SBUS_MAX;                                // AUX2 = ANGLE, always on

  safeFrame(!linkUp);
  sbusSerial.write(frame, 25);
}

// Pack, then while any data byte (1..23) is 0x0F, flip the lowest-weight
// channel bit inside that byte and repack. See v1.2 note at the top.
void safeFrame(bool failsafe) {
  for (int attempt = 0; attempt < 16; attempt++) {
    packFrame(failsafe);
    int bad = -1;
    for (int i = 1; i < 24; i++) {
      if (frame[i] == 0x0F) { bad = i; break; }
    }
    if (bad < 0) return;
    int bestK = -1, bestPos = 99;
    for (int j = 0; j < 8; j++) {
      int g = (bad - 1) * 8 + j;
      int k = g / 11, pos = g % 11;
      if (k < 16 && pos < bestPos) { bestK = k; bestPos = pos; }
    }
    ch[bestK] ^= (1 << bestPos);
  }
  packFrame(failsafe);  // not reached in testing; send last frame anyway
}

// ── TELEMETRY (format unchanged for the app) ────────────────
unsigned long lastTelemetry = 0;

void sendTelemetry() {
  if (!linkUp || millis() - lastTelemetry < TELEMETRY_MS) return;
  lastTelemetry = millis();
  const char* mode = armState == ARMED ? "FLY" : "IDLE";
  String t = "T," + String(battMv) + "," + mode + "," +
             String(flightThrottle) + ",0,1," + String(battLow ? 1 : 0) + "\n";
  sendToApp(t);
}

// ── STATUS LED ──────────────────────────────────────────────
//  fast blink = no app | slow blink = connected, disarmed | solid = ARMED
void updateLed() {
  unsigned long now = millis();
  bool on;
  if (armState == ARMED && linkUp) on = true;
  else if (linkUp)                 on = (now / 500) % 2;
  else                             on = (now / 120) % 2;
  digitalWrite(PIN_LED, on);
}

// ── SETUP / LOOP ────────────────────────────────────────────
void setup() {
  Serial.begin(115200);
  pinMode(PIN_LED, OUTPUT);
  analogReadResolution(12);

  sbusSerial.begin(100000, SERIAL_8E2, PIN_SBUS_RX, PIN_SBUS_TX, SBUS_INVERT);

  Serial.println("\n=== HT0201 BIFROST LINK v1.3 ===");

  // v1.3: scan nearby networks once at boot (~2 s, drone is disarmed then)
  WiFi.mode(WIFI_STA);
  int n = WiFi.scanNetworks();
  int perCh[15] = {0};
  Serial.printf("[SCAN] %d networks nearby:\n", n);
  for (int i = 0; i < n; i++) {
    int c = WiFi.channel(i);
    if (c >= 1 && c <= 14) perCh[c]++;
    Serial.printf("[SCAN]   ch %2d  %4d dBm  %s\n", c, WiFi.RSSI(i), WiFi.SSID(i).c_str());
  }
  Serial.printf("[SCAN] networks on ch1=%d ch6=%d ch11=%d (BIFROST uses ch%d)\n",
                perCh[1], perCh[6], perCh[11], AP_CHANNEL);
  WiFi.scanDelete();

  WiFi.mode(WIFI_AP);
  WiFi.softAP(AP_SSID, AP_PASSWORD, AP_CHANNEL, 0, 1);   // visible, 1 client only (your phone)
  WiFi.setSleep(false);                         // lower, steadier latency
  esp_wifi_set_ps(WIFI_PS_NONE);
  WiFi.setTxPower(WIFI_POWER_19_5dBm);          // v1.3: full transmit power
  udp.begin(UDP_PORT);

  esp_reset_reason_t rr = esp_reset_reason();
  const char* rrName = rr == ESP_RST_BROWNOUT ? "BROWNOUT (power dip!)" :
                       rr == ESP_RST_POWERON  ? "power on" :
                       rr == ESP_RST_SW       ? "software" :
                       rr == ESP_RST_PANIC    ? "crash" :
                       (rr == ESP_RST_INT_WDT || rr == ESP_RST_TASK_WDT || rr == ESP_RST_WDT) ? "watchdog" :
                       rr == ESP_RST_EXT      ? "reset button / serial monitor" : "other";
  Serial.printf("Last reset reason: %s\n", rrName);
  Serial.printf("AP %s  IP %s  UDP %d  SBUS invert=%d\n",
                AP_SSID, WiFi.softAPIP().toString().c_str(), UDP_PORT, SBUS_INVERT);
}

// v1.3 link monitor: one line per second while the app is connected
void printLinkStats() {
  unsigned long now = millis();
  if (now - lastStats < STATS_MS) return;
  lastStats = now;
  if (!linkUp) { statPkts = statMaxGap = statGaps100 = 0; return; }
  int rssi = 0;
  wifi_sta_list_t list;
  if (esp_wifi_ap_get_sta_list(&list) == ESP_OK && list.num > 0) rssi = list.sta[0].rssi;
  Serial.printf("[STAT] %3lu pkt/s | max gap %4lu ms | gaps>100ms: %lu | signal %d dBm | loop max %lu ms | %s\n",
                statPkts, statMaxGap, statGaps100, rssi, statMaxLoopUs / 1000,
                armState == ARMED ? "ARMED" : "disarmed");
  statPkts = statMaxGap = statGaps100 = statMaxLoopUs = 0;
}

void loop() {
  unsigned long nowUs = micros();
  if (lastLoopUs && nowUs - lastLoopUs > statMaxLoopUs) statMaxLoopUs = nowUs - lastLoopUs;
  lastLoopUs = nowUs;
  readPackets();
  checkLink();
  readBattery();
  updateSbus();
  sendTelemetry();
  updateLed();
  printLinkStats();
}