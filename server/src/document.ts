// Document du devis : HTML (aperçu dans l'application) et PDF (même HTML imprimé par Microsoft Edge / Chrome).
// Les polices Inter (latin) et Noto Sans Arabic sont intégrées au HTML (data:) puis incorporées au PDF par le navigateur :
// le PDF s'affiche à l'identique dans n'importe quel lecteur (Edge, Chrome, Brave, Adobe…), en français comme en arabe.
import fs from 'node:fs';
import path from 'node:path';
import { config } from './config.js';

const FONT_DIR = () => path.join(config.clientDir, 'fonts');
let fontCss: string | null = null;
function fonts(): string {
  if (fontCss) return fontCss;
  const face = (family: string, file: string, weight: number, range: string) => {
    const p = path.join(FONT_DIR(), file);
    if (!fs.existsSync(p)) return '';
    return `@font-face{font-family:'${family}';font-style:normal;font-weight:${weight};font-display:block;src:url(data:font/woff2;base64,${fs.readFileSync(p).toString('base64')}) format('woff2');unicode-range:${range}}`;
  };
  const LATIN = 'U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,U+02DC,U+0304,U+0308,U+0329,U+2000-206F,U+20AC,U+2122,U+2191,U+2193,U+2212,U+2215,U+FEFF,U+FFFD';
  const LATIN_EXT = 'U+0100-02BA,U+02BD-02C5,U+02C7-02CC,U+02CE-02D7,U+02DD-02FF,U+0304,U+0308,U+0329,U+1D00-1DBF,U+1E00-1E9F,U+1EF2-1EFF,U+2020,U+20A0-20AB,U+20AD-20C0,U+2113,U+2C60-2C7F,U+A720-A7FF';
  const ARABIC = 'U+0600-06FF,U+0750-077F,U+0870-088E,U+0890-0891,U+0897-08E1,U+08E3-08FF,U+200C-200E,U+2010-2011,U+204F,U+2E41,U+FB50-FDFF,U+FE70-FE74,U+FE76-FEFC';
  fontCss = [400, 600, 700].map((w) => face('Inter', `inter-latin-${w}-normal.woff2`, w, LATIN) + face('Inter', `inter-latin-ext-${w}-normal.woff2`, w, LATIN_EXT)
    + face('Noto Sans Arabic', `noto-sans-arabic-arabic-${w}-normal.woff2`, w, ARABIC)).join('\n');
  return fontCss;
}

const esc = (v: unknown) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!));
// 1 234 567,89 (espace fine insécable comme séparateur de milliers)
export function money(v: unknown): string {
  const n = Number(v ?? 0);
  const [i, d] = Math.abs(n).toFixed(2).split('.');
  return (n < 0 ? '-' : '') + i.replace(/\B(?=(\d{3})+(?!\d))/g, ' ') + ',' + d;
}
function qty(v: unknown): string {
  const n = Number(v ?? 0);
  return n.toFixed(3).replace(/\.?0+$/, '').replace('.', ',');
}
const date = (v: unknown) => {
  if (!v) return '';
  const s = String(v).slice(0, 10).split('-');
  if (s.length === 3 && String(v).length === 10) return `${s[2]}/${s[1]}/${s[0]}`;
  return new Intl.DateTimeFormat('fr-FR', { timeZone: 'Africa/Algiers', day: '2-digit', month: '2-digit', year: 'numeric' }).format(new Date(String(v)));
};
const UNITS: Record<string, string> = { u: 'U', m: 'm', ml: 'ml', m2: 'm²', forfait: 'Forfait', h: 'h', jour: 'Jour', lot: 'Lot' };
const nl = (s: unknown) => esc(s).replace(/\n/g, '<br>');

export function fileName(q: any): string {
  const slug = (s: string) => s.normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/[^A-Za-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 40);
  const who = slug(String(q.version?.client?.name || q.client?.name || '')) || 'client';
  return `Devis-${q.number || 'brouillon'}${q.version?.n > 1 ? '-V' + q.version.n : ''}-${who}.pdf`;
}

