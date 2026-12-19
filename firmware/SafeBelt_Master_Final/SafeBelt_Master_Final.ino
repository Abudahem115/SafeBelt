/**
 * @file    SafeBelt_Master_Final.ino
 * @brief   SafeBelt wearable fall-detection and emergency BLE gateway firmware
 * @author  Abdulrahman / SafeBelt Project
 * @version 1.0.0
 * @date    2026-08-08
 *
 * TARGET HARDWARE
 *   - ESP32 Development Board
 *   - MPU-6050 (I2C)
 *   - Vibration motor driven through 2N2222 + flyback diode
 *   - SOS push button (active LOW, INPUT_PULLUP)
 *   - LiPo battery monitor through 100k/100k divider to GPIO34
 *   - Phone application connected over BLE
 *
 * FINAL PIN MAP
 *   SDA      -> GPIO22 (D22)
 *   SCL      -> GPIO23 (D23)
 *   MOTOR    -> GPIO4  (D4)
 *   SOS      -> GPIO5  (D5)
 *   BATTERY  -> GPIO34 (D34)
 *   LED      -> GPIO2  (typical ESP32 onboard LED)
 *
 * SYSTEM RESPONSIBILITIES
 *   ESP32/SafeBelt:
 *     - Detect a probable fall using a multi-stage FSM
 *     - Confirm manual SOS only after a continuous 1.5-second hold
 *     - Provide haptic feedback
 *     - Measure battery level
 *     - Send compact emergency events to the phone using BLE
 *     - Persist an unacknowledged emergency so it can be resent after reconnect/reboot
 *
 *   Phone application:
 *     - Receives FALL or SOS event from SafeBelt
 *     - Obtains GPS location from the PHONE (not the ESP32)
 *     - Sends location + event to the project backend / LINE Messaging API
 *     - Writes ACK back to SafeBelt after the event has been accepted for delivery
 *
 * IMPORTANT
 *   This firmware is a robust project/prototype implementation, not a certified
 *   medical device. No fall-detection algorithm can be truthfully guaranteed to
 *   detect 100% of real-world falls without validation on the final belt position,
 *   users, activities of daily living, and a representative dataset.
 *
 * REQUIRED SOFTWARE
 *   - Arduino-ESP32 core 3.x
 *   - Adafruit MPU6050
 *   - Adafruit Unified Sensor
 *   - Adafruit BusIO
 *
 * BLE SECURITY
 *   - Just Works pairing with automatic bonding and encryption (no PIN prompt)
 *   - ESP_IO_CAP_NONE capability with 16-byte encryption key size
 *
 * BLE APPLICATION PROTOCOL (ASCII, kept under default BLE payload size)
 *   Emergency notification:
 *       E,<SEQ_HEX>,<TYPE>,<BAT_PERCENT>
 *       TYPE 1 = FALL
 *       TYPE 2 = SOS
 *       Example: E,0000002A,1,84
 *
 *   Phone acknowledgement write:
 *       A,<SEQ_HEX>
 *       Example: A,0000002A
 *
 *   Status characteristic:
 *       S,<FSM>,<BAT_PERCENT>,<SENSOR_OK>,<PENDING>
 *
 * SECURITY NOTE
 *   LINE access tokens and user location MUST NOT be stored in this firmware.
 *   Keep those on the phone/backend side.
 */

#include <Arduino.h>
#include <Wire.h>
#include <Preferences.h>
#include <esp_system.h>
#include <esp_arduino_version.h>

#include <Adafruit_MPU6050.h>
#include <Adafruit_Sensor.h>

#include <BLEDevice.h>
#include <BLEUtils.h>
#include <BLEServer.h>
#include <BLE2902.h>
#include <BLESecurity.h>

#if !defined(ESP_ARDUINO_VERSION_MAJOR) || (ESP_ARDUINO_VERSION_MAJOR < 3)
#error "SafeBelt_Master_Final requires Arduino-ESP32 core 3.x or newer."
#endif

// ============================================================================
// Build / logging configuration
// ============================================================================

#define SAFEBELT_DEBUG_TELEMETRY 0

namespace Hardware {
constexpr uint8_t SDA_PIN     = 22;
constexpr uint8_t SCL_PIN     = 23;
constexpr uint8_t MOTOR_PIN   = 4;
constexpr uint8_t SOS_PIN     = 5;
constexpr uint8_t BATTERY_PIN = 34;
constexpr uint8_t LED_PIN     = 2;

// Change to false if your board's onboard LED is active-LOW.
constexpr bool LED_ACTIVE_HIGH = true;
}  // namespace Hardware

// ============================================================================
// Detection, timing, battery and reliability configuration
// ============================================================================

