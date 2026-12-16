// Devis23 — configuration du serveur.
// Sur Windows, l'installateur écrit C:\Devis23\config\devis.env (lisible seulement par les administrateurs et SYSTEM).
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

function loadEnvFile(file: string): void {
  if (!fs.existsSync(file)) return;
  for (const line of fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '').split(/\r?\n/)) {
    const m = /^([A-Z_][A-Z0-9_]*)=(.*)$/.exec(line.trim());
    if (m && process.env[m[1]] === undefined) process.env[m[1]] = m[2];
  }
}

const here = path.dirname(fileURLToPath(import.meta.url));
export const APP_ROOT = path.resolve(here, '..');            // dossier server/
const dataDirGuess = process.env.DATA_DIR || (process.platform === 'win32' ? 'C:\\Devis23' : path.resolve(APP_ROOT, '..', 'data'));
loadEnvFile(path.join(dataDirGuess, 'config', 'devis.env'));
loadEnvFile(path.join(APP_ROOT, '.env'));

function need(name: string): string {
  const v = process.env[name];
  if (!v) throw new Error(`Variable de configuration manquante : ${name}`);
  return v;
}

const pkg = JSON.parse(fs.readFileSync(path.join(APP_ROOT, 'package.json'), 'utf8')) as { version: string };

export const config = {
  version: pkg.version,
  dataDir: process.env.DATA_DIR || dataDirGuess,
  databaseUrl: need('DATABASE_URL'),
  backupDatabaseUrl: process.env.BACKUP_DATABASE_URL || '',
  superDatabaseUrl: process.env.SUPER_DATABASE_URL || '',   // restauration uniquement
  pgBin: process.env.PG_BIN || '',
  jwtSecret: need('JWT_SECRET'),
  host: process.env.HOST || '0.0.0.0',
  port: Number(process.env.PORT || 4710),
  clientDir: process.env.CLIENT_DIR || path.resolve(APP_ROOT, '..', 'client', 'public'),
  sqlDir: process.env.SQL_DIR || path.resolve(APP_ROOT, '..', 'database'),
  setupDir: process.env.SETUP_DIR || path.resolve(APP_ROOT, '..', 'setup'),
  disableJobs: process.env.DEVIS_NO_JOBS === '1',
};
if (config.jwtSecret.length < 32) throw new Error('JWT_SECRET trop court (32 caractères minimum)');

export const paths = {
  config: path.join(config.dataDir, 'config'),
  backups: path.join(config.dataDir, 'backups'),
  updates: path.join(config.dataDir, 'updates'),
  logs: path.join(config.dataDir, 'logs'),
  tmp: path.join(config.dataDir, 'tmp'),
};
for (const p of Object.values(paths)) fs.mkdirSync(p, { recursive: true });
