// Sauvegardes : export logique des tables dv.* (JSON compressé, instantané cohérent) → chiffrement AES-256-GCM → copie locale + Google Drive.
// Aucun outil externe (pg_dump) : la restauration recrée le schéma de la version installée puis recharge les données.
// Restauration à tout moment : depuis une copie locale, depuis Drive ou depuis un fichier, avec sauvegarde préalable.
// Clé : C:\Devis23\config\backup.key (32 octets aléatoires). Le « code de récupération » (la clé en texte)
// doit être gardé par l'administrateur : sans lui, une sauvegarde ne peut pas être ouverte sur un autre serveur.
import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import zlib from 'node:zlib';
import pg from 'pg';
import { config, paths } from './config.js';
import { call, AppError } from './db.js';
import * as drive from './drive.js';

const KEY_FILE = path.join(paths.config, 'backup.key');
const MAGIC = Buffer.from('DV23');
type Kind = 'auto' | 'manual' | 'pre-restore' | 'pre-update';

export function recoveryCode(): string {
  if (!fs.existsSync(KEY_FILE)) fs.writeFileSync(KEY_FILE, crypto.randomBytes(32).toString('hex'), { mode: 0o600 });
  // affichage : 8 groupes de 8 caractères (les tirets et espaces sont ignorés à la saisie)
  return (fs.readFileSync(KEY_FILE, 'utf8').trim().match(/.{1,8}/g) || []).join('-').toUpperCase();
}
function keyFrom(code: string): Buffer {
  const hex = code.replace(/[\s-]/g, '').toLowerCase();
  const k = Buffer.from(/^[0-9a-f]{64}$/.test(hex) ? hex : '', 'hex');
  if (k.length !== 32) throw new AppError(422, 'رمز الاسترجاع غير صحيح');
  return k;
}

export function encrypt(plain: Buffer, code = recoveryCode()): Buffer {
  const iv = crypto.randomBytes(12);
  const c = crypto.createCipheriv('aes-256-gcm', keyFrom(code), iv);
  const enc = Buffer.concat([c.update(plain), c.final()]);
  return Buffer.concat([MAGIC, Buffer.from([1]), iv, c.getAuthTag(), enc]);
}
export function decrypt(file: Buffer, code = recoveryCode()): Buffer {
  if (file.length < 33 || !file.subarray(0, 4).equals(MAGIC) || file[4] !== 1) throw new AppError(422, 'الملف ليس نسخة احتياطية لـ Devis23');
  const d = crypto.createDecipheriv('aes-256-gcm', keyFrom(code), file.subarray(5, 17));
  d.setAuthTag(file.subarray(17, 33));
  try { return Buffer.concat([d.update(file.subarray(33)), d.final()]); }
  catch { throw new AppError(422, 'تعذّر فتح النسخة: رمز الاسترجاع غير مطابق أو الملف تالف'); }
}

// Ordre de chargement (dépendances des clés étrangères)
export const TABLES = ['users', 'settings', 'logo', 'clients', 'categories', 'products', 'packs', 'pack_items', 'quotes',
  'quote_versions', 'quote_options', 'quote_lines', 'counters', 'audit_log', 'backups'];

async function dumpJson(url: string): Promise<Buffer> {
  const c = new pg.Client({ connectionString: url });
  await c.connect();
  try {
    await c.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
    const out: any = { format: 'devis23-backup', app_version: config.version, created_at: new Date().toISOString(), tables: {}, sequences: {} };
    for (const t of TABLES) out.tables[t] = (await c.query(`SELECT coalesce(json_agg(t), '[]') AS r FROM dv.${t} t`)).rows[0].r;
    for (const r of (await c.query(`SELECT sequencename AS n, last_value AS v FROM pg_sequences WHERE schemaname = 'dv'`)).rows) out.sequences[r.n] = r.v;
    await c.query('COMMIT');
    return zlib.gzipSync(Buffer.from(JSON.stringify(out)), { level: 6 });
  } finally { await c.end(); }
}
function parseDump(buf: Buffer): any {
  let j: any;
  try { j = JSON.parse(zlib.gunzipSync(buf).toString('utf8')); } catch { throw new AppError(422, 'محتوى النسخة غير صالح'); }
  if (j.format !== 'devis23-backup' || !j.tables) throw new AppError(422, 'الملف ليس نسخة Devis23');
  return j;
}

// Applique les scripts SQL (schéma, référentiel, règles) : utilisé par l'installation et après une restauration
export async function applySql(c: pg.Client): Promise<void> {
  const files = (await fsp.readdir(config.sqlDir)).filter((f) => /^\d\d_.*\.sql$/.test(f)).sort();
  for (const f of files) await c.query(await fsp.readFile(path.join(config.sqlDir, f), 'utf8'));
}