namespace Config {
constexpr float GRAVITY_MS2 = 9.80665f;

// Sampling
constexpr uint32_t SENSOR_PERIOD_US = 10000;  // ~100 Hz

// Software filtering
constexpr float MAG_EMA_ALPHA     = 0.20f;
constexpr float GRAVITY_EMA_ALPHA = 0.12f;
constexpr float GYRO_EMA_ALPHA    = 0.20f;

// Fall sequence
constexpr float FREEFALL_G = 0.40f;
constexpr uint32_t FREEFALL_CONFIRM_MS = 40;
constexpr uint32_t IMPACT_WINDOW_MS = 600;
constexpr float IMPACT_G = 3.00f;

// Belt is mounted so X is the upright/vertical axis.
constexpr float LYING_TILT_DEG = 60.0f;
constexpr uint32_t POSTURE_CONFIRM_MS = 2000;

constexpr float STILLNESS_DPS = 15.0f;
constexpr uint32_t STILLNESS_CONFIRM_MS = 1500;

constexpr uint32_t VERIFY_TIMEOUT_MS = 5000;
constexpr uint32_t FALL_COOLDOWN_MS = 30000;

// SOS button
constexpr uint32_t SOS_DEBOUNCE_MS = 40;
constexpr uint32_t SOS_HOLD_MS = 1500;

// Battery monitor
constexpr uint32_t BATTERY_SAMPLE_MS = 3000;
constexpr uint8_t BATTERY_ADC_SAMPLES = 64;
constexpr float BATTERY_EMA_ALPHA = 0.10f;                // Strong software filter against ADC noise
constexpr uint32_t LOW_BATTERY_WARN_INTERVAL_MS = 600000; // 10 minutes throttle on low battery vibrations
constexpr float BATTERY_DIVIDER_MULTIPLIER = 2.0f;  // 100k / 100k divider
constexpr float BATTERY_CALIBRATION = 1.000f;        // tune with a multimeter if required

constexpr float BATTERY_FULL_V = 3.90f;
constexpr float BATTERY_NORMAL_V = 3.70f;
constexpr float BATTERY_LOW_V = 3.50f;

// Sensor recovery
constexpr uint8_t SENSOR_FAILS_BEFORE_RECOVERY = 3;
constexpr uint32_t SENSOR_RETRY_MS = 2000;
constexpr uint32_t SENSOR_STALE_MS = 1000;

// BLE reliability
constexpr uint32_t EVENT_RESEND_MS = 2500;
constexpr uint32_t STATUS_NOTIFY_MS = 10000;

// Motor timing
constexpr uint32_t FALL_MOTOR_ON_MS = 400;
constexpr uint32_t FALL_MOTOR_OFF_MS = 200;
constexpr uint32_t SOS_MOTOR_ON_MS = 250;
constexpr uint32_t SOS_MOTOR_OFF_MS = 150;
constexpr uint32_t LOW_BATT_MOTOR_ON_MS = 180;
constexpr uint32_t LOW_BATT_MOTOR_OFF_MS = 180;
}  // namespace Config

// ============================================================================
// BLE UUIDs
// Custom UUIDs are used for SafeBelt-specific semantics.
// Standard Battery Service UUIDs are used only for battery percentage.
// ============================================================================

namespace BleUuid {
constexpr char DEVICE_NAME[] = "SafeBelt_System";

constexpr char SERVICE[] = "7f4b0001-1c7a-4f6a-9b2d-6f9b8a21c001";
constexpr char ALERT[]   = "7f4b0002-1c7a-4f6a-9b2d-6f9b8a21c001";
constexpr char ACK[]     = "7f4b0003-1c7a-4f6a-9b2d-6f9b8a21c001";
constexpr char STATUS[]  = "7f4b0004-1c7a-4f6a-9b2d-6f9b8a21c001";

constexpr char BATTERY_SERVICE[] = "180F";
constexpr char BATTERY_LEVEL[]   = "2A19";
}  // namespace BleUuid

// ============================================================================
// Types
// ============================================================================

enum class FallState : uint8_t {
  MONITORING = 0,
  WAIT_IMPACT = 1,
  VERIFYING = 2,
  COOLDOWN = 3
};

enum class BatteryState : uint8_t {
  FULL = 0,
  NORMAL = 1,
  LOW_BATTERY = 2,
  CRITICAL = 3
};

enum class EmergencyType : uint8_t {
  NONE = 0,
  FALL = 1,
  SOS = 2
};

// ============================================================================
// Persistent state / Preferences
// ============================================================================

Preferences prefs;

uint32_t blePasskey = 0;
uint32_t eventSequence = 0;

struct PendingEmergency {
  bool active = false;
  EmergencyType type = EmergencyType::NONE;
  uint32_t sequence = 0;
  uint8_t batteryPercent = 0;
};

PendingEmergency pendingEmergency;

void persistPendingEmergency() {
  prefs.putBool("p_active", pendingEmergency.active);
  prefs.putUChar("p_type", static_cast<uint8_t>(pendingEmergency.type));
  prefs.putUInt("p_seq", pendingEmergency.sequence);
  prefs.putUChar("p_batt", pendingEmergency.batteryPercent);
}

void clearPendingEmergency() {
  pendingEmergency.active = false;
  pendingEmergency.type = EmergencyType::NONE;
  pendingEmergency.sequence = 0;
  pendingEmergency.batteryPercent = 0;
  persistPendingEmergency();
}

void loadPersistentState() {
  if (!prefs.begin("safebelt", false)) {
    Serial.println("[FATAL] NVS Preferences could not be opened.");
    return;
  }

  eventSequence = prefs.getUInt("event_seq", 0);

  blePasskey = prefs.getUInt("ble_pin", 123456);
  if (blePasskey < 100000 || blePasskey > 999999) {
    blePasskey = 123456;
    prefs.putUInt("ble_pin", blePasskey);
  }

  pendingEmergency.active = prefs.getBool("p_active", false);
  pendingEmergency.type = static_cast<EmergencyType>(prefs.getUChar("p_type", 0));
  pendingEmergency.sequence = prefs.getUInt("p_seq", 0);
  pendingEmergency.batteryPercent = prefs.getUChar("p_batt", 0);

  if (pendingEmergency.type != EmergencyType::FALL &&
      pendingEmergency.type != EmergencyType::SOS) {
    clearPendingEmergency();
  }
}

// ============================================================================
// Utilities
// ============================================================================

static inline void setLed(bool on) {
  const bool level = Hardware::LED_ACTIVE_HIGH ? on : !on;
  digitalWrite(Hardware::LED_PIN, level ? HIGH : LOW);
}

