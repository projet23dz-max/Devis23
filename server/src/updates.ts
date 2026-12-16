// Mises à jour.
// • Serveur : vérifie la dernière version publiée sur GitHub (DEFAULT_REPO ; autre dépôt/jeton dans C:\Devis23\config\update.json),
//   télécharge Devis23-Server-Setup-x.y.z.exe, vérifie l'empreinte SHA-256, fait une sauvegarde puis lance
//   l'installation silencieuse (les données sont conservées). Option « automatique » : installation la nuit (2 h–5 h).
// • Postes : l'installateur des postes est fourni par le serveur (/api/updates/client) : fonctionne sans Internet.
import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import { execFile } from 'node:child_process';
import { config, paths } from './config.js';
import { AppError, call } from './db.js';
import { createBackup, systemNotify } from './backup.js';

const CFG = path.join(paths.config, 'update.json');
type UpdCfg = { repo?: string; token?: string; auto?: boolean };
type State = { checkedAt?: string; latest?: { version: string; asset: string; url: string; sha256: string | null; notes: string } | null; status?: string; error?: string | null; progress?: { received: number; total: number } };

// Dépôt PUBLIC qui ne contient que les versions publiées (le code reste dans un dépôt privé) : aucun jeton à saisir.
// Vérification toutes les 3 h ; l'administrateur voit « تحديث متوفر » dans l'application (maintenant / plus tard).
export const DEFAULT_REPO = 'projet23dz-max/devis23-releases';
export const readCfg = (): UpdCfg => {
  let c: UpdCfg = {}; try { c = JSON.parse(fs.readFileSync(CFG, 'utf8')); } catch { /* première installation */ }
  // l'ancien réglage (2.0.4) pointait vers le dépôt privé du code : les versions sont maintenant dans le dépôt public
  const repo = !c.repo || /^projet23dz-max\/devis23$/i.test(c.repo) ? DEFAULT_REPO : c.repo;
  return { ...c, repo };
};
export const writeCfg = (c: UpdCfg) => fs.writeFileSync(CFG, JSON.stringify(c, null, 2), { mode: 0o600 });
let state: State = {};

export function cmpVersion(a: string, b: string): number {
  const pa = a.split(/[.-]/).map((x) => parseInt(x, 10) || 0), pb = b.split(/[.-]/).map((x) => parseInt(x, 10) || 0);
  for (let i = 0; i < 3; i++) { const d = (pa[i] || 0) - (pb[i] || 0); if (d) return d; }
  return 0;
}

async function gh(url: string, accept = 'application/vnd.github+json'): Promise<Response> {
  const c = readCfg();
  const h = { accept, 'user-agent': 'Devis23-Server', ...(c.token ? { authorization: 'Bearer ' + c.token } : {}) };
  // 3 essais ; l'erreur réseau garde sa vraie cause (DNS, délai, certificat…) pour l'onglet Mises à jour
  for (let i = 0; ; i++) {
    try { return await fetch(url, { headers: h, redirect: 'follow', signal: AbortSignal.timeout(url.includes('/releases/assets/') ? 600000 : 30000) }); }
    catch (e: any) {
      if (i >= 2) { const x = e?.cause || e || {}; throw new Error('تعذّر الاتصال بـ GitHub من السيرفر (' + [x.code || x.name, x.hostname, x.message].filter(Boolean).join(' · ') + ')'); }
      await new Promise((r) => setTimeout(r, 2000 * (i + 1)));
    }
  }
}

// résultat de la dernière mise à jour lancée depuis l'application (écrit par run-update.ps1)
function lastUpdate(): { ok: boolean; message: string; installer: string; at: string } | null {
  try { return JSON.parse(fs.readFileSync(path.join(paths.logs, 'update-result.json'), 'utf8').replace(/^\uFEFF/, '')); } catch { return null; }
}

export function publicState() {
  const c = readCfg();
  return { current: config.version, last_update: lastUpdate(), repo: c.repo || null, has_token: !!c.token, auto: !!c.auto, ...state,
    available: !!state.latest && cmpVersion(state.latest.version, config.version) > 0, platform: process.platform };
}

