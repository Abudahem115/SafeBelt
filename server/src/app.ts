import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import rateLimit from 'express-rate-limit';
import { authMiddleware } from './middleware/authMiddleware';
import { handleEmergency } from './controllers/emergencyController';
import { handleLineWebhook } from './controllers/lineWebhookController';

export const app = express();

app.use(helmet());
app.use(cors());

// Limit JSON request body size to 100kb
app.use(
  express.json({
    limit: '100kb',
    verify: (req, res, buf) => {
      (req as any).rawBody = buf;
    },
  })
);

// Rate limiter for emergency endpoint (30 requests per minute per IP)
const emergencyLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 30,
  standardHeaders: true,
  legacyHeaders: false,
  message: { ok: false, error: 'Too many emergency requests, please try again later.' },
});

// Production Health Check (No secrets, env vars, or database paths)
app.get('/health', (req, res) => {
  res.status(200).json({
    ok: true,
    service: 'SafeBelt Backend',
  });
});

app.post('/api/v1/emergency', emergencyLimiter, authMiddleware, handleEmergency);
app.post('/api/v1/line/webhook', handleLineWebhook);