static const char *fallStateName(FallState state) {
  switch (state) {
    case FallState::MONITORING: return "MONITORING";
    case FallState::WAIT_IMPACT: return "WAIT_IMPACT";
    case FallState::VERIFYING: return "VERIFYING";
    case FallState::COOLDOWN: return "COOLDOWN";
  }
  return "UNKNOWN";
}

static const char *batteryStateName(BatteryState state) {
  switch (state) {
    case BatteryState::FULL: return "FULL";
    case BatteryState::NORMAL: return "NORMAL";
    case BatteryState::LOW_BATTERY: return "LOW";
    case BatteryState::CRITICAL: return "CRITICAL";
  }
  return "UNKNOWN";
}

static float clampFloat(float x, float lo, float hi) {
  if (x < lo) return lo;
  if (x > hi) return hi;
  return x;
}

// ============================================================================
// Battery subsystem
// ============================================================================

float batteryVoltage = 4.20f;
uint8_t batteryPercent = 100;
BatteryState batteryState = BatteryState::FULL;
uint32_t lastBatterySampleMs = 0;

uint8_t voltageToPercent(float v) {
  // Piecewise approximation matching the project's documented states.
  if (v >= 4.20f) return 100;

  if (v >= 3.90f) {
    return static_cast<uint8_t>(70.0f + ((v - 3.90f) / 0.30f) * 30.0f);
  }

  if (v >= 3.70f) {
    return static_cast<uint8_t>(30.0f + ((v - 3.70f) / 0.20f) * 40.0f);
  }

  if (v >= 3.50f) {
    return static_cast<uint8_t>(10.0f + ((v - 3.50f) / 0.20f) * 20.0f);
  }

  if (v >= 3.30f) {
    return static_cast<uint8_t>(((v - 3.30f) / 0.20f) * 10.0f);
  }

  return 0;
}

BatteryState classifyBattery(float v) {
  if (v >= Config::BATTERY_FULL_V) return BatteryState::FULL;
  if (v >= Config::BATTERY_NORMAL_V) return BatteryState::NORMAL;
  if (v >= Config::BATTERY_LOW_V) return BatteryState::LOW_BATTERY;
  return BatteryState::CRITICAL;
}

float readBatteryVoltage() {
  uint32_t totalMv = 0;

  for (uint8_t i = 0; i < Config::BATTERY_ADC_SAMPLES; ++i) {
    totalMv += analogReadMilliVolts(Hardware::BATTERY_PIN);
    delayMicroseconds(120);
  }

  const float adcMv = static_cast<float>(totalMv) /
                      static_cast<float>(Config::BATTERY_ADC_SAMPLES);

  return (adcMv / 1000.0f) *
         Config::BATTERY_DIVIDER_MULTIPLIER *
         Config::BATTERY_CALIBRATION;
}

// ============================================================================
// Non-blocking haptic motor driver
// ============================================================================

class HapticMotor {
 public:
  void begin() {
    pinMode(Hardware::MOTOR_PIN, OUTPUT);
    digitalWrite(Hardware::MOTOR_PIN, LOW);
  }

  void stop() {
    digitalWrite(Hardware::MOTOR_PIN, LOW);
    active_ = false;
    motorOn_ = false;
    emergencyPriority_ = false;
    completedPulses_ = 0;
    requestedPulses_ = 0;
  }

  void start(uint8_t pulses, uint32_t onMs, uint32_t offMs, bool emergency) {
    if (pulses == 0) return;

    // Never allow a low-priority warning to interrupt an emergency haptic pattern.
    if (active_ && emergencyPriority_ && !emergency) {
      return;
    }

    // Project safety policy: at CRITICAL battery, preserve power for BLE/MCU.
    if (batteryState == BatteryState::CRITICAL) {
      Serial.println(emergency
                         ? "[HAPTIC] Emergency vibration skipped: battery CRITICAL."
                         : "[HAPTIC] Vibration skipped: battery CRITICAL.");
      return;
    }

    requestedPulses_ = pulses;
    completedPulses_ = 0;
    onMs_ = onMs;
    offMs_ = offMs;
    active_ = true;
    motorOn_ = true;
    emergencyPriority_ = emergency;
    lastTransitionMs_ = millis();
    digitalWrite(Hardware::MOTOR_PIN, HIGH);
  }

  void update() {
    if (!active_) return;

    const uint32_t now = millis();

    if (motorOn_) {
      if (now - lastTransitionMs_ >= onMs_) {
        digitalWrite(Hardware::MOTOR_PIN, LOW);
        motorOn_ = false;
        lastTransitionMs_ = now;
        ++completedPulses_;

        if (completedPulses_ >= requestedPulses_) {
          active_ = false;
          emergencyPriority_ = false;
        }
      }
      return;
    }

    if (completedPulses_ < requestedPulses_ &&
        now - lastTransitionMs_ >= offMs_) {
      digitalWrite(Hardware::MOTOR_PIN, HIGH);
      motorOn_ = true;
      lastTransitionMs_ = now;
    }
  }

  bool active() const { return active_; }

 private:
  bool active_ = false;
  bool motorOn_ = false;
  bool emergencyPriority_ = false;
  uint8_t requestedPulses_ = 0;
  uint8_t completedPulses_ = 0;
  uint32_t onMs_ = 0;
  uint32_t offMs_ = 0;
  uint32_t lastTransitionMs_ = 0;
};

HapticMotor haptic;

// ============================================================================
// BLE subsystem
// ============================================================================

BLEServer *bleServer = nullptr;
BLECharacteristic *alertChar = nullptr;
BLECharacteristic *ackChar = nullptr;
BLECharacteristic *statusChar = nullptr;
BLECharacteristic *batteryChar = nullptr;

