# LINE Messaging API Integration Guide

SafeBelt utilizes the **LINE Messaging API** (Push Messages & Location Messages) to deliver emergency notifications to caregivers and officer groups.

---

## Step-by-Step LINE Setup

### 1. Create a LINE Official Account
1. Visit [LINE Developers Console](https://developers.line.biz/).
2. Log in with your LINE account and create a Provider (e.g. `SafeBelt Provider`).
3. Create a **Messaging API Channel**.
4. Note your **Channel Secret** and issue a **Channel Access Token (long-lived)**.

### 2. Configure Caregiver Group
1. Add your LINE Official Account as a friend.
2. Create or open the LINE group for Caregivers/Officers.
3. Invite the Official Account to the group.
4. In Channel Settings, ensure **"Allow bot to join group chats"** is enabled.

### 3. Discover `LINE_TARGET_ID` (Group ID) via Webhook
1. Configure your Supabase Edge Function webhook URL in LINE Console:
   `https://<project-ref>.supabase.co/functions/v1/line-webhook`
2. Enable Webhooks in LINE Console.
3. Send any text message in the LINE Caregiver Group.
4. The SafeBelt backend will verify the HMAC SHA-256 signature (`x-line-signature`) and log:
   ```
   [LINE Webhook Verified] Source: group, User: U1234567890, Group/Room: C9876543210
   ```
5. Copy `C9876543210` and set it as `LINE_TARGET_ID` in Supabase Secrets.

---

## Supabase Edge Function Secrets

Set secrets via Supabase CLI or Supabase Dashboard:

```bash
supabase secrets set LINE_CHANNEL_ACCESS_TOKEN="your_long_lived_channel_access_token"
supabase secrets set LINE_CHANNEL_SECRET="your_channel_secret"
supabase secrets set LINE_TARGET_ID="C9876543210"
```
