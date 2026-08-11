import { Request, Response } from 'express';
import { z } from 'zod';
import { findEmergencyEvent, saveEmergencyEvent, updateEmergencyState, ensureDbReady } from '../models/db';
import { LineService } from '../services/line/lineService';

const emergencySchema = z.object({
  deviceId: z.string().min(1, 'deviceId is required'),
  eventId: z.string().regex(/^[0-9A-Fa-f]{8}$/, 'eventId must be an 8-character hex string'),
  eventType: z.enum(['FALL', 'SOS']),
  batteryPercentage: z.number().int().min(0).max(100),
  receivedAt: z.string().datetime({ offset: true }).or(z.string().refine((val) => !isNaN(Date.parse(val)), 'Invalid date format')),
  location: z.object({
    available: z.boolean(),
    latitude: z.number().min(-90).max(90).optional(),
    longitude: z.number().min(-180).max(180).optional(),
    accuracyMeters: z.number().min(0).optional(),
    source: z.string().optional(),
  }),
});

export async function handleEmergency(req: Request, res: Response): Promise<void> {
  await ensureDbReady();

  const parseResult = emergencySchema.safeParse(req.body);
  if (!parseResult.success) {
    res.status(400).json({
      ok: false,
      error: 'Invalid emergency payload',
      details: parseResult.error.flatten().fieldErrors,
    });
    return;
  }

  const data = parseResult.data;

  // 1. Backend Idempotency & Duplicate Check
  const existing = findEmergencyEvent(data.deviceId, data.eventId);
  if (existing) {
    if (existing.state === 'LINE_SENT') {
      res.status(200).json({
        ok: true,
        duplicate: true,
        delivered: true,
        eventId: data.eventId,
      });
      return;
    }
  } else {
    saveEmergencyEvent({
      device_id: data.deviceId,
      event_id: data.eventId,
      event_type: data.eventType,
      battery_percentage: data.batteryPercentage,
      received_at: data.receivedAt,
      location_available: data.location.available ? 1 : 0,
      latitude: data.location.latitude ?? null,
      longitude: data.location.longitude ?? null,
      accuracy_meters: data.location.accuracyMeters ?? null,
      location_source: data.location.source ?? null,
      state: 'RECEIVED',
    });
  }

  updateEmergencyState(data.deviceId, data.eventId, 'LINE_PENDING');

  // 2. Dispatch LINE Emergency Message
  const lineResult = await LineService.sendEmergency({
    deviceId: data.deviceId,
    eventId: data.eventId,
    eventType: data.eventType,
    batteryPercentage: data.batteryPercentage,
    receivedAt: data.receivedAt,
    location: data.location,
  });

  if (lineResult.success) {
    updateEmergencyState(data.deviceId, data.eventId, 'LINE_SENT');
    res.status(200).json({
      ok: true,
      duplicate: false,
      delivered: true,
      eventId: data.eventId,
    });
  } else {
    updateEmergencyState(data.deviceId, data.eventId, 'FAILED');
    res.status(503).json({
      ok: false,
      delivered: false,
      eventId: data.eventId,
      retryable: true,
      error: lineResult.error || 'Failed to deliver message via LINE',
    });
  }
}
