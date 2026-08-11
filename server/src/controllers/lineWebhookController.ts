import { Request, Response } from 'express';
import crypto from 'crypto';
import { config } from '../config';
import { saveWebhookEvent } from '../models/db';

export function verifyLineSignature(body: string | Buffer, signature: string, channelSecret: string): boolean {
  if (!signature || !channelSecret) return false;
  const hash = crypto.createHmac('sha256', channelSecret).update(body).digest('base64');
  return hash === signature;
}

export function handleLineWebhook(req: Request, res: Response): void {
  const signature = req.headers['x-line-signature'] as string;
  const channelSecret = config.lineChannelSecret;
  const rawBody = (req as any).rawBody || JSON.stringify(req.body);

  if (channelSecret && config.env !== 'test') {
    const isValid = verifyLineSignature(rawBody, signature, channelSecret);
    if (!isValid) {
      console.warn('[LINE Webhook] Rejected invalid signature');
      res.status(401).json({ ok: false, error: 'Invalid LINE signature' });
      return;
    }
  }

  const events = req.body.events || [];
  for (const event of events) {
    const sourceType = event.source?.type || 'unknown';
    const userId = event.source?.userId;
    const groupId = event.source?.groupId || event.source?.roomId;

    console.log(`[LINE Webhook Verified] Source: ${sourceType}, User: ${userId || 'N/A'}, Group/Room: ${groupId || 'N/A'}`);
    saveWebhookEvent(sourceType, userId, groupId, JSON.stringify(event));
  }

  res.status(200).json({ ok: true });
}
