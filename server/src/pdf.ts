// PDF : le HTML du devis est imprimé par Chrome Headless Shell (fourni par l'installateur, dossier chrome\) via puppeteer-core ;
// à défaut Microsoft Edge / Chrome installés. Autre navigateur : variable CHROME_PATH. Aucune page externe n'est chargée (toutes les requêtes réseau sont bloquées).
import fs from 'node:fs';
import path from 'node:path';
import puppeteer, { type Browser } from 'puppeteer-core';
import { APP_ROOT, paths } from './config.js';
import { AppError } from './db.js';

function browserPath(): string {
  const cands = [
    process.env.CHROME_PATH || '',
    path.resolve(APP_ROOT, '..', 'chrome', 'chrome-headless-shell.exe'),
    'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
    'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
    'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    'C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe',
    '/usr/bin/microsoft-edge', '/usr/bin/google-chrome', '/usr/bin/chromium', '/usr/bin/chromium-browser',
    '/opt/pw-browsers/chromium/chrome-linux64/chrome',
  ];
  const found = cands.find((p) => p && fs.existsSync(p));
  if (!found) throw new AppError(500, 'Navigateur PDF introuvable sur le serveur (dossier chrome ou Microsoft Edge)');
  return found;
}

let browser: Promise<Browser> | null = null;
function getBrowser(): Promise<Browser> {
  if (!browser) {
    const exe = browserPath();
    browser = puppeteer.launch({
      executablePath: exe,
      headless: /headless[-_]shell/i.test(exe) ? 'shell' : true,
      userDataDir: path.join(paths.tmp, 'pdf-profile'),
      args: ['--no-sandbox', '--disable-gpu', '--disable-extensions', '--no-first-run', '--disable-dev-shm-usage', '--font-render-hinting=none'],
    }).then((b) => { b.on('disconnected', () => { browser = null; }); return b; })
      .catch((e) => { browser = null; throw new AppError(500, 'Échec du lancement du navigateur pour le PDF : ' + (e as Error).message); });
  }
  return browser;
}

let queue: Promise<unknown> = Promise.resolve();
export async function htmlToPdf(html: string): Promise<Buffer> {
  // un PDF à la fois (serveur modeste)
  const job = queue.then(async () => {
    const b = await getBrowser();
    const page = await b.newPage();
    try {
      await page.setRequestInterception(true);
      page.on('request', (r) => { if (r.url().startsWith('data:')) r.continue(); else r.abort(); });
      await page.setContent(html, { waitUntil: 'load', timeout: 30000 });
      await page.evaluate(() => (document as any).fonts.ready);
      const pdf = await page.pdf({
        format: 'A4', printBackground: true, preferCSSPageSize: true,
        displayHeaderFooter: true, headerTemplate: '<span></span>',
        footerTemplate: '<div style="width:100%;font-size:7pt;color:#94A3B8;text-align:center;font-family:Arial,sans-serif">Page <span class="pageNumber"></span> / <span class="totalPages"></span></div>',
        margin: { top: '14mm', bottom: '18mm', left: '13mm', right: '13mm' },
      });
      return Buffer.from(pdf);
    } finally { await page.close().catch(() => undefined); }
  });
  queue = job.catch(() => undefined);
  return job;
}

export async function closeBrowser(): Promise<void> {
  if (browser) { const b = await browser.catch(() => null); browser = null; await b?.close().catch(() => undefined); }
}
