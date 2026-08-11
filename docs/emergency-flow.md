# SafeBelt Emergency Execution Flow & Deployment Environments

This document describes the complete lifecycle of a SafeBelt emergency event from physical detection on the ESP32 hardware to caregiver notification via LINE and final hardware acknowledgement.

---

## 1. Production Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    participant ESP as ESP32 Wearable
    participant APP as Flutter App (Android/iOS)
    participant GPS as Phone GPS
    participant API as Railway Cloud Backend (HTTPS)
    participant LINE as LINE Messaging API
    participant CG as Caregivers / LINE Group

    Note over ESP: Fall Detected or SOS Pressed (3s)
    ESP->>ESP: Activate Vibration Motor
    ESP->>APP: BLE Notification: E,00000002,2,84 (ALERT Char)

    Note over APP: Validate Packet Format & Hex Event ID
    APP->>GPS: Request Fresh Location (8s timeout)
    GPS-->>APP: Return Coordinates (or fallback lastKnown / unavailable)

    Note over APP: Save Event to Local Pending Queue
    APP->>API: POST /api/v1/emergency (Authorization: Bearer <token>)

    Note over API: Check Idempotency (deviceId + eventId)
    API->>API: Save Record to SQLite (/data/safebelt.db, Status: RECEIVED)
    API->>LINE: POST Push Message + Location Message
    LINE-->>CG: Deliver 🆘 SOS Alert + Map Location
    LINE-->>API: HTTP 200 OK
    API->>API: Update Status: LINE_SENT
    API-->>APP: HTTP 200 { ok: true, duplicate: false, delivered: true }

    Note over APP: State: BACKEND_ACCEPTED -> WAITING_BLE_ACK
    APP->>ESP: Write BLE ACK: A,00000002 (ACK Char)
    Note over ESP: Hardware Clears Pending Retransmission
    Note over APP: State: ACKED
```

---

## 2. Environment Setup Summary

- **Local Development**:
  - Flutter App -> `http://192.168.x.x:3000` (Host PC running backend)
  - SQLite database at `./data/safebelt.db`
- **Production Cloud**:
  - Flutter App -> `https://safebelt-production.up.railway.app`
  - SQLite database at `/data/safebelt.db` (Railway persistent volume)
  - Production Webhook: `https://safebelt-production.up.railway.app/api/v1/line/webhook`
