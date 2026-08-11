import dotenv from 'dotenv';

dotenv.config();

export const config = {
  port: parseInt(process.env.PORT || '3000', 10),
  host: process.env.HOST || '0.0.0.0',
  apiAuthToken: process.env.API_AUTH_TOKEN || 'safebelt-secret-token-change-in-production',
  lineChannelAccessToken: process.env.LINE_CHANNEL_ACCESS_TOKEN || '',
  lineChannelSecret: process.env.LINE_CHANNEL_SECRET || '',
  lineTargetId: process.env.LINE_TARGET_ID || '',
  databasePath: process.env.DATABASE_PATH || process.env.DATABASE_URL || './data/safebelt.db',
  env: process.env.APP_ENV || 'development',
};
