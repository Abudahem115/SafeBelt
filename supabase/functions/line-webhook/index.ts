import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-line-signature',
};

async function verifyLineSignature(bodyText: string, signature: string, channelSecret: string): Promise<boolean> {
  if (!signature || !channelSecret) return false;
  try {
    const encoder = new TextEncoder();
    const keyData = encoder.encode(channelSecret);
    const messageData = encoder.encode(bodyText);

    const cryptoKey = await crypto.subtle.importKey(
      'raw',
      keyData,
      { name: 'HMAC', hash: 'SHA-256' },
      false,
      ['sign']
    );

    const signatureBuffer = await crypto.subtle.sign('HMAC', cryptoKey, messageData);
    const bytes = new Uint8Array(signatureBuffer);

    let binary = '';
    for (let i = 0; i < bytes.byteLength; i++) {
      binary += String.fromCharCode(bytes[i]);
    }
    const calculatedBase64 = btoa(binary);

    return calculatedBase64 === signature;
  } catch (err) {
    console.error('[LINE Signature Error]', err);
    return false;
  }
}

serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const signature = req.headers.get('x-line-signature') || '';
    const channelSecret = Deno.env.get('LINE_CHANNEL_SECRET') || '';

    const bodyText = await req.text();

    // Verify HMAC SHA-256 Signature BEFORE processing events
    if (channelSecret) {
      const isValid = await verifyLineSignature(bodyText, signature, channelSecret);
      if (!isValid) {
        console.warn('[LINE Webhook] Rejected invalid signature');
        return new Response(JSON.stringify({ ok: false, error: 'Invalid LINE signature' }), {
          status: 401,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        });
      }
    }

    const payload = JSON.parse(bodyText || '{}');
    const events = payload.events || [];

    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const supabaseKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
    const supabase = createClient(supabaseUrl, supabaseKey);

    for (const event of events) {
      const sourceType = event.source?.type || 'unknown';
      const userId = event.source?.userId || null;
      const groupId = event.source?.groupId || event.source?.roomId || null;

      console.log(`[LINE Webhook Verified] Source: ${sourceType}, User: ${userId || 'N/A'}, Group: ${groupId || 'N/A'}`);

      await supabase.from('line_webhooks').insert({
        source_type: sourceType,
        user_id: userId,
        group_id: groupId,
        raw_payload: event,
      });
    }

    return new Response(JSON.stringify({ ok: true }), {
      status: 200,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err: any) {
    return new Response(JSON.stringify({ ok: false, error: err.message }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
