// Jetons de session signés (HMAC-SHA256). La base revérifie à chaque appel que le compte est actif
// et que la version du jeton est la bonne (changement de mot de passe, compte désactivé → jeton refusé).
import crypto from 'node:crypto';
import type { NextFunction, Request, Response } from 'express';
import { config } from './config.js';
import { AppError } from './db.js';

const b64 = (b: Buffer | string) => Buffer.from(b).toString('base64url');

export function sign(payload: { uid: number; tv: number }, minutes: number): string {
  const body = b64(JSON.stringify({ ...payload, exp: Math.floor(Date.now() / 1000) + minutes * 60 }));
  const mac = crypto.createHmac('sha256', config.jwtSecret).update(body).digest();
  return body + '.' + b64(mac);
}

export function verify(token: string): { uid: number; tv: number } | null {
  const [body, mac] = token.split('.');
  if (!body || !mac) return null;
  const want = crypto.createHmac('sha256', config.jwtSecret).update(body).digest();
  const got = Buffer.from(mac, 'base64url');
  if (got.length !== want.length || !crypto.timingSafeEqual(got, want)) return null;
  try {
    const p = JSON.parse(Buffer.from(body, 'base64url').toString('utf8'));
    if (typeof p.uid !== 'number' || typeof p.tv !== 'number' || p.exp < Date.now() / 1000) return null;
    return { uid: p.uid, tv: p.tv };
  } catch { return null; }
}

declare global {
  // eslint-disable-next-line @typescript-eslint/no-namespace
  namespace Express { interface Request { session?: { uid: number; tv: number; cid?: number } } }
}

export function requireAuth(req: Request, _res: Response, next: NextFunction): void {
  const h = req.headers.authorization || '';
  const tok = h.startsWith('Bearer ') ? h.slice(7) : (typeof req.query.token === 'string' ? req.query.token : '');
  const s = tok ? verify(tok) : null;
  if (!s) return next(new AppError(401, 'يجب تسجيل الدخول'));
  // entreprise de travail (en-tête X-Company ou ?company=) : la base vérifie que l'utilisateur y a accès
  const co = Number(req.headers['x-company'] || req.query.company || 0);
  req.session = Number.isInteger(co) && co > 0 ? { ...s, cid: co } : s;
  next();
}
