// Google Drive (API officielle, portée drive.file : Devis23 ne voit que les fichiers qu'il a créés).
// Configuration dans C:\Devis23\config\drive.json : identifiants OAuth (client « Application de bureau »),
// jeton d'actualisation et dossier de destination.
import fs from 'node:fs';
import path from 'node:path';
import dns from 'node:dns';
import tls from 'node:tls';
import { paths } from './config.js';

// Réseau Windows : IPv4 d'abord (IPv6 souvent cassé chez les FAI/box) et certificats du magasin Windows
// en plus de ceux de Node (antivirus / proxy qui inspectent HTTPS → « fetch failed »).
try { dns.setDefaultResultOrder('ipv4first'); } catch { /* */ }
try {
  const t = tls as any;
  if (typeof t.setDefaultCACertificates === 'function' && typeof t.getCACertificates === 'function')
    t.setDefaultCACertificates([...new Set([...t.getCACertificates('default'), ...t.getCACertificates('system')])]);
} catch { /* magasin système indisponible : certificats de Node seulement */ }

const NET_MSG = 'تعذّر الاتصال بـ Google من حاسوب السيرفر: تحقّق من الإنترنت ومن الجدار الناري/مضاد الفيروسات';
// fetch avec délai et 3 essais ; l'erreur garde la vraie cause (ENOTFOUND, ETIMEDOUT, certificat…)
async function gfetch(url: string, init: RequestInit = {}): Promise<Response> {
  let last: any;
  for (let i = 0; i < 3; i++) {
    try { return await fetch(url, { ...init, signal: AbortSignal.timeout(60000) }); }
    catch (e: any) { last = e; await new Promise(r => setTimeout(r, 1500 * (i + 1))); }
  }
  const c = last?.cause || last || {};
  const code = c.code || c.name || '';
  const detail = [code, c.hostname || new URL(url).host, c.message].filter(Boolean).join(' · ');
  console.error('[drive] réseau', url, detail, last);
  throw new Error(`${NET_MSG} (${detail})`);
}
const SCOPE_MSG = 'لم تُمنح صلاحية Google Drive: اضغط «فصل» ثم «ربط حساب Google» وفعّل خانة Google Drive في صفحة Google';

let cached: { token: string; exp: number } | null = null;
const FILE = path.join(paths.config, 'drive.json');
const SCOPE = 'https://www.googleapis.com/auth/drive.file';

export type DriveCfg = { client_id?: string; client_secret?: string; refresh_token?: string; folder_id?: string; account?: string; state?: string };

export function readCfg(): DriveCfg {
  try { return JSON.parse(fs.readFileSync(FILE, 'utf8')); } catch { return {}; }
}
export function writeCfg(c: DriveCfg): void {
  if (c.refresh_token !== readCfg().refresh_token) cached = null; // déconnexion / nouveau compte : oublier l'ancien jeton
  fs.writeFileSync(FILE, JSON.stringify(c, null, 2), { mode: 0o600 });
}
export function status() {
  const c = readCfg();
  return { configured: !!(c.client_id && c.client_secret), connected: !!c.refresh_token, account: c.account || null, folder_id: c.folder_id || null };
}

export function authUrl(redirectUri: string, state: string): string {
  const c = readCfg();
  if (!c.client_id) throw new Error('أدخل أولاً Client ID و Client Secret');
  writeCfg({ ...c, state });
  const q = new URLSearchParams({ client_id: c.client_id, redirect_uri: redirectUri, response_type: 'code', scope: SCOPE + ' openid email',
    access_type: 'offline', prompt: 'consent', include_granted_scopes: 'true', state });
  return 'https://accounts.google.com/o/oauth2/v2/auth?' + q;
}

