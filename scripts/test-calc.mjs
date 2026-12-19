// Les totaux affichés à l'écran (client/public/js/calc.js) doivent être identiques à ceux de la base (dv.calc_option).
// node scripts/test-calc.mjs  (variables PG* : base de test déjà préparée par test-db.sh / test-api.sh)
import { execFileSync } from 'node:child_process';
import { calcOption, timbreCents } from '../client/public/js/calc.js';
const DB = process.env.TEST_DB || 'devis_test';
let seed = 12345; const rnd = () => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648;
const cases = [];
for (let i = 0; i < 300; i++) {
  const lines = Array.from({ length: 1 + Math.floor(rnd() * 6) }, () => ({ qty: (Math.floor(rnd() * 99999) / (rnd() < .5 ? 1 : 1000) || 1).toString(), price: (Math.floor(rnd() * 99999999) / 100).toFixed(2) }));
  const dt = ['none', 'pct', 'amount'][Math.floor(rnd() * 3)];
  const o = { lines, discount_type: dt, discount_value: dt === 'pct' ? (Math.floor(rnd() * 10000) / 100).toFixed(2) : dt === 'amount' ? (Math.floor(rnd() * 100000) / 100).toFixed(2) : '0' };
  cases.push({ o, tva: rnd() < .7, rate: ['19', '9', '0', '19.5'][Math.floor(rnd() * 4)] });
}
const sql = cases.map((c, i) => {
  const ht = `(SELECT sum(round(q*p,2)) FROM (VALUES ${c.o.lines.map((l) => `(${l.qty}::numeric,${l.price}::numeric)`).join(',')}) v(q,p))`;
  const disc = c.o.discount_type === 'pct' ? `round(h*${c.o.discount_value}/100,2)` : c.o.discount_type === 'amount' ? `least(${c.o.discount_value}::numeric, h)` : '0';
  return `SELECT ${i}, h, d, h-d, ${c.tva ? `round((h-d)*${c.rate}/100,2)` : '0'} FROM (SELECT h, ${disc} AS d FROM (SELECT ${ht} AS h) a) b`;
}).join(' UNION ALL ') + ' ORDER BY 1';
const out = execFileSync('psql', ['-X', '-At', '-F', '|', '-d', DB, '-c', sql], { encoding: 'utf8' }).trim().split('\n');
let bad = 0;
for (const row of out) {
  const [i, h, d, n, t] = row.split('|'); const c = cases[+i];
  // remise fixe > HT : la base la refuse ; l'écran l'affiche en erreur et ne la compte pas
  const r = calcOption(c.o, c.tva, c.rate);
  if (r.discErr) continue;
  const cents = (x) => BigInt(Math.round(Number(x) * 100));
  if (r.ht !== cents(h) || r.disc !== cents(d) || r.net !== cents(n) || r.tva !== cents(t)) { bad++; if (bad < 5) console.log('ÉCART', JSON.stringify(c), row, r); }
}
console.log(`calculs écran = base : ${out.length - bad} / ${out.length}`);
// droit de timbre : barème par défaut et barème personnalisé (min / max)
const cfgs = ["dv.default_prefs() -> 'timbre'", `'{"enabled":true,"min":5,"max":2500,"tiers":[{"upto":1000,"per100":0,"fixed":0},{"upto":null,"per100":1.25,"fixed":2}]}'::jsonb`];
const amts = Array.from({ length: 200 }, () => (Math.floor(rnd() * 50000000) / 100).toFixed(2)).concat(['300.00', '300.01', '30000.00', '30000.01', '100000.00', '100000.01', '999.99']);
const tsql = cfgs.map((c, ci) => amts.map((a, i) => `SELECT ${ci}, ${i}, dv.timbre(${a}, ${c}), ${c}`).join(' UNION ALL ')).join(' UNION ALL ');
const tout = execFileSync('psql', ['-X', '-At', '-F', '|', '-d', DB, '-c', tsql], { encoding: 'utf8' }).trim().split('\n');
let tbad = 0;
for (const row of tout) {
  const [ci, i, t, cfg] = row.split('|');
  const r = timbreCents(BigInt(Math.round(Number(amts[+i]) * 100)), JSON.parse(cfg));
  if (r !== BigInt(Math.round(Number(t) * 100))) { tbad++; if (tbad < 5) console.log('ÉCART TIMBRE', ci, amts[+i], t, r); }
}
console.log(`timbre écran = base : ${tout.length - tbad} / ${tout.length}`);
process.exit(bad || tbad ? 1 : 0);
