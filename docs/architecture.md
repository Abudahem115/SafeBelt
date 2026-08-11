# SafeBelt System Architecture

SafeBelt is an end-to-end smart wearable belt system designed to provide local fall detection and manual SOS emergency dispatch for elderly individuals.

---

## 1. System Topology

### Production Cloud Architecture (Default Target)
```mermaid
flowchart TD
    subgraph Hardware ["ESP32 SafeBelt Wearable"]
        ESP[ESP32 Microcontroller]
        MPU[MPU-6050 Accelerometer/Gyro]
        BTN[Physical SOS Button]
        VIB[Vibration Motor]
        BAT[LiPo Battery 3.7V]
        MPU -->|Fall Confirmed| ESP
        BTN -->|3-sec Long Press| ESP
        ESP -->|Vibrate| VIB
    end

    subgraph Mobile ["Flutter Mobile Application (Android / iOS)"]
        BLE[SafebeltBleManager]
        GPS[LocationService]
        STORE[StorageService / Local Queue]
        REPO[EmergencyRepository State Machine]
        BLE --> REPO
        GPS --> REPO
        STORE <--> REPO
    end

    subgraph Cloud ["Railway Cloud Backend (Production)"]
        API[Node.js TypeScript Express]
        DB[("SQLite Volume (/data/safebelt.db)")]
        AUTH[Bearer Auth Middleware]
        API <--> DB
        AUTH --> API
    end

    subgraph Notification ["Caregiver Channel"]
        LINE[LINE Messaging API]
        GROUP[Caregiver / Officer LINE Group]
        LINE --> GROUP
    end

    ESP <-->|BLE 4.2/5.0 Service 7f4b0001| BLE
    REPO <-->|HTTPS Bearer Token| API
    API <-->|LINE Push & Location API| LINE
```

---

## 2. Environment Architecture Comparison

| Dimension | Local Development Architecture | Production Cloud Architecture |
|---|---|---|
| **Backend Host** | Local PC (`http://192.168.x.x:3000`) | Railway Cloud (`https://safebelt-production.up.railway.app`) |
| **Transport Protocol** | Cleartext HTTP (Debug build) | Enforced HTTPS (Release build) |
| **SQLite Storage** | Local directory (`./data/safebelt.db`) | Railway Persistent Volume (`/data/safebelt.db`) |
| **PC Dependency** | Requires laptop/PC running Express | Independent (No PC required) |
| **Target Mobile Build** | Debug APK (`flutter build apk --debug`) | Release APK (`flutter build apk --release`) |