async function loadJson(url: string, d: any): Promise<void> {
  const c = new pg.Client({ connectionString: url });
  await c.connect();
  try {
    await c.query('BEGIN');
    await c.query('SET LOCAL session_replication_role = replica');   // contraintes et déclencheurs suspendus pendant le chargement
    await c.query(`TRUNCATE ${TABLES.map((t) => 'dv.' + t).join(', ')} RESTART IDENTITY CASCADE`);
    for (const t of TABLES) {
      const rows = d.tables[t]; if (!rows || !rows.length) continue;
      const cols = (await c.query(`SELECT column_name FROM information_schema.columns WHERE table_schema = 'dv' AND table_name = $1 AND is_generated = 'NEVER' ORDER BY ordinal_position`, [t])).rows.map((r) => '"' + r.column_name + '"');
      await c.query(`INSERT INTO dv.${t} (${cols.join(',')}) SELECT ${cols.join(',')} FROM jsonb_populate_recordset(NULL::dv.${t}, $1::jsonb)`, [JSON.stringify(rows)]);
    }
    for (const [n, v] of Object.entries(d.sequences || {})) if (v !== null) await c.query(`SELECT setval('dv.' || quote_ident($1), $2::bigint)`, [n, v]);
    await c.query('COMMIT');
    await applySql(c);   // référentiel et règles de la version installée (rejouables)
  } catch (e) {
    await c.query('ROLLBACK').catch(() => undefined);
    throw new AppError(500, 'فشل الاسترجاع، لم يتغيّر شيء: ' + (e as Error).message);
  } finally { await c.end(); }
}

const stamp = (d = new Date()) => d.toISOString().replace(/[-:]/g, '').replace('T', '-').slice(0, 15);
let busy: Promise<unknown> | null = null;

export async function createBackup(kind: Kind, uid: { uid: number; tv: number } | null): Promise<any> {
  if (busy) await busy.catch(() => undefined);
  const job = (async () => {
    if (!config.backupDatabaseUrl) throw new AppError(500, 'BACKUP_DATABASE_URL غير مضبوط');
    const dump = await dumpJson(config.backupDatabaseUrl);
    const enc = encrypt(dump);
    const name = `devis23-${stamp()}-${kind}.dv23b`;
    await fsp.writeFile(path.join(paths.backups, name), enc);
    const sha256 = crypto.createHash('sha256').update(enc).digest('hex');
    let driveId: string | null = null; let driveError: string | null = null;
    if (drive.status().connected) {
      try { driveId = await drive.upload(name, enc); } catch (e) { driveError = (e as Error).message.slice(0, 300); }
    } else driveError = 'Google Drive غير مربوط';
    const rec = { kind, file_name: name, size: enc.length, sha256, local_ok: true, drive_file_id: driveId, drive_error: driveError };
    await call('backup_register', rec, uid ?? 'system');
    // 2.0.25 : alerte « sauvegarde réussie » (désactivée par défaut) ; envoi vers Drive échoué alors que Drive est relié = échec
    if (driveId || !drive.status().connected) await systemNotify('backup_ok', { file: name, kind, drive: !!driveId });
    else await systemNotify('backup_fail', { file: name, kind, error: driveError, partial: true }, 'backup_fail:drive:' + stamp().slice(0, 11));
    return rec;
  })();
  busy = job;
  try { return await job; } finally { busy = null; }
}

// Conservation : tout sur 48 h, puis 1 par jour (30 j), 1 par semaine (12), 1 par mois (12). Jamais les sauvegardes « pré-restauration / pré-mise à jour » de moins de 30 jours.
export async function prune(): Promise<number> {
  const all: any[] = await call('backups_list', { limit: 5000 }, 'system');
  const now = Date.now(); const keep = new Set<number>(); const seen = new Set<string>();
  for (const b of all) {              // du plus récent au plus ancien
    const t = new Date(b.at).getTime(); const age = (now - t) / 3600000; const d = new Date(b.at);
    if (age <= 48 || (b.kind !== 'auto' && b.kind !== 'manual' && age <= 24 * 30)) { keep.add(b.id); continue; }
    const day = d.toISOString().slice(0, 10);
    const week = `${d.getUTCFullYear()}-w${Math.floor((t / 86400000 + 3) / 7)}`;
    const month = d.toISOString().slice(0, 7);
    for (const [bucket, limitH] of [[`d${day}`, 24 * 30], [week, 24 * 7 * 12], [`m${month}`, 24 * 366]] as [string, number][]) {
      if (age <= limitH && !seen.has(bucket)) { seen.add(bucket); keep.add(b.id); }
    }
  }
  const drop = all.filter((b) => !keep.has(b.id));
  for (const b of drop) {
    await fsp.rm(path.join(paths.backups, b.file_name), { force: true });
    if (b.drive_file_id) await drive.remove(b.drive_file_id);
  }
  if (drop.length) await call('backup_forget', { ids: drop.map((b) => b.id) }, 'system');
  return drop.length;
}

