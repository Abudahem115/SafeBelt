import { Request, Response, NextFunction } from 'express';
import { config } from '../config';

export function authMiddleware(req: Request, res: Response, next: NextFunction): void {
  const authHeader = req.headers.authorization;

  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    res.status(401).json({ ok: false, error: 'Unauthorized: Missing or invalid Authorization header format' });
    return;
  }

  const token = authHeader.substring(7).trim();

  if (token !== config.apiAuthToken) {
    res.status(403).json({ ok: false, error: 'Forbidden: Invalid API bearer token' });
    return;
  }

  next();
}