export function renderQuote(q: any, s: any, logo: { mime: string; data: string } | null): string {
  const v = q.version; const c = s.company || {}; const cl = v.client || {};
  const many = v.options.length > 1;
  const draft = !v.issued_at;
  const accepted = q.status === 'accepted' && q.accepted_option;
  const ids = [['RC', c.rc], ['NIF', c.nif], ['NIS', c.nis], ['ART', c.art]].filter(([, x]) => x);
  const options = v.options.map((o: any) => {
    const rows = o.lines.map((l: any, i: number) => `<tr>
        <td class="n">${i + 1}</td><td class="d"><bdi>${esc(l.name)}</bdi></td>
        <td class="r">${qty(l.qty)}</td><td class="c">${esc(UNITS[l.unit] || l.unit)}</td>
        <td class="r">${Number(l.price) === 0 ? 'Offert' : money(l.price)}</td><td class="r b">${money(l.total)}</td></tr>`).join('');
    const disc = o.discount_type === 'pct' ? `Remise (${String(Number(o.discount_value)).replace('.', ',')} %)` : 'Remise';
    return `<section class="opt">
      ${many ? `<h3><span class="tag">Option ${esc(o.label)}</span>${o.title && !/^option\s+[a-f]$/i.test(o.title.trim()) ? ' <bdi>' + esc(o.title) + '</bdi>' : ''}${accepted && q.accepted_option === o.id ? ' <span class="ok">Option retenue</span>' : ''}</h3>` : ''}
      <table class="lines"><colgroup><col style="width:8mm"><col><col style="width:17mm"><col style="width:17mm"><col style="width:28mm"><col style="width:30mm"></colgroup><thead><tr><th class="n">#</th><th class="d">Désignation</th><th class="r">Qté</th><th class="c">Unité</th><th class="r">P.U. HT</th><th class="r">Montant HT</th></tr></thead>
      <tbody>${rows}</tbody></table>
      <div class="sum"><div class="words"><span>Arrêté le présent devis${many ? ' (option ' + esc(o.label) + ')' : ''} à la somme de :</span><b>${esc(o.words)}</b></div>
      <table class="tot">
        <tr><td>Total HT</td><td>${money(o.total_ht)} DA</td></tr>
        ${Number(o.discount) > 0 ? `<tr><td>${disc}</td><td>− ${money(o.discount)} DA</td></tr><tr><td>Total HT net</td><td>${money(o.ht_net)} DA</td></tr>` : ''}
        ${v.tva_enabled ? `<tr><td>TVA ${String(Number(v.tva_rate)).replace('.', ',')} %</td><td>${money(o.tva)} DA</td></tr>` : '<tr><td>TVA</td><td>Non applicable</td></tr>'}
        <tr class="ttc"><td>Total ${v.tva_enabled ? 'TTC' : 'à payer'}</td><td>${money(o.ttc)} DA</td></tr>
      </table></div></section>`;
  }).join('');

  return `<!doctype html><html lang="fr"><head><meta charset="utf-8"><title>${esc(fileName(q).replace(/\.pdf$/, ''))}</title><style>
${fonts()}
@page{size:A4;margin:14mm 13mm 18mm}
*{box-sizing:border-box}
html,body{margin:0;padding:0}
body{font-family:'Inter','Noto Sans Arabic',Arial,sans-serif;color:#182433;font-size:9.6pt;line-height:1.45;-webkit-print-color-adjust:exact;print-color-adjust:exact}
.page{max-width:184mm;margin:0 auto;position:relative}
.screen .page{background:#fff;padding:14mm 13mm;max-width:210mm;min-height:297mm}
bdi{unicode-bidi:isolate}
header{display:flex;justify-content:space-between;align-items:flex-start;gap:8mm;padding-bottom:5mm;border-bottom:2px solid #0B2340}
.co{display:flex;gap:4mm;align-items:flex-start;max-width:110mm}
.co img{max-width:34mm;max-height:22mm;object-fit:contain}
.co h1{font-size:13pt;margin:0 0 1mm;color:#0B2340;font-weight:700}
.co p{margin:0;color:#475569;font-size:8.6pt}
.doc{text-align:end}
.doc h2{margin:0;font-size:22pt;letter-spacing:.12em;color:#0B2340;font-weight:700}
.doc table{margin-inline-start:auto;margin-top:2mm;font-size:8.8pt;border-collapse:collapse}
.doc td{padding:.4mm 0 .4mm 3mm;text-align:end}.doc td:first-child{color:#64748B}
.ver{margin-top:2mm;font-size:8pt;color:#B96A18;font-weight:600}
.meta{display:flex;gap:5mm;margin:5mm 0 4mm}
.box{flex:1;border:1px solid #DCE4EE;border-radius:3mm;padding:3mm 4mm}
.box .k{font-size:7.4pt;letter-spacing:.08em;color:#64748B;text-transform:uppercase;font-weight:600;margin-bottom:1mm}
.box .name{font-weight:700;font-size:10.5pt}
.box p{margin:0}
.opt{margin-top:4mm;break-inside:auto}
.opt h3{font-size:10.5pt;margin:0 0 2mm;color:#0B2340;display:flex;gap:2mm;align-items:center}
.tag{background:#0B2340;color:#fff;border-radius:2mm;padding:.6mm 2.4mm;font-size:8.6pt}
.ok{background:#E8F7ED;color:#16834A;border-radius:2mm;padding:.6mm 2.4mm;font-size:8pt}
table.lines{width:100%;border-collapse:collapse;table-layout:fixed}
.lines thead{display:table-header-group}
.lines th{background:#0B2340;color:#fff;font-weight:600;font-size:8.4pt;padding:2mm 2mm;text-align:start}
.lines th:first-child{border-start-start-radius:2mm}.lines th:last-child{border-start-end-radius:2mm}
.lines td{padding:1.8mm 2mm;border-bottom:1px solid #E7EDF4;vertical-align:top}
.lines tr{break-inside:avoid}
.lines tbody tr:nth-child(even) td{background:#F7F9FC}
.n{color:#64748B}.c{text-align:center!important}.d{overflow-wrap:anywhere}.r{text-align:end!important;white-space:nowrap}.b{font-weight:600}
.d{unicode-bidi:plaintext}
.sum{display:flex;gap:6mm;justify-content:space-between;align-items:flex-start;margin-top:3mm;break-inside:avoid}
.words{flex:1;font-size:8.6pt;color:#475569;padding-top:1mm}.words b{display:block;color:#182433;font-weight:600;margin-top:1mm;font-size:9.2pt}
table.tot{border-collapse:collapse;min-width:72mm}
.tot td{padding:1.3mm 3mm;text-align:end}.tot td:first-child{color:#475569;text-align:start}
.tot tr.ttc td{background:#0B2340;color:#fff;font-weight:700;font-size:11pt;padding:2.4mm 3mm}
.tot tr.ttc td:last-child{color:#F2CB6A}
.tot tr.ttc td:first-child{border-start-start-radius:2mm;border-end-start-radius:2mm}.tot tr.ttc td:last-child{border-start-end-radius:2mm;border-end-end-radius:2mm}
.cond{margin-top:6mm;font-size:8.4pt;color:#475569;break-inside:avoid}.cond b{color:#182433}
.sign{display:flex;gap:8mm;margin-top:7mm;break-inside:avoid}
.sign div{flex:1;border:1px dashed #B8C4D3;border-radius:3mm;height:30mm;padding:2.5mm 3.5mm;font-size:8.4pt;color:#64748B;font-weight:600}
footer{margin-top:8mm;padding-top:2.5mm;border-top:1px solid #DCE4EE;font-size:7.6pt;color:#64748B;text-align:center}
.wm{position:fixed;top:40%;left:0;right:0;text-align:center;font-size:72pt;font-weight:700;color:rgba(197,60,67,.10);transform:rotate(-24deg);z-index:0;pointer-events:none}
.wm.draft{color:rgba(100,116,139,.10)}
</style></head><body class="${'%%MODE%%'}"><div class="page">
${q.status === 'cancelled' ? '<div class="wm">ANNULÉ</div>' : draft ? '<div class="wm draft">BROUILLON</div>' : ''}
<header>
  <div class="co">${logo ? `<img src="data:${logo.mime};base64,${logo.data}" alt="">` : ''}
    <div><h1><bdi>${esc(c.name || 'Votre entreprise')}</bdi></h1>
    ${c.activity ? `<p><bdi>${esc(c.activity)}</bdi></p>` : ''}
    ${c.address || c.city ? `<p><bdi>${esc([c.address, c.city].filter(Boolean).join(', '))}</bdi></p>` : ''}
    ${c.phone || c.phone2 ? `<p>Tél. ${esc([c.phone, c.phone2].filter(Boolean).join(' / '))}</p>` : ''}
    ${c.email ? `<p>${esc(c.email)}</p>` : ''}</div>
  </div>
  <div class="doc"><h2>DEVIS</h2><table>
    <tr><td>N°</td><td><b>${esc(q.number || 'attribué à l\'envoi')}</b></td></tr>
    <tr><td>Date</td><td>${date(v.issued_at || v.created_at)}</td></tr>
    <tr><td>Valable jusqu'au</td><td>${v.valid_until ? date(v.valid_until) : v.validity_days + ' jours'}</td></tr>
  </table>
  ${v.n > 1 ? `<div class="ver">Version ${v.n}${q.replaces ? ', remplace la version du ' + date(q.replaces.issued_at) : ''}</div>` : ''}
  </div>
</header>
<div class="meta">
  <div class="box"><div class="k">Client</div><div class="name"><bdi>${esc(cl.name)}</bdi></div>
    ${cl.address || cl.city ? `<p><bdi>${esc([cl.address, cl.city].filter(Boolean).join(', '))}</bdi></p>` : ''}
    ${cl.phone ? `<p>Tél. ${esc(cl.phone)}</p>` : ''}${cl.email ? `<p>${esc(cl.email)}</p>` : ''}
    ${cl.rc || cl.nif ? `<p>${[cl.rc ? 'RC ' + esc(cl.rc) : '', cl.nif ? 'NIF ' + esc(cl.nif) : ''].filter(Boolean).join(' · ')}</p>` : ''}</div>
  ${v.objet ? `<div class="box"><div class="k">Objet</div><p><bdi>${esc(v.objet)}</bdi></p></div>` : ''}
</div>
${many ? `<p style="margin:0 0 1mm;color:#475569;font-size:8.6pt">Ce devis propose ${v.options.length} options au choix ; chacune a son propre total. Le client retient une seule option.</p>` : ''}
${options}
${v.conditions ? `<div class="cond"><b>Conditions</b><br>${nl(v.conditions)}</div>` : ''}
${v.notes ? `<div class="cond"><b>Remarques</b><br>${nl(v.notes)}</div>` : ''}
<div class="sign"><div>Bon pour accord (client)<br><span style="font-weight:400">Date, nom et signature${many ? ', option retenue' : ''}</span></div><div>Cachet et signature</div></div>
<footer><bdi>${esc(c.name || '')}</bdi>${ids.length ? ' · ' + ids.map(([k, x]) => k + ' ' + esc(x)).join(' · ') : ''}${c.rib ? ' · RIB ' + esc(c.rib) + (c.bank ? ' (' + esc(c.bank) + ')' : '') : ''}</footer>
</div></body></html>`;
}