// Liste pour la restauration : copies locales + copies Drive (y compris celles d'un autre serveur)
export async function listRestorable(): Promise<any[]> {
  const local = (await fsp.readdir(paths.backups)).filter((f) => f.endsWith('.dv23b'));
  const map = new Map<string, any>();
  for (const f of local) {
    const st = await fsp.stat(path.join(paths.backups, f));
    map.set(f, { name: f, size: st.size, at: st.mtime, local: true, drive_id: null });
  }
  if (drive.status().connected) {
    try {
      for (const f of await drive.list()) {
        const e = map.get(f.name);
        if (e) e.drive_id = f.id; else map.set(f.name, { name: f.name, size: f.size, at: f.createdTime, local: false, drive_id: f.id });
      }
    } catch (e) { map.set('__error', { error: (e as Error).message }); }
  }
  return [...map.values()].sort((a, b) => String(b.at).localeCompare(String(a.at)));
}

export async function restore(source: { name?: string; drive_id?: string; data?: Buffer; code?: string }, who: { uid: number; tv: number }): Promise<any> {
  if (!config.superDatabaseUrl) throw new AppError(500, 'SUPER_DATABASE_URL غير مضبوط على هذا السيرفر');
  let enc: Buffer;
  if (source.data) enc = source.data;
  else if (source.name && /^[\w.-]+\.dv23b$/.test(source.name) && fs.existsSync(path.join(paths.backups, source.name))) enc = await fsp.readFile(path.join(paths.backups, source.name));
  else if (source.drive_id) enc = await drive.download(source.drive_id);
  else throw new AppError(404, 'النسخة غير موجودة');
  const data = parseDump(decrypt(enc, source.code || recoveryCode()));
  const before = await createBackup('pre-restore', who);                // filet de sécurité
  await loadJson(config.superDatabaseUrl, data);
  await syncRegistry();
  await call('log_event', { action: 'استرجاع نسخة احتياطية', ref: source.name || source.drive_id || 'ملف', detail: { safety_backup: before.file_name, backup_date: data.created_at } }, 'system');
  return { ok: true, safety_backup: before.file_name, backup_date: data.created_at };
}

// Après une restauration, le registre revient à l'état de la sauvegarde : on réinscrit les fichiers locaux manquants
export async function syncRegistry(): Promise<void> {
  const known = new Set((await call<any[]>('backups_list', { limit: 5000 }, 'system')).map((b) => b.file_name));
  for (const f of (await fsp.readdir(paths.backups)).filter((x) => x.endsWith('.dv23b')).sort()) {
    if (known.has(f)) continue;
    const kind = (/-(auto|manual|pre-restore|pre-update)\.dv23b$/.exec(f) || [])[1] || 'manual';
    const buf = await fsp.readFile(path.join(paths.backups, f)); const st = await fsp.stat(path.join(paths.backups, f));
    await call('backup_register', { kind, at: st.mtime.toISOString(), file_name: f, size: buf.length, sha256: crypto.createHash('sha256').update(buf).digest('hex'), local_ok: true, drive_error: null }, 'system');
  }
}

// Planificateur : toutes les N minutes (paramètre « backup_every_min »), suppression des anciennes ensuite
let lastRun = 0;
export function startScheduler(): void {
  recoveryCode();
  setInterval(async () => {
    try {
      const me: any = await call('backups_list', { limit: 1 }, 'system');
      const every = Number((await settingSystem('backup_every_min')) || 15);
      const last = me[0] ? new Date(me[0].at).getTime() : 0;
      if (Date.now() - Math.max(last, lastRun) < every * 60000) return;
      lastRun = Date.now();
      await createBackup('auto', null);
      await prune();
    } catch (e) {
      console.error('[backup]', (e as Error).message);
      await systemNotify('backup_fail', { error: (e as Error).message.slice(0, 300) }, 'backup_fail:' + stamp().slice(0, 11));   // une alerte par heure au plus
    }
  }, 60000).unref();
}

export async function systemNotify(event: string, params: Record<string, unknown>, _once?: string): Promise<void> {
  if (event !== 'backup_ok') console.error('[backup]', event, JSON.stringify(params));
}

// Sauvegarde automatique toutes les heures (paramètre facultatif BACKUP_EVERY_MIN)
async function settingSystem(_key: string): Promise<unknown> {
  return Number(process.env.BACKUP_EVERY_MIN || 60);
}
