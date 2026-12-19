# SafeBelt System Architecture

SafeBelt is an end-to-end smart wearable belt system designed to provide local fall detection and manual SOS emergency dispatch for elderly individuals.

---

## 1. System Topology

### Supabase Production Cloud Architecture (Default Target)
```mermaid
flowchart TD
    subgraph Hardware ["ESP32 SafeBelt Wearable"]
        ESP[ESP32 Microcontroller]
        MPU[MPU-6050 Accelerometer/Gyro]
        BTN[Physical SOS Button]
        VIB[Vibration Motor]
        BAT[LiPo Battery 3.7V]
        MPU -->|Fall Confirmed| ESP
        BTN -->|1.5-sec Long Press| ESP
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

    subgraph Cloud ["Supabase Cloud Platform (Production)"]
        EDGE[Supabase Edge Function /emergency]
        PG[(Supabase PostgreSQL Database)]
        RLS[Row Level Security & UNIQUE Constraint]
        EDGE <--> PG
        RLS --- PG
    end

    subgraph Notification ["Caregiver Channel"]
        LINE[LINE Messaging API]
        GROUP[Caregiver / Officer LINE Group]
        LINE --> GROUP
    end

    ESP <-->|BLE 4.2/5.0 Service 7f4b0001| BLE
    REPO <-->|HTTPS Bearer Token| EDGE
    EDGE <-->|LINE Push & Location API| LINE
```

---

## 2. Cloud Architecture Specifications

| Dimension | Specification / Value |
|---|---|
| **Backend Service** | Supabase Edge Functions (`https://<project-ref>.supabase.co/functions/v1`) |
| **Database Engine** | Supabase PostgreSQL (`emergency_events` table) |
| **Data Integrity** | PostgreSQL `UNIQUE(device_id, event_id)` + RLS Policies |
| **Transport Protocol** | Enforced HTTPS Bearer Authentication |
| **PC Dependency** | **Zero PC Dependency** (Standalone cloud backend) |
| **Target Mobile Build** | Release APK (`flutter build apk --release`) / Debug APK (`flutter build apk --debug`) |
