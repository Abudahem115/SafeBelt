import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

interface EmergencyPayload {
  deviceId: string;
  eventId: string;
  eventType: 'FALL' | 'SOS';
  batteryPercentage: number;
  receivedAt: string;
  location: {
    available: boolean;
    latitude?: number;
    longitude?: number;
    accuracyMeters?: number;
    source?: string;
  };
}

function sanitizeLog(message: string): string {
  const token = Deno.env.get('LINE_CHANNEL_ACCESS_TOKEN');
  const secret = Deno.env.get('LINE_CHANNEL_SECRET');
  let sanitized = message;
  if (token) sanitized = sanitized.replaceAll(token, '[REDACTED_TOKEN]');
  if (secret) sanitized = sanitized.replaceAll(secret, '[REDACTED_SECRET]');
  return sanitized;
}

function buildThaiLineTextMessage(data: EmergencyPayload): string {
  const isFall = data.eventType === 'FALL';
  const header = isFall
    ? '🚨 แจ้งเตือนฉุกเฉิน SafeBelt\n\nตรวจพบการหกล้ม!'
    : '🆘 แจ้งเตือนฉุกเฉิน SafeBelt\n\nกดปุ่มขอความช่วยเหลือ SOS!';

  // Format time using Asia/Bangkok (UTC+7) timezone
  const formattedTime = new Date(data.receivedAt).toLocaleString('th-TH', {
    timeZone: 'Asia/Bangkok',
    year: 'numeric',
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hour12: false,
  });

  let body = `รหัสอุปกรณ์: ${data.deviceId}\nเวลาเกิดเหตุ: ${formattedTime}`;

  if (data.location && data.location.available && data.location.latitude != null && data.location.longitude != null) {
    const accuracyStr = data.location.accuracyMeters != null ? `±${Math.round(data.location.accuracyMeters)} เมตร` : 'ไม่ระบุ';
    body += `\nความแม่นยำของพิกัด: ${accuracyStr}`;
  } else {
    body += `\n⚠️ ไม่สามารถดึงพิกัด GPS ได้`;
  }

  return `${header}\n\n${body}`;
}

serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    // 1. Authenticate Request
    const authHeader = req.headers.get('Authorization');
    const expectedToken = Deno.env.get('SAFEBELT_API_TOKEN');
    if (!expectedToken) {
      return new Response(
        JSON.stringify({ ok: false, error: 'Server misconfiguration: SAFEBELT_API_TOKEN is not set' }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return new Response(
        JSON.stringify({ ok: false, error: 'Unauthorized: Missing Authorization header' }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    const token = authHeader.substring(7).trim();
    if (token !== expectedToken) {
      return new Response(
        JSON.stringify({ ok: false, error: 'Forbidden: Invalid API bearer token' }),
        { status: 403, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    // 2. Parse & Validate Payload
    const body: EmergencyPayload = await req.json();

    if (!body.deviceId || typeof body.deviceId !== 'string') {
      return new Response(JSON.stringify({ ok: false, error: 'Invalid deviceId' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const hexEightRegex = /^[0-9A-Fa-f]{8}$/;
    if (!body.eventId || !hexEightRegex.test(body.eventId)) {
      return new Response(
        JSON.stringify({ ok: false, error: 'Invalid eventId format: must be 8 hex characters' }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    if (body.eventType !== 'FALL' && body.eventType !== 'SOS') {
      return new Response(JSON.stringify({ ok: false, error: 'Invalid eventType' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    if (
      typeof body.batteryPercentage !== 'number' ||
      body.batteryPercentage < 0 ||
      body.batteryPercentage > 100
    ) {
      return new Response(JSON.stringify({ ok: false, error: 'Invalid batteryPercentage' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    // 3. Initialize Supabase Service Role Client
    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
    const supabase = createClient(supabaseUrl, supabaseKey);

    // 4. Backend Idempotency Check
    const { data: existing } = await supabase
      .from('emergency_events')
      .select('state')
      .eq('device_id', body.deviceId)
      .eq('event_id', body.eventId)
      .maybeSingle();

    if (existing) {
      if (existing.state === 'LINE_SENT') {
        return new Response(
          JSON.stringify({
            ok: true,
            duplicate: true,
            delivered: true,
            eventId: body.eventId,
          }),
          { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
        );
      }
    } else {
      await supabase.from('emergency_events').insert({
        device_id: body.deviceId,
        event_id: body.eventId,
        event_type: body.eventType,
        battery_percentage: body.batteryPercentage,
        received_at: body.receivedAt,
        location_available: body.location.available,
        latitude: body.location.latitude ?? null,
        longitude: body.location.longitude ?? null,
        accuracy_meters: body.location.accuracyMeters ?? null,
        location_source: body.location.source ?? null,
        state: 'RECEIVED',
      });
    }

    // Update state to LINE_PENDING
    await supabase
      .from('emergency_events')
      .update({ state: 'LINE_PENDING', updated_at: new Date().toISOString() })
      .eq('device_id', body.deviceId)
      .eq('event_id', body.eventId);

    // 5. Build Two LINE Messages: Bubble 1 (Thai Text) + Bubble 2 (LINE Location Card)
    const lineTargetId = Deno.env.get('LINE_TARGET_ID');
    const lineToken = Deno.env.get('LINE_CHANNEL_ACCESS_TOKEN');

    let lineSuccess = false;
    let lineError: string | undefined;

    if (!lineTargetId || !lineToken || lineToken.startsWith('test_')) {
      console.log(`[Supabase Edge Function] Test mode or missing LINE token. Mocking push success for ${body.eventId}.`);
      lineSuccess = true;
    } else {
      const messages: any[] = [
        {
          type: 'text',
          text: buildThaiLineTextMessage(body),
        },
      ];

      if (
        body.location &&
        body.location.available &&
        body.location.latitude != null &&
        body.location.longitude != null
      ) {
        messages.push({
          type: 'location',
          title: body.eventType === 'FALL' ? 'ตำแหน่งที่เกิดการหกล้ม' : 'ตำแหน่งที่กดปุ่ม SOS',
          address: 'ตำแหน่งปัจจุบันของผู้สูงอายุ (SafeBelt)',
          latitude: body.location.latitude,
          longitude: body.location.longitude,
        });
      }

      try {
        const res = await fetch('https://api.line.me/v2/bot/message/push', {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${lineToken}`,
          },
          body: JSON.stringify({
            to: lineTargetId,
            messages,
          }),
        });

        if (res.ok) {
          lineSuccess = true;
        } else {
          const errText = await res.text();
          lineError = sanitizeLog(errText);
        }
      } catch (err: any) {
        lineError = sanitizeLog(err.message || 'Network error');
      }
    }

    // 6. Update Final State and Respond
    if (lineSuccess) {
      await supabase
        .from('emergency_events')
        .update({ state: 'LINE_SENT', updated_at: new Date().toISOString() })
        .eq('device_id', body.deviceId)
        .eq('event_id', body.eventId);

      return new Response(
        JSON.stringify({
          ok: true,
          duplicate: false,
          delivered: true,
          eventId: body.eventId,
        }),
        { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    } else {
      await supabase
        .from('emergency_events')
        .update({ state: 'FAILED', updated_at: new Date().toISOString() })
        .eq('device_id', body.deviceId)
        .eq('event_id', body.eventId);

      return new Response(
        JSON.stringify({
          ok: false,
          delivered: false,
          eventId: body.eventId,
          retryable: true,
          error: lineError || 'LINE push message failed',
        }),
        { status: 503, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }
  } catch (e: any) {
    return new Response(JSON.stringify({ ok: false, error: e.message }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
