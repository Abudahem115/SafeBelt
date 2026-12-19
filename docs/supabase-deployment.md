# SafeBelt Supabase Production Deployment Guide

This guide provides step-by-step instructions for deploying the **SafeBelt Production Backend** to [Supabase](https://supabase.com) using Supabase PostgreSQL (with RLS security and UNIQUE constraints) and Supabase Edge Functions.

**Active Supabase Project ID**: `your-project-ref`
**Project Domain**: `https://your-project-ref.supabase.co`

---

## 1. Supabase Project Configuration

- **Project ID**: `your-project-ref`
- **Project URL**: `https://your-project-ref.supabase.co`
- **Edge Functions Base URL**: `https://your-project-ref.supabase.co/functions/v1`

---

## 2. Apply Database Migrations & RLS Policies

### Option A: Using Supabase CLI
```bash
# Link your active project
supabase link --project-ref your-project-ref

# Apply SQL migrations
supabase db push
```

### Option B: Using Supabase SQL Editor
1. Open Supabase Dashboard (`https://supabase.com/dashboard/project/your-project-ref`) -> **SQL Editor**.
2. Copy the contents of [`supabase/migrations/20260811000000_create_emergency_events.sql`](file:///c:/Projects/safebelt/supabase/migrations/20260811000000_create_emergency_events.sql).
3. Click **Run** to create `emergency_events` and `line_webhooks` tables with `UNIQUE(device_id, event_id)` constraints and RLS security policies.

---

## 3. Configure Supabase Edge Function Secrets

In Supabase Dashboard -> **Project Settings** -> **Edge Functions** (or via Supabase CLI), set the following production secrets:

```bash
supabase secrets set SAFEBELT_API_TOKEN="your_strong_bearer_token"
supabase secrets set LINE_CHANNEL_ACCESS_TOKEN="your_line_channel_access_token"
supabase secrets set LINE_CHANNEL_SECRET="your_line_channel_secret"
supabase secrets set LINE_TARGET_ID="your_line_group_or_user_id"
```

---

## 4. Deploy Supabase Edge Functions

```bash
# Deploy Emergency Function
supabase functions deploy emergency --no-verify-jwt

# Deploy LINE Webhook Function
supabase functions deploy line-webhook --no-verify-jwt
```

---

## 5. Webhook & Flutter Endpoint URLs

- **Emergency Endpoint URL**:
  ```
  https://your-project-ref.supabase.co/functions/v1/emergency
  ```
- **LINE Webhook URL**:
  ```
  https://your-project-ref.supabase.co/functions/v1/line-webhook
  ```

---

## 6. Configure LINE Webhook

1. Log in to [LINE Developers Console](https://developers.line.biz/).
2. Navigate to your Messaging API Channel -> **Messaging API settings**.
3. Set **Webhook URL** to:
   ```
   https://your-project-ref.supabase.co/functions/v1/line-webhook
   ```
4. Enable **Use webhook** and click **Verify** to confirm HMAC SHA-256 signature verification.

---

## 7. Configure Flutter Production Base URL

In `mobile/lib/core/config/app_environment.dart`:
```dart
static const String productionBaseUrl = 'https://your-project-ref.supabase.co/functions/v1';
```

When built in Release mode (`flutter build apk --release`), the app automatically posts emergency payloads over HTTPS to the Supabase Cloud backend.