volatile bool bleConnected = false;
volatile bool ackAvailable = false;
volatile uint32_t ackSequence = 0;

uint32_t lastEventSendMs = 0;
uint32_t lastStatusNotifyMs = 0;

// Forward declarations used by BLE callbacks.
void sendPendingEmergency(bool forceSend = false);
void sendStatus(bool notifyClient = true);

class SafeBeltServerCallbacks : public BLEServerCallbacks {
 public:
  void onConnect(BLEServer *server) override {
    (void)server;
    bleConnected = true;
    Serial.println("[BLE] Phone connected. Secure pairing/authentication may follow.");
  }

  void onDisconnect(BLEServer *server) override {
    (void)server;
    bleConnected = false;
    Serial.println("[BLE] Phone disconnected; advertising will continue.");
  }
};

class AckCallbacks : public BLECharacteristicCallbacks {
 public:
  void onWrite(BLECharacteristic *characteristic) override {
    String value = characteristic->getValue();
    value.trim();

    // Strictly limit accepted command surface and size.
    // Only: A,1234ABCD
    if (value.length() != 10 || value.charAt(0) != 'A' || value.charAt(1) != ',') {
      Serial.println("[BLE] Rejected malformed ACK.");
      return;
    }

    const char *hex = value.c_str() + 2;
    char *end = nullptr;
    const unsigned long parsed = strtoul(hex, &end, 16);

    if (end == hex || *end != '\0') {
      Serial.println("[BLE] Rejected invalid ACK sequence.");
      return;
    }

    ackSequence = static_cast<uint32_t>(parsed);
    ackAvailable = true;
  }
};

void configureBleSecurity() {
  // Just Works pairing: automatic bonding and encryption without PIN prompts.
  BLESecurity::setAuthenticationMode(true, false, true);
  BLESecurity::setCapability(ESP_IO_CAP_NONE);
  BLESecurity::setKeySize(16);
  BLESecurity::setPassKey(false, 0);
  BLESecurity::setForceAuthentication(false);

  Serial.println("[SECURITY] BLE security mode: Just Works (Automatic pairing, No PIN needed).");
}

void setupBle() {
  if (!BLEDevice::init(BleUuid::DEVICE_NAME)) {
    Serial.println("[FATAL] BLE initialization failed.");
    return;
  }

  configureBleSecurity();

  bleServer = BLEDevice::createServer();
  bleServer->setCallbacks(new SafeBeltServerCallbacks());
  bleServer->advertiseOnDisconnect(true);

  BLEService *safeBeltService = bleServer->createService(BleUuid::SERVICE);

  uint32_t alertProperties = BLECharacteristic::PROPERTY_READ |
                             BLECharacteristic::PROPERTY_NOTIFY;
  uint32_t ackProperties = BLECharacteristic::PROPERTY_WRITE;
  uint32_t statusProperties = BLECharacteristic::PROPERTY_READ |
                              BLECharacteristic::PROPERTY_NOTIFY;

  alertChar = safeBeltService->createCharacteristic(BleUuid::ALERT, alertProperties);
  alertChar->addDescriptor(new BLE2902());
  alertChar->setValue("E,00000000,0,0");

  ackChar = safeBeltService->createCharacteristic(BleUuid::ACK, ackProperties);
  ackChar->setCallbacks(new AckCallbacks());

  statusChar = safeBeltService->createCharacteristic(BleUuid::STATUS, statusProperties);
  statusChar->addDescriptor(new BLE2902());
  statusChar->setValue("S,0,100,0,0");

#if defined(CONFIG_BLUEDROID_ENABLED)
  alertChar->setAccessPermissions(ESP_GATT_PERM_READ | ESP_GATT_PERM_WRITE);
  ackChar->setAccessPermissions(ESP_GATT_PERM_WRITE);
  statusChar->setAccessPermissions(ESP_GATT_PERM_READ);
#endif

  safeBeltService->start();

  // Standard Battery Service
  BLEService *batteryService = bleServer->createService(BleUuid::BATTERY_SERVICE);

  uint32_t batteryProperties = BLECharacteristic::PROPERTY_READ |
                               BLECharacteristic::PROPERTY_NOTIFY;

  batteryChar = batteryService->createCharacteristic(BleUuid::BATTERY_LEVEL,
                                                       batteryProperties);
  batteryChar->addDescriptor(new BLE2902());
  batteryChar->setValue(&batteryPercent, 1);

#if defined(CONFIG_BLUEDROID_ENABLED)
  batteryChar->setAccessPermissions(ESP_GATT_PERM_READ);
#endif

  batteryService->start();

  BLEAdvertising *advertising = BLEDevice::getAdvertising();
  advertising->addServiceUUID(BleUuid::SERVICE);
  advertising->addServiceUUID(BleUuid::BATTERY_SERVICE);
  advertising->setScanResponse(true);
  advertising->setMinPreferred(0x06);
  advertising->setMaxPreferred(0x12);

  BLEDevice::startAdvertising();

  Serial.printf("[BLE] Advertising as %s\n", BleUuid::DEVICE_NAME);
}

// ============================================================================
// MPU-6050 and I2C recovery
// ============================================================================

Adafruit_MPU6050 mpu;
bool mpuReady = false;
uint8_t consecutiveSensorFailures = 0;
uint32_t lastSensorGoodMs = 0;
uint32_t lastSensorRetryMs = 0;

