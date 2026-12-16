// Devis23 — préparation de la base (appelé par setup-server.ps1 à l'installation et à chaque mise à jour).
// Variables : PG_PORT, PG_SUPERUSER_PASSWORD, APP_DB_PASSWORD, BACKUP_DB_PASSWORD, SQL_DIR.
// Attend PostgreSQL, crée la base « devis23 » si besoin, applique les scripts (rejouables), fixe les mots de passe des rôles.
import fs from 'node:fs';
import path from 'node:path';
import pg from 'pg';

const env = (k: string) => { const v = process.env[k]; if (!v) { console.error('Variable manquante : ' + k); process.exit(2); } return v; };
const port = Number(env('PG_PORT'));
const superPass = env('PG_SUPERUSER_PASSWORD');
const sqlDir = env('SQL_DIR');
const DB = process.env.DB_NAME || 'devis23';
const url = (db: string) => ({ host: '127.0.0.1', port, user: 'postgres', password: superPass, database: db });

async function waitPg(): Promise<void> {
  for (let i = 0; i < 90; i++) {
    const c = new pg.Client(url('postgres'));
    try { await c.connect(); await c.end(); return; } catch { await new Promise((r) => setTimeout(r, 1000)); }
  }
  throw new Error(`PostgreSQL ne répond pas sur le port ${port}`);
}

async function main(): Promise<void> {
  await waitPg();
  const admin = new pg.Client(url('postgres')); await admin.connect();
  const exists = (await admin.query('SELECT 1 FROM pg_database WHERE datname = $1', [DB])).rowCount;
  if (!exists) { console.log(`Création de la base ${DB}`); await admin.query(`CREATE DATABASE ${DB} ENCODING 'UTF8' TEMPLATE template0`); }
  else console.log(`Base ${DB} existante : données conservées`);
  await admin.end();
  const c = new pg.Client(url(DB)); await c.connect();
  for (const f of fs.readdirSync(sqlDir).filter((x) => /^\d\d_.*\.sql$/.test(x)).sort()) {
    console.log('  -> ' + f);
    await c.query(fs.readFileSync(path.join(sqlDir, f), 'utf8'));
  }
  // mots de passe des rôles (valeurs aléatoires générées par l'installateur)
  await c.query(`SELECT format('ALTER ROLE devis_app PASSWORD %L', $1::text)`, [env('APP_DB_PASSWORD')]).then((r) => c.query(r.rows[0].format));
  await c.query(`SELECT format('ALTER ROLE devis_backup PASSWORD %L', $1::text)`, [env('BACKUP_DB_PASSWORD')]).then((r) => c.query(r.rows[0].format));
  const n = (await c.query('SELECT count(*)::int AS n FROM dv.users')).rows[0].n;
  console.log(`Base prête (${n} utilisateur(s)).`);
  await c.end();
}

main().catch((e) => { console.error('ERREUR base de données : ' + (e as Error).message); process.exit(1); });
