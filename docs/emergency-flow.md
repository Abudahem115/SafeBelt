# SafeBelt Emergency Execution Flow & Supabase Cloud Architecture

This document describes the complete lifecycle of a SafeBelt emergency event from physical detection on the ESP32 hardware to caregiver notification via LINE and final hardware acknowledgement.

---

## 1. Supabase Production Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    participant ESP as ESP32 Wearable
    participant APP as Flutter App (Android/iOS)
    participant GPS as Phone GPS
    participant SUPA as Supabase Edge Function (emergency)
    participant PG as Supabase PostgreSQL Database
    participant LINE as LINE Messaging API
    participant CG as Caregivers / LINE Group

    Note over ESP: Fall Detected or SOS Pressed (1.5s)
    ESP->>ESP: Activate Vibration Motor
    ESP->>APP: BLE Notification: E,00000002,2,84 (ALERT Char)

    Note over APP: Validate Packet Format & Hex Event ID
    APP->>GPS: Request Fresh Location (8s timeout)
    GPS-->>APP: Return Coordinates (or fallback lastKnown / unavailable)

    Note over APP: Save Event to Local Pending Queue
    APP->>SUPA: POST /functions/v1/emergency (Authorization: Bearer <token>)

    Note over SUPA: Verify Bearer Token & Idempotency (deviceId + eventId)
    SUPA->>PG: Query & Insert Record (Status: RECEIVED -> LINE_PENDING)
    SUPA->>LINE: POST Push Message + Location Message
    LINE-->>CG: Deliver 🆘 SOS Alert + Map Location
    LINE-->>SUPA: HTTP 200 OK
    SUPA->>PG: Update Status: LINE_SENT
    SUPA-->>APP: HTTP 200 { ok: true, duplicate: false, delivered: true }

    Note over APP: State: BACKEND_ACCEPTED -> WAITING_BLE_ACK
    APP->>ESP: Write BLE ACK: A,00000002 (ACK Char)
    Note over ESP: Hardware Clears Pending Retransmission
    Note over APP: State: ACKED
```

---

## 2. Environment Architecture

- **Supabase Cloud Backend**:
  - Flutter App -> `https://<project-ref>.supabase.co/functions/v1/emergency`
  - Database: Supabase PostgreSQL (`emergency_events` table)
  - Webhook Endpoint: `https://<project-ref>.supabase.co/functions/v1/line-webhook`