void clearI2CBus() {
  Wire.end();

  pinMode(Hardware::SDA_PIN, OUTPUT_OPEN_DRAIN);
  pinMode(Hardware::SCL_PIN, OUTPUT_OPEN_DRAIN);

  digitalWrite(Hardware::SDA_PIN, HIGH);
  digitalWrite(Hardware::SCL_PIN, HIGH);
  delayMicroseconds(10);

  // If a slave is holding SDA low, give it up to 9 clock pulses to release.
  for (uint8_t i = 0; i < 9; ++i) {
    digitalWrite(Hardware::SCL_PIN, LOW);
    delayMicroseconds(5);
    digitalWrite(Hardware::SCL_PIN, HIGH);
    delayMicroseconds(5);
  }

  // Attempt a STOP condition: SDA low -> SCL high -> SDA high.
  digitalWrite(Hardware::SDA_PIN, LOW);
  delayMicroseconds(5);
  digitalWrite(Hardware::SCL_PIN, HIGH);
  delayMicroseconds(5);
  digitalWrite(Hardware::SDA_PIN, HIGH);
  delayMicroseconds(5);

  pinMode(Hardware::SDA_PIN, INPUT_PULLUP);
  pinMode(Hardware::SCL_PIN, INPUT_PULLUP);
}

bool initMpu() {
  Serial.println("[MPU] Initializing / recovering I2C...");

  clearI2CBus();
  Wire.begin(Hardware::SDA_PIN, Hardware::SCL_PIN, 400000);
  Wire.setTimeOut(50);

  if (!mpu.begin(MPU6050_I2CADDR_DEFAULT, &Wire)) {
    mpuReady = false;
    Serial.println("[MPU] MPU-6050 not detected at 0x68.");
    return false;
  }

  // 16g gives headroom for impact peaks; 1000 dps avoids clipping fast rotations.
  mpu.setAccelerometerRange(MPU6050_RANGE_16_G);
  mpu.setGyroRange(MPU6050_RANGE_1000_DEG);
  mpu.setFilterBandwidth(MPU6050_BAND_44_HZ);

  mpuReady = true;
  consecutiveSensorFailures = 0;
  lastSensorGoodMs = millis();

  Serial.println("[MPU] Ready: +/-16g, +/-1000 dps, 44 Hz DLPF.");
  return true;
}

// ============================================================================
// Fall detector runtime state
// ============================================================================

FallState fallState = FallState::MONITORING;
uint32_t stateEnteredMs = 0;
uint32_t freeFallCandidateMs = 0;
uint32_t postureCandidateMs = 0;
uint32_t stillnessCandidateMs = 0;

float magnitudeEmaG = 1.0f;
float gravityX = Config::GRAVITY_MS2;
float gravityY = 0.0f;
float gravityZ = 0.0f;
float gyroEmaDps = 0.0f;

uint32_t lastSensorSampleUs = 0;

void resetVerificationTimers() {
  postureCandidateMs = 0;
  stillnessCandidateMs = 0;
}

void transitionFallState(FallState next, const char *reason) {
  fallState = next;
  stateEnteredMs = millis();

  if (next != FallState::MONITORING) {
    freeFallCandidateMs = 0;
  }

  if (next != FallState::VERIFYING) {
    resetVerificationTimers();
  }

  Serial.printf("[FSM] -> %s | %s\n", fallStateName(next), reason);
}

float calculateTiltDegrees() {
  const float gMag = sqrtf(gravityX * gravityX +
                           gravityY * gravityY +
                           gravityZ * gravityZ);

  if (gMag < 0.10f) return 0.0f;

  const float ratio = clampFloat(fabsf(gravityX) / gMag, 0.0f, 1.0f);
  return acosf(ratio) * RAD_TO_DEG;
}

// ============================================================================
// Emergency event reliability
// ============================================================================

bool createPendingEmergency(EmergencyType type) {
  // Keep the highest-priority unacknowledged event instead of silently
  // replacing it with a lower-priority event. SOS has priority over FALL.
  if (pendingEmergency.active) {
    if (pendingEmergency.type == EmergencyType::SOS && type == EmergencyType::FALL) {
      Serial.println("[EVENT] Existing pending SOS retained; FALL will not overwrite it.");
      return false;
    }

    if (pendingEmergency.type == type) {
      Serial.println("[EVENT] Equivalent emergency already pending; reusing existing sequence.");
      return false;
    }
  }

  ++eventSequence;
  prefs.putUInt("event_seq", eventSequence);

  pendingEmergency.active = true;
  pendingEmergency.type = type;
  pendingEmergency.sequence = eventSequence;
  pendingEmergency.batteryPercent = batteryPercent;
  persistPendingEmergency();

  lastEventSendMs = 0;
  return true;
}

void sendPendingEmergency(bool forceSend) {
  if (!pendingEmergency.active || alertChar == nullptr || !bleConnected) return;

  const uint32_t now = millis();
  if (!forceSend && lastEventSendMs != 0 &&
      now - lastEventSendMs < Config::EVENT_RESEND_MS) {
    return;
  }

  char payload[20];
  const int written = snprintf(payload,
                               sizeof(payload),
                               "E,%08lX,%u,%u",
                               static_cast<unsigned long>(pendingEmergency.sequence),
                               static_cast<unsigned>(pendingEmergency.type),
                               static_cast<unsigned>(pendingEmergency.batteryPercent));

  if (written <= 0 || written >= static_cast<int>(sizeof(payload))) {
    Serial.println("[BLE] Emergency payload construction failed.");
    return;
  }

  alertChar->setValue(reinterpret_cast<const uint8_t *>(payload), strlen(payload));
  alertChar->notify();
  lastEventSendMs = now;

  Serial.printf("[BLE] Emergency notify: %s\n", payload);
}

