# SafeBelt Production Railway Deployment Guide

This guide provides step-by-step instructions for deploying the **SafeBelt Cloud Backend** to [Railway](https://railway.app) with persistent SQLite storage mounted at `/data`, HTTPS public domain configuration, and LINE Messaging API integration.

---

## 1. Railway Project Setup

1. Sign in to [Railway.app](https://railway.app).
2. Click **New Project** -> **Deploy from GitHub repo**.
3. Select your `safebelt` repository and choose the `server` directory as the root.
4. Railway will automatically detect the Node.js TypeScript project and deploy using Nixpacks / `npm start`.

---

## 2. Persistent Volume Setup (`/data`)

> [!IMPORTANT]
> Railway application filesystems are ephemeral. Without a persistent volume, the SQLite database would reset on every deployment or server restart.

1. In your Railway project service view, click **+ Add Volume**.
2. Set Mount Path to:
   ```
   /data
   ```
3. Set Volume Name to:
   ```
   safebelt-sqlite-volume
   ```
4. Attach the volume to your backend service.

---

## 3. Environment Variables Configuration

In Railway Service -> **Variables**, add the following production variables:

```env
HOST=0.0.0.0
PORT=3000

DATABASE_PATH=/data/safebelt.db

APP_ENV=production

API_AUTH_TOKEN=your_strong_random_bearer_token_here

LINE_CHANNEL_ACCESS_TOKEN=your_line_channel_access_token_here
LINE_CHANNEL_SECRET=your_line_channel_secret_here
LINE_TARGET_ID=your_discovered_line_group_or_user_id
```

---

## 4. Public Domain Generation

1. In Railway Service -> **Settings** -> **Networking**, click **Generate Domain**.
2. Railway will generate a public HTTPS URL (e.g. `https://safebelt-production.up.railway.app`).

---

## 5. Production Health Check Verification

Test your public endpoint:
```bash
curl https://safebelt-production.up.railway.app/health
```

Expected Response:
```json
{
  "ok": true,
  "service": "SafeBelt Backend"
}
```

---

## 6. LINE Webhook Configuration

1. Log in to [LINE Developers Console](https://developers.line.biz/).
2. Select your Messaging API Channel -> **Messaging API settings**.
3. Set **Webhook URL** to:
   ```
   https://safebelt-production.up.railway.app/api/v1/line/webhook
   ```
4. Enable **Use webhook**.
5. Click **Verify** to confirm signature verification.

---

## 7. Flutter Mobile Production Configuration

Set the production backend URL in `mobile/lib/core/config/app_environment.dart`:
```dart
static const String productionBaseUrl = 'https://safebelt-production.up.railway.app';
```

When compiled in Release mode (`flutter build apk --release`), the mobile app automatically communicates with the production Railway HTTPS backend.
