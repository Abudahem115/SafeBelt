# SafeBelt Smart Wearable Belt System

SafeBelt is a smart wearable belt application for elderly people, providing local fall detection, manual SOS emergency triggers, GPS location dispatching, and real-time LINE Messaging API alerts to caregivers and emergency response teams.

```
ESP32 SafeBelt Wearable
          |
          | BLE Notification: E,<EVENT_ID>,<TYPE>,<BATTERY>
          v
Flutter Mobile App (Android / iOS)
          |
          | GPS Location + HTTPS Payload
          v
Supabase Cloud Platform (Edge Function + PostgreSQL)
          |
          | LINE Messaging API (Push & Location Message)
          v
LINE Group / Caregivers / Officers
          |
          | Backend Delivery Confirmation (delivered: true)
          v
Flutter Mobile App
          |
          | Write BLE ACK: A,<EVENT_ID>
          v
ESP32 Wearable (Pending Emergency Cleared)
```

---

## Deployment Environments

| Environment | Architecture | Mobile Endpoint | Backend Database |
|---|---|---|---|
| **Supabase Production Cloud** | Phone -> Supabase Cloud | `https://<project-ref>.supabase.co/functions/v1` | Supabase PostgreSQL (`emergency_events`) |

---

## System Architecture

```mermaid
sequenceDiagram
    autonumber
    participant ESP as ESP32 Wearable
    participant APP as Flutter App
    participant GPS as Phone GPS
    participant SUPA as Supabase Cloud Backend
    participant LINE as LINE Messaging API

    ESP->>ESP: Fall Confirmed / SOS Pressed
    ESP->>APP: BLE Notify: E,00000002,2,84
    APP->>GPS: Acquire Location (Fresh / Fallback)
    GPS-->>APP: Return Coordinates
    APP->>SUPA: POST /functions/v1/emergency (HTTPS)
    SUPA->>LINE: Push Text + Location Message
    LINE-->>SUPA: HTTP 200 OK
    SUPA-->>APP: { ok: true, delivered: true }
    APP->>ESP: Write BLE ACK: A,00000002
```

---

## Hardware Wiring & Pinout

![SafeBelt Hardware Wiring Diagram](docs/wiring-diagram.jpg)

| Component | ESP32 Pin | Notes |
|---|---|---|
| **MPU-6050 (SDA / SCL)** | `GPIO 22` / `GPIO 23` | Powered by `3V3` & `GND` |
| **Coin Vibration Motor** | `GPIO 4` | Driven via 2N2222 NPN (`1kΩ` base resistor) + 1N4148 flyback diode |
| **SOS Push Button** | `GPIO 5` | Active-LOW (`INPUT_PULLUP`), 1.5-second hold |
| **Battery Voltage Divider** | `GPIO 34` | `100kΩ / 100kΩ` divider from LiPo (`TP4056` + `MT3608` boost to `VIN`) |

---

## Directory Structure

```
safebelt/
├── mobile/                 # Flutter Mobile Application
│   ├── lib/
│   │   ├── app/            # Material 3 Healthcare Theme
│   │   ├── core/           # Config (AppEnvironment), Constants, Enums
│   │   ├── models/         # EmergencyEvent, EmergencyLocation, RawBleStatus
│   │   ├── services/       # BLE Manager, Location Service, API Service, Storage
│   │   ├── repositories/   # EmergencyRepository State Machine
│   │   ├── providers/      # Riverpod Providers
│   │   ├── screens/        # Onboarding, Connection, Dashboard, Active Emergency, History, Settings
│   │   └── main.dart
│   ├── test/               # Flutter unit & parser tests
│   └── pubspec.yaml
├── supabase/               # Supabase Production Backend
│   ├── functions/
│   │   ├── emergency/      # Emergency Processing Edge Function (Deno/TS)
│   │   └── line-webhook/   # HMAC-verified Webhook Edge Function (Deno/TS)
│   ├── migrations/         # PostgreSQL schema, UNIQUE constraints, RLS policies
│   └── config.toml
├── firmware/               # ESP32 Wearable Firmware
└── docs/                   # Detailed Architecture & Deployment Documentation
```

---

## Build & Test Commands

### Mobile Verification & APK Build
```bash
cd mobile
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
flutter build apk --release
```

---

## Supabase Deployment Instructions

See detailed step-by-step instructions in [docs/supabase-deployment.md](file:///c:/Projects/safebelt/docs/supabase-deployment.md).
