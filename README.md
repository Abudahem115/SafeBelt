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
Railway Cloud Backend (https://<railway-domain>)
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

| Environment | Architecture | Mobile Endpoint | Backend SQLite Database |
|---|---|---|---|
| **Local Development** | Phone -> Windows PC | `http://192.168.x.x:3000` | `./data/safebelt.db` |
| **Production Cloud** | Phone -> Railway Cloud | `https://safebelt-production.up.railway.app` | `/data/safebelt.db` (Persistent Volume) |

---

## System Architecture

```mermaid
sequenceDiagram
    autonumber
    participant ESP as ESP32 Wearable
    participant APP as Flutter App
    participant GPS as Phone GPS
    participant API as Railway Cloud Backend (HTTPS)
    participant LINE as LINE Messaging API

    ESP->>ESP: Fall Confirmed / SOS Pressed
    ESP->>APP: BLE Notify: E,00000002,2,84
    APP->>GPS: Acquire Location (Fresh / Fallback)
    GPS-->>APP: Return Coordinates
    APP->>API: POST /api/v1/emergency (HTTPS)
    API->>LINE: Push Text + Location Message
    LINE-->>API: HTTP 200 OK
    API-->>APP: { ok: true, delivered: true }
    APP->>ESP: Write BLE ACK: A,00000002
```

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
│   │   ├── l10n/           # English, Arabic (RTL), Thai ARBs
│   │   ├── screens/        # Onboarding, Connection, Dashboard, Active Emergency, History, Settings
│   │   └── main.dart
│   ├── test/               # Flutter unit & parser tests
│   └── pubspec.yaml
├── server/                 # Node.js TypeScript Backend
│   ├── src/
│   │   ├── config/         # Environment variables & setup
│   │   ├── controllers/    # Emergency & LINE Webhook controllers
│   │   ├── middleware/     # Bearer Auth middleware
│   │   ├── models/         # Persistent SQLite database schema & store
│   │   └── services/       # LINE Messaging API integration
│   ├── tests/              # Backend integration tests
│   ├── .env.example
│   ├── nixpacks.toml       # Railway deployment config
│   └── package.json
└── docs/                   # Detailed Architecture & Railway Deployment Documentation
```

---

## Build & Test Commands

### Backend Verification
```bash
cd server
npm test
npm run build
```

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

## Railway Cloud Deployment

See detailed step-by-step instructions in [docs/railway-deployment.md](file:///c:/Projects/safebelt/docs/railway-deployment.md).
