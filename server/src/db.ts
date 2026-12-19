// Devis23 — accès PostgreSQL : le serveur n'appelle que les fonctions du schéma api (droits SQL du rôle devis_app).
// L'utilisateur est posé dans la transaction (devis.uid / devis.tv) et revérifié par la base.
import pg from 'pg';
import { config } from './config.js';

export const pool = new pg.Pool({ connectionString: config.databaseUrl, max: 15, idleTimeoutMillis: 30000 });
pool.on('error', (e) => console.error('[db]', e.message));

export class AppError extends Error {
  constructor(public status: number, message: string, public code = 'ERROR') { super(message); }
}

// Fonctions appelables depuis l'interface (les autres sont réservées au serveur)
export const PUBLIC_FUNCTIONS = new Set([
  'me', 'me_prefs', 'users_list', 'user_save', 'perm_templates_save', 'settings_get', 'settings_set', 'logo_get',
  'companies_list', 'company_save', 'layout_get', 'layout_set',
  'clients_list', 'client_save', 'client_get', 'catalogue_get', 'category_save', 'product_save', 'pack_save',
  'quotes_list', 'quote_get', 'quote_save', 'quote_lock', 'quote_issue', 'quote_accept', 'quote_refuse', 'quote_reopen',
  'quote_cancel', 'quote_delete', 'quote_discard_version', 'quote_duplicate', 'quote_convert',
  'payment_add', 'payment_cancel', 'suivi_list', 'audit_list', 'backups_list',
]);

// uid / tv : utilisateur (jeton signé) ; cid : entreprise de travail choisie à l'ouverture (revérifiée par la base)
export type Ctx = { uid: number; tv: number; cid?: number } | 'system' | null;

function mapError(e: unknown): never {
  const err = e as { code?: string; message?: string };
  if (err.code && /^DV\d{3}$/.test(err.code)) throw new AppError(Number(err.code.slice(2)), err.message || 'Erreur', err.code);
  if (err.code === '22P02' || err.code === '22003') throw new AppError(422, 'Valeur invalide', err.code);
  if (err.code === '23505') throw new AppError(409, 'Cette valeur existe déjà', err.code);
  console.error('[db] erreur inattendue', err.code, err.message);
  throw new AppError(500, 'Erreur interne de la base de données', 'DB');
}

export async function call<T = any>(fn: string, args: unknown, ctx: Ctx): Promise<T> {
  if (!/^[a-z_]+$/.test(fn)) throw new AppError(404, 'Introuvable');
  const c = await pool.connect();
  try {
    await c.query('BEGIN');
    if (ctx === 'system') await c.query("SELECT set_config('devis.system', 'on', true)");
    else if (ctx) await c.query("SELECT set_config('devis.uid', $1, true), set_config('devis.tv', $2, true), set_config('devis.cid', $3, true)",
      [String(ctx.uid), String(ctx.tv), ctx.cid ? String(ctx.cid) : '']);
    const r = await c.query(`SELECT api.${fn}($1::jsonb) AS r`, [JSON.stringify(args ?? {})]);
    await c.query('COMMIT');
    return r.rows[0].r as T;
  } catch (e) {
    await c.query('ROLLBACK').catch(() => undefined);
    if (e instanceof AppError) throw e;
    mapError(e);
  } finally {
    c.release();
  }
}