void processAck() {
  if (!ackAvailable) return;

  noInterrupts();
  const uint32_t received = ackSequence;
  ackAvailable = false;
  interrupts();

  if (!pendingEmergency.active) {
    Serial.printf("[BLE] Ignoring ACK %08lX: no pending emergency.\n",
                  static_cast<unsigned long>(received));
    return;
  }

  if (received != pendingEmergency.sequence) {
    Serial.printf("[BLE] Ignoring stale/wrong ACK %08lX; expecting %08lX.\n",
                  static_cast<unsigned long>(received),
                  static_cast<unsigned long>(pendingEmergency.sequence));
    return;
  }

  Serial.printf("[BLE] Emergency %08lX acknowledged by phone.\n",
                static_cast<unsigned long>(received));
  clearPendingEmergency();
  sendStatus(true);
}

void triggerEmergency(EmergencyType type, const char *reason) {
  if (type != EmergencyType::FALL && type != EmergencyType::SOS) return;

  Serial.println();
  Serial.println("================================================");
  Serial.printf("[EMERGENCY] %s\n", reason);
  Serial.printf("[EMERGENCY] type=%u battery=%u%% BLE=%s\n",
                static_cast<unsigned>(type),
                static_cast<unsigned>(batteryPercent),
                bleConnected ? "CONNECTED" : "DISCONNECTED");
  Serial.println("================================================");

  const bool createdNewEvent = createPendingEmergency(type);
  (void)createdNewEvent;

  if (type == EmergencyType::FALL) {
    haptic.start(3,
                 Config::FALL_MOTOR_ON_MS,
                 Config::FALL_MOTOR_OFF_MS,
                 true);
  } else {
    haptic.start(5,
                 Config::SOS_MOTOR_ON_MS,
                 Config::SOS_MOTOR_OFF_MS,
                 true);
  }

  // Send immediately if a phone is connected. If not, NVS keeps the event pending.
  sendPendingEmergency(true);
  sendStatus(true);
}

// ============================================================================
// Fall FSM
// ============================================================================

void runFallDetector(float rawG, float tiltDeg, float gyroDps) {
  const uint32_t now = millis();
  const uint32_t elapsed = now - stateEnteredMs;

  switch (fallState) {
    case FallState::MONITORING: {
      if (rawG < Config::FREEFALL_G) {
        if (freeFallCandidateMs == 0) {
          freeFallCandidateMs = now;
        }

        if (now - freeFallCandidateMs >= Config::FREEFALL_CONFIRM_MS) {
          transitionFallState(FallState::WAIT_IMPACT,
                              "confirmed free-fall window");
        }
      } else {
        freeFallCandidateMs = 0;
      }
      break;
    }

    case FallState::WAIT_IMPACT: {
      if (rawG >= Config::IMPACT_G) {
        Serial.printf("[FSM] impact %.2fg\n", rawG);
        transitionFallState(FallState::VERIFYING,
                            "impact detected; checking posture/stillness");
      } else if (elapsed > Config::IMPACT_WINDOW_MS) {
        transitionFallState(FallState::MONITORING,
                            "impact window expired; rejected");
      }
      break;
    }

    case FallState::VERIFYING: {
      const bool lying = tiltDeg >= Config::LYING_TILT_DEG;
      const bool still = gyroDps <= Config::STILLNESS_DPS;

      if (lying) {
        if (postureCandidateMs == 0) postureCandidateMs = now;
      } else {
        postureCandidateMs = 0;
      }

      if (still) {
        if (stillnessCandidateMs == 0) stillnessCandidateMs = now;
      } else {
        stillnessCandidateMs = 0;
      }

      const bool postureConfirmed =
          postureCandidateMs != 0 &&
          now - postureCandidateMs >= Config::POSTURE_CONFIRM_MS;

      const bool stillnessConfirmed =
          stillnessCandidateMs != 0 &&
          now - stillnessCandidateMs >= Config::STILLNESS_CONFIRM_MS;

      if (postureConfirmed && stillnessConfirmed) {
        Serial.printf("[FSM] FALL CONFIRMED | tilt=%.1f deg gyro=%.1f dps\n",
                      tiltDeg,
                      gyroDps);

        triggerEmergency(EmergencyType::FALL, "AUTO_FALL_CONFIRMED");
        transitionFallState(FallState::COOLDOWN,
                            "fall alert generated");
      } else if (elapsed > Config::VERIFY_TIMEOUT_MS) {
        Serial.printf("[FSM] rejected after verification | tilt=%.1f gyro=%.1f\n",
                      tiltDeg,
                      gyroDps);
        transitionFallState(FallState::MONITORING,
                            "post-impact posture/stillness not confirmed");
      }
      break;
    }

    case FallState::COOLDOWN: {
      if (elapsed >= Config::FALL_COOLDOWN_MS) {
        transitionFallState(FallState::MONITORING,
                            "cooldown complete");
      }
      break;
    }
  }
}

// ============================================================================
// SOS subsystem: must be held continuously for 1.5 seconds
// ============================================================================

void handleSosButton() {
  static bool previousRaw = HIGH;
  static bool stableState = HIGH;
  static uint32_t lastRawChangeMs = 0;
  static uint32_t holdStartMs = 0;
  static bool firedForCurrentPress = false;

  const uint32_t now = millis();
  const bool raw = digitalRead(Hardware::SOS_PIN);

  if (raw != previousRaw) {
    previousRaw = raw;
    lastRawChangeMs = now;
  }

  if (now - lastRawChangeMs < Config::SOS_DEBOUNCE_MS) return;

  if (raw != stableState) {
    stableState = raw;

    if (stableState == LOW) {
      holdStartMs = now;
      firedForCurrentPress = false;
      Serial.println("[SOS] Button pressed; hold 1.5 seconds to confirm.");
    } else {
      if (!firedForCurrentPress) {
        Serial.println("[SOS] Released before 1.5 seconds; cancelled.");
      }
      holdStartMs = 0;
      firedForCurrentPress = false;
    }
  }

  if (stableState == LOW &&
      !firedForCurrentPress &&
      holdStartMs != 0 &&
      now - holdStartMs >= Config::SOS_HOLD_MS) {
    firedForCurrentPress = true;
    triggerEmergency(EmergencyType::SOS, "MANUAL_SOS_1_5_SECOND_HOLD");
  }
}

