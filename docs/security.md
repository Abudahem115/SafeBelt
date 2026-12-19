# SafeBelt Security Specification

Emergency monitoring requires high reliability and strict data protection standards.

---

## Core Security Controls

1. **Authentication Secrets**:
   - Backend Master Secrets & LINE Channel Access Tokens are stored **exclusively** as Supabase Edge Function Secrets (`SAFEBELT_API_TOKEN`, `LINE_CHANNEL_ACCESS_TOKEN`, `LINE_CHANNEL_SECRET`). They are never embedded in the Flutter mobile application.
   - Flutter uses `flutter_secure_storage` to store the client API Bearer token in encrypted platform storage (Android Keystore / iOS Keychain).

2. **Location Privacy**:
   - Coordinates are captured exclusively during active Fall or SOS emergencies. Continuous background movement tracking is prohibited.
   - Release logs redact precise coordinates (e.g. `6.54***, 101.28***`).

3. **LINE Webhook Signature Verification**:
   - `POST /functions/v1/line-webhook` calculates an HMAC SHA-256 hash using `LINE_CHANNEL_SECRET` over the raw request body buffer. Requests with missing or invalid `x-line-signature` headers are rejected with HTTP 401.

4. **Server Idempotency**:
   - Backend deduplicates emergency events based on `deviceId + eventId`. Duplicate uploads return `delivered: true, duplicate: true` without sending repeated push messages to LINE.

5. **Transport Security**:
   - Production API endpoints enforce HTTPS. Self-signed certificate overrides or "trust all certificates" hooks are prohibited in production code.