export async function check(): Promise<ReturnType<typeof publicState>> {
  const c = readCfg();
  if (!c.repo) { state = { ...state, error: 'لم يُضبط مستودع التحديثات بعد' }; return publicState(); }
  try {
    const r = await gh(`https://api.github.com/repos/${c.repo}/releases/latest`);
    if (!r.ok) throw new Error(`GitHub ${r.status}` + (r.status === 404 ? ' (المستودع خاص؟ أضف رمز وصول)' : ''));
    const j: any = await r.json();
    const asset = (j.assets || []).find((a: any) => /^Devis23-Server-Setup-.*\.exe$/.test(a.name));
    if (!asset) throw new Error('لا يوجد ملف تثبيت السيرفر في آخر إصدار');
    let sha: string | null = typeof asset.digest === 'string' && asset.digest.startsWith('sha256:') ? asset.digest.slice(7) : null;
    if (!sha) {
      const s = (j.assets || []).find((a: any) => a.name === asset.name + '.sha256');
      if (s) sha = (await (await gh(s.url, 'application/octet-stream')).text()).trim().split(/\s+/)[0];
    }
    state = { ...state, checkedAt: new Date().toISOString(), error: null,
      latest: { version: String(j.tag_name).replace(/^v/, ''), asset: asset.name, url: asset.url, sha256: sha, notes: String(j.body || '').slice(0, 4000) } };
    const v = state.latest!.version;
    if (cmpVersion(v, config.version) > 0) await systemNotify('update', { state: 'available', version: v, from: config.version }, 'update:available:' + v);
  } catch (e) {
    state = { ...state, checkedAt: new Date().toISOString(), error: (e as Error).message };
  }
  return publicState();
}

let running = false;

// Téléchargement en flux vers le disque (pas tout en mémoire), empreinte calculée au fil de l'eau, progression visible,
// abandon seulement si plus aucune donnée n'arrive pendant 90 s (connexion lente acceptée, connexion coupée détectée).
export async function download(url: string, file: string, expect: string): Promise<void> {
  const c = readCfg();
  const h = { accept: 'application/octet-stream', 'user-agent': 'Devis23-Server', ...(c.token ? { authorization: 'Bearer ' + c.token } : {}) };
  // déjà téléchargé et intact (essai précédent interrompu après le téléchargement) : on le réutilise
  try {
    const old = crypto.createHash('sha256').update(await fsp.readFile(file)).digest('hex');
    if (old === expect) { state.progress = { received: 1, total: 1 }; return; }
  } catch { /* absent */ }
  let lastErr: Error | null = null;
  for (let i = 0; i < 3; i++) {
    const ac = new AbortController(); let stall: NodeJS.Timeout | undefined;
    const arm = () => { clearTimeout(stall); stall = setTimeout(() => ac.abort(new Error('توقف التنزيل: لم تصل أي بيانات منذ 90 ثانية')), 90000); };
    const tmp = file + '.part';
    try {
      arm();
      const r = await fetch(url, { headers: h, redirect: 'follow', signal: ac.signal });
      if (!r.ok || !r.body) throw new Error('تنزيل التحديث: GitHub ' + r.status);
      const total = Number(r.headers.get('content-length')) || 0;
      state.progress = { received: 0, total };
      const hash = crypto.createHash('sha256');
      const fh = await fsp.open(tmp, 'w');
      try {
        const rd = r.body.getReader();
        for (;;) {
          const { done, value } = await rd.read();
          if (done) break;
          arm(); hash.update(value); await fh.write(value);
          state.progress = { received: state.progress.received + value.length, total };
        }
      } finally { await fh.close(); }
      clearTimeout(stall);
      if (hash.digest('hex') !== expect) { await fsp.rm(tmp, { force: true }); throw Object.assign(new Error('بصمة الملف غير مطابقة: تحديث مرفوض'), { fatal: true }); }
      await fsp.rm(file, { force: true }); await fsp.rename(tmp, file);
      return;
    } catch (e: any) {
      clearTimeout(stall);
      if (e?.fatal) throw e;
      const x = (ac.signal.aborted ? ac.signal.reason : null) || e?.cause || e || {};
      lastErr = new Error(x.message && ac.signal.aborted ? x.message : 'تعذّر تنزيل التحديث من GitHub (' + [x.code || x.name, x.hostname, x.message].filter(Boolean).join(' · ') + ')');
      await new Promise((res) => setTimeout(res, 3000 * (i + 1)));
    }
  }
  throw lastErr || new Error('تعذّر تنزيل التحديث');
}

