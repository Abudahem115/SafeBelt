import request from 'supertest';
import crypto from 'crypto';
import { app } from '../src/app';
import { config } from '../src/config';
import { db, ensureDbReady, findEmergencyEvent } from '../src/models/db';

describe('SafeBelt Backend Integration & SQLite Persistence Tests', () => {
  const validToken = config.apiAuthToken;
  const authHeader = `Bearer ${validToken}`;

  beforeAll(async () => {
    await ensureDbReady();
  });

  beforeEach(() => {
    db.prepare('DELETE FROM emergency_events').run();
  });

  describe('GET /health', () => {
    it('returns strict production health check without leaking internal paths or env vars', async () => {
      const res = await request(app).get('/health');
      expect(res.status).toBe(200);
      expect(res.body).toEqual({
        ok: true,
        service: 'SafeBelt Backend',
      });
    });
  });

  describe('POST /api/v1/emergency Auth & Security', () => {
    it('returns 401 when Authorization header is missing', async () => {
      const res = await request(app).post('/api/v1/emergency').send({});
      expect(res.status).toBe(401);
      expect(res.body.ok).toBe(false);
    });

    it('returns 403 when Bearer token is invalid', async () => {
      const res = await request(app)
        .post('/api/v1/emergency')
        .set('Authorization', 'Bearer invalid-token-xyz')
        .send({});
      expect(res.status).toBe(403);
      expect(res.body.ok).toBe(false);
    });
  });

  describe('POST /api/v1/emergency Payload Validation & SQLite Idempotency', () => {
    it('rejects invalid eventId format', async () => {
      const res = await request(app)
        .post('/api/v1/emergency')
        .set('Authorization', authHeader)
        .send({
          deviceId: 'SB-001',
          eventId: '123',
          eventType: 'SOS',
          batteryPercentage: 84,
          receivedAt: new Date().toISOString(),
          location: { available: false },
        });

      expect(res.status).toBe(400);
      expect(res.body.ok).toBe(false);
    });

    it('rejects battery percentage out of range', async () => {
      const res = await request(app)
        .post('/api/v1/emergency')
        .set('Authorization', authHeader)
        .send({
          deviceId: 'SB-001',
          eventId: '00000002',
          eventType: 'SOS',
          batteryPercentage: 150,
          receivedAt: new Date().toISOString(),
          location: { available: false },
        });

      expect(res.status).toBe(400);
      expect(res.body.ok).toBe(false);
    });

    it('persists a valid emergency event to SQLite with state LINE_SENT', async () => {
      const res = await request(app)
        .post('/api/v1/emergency')
        .set('Authorization', authHeader)
        .send({
          deviceId: 'SB-001',
          eventId: '00000002',
          eventType: 'SOS',
          batteryPercentage: 84,
          receivedAt: new Date().toISOString(),
          location: {
            available: true,
            latitude: 6.123456,
            longitude: 101.123456,
            accuracyMeters: 8.5,
            source: 'fresh',
          },
        });

      expect(res.status).toBe(200);
      expect(res.body).toEqual({
        ok: true,
        duplicate: false,
        delivered: true,
        eventId: '00000002',
      });

      const record = findEmergencyEvent('SB-001', '00000002');
      expect(record).toBeDefined();
      expect(record?.event_type).toBe('SOS');
      expect(record?.battery_percentage).toBe(84);
      expect(record?.state).toBe('LINE_SENT');
      expect(record?.latitude).toBe(6.123456);
      expect(record?.longitude).toBe(101.123456);
    });

    it('enforces UNIQUE(device_id, event_id) idempotency and does not resend LINE alert', async () => {
      const payload = {
        deviceId: 'SB-001',
        eventId: '00000003',
        eventType: 'FALL',
        batteryPercentage: 80,
        receivedAt: new Date().toISOString(),
        location: { available: false },
      };

      // First request
      const res1 = await request(app)
        .post('/api/v1/emergency')
        .set('Authorization', authHeader)
        .send(payload);

      expect(res1.status).toBe(200);
      expect(res1.body.duplicate).toBe(false);

      // Duplicate request with exact same deviceId + eventId
      const res2 = await request(app)
        .post('/api/v1/emergency')
        .set('Authorization', authHeader)
        .send(payload);

      expect(res2.status).toBe(200);
      expect(res2.body).toEqual({
        ok: true,
        duplicate: true,
        delivered: true,
        eventId: '00000003',
      });
    });
  });

  describe('POST /api/v1/line/webhook HMAC Signature Verification', () => {
    it('verifies valid HMAC SHA256 signature before processing payload', async () => {
      const secret = 'test_secret';
      config.lineChannelSecret = secret;

      const payload = JSON.stringify({
        events: [
          {
            type: 'message',
            source: { type: 'group', groupId: 'G1234567890', userId: 'U1234567890' },
          },
        ],
      });

      const signature = crypto.createHmac('sha256', secret).update(payload).digest('base64');

      const res = await request(app)
        .post('/api/v1/line/webhook')
        .set('x-line-signature', signature)
        .set('Content-Type', 'application/json')
        .send(payload);

      expect(res.status).toBe(200);
      expect(res.body.ok).toBe(true);
    });

    it('rejects request with invalid signature before processing payload', async () => {
      config.lineChannelSecret = 'test_secret';
      const payload = JSON.stringify({ events: [] });

      const res = await request(app)
        .post('/api/v1/line/webhook')
        .set('x-line-signature', 'invalid_signature_base64')
        .set('Content-Type', 'application/json')
        .send(payload);

      expect(res.status).toBe(401);
      expect(res.body.ok).toBe(false);
    });
  });
});
