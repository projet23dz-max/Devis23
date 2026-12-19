import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import express, { type NextFunction, type Request, type Response } from 'express';
import { config } from './config.js';
import { AppError, call, PUBLIC_FUNCTIONS } from './db.js';
import { requireAuth, sign } from './auth.js';
import * as backup from './backup.js';
import * as drive from './drive.js';
import * as updates from './updates.js';
import { fileName, renderQuote, sampleQuote } from './document.js';
import { htmlToPdf } from './pdf.js';

type H = (req: Request, res: Response) => Promise<unknown>;
const wrap = (h: H) => (req: Request, res: Response, next: NextFunction) => { h(req, res).catch(next); };
const ctx = (req: Request) => req.session!;
// droits des routes du serveur : vérifiés par la base (permissions détaillées)
const PERM: Record<string, string> = { 'admin.backup': 'backup', 'admin.restore': 'admin', 'admin.updates': 'admin', 'admin.settings': 'settings.edit' };
const needPerm = (req: Request, key: string) => call('check_perm', { key: PERM[key] || key }, ctx(req));
const num = (v: unknown) => { const n = Number(v); if (!Number.isInteger(n) || n <= 0) throw new AppError(404, 'Introuvable'); return n; };

async function loadDoc(req: Request, issue: boolean) {
  const id = num(req.params.id);
  const n = req.query.n ? num(req.query.n) : undefined;
  await needPerm(req, 'see.amounts');
  if (issue && !n) await call('quote_issue', { id }, ctx(req));
  const q: any = await call('quote_get', { id, n }, ctx(req));
  // réglages, logo et mise en page de l'entreprise du document (pas forcément l'entreprise de travail)
  const s: any = await call('settings_get', { company_id: q.company_id }, ctx(req));
  const logo: any = s.has_logo ? await call('logo_get', { company_id: q.company_id }, ctx(req)) : null;
  const lay: any = await call('layout_get', { company_id: q.company_id, doc_type: q.doc_type }, ctx(req));
  return { q, html: renderQuote(q, s, logo, lay.layout) };
}