// Lance la mise à jour et répond tout de suite : le téléchargement (≈ 45 Mo), la sauvegarde et l'installation continuent
// en arrière-plan ; l'interface suit l'avancement via /api/updates/status (status + progress).
export async function install(who: { uid: number; tv: number } | null): Promise<void> {
  if (running) throw new AppError(409, 'التحديث جارٍ');
  if (process.platform !== 'win32') throw new AppError(409, 'التحديث التلقائي متاح على سيرفر Windows فقط');
  if (!state.latest) await check();
  const st = publicState();
  if (!st.available || !state.latest) throw new AppError(409, state.error || 'لا يوجد تحديث');
  if (!state.latest.sha256) throw new AppError(409, 'بصمة الملف غير متوفرة، التحديث مرفوض');
  const latest = state.latest;
  if (!fs.existsSync(path.join(config.setupDir, 'run-update.ps1'))) throw new AppError(500, 'ملف التحديث غير موجود: ' + path.join(config.setupDir, 'run-update.ps1'));
  running = true; state.status = 'downloading'; state.error = null; state.progress = { received: 0, total: 0 };
  void (async () => {
    try {
      const dir = path.join(paths.updates, 'server'); await fsp.mkdir(dir, { recursive: true });
      const file = path.join(dir, latest.asset);
      await download(latest.url, file, latest.sha256!.toLowerCase());
      state.status = 'backup';
      await createBackup('pre-update', who);
      await call('log_event', { action: 'تحديث السيرفر', ref: latest.version, detail: { from: config.version } }, who ?? 'system');
      state.status = 'installing';
      await launchInstaller(file);
      watchStart(Date.now());
    } catch (e) {
      state.status = 'failed'; state.error = (e as Error).message; running = false;
      console.error('[update]', state.error);
      await systemNotify('update', { state: 'failed', version: latest.version, error: state.error });
    }
  })();
}

