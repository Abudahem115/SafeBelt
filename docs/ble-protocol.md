# SafeBelt BLE Protocol Specification

This document details the exact Bluetooth Low Energy (BLE) UUIDs, packet structures, and response semantics for the SafeBelt wearable belt firmware (`SafeBelt_System`).

---

## Device Identification

- **Device Name**: `SafeBelt_System`
- **Pairing / Bonding**: OS-level standard BLE passkey bonding. Hardcoding passkeys or bypassing pairing is strictly prohibited.

---

## BLE Services & Characteristics

### Custom SafeBelt Service
- **Service UUID**: `7f4b0001-1c7a-4f6a-9b2d-6f9b8a21c001`

| Characteristic Name | UUID | Direction | Properties | Description |
|---|---|---|---|---|
| **ALERT** | `7f4b0002-1c7a-4f6a-9b2d-6f9b8a21c001` | ESP32 -> Phone | READ, NOTIFY | Transmits emergency alert packets |
| **ACK** | `7f4b0003-1c7a-4f6a-9b2d-6f9b8a21c001` | Phone -> ESP32 | WRITE | Receives backend delivery confirmation ACK |
| **STATUS** | `7f4b0004-1c7a-4f6a-9b2d-6f9b8a21c001` | ESP32 -> Phone | READ, NOTIFY | Transmits raw diagnostic status strings |

### Standard Battery Service
- **Service UUID**: `180F`
- **Battery Level Characteristic**: `2A19` (Properties: READ, NOTIFY, value: 0 - 100 %)

---

## Packet Specifications

### 1. Alert Packet (ALERT Characteristic)
- **Format**: `E,<EVENT_ID>,<TYPE>,<BATTERY_PERCENT>`
- **Example Manual SOS**: `E,00000002,2,84`
- **Example Fall Confirmed**: `E,00000003,1,83`

#### Fields:
1. `E`: Prefix denoting Emergency Event.
2. `<EVENT_ID>`: Exactly 8 hexadecimal characters (e.g. `00000002`).
3. `<TYPE>`:
   - `1` = `FALL_CONFIRMED`
   - `2` = `MANUAL_SOS`
4. `<BATTERY_PERCENT>`: Integer between `0` and `100`.

### 2. ACK Packet (ACK Characteristic)
- **Format**: `A,<EVENT_ID>`
- **Example**: `A,00000002`
- **Rule**: Must only be written by the Flutter app **AFTER** the SafeBelt backend accepts the event and dispatches the LINE message (`delivered == true`).

### 3. Status Packet (STATUS Characteristic)
- **Observed Format**: `S,0,84,1,0`
- Raw status string preserved for diagnostics; safety decisions are not made on undocumented status fields.