// ============================================================================
// Battery update
// ============================================================================

void sendBatteryLevel() {
  if (!bleConnected || batteryChar == nullptr) return;
  batteryChar->setValue(&batteryPercent, 1);
  batteryChar->notify();
}

uint32_t lastLowBatteryWarnMs = 0;
bool batteryInitialized = false;

void updateBattery(bool force = false) {
  const uint32_t now = millis();
  if (!force && now - lastBatterySampleMs < Config::BATTERY_SAMPLE_MS) return;
  lastBatterySampleMs = now;

  const float rawVoltage = readBatteryVoltage();

  // Reject clearly impossible readings caused by an open divider/wiring fault.
  if (rawVoltage < 2.50f || rawVoltage > 4.50f) {
    Serial.printf("[BAT] Invalid ADC-derived voltage %.2fV; check divider wiring.\n",
                  rawVoltage);
    return;
  }

  // Apply Exponential Moving Average (EMA) smoothing to eliminate ADC noise spikes
  if (!batteryInitialized || force) {
    batteryVoltage = rawVoltage;
    batteryInitialized = true;
  } else {
    batteryVoltage = Config::BATTERY_EMA_ALPHA * rawVoltage + (1.0f - Config::BATTERY_EMA_ALPHA) * batteryVoltage;
  }

  const BatteryState previousState = batteryState;
  batteryPercent = voltageToPercent(batteryVoltage);
  batteryState = classifyBattery(batteryVoltage);

  Serial.printf("[BAT] raw=%.2fV filtered=%.2fV | %u%% | %s\n",
                rawVoltage,
                batteryVoltage,
                static_cast<unsigned>(batteryPercent),
                batteryStateName(batteryState));

  sendBatteryLevel();

  // Throttled Low Battery Vibration Warning (Once every 10 minutes maximum)
  if (batteryState == BatteryState::LOW_BATTERY) {
    if (previousState != BatteryState::LOW_BATTERY || (now - lastLowBatteryWarnMs >= Config::LOW_BATTERY_WARN_INTERVAL_MS)) {
      lastLowBatteryWarnMs = now;
      Serial.println("[BAT] LOW: user haptic warning (throttled).");
      haptic.start(2,
                   Config::LOW_BATT_MOTOR_ON_MS,
                   Config::LOW_BATT_MOTOR_OFF_MS,
                   false);
    }
  }

  if (batteryState == BatteryState::CRITICAL) {
    Serial.println("[BAT] CRITICAL: disabling motor to preserve emergency BLE/MCU power.");
    haptic.stop();
  }

  if (batteryState != previousState) {
    sendStatus(true);
  }
}

// ============================================================================
// BLE status / LED / connection management
// ============================================================================

void sendStatus(bool notifyClient) {
  if (statusChar == nullptr) return;

  char payload[20];
  const int written = snprintf(payload,
                               sizeof(payload),
                               "S,%u,%u,%u,%u",
                               static_cast<unsigned>(fallState),
                               static_cast<unsigned>(batteryPercent),
                               mpuReady ? 1U : 0U,
                               pendingEmergency.active ? 1U : 0U);

  if (written <= 0 || written >= static_cast<int>(sizeof(payload))) return;

  statusChar->setValue(reinterpret_cast<const uint8_t *>(payload), strlen(payload));

  if (notifyClient && bleConnected) {
    statusChar->notify();
  }
}

void updateBleAndLed() {
  const uint32_t now = millis();

  // Emergency pending has highest visual priority: fast blink.
  if (pendingEmergency.active) {
    setLed((now % 250) < 125);
  } else if (bleConnected) {
    setLed(true);
  } else {
    // Waiting for phone: slow blink.
    setLed((now % 1000) < 250);
  }

  if (bleConnected && pendingEmergency.active) {
    sendPendingEmergency(false);
  }

  if (bleConnected && now - lastStatusNotifyMs >= Config::STATUS_NOTIFY_MS) {
    lastStatusNotifyMs = now;
    sendStatus(true);
  }
}

// ============================================================================
// Sensor acquisition and recovery
// ============================================================================