async function tokenRequest(body: Record<string, string>): Promise<any> {
  const r = await gfetch('https://oauth2.googleapis.com/token', { method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' }, body: new URLSearchParams(body) });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) {
    if (j.error === 'invalid_grant' && body.grant_type === 'refresh_token') throw new Error('انتهى ربط Google: اضغط «فصل» ثم «ربط حساب Google»');
    throw new Error('Google: ' + (j.error_description || j.error || r.status));
  }
  return j;
}

export async function finishAuth(code: string, state: string, redirectUri: string): Promise<void> {
  const c = readCfg();
  if (!c.state || c.state !== state) throw new Error('طلب ربط غير صالح، أعد المحاولة');
  const t = await tokenRequest({ code, client_id: c.client_id!, client_secret: c.client_secret!, redirect_uri: redirectUri, grant_type: 'authorization_code' });
  if (!t.refresh_token) throw new Error('لم يُرسل Google رمز التحديث، أعد الربط');
  // Google laisse décocher la case Drive sur l'écran de consentement → refuser tout de suite
  if (t.scope && !String(t.scope).split(' ').includes(SCOPE)) {
    writeCfg({ client_id: c.client_id, client_secret: c.client_secret });
    cached = null;
    throw new Error(SCOPE_MSG);
  }
  let account: string | undefined;
  try { account = JSON.parse(Buffer.from(String(t.id_token).split('.')[1], 'base64url').toString()).email; } catch { /* */ }
  writeCfg({ ...c, refresh_token: t.refresh_token, account, state: undefined, folder_id: undefined });
  cached = null;
  await ensureFolder();
}

async function accessToken(): Promise<string> {
  if (cached && cached.exp > Date.now() + 60000) return cached.token;
  const c = readCfg();
  if (!c.refresh_token) throw new Error('Google Drive غير مربوط');
  const t = await tokenRequest({ client_id: c.client_id!, client_secret: c.client_secret!, refresh_token: c.refresh_token, grant_type: 'refresh_token' });
  cached = { token: t.access_token, exp: Date.now() + (t.expires_in || 3000) * 1000 };
  return cached.token;
}

async function api(url: string, init: RequestInit = {}): Promise<Response> {
  const go = async () => gfetch(url, { ...init, headers: { ...(init.headers || {}), authorization: 'Bearer ' + await accessToken() } });
  let r = await go();
  // 401 : jeton d'accès révoqué ou périmé → en redemander un une fois
  if (r.status === 401) { cached = null; r = await go(); }
  if (!r.ok) {
    if (r.status === 401) { cached = null; throw new Error('انتهى ربط Google: اضغط «فصل» ثم «ربط حساب Google»'); }
    const t = await r.text().catch(() => '');
    if (r.status === 403 && /insufficient|ACCESS_TOKEN_SCOPE_INSUFFICIENT/i.test(t)) { cached = null; throw new Error(SCOPE_MSG); }
    if (r.status === 403 && /accessNotConfigured|SERVICE_DISABLED|has not been used/i.test(t))
      throw new Error('Google Drive API غير مفعّلة في مشروع Google Cloud: فعّلها من console.cloud.google.com ثم أعد المحاولة');
    throw new Error(`Google Drive ${r.status}: ${t.slice(0, 200)}`);
  }
  return r;
}

export async function ensureFolder(): Promise<string> {
  const c = readCfg();
  if (c.folder_id) return c.folder_id;
  const r = await api('https://www.googleapis.com/drive/v3/files', { method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ name: 'Devis23 - Sauvegardes', mimeType: 'application/vnd.google-apps.folder' }) });
  const j = await r.json();
  writeCfg({ ...readCfg(), folder_id: j.id });
  return j.id;
}

export async function upload(name: string, data: Buffer): Promise<string> {
  const folder = await ensureFolder();
  const boundary = 'cp2' + Date.now();
  const meta = JSON.stringify({ name, parents: [folder], mimeType: 'application/octet-stream' });
  const body = Buffer.concat([
    Buffer.from(`--${boundary}\r\ncontent-type: application/json; charset=UTF-8\r\n\r\n${meta}\r\n--${boundary}\r\ncontent-type: application/octet-stream\r\n\r\n`),
    data, Buffer.from(`\r\n--${boundary}--`)]);
  const r = await api('https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id', {
    method: 'POST', headers: { 'content-type': `multipart/related; boundary=${boundary}` }, body });
  return (await r.json()).id;
}

export async function list(): Promise<{ id: string; name: string; size: number; createdTime: string }[]> {
  const folder = await ensureFolder();
  const out: any[] = []; let page = '';
  do {
    const q = new URLSearchParams({ q: `'${folder}' in parents and trashed = false`, fields: 'nextPageToken, files(id,name,size,createdTime)', pageSize: '1000', orderBy: 'createdTime desc' });
    if (page) q.set('pageToken', page);
    const j = await (await api('https://www.googleapis.com/drive/v3/files?' + q)).json();
    out.push(...j.files.map((f: any) => ({ ...f, size: Number(f.size) })));
    page = j.nextPageToken || '';
  } while (page);
  return out;
}

export async function download(id: string): Promise<Buffer> {
  return Buffer.from(await (await api(`https://www.googleapis.com/drive/v3/files/${encodeURIComponent(id)}?alt=media`)).arrayBuffer());
}

export async function remove(id: string): Promise<void> {
  await api(`https://www.googleapis.com/drive/v3/files/${encodeURIComponent(id)}`, { method: 'DELETE' }).catch(() => undefined);
}
