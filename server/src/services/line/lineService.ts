import { config } from '../../config';

export interface LineSendResult {
  success: boolean;
  statusCode: number;
  error?: string;
}

export interface EmergencyDataForLine {
  deviceId: string;
  eventId: string;
  eventType: 'FALL' | 'SOS';
  batteryPercentage: number;
  receivedAt: string;
  location?: {
    available: boolean;
    latitude?: number;
    longitude?: number;
    accuracyMeters?: number;
    source?: string;
  };
}

export class LineService {
  private static sanitizeLog(message: string): string {
    if (!message) return message;
    let sanitized = message;
    if (config.lineChannelAccessToken) {
      sanitized = sanitized.replace(new RegExp(config.lineChannelAccessToken, 'g'), '[REDACTED_ACCESS_TOKEN]');
    }
    if (config.lineChannelSecret) {
      sanitized = sanitized.replace(new RegExp(config.lineChannelSecret, 'g'), '[REDACTED_SECRET]');
    }
    return sanitized;
  }

  public static buildEmergencyTextMessage(data: EmergencyDataForLine): string {
    const isFall = data.eventType === 'FALL';
    const header = isFall ? '🚨 SafeBelt Emergency\n\nFall detected' : '🆘 SafeBelt Emergency\n\nManual SOS activated';
    const formattedTime = new Date(data.receivedAt).toLocaleString('en-US', {
      hour: '2-digit',
      minute: '2-digit',
      hour12: true,
    });

    let body = `Device: ${data.deviceId}\nBattery: ${data.batteryPercentage}%\nTime: ${formattedTime}`;

    if (data.location && data.location.available && data.location.latitude != null && data.location.longitude != null) {
      const accuracyStr = data.location.accuracyMeters != null ? `±${Math.round(data.location.accuracyMeters)} m` : 'N/A';
      body += `\n\nLocation accuracy: ${accuracyStr}`;
    } else {
      body += `\n\n⚠️ Location unavailable`;
    }

    return `${header}\n\n${body}`;
  }

  public static async sendEmergency(data: EmergencyDataForLine): Promise<LineSendResult> {
    const targetId = config.lineTargetId;
    const token = config.lineChannelAccessToken;

    if (!targetId || !token || token.startsWith('test_') || config.env === 'test') {
      console.log(`[LINE Service] Test mode or dummy token detected. Mocking successful push message for event ${data.eventId}.`);
      return { success: true, statusCode: 200 };
    }

    const textContent = this.buildEmergencyTextMessage(data);
    const messages: any[] = [
      {
        type: 'text',
        text: textContent,
      },
    ];

    if (
      data.location &&
      data.location.available &&
      data.location.latitude != null &&
      data.location.longitude != null
    ) {
      messages.push({
        type: 'location',
        title: data.eventType === 'FALL' ? 'Fall Emergency Location' : 'SOS Emergency Location',
        address: 'Current emergency location',
        latitude: data.location.latitude,
        longitude: data.location.longitude,
      });
    }

    try {
      const response = await fetch('https://api.line.me/v2/bot/message/push', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({
          to: targetId,
          messages,
        }),
      });

      if (response.ok) {
        console.log(`[LINE] Emergency message ${data.eventId} pushed successfully to ${targetId}`);
        return { success: true, statusCode: response.status };
      } else {
        const errText = await response.text();
        const sanitizedErr = this.sanitizeLog(errText);
        console.error(`[LINE] Push message failed with status ${response.status}: ${sanitizedErr}`);
        return { success: false, statusCode: response.status, error: sanitizedErr };
      }
    } catch (err: any) {
      const sanitizedErr = this.sanitizeLog(err.message || 'Unknown network error');
      console.error(`[LINE] Network error while sending push message: ${sanitizedErr}`);
      return { success: false, statusCode: 500, error: sanitizedErr };
    }
  }
}
