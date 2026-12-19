// Calculs du devis côté écran — mêmes règles et mêmes arrondis que la base (dv.calc_option), en centimes entiers (BigInt) :
// ligne = qté × P.U. HT ; Total HT = somme ; remise % ou montant fixe (≤ HT) ; HT net ; TVA = HT net × taux ; TTC.
// La base recalcule tout à l'enregistrement : ce sont ses totaux qui figurent sur le PDF.
export function parseDec(v, scale) {
  const s = String(v ?? '').replace(/[\s  ]/g, '').replace(',', '.');
  if (!/^\d+(\.\d+)?$/.test(s)) return null;
  const [i, d = ''] = s.split('.');
  if (d.length > scale) return null;
  return BigInt(i + d.padEnd(scale, '0'));
}
const rdiv = (a, b) => (a * 2n + b) / (2n * b); // arrondi au plus proche (valeurs positives)

export function lineCents(qty, price) {
  const q = parseDec(qty, 3), p = parseDec(price, 2);
  if (q === null || p === null) return null;
  return rdiv(q * p, 1000n);
}

export function calcOption(o, tvaEnabled, tvaRate) {
  let ht = 0n, bad = false;
  for (const l of o.lines) { const c = lineCents(l.qty, l.price); if (c === null) bad = true; else ht += c; }
  let disc = 0n, discErr = null;
  if (o.discount_type === 'pct') {
    const v = parseDec(o.discount_value || '0', 2);
    if (v === null || v > 10000n) discErr = 'Remise : de 0 à 100 %'; else disc = rdiv(ht * v, 10000n);
  } else if (o.discount_type === 'amount') {
    const v = parseDec(o.discount_value || '0', 2);
    if (v === null) discErr = 'Remise invalide'; else if (v > ht) discErr = 'La remise ne peut pas dépasser le total HT'; else disc = v;
  }
  if (discErr) disc = 0n;
  const net = ht - disc;
  const rate = parseDec(String(tvaRate ?? 19), 2) ?? 1900n;
  const tva = tvaEnabled ? rdiv(net * rate, 10000n) : 0n;
  return { ht, disc, net, tva, ttc: net + tva, bad, discErr };
}

// Droit de timbre (facture payée en espèces), même barème et mêmes arrondis que dv.timbre :
// première tranche dont « upto » ≥ montant : fixe + arrondi_supérieur(montant / 100) × taux par 100 DA ; minimum / maximum si > 0.
export function timbreCents(amount, cfg) {
  if (!cfg || !cfg.enabled || amount <= 0n) return 0n;
  const cents = (v) => parseDec(String(v ?? 0), 2) ?? 0n;
  let v = 0n;
  for (const t of cfg.tiers || []) {
    if (t.upto == null || amount <= cents(t.upto)) {
      const per = parseDec(String(t.per100 ?? 0), 4) ?? 0n;          // taux par 100 DA, en 1/10 000 de DA
      const hundreds = (amount + 9999n) / 10000n;                       // arrondi supérieur (montant / 100 DA)
      v = cents(t.fixed) + rdiv(hundreds * per, 100n);
      break;
    }
  }
  const min = cents(cfg.min), max = cents(cfg.max);
  if (v > 0n && min > 0n && v < min) v = min;
  if (max > 0n && v > max) v = max;
  return v;
}

const NNBSP = ' ';
export function money(c) {           // c : centimes (BigInt) ou nombre en DA
  let cents = typeof c === 'bigint' ? c : BigInt(Math.round(Number(c || 0) * 100));
  const neg = cents < 0n; if (neg) cents = -cents;
  const i = (cents / 100n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, NNBSP);
  const d = (cents % 100n).toString().padStart(2, '0');
  return (neg ? '-' : '') + i + ',' + d;
}
export const fmtQty = (v) => { const n = Number(String(v).replace(',', '.')); return Number.isFinite(n) ? String(+n.toFixed(3)).replace('.', ',') : String(v); };