export function createApp() {
  const app = express();
  app.disable('x-powered-by');
  app.set('trust proxy', false);
  app.use((_req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('Referrer-Policy', 'no-referrer');
    res.setHeader('Content-Security-Policy', "default-src 'self'; img-src 'self' data: blob:; font-src 'self' data:; style-src 'self' 'unsafe-inline'; script-src 'self'; connect-src 'self'; frame-src 'self' blob:; object-src 'none'; base-uri 'none'; form-action 'self'");
    next();
  });
  app.use(express.json({ limit: '1mb' }));

  app.get('/api/health', (_req, res) => { res.json({ app: 'Devis23', ok: true, version: config.version, time: new Date().toISOString() }); });

  // ------------------------------------------------------------ session
  app.post('/api/login', wrap(async (req, res) => {
    const r: any = await call('login', { username: req.body?.username, password: req.body?.password, ip: req.socket.remoteAddress, device: String(req.headers['x-device'] || req.headers['user-agent'] || '').slice(0, 120) }, null);
    if (r.error) throw new AppError(401, r.error);
    res.json({ token: sign({ uid: r.id, tv: r.tv }, r.session_minutes || 720), must_change_pw: r.must_change_pw });
  }));
  app.post('/api/change-password', requireAuth, wrap(async (req, res) => {
    const r: any = await call('change_password', req.body, ctx(req));
    res.json({ token: sign({ uid: req.session!.uid, tv: r.tv }, 720) });
  }));

  // ------------------------------------------------------------ appels métier (règles et permissions : dans PostgreSQL)
  app.post('/api/rpc/:fn', requireAuth, wrap(async (req, res) => {
    const fn = String(req.params.fn);
    if (!PUBLIC_FUNCTIONS.has(fn)) throw new AppError(404, 'غير موجود');
    res.json(await call(fn, req.body ?? {}, ctx(req)));
  }));

  // ------------------------------------------------------------ logo de l'entreprise (vérifié par son contenu, pas par son nom)
  app.get('/api/logo', requireAuth, wrap(async (req, res) => {
    const l: any = await call('logo_get', { company_id: req.query.company_id ? num(req.query.company_id) : undefined }, ctx(req));
    if (!l) { res.status(404).end(); return; }
    res.setHeader('Cache-Control', 'private, max-age=60');
    res.type(l.mime).send(Buffer.from(l.data, 'base64'));
  }));
  app.put('/api/logo', requireAuth, express.raw({ type: () => true, limit: '1100kb' }), wrap(async (req, res) => {
    const b = req.body as Buffer;
    if (!Buffer.isBuffer(b) || !b.length) throw new AppError(422, 'Fichier vide');
    if (b.length > 1048576) throw new AppError(422, 'Logo : 1 Mo maximum');
    const png = b.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]));
    const jpg = b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff;
    if (!png && !jpg) throw new AppError(422, 'Le logo doit être une image PNG ou JPEG');
    res.json(await call('logo_set', { data: b.toString('base64'), company_id: req.query.company_id ? num(req.query.company_id) : undefined }, ctx(req)));
  }));

  // ------------------------------------------------------------ mise en page : aperçu en direct (document d'exemple, non enregistré)
  app.post('/api/layout/preview', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'settings.edit');
    const type = ['devis', 'proforma', 'facture'].includes(req.body?.doc_type) ? req.body.doc_type : 'devis';
    const s: any = await call('settings_get', {}, ctx(req));
    const logo: any = s.has_logo ? await call('logo_get', { company_id: s.company_id }, ctx(req)) : null;
    const layout = req.body?.layout && typeof req.body.layout === 'object' ? req.body.layout : (await call<any>('layout_get', { doc_type: type }, ctx(req))).layout;
    res.setHeader('Cache-Control', 'no-store');
    res.type('html').send(renderQuote(sampleQuote(type, s), s, logo, layout).replace('%%MODE%%', 'screen'));
  }));

  // ------------------------------------------------------------ document du devis : aperçu HTML et PDF
  app.get('/api/quotes/:id/html', requireAuth, wrap(async (req, res) => {
    const { html } = await loadDoc(req, false);
    res.setHeader('Cache-Control', 'no-store');
    res.type('html').send(html.replace('%%MODE%%', 'screen'));
  }));
  // Télécharger le PDF = émettre le devis (numéro attribué à la première fois, statut « Envoyé ») ; ?n= : ancienne version telle quelle
  app.post('/api/quotes/:id/pdf', requireAuth, wrap(async (req, res) => {
    const { q, html } = await loadDoc(req, true);
    const pdf = await htmlToPdf(html.replace('%%MODE%%', 'print'));
    await call('log_event', { action: 'pdf', ref: q.number, detail: { n: q.version.n } }, ctx(req));
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('X-Quote-Number', encodeURIComponent(q.number || ''));
    res.setHeader('Content-Disposition', `attachment; filename="${fileName(q)}"`);
    res.type('application/pdf').send(pdf);
  }));

  // ------------------------------------------------------------ sauvegardes
  app.get('/api/backup/status', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.backup');
    res.json({ drive: drive.status(), list: await call('backups_list', { limit: 200 }, ctx(req)) });
  }));
  app.post('/api/backup/now', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.backup');
    res.json(await backup.createBackup('manual', ctx(req)));
  }));
  app.get('/api/backup/recovery-code', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.restore');
    await call('log_event', { action: 'عرض رمز الاسترجاع', ref: null }, ctx(req));
    res.json({ code: backup.recoveryCode() });
  }));
  app.get('/api/backup/file/:name', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.backup');
    const name = path.basename(String(req.params.name));
    if (!/^[\w.-]+\.dv23b$/.test(name)) throw new AppError(404, 'غير موجود');
    res.download(path.join(config.dataDir, 'backups', name), name);
  }));
  app.get('/api/backup/restorable', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.restore');
    res.json(await backup.listRestorable());
  }));
  app.post('/api/backup/restore', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.restore');
    if (req.body?.confirm !== 'RESTORE') throw new AppError(422, 'اكتب RESTORE للتأكيد');
    res.json(await backup.restore({ name: req.body.name, drive_id: req.body.drive_id, code: req.body.code }, ctx(req)));
  }));
  app.post('/api/backup/restore-file', requireAuth, express.raw({ type: 'application/octet-stream', limit: '2gb' }), wrap(async (req, res) => {
    await needPerm(req, 'admin.restore');
    if (req.query.confirm !== 'RESTORE') throw new AppError(422, 'اكتب RESTORE للتأكيد');
    res.json(await backup.restore({ data: req.body as Buffer, code: String(req.query.code || '') || undefined, name: 'upload' }, ctx(req)));
  }));

  // Google Drive : connexion OAuth (à faire depuis le poste serveur : adresse de retour 127.0.0.1)
  app.put('/api/drive/config', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.backup');
    const id = String(req.body?.client_id || '').trim(); const secret = String(req.body?.client_secret || '').trim();
    if (!/\.apps\.googleusercontent\.com$/.test(id) || secret.length < 10) throw new AppError(422, 'Client ID أو Client Secret غير صحيح');
    drive.writeCfg({ client_id: id, client_secret: secret });
    await call('log_event', { action: 'ضبط Google Drive', ref: id.slice(0, 12) }, ctx(req));
    res.json(drive.status());
  }));
  app.post('/api/drive/disconnect', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.backup');
    const c = drive.readCfg(); drive.writeCfg({ client_id: c.client_id, client_secret: c.client_secret });
    await call('log_event', { action: 'فصل Google Drive', ref: null }, ctx(req));
    res.json(drive.status());
  }));
  const redirectUri = () => `http://127.0.0.1:${config.port}/api/drive/callback`;
  app.get('/api/drive/auth-url', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.backup');
    res.json({ url: drive.authUrl(redirectUri(), crypto.randomBytes(16).toString('hex')), redirect_uri: redirectUri() });
  }));
  app.get('/api/drive/callback', wrap(async (req, res) => {
    const page = (ok: boolean, msg: string) => res.type('html').send(`<!doctype html><meta charset="utf-8"><body dir="rtl" style="font-family:Segoe UI,Tahoma;padding:40px;background:#edf2fa"><h2 style="color:${ok ? '#11834f' : '#c23a2b'}">${ok ? 'تمّ ربط Google Drive' : 'تعذّر الربط'}</h2><p>${msg.replace(/[<>&]/g, '')}</p><p>يمكنك إغلاق هذه الصفحة والعودة إلى Devis23.</p></body>`);
    try {
      await drive.finishAuth(String(req.query.code || ''), String(req.query.state || ''), redirectUri());
      await call('log_event', { action: 'ربط Google Drive', ref: drive.status().account }, 'system');
      page(true, 'الحساب: ' + (drive.status().account || ''));
    } catch (e) { page(false, (e as Error).message); }
  }));

  // ------------------------------------------------------------ mises à jour
  app.get('/api/updates/status', requireAuth, wrap(async (req, res) => { await needPerm(req, 'admin.updates'); res.json(updates.publicState()); }));
  app.post('/api/updates/check', requireAuth, wrap(async (req, res) => { await needPerm(req, 'admin.updates'); res.json(await updates.check()); }));
  app.put('/api/updates/config', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.updates');
    const c = updates.readCfg();
    if (typeof req.body?.repo === 'string') { if (req.body.repo && !/^[\w.-]+\/[\w.-]+$/.test(req.body.repo)) throw new AppError(422, 'الصيغة: صاحب/مستودع'); c.repo = req.body.repo || undefined; }
    if (typeof req.body?.token === 'string') c.token = req.body.token.trim() || undefined;
    if (typeof req.body?.auto === 'boolean') c.auto = req.body.auto;
    updates.writeCfg(c);
    await call('log_event', { action: 'ضبط التحديثات', ref: c.repo || null, detail: { auto: c.auto } }, ctx(req));
    res.json(await updates.check());
  }));
  app.post('/api/updates/install', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.updates');
    // mises à jour automatiques (décision du propriétaire) ; DEVIS_INAPP_UPDATE=0 pour les désactiver
    if (process.env.DEVIS_INAPP_UPDATE === '0') throw new AppError(409, 'Mise à jour manuelle sur ce serveur');
    await updates.install(ctx(req));
    res.status(202).json(updates.publicState());
  }));
  app.get('/api/updates/client', (_req, res) => {
    const i = updates.clientInfo();
    if (!i) { res.status(404).json({ error: 'none' }); return; }
    res.json({ ...i, url: '/api/updates/client/file/' + encodeURIComponent(i.file) });
  });
  app.get('/api/updates/client/file/:name', (req, res) => {
    const i = updates.clientInfo();
    if (!i || i.file !== req.params.name) { res.status(404).end(); return; }
    res.download(updates.clientFile(i.file));
  });

  // ------------------------------------------------------------ informations serveur (adresses à donner aux postes)
  app.get('/api/server-info', requireAuth, wrap(async (req, res) => {
    await needPerm(req, 'admin.settings');
    const addrs = Object.values(os.networkInterfaces()).flat().filter((a) => a && a.family === 'IPv4' && !a.internal).map((a) => `http://${a!.address}:${config.port}`);
    res.json({ version: config.version, hostname: os.hostname(), addresses: addrs, data_dir: config.dataDir, platform: process.platform });
  }));

  // ------------------------------------------------------------ interface
  app.use(express.static(config.clientDir, { index: 'index.html', maxAge: 0, etag: true }));
  app.get(/^\/(?!api\/).*/, (_req, res) => {
    const f = path.join(config.clientDir, 'index.html');
    if (fs.existsSync(f)) res.sendFile(f); else res.status(404).send('Interface absente');
  });
  app.use('/api', (_req, _res, next) => next(new AppError(404, 'غير موجود')));

  // ------------------------------------------------------------ erreurs
  app.use((err: unknown, _req: Request, res: Response, _next: NextFunction) => {
    if (err instanceof AppError) { res.status(err.status).json({ error: err.message, code: err.code }); return; }
    const e = err as { type?: string; status?: number; message?: string };
    if (e.type === 'entity.parse.failed') { res.status(400).json({ error: 'طلب غير صالح' }); return; }
    if (e.type === 'entity.too.large') { res.status(413).json({ error: 'الملف كبير جداً' }); return; }
    console.error('[api]', err);
    res.status(500).json({ error: 'خطأ داخلي في السيرفر' });
  });
  return app;
}