void processSensorSample() {
  if (!mpuReady) return;

  sensors_event_t accelEvent;
  sensors_event_t gyroEvent;
  sensors_event_t tempEvent;

  if (!mpu.getEvent(&accelEvent, &gyroEvent, &tempEvent)) {
    ++consecutiveSensorFailures;
    Serial.printf("[MPU] Read failure %u/%u\n",
                  static_cast<unsigned>(consecutiveSensorFailures),
                  static_cast<unsigned>(Config::SENSOR_FAILS_BEFORE_RECOVERY));

    if (consecutiveSensorFailures >= Config::SENSOR_FAILS_BEFORE_RECOVERY) {
      mpuReady = false;
      Serial.println("[MPU] Marked offline; recovery will be attempted.");
      sendStatus(true);
    }
    return;
  }

  consecutiveSensorFailures = 0;
  lastSensorGoodMs = millis();

  const float ax = accelEvent.acceleration.x;
  const float ay = accelEvent.acceleration.y;
  const float az = accelEvent.acceleration.z;

  const float rawG = sqrtf(ax * ax + ay * ay + az * az) / Config::GRAVITY_MS2;

  magnitudeEmaG = Config::MAG_EMA_ALPHA * rawG +
                  (1.0f - Config::MAG_EMA_ALPHA) * magnitudeEmaG;

  // Low-pass accelerometer axes to estimate the gravity/orientation vector.
  gravityX = Config::GRAVITY_EMA_ALPHA * ax +
             (1.0f - Config::GRAVITY_EMA_ALPHA) * gravityX;
  gravityY = Config::GRAVITY_EMA_ALPHA * ay +
             (1.0f - Config::GRAVITY_EMA_ALPHA) * gravityY;
  gravityZ = Config::GRAVITY_EMA_ALPHA * az +
             (1.0f - Config::GRAVITY_EMA_ALPHA) * gravityZ;

  const float rawGyroDps = sqrtf(gyroEvent.gyro.x * gyroEvent.gyro.x +
                                 gyroEvent.gyro.y * gyroEvent.gyro.y +
                                 gyroEvent.gyro.z * gyroEvent.gyro.z) *
                           RAD_TO_DEG;

  gyroEmaDps = Config::GYRO_EMA_ALPHA * rawGyroDps +
               (1.0f - Config::GYRO_EMA_ALPHA) * gyroEmaDps;

  const float tiltDeg = calculateTiltDegrees();

  // Deliberately use rawG for free-fall and impact peak detection.
  runFallDetector(rawG, tiltDeg, gyroEmaDps);

#if SAFEBELT_DEBUG_TELEMETRY
  static uint32_t lastPrintMs = 0;
  if (millis() - lastPrintMs >= 200) {
    lastPrintMs = millis();
    Serial.printf("[DATA] Graw=%.2f Gema=%.2f tilt=%.1f gyro=%.1f state=%s\n",
                  rawG,
                  magnitudeEmaG,
                  tiltDeg,
                  gyroEmaDps,
                  fallStateName(fallState));
  }
#endif
}

void manageSensorHealth() {
  const uint32_t nowMs = millis();

  if (mpuReady && nowMs - lastSensorGoodMs > Config::SENSOR_STALE_MS) {
    Serial.println("[MPU] Sensor data stale; forcing recovery.");
    mpuReady = false;
    sendStatus(true);
  }

  if (!mpuReady && nowMs - lastSensorRetryMs >= Config::SENSOR_RETRY_MS) {
    lastSensorRetryMs = nowMs;
    const bool recovered = initMpu();
    if (recovered) {
      // Reset filters after a sensor restart to prevent stale-state artifacts.
      magnitudeEmaG = 1.0f;
      gravityX = Config::GRAVITY_MS2;
      gravityY = 0.0f;
      gravityZ = 0.0f;
      gyroEmaDps = 0.0f;
      transitionFallState(FallState::MONITORING, "MPU recovered");
      sendStatus(true);
    }
  }
}

// ============================================================================
// Startup diagnostics
// ============================================================================

void printStartupBanner() {
  Serial.println();
  Serial.println("============================================================");
  Serial.println(" SafeBelt Master Final v1.0.0");
  Serial.println(" ESP32 + MPU6050 + BLE + SOS + Battery + Haptic");
  Serial.println("============================================================");
  Serial.printf(" Pins: SDA=%u SCL=%u MOTOR=%u SOS=%u VBAT=%u LED=%u\n",
                Hardware::SDA_PIN,
                Hardware::SCL_PIN,
                Hardware::MOTOR_PIN,
                Hardware::SOS_PIN,
                Hardware::BATTERY_PIN,
                Hardware::LED_PIN);
  Serial.printf(" Arduino-ESP32 core: %d.%d.%d\n",
                ESP_ARDUINO_VERSION_MAJOR,
                ESP_ARDUINO_VERSION_MINOR,
                ESP_ARDUINO_VERSION_PATCH);
  Serial.println("============================================================");
}

// ============================================================================
// Arduino setup / loop
// ============================================================================

void setup() {
  Serial.begin(115200);
  delay(100);

  printStartupBanner();

  pinMode(Hardware::LED_PIN, OUTPUT);
  setLed(false);

  pinMode(Hardware::SOS_PIN, INPUT_PULLUP);
  pinMode(Hardware::BATTERY_PIN, INPUT);

  haptic.begin();

  analogReadResolution(12);
  analogSetPinAttenuation(Hardware::BATTERY_PIN, ADC_11db);

  loadPersistentState();

  // Battery first: this also initializes the battery state used by haptic policy.
  updateBattery(true);

  // Sensor failure must not prevent SOS/BLE from operating.
  initMpu();

  setupBle();
  sendStatus(false);

  if (pendingEmergency.active) {
    Serial.printf("[RECOVERY] Unacknowledged emergency restored: seq=%08lX type=%u\n",
                  static_cast<unsigned long>(pendingEmergency.sequence),
                  static_cast<unsigned>(pendingEmergency.type));
  }

  Serial.println("[SYSTEM] SafeBelt ready.");
}

void loop() {
  // High-priority, always-available functions.
  haptic.update();
  handleSosButton();
  processAck();
  updateBleAndLed();
  updateBattery(false);

  // Keep manual SOS/BLE working even when the MPU is offline.
  manageSensorHealth();

  const uint32_t nowUs = micros();
  if (mpuReady && nowUs - lastSensorSampleUs >= Config::SENSOR_PERIOD_US) {
    lastSensorSampleUs = nowUs;
    processSensorSample();
  }

  // Yield to BLE/RTOS tasks without blocking detection timing.
  delay(1);
}