// ---------------------------------------------------------------- lancement de l'installation
// 2.0.13–2.0.16 lançaient PowerShell depuis le serveur, qui restait bloqué sans rien écrire sur certains PC
// (update-launch.log vide, aucune tâche créée). Désormais le serveur crée lui-même la tâche planifiée SYSTEM
// avec schtasks.exe (définition XML, aucune limite de longueur), la démarre, et vérifie qu'elle a bien démarré.
export const UPDATE_TASK = 'Devis23 - Mise a jour';
const SYS32 = path.join(process.env.SystemRoot || 'C:\\Windows', 'System32');
const xmlEsc = (t: string) => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
function launchLog(line: string): void {
  const l = new Date().toISOString() + ' ' + line;
  console.log('[update] ' + line);
  try { fs.appendFileSync(path.join(paths.logs, 'update-launch.log'), l + '\r\n'); } catch { /* */ }
}
function run(exe: string, args: string[], timeout = 60000): Promise<{ code: number; out: string }> {
  return new Promise((resolve) => {
    execFile(exe, args, { windowsHide: true, timeout, encoding: 'latin1' }, (err: any, stdout, stderr) => {
      const out = (String(stdout || '') + String(stderr || '')).trim();
      resolve({ code: err ? (typeof err.code === 'number' ? err.code : -1) : 0, out: out || (err ? String(err.message || err) : '') });
    });
  });
}
export function taskXml(installer: string, dataRoot: string): string {
  const ps = path.join(SYS32, 'WindowsPowerShell', 'v1.0', 'powershell.exe');
  const script = path.join(config.setupDir, 'run-update.ps1');
  const args = `-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "${script}" -Installer "${installer}" -DataRoot "${dataRoot}" -Run`;
  return `<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>Devis23 : installation d'une mise à jour lancée depuis l'application</Description></RegistrationInfo>
  <Principals><Principal id="Author"><UserId>S-1-5-18</UserId><RunLevel>HighestAvailable</RunLevel></Principal></Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>true</StartWhenAvailable>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <ExecutionTimeLimit>PT1H</ExecutionTimeLimit>
    <Priority>7</Priority>
  </Settings>
  <Actions Context="Author"><Exec><Command>${xmlEsc(ps)}</Command><Arguments>${xmlEsc(args)}</Arguments><WorkingDirectory>${xmlEsc(path.dirname(installer))}</WorkingDirectory></Exec></Actions>
</Task>
`;
}
export async function launchInstaller(installer: string, dataRoot = config.dataDir): Promise<void> {
  await fsp.mkdir(paths.logs, { recursive: true });
  try { await fsp.rm(path.join(paths.logs, 'update-result.json'), { force: true }); } catch { /* */ }
  const xml = path.join(paths.updates, 'update-task.xml');
  await fsp.mkdir(paths.updates, { recursive: true });
  await fsp.writeFile(xml, Buffer.concat([Buffer.from([0xff, 0xfe]), Buffer.from(taskXml(installer, dataRoot), 'utf16le')]));
  const schtasks = path.join(SYS32, 'schtasks.exe');
  launchLog('installateur : ' + installer);
  const c = await run(schtasks, ['/Create', '/TN', UPDATE_TASK, '/XML', xml, '/F']);
  launchLog('schtasks /Create → ' + c.code + ' ' + c.out);
  if (c.code !== 0) throw new Error('تعذّر إنشاء مهمة التحديث في Windows (schtasks ' + c.code + '): ' + c.out);
  const r = await run(schtasks, ['/Run', '/TN', UPDATE_TASK]);
  launchLog('schtasks /Run → ' + r.code + ' ' + r.out);
  if (r.code !== 0) throw new Error('تعذّر تشغيل مهمة التحديث في Windows (schtasks ' + r.code + '): ' + r.out);
}
// Après le lancement : si la tâche n'a rien écrit (journal update-*-b.log) en 2 min, on lit son état et on l'affiche.
function watchStart(t0: number): void {
  const check = async (n: number) => {
    if (state.status !== 'installing') return;
    let started = false;
    try { started = (await fsp.readdir(paths.logs)).some((f) => /^update-.*-b\.log$/.test(f) && fs.statSync(path.join(paths.logs, f)).mtimeMs >= t0 - 5000); } catch { /* */ }
    if (started) return;   // l'installation tourne : le serveur va s'arrêter puis revenir
    if (n < 8) { setTimeout(() => void check(n + 1), 15000).unref(); return; }
    const q = await run(path.join(SYS32, 'schtasks.exe'), ['/Query', '/TN', UPDATE_TASK, '/V', '/FO', 'LIST']);
    const info = q.out.split(/\r?\n/).filter((l) => /(Status|Statut|Last Result|Dernier r|Last Run|Derni)/i.test(l)).map((l) => l.replace(/\s+/g, ' ').trim()).join(' · ');
    launchLog('la tâche n\'a pas démarré : ' + (info || q.out));
    state.status = 'failed'; running = false;
    state.error = 'مهمة التحديث لم تبدأ في Windows. ' + (info || q.out).slice(0, 400);
  };
  setTimeout(() => void check(0), 15000).unref();
}

export function startScheduler(): void {
  const tick = async () => {
    await check().catch(() => undefined);
    const h = new Date().getHours();
    if (process.env.DEVIS_INAPP_UPDATE !== '0' && readCfg().auto !== false && publicState().available && h >= 2 && h < 5) await install(null).catch((e) => console.error('[update]', e.message));
  };
  setTimeout(tick, 60000).unref();
  setInterval(tick, 3 * 3600000).unref();
}

// Installateur des postes fourni par le serveur
export function clientInfo(): { version: string; file: string; sha512: string; size: number } | null {
  try {
    const dir = path.join(paths.updates, 'client');
    const y = fs.readFileSync(path.join(dir, 'latest.yml'), 'utf8');
    const get = (k: string) => (new RegExp(`^${k}:\\s*'?([^'\\n]+)'?`, 'm').exec(y) || [])[1];
    const file = get('path'); const version = get('version'); const sha512 = get('sha512');
    if (!file || !version || !sha512 || !fs.existsSync(path.join(dir, file))) return null;
    return { version, file, sha512, size: fs.statSync(path.join(dir, file)).size };
  } catch { return null; }
}
export const clientFile = (name: string) => path.join(paths.updates, 'client', path.basename(name));
