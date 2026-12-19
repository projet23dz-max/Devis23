// Interface (JavaScript sans dépendance). Les règles sont dans la base : l'interface affiche et envoie, la base décide.
import { calcOption, lineCents, money, fmtQty, parseDec, timbreCents } from './calc.js';
import { t, setLang, getLang } from './i18n.js';

// ================================================================== outils
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const app = () => $('#app');
const P = {
  home: 'M3 10.5 12 3l9 7.5V20a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z',
  doc: 'M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8zM14 3v5h5M9 13h6M9 17h6M9 9h2',
  users: 'M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75',
  box: 'M21 8 12 3 3 8v8l9 5 9-5zM3 8l9 5 9-5M12 13v8',
  gear: 'M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z',
  plus: 'M12 5v14M5 12h14', minus: 'M5 12h14', x: 'M18 6 6 18M6 6l12 12', check: 'M20 6 9 17l-5-5',
  search: 'M11 19a8 8 0 1 0 0-16 8 8 0 0 0 0 16zM21 21l-4.3-4.3', back: 'M15 18l-6-6 6-6', chev: 'M9 18l6-6-6-6',
  trash: 'M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6', edit: 'M12 20h9M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z',
  download: 'M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4M7 10l5 5 5-5M12 15V3', send: 'M22 2 11 13M22 2l-7 20-4-9-9-4z',
  grid: 'M3 3h7v7H3zM14 3h7v7h-7zM14 14h7v7h-7zM3 14h7v7H3z', layers: 'M12 2 2 7l10 5 10-5zM2 17l10 5 10-5M2 12l10 5 10-5',
  pen: 'M4 20h4L18.5 9.5a2.1 2.1 0 0 0-3-3L5 17v3z', copy: 'M9 9h11v11H9zM5 15H4a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v1',
  more: 'M12 13a1 1 0 1 0 0-2 1 1 0 0 0 0 2zM19 13a1 1 0 1 0 0-2 1 1 0 0 0 0 2zM5 13a1 1 0 1 0 0-2 1 1 0 0 0 0 2z',
  clock: 'M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20zM12 6v6l4 2', ban: 'M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20zM4.9 4.9l14.2 14.2',
  ok: 'M22 11.1V12a10 10 0 1 1-5.9-9.1M22 4 12 14l-3-3', no: 'M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20zM15 9l-6 6M9 9l6 6',
  logout: 'M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9', refresh: 'M21 12a9 9 0 1 1-3-6.7L21 8M21 3v5h-5',
  user: 'M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2M12 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8z', phone: 'M22 16.9v3a2 2 0 0 1-2.2 2 19.8 19.8 0 0 1-8.6-3.1 19.5 19.5 0 0 1-6-6A19.8 19.8 0 0 1 2.1 4.2 2 2 0 0 1 4.1 2h3a2 2 0 0 1 2 1.7c.1.9.4 1.8.7 2.7a2 2 0 0 1-.5 2.1L8 9.8a16 16 0 0 0 6 6l1.3-1.3a2 2 0 0 1 2.1-.4c.9.3 1.8.6 2.7.7a2 2 0 0 1 1.7 2z',
  shield: 'M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z', info: 'M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20zM12 16v-4M12 8h.01',
  wallet: 'M3 7h16a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h12v4M16 13h.01', building: 'M4 21V5a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v16M16 9h2a2 2 0 0 1 2 2v10M8 7h4M8 11h4M8 15h4M3 21h18',
  up: 'M18 15l-6-6-6 6', down: 'M6 9l6 6 6-6', swap: 'M7 4 3 8l4 4M3 8h14M17 20l4-4-4-4M21 16H7', convert: 'M4 12h12M12 6l6 6-6 6M20 4v16',
};
const ic = (n, cls = '') => `<svg class="i ${cls}" viewBox="0 0 24 24" aria-hidden="true"><path d="${P[n]}"/></svg>`;
const STATUS = { draft: 'Brouillon', sent: 'Envoyé', accepted: 'Accepté', refused: 'Refusé', expired: 'Expiré', cancelled: 'Annulé' };
const badge = (s, type) => `<span class="badge b-${s}">${t(type === 'facture' ? (s === 'sent' ? 'Émise' : s === 'cancelled' ? 'Annulée' : STATUS[s] || s) : STATUS[s] || s)}</span>`;
const DOC = { devis: 'Devis / Bon', proforma: 'Facture proforma', facture: 'Facture' };
const DOC_SHORT = { devis: 'Devis', proforma: 'Proforma', facture: 'Facture' };
const PAY = { especes: 'Espèces', cheque: 'Chèque', virement: 'Virement bancaire', versement: 'Versement bancaire', carte: 'Carte bancaire (TPE)', traite: 'Traite', autre: 'Autre' };
const PAYST = { unpaid: 'Non payée', partial: 'Partiellement payée', paid: 'Payée', overdue: 'En retard', cancelled: 'Annulée', draft: 'Brouillon' };
const payBadge = (st) => `<span class="badge p-${st}">${t(PAYST[st] || st)}</span>`;
const UNITS = [['u', 'U'], ['m', 'm'], ['ml', 'ml'], ['m2', 'm²'], ['forfait', 'Forfait'], ['h', 'h'], ['jour', 'Jour'], ['lot', 'Lot']];
const unitLabel = (u) => (UNITS.find((x) => x[0] === u) || [u, u])[1];
const da = (v) => (v == null ? '—' : money(v) + ' DA');
const fdate = (v) => v ? new Intl.DateTimeFormat('fr-FR', { day: '2-digit', month: '2-digit', year: 'numeric', timeZone: 'Africa/Algiers' }).format(new Date(String(v).length === 10 ? v + 'T12:00:00' : v)) : '';
const fdt = (v) => v ? new Intl.DateTimeFormat('fr-FR', { dateStyle: 'short', timeStyle: 'short', timeZone: 'Africa/Algiers' }).format(new Date(v)) : '';
const initials = (n) => String(n || '?').trim().split(/\s+/).slice(0, 2).map((x) => x[0]).join('').toUpperCase();

let toastT;
function toast(msg, err = false) {
  let box = $('.toast'); if (!box) { box = document.createElement('div'); box.className = 'toast'; document.body.appendChild(box); }
  box.innerHTML = `<div class="${err ? 'err' : ''}" role="status">${esc(msg)}</div>`;
  clearTimeout(toastT); toastT = setTimeout(() => { box.innerHTML = ''; }, err ? 6000 : 3000);
}

// ================================================================== API
const S = { token: localStorage.getItem('dv.token') || '', company: +(localStorage.getItem('dv.company') || 0), me: null, settings: null, catalogue: null };
class ApiError extends Error { constructor(status, msg) { super(msg); this.status = status; } }
async function http(method, url, body, opts = {}) {
  let r;
  try {
    r = await fetch(url, {
      method, headers: { ...(S.token ? { authorization: 'Bearer ' + S.token } : {}), ...(S.company ? { 'x-company': String(S.company) } : {}), ...(body !== undefined && !opts.raw ? { 'content-type': 'application/json' } : {}), ...(opts.headers || {}) },
      body: body === undefined ? undefined : opts.raw ? body : JSON.stringify(body),
    });
  } catch { throw new ApiError(0, 'Serveur injoignable. Vérifiez la connexion au réseau ou que le serveur est allumé.'); }
  if (r.status === 401 && url !== '/api/login') { logout(); throw new ApiError(401, 'Session expirée, reconnectez-vous'); }
  if (opts.blob) { if (!r.ok) { const j = await r.json().catch(() => ({})); throw new ApiError(r.status, j.error || 'Erreur ' + r.status); } return r; }
  const text = await r.text();
  const j = text ? (() => { try { return JSON.parse(text); } catch { return text; } })() : null;
  if (!r.ok) throw new ApiError(r.status, (j && j.error) || 'Erreur ' + r.status);
  return j;
}
const rpc = (fn, args = {}) => http('POST', '/api/rpc/' + fn, args);
function fail(e) { toast(e.message || String(e), true); }
function logout() {
  S.token = ''; S.me = null; S.settings = null; S.catalogue = null; localStorage.removeItem('dv.token'); sessionStorage.removeItem('dv.co.ok');
  if (!location.hash.startsWith('#/login')) location.hash = '#/login';
}
async function settings(force = false) { if (!S.settings || force) S.settings = await rpc('settings_get'); return S.settings; }
async function catalogue(force = false) { if (!S.catalogue || force) S.catalogue = await rpc('catalogue_get'); return S.catalogue; }
const isAdmin = () => S.me?.role === 'admin';
const can = (k) => !!S.me?.perms?.[k];
function setCompany(id) {
  S.company = id; localStorage.setItem('dv.company', String(id));
  S.me = null; S.settings = null; S.catalogue = null;
}
// Thème : choix du poste, sinon thème par défaut de l'entreprise, sinon « classique »
function applyTheme() {
  const th = localStorage.getItem('dv.theme') || S.me?.company_theme || 'classique';
  document.documentElement.dataset.theme = th;
}

// ================================================================== structure
const nav = () => [['#/', 'doc', 'Documents'], ...(can('see.suivi') && can('see.amounts') ? [['#/suivi', 'wallet', 'Suivi']] : []), ['#/clients', 'users', 'Clients'], ['#/catalogue', 'box', 'Catalogue'], ['#/settings', 'gear', 'Réglages']];
function shell(active, inner, wide = false) {
  const co = S.settings?.company?.name || S.me?.company_name || 'Votre entreprise';
  const NAV = nav();
  const multi = (S.me?.companies || []).length > 1;
  app().innerHTML = `<div class="shell">
    <aside class="side"><button class="co ${multi ? 'sw' : ''}" ${multi ? 'data-swco' : 'disabled'} title="${esc(t('Changer d\'entreprise'))}"><bdi>${esc(co)}</bdi><small>${multi ? ic('swap') + ' ' + esc(t('Changer d\'entreprise')) : esc(t('Entreprise de travail'))}</small></button>
      ${NAV.map(([h, i, l]) => `<a href="${h}" class="${active === h ? 'on' : ''}">${ic(i)}${esc(t(l))}</a>`).join('')}
      <div class="grow"></div><div class="me">${ic('user')} <bdi>${esc(S.me?.full_name || '')}</bdi></div></aside>
    <main class="main ${wide ? 'wide' : ''}"><div class="wrap" id="view">${inner}</div></main>
    <nav class="nav" aria-label="Navigation">${NAV.map(([h, i, l]) => `<a href="${h}" class="${active === h ? 'on' : ''}">${ic(i)}<span>${esc(t(l))}</span></a>`).join('')}</nav>
  </div>`;
  const sw = $('[data-swco]'); if (sw) sw.onclick = () => pickCompany();
}
// barre d'entreprise (téléphone : pas de barre latérale)
function companyBar() {
  if ((S.me?.companies || []).length < 2) return '';
  return `<button class="cobar" data-swco2>${ic('building')}<bdi>${esc(S.me.company_name || '')}</bdi><span class="grow"></span>${ic('swap')}</button>`;
}
function bindCompanyBar() { const b = $('[data-swco2]'); if (b) b.onclick = () => pickCompany(); }
function pickCompany(first = false) {
  const list = S.me?.companies || [];
  const body = list.map((c) => `<div class="pi ${c.id === S.me.company_id ? 'on' : ''}" data-co="${c.id}"><div class="avatar">${ic('building')}</div><div class="l"><div class="t"><bdi>${esc(c.name || 'Entreprise ' + c.id)}</bdi></div><div class="m">${c.id === S.me.company_id ? esc(t('Entreprise de travail')) : ''}</div></div>${ic('chev')}</div>`).join('');
  if (first) {
    app().innerHTML = `<div class="login"><div class="card"><h1>${esc(t('Choisir l\'entreprise'))}</h1><p>Les clients, le catalogue, les documents et les réglages affichés sont ceux de l'entreprise choisie. Vous pourrez changer à tout moment.</p><div id="cos">${body}</div></div></div>`;
    $$('[data-co]').forEach((el) => { el.onclick = () => { setCompany(+el.dataset.co); sessionStorage.setItem('dv.co.ok', '1'); location.hash = '#/'; route(); }; });
    return;
  }
  const s = sheet(t('Changer d\'entreprise'), body);
  s.$$('[data-co]').forEach((el) => { el.onclick = () => { s.close(); if (+el.dataset.co !== S.me.company_id) { setCompany(+el.dataset.co); toast('Entreprise : ' + (list.find((c) => c.id === +el.dataset.co)?.name || '')); } location.hash = '#/'; route(); }; });
}

// feuille modale (sélecteurs, formulaires)
function sheet(title, body, foot = '', { onClose } = {}) {
  const bg = document.createElement('div'); bg.className = 'sheet-bg';
  bg.innerHTML = `<div class="sheet" role="dialog" aria-modal="true" aria-label="${esc(title)}"><div class="hd"><h2>${esc(title)}</h2><button class="ib ghost" data-x aria-label="Fermer">${ic('x')}</button></div>
    <div class="bd">${body}</div>${foot ? `<div class="ft">${foot}</div>` : ''}</div>`;
  const close = () => { bg.remove(); document.removeEventListener('keydown', key); onClose?.(); };
  const key = (e) => { if (e.key === 'Escape') close(); };
  bg.addEventListener('click', (e) => { if (e.target === bg || e.target.closest('[data-x]')) close(); });
  document.addEventListener('keydown', key);
  document.body.appendChild(bg);
  return { el: bg, close, $: (s) => $(s, bg), $$: (s) => $$(s, bg) };
}
function confirmBox(title, text, okLabel = 'Confirmer', danger = false) {
  return new Promise((res) => {
    const s = sheet(title, `<p style="margin:4px 0 8px">${text}</p>`, `<button class="btn" data-x>Retour</button><button class="btn ${danger ? 'danger' : 'pri'}" data-ok>${esc(okLabel)}</button>`, { onClose: () => res(false) });
    s.$('[data-ok]').onclick = () => { res(true); s.el.remove(); };
  });
}
function promptBox(title, label, { okLabel = 'Valider', value = '', danger = false, min = 0 } = {}) {
  return new Promise((res) => {
    const s = sheet(title, `<label class="f"><span>${esc(label)}</span><textarea class="in" data-v rows="3">${esc(value)}</textarea></label>`,
      `<button class="btn" data-x>Retour</button><button class="btn ${danger ? 'danger' : 'pri'}" data-ok>${esc(okLabel)}</button>`, { onClose: () => res(null) });
    s.$('[data-v]').focus();
    s.$('[data-ok]').onclick = () => { const v = s.$('[data-v]').value.trim(); if (v.length < min) { toast(label + ' : obligatoire', true); return; } res(v); s.el.remove(); };
  });
}

// ================================================================== connexion
function viewLogin() {
  app().innerHTML = `<div class="login"><form class="card" id="lf" autocomplete="on">
    <h1>Connexion</h1><p>Devis et clients · <span lang="ar">الدخول</span></p>
    <label class="f"><span>Identifiant</span><input class="in" name="username" autocomplete="username" autocapitalize="none" required></label>
    <label class="f"><span>Mot de passe</span><input class="in" name="password" type="password" autocomplete="current-password" required></label>
    <button class="btn pri block" type="submit">Se connecter</button></form></div>`;
  $('#lf').onsubmit = async (e) => {
    e.preventDefault(); const f = new FormData(e.target); const b = $('button', e.target); b.disabled = true;
    try {
      const r = await http('POST', '/api/login', { username: f.get('username'), password: f.get('password') });
      S.token = r.token; localStorage.setItem('dv.token', r.token);
      location.hash = r.must_change_pw ? '#/password' : '#/';
      route();
    } catch (err) { fail(err); b.disabled = false; }
  };
}
function viewPassword(forced = true) {
  app().innerHTML = `<div class="login"><form class="card" id="pf">
    <h1>Nouveau mot de passe</h1><p>${forced ? 'Première connexion : choisissez votre mot de passe personnel.' : 'Changer le mot de passe'}</p>
    <label class="f"><span>Mot de passe actuel</span><input class="in" name="old" type="password" autocomplete="current-password" required></label>
    <label class="f"><span>Nouveau mot de passe (8 caractères, lettres et chiffres)</span><input class="in" name="new" type="password" autocomplete="new-password" required minlength="8"></label>
    <label class="f"><span>Confirmer</span><input class="in" name="new2" type="password" autocomplete="new-password" required></label>
    <button class="btn pri block" type="submit">Enregistrer</button>
    ${forced ? '' : '<a href="#/settings/password" class="btn link block" style="margin-top:8px">Annuler</a>'}</form></div>`;
  $('#pf').onsubmit = async (e) => {
    e.preventDefault(); const f = new FormData(e.target);
    if (f.get('new') !== f.get('new2')) { toast('Les deux mots de passe ne sont pas identiques', true); return; }
    try {
      const r = await http('POST', '/api/change-password', { old: f.get('old'), new: f.get('new') });
      S.token = r.token; localStorage.setItem('dv.token', r.token); S.me = null;
      toast('Mot de passe enregistré'); location.hash = '#/';
    } catch (err) { fail(err); }
  };
}

// ================================================================== Mes documents (devis / proforma / factures)
const LS = { filter: 'all', q: '', type: '' };
function newDocument() {
  const types = ['devis', 'proforma', 'facture'].filter((k) => can(k + '.edit'));
  if (!types.length || !can('see.amounts')) return toast('Vous n\'avez pas l\'autorisation de créer des documents', true);
  if (types.length === 1) { location.hash = '#/q/new/' + types[0]; return; }
  const help = { devis: 'Pour un particulier : peut être envoyé sans RC, NIF…', proforma: 'Pour une entreprise : avec les informations légales, transformable en facture', facture: 'Facture directe (numérotation des factures)' };
  const s = sheet(t('Nouveau document'), types.map((k) => `<div class="pi" data-nt="${k}"><div class="avatar">${ic(k === 'facture' ? 'wallet' : 'doc')}</div><div class="l"><div class="t">${esc(t(DOC[k]))}</div><div class="m">${esc(help[k])}</div></div>${ic('chev')}</div>`).join(''));
  s.$$('[data-nt]').forEach((el) => { el.onclick = () => { s.close(); location.hash = '#/q/new/' + el.dataset.nt; }; });
}
async function viewList() {
  const amt = can('see.amounts');
  shell('#/', `${companyBar()}<div class="top"><div style="flex:1;min-width:0"><p class="hello">${esc(t('Bonjour'))}, <bdi>${esc((S.me.full_name || '').split(' ')[0])}</bdi></p><h1>${esc(t('Mes documents'))}</h1></div>
      ${['devis', 'proforma', 'facture'].some((k) => can(k + '.edit')) && amt ? `<button class="fab" data-new>${ic('plus')}<span>${esc(t('Nouveau'))}</span></button>` : ''}</div>
    <div class="seg tabs" id="types">${[['', 'Tous'], ['devis', 'Devis'], ['proforma', 'Proformas'], ['facture', 'Factures']].map(([k, l]) => `<button data-ty="${k}" class="${LS.type === k ? 'on' : ''}">${esc(t(l))}<small data-cnt="${k}"></small></button>`).join('')}</div>
    <div class="stats" id="stats"></div>
    <div class="search">${ic('search')}<input type="search" id="q" placeholder="Client, numéro, objet, téléphone" value="${esc(LS.q)}" aria-label="${esc(t('Rechercher'))}"></div>
    <div class="chips" id="chips"></div>
    <div class="list" id="list"><div class="empty"><span class="spin"></span></div></div>`, true);
  bindCompanyBar();
  const nb = $('[data-new]'); if (nb) nb.onclick = newDocument;
  const chips = () => {
    const l = LS.type === 'facture' ? [['all', 'Toutes'], ['cancelled', 'Annulés']]
      : [['all', 'Tous'], ['pending', 'En attente'], ['accepted', 'Acceptés'], ['converted', 'Transformés'], ['refused', 'Refusés'], ['expired', 'Expirés'], ['cancelled', 'Annulés']];
    if (!l.some(([k]) => k === LS.filter)) LS.filter = 'all';
    $('#chips').innerHTML = l.map(([k, x]) => `<button class="chip ${LS.filter === k ? 'on' : ''}" data-f="${k}">${esc(t(x))}</button>`).join('');
  };
  chips();
  $('#types').onclick = (e) => { const b = e.target.closest('[data-ty]'); if (!b) return; LS.type = b.dataset.ty; $$('#types button').forEach((c) => c.classList.toggle('on', c === b)); chips(); load(); };
  $('#chips').onclick = (e) => { const b = e.target.closest('[data-f]'); if (!b) return; LS.filter = b.dataset.f; $$('#chips .chip').forEach((c) => c.classList.toggle('on', c === b)); load(); };
  let tm; $('#q').oninput = (e) => { LS.q = e.target.value; clearTimeout(tm); tm = setTimeout(load, 250); };
  async function load() {
    try {
      const r = await rpc('quotes_list', { q: LS.q, filter: LS.filter, type: LS.type || undefined });
      for (const [k, n] of Object.entries(r.stats.counts || {})) { const el = $(`[data-cnt="${k}"]`); if (el) el.textContent = n ? ' ' + n : ''; }
      $('#stats').innerHTML = `<div class="card stat"><div class="k">Devis et proformas ce mois</div><div class="v">${r.stats.month_count}</div><div class="s">hors annulés</div></div>
        <div class="card stat dark"><div class="k">Acceptés ce mois</div><div class="v">${r.stats.month_accepted}</div><div class="s">${amt ? da(r.stats.month_accepted_ttc) : ''}</div></div>`;
      $('#list').innerHTML = r.items.length ? r.items.map((q) => `<a class="card qi" href="#/q/${q.id}">
          <div class="avatar t-${q.doc_type}">${esc(DOC_SHORT[q.doc_type][0])}</div>
          <div class="l"><div class="num">${esc(t(DOC_SHORT[q.doc_type]))} · ${q.number ? esc(q.number) + (q.version > 1 ? ' · V' + (q.pending_version ? q.version - 1 : q.version) : '') : esc(t('Brouillon'))}${q.pending_version ? ' · modification en cours' : ''}</div>
            <div class="t"><bdi>${esc(q.client)}</bdi></div><div class="m"><bdi>${esc(q.objet || '—')}</bdi></div></div>
          <div class="r">${amt ? `<div class="amt">${q.options > 1 && q.status !== 'accepted' ? 'dès ' : ''}${da(q.ttc)}</div>` : ''}<div style="margin-top:4px">${q.converted_to ? `<span class="badge b-conv">→ Facture</span>` : q.doc_type === 'facture' && q.pay && q.status === 'sent' ? payBadge(q.pay.state) : badge(q.status, q.doc_type)}</div><div class="num" style="margin-top:4px">${fdate(q.updated_at)}</div></div></a>`).join('')
        : `<div class="empty">${ic('doc')}<div>${LS.q || LS.filter !== 'all' || LS.type ? 'Aucun document trouvé.' : 'Aucun document pour le moment.<br>Appuyez sur « Nouveau » pour commencer.'}</div></div>`;
    } catch (e) { fail(e); $('#list').innerHTML = `<div class="empty">${esc(e.message)}</div>`; }
  }
  load();
}

// ================================================================== éditeur de devis
let ED = null; let lockTimer = null;
function emptyOption() { return { title: '', discount_type: 'none', discount_value: '', lines: [] }; }
function edFromQuote(q) {
  const v = q.version;
  return {
    id: q.id, doc_type: q.doc_type, base_n: v.n, number: q.number, status: q.status, issued: !!v.issued_at, client: q.client,
    objet: v.objet, tva_enabled: v.tva_enabled, tva_rate: v.tva_rate, validity_days: v.validity_days, conditions: v.conditions, notes: v.notes,
    show_legal: v.show_legal !== false, payment_method: v.payment_method || '', payment_days: v.payment_days ?? '',
    options: v.options.map((o) => ({ title: o.title, discount_type: o.discount_type, discount_value: o.discount_type === 'none' ? '' : String(Number(o.discount_value)).replace('.', ','),
      lines: o.lines.map((l) => ({ product_id: l.product_id, name: l.name, ref: l.ref || '', extra: { ...(l.extra || {}) }, unit: l.unit, qty: fmtQty(l.qty), price: String(Number(l.price).toFixed(2)).replace('.', ',') })) })),
    cur: 0, dirty: false,
  };
}
// colonnes optionnelles de la mise en page (référence, colonnes ajoutées) : saisies dans l'éditeur
async function edColumns(type) {
  try { const r = await rpc('layout_get', { doc_type: type }); return r.layout.columns.filter((c) => c.show && (c.id === 'ref' || /^x\d$/.test(c.id))); } catch { return []; }
}
async function viewEdit(id, newType = 'devis') {
  const s = await settings();
  if (id) {
    const q = await rpc('quote_get', { id });
    if (q.status === 'cancelled') { toast('Document annulé : lecture seule', true); location.hash = '#/q/' + id; return; }
    if (!q.can.edit) { toast(q.converted ? 'Document transformé en facture : lecture seule' : q.doc_type === 'facture' && q.version.issued_at ? 'Facture émise : elle ne se modifie plus (annulez-la si nécessaire)' : 'Modification non autorisée', true); location.hash = '#/q/' + id; return; }
    const lk = await rpc('quote_lock', { id });
    if (!lk.ok) { toast('Ce devis est en cours de modification par ' + lk.locked_by, true); location.hash = '#/q/' + id; return; }
    ED = edFromQuote(q);
    clearInterval(lockTimer); lockTimer = setInterval(() => { if (ED?.id) rpc('quote_lock', { id: ED.id }).catch(() => undefined); }, 120000);
  } else {
    if (!can(newType + '.edit')) { toast('Vous n\'avez pas l\'autorisation de créer ce document', true); location.hash = '#/'; return; }
    ED = { id: null, doc_type: newType, client: S.pendingClient || null, objet: '', tva_enabled: s.tva_default, tva_rate: s.tva_rate, validity_days: s.validity_days,
      conditions: newType === 'facture' ? '' : s.conditions, notes: '', show_legal: newType === 'facture' || s.prefs[newType + '_show_legal'] !== false,
      payment_method: newType === 'facture' ? s.prefs.payment_method : '', payment_days: newType === 'facture' ? s.prefs.payment_days : '',
      options: [emptyOption()], cur: 0, dirty: false, issued: false };
  }
  S.pendingClient = null;
  ED.tva_rate = s.tva_rate;
  ED.cols = await edColumns(ED.doc_type);
  renderEditor();
}
function renderEditor() {
  const e = ED;
  const s = S.settings; const ifu = s.tva_regime === 'ifu'; const fac = e.doc_type === 'facture';
  const title = e.id ? (e.number ? 'Modifier ' + e.number : t(DOC[e.doc_type]) + ' · brouillon') : t(DOC[e.doc_type]) + ' · nouveau';
  const methods = (s.prefs.payment_methods || []).concat(e.payment_method && !(s.prefs.payment_methods || []).includes(e.payment_method) ? [e.payment_method] : []);
  shell('#/', `<div class="top"><button class="ib" data-back aria-label="Retour">${ic('back')}</button><h1>${esc(title)}</h1></div>
    ${e.issued ? `<div class="banner info">${ic('info')}<div>Ce document a déjà été envoyé au client. En enregistrant, une <b>nouvelle version</b> sera créée avec le même numéro ; l'ancienne version reste consultable${e.status === 'accepted' ? ' et le devis repassera à « Envoyé » quand la nouvelle version sera envoyée' : ''}.</div></div>` : ''}
    <div class="sec">Client · <span class="ar">الزبون</span></div>
    <div class="card client-card" id="cl"></div>
    <div class="sec">Objet</div>
    <input class="in" id="objet" maxlength="200" placeholder="Ex. : Installation de 4 caméras — villa" value="${esc(e.objet)}">
    <div class="sec"><span>${esc(t('Articles'))}</span><span class="grow"></span>${fac ? '' : `<button class="btn link sm" data-addopt>${ic('plus')} Option</button>`}</div>
    <div id="opts"></div>
    <div class="card" id="optcard"></div>
    <div id="tot"></div>
    <div class="sec">Plus d'options</div>
    <div class="card pad">
      ${ifu ? '<div class="note" style="margin-bottom:14px">Régime IFU : pas de TVA (mention « Non assujetti à la TVA » sur le document).</div>'
        : `<label class="switch" style="margin-bottom:14px"><input type="checkbox" id="tva" ${e.tva_enabled ? 'checked' : ''}> <span>Appliquer la TVA (${String(e.tva_rate).replace('.', ',')} %)</span></label>`}
      ${e.doc_type !== 'facture' ? `<label class="switch" style="margin-bottom:14px"><input type="checkbox" id="legal" ${e.show_legal ? 'checked' : ''}> <span>Afficher les informations légales de l'entreprise (RC, NIF, NIS, ART, RIB)</span></label>` : '<div class="note" style="margin-bottom:14px">Les informations légales de l\'entreprise figurent toujours sur ce document.</div>'}
      <div class="grid2"><label class="f"><span>Mode de paiement${fac ? ' *' : ''}</span><select class="in" id="pmeth">${fac ? '' : '<option value="">Non indiqué</option>'}${methods.map((k) => `<option value="${k}" ${e.payment_method === k ? 'selected' : ''}>${esc(PAY[k] || k)}</option>`).join('')}</select></label>
        <label class="f"><span>${fac ? 'Délai d\'encaissement (jours) → échéance' : 'Délai de paiement (jours, facultatif)'}</span><input class="in" id="pdays" inputmode="numeric" value="${esc(e.payment_days)}"></label></div>
      ${fac ? '' : `<label class="f"><span>Validité (jours)</span><input class="in" id="vdays" inputmode="numeric" value="${esc(e.validity_days)}" style="max-width:140px"></label>`}
      <label class="f"><span>Conditions (imprimées sur le devis)</span><textarea class="in" id="cond" rows="4">${esc(e.conditions)}</textarea></label>
      <label class="f" style="margin:0"><span>Remarques (facultatif)</span><textarea class="in" id="notes" rows="2">${esc(e.notes)}</textarea></label>
      ${e.options.some((o) => o.lines.some((l) => l.product_id)) ? `<button class="btn sm" data-refresh style="margin-top:12px">${ic('refresh')} Reprendre les prix actuels du catalogue</button>` : ''}
    </div>
    <div class="sticky"><button class="btn" data-save>Enregistrer</button><button class="btn pri" data-preview>${ic('doc')} Aperçu et envoi</button></div>`);
  renderClient(); renderOptTabs(); renderOption(); renderTotals();
  const v = $('#view');
  v.addEventListener('input', (ev) => {
    const tg = ev.target; e.dirty = true;
    if (tg.id === 'objet') e.objet = tg.value;
    else if (tg.id === 'cond') e.conditions = tg.value;
    else if (tg.id === 'notes') e.notes = tg.value;
    else if (tg.id === 'vdays') e.validity_days = tg.value;
    else if (tg.id === 'pdays') e.payment_days = tg.value;
    else if (tg.dataset.x) { const i = +tg.closest('[data-i]').dataset.i; const l = e.options[e.cur].lines[i]; if (tg.dataset.x === 'ref') l.ref = tg.value; else { l.extra = l.extra || {}; l.extra[tg.dataset.x] = tg.value; } }
    else if (tg.id === 'otitle') e.options[e.cur].title = tg.value;
    else if (tg.id === 'dval') { e.options[e.cur].discount_value = tg.value; renderTotals(); }
    else if (tg.dataset.f) {
      const i = +tg.closest('[data-i]').dataset.i; const l = e.options[e.cur].lines[i];
      l[tg.dataset.f] = tg.value;
      if (tg.dataset.f === 'qty' || tg.dataset.f === 'price') { updLine(i); renderTotals(); }
    }
  });
  v.addEventListener('change', (ev) => {
    const tg = ev.target;
    if (tg.id === 'tva') { e.tva_enabled = tg.checked; e.dirty = true; renderTotals(); }
    if (tg.id === 'legal') { e.show_legal = tg.checked; e.dirty = true; }
    if (tg.id === 'pmeth') { e.payment_method = tg.value; e.dirty = true; renderTotals(); }
    if (tg.dataset.f === 'unit') { e.options[e.cur].lines[+tg.closest('[data-i]').dataset.i].unit = tg.value; e.dirty = true; }
  });
  v.addEventListener('click', async (ev) => {
    const b = ev.target.closest('button,[data-act]'); if (!b) return;
    const o = e.options[e.cur];
    if (b.dataset.back !== undefined) return leaveEditor(e.id ? '#/q/' + e.id : '#/');
    if (b.dataset.client !== undefined) return pickClient();
    if (b.dataset.addopt !== undefined) {
      if (e.options.length >= 6) return toast('6 options au maximum', true);
      e.options.push(emptyOption()); e.cur = e.options.length - 1; e.dirty = true;
      renderOptTabs(); renderOption(); renderTotals(); return;
    }
    if (b.dataset.tab !== undefined) { e.cur = +b.dataset.tab; renderOptTabs(); renderOption(); renderTotals(); return; }
    if (b.dataset.delopt !== undefined) {
      if (!(await confirmBox('Supprimer cette option ?', 'L\'option ' + String.fromCharCode(65 + e.cur) + ' et ses lignes seront retirées du devis.', 'Supprimer', true))) return;
      e.options.splice(e.cur, 1); e.cur = 0; e.dirty = true;
      renderOptTabs(); renderOption(); renderTotals(); return;
    }
    if (b.dataset.cat !== undefined) return pickProducts();
    if (b.dataset.pack !== undefined) return pickPack();
    if (b.dataset.free !== undefined) { o.lines.push({ product_id: null, name: '', ref: '', extra: {}, unit: 'u', qty: '1', price: '' }); e.dirty = true; renderOption(); renderTotals(); $$('#optcard .name').pop()?.focus(); return; }
    if (b.dataset.dt !== undefined) { o.discount_type = b.dataset.dt; if (o.discount_type === 'none') o.discount_value = ''; e.dirty = true; renderOption(); renderTotals(); if (o.discount_type !== 'none') $('#dval')?.focus(); return; }
    const li = b.closest('[data-i]');
    if (li) {
      const i = +li.dataset.i; const l = o.lines[i];
      if (b.dataset.inc !== undefined || b.dataset.dec !== undefined) {
        const q = Number(String(l.qty).replace(',', '.')) || 0;
        const nq = b.dataset.inc !== undefined ? Math.floor(q) + 1 : Math.max(1, Math.ceil(q) - 1);
        l.qty = String(nq); $('[data-f=qty]', li).value = l.qty; e.dirty = true; updLine(i); renderTotals(); return;
      }
      if (b.dataset.del !== undefined) { o.lines.splice(i, 1); e.dirty = true; renderOption(); renderTotals(); return; }
      if (b.dataset.tocat !== undefined) return saveLineToCatalogue(i);
    }
    if (b.dataset.refresh !== undefined) {
      const c = await catalogue(true); let n = 0;
      for (const op of e.options) for (const l of op.lines) {
        const p = c.products.find((x) => x.id === l.product_id);
        if (p && Number(String(l.price).replace(',', '.')) !== Number(p.price)) { l.price = Number(p.price).toFixed(2).replace('.', ','); n++; }
      }
      e.dirty = true; renderOption(); renderTotals(); toast(n ? n + ' prix mis à jour' : 'Les prix sont déjà à jour'); return;
    }
    if (b.dataset.save !== undefined) { const q = await saveQuote(); if (q) { toast('Devis enregistré'); ED = edFromQuote(q); ED.tva_rate = S.settings.tva_rate; renderEditor(); history.replaceState(null, '', '#/q/' + q.id + '/edit'); } return; }
    if (b.dataset.preview !== undefined) { const q = await saveQuote(); if (q) { await releaseLock(); location.hash = '#/q/' + q.id; } }
  });
}
function renderClient() {
  const c = ED.client;
  $('#cl').innerHTML = c ? `<div class="avatar">${esc(initials(c.name))}</div><div class="l"><div class="t"><bdi>${esc(c.name)}</bdi></div>
      <div class="m">${esc([c.phone, c.city].filter(Boolean).join(' · ') || 'Sans téléphone')}</div></div><button class="btn sm" data-client>Changer</button>`
    : `<div class="avatar">${ic('user')}</div><div class="l"><div class="t">Aucun client</div><div class="m">Choisissez ou créez le client</div></div><button class="btn pri sm" data-client>Choisir</button>`;
}
function renderOptTabs() {
  const e = ED;
  $('#opts').innerHTML = e.options.length > 1 ? `<div class="otabs">${e.options.map((o, i) => `<button class="otab ${i === e.cur ? 'on' : ''}" data-tab="${i}">Option ${String.fromCharCode(65 + i)}</button>`).join('')}</div>` : '';
}
function lineHtml(l, i) {
  const c = lineCents(l.qty, l.price);
  return `<div class="line" data-i="${i}">
    <input class="name" data-f="name" value="${esc(l.name)}" placeholder="Désignation" maxlength="200" aria-label="Désignation">
    <div class="row" style="gap:2px">${l.product_id ? '' : `<button class="ib ghost" data-tocat title="Ajouter au catalogue" aria-label="Ajouter au catalogue">${ic('box')}</button>`}<button class="ib ghost del" data-del aria-label="Supprimer la ligne">${ic('trash')}</button></div>
    ${(ED.cols || []).length ? `<div class="xcols">${ED.cols.map((c) => `<label><small>${esc(c.label)}</small><input data-x="${c.id}" value="${esc(c.id === 'ref' ? l.ref : l.extra?.[c.id])}" maxlength="${c.id === 'ref' ? 40 : 80}"></label>`).join('')}</div>` : ''}
    <div class="ctl">
      <label class="price"><input data-f="price" inputmode="decimal" value="${esc(l.price)}" placeholder="0,00" aria-label="Prix unitaire HT"><small>DA</small></label>
      <select class="unit" data-f="unit" aria-label="Unité">${UNITS.map(([k, lab]) => `<option value="${k}" ${l.unit === k ? 'selected' : ''}>${lab}</option>`).join('')}</select>
      <div class="qty"><button data-dec aria-label="Moins">${ic('minus')}</button><input data-f="qty" inputmode="decimal" value="${esc(l.qty)}" aria-label="Quantité"><button data-inc aria-label="Plus">${ic('plus')}</button></div>
      <div class="ltotal ${c === 0n ? 'free' : ''}" data-lt>${c === null ? '<span class="muted">—</span>' : c === 0n ? 'Offert' : da(c)}</div>
    </div></div>`;
}
function updLine(i) {
  const l = ED.options[ED.cur].lines[i]; const el = $(`#optcard [data-i="${i}"] [data-lt]`); if (!el) return;
  const c = lineCents(l.qty, l.price);
  el.className = 'ltotal' + (c === 0n ? ' free' : ''); el.innerHTML = c === null ? '<span class="muted">—</span>' : c === 0n ? 'Offert' : da(c);
}
function renderOption() {
  const e = ED; const o = e.options[e.cur];
  $('#optcard').innerHTML = `${e.options.length > 1 ? `<div class="row" style="padding:14px 16px 0"><input class="in grow" id="otitle" value="${esc(o.title)}" placeholder="Titre de l'option ${String.fromCharCode(65 + e.cur)}" maxlength="120" style="height:42px"><button class="btn sm danger" data-delopt>${ic('trash')}</button></div>` : ''}
    <div class="lines">${o.lines.length ? o.lines.map(lineHtml).join('') : `<div class="empty" style="padding:24px 16px">Aucun article. Ajoutez depuis le catalogue, un pack ou une ligne libre.</div>`}</div>
    <div class="addbar"><button class="btn" data-cat>${ic('grid')} Du catalogue</button><button class="btn" data-pack>${ic('layers')} Ajouter un pack</button><button class="btn" data-free>${ic('pen')} Ligne libre</button></div>
    <div class="disc"><span style="font-weight:600">Remise</span><div class="seg">${[['none', 'Aucune'], ['pct', '%'], ['amount', 'DA']].map(([k, l]) => `<button data-dt="${k}" class="${o.discount_type === k ? 'on' : ''}">${l}</button>`).join('')}</div>
      ${o.discount_type !== 'none' ? `<label class="price"><input id="dval" inputmode="decimal" value="${esc(o.discount_value)}" placeholder="0"><small>${o.discount_type === 'pct' ? '%' : 'DA'}</small></label>` : ''}</div>`;
}
function renderTotals() {
  const e = ED; const o = e.options[e.cur]; const tvaOn = e.tva_enabled && S.settings.tva_regime !== 'ifu'; const tg = calcOption(o, tvaOn, e.tva_rate);
  const tim = e.doc_type === 'facture' && e.payment_method === 'especes' ? timbreCents(tg.ttc, S.settings.prefs.timbre) : 0n;
  $('#tot').innerHTML = `<div class="totals" aria-live="polite">
    ${e.options.length > 1 ? `<div class="tr"><span>Option ${String.fromCharCode(65 + e.cur)}</span><b></b></div>` : ''}
    <div class="tr"><span>Total HT</span><b>${da(tg.ht)}</b></div>
    ${o.discount_type !== 'none' ? `<div class="tr"><span>Remise${o.discount_type === 'pct' && !tg.discErr ? ' (' + esc(o.discount_value || 0) + ' %)' : ''}</span><b>${tg.discErr ? `<span style="color:#FFB4B8">${esc(tg.discErr)}</span>` : '− ' + da(tg.disc)}</b></div><div class="tr"><span>Total HT net</span><b>${da(tg.net)}</b></div>` : ''}
    <div class="tr"><span>TVA ${tvaOn ? String(e.tva_rate).replace('.', ',') + ' %' : '(non appliquée)'}</span><b>${da(tg.tva)}</b></div>
    ${tim > 0n ? `<div class="tr"><span>Total TTC</span><b>${da(tg.ttc)}</b></div><div class="tr"><span>Droit de timbre (espèces)</span><b>${da(tim)}</b></div>` : ''}
    <div class="ttc"><span>${tim > 0n ? 'Net à payer' : 'Total ' + (tvaOn ? 'TTC' : 'à payer')}</span><b>${da(tg.ttc + tim)}</b></div>
    ${tg.bad ? '<div class="words">Une quantité ou un prix est invalide : corrigez la ligne marquée « — ».</div>' : ''}</div>`;
}
function edPayload() {
  const e = ED;
  return { id: e.id || undefined, doc_type: e.doc_type, base_n: e.id ? e.base_n : undefined, client_id: e.client?.id, objet: e.objet, tva_enabled: e.tva_enabled,
    validity_days: e.validity_days, conditions: e.conditions, notes: e.notes,
    show_legal: e.show_legal, payment_method: e.payment_method || null, payment_days: String(e.payment_days ?? '').trim() || null,
    options: e.options.map((o) => ({ title: o.title, discount_type: o.discount_type, discount_value: o.discount_type === 'none' ? 0 : String(o.discount_value || '0').replace(',', '.'),
      lines: o.lines.map((l) => ({ product_id: l.product_id || null, name: l.name, ref: l.ref || null, extra: l.extra || {}, unit: l.unit, qty: String(l.qty).replace(',', '.').replace(/\s/g, ''), price: String(l.price || '0').replace(',', '.').replace(/[\s ]/g, '') })) })) };
}
let saving = false;
async function saveQuote() {
  const e = ED; if (saving) return null;
  if (!e.client) { toast('Choisissez d\'abord le client', true); pickClient(); return null; }
  if (e.options.every((o) => !o.lines.length)) { toast('Ajoutez au moins un article', true); return null; }
  saving = true;
  try { const q = await rpc('quote_save', edPayload()); e.dirty = false; return q; } catch (err) { fail(err); return null; } finally { saving = false; }
}
async function releaseLock() { clearInterval(lockTimer); if (ED?.id) await rpc('quote_lock', { id: ED.id, release: true }).catch(() => undefined); }
async function leaveEditor(to) {
  if (ED?.dirty && !(await confirmBox('Quitter sans enregistrer ?', 'Les modifications non enregistrées seront perdues.', 'Quitter', true))) return;
  await releaseLock(); ED = null; location.hash = to;
}
async function saveLineToCatalogue(i) {
  if (!can('catalog.edit')) return toast('Vous n\'avez pas l\'autorisation de modifier le catalogue', true);
  const l = ED.options[ED.cur].lines[i];
  if (!l.name.trim() || parseDec(l.price || '', 2) === null) return toast('Renseignez la désignation et le prix', true);
  const c = await catalogue();
  const s = sheet('Ajouter au catalogue', `<p class="note" style="margin-top:0"><bdi>${esc(l.name)}</bdi> · ${esc(l.price)} DA / ${unitLabel(l.unit)}</p>
    <label class="f"><span>Catégorie</span><select class="in" data-cat><option value="">Sans catégorie</option>${c.categories.map((x) => `<option value="${x.id}">${esc(x.name)}</option>`).join('')}</select></label>`,
    `<button class="btn" data-x>Annuler</button><button class="btn pri" data-ok>Ajouter</button>`);
  s.$('[data-ok]').onclick = async () => {
    try {
      const p = await rpc('product_save', { name: l.name, unit: l.unit, price: String(l.price).replace(',', '.'), category_id: s.$('[data-cat]').value || null });
      l.product_id = p.id; S.catalogue = null; s.close(); renderOption(); toast('Ajouté au catalogue');
    } catch (err) { fail(err); }
  };
}

// ---------------------------------------------------------------- sélecteur de client
async function pickClient(onPick) {
  const s = sheet('Choisir le client', `<div class="search">${ic('search')}<input type="search" data-q placeholder="Nom, téléphone, ville"></div>
    <button class="btn block" data-newc style="margin-bottom:12px">${ic('plus')} Nouveau client</button><div data-l><div class="empty"><span class="spin"></span></div></div>`);
  const pick = (c) => { s.close(); if (onPick) onPick(c); else { ED.client = c; ED.dirty = true; renderClient(); } };
  const load = async () => {
    try {
      const l = await rpc('clients_list', { q: s.$('[data-q]').value });
      s.$('[data-l]').innerHTML = l.length ? l.map((c, i) => `<div class="pi" data-i="${i}"><div class="avatar">${esc(initials(c.name))}</div><div class="l"><div class="t"><bdi>${esc(c.name)}</bdi></div><div class="m">${esc([c.phone, c.city].filter(Boolean).join(' · '))}</div></div>${ic('chev')}</div>`).join('')
        : '<div class="empty">Aucun client trouvé</div>';
      s.$$('[data-i]').forEach((el) => { el.onclick = () => pick(l[+el.dataset.i]); });
    } catch (e) { fail(e); }
  };
  let tmr; s.$('[data-q]').oninput = () => { clearTimeout(tmr); tmr = setTimeout(load, 200); };
  s.$('[data-newc]').onclick = () => { s.close(); clientForm(null, (c) => pick(c)); };
  load();
}
function clientForm(c, onSaved) {
  c = c || {};
  const f = (k, l, attrs = '') => `<label class="f"><span>${l}</span><input class="in" name="${k}" value="${esc(c[k])}" ${attrs}></label>`;
  const s = sheet(c.id ? 'Modifier le client' : 'Nouveau client', `<form data-f>${f('name', 'Nom ou raison sociale *', 'required maxlength="120"')}
    <div class="grid2">${f('phone', 'Téléphone', 'inputmode="tel" placeholder="0555 12 34 56"')}${f('city', 'Ville / Commune')}</div>
    ${f('address', 'Adresse')}${f('email', 'E-mail', 'type="email"')}
    <div class="grid2">${f('rc', 'RC (entreprise)')}${f('nif', 'NIF (entreprise)')}</div>
    <div class="grid2">${f('nis', 'NIS (entreprise)')}${f('art', 'Article d\'imposition (entreprise)')}</div>
    <label class="f"><span>Notes internes</span><textarea class="in" name="notes" rows="2">${esc(c.notes)}</textarea></label></form>`,
  `${c.id ? `<button class="btn" data-arch>${c.archived ? 'Désarchiver' : 'Archiver'}</button>` : '<button class="btn" data-x>Annuler</button>'}<button class="btn pri" data-ok>Enregistrer</button>`);
  const save = async (extra = {}) => {
    const d = Object.fromEntries(new FormData(s.$('[data-f]')));
    try { const r = await rpc('client_save', { ...d, id: c.id, ...extra }); s.close(); toast('Client enregistré'); onSaved?.(r); } catch (e) { fail(e); }
  };
  s.$('[data-ok]').onclick = () => save();
  if (s.$('[data-arch]')) s.$('[data-arch]').onclick = () => save({ archived: !c.archived });
  s.$('[name=name]').focus();
}

// ---------------------------------------------------------------- sélecteur d'articles (catalogue)
async function pickProducts() {
  const c = await catalogue(true);
  const sel = new Map(); let cat = 'all';
  const s = sheet('Catalogue', `<div class="search">${ic('search')}<input type="search" data-q placeholder="Rechercher un article ou une référence"></div>
    <div class="chips" data-cats></div><div data-l></div>`, `<button class="btn" data-x>Annuler</button><button class="btn pri" data-ok>Terminé (0)</button>`);
  s.$('[data-cats]').innerHTML = [['all', 'Tout'], ...c.categories.map((x) => [String(x.id), x.name])].map(([k, l]) => `<button class="chip ${k === cat ? 'on' : ''}" data-c="${k}">${esc(l)}</button>`).join('');
  const draw = () => {
    const q = s.$('[data-q]').value.toLowerCase().trim();
    const items = c.products.filter((p) => (cat === 'all' || String(p.category_id) === cat) && (!q || p.name.toLowerCase().includes(q) || (p.ref || '').toLowerCase().includes(q)));
    s.$('[data-l]').innerHTML = items.length ? items.map((p) => { const n = sel.get(p.id); return `<div class="pi ${n ? 'on' : ''}" data-p="${p.id}">
        <div class="ck">${n ? ic('check') : ''}</div><div class="l"><div class="t"><bdi>${esc(p.name)}</bdi></div><div class="m">${esc(p.ref || '')}${p.ref ? ' · ' : ''}${da(p.price)} / ${unitLabel(p.unit)}</div></div>
        ${n ? `<div class="qty" data-stop><button data-d aria-label="Moins">${ic('minus')}</button><input value="${n}" readonly aria-label="Quantité"><button data-u aria-label="Plus">${ic('plus')}</button></div>` : `<div class="p">${da(p.price)}</div>`}</div>`; }).join('')
      : '<div class="empty">Aucun article. L\'administrateur ajoute les articles dans l\'onglet Catalogue.</div>';
    const tot = [...sel.values()].reduce((a, b) => a + b, 0);
    s.$('[data-ok]').textContent = `Terminé (${sel.size})`; s.$('[data-ok]').title = tot + ' unité(s)';
  };
  s.$('[data-cats]').onclick = (e) => { const b = e.target.closest('[data-c]'); if (!b) return; cat = b.dataset.c; s.$$('[data-c]').forEach((x) => x.classList.toggle('on', x === b)); draw(); };
  s.$('[data-q]').oninput = draw;
  s.$('[data-l]').onclick = (e) => {
    const row = e.target.closest('[data-p]'); if (!row) return; const id = +row.dataset.p;
    if (e.target.closest('[data-u]')) sel.set(id, sel.get(id) + 1);
    else if (e.target.closest('[data-d]')) { const n = sel.get(id) - 1; if (n <= 0) sel.delete(id); else sel.set(id, n); }
    else if (e.target.closest('[data-stop]')) return;
    else if (sel.has(id)) sel.delete(id); else sel.set(id, 1);
    draw();
  };
  s.$('[data-ok]').onclick = () => {
    const o = ED.options[ED.cur];
    for (const [id, n] of sel) addProduct(o, c.products.find((p) => p.id === id), n);
    if (sel.size) { ED.dirty = true; toast(sel.size + ' article(s) ajouté(s)'); }
    s.close(); renderOption(); renderTotals();
  };
  draw();
}
// même article ajouté deux fois : la quantité augmente
function addProduct(o, p, n) {
  const ex = o.lines.find((l) => l.product_id === p.id);
  if (ex) { const q = Number(String(ex.qty).replace(',', '.')) || 0; ex.qty = fmtQty(q + Number(n)); return; }
  o.lines.push({ product_id: p.id, name: p.name, ref: p.ref || '', extra: {}, unit: p.unit, qty: fmtQty(n), price: Number(p.price).toFixed(2).replace('.', ',') });
}
async function pickPack() {
  const c = await catalogue(true);
  const s = sheet('Ajouter un pack', c.packs.length ? c.packs.map((k, i) => `<div class="pi" data-k="${i}"><div class="avatar">${ic('layers')}</div>
      <div class="l"><div class="t"><bdi>${esc(k.name)}</bdi></div><div class="m">${k.items.length} article(s)${k.description ? ' · ' + esc(k.description) : ''}</div></div><div class="p">${da(k.total)}</div></div>`).join('')
    : '<div class="empty">Aucun pack. L\'administrateur crée les packs dans l\'onglet Catalogue.</div>');
  s.$$('[data-k]').forEach((el) => {
    el.onclick = () => {
      const k = c.packs[+el.dataset.k]; const o = ED.options[ED.cur];
      for (const it of k.items) if (!it.archived) addProduct(o, { id: it.product_id, name: it.name, ref: it.ref, unit: it.unit, price: it.price }, it.qty);
      ED.dirty = true; s.close(); renderOption(); renderTotals(); toast('Pack « ' + k.name + ' » ajouté : les lignes restent modifiables');
    };
  });
}

// ================================================================== aperçu et envoi
async function viewQuote(id, n) {
  shell('#/', `<div class="empty"><span class="spin"></span></div>`);
  let q;
  try { q = await rpc('quote_get', { id, n }); } catch (e) { fail(e); location.hash = '#/'; return; }
  const v = q.version; const many = v.options.length > 1;
  const acc = q.accepted_option ? v.options.find((o) => o.id === q.accepted_option) : null;
  const old = !q.is_current;
  $('#view').innerHTML = `<div class="top"><button class="ib" data-back aria-label="Retour">${ic('back')}</button>
      <div style="flex:1;min-width:0"><div class="sub">${esc(t(DOC[q.doc_type]))} · ${q.number ? esc(q.number) : esc(t('Brouillon'))}${v.n > 1 || q.versions.length > 1 ? ' · Version ' + v.n : ''}</div><h1><bdi>${esc(q.client.name)}</bdi></h1></div>${q.pay && q.status === 'sent' ? payBadge(q.pay.state) : badge(q.status, q.doc_type)}</div>
    ${q.converted ? `<div class="banner ok">${ic('convert')}<div>Transformé en facture <a href="#/q/${q.converted.id}"><b>${esc(q.converted.number || '')}</b></a> : ce document est en lecture seule.</div></div>` : ''}
    ${q.source ? `<div class="banner info">${ic('info')}<div>Facture établie à partir ${q.source.doc_type === 'proforma' ? 'de la proforma' : 'du devis'} <a href="#/q/${q.source.id}"><b>${esc(q.source.number || '')}</b></a>.</div></div>` : ''}
    ${q.locked_by ? `<div class="banner warn">${ic('clock')}<div>En cours de modification par <b>${esc(q.locked_by)}</b>.</div></div>` : ''}
    ${old ? `<div class="banner warn">${ic('clock')}<div>Ancienne version (lecture seule). <a href="#/q/${q.id}">Voir la version actuelle</a></div></div>` : ''}
    ${!old && q.can.discard_version ? `<div class="banner info">${ic('info')}<div>Version ${v.n} en préparation : elle sera envoyée au client à la prochaine génération du PDF. La version ${q.issued_n} reste la version envoyée.</div></div>` : ''}
    ${q.status === 'cancelled' ? `<div class="banner bad">${ic('ban')}<div>Annulé le ${fdate(q.cancelled_at)} : <bdi>${esc(q.cancel_reason)}</bdi></div></div>` : ''}
    ${acc ? `<div class="banner ok">${ic('ok')}<div>Accepté le ${fdate(q.accepted_at)}${many ? ' : option ' + acc.label + (acc.title ? ' (' + esc(acc.title) + ')' : '') : ''} · ${da(acc.ttc)}</div></div>` : ''}
    ${!v.issued_at && !old && !q.number ? `<div class="banner info">${ic('info')}<div>Brouillon : le numéro sera attribué au téléchargement du PDF ou à l'envoi.${q.doc_type === 'facture' ? ' Une facture émise ne se modifie plus.' : ''}</div></div>` : ''}
    ${q.can.convert && !old ? `<button class="btn pri block conv" data-convert>${ic('convert')} ${esc(t('Transformer en facture'))}</button>` : ''}
    ${q.pay ? `<div class="card pad paycard"><div class="pay3"><div><small>Net à payer</small><b>${da(q.pay.total)}</b></div><div><small>${esc(t('Total payé'))}</small><b class="okc">${da(q.pay.paid)}</b></div><div><small>${esc(t('Reste'))}</small><b class="${Number(q.pay.remaining) > 0 ? 'badc' : 'okc'}">${da(q.pay.remaining)}</b></div></div>
      <div class="bar"><span style="width:${Math.min(100, Number(q.pay.total) ? Math.round(Number(q.pay.paid) * 100 / Number(q.pay.total)) : 0)}%"></span></div>
      <div class="note">${esc(t('Échéance'))} : <b>${q.pay.due_date ? fdate(q.pay.due_date) : '—'}</b>${q.pay.days_late ? ` · <span class="badc">en retard de ${q.pay.days_late} jour(s)</span>` : ''} · ${esc(PAY[v.payment_method] || '')}</div>
      ${q.payments.length ? `<div class="sec">${esc(t('Paiements'))}</div>${q.payments.map((y) => `<div class="kv ${y.cancelled_at ? 'cx' : ''}"><span>${fdate(y.paid_on)} · ${esc(PAY[y.method] || y.method)}${y.reference ? ' · ' + esc(y.reference) : ''}${y.cancelled_at ? ' · annulé : ' + esc(y.cancel_reason) : ''}</span><span><b>${da(y.amount)}</b>${!y.cancelled_at && q.can.pay ? ` <button class="btn sm link" data-paycancel="${y.id}">Annuler</button>` : ''}</span></div>`).join('')}` : ''}
      ${q.can.pay && Number(q.pay.remaining) > 0 ? `<button class="btn pri block" data-pay style="margin-top:12px">${ic('plus')} ${esc(t('Enregistrer un paiement'))}</button>` : ''}</div>` : ''}
    <div class="actions">
      <button class="btn dark" data-pdf>${ic('download')} ${esc(t('Télécharger PDF'))}</button>
      <button class="btn wa" data-wa>${ic('send')} ${esc(t('Envoyer WhatsApp'))}</button>
    </div>
    <div class="prev card" id="prev"><div class="empty"><span class="spin"></span></div></div>
    <div class="sec">Actions</div>
    <div class="card pad menu">
      ${q.can.edit && !old ? `<button class="btn" data-edit>${ic('edit')} Modifier${v.issued_at ? ' (nouvelle version)' : ''}</button>` : ''}
      ${q.can.accept && !old ? `<button class="btn" data-accept style="color:var(--ok)">${ic('ok')} Marquer accepté</button>` : ''}
      ${q.can.refuse && !old ? `<button class="btn" data-refuse style="color:var(--bad)">${ic('no')} Marquer refusé</button>` : ''}
      ${q.status === 'expired' && !old ? `<div class="note">Devis expiré : « Modifier » permet de le prolonger avec une nouvelle version et une nouvelle date de validité.</div>` : ''}
      ${['devis', 'proforma', 'facture'].some((k) => can(k + '.edit')) && q.can.see_amounts ? `<button class="btn" data-dup>${ic('copy')} Dupliquer (nouveau document)</button>` : ''}
      ${q.versions.length > 1 ? `<button class="btn" data-hist>${ic('clock')} Historique des versions (${q.versions.length})</button>` : ''}
      ${q.can.discard_version && !old ? `<button class="btn" data-discard>${ic('x')} Abandonner la version ${v.n}</button>` : ''}
      ${q.can.reopen && !old ? `<button class="btn" data-reopen>${ic('refresh')} Remettre à « Envoyé »</button>` : ''}
      ${q.can.delete ? `<button class="btn danger" data-del>${ic('trash')} Supprimer le brouillon</button>` : ''}
      ${q.can.cancel ? `<button class="btn danger" data-cancel>${ic('ban')} Annuler ${q.doc_type === 'facture' ? 'la facture' : 'le document'}</button>` : ''}
    </div>
    <div class="note" style="margin:12px 4px">Créé le ${fdt(q.created_at)} par <bdi>${esc(q.created_by_name)}</bdi>${q.sent_at ? ' · envoyé le ' + fdt(q.sent_at) : ''}</div>`;
  loadPreview(id, n);
  const run = async (fn, args, msg) => { try { await rpc(fn, args); if (msg) toast(msg); viewQuote(id); } catch (e) { fail(e); } };
  $('#view').onclick = async (ev) => {
    const b = ev.target.closest('button'); if (!b) return;
    if (b.dataset.back !== undefined) location.hash = '#/';
    else if (b.dataset.pdf !== undefined) { const r = await getPdf(q, n); if (r) { saveBlob(r.blob, r.name); if (!n) viewQuote(id); } }
    else if (b.dataset.wa !== undefined) sendWhatsApp(q, n);
    else if (b.dataset.edit !== undefined) location.hash = '#/q/' + id + '/edit';
    else if (b.dataset.accept !== undefined) acceptQuote(q);
    else if (b.dataset.refuse !== undefined) { if (await confirmBox('Marquer refusé ?', 'Le client a refusé ce devis.', 'Marquer refusé', true)) run('quote_refuse', { id }, 'Devis marqué refusé'); }
    else if (b.dataset.reopen !== undefined) { if (await confirmBox('Remettre à « Envoyé » ?', 'À utiliser en cas d\'erreur de saisie de l\'acceptation ou du refus.', 'Confirmer')) run('quote_reopen', { id }, 'Devis remis à « Envoyé »'); }
    else if (b.dataset.discard !== undefined) { if (await confirmBox('Abandonner la nouvelle version ?', 'Les modifications de la version ' + v.n + ' seront perdues ; la version ' + q.issued_n + ' reste en vigueur.', 'Abandonner', true)) run('quote_discard_version', { id }, 'Version abandonnée'); }
    else if (b.dataset.del !== undefined) { if (await confirmBox('Supprimer ce brouillon ?', 'Ce brouillon n\'a jamais été envoyé : il sera supprimé définitivement.', 'Supprimer', true)) { try { await rpc('quote_delete', { id }); toast('Brouillon supprimé'); location.hash = '#/'; } catch (e) { fail(e); } } }
    else if (b.dataset.convert !== undefined) convertQuote(q);
    else if (b.dataset.pay !== undefined) addPayment(q);
    else if (b.dataset.paycancel !== undefined) { const r = await promptBox('Annuler ce paiement', 'Motif (le paiement reste visible, barré)', { okLabel: 'Annuler le paiement', danger: true, min: 3 }); if (r) run('payment_cancel', { id: +b.dataset.paycancel, reason: r }, 'Paiement annulé'); }
    else if (b.dataset.cancel !== undefined) { const r = await promptBox('Annuler ' + q.number, 'Motif de l\'annulation', { okLabel: 'Annuler le devis', danger: true, min: 3 }); if (r) run('quote_cancel', { id, reason: r }, 'Devis annulé (conservé dans l\'historique)'); }
    else if (b.dataset.hist !== undefined) {
      const s = sheet('Historique des versions', q.versions.slice().reverse().map((x) => `<a class="pi" href="#/q/${id}${x.n === q.versions.length ? '' : '/v/' + x.n}" style="text-decoration:none;color:inherit">
        <div class="avatar">V${x.n}</div><div class="l"><div class="t">Version ${x.n}${x.n === v.n ? ' (affichée)' : ''}</div><div class="m">${x.issued_at ? 'Envoyée le ' + fdt(x.issued_at) : 'Non envoyée'}</div></div>${ic('chev')}</a>`).join(''));
      s.$$('a').forEach((a) => { a.onclick = () => s.close(); });
    }
    else if (b.dataset.dup !== undefined) {
      const types = ['devis', 'proforma', 'facture'].filter((k) => can(k + '.edit') && !(k === 'facture' && v.options.length > 1));
      const s = sheet('Dupliquer', `<p class="note" style="margin-top:0">Un nouveau brouillon est créé avec le même contenu. Il recevra son propre numéro à l'envoi.</p>
        <label class="f"><span>Type du nouveau document</span><select class="in" data-ty>${types.map((k) => `<option value="${k}" ${k === q.doc_type ? 'selected' : ''}>${esc(t(DOC[k]))}</option>`).join('')}</select></label>
        <div class="card client-card" style="margin-bottom:12px"><div class="avatar">${esc(initials(q.client.name))}</div><div class="l"><div class="t" data-cn><bdi>${esc(q.client.name)}</bdi></div><div class="m">Client du nouveau devis</div></div><button class="btn sm" data-ch>Changer</button></div>
        <label class="switch"><input type="checkbox" data-up> <span>Reprendre les prix actuels du catalogue</span></label>`,
      `<button class="btn" data-x>Annuler</button><button class="btn pri" data-ok>Dupliquer</button>`);
      let cid = q.client.id;
      s.$('[data-ch]').onclick = () => pickClient((c) => { cid = c.id; s.$('[data-cn]').innerHTML = `<bdi>${esc(c.name)}</bdi>`; });
      s.$('[data-ok]').onclick = async () => { try { const r = await rpc('quote_duplicate', { id, client_id: cid, update_prices: s.$('[data-up]').checked, doc_type: s.$('[data-ty]').value }); s.close(); toast('Devis dupliqué'); location.hash = '#/q/' + r.id + '/edit'; } catch (e) { fail(e); } };
    }
  };
}
async function loadPreview(id, n) {
  const box = $('#prev'); if (!box) return;
  try {
    const r = await http('GET', `/api/quotes/${id}/html${n ? '?n=' + n : ''}`, undefined, { blob: true });
    const html = await r.text();
    box.innerHTML = '';
    const f = document.createElement('iframe');
    f.setAttribute('sandbox', 'allow-same-origin'); f.title = 'Aperçu du devis';
    f.srcdoc = html; box.appendChild(f);
    const fit = () => {
      const w = box.clientWidth; const sc = Math.min(1, w / 794);
      const h = f.contentDocument?.documentElement?.scrollHeight || 1123;
      f.style.height = h + 'px'; f.style.transform = `scale(${sc})`; box.style.height = Math.ceil(h * sc) + 'px';
    };
    f.onload = () => { fit(); setTimeout(fit, 300); };
    window.addEventListener('resize', fit, { passive: true });
  } catch (e) { box.innerHTML = `<div class="empty">${esc(e.message)}</div>`; }
}
async function getPdf(q, n) {
  if (!n && !q.version.issued_at) {
    const msg = q.number ? `La version ${q.version.n} sera figée et considérée comme envoyée au client.`
      : `Le document recevra son numéro définitif (${esc(S.settings?.next_numbers?.[q.doc_type] || '…')}) et passera à « ${q.doc_type === 'facture' ? 'Émise' : 'Envoyé'} ». Il ne pourra plus être supprimé, seulement annulé.${q.doc_type === 'facture' ? ' Une facture émise ne se modifie plus.' : ''}`;
    if (!(await confirmBox('Générer le PDF ?', msg, 'Générer le PDF'))) return null;
  }
  toast('Création du PDF…');
  try {
    const r = await http('POST', `/api/quotes/${q.id}/pdf${n ? '?n=' + n : ''}`, {}, { blob: true });
    const cd = r.headers.get('content-disposition') || ''; const name = (/filename="([^"]+)"/.exec(cd) || [])[1] || 'devis.pdf';
    const blob = await r.blob(); S.settings = null; await settings();
    return { blob, name };
  } catch (e) { fail(e); return null; }
}
function saveBlob(blob, name) {
  const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name;
  document.body.appendChild(a); a.click(); setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 4000);
  toast('PDF téléchargé : ' + name);
}
const waPhone = (p) => { let d = String(p || '').replace(/\D/g, ''); if (d.startsWith('00')) d = d.slice(2); if (d.startsWith('0')) d = '213' + d.slice(1); return d.length >= 9 ? d : ''; };
async function sendWhatsApp(q, n) {
  const r = await getPdf(q, n); if (!r) return;
  const fresh = await rpc('quote_get', { id: q.id, n });
  const v = fresh.version; const many = v.options.length > 1;
  const co = S.settings?.company?.name || '';
  const word = { devis: 'notre devis', proforma: 'notre facture proforma', facture: 'notre facture' }[fresh.doc_type];
  const text = `Bonjour ${fresh.client.name},\nVeuillez trouver ci-joint ${word} N° ${fresh.number}${v.objet ? ' — ' + v.objet : ''}.\n`
    + (many ? v.options.map((o) => `Option ${o.label}${o.title ? ' (' + o.title + ')' : ''} : ${da(o.net ?? o.ttc)}`).join('\n') : `Montant : ${da(v.options[0].net ?? v.options[0].ttc)}${v.tva_enabled ? ' TTC' : ''}`)
    + (fresh.doc_type === 'facture' ? (v.due_date ? `\nÉchéance : ${fdate(v.due_date)}.` : '') : `\nValable jusqu'au ${fdate(v.valid_until)}.`) + `\nCordialement${co ? ',\n' + co : '.'}`;
  const file = new File([r.blob], r.name, { type: 'application/pdf' });
  // Android / iPhone en HTTPS : partage direct du fichier PDF (choisir WhatsApp dans la liste)
  if (navigator.canShare && navigator.canShare({ files: [file] })) {
    try { await navigator.share({ files: [file], text, title: r.name }); viewQuote(q.id, n); return; } catch (e) { if (e.name === 'AbortError') { viewQuote(q.id, n); return; } }
  }
  // Sinon : le PDF est téléchargé, WhatsApp s'ouvre avec le message prêt ; joindre le PDF téléchargé dans la conversation
  saveBlob(r.blob, r.name);
  const ph = waPhone(fresh.client.phone);
  const s = sheet('Envoyer par WhatsApp', `<div class="banner info">${ic('info')}<div>Le PDF <b>${esc(r.name)}</b> vient d'être téléchargé. WhatsApp va s'ouvrir avec le message prêt : <b>joignez-y le PDF</b> (trombone → Document).</div></div>
    ${ph ? '' : '<div class="banner warn">Ce client n\'a pas de numéro de téléphone : choisissez le contact dans WhatsApp.</div>'}
    <label class="f"><span>Message</span><textarea class="in" rows="7" data-t>${esc(text)}</textarea></label>`,
  `<button class="btn" data-x>Fermer</button><a class="btn pri" data-go target="_blank" rel="noopener">${ic('send')} Ouvrir WhatsApp</a>`, { onClose: () => viewQuote(q.id, n) });
  const upd = () => { s.$('[data-go]').href = `https://wa.me/${ph}?text=${encodeURIComponent(s.$('[data-t]').value)}`; };
  s.$('[data-t]').oninput = upd; upd();
}
async function acceptQuote(q) {
  const v = q.version;
  if (v.options.length === 1) {
    if (await confirmBox('Marquer accepté ?', `Le client accepte le devis ${esc(q.number)} (${da(v.options[0].ttc)}).`, 'Marquer accepté')) {
      try { await rpc('quote_accept', { id: q.id }); toast('Devis accepté'); viewQuote(q.id); } catch (e) { fail(e); }
    }
    return;
  }
  const s = sheet('Quelle option le client a-t-il choisie ?', v.options.map((o) => `<div class="pi" data-o="${o.id}"><div class="avatar">${o.label}</div><div class="l"><div class="t">Option ${o.label}</div><div class="m"><bdi>${esc(o.title || '')}</bdi></div></div><div class="p">${da(o.ttc)}</div></div>`).join('')
    + '<p class="note">Seule l\'option choisie compte dans « Acceptés ce mois ».</p>');
  s.$$('[data-o]').forEach((el) => { el.onclick = async () => { try { await rpc('quote_accept', { id: q.id, option_id: +el.dataset.o }); s.close(); toast('Devis accepté'); viewQuote(q.id); } catch (e) { fail(e); } }; });
}

// ---------------------------------------------------------------- transformer en facture / paiements
function convertQuote(q) {
  const v = q.version; const s = S.settings; const many = v.options.length > 1 && !q.accepted_option;
  const methods = s.prefs.payment_methods || ['especes', 'cheque', 'virement', 'versement'];
  const sh = sheet(t('Transformer en facture'), `<p class="note" style="margin-top:0">Une facture est créée avec <b>son propre numéro</b> (${esc(s.next_numbers?.facture || '')}), le même client, les mêmes lignes et les mêmes montants. Les informations légales de l'entreprise y figurent obligatoirement. Ce ${q.doc_type === 'proforma' ? 'document' : 'devis'} reste lié et passe en lecture seule.</p>
    ${many ? `<div class="sec">Option retenue par le client</div>${v.options.map((o, i) => `<label class="pi"><input type="radio" name="opt" value="${o.id}" ${i === 0 ? 'checked' : ''}><div class="l"><div class="t">Option ${o.label}</div><div class="m"><bdi>${esc(o.title || '')}</bdi></div></div><div class="p">${da(o.ttc)}</div></label>`).join('')}` : ''}
    <div class="grid2"><label class="f"><span>Mode de paiement</span><select class="in" data-pm>${methods.map((k) => `<option value="${k}" ${(v.payment_method || s.prefs.payment_method) === k ? 'selected' : ''}>${esc(PAY[k] || k)}</option>`).join('')}</select></label>
    <label class="f"><span>Délai d'encaissement (jours)</span><input class="in" data-pd inputmode="numeric" value="${esc(v.payment_days ?? s.prefs.payment_days)}"></label></div>
    <p class="note" data-tim></p>`,
  `<button class="btn" data-x>${esc(t('Annuler'))}</button><button class="btn pri" data-ok>${esc(t('Transformer en facture'))}</button>`);
  const upd = () => { sh.$('[data-tim]').textContent = sh.$('[data-pm]').value === 'especes' ? 'Paiement en espèces : le droit de timbre sera ajouté au net à payer.' : ''; };
  sh.$('[data-pm]').onchange = upd; upd();
  sh.$('[data-ok]').onclick = async () => {
    const opt = sh.$('input[name=opt]:checked');
    try {
      const f = await rpc('quote_convert', { id: q.id, option_id: opt ? +opt.value : undefined, payment_method: sh.$('[data-pm]').value, payment_days: sh.$('[data-pd]').value });
      sh.close(); S.settings = null; await settings(); toast('Facture ' + f.number + ' créée'); location.hash = '#/q/' + f.id;
    } catch (e) { fail(e); }
  };
}
function addPayment(q) {
  const methods = S.settings.prefs.payment_methods || ['especes', 'cheque', 'virement', 'versement'];
  const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Africa/Algiers' });
  const sh = sheet(t('Enregistrer un paiement'), `<div class="kv"><span>${esc(t('Reste'))}</span><b>${da(q.pay.remaining)}</b></div>
    <div class="grid2" style="margin-top:12px"><label class="f"><span>Montant (DA) *</span><input class="in" data-a inputmode="decimal" value="${esc(String(Number(q.pay.remaining).toFixed(2)).replace('.', ','))}"></label>
    <label class="f"><span>Date</span><input class="in" data-d type="date" max="${today}" value="${today}"></label></div>
    <div class="grid2"><label class="f"><span>Mode</span><select class="in" data-m>${methods.map((k) => `<option value="${k}" ${q.version.payment_method === k ? 'selected' : ''}>${esc(PAY[k] || k)}</option>`).join('')}</select></label>
    <label class="f"><span>Référence (n° de chèque, virement…)</span><input class="in" data-r maxlength="80"></label></div>
    <label class="f"><span>Note</span><input class="in" data-n maxlength="300"></label>`,
  `<button class="btn" data-x>${esc(t('Annuler'))}</button><button class="btn pri" data-ok>${esc(t('Enregistrer'))}</button>`);
  sh.$('[data-ok]').onclick = async () => {
    try {
      await rpc('payment_add', { quote_id: q.id, amount: sh.$('[data-a]').value.replace(/[\s  ]/g, '').replace(',', '.'), paid_on: sh.$('[data-d]').value, method: sh.$('[data-m]').value, reference: sh.$('[data-r]').value, note: sh.$('[data-n]').value });
      sh.close(); toast('Paiement enregistré'); viewQuote(q.id);
    } catch (e) { fail(e); }
  };
}

// ================================================================== suivi des factures
const SV = { filter: 'open', q: '' };
async function viewSuivi() {
  if (!can('see.suivi')) { location.hash = '#/'; return; }
  shell('#/suivi', `${companyBar()}<div class="top"><h1>${esc(t('Suivi'))} · ${esc(t('Factures'))}</h1></div>
    <div class="stats three" id="stats"></div>
    <div class="search">${ic('search')}<input type="search" id="q" placeholder="Client, numéro, téléphone" value="${esc(SV.q)}" aria-label="${esc(t('Rechercher'))}"></div>
    <div class="chips" id="chips">${[['open', 'À encaisser'], ['overdue', 'En retard'], ['partial', 'Partielles'], ['unpaid', 'Non payée'], ['paid', 'Payées'], ['all', 'Toutes']].map(([k, l]) => `<button class="chip ${SV.filter === k ? 'on' : ''}" data-f="${k}">${esc(t(l))}</button>`).join('')}</div>
    <div class="list" id="list"><div class="empty"><span class="spin"></span></div></div>`, true);
  bindCompanyBar();
  $('#chips').onclick = (e) => { const b = e.target.closest('[data-f]'); if (!b) return; SV.filter = b.dataset.f; $$('#chips .chip').forEach((c) => c.classList.toggle('on', c === b)); load(); };
  let tm; $('#q').oninput = (e) => { SV.q = e.target.value; clearTimeout(tm); tm = setTimeout(load, 250); };
  async function load() {
    try {
      const r = await rpc('suivi_list', { filter: SV.filter, q: SV.q });
      const st = r.stats;
      $('#stats').innerHTML = `<div class="card stat dark"><div class="k">${esc(t('Reste à encaisser'))}</div><div class="v sm">${da(st.remaining)}</div><div class="s">${st.open_count} facture(s) ouverte(s)</div></div>
        <div class="card stat ${st.overdue_count ? 'alert' : ''}"><div class="k">${esc(t('En retard'))}</div><div class="v sm">${st.overdue_count}</div><div class="s">${da(st.overdue_amount)}</div></div>
        <div class="card stat"><div class="k">${esc(t('Encaissé ce mois'))}</div><div class="v sm">${da(st.month_collected)}</div><div class="s">paiements non annulés</div></div>`;
      $('#list').innerHTML = r.items.length ? r.items.map((f) => `<a class="card qi" href="#/q/${f.id}">
          <div class="avatar t-facture">F</div>
          <div class="l"><div class="num">${esc(f.number)} · ${esc(t('Échéance'))} ${f.due_date ? fdate(f.due_date) : '—'}${f.days_late ? ` · <span class="badc">+${f.days_late} j</span>` : ''}</div>
            <div class="t"><bdi>${esc(f.client)}</bdi></div>
            <div class="bar sm"><span style="width:${Math.min(100, Number(f.total) ? Math.round(Number(f.paid) * 100 / Number(f.total)) : 0)}%"></span></div></div>
          <div class="r"><div class="amt">${da(f.remaining)}</div><div class="num">sur ${da(f.total)}</div><div style="margin-top:4px">${payBadge(f.state)}</div></div></a>`).join('')
        : `<div class="empty">${ic('wallet')}<div>Aucune facture ici.</div></div>`;
    } catch (e) { fail(e); $('#list').innerHTML = `<div class="empty">${esc(e.message)}</div>`; }
  }
  load();
}

// ================================================================== clients
async function viewClients() {
  shell('#/clients', `${companyBar()}<div class="top"><h1>${esc(t('Clients'))}</h1>${can('clients.edit') ? `<button class="btn pri" data-new>${ic('plus')} ${esc(t('Nouveau'))}</button>` : ''}</div>
    ${!S.settings.sharing.clients ? '<div class="note" style="margin:-8px 0 10px">Clients de cette entreprise uniquement (partage désactivé dans les réglages).</div>' : ''}
    <div class="search">${ic('search')}<input type="search" id="q" placeholder="Nom, téléphone, ville" aria-label="Rechercher"></div>
    <div class="chips"><button class="chip on" data-a="0">Actifs</button><button class="chip" data-a="1">Archivés</button></div>
    <div class="list" id="list"></div>`, true);
  let arch = false; let rows = [];
  const load = async () => {
    try {
      rows = await rpc('clients_list', { q: $('#q').value, archived: arch });
      $('#list').innerHTML = rows.length ? rows.map((c, i) => `<div class="card qi" data-i="${i}"><div class="avatar">${esc(initials(c.name))}</div>
        <div class="l"><div class="t"><bdi>${esc(c.name)}</bdi></div><div class="m">${esc([c.phone, c.city].filter(Boolean).join(' · ') || '—')}</div></div>
        <div class="r"><div class="num">${c.quotes} devis</div></div></div>`).join('') : `<div class="empty">${ic('users')}<div>Aucun client</div></div>`;
    } catch (e) { fail(e); }
  };
  bindCompanyBar();
  if ($('[data-new]')) $('[data-new]').onclick = () => clientForm(null, load);
  let tmr; $('#q').oninput = () => { clearTimeout(tmr); tmr = setTimeout(load, 200); };
  $('.chips').onclick = (e) => { const b = e.target.closest('[data-a]'); if (!b) return; arch = b.dataset.a === '1'; $$('.chips .chip').forEach((x) => x.classList.toggle('on', x === b)); load(); };
  $('#list').onclick = async (e) => {
    const el = e.target.closest('[data-i]'); if (!el) return; const c = rows[+el.dataset.i];
    const full = await rpc('client_get', { id: c.id }); const ql = await rpc('quotes_list', { client_id: c.id, filter: 'all_inc' });
    const s = sheet(c.name, `<div class="card pad" style="margin-bottom:12px">${[['Téléphone', full.phone], ['Ville', full.city], ['Adresse', full.address], ['E-mail', full.email], ['RC', full.rc], ['NIF', full.nif], ['NIS', full.nis], ['ART', full.art], ['Notes', full.notes]].filter(([, v]) => v).map(([k, v]) => `<div class="kv"><span>${k}</span><bdi>${esc(v)}</bdi></div>`).join('') || '<div class="note">Aucune information complémentaire</div>'}</div>
      <div class="row" style="margin-bottom:12px"><button class="btn grow" data-ed>${ic('edit')} Modifier</button><button class="btn pri grow" data-nq>${ic('plus')} Nouveau devis</button>${full.phone ? `<a class="btn" href="tel:${esc(full.phone.replace(/\s/g, ''))}" aria-label="Appeler">${ic('phone')}</a>` : ''}</div>
      <div class="sec">Devis du client</div><div class="list">${ql.items.length ? ql.items.map((q) => `<a class="card qi" href="#/q/${q.id}"><div class="l"><div class="num">${esc(t(DOC_SHORT[q.doc_type]))} · ${esc(q.number || 'Brouillon')}</div><div class="m"><bdi>${esc(q.objet || '—')}</bdi></div></div><div class="r"><div class="amt">${q.ttc != null ? da(q.ttc) : ''}</div>${badge(q.status, q.doc_type)}</div></a>`).join('') : '<div class="note">Aucun devis</div>'}</div>`);
    s.$$('a.qi').forEach((a) => { a.onclick = () => s.close(); });
    s.$('[data-ed]').onclick = () => { if (!can('clients.edit')) return toast('Modification des clients non autorisée', true); s.close(); clientForm(full, load); };
    s.$('[data-nq]').onclick = () => { s.close(); S.pendingClient = full; newDocument(); };
  };
  load();
}

// ================================================================== catalogue
async function viewCatalogue() {
  const admin = can('catalog.edit') && can('see.amounts');
  shell('#/catalogue', `${companyBar()}<div class="top"><h1>${esc(t('Catalogue'))}</h1>${admin ? `<button class="btn pri" data-new>${ic('plus')} Article</button>` : ''}</div>
    <div class="chips" id="tabs"><button class="chip on" data-t="p">Articles</button><button class="chip" data-t="k">Packs</button>${admin ? '<button class="chip" data-t="c">Catégories</button><button class="chip" data-t="a">Archivés</button>' : ''}</div>
    ${!S.settings.sharing.catalog ? '<div class="note" style="margin:-8px 0 10px">Catalogue de cette entreprise uniquement (partage désactivé dans les réglages).</div>' : ''}
    <div id="cbody"></div>`, true);
  bindCompanyBar();
  let tab = 'p'; let c;
  const draw = async (force = true) => {
    c = await catalogue(force);
    const all = admin && tab === 'a' ? await rpc('catalogue_get', { all: true }) : null;
    const catName = (id) => c.categories.find((x) => x.id === id)?.name || 'Sans catégorie';
    let h = '';
    if (tab === 'p') {
      h = `<div class="search">${ic('search')}<input type="search" id="q" placeholder="Rechercher" aria-label="Rechercher"></div><div id="pl"></div>`;
    } else if (tab === 'k') {
      h = (admin ? `<button class="btn block" data-newk style="margin-bottom:12px">${ic('plus')} Nouveau pack</button>` : '') + (c.packs.length ? `<div class="list">${c.packs.map((k, i) => `<div class="card qi" data-k="${i}"><div class="avatar">${ic('layers')}</div><div class="l"><div class="t"><bdi>${esc(k.name)}</bdi></div><div class="m">${k.items.map((it) => fmtQty(it.qty) + ' × ' + esc(it.name)).join(' · ')}</div></div><div class="r amt">${da(k.total)}</div></div>`).join('')}</div>` : '<div class="empty">Aucun pack</div>');
    } else if (tab === 'c') {
      h = `<div class="row" style="margin-bottom:12px"><input class="in grow" id="cn" placeholder="Nouvelle catégorie" maxlength="60"><button class="btn pri" data-addc>${ic('plus')} Ajouter</button></div>
        <div class="card">${c.categories.map((x) => `<div class="kv" style="padding:12px 16px"><bdi>${esc(x.name)}</bdi><span><button class="btn sm" data-rc="${x.id}">Renommer</button> <button class="btn sm" data-ac="${x.id}">Archiver</button></span></div>`).join('') || '<div class="empty">Aucune catégorie</div>'}</div>`;
    } else if (tab === 'a') {
      const ap = all.products.filter((p) => p.archived); const ac = all.categories.filter((x) => x.archived); const ak = all.packs.filter((k) => k.archived);
      h = `<div class="note" style="margin-bottom:8px">Les éléments archivés n'apparaissent plus dans les nouveaux devis. Les anciens devis gardent leur copie.</div>
        <div class="card">${[...ap.map((p) => `<div class="kv" style="padding:12px 16px"><span><bdi>${esc(p.name)}</bdi> · ${da(p.price)}</span><button class="btn sm" data-unp="${p.id}">Restaurer</button></div>`),
        ...ac.map((x) => `<div class="kv" style="padding:12px 16px"><span>Catégorie : <bdi>${esc(x.name)}</bdi></span><button class="btn sm" data-unc="${x.id}">Restaurer</button></div>`),
        ...ak.map((k) => `<div class="kv" style="padding:12px 16px"><span>Pack : <bdi>${esc(k.name)}</bdi></span><button class="btn sm" data-unk="${k.id}">Restaurer</button></div>`)].join('') || '<div class="empty">Rien d\'archivé</div>'}</div>`;
      c._all = all;
    }
    $('#cbody').innerHTML = h;
    if (tab === 'p') {
      const list = () => {
        const q = ($('#q').value || '').toLowerCase();
        const groups = new Map();
        for (const p of c.products.filter((x) => !q || x.name.toLowerCase().includes(q) || (x.ref || '').toLowerCase().includes(q))) {
          const k = catName(p.category_id); if (!groups.has(k)) groups.set(k, []); groups.get(k).push(p);
        }
        $('#pl').innerHTML = groups.size ? [...groups].map(([g, ps]) => `<div class="sec">${esc(g)}</div><div class="card">${ps.map((p) => `<div class="pi" style="border:0;border-bottom:1px solid #EDF1F6;border-radius:0;margin:0" data-p="${p.id}"><div class="l"><div class="t"><bdi>${esc(p.name)}</bdi></div><div class="m">${esc(p.ref || '')}${p.ref ? ' · ' : ''}${unitLabel(p.unit)}</div></div><div class="p">${da(p.price)}</div>${admin ? ic('chev') : ''}</div>`).join('')}</div>`).join('')
          : `<div class="empty">${ic('box')}<div>Aucun article${admin ? '. Ajoutez vos articles et vos prix avec « Article ».' : ''}</div></div>`;
      };
      $('#q').oninput = list; list();
    }
  };
  $('#tabs').onclick = (e) => { const b = e.target.closest('[data-t]'); if (!b) return; tab = b.dataset.t; $$('#tabs .chip').forEach((x) => x.classList.toggle('on', x === b)); draw(false); };
  $('#view').addEventListener('click', async (e) => {
    const b = e.target.closest('[data-new],[data-p],[data-newk],[data-k],[data-addc],[data-rc],[data-ac],[data-unp],[data-unc],[data-unk]'); if (!b) return;
    try {
      if (b.dataset.new !== undefined) productForm(null, c, () => draw());
      else if (b.dataset.p && admin) productForm(c.products.find((p) => p.id === +b.dataset.p), c, () => draw());
      else if (b.dataset.newk !== undefined) packForm(null, c, () => draw());
      else if (b.dataset.k !== undefined && admin) packForm(c.packs[+b.dataset.k], c, () => draw());
      else if (b.dataset.addc !== undefined) { await rpc('category_save', { name: $('#cn').value }); toast('Catégorie ajoutée'); draw(); }
      else if (b.dataset.rc) { const x = c.categories.find((y) => y.id === +b.dataset.rc); const n = await promptBox('Renommer la catégorie', 'Nom', { value: x.name, min: 2 }); if (n) { await rpc('category_save', { id: x.id, name: n }); draw(); } }
      else if (b.dataset.ac) { const x = c.categories.find((y) => y.id === +b.dataset.ac); await rpc('category_save', { id: x.id, name: x.name, archived: true }); toast('Catégorie archivée'); draw(); }
      else if (b.dataset.unp) { const p = c._all.products.find((y) => y.id === +b.dataset.unp); await rpc('product_save', { ...p, archived: false }); toast('Article restauré'); draw(); }
      else if (b.dataset.unc) { const x = c._all.categories.find((y) => y.id === +b.dataset.unc); await rpc('category_save', { id: x.id, name: x.name, archived: false }); draw(); }
      else if (b.dataset.unk) { const k = c._all.packs.find((y) => y.id === +b.dataset.unk); await rpc('pack_save', { id: k.id, name: k.name, description: k.description, archived: false }); draw(); }
    } catch (err) { fail(err); }
  });
  draw();
}
function productForm(p, c, done) {
  p = p || { unit: 'u' };
  const s = sheet(p.id ? 'Modifier l\'article' : 'Nouvel article', `<form data-f>
    <label class="f"><span>Désignation *</span><input class="in" name="name" value="${esc(p.name)}" maxlength="160" required></label>
    <div class="grid2"><label class="f"><span>Prix de vente HT (DA) *</span><input class="in" name="price" inputmode="decimal" value="${p.price != null ? esc(String(Number(p.price)).replace('.', ',')) : ''}"></label>
    <label class="f"><span>Unité</span><select class="in" name="unit">${UNITS.map(([k, lab]) => `<option value="${k}" ${p.unit === k ? 'selected' : ''}>${lab}</option>`).join('')}</select></label></div>
    <div class="grid2"><label class="f"><span>Catégorie</span><select class="in" name="category_id"><option value="">Sans catégorie</option>${c.categories.map((x) => `<option value="${x.id}" ${p.category_id === x.id ? 'selected' : ''}>${esc(x.name)}</option>`).join('')}</select></label>
    <label class="f"><span>Référence</span><input class="in" name="ref" value="${esc(p.ref)}" maxlength="40"></label></div>
    <label class="f"><span>Description (interne)</span><textarea class="in" name="description" rows="2">${esc(p.description)}</textarea></label>
    ${p.id ? '<p class="note">Changer le prix ne modifie pas les devis déjà faits.</p>' : ''}</form>`,
  `${p.id ? '<button class="btn danger" data-arch>Archiver</button>' : '<button class="btn" data-x>Annuler</button>'}<button class="btn pri" data-ok>Enregistrer</button>`);
  const save = async (extra = {}) => {
    const d = Object.fromEntries(new FormData(s.$('[data-f]')));
    try { await rpc('product_save', { ...d, price: String(d.price).replace(',', '.').replace(/\s/g, ''), category_id: d.category_id || null, id: p.id, ...extra }); S.catalogue = null; s.close(); toast(extra.archived ? 'Article archivé' : 'Article enregistré'); done(); } catch (e) { fail(e); }
  };
  s.$('[data-ok]').onclick = () => save();
  if (s.$('[data-arch]')) s.$('[data-arch]').onclick = () => save({ archived: true });
}
function packForm(k, c, done) {
  k = k || { name: '', description: '', items: [] };
  const items = k.items.map((it) => ({ product_id: it.product_id, qty: fmtQty(it.qty) }));
  const s = sheet(k.id ? 'Modifier le pack' : 'Nouveau pack', `<label class="f"><span>Nom du pack *</span><input class="in" data-n value="${esc(k.name)}" maxlength="120"></label>
    <label class="f"><span>Description</span><input class="in" data-d value="${esc(k.description)}" maxlength="500"></label>
    <div class="sec">Articles du pack</div><div class="card" data-items></div>
    <label class="f" style="margin-top:12px"><span>Ajouter un article</span><select class="in" data-add><option value="">Choisir…</option>${c.products.map((p) => `<option value="${p.id}">${esc(p.name)} — ${da(p.price)}</option>`).join('')}</select></label>
    <div class="note" data-tot></div>`,
  `${k.id ? '<button class="btn danger" data-arch>Archiver</button>' : '<button class="btn" data-x>Annuler</button>'}<button class="btn pri" data-ok>Enregistrer</button>`);
  const draw = () => {
    s.$('[data-items]').innerHTML = items.length ? items.map((it, i) => { const p = c.products.find((x) => x.id === it.product_id); return `<div class="kv" style="padding:10px 14px;align-items:center"><bdi style="flex:1">${esc(p?.name || '?')}</bdi>
      <input class="in" style="width:80px;height:40px" data-q="${i}" inputmode="decimal" value="${esc(it.qty)}"><button class="ib ghost" data-r="${i}" aria-label="Retirer">${ic('trash')}</button></div>`; }).join('') : '<div class="empty" style="padding:16px">Aucun article</div>';
    let tot = 0n; for (const it of items) { const p = c.products.find((x) => x.id === it.product_id); const lc = p ? lineCents(it.qty, String(p.price)) : null; if (lc !== null) tot += lc; }
    s.$('[data-tot]').textContent = 'Total HT du pack (prix actuels) : ' + da(tot);
  };
  s.$('[data-add]').onchange = (e) => { const id = +e.target.value; if (!id) return; const ex = items.find((x) => x.product_id === id); if (ex) ex.qty = fmtQty(Number(String(ex.qty).replace(',', '.')) + 1); else items.push({ product_id: id, qty: '1' }); e.target.value = ''; draw(); };
  s.$('[data-items]').oninput = (e) => { if (e.target.dataset.q !== undefined) { items[+e.target.dataset.q].qty = e.target.value; } };
  s.$('[data-items]').onchange = draw;
  s.$('[data-items]').onclick = (e) => { const b = e.target.closest('[data-r]'); if (b) { items.splice(+b.dataset.r, 1); draw(); } };
  const save = async (extra = {}) => {
    try { await rpc('pack_save', { id: k.id, name: s.$('[data-n]').value, description: s.$('[data-d]').value, items: items.map((it) => ({ product_id: it.product_id, qty: String(it.qty).replace(',', '.') })), ...extra }); S.catalogue = null; s.close(); toast('Pack enregistré'); done(); } catch (e) { fail(e); }
  };
  s.$('[data-ok]').onclick = () => save();
  if (s.$('[data-arch]')) s.$('[data-arch]').onclick = () => save({ archived: true });
  draw();
}

// ================================================================== réglages (organisés comme Wakala Pro : recherche + groupes)
// [clé, libellé, mots-clés de recherche, condition d'affichage]
const SET_GROUPS = [
  ['account', 'user', 'Mon compte', [
    ['profile', 'Profil', 'nom compte utilisateur rôle déconnexion', () => true],
    ['lang', 'Langue', 'langue arabe français anglais', () => true],
    ['password', 'Mot de passe', 'mot de passe sécurité', () => true],
    ['theme', 'Apparence', 'thème couleurs apparence sombre', () => true]]],
  ['company', 'building', 'Entreprises', [
    ['companies', 'Entreprises', 'entreprise société ajouter deuxième', () => can('settings.edit')],
    ['info', 'Informations', 'nom adresse rc nif nis art forme juridique capital rib banque téléphone', () => can('settings.edit')],
    ['logo', 'Logo', 'logo image marque', () => can('settings.edit')],
    ['layout', 'Mise en page', 'mise en page colonnes désignation ordre largeur blocs facture devis proforma texte cachet signature', () => can('settings.edit')],
    ['numbering', 'Numérotation', 'numéro préfixe numérotation départ', () => can('settings.edit')],
    ['sharing', 'Partage', 'partager clients catalogue séparés', () => isAdmin()]]],
  ['finance', 'wallet', 'Finances', [
    ['tva', 'TVA / IFU', 'tva ifu taux régime', () => can('settings.edit')],
    ['quotes', 'Devis et conditions', 'validité conditions devis bon légales', () => can('settings.edit')],
    ['payment', 'Paiement', 'paiement espèces chèque virement délai encaissement échéance', () => can('settings.edit')],
    ['timbre', 'Droit de timbre', 'timbre espèces barème', () => can('settings.edit')]]],
  ['security', 'shield', 'Sécurité et sauvegardes', [
    ['users', 'Utilisateurs et permissions', 'utilisateurs employés permissions droits modèles comptable technicien', () => can('users.edit')],
    ['backups', 'Sauvegardes', 'sauvegarde restauration drive', () => can('backup')],
    ['audit', 'Journal', 'journal historique opérations', () => isAdmin()]]],
  ['connect', 'refresh', 'Connexion et mises à jour', [
    ['server', 'Adresses du serveur', 'adresse serveur réseau poste connexion', () => can('settings.edit')],
    ['updates', 'Mises à jour', 'mise à jour version', () => isAdmin()]]],
];
const THEMES = [
  ['classique', 'Classique', 'Marine et bleu (par défaut)', ['#0B2340', '#1769D2', '#F3F6FA', '#D9AA3B']],
  ['royal', 'Royal — bleu et or', 'Couleurs seulement', ['#14213D', '#2747A8', '#F2F4F9', '#D9AA3B']],
  ['emeraude', 'Émeraude — vert et or', 'Couleurs seulement', ['#0F3B2E', '#11845B', '#F1F6F3', '#D9AA3B']],
  ['bordeaux', 'Bordeaux — rouge et or', 'Couleurs seulement', ['#4A1020', '#9B2341', '#F8F3F4', '#D9AA3B']],
  ['minimal', 'Minimal pro', 'Blanc, sobre', ['#111827', '#111827', '#FFFFFF', '#9CA3AF']],
  ['bento', 'Bento clair', 'Clair, cartes arrondies', ['#1E3A8A', '#2563EB', '#EEF2F7', '#16A34A']],
  ['nuit', 'Nuit — sombre et or', 'Sombre', ['#070C16', '#4C8DF0', '#0B1220', '#D9AA3B']],
  ['verre', 'Verre premium', 'Sombre, verre et or', ['#0E1726', '#D9AA3B', '#1B2A40', '#F2CB6A']],
];
async function viewSettings(sec) {
  const s = await settings(true);
  const groups = SET_GROUPS.map(([k, i, l, items]) => [k, i, l, items.filter((x) => x[3]())]).filter((g) => g[3].length);
  const all = groups.flatMap((g) => g[3]);
  if (!sec || !all.some((x) => x[0] === sec)) sec = 'profile';
  shell('#/settings', `${companyBar()}<div class="top"><h1>${esc(t('Réglages'))}</h1></div>
    <div class="card pad setnav">
      <div class="search" style="max-width:420px">${ic('search')}<input type="search" id="sq" placeholder="${esc(t('Rechercher un réglage…'))}" aria-label="${esc(t('Rechercher un réglage…'))}"></div>
      <div class="setgroups">${groups.map(([k, i, l, items]) => `<div class="sg" data-g="${k}"><div class="sgh">${ic(i)} ${esc(t(l))}</div><div class="sgc">${items.map(([id, lab, kw]) => `<a class="chip ${id === sec ? 'on' : ''}" href="#/settings/${id}" data-kw="${esc((lab + ' ' + t(lab) + ' ' + kw).toLowerCase())}">${esc(t(lab))}</a>`).join('')}</div></div>`).join('')}</div>
    </div>
    <div id="panel" class="setpanel"><div class="empty"><span class="spin"></span></div></div>`, true);
  bindCompanyBar();
  $('#sq').oninput = (e) => {
    const q = e.target.value.toLowerCase().trim();
    $$('.setgroups .chip').forEach((c) => { c.style.display = !q || c.dataset.kw.includes(q) ? '' : 'none'; });
    $$('.setgroups .sg').forEach((g) => { g.style.display = [...g.querySelectorAll('.chip')].some((c) => c.style.display !== 'none') ? '' : 'none'; });
  };
  $('#sq').onkeydown = (e) => { if (e.key === 'Enter') { const c = $$('.setgroups .chip').find((x) => x.style.display !== 'none'); if (c) location.hash = c.getAttribute('href'); } };
  const panel = $('#panel');
  const title = all.find((x) => x[0] === sec)[1];
  const card = (inner) => `<h2 class="ph">${esc(t(title))}${['info', 'logo', 'layout', 'numbering', 'tva', 'quotes', 'payment', 'timbre'].includes(sec) ? ` <small><bdi>${esc(s.company.name || '')}</bdi></small>` : ''}</h2><div class="card pad">${inner}</div>`;
  const reload = () => { S.settings = null; viewSettings(sec); };
  try { await (SECTIONS[sec] || SECTIONS.profile)(panel, s, card, reload); } catch (e) { panel.innerHTML = `<div class="empty">${esc(e.message)}</div>`; }
}
const fiv = (o, k, l, attrs = '') => `<label class="f"><span>${l}</span><input class="in" name="${k}" value="${esc(o[k] ?? '')}" ${attrs}></label>`;
const SECTIONS = {
  async profile(P, s, card) {
    const roles = S.me.role === 'admin' ? 'Administrateur' : 'Employé (permissions détaillées)';
    P.innerHTML = card(`<form id="pf"><div class="kv"><span>Identifiant</span><b>${esc(S.me.username)}</b></div><div class="kv"><span>Rôle</span><span>${esc(roles)}</span></div>
      <div class="kv"><span>Entreprises</span><span>${S.me.companies.map((c) => esc(c.name)).join(' · ')}</span></div>
      <label class="f" style="margin-top:12px"><span>Nom complet</span><input class="in" name="full_name" value="${esc(S.me.full_name)}" maxlength="80"></label>
      <div class="row"><button class="btn pri" type="submit">${esc(t('Enregistrer'))}</button><button type="button" class="btn danger" id="out">${ic('logout')} ${esc(t('Se déconnecter'))}</button></div></form>`);
    $('#pf').onsubmit = async (e) => { e.preventDefault(); try { S.me = await rpc('me_prefs', { full_name: new FormData(e.target).get('full_name') }); toast('Profil enregistré'); viewSettings('profile'); } catch (err) { fail(err); } };
    $('#out').onclick = () => { logout(); route(); };
  },
  async lang(P, s, card) {
    P.innerHTML = card(`<div class="seg big" id="lg">${[['ar', 'ع', 'العربية'], ['fr', 'FR', 'Français'], ['en', 'EN', 'English']].map(([k, a, l]) => `<button data-l="${k}" class="${getLang() === k ? 'on' : ''}" title="${l}">${a}</button>`).join('')}</div>
      <p class="note">Langue de l'interface pour votre compte. Les documents (devis, proforma, facture) restent en français. La traduction couvre les menus et les écrans principaux.</p>`);
    $('#lg').onclick = async (e) => { const b = e.target.closest('[data-l]'); if (!b) return; try { S.me = await rpc('me_prefs', { lang: b.dataset.l }); setLang(b.dataset.l); viewSettings('lang'); } catch (err) { fail(err); } };
  },
  async password(P, s, card) { P.innerHTML = card(`<p class="note" style="margin-top:0">8 caractères minimum, avec des lettres et des chiffres. Les autres sessions de ce compte seront déconnectées.</p><a class="btn pri" href="#/password-change">${ic('shield')} ${esc(t('Changer le mot de passe'))}</a>`); },
  async theme(P, s, card) {
    const local = localStorage.getItem('dv.theme'); const coTheme = s.prefs.theme || 'classique'; const cur = local || coTheme;
    P.innerHTML = card(`<p class="note" style="margin-top:0">Choisissez l'apparence sur ce poste. Sans choix, le poste suit l'apparence par défaut de l'entreprise (<b>${esc((THEMES.find((x) => x[0] === coTheme) || THEMES[0])[1])}</b>).</p>
      <div class="themes">${THEMES.map(([k, l, d, c]) => `<button class="theme ${cur === k ? 'on' : ''}" data-th="${k}"><span class="sw">${c.map((x) => `<i style="background:${x}"></i>`).join('')}</span><b>${esc(l)}</b><small>${esc(d)}</small></button>`).join('')}</div>
      <div class="row" style="margin-top:14px">${can('settings.edit') ? `<button class="btn" data-def>★ En faire l'apparence par défaut de l'entreprise</button>` : ''}${local ? '<button class="btn link" data-reset>Suivre l\'apparence de l\'entreprise</button>' : ''}</div>`);
    P.onclick = async (e) => {
      const b = e.target.closest('[data-th]');
      if (b) { localStorage.setItem('dv.theme', b.dataset.th); applyTheme(); viewSettings('theme'); return; }
      if (e.target.closest('[data-def]')) { try { await rpc('settings_set', { theme: cur }); S.me = null; S.settings = null; toast('Apparence par défaut de l\'entreprise enregistrée'); location.hash = '#/settings/theme'; route(); } catch (err) { fail(err); } }
      if (e.target.closest('[data-reset]')) { localStorage.removeItem('dv.theme'); applyTheme(); viewSettings('theme'); }
    };
  },
  async companies(P, s, card) {
    const l = await rpc('companies_list');
    P.innerHTML = card(`${l.map((c) => `<div class="kv" style="align-items:center"><div><b><bdi>${esc(c.name || 'Entreprise ' + c.id)}</bdi></b>${c.id === S.me.company_id ? ' <span class="badge b-sent">Entreprise de travail</span>' : ''}${c.archived ? ' <span class="badge b-cancelled">archivée</span>' : ''}<div class="note"><bdi>${esc(c.activity || '')}</bdi></div></div>
        <span class="row">${!c.archived && c.id !== S.me.company_id && S.me.companies.some((x) => x.id === c.id) ? `<button class="btn sm" data-use="${c.id}">Travailler sur celle-ci</button>` : ''}${isAdmin() ? `<button class="btn sm" data-arch="${c.id}">${c.archived ? 'Réactiver' : 'Archiver'}</button>` : ''}</span></div>`).join('')}
      ${isAdmin() ? `<button class="btn pri" data-add style="margin-top:12px">${ic('plus')} Ajouter une entreprise</button>` : ''}
      <p class="note">Chaque entreprise a ses propres informations légales (RC, NIF…), son logo, sa mise en page, sa numérotation et ses documents. Les clients et le catalogue sont partagés ou séparés selon le réglage « Partage ».</p>`);
    P.onclick = async (e) => {
      const u = e.target.closest('[data-use]'); const a = e.target.closest('[data-arch]');
      if (u) { setCompany(+u.dataset.use); location.hash = '#/settings/info'; route(); }
      if (a) { const c = l.find((x) => x.id === +a.dataset.arch); if (!c.archived && !(await confirmBox('Archiver ' + c.name + ' ?', 'Ses documents restent consultables par l\'administrateur ; elle n\'apparaît plus au choix de l\'entreprise.', 'Archiver', true))) return; try { await rpc('company_save', { id: c.id, name: c.name, archived: !c.archived }); S.me = null; toast('Enregistré'); location.hash = '#/settings/companies'; route(); } catch (err) { fail(err); } }
      if (e.target.closest('[data-add]')) {
        const n = await promptBox('Nouvelle entreprise', 'Nom de l\'entreprise', { okLabel: 'Créer', min: 2 });
        if (n) { try { const r = await rpc('company_save', { name: n }); S.me = null; setCompany(r.id); sessionStorage.setItem('dv.co.ok', '1'); toast('Entreprise créée : complétez ses informations'); location.hash = '#/settings/info'; route(); } catch (err) { fail(err); } }
      }
    };
  },
  async info(P, s, card, reload) {
    const c = s.company;
    P.innerHTML = card(`<form id="cof">${fiv(c, 'name', 'Nom de l\'entreprise *', 'required maxlength="200"')}${fiv(c, 'activity', 'Activité')}
      <div class="grid2">${fiv(c, 'forme', 'Forme juridique (SARL, EURL, SPA, personne physique…)')}${fiv(c, 'capital', 'Capital social (ex. 100 000 DA)')}</div>
      <div class="grid2">${fiv(c, 'address', 'Adresse *')}${fiv(c, 'city', 'Ville')}</div>
      <div class="grid2">${fiv(c, 'phone', 'Téléphone')}${fiv(c, 'phone2', 'Téléphone 2')}</div><div class="grid2">${fiv(c, 'email', 'E-mail', 'type="email"')}${fiv(c, 'website', 'Site web')}</div>
      <div class="sec">Identifiants fiscaux</div>
      <div class="grid2">${fiv(c, 'rc', 'RC (registre du commerce) *')}${fiv(c, 'nif', 'NIF *')}</div><div class="grid2">${fiv(c, 'nis', 'NIS')}${fiv(c, 'art', 'Article d\'imposition (ART)')}</div>
      <div class="grid2">${fiv(c, 'rib', 'RIB')}${fiv(c, 'bank', 'Banque')}</div>
      <p class="note">* Obligatoires pour émettre une facture ou une proforma. Un devis / bon peut être envoyé sans ces informations (case dans le devis).</p>
      <button class="btn pri" type="submit">${esc(t('Enregistrer'))}</button></form>`);
    $('#cof').onsubmit = async (e) => { e.preventDefault(); try { await rpc('settings_set', { company: Object.fromEntries(new FormData(e.target)) }); S.me = null; toast('Entreprise enregistrée'); S.settings = null; location.hash = '#/settings/info'; route(); } catch (err) { fail(err); } };
  },
  async logo(P, s, card, reload) {
    P.innerHTML = card(`<div class="row" style="align-items:center"><div class="logo-prev" id="lp">${s.has_logo ? '<span class="spin"></span>' : '<span class="note">Logo</span>'}</div>
      <div><label class="btn">${ic('download')} Choisir le logo<input type="file" id="logo" accept="image/png,image/jpeg" class="sr"></label> ${s.has_logo ? '<button type="button" class="btn link" id="nologo">Retirer</button>' : ''}<div class="note">PNG ou JPEG, 1 Mo maximum. Vérifié par son contenu.</div></div></div>`);
    if (s.has_logo) http('GET', '/api/logo?company_id=' + s.company_id, undefined, { blob: true }).then((r) => r.blob()).then((b) => { $('#lp').innerHTML = `<img alt="Logo" src="${URL.createObjectURL(b)}">`; }).catch(() => undefined);
    $('#logo').onchange = async (e) => {
      const f = e.target.files[0]; if (!f) return; if (f.size > 1048576) return toast('Logo : 1 Mo maximum', true);
      try { await http('PUT', '/api/logo?company_id=' + s.company_id, f, { raw: true, headers: { 'content-type': 'application/octet-stream' } }); toast('Logo enregistré'); reload(); } catch (err) { fail(err); }
    };
    if ($('#nologo')) $('#nologo').onclick = async () => { try { await rpc('logo_set', { remove: true }); reload(); } catch (err) { fail(err); } };
  },
  layout: layoutEditor,
  async numbering(P, s, card, reload) {
    const px = s.prefs.prefix || {};
    P.innerHTML = card(`<form id="nf"><p class="note" style="margin-top:0">Chaque type de document a sa propre numérotation (PRÉFIXE-ANNÉE-NUMÉRO), qui repart à 1 chaque année. Un numéro attribué n'est jamais réutilisé.</p>
      <table class="tbl"><thead><tr><th>Document</th><th>Préfixe</th><th>Prochain numéro</th><th>Numéro de départ</th></tr></thead><tbody>
      ${['devis', 'proforma', 'facture'].map((k) => `<tr><td>${esc(t(DOC[k]))}</td><td><input class="in sm" name="p_${k}" value="${esc(px[k] || '')}" maxlength="6" style="width:90px;text-transform:uppercase"></td><td><b>${esc(s.next_numbers[k])}</b></td><td><input class="in sm" name="n_${k}" inputmode="numeric" placeholder="—" style="width:100px"></td></tr>`).join('')}
      </tbody></table><p class="note">Numéro de départ : pour continuer une numérotation existante (cette année). Jamais en arrière.</p>
      <button class="btn pri" type="submit">${esc(t('Enregistrer'))}</button></form>`);
    $('#nf').onsubmit = async (e) => {
      e.preventDefault(); const d = Object.fromEntries(new FormData(e.target));
      try {
        await rpc('settings_set', { prefix: { devis: d.p_devis.toUpperCase(), proforma: d.p_proforma.toUpperCase(), facture: d.p_facture.toUpperCase() } });
        for (const k of ['devis', 'proforma', 'facture']) if (String(d['n_' + k] || '').trim()) await rpc('settings_set', { number_start: d['n_' + k].trim(), number_type: k });
        toast('Numérotation enregistrée'); reload();
      } catch (err) { fail(err); }
    };
  },
  async sharing(P, s, card, reload) {
    P.innerHTML = card(`<label class="switch" style="margin-bottom:12px"><input type="checkbox" id="shc" ${s.sharing.clients ? 'checked' : ''}> <span>Partager tous les clients entre les entreprises</span></label>
      <label class="switch" style="margin-bottom:12px"><input type="checkbox" id="shk" ${s.sharing.catalog ? 'checked' : ''}> <span>Partager le catalogue (articles, packs, prix) entre les entreprises</span></label>
      <p class="note">Case décochée : chaque entreprise ne voit que ses propres clients (ou articles). Rien n'est supprimé : recocher la case réunit de nouveau les listes.</p>`);
    P.onchange = async () => { try { await rpc('settings_set', { sharing: { clients: $('#shc').checked, catalog: $('#shk').checked } }); S.catalogue = null; toast('Partage enregistré'); } catch (err) { fail(err); reload(); } };
  },
  async tva(P, s, card, reload) {
    P.innerHTML = card(`<form id="tf"><div class="sec" style="margin-top:0">Régime fiscal</div>
      <div class="seg" id="rg"><button type="button" data-r="tva" class="${s.tva_regime === 'tva' ? 'on' : ''}">Assujetti à la TVA</button><button type="button" data-r="ifu" class="${s.tva_regime === 'ifu' ? 'on' : ''}">IFU (sans TVA)</button></div>
      <div class="grid2" style="margin-top:14px"><label class="f"><span>Taux de TVA (%)</span><input class="in" name="tva_rate" inputmode="decimal" value="${esc(String(s.tva_rate).replace('.', ','))}"></label></div>
      <label class="switch" style="margin-bottom:14px"><input type="checkbox" name="tva_default" ${s.prefs.tva_default ? 'checked' : ''}> <span>TVA appliquée par défaut aux nouveaux documents</span></label>
      <button class="btn pri" type="submit">${esc(t('Enregistrer'))}</button></form>`);
    let rg = s.tva_regime;
    $('#rg').onclick = (e) => { const b = e.target.closest('[data-r]'); if (!b) return; rg = b.dataset.r; $$('#rg button').forEach((x) => x.classList.toggle('on', x === b)); };
    $('#tf').onsubmit = async (e) => { e.preventDefault(); const d = Object.fromEntries(new FormData(e.target)); try { await rpc('settings_set', { tva_regime: rg, tva_rate: String(d.tva_rate).replace(',', '.'), tva_default: !!d.tva_default }); toast('Enregistré'); reload(); } catch (err) { fail(err); } };
  },
  async quotes(P, s, card, reload) {
    P.innerHTML = card(`<form id="qf"><label class="f"><span>Validité par défaut des devis et proformas (jours)</span><input class="in" name="validity_days" inputmode="numeric" value="${esc(s.validity_days)}" style="max-width:160px"></label>
      <label class="switch" style="margin-bottom:14px"><input type="checkbox" name="devis_show_legal" ${s.prefs.devis_show_legal !== false ? 'checked' : ''}> <span>Devis / bon : afficher les informations légales par défaut (modifiable sur chaque devis)</span></label>
      <label class="switch" style="margin-bottom:14px"><input type="checkbox" name="proforma_show_legal" ${s.prefs.proforma_show_legal !== false ? 'checked' : ''}> <span>Facture proforma : afficher les informations légales par défaut (modifiable sur chaque proforma)</span></label>
      <label class="f"><span>Conditions par défaut (devis et proformas)</span><textarea class="in" name="conditions" rows="5">${esc(s.conditions)}</textarea></label>
      <button class="btn pri" type="submit">${esc(t('Enregistrer'))}</button></form>`);
    $('#qf').onsubmit = async (e) => { e.preventDefault(); const d = Object.fromEntries(new FormData(e.target)); try { await rpc('settings_set', { validity_days: d.validity_days, conditions: d.conditions, devis_show_legal: !!d.devis_show_legal, proforma_show_legal: !!d.proforma_show_legal }); toast('Enregistré'); reload(); } catch (err) { fail(err); } };
  },
  async payment(P, s, card, reload) {
    const pm = s.prefs.payment_methods || [];
    P.innerHTML = card(`<form id="pyf"><div class="sec" style="margin-top:0">Modes de paiement proposés</div>
      <div class="checks">${Object.entries(PAY).map(([k, l]) => `<label class="switch"><input type="checkbox" name="m_${k}" ${pm.includes(k) ? 'checked' : ''}> <span>${esc(l)}</span></label>`).join('')}</div>
      <div class="grid2" style="margin-top:14px"><label class="f"><span>Mode par défaut des factures</span><select class="in" name="payment_method">${Object.entries(PAY).map(([k, l]) => `<option value="${k}" ${s.prefs.payment_method === k ? 'selected' : ''}>${esc(l)}</option>`).join('')}</select></label>
      <label class="f"><span>Délai d'encaissement par défaut (jours)</span><input class="in" name="payment_days" inputmode="numeric" value="${esc(s.prefs.payment_days)}"></label></div>
      <p class="note">Échéance d'une facture = date d'émission + délai. Après l'échéance, la facture non soldée passe « en retard » dans le suivi.</p>
      <button class="btn pri" type="submit">${esc(t('Enregistrer'))}</button></form>`);
    $('#pyf').onsubmit = async (e) => {
      e.preventDefault(); const d = Object.fromEntries(new FormData(e.target));
      try { await rpc('settings_set', { payment_methods: Object.keys(PAY).filter((k) => d['m_' + k]), payment_method: d.payment_method, payment_days: d.payment_days }); toast('Enregistré'); reload(); } catch (err) { fail(err); }
    };
  },
  async timbre(P, s, card, reload) {
    const tb = JSON.parse(JSON.stringify(s.prefs.timbre));
    const n2 = (v) => (v == null ? '' : String(v).replace('.', ','));
    const draw = () => {
      P.innerHTML = card(`<label class="switch" style="margin-bottom:12px"><input type="checkbox" id="ten" ${tb.enabled ? 'checked' : ''}> <span>Ajouter le droit de timbre aux factures payées en espèces</span></label>
        <table class="tbl"><thead><tr><th>Jusqu'à (DA TTC)</th><th>DA par tranche de 100 DA</th><th>Montant fixe (DA)</th><th></th></tr></thead><tbody>
        ${tb.tiers.map((x, i) => `<tr data-i="${i}"><td><input class="in sm" data-k="upto" value="${n2(x.upto)}" placeholder="au-delà" inputmode="decimal"></td><td><input class="in sm" data-k="per100" value="${n2(x.per100)}" inputmode="decimal"></td><td><input class="in sm" data-k="fixed" value="${n2(x.fixed)}" inputmode="decimal"></td><td><button class="ib ghost" data-del="${i}" aria-label="Retirer">${ic('trash')}</button></td></tr>`).join('')}</tbody></table>
        <button class="btn sm" data-add style="margin:8px 0 12px">${ic('plus')} Tranche</button>
        <div class="grid2"><label class="f"><span>Minimum (DA, 0 = aucun)</span><input class="in" id="tmin" value="${n2(tb.min)}" inputmode="decimal"></label><label class="f"><span>Maximum (DA, 0 = aucun)</span><input class="in" id="tmax" value="${n2(tb.max)}" inputmode="decimal"></label></div>
        <p class="note">La première tranche dont le plafond est atteint s'applique au montant entier : fixe + (montant ÷ 100, arrondi au-dessus) × taux. Barème par défaut d'après la loi de finances 2025 (art. 100 du code du timbre) — <b>faites-le vérifier par votre comptable</b>, il reste modifiable ici.</p>
        <div class="row"><button class="btn pri" data-save>${esc(t('Enregistrer'))}</button><button class="btn link" data-def>Barème par défaut</button></div>`);
    };
    draw();
    P.oninput = (e) => { const r = e.target.closest('[data-i]'); if (r) tb.tiers[+r.dataset.i][e.target.dataset.k] = e.target.value.replace(',', '.') || null; };
    P.onclick = async (e) => {
      if (e.target.closest('[data-add]')) { tb.tiers.push({ upto: null, per100: 0, fixed: 0 }); draw(); }
      const d = e.target.closest('[data-del]'); if (d) { tb.tiers.splice(+d.dataset.del, 1); draw(); }
      if (e.target.closest('[data-def]')) { tb.tiers = [{ upto: 300, per100: 0, fixed: 0 }, { upto: 30000, per100: 0, fixed: 1 }, { upto: 100000, per100: 1.5, fixed: 0 }, { upto: null, per100: 2, fixed: 0 }]; tb.min = 0; tb.max = 0; draw(); }
      if (e.target.closest('[data-save]')) {
        try { await rpc('settings_set', { timbre: { enabled: $('#ten').checked, min: $('#tmin').value.replace(',', '.') || '0', max: $('#tmax').value.replace(',', '.') || '0', tiers: tb.tiers.map((x) => ({ upto: x.upto === '' ? null : x.upto, per100: String(x.per100 ?? 0), fixed: String(x.fixed ?? 0) })) } }); toast('Barème enregistré'); reload(); } catch (err) { fail(err); }
      }
    };
  },
  users: usersSection,
  async backups(P, s, card) {
    const r = await http('GET', '/api/backup/status');
    P.innerHTML = card(`<p class="note" style="margin-top:0">Sauvegarde chiffrée automatique toutes les heures sur le serveur${r.drive?.connected ? ' et sur Google Drive (' + esc(r.drive.account || '') + ')' : ''}.</p>
      ${r.list.slice(0, 8).map((b) => `<div class="kv"><span>${fdt(b.at)} · ${esc(b.kind)}</span><span>${Math.round(b.size / 1024)} Ko${b.drive_file_id ? ' · Drive' : ''}</span></div>`).join('') || '<div class="note">Aucune sauvegarde pour le moment</div>'}
      <div class="row" style="margin-top:12px"><button class="btn" data-now>${ic('shield')} Sauvegarder maintenant</button>${isAdmin() ? '<button class="btn" data-code>Code de récupération</button>' : ''}</div>`);
    P.onclick = async (e) => {
      if (e.target.closest('[data-now]')) { try { toast('Sauvegarde en cours…'); await http('POST', '/api/backup/now', {}); toast('Sauvegarde terminée'); viewSettings('backups'); } catch (err) { fail(err); } }
      if (e.target.closest('[data-code]')) { try { const c2 = await http('GET', '/api/backup/recovery-code'); sheet('Code de récupération', `<p>Gardez ce code en lieu sûr (papier, coffre). Sans lui, une sauvegarde ne peut pas être ouverte sur un autre serveur.</p><div class="card pad" style="font-family:monospace;font-size:15px;word-break:break-all">${esc(c2.code)}</div>`); } catch (err) { fail(err); } }
    };
  },
  async audit(P, s, card) {
    const l = await rpc('audit_list', { limit: 300 });
    P.innerHTML = card(`<table class="tbl"><tbody>${l.map((a) => `<tr><td class="muted" style="white-space:nowrap">${fdt(a.at)}</td><td><bdi>${esc(a.user || 'système')}</bdi></td><td>${esc(a.action)}</td><td><bdi>${esc(a.ref || '')}</bdi></td></tr>`).join('')}</tbody></table>`);
  },
  async server(P, s, card) {
    const r = await http('GET', '/api/server-info');
    P.innerHTML = card(`<div class="kv"><span>Version</span><b>${esc(r.version)}</b></div><div class="kv"><span>Poste serveur</span><span>${esc(r.hostname)}</span></div>
      <div class="sec">Adresses à ouvrir sur les autres postes et téléphones (même réseau)</div>${r.addresses.map((a) => `<div class="kv"><span>${esc(a)}</span></div>`).join('') || '<div class="note">Aucune adresse réseau détectée</div>'}`);
  },
  async updates(P, s, card) {
    const r = await http('GET', '/api/updates/status');
    P.innerHTML = card(`<div class="kv"><span>Version installée</span><b>${esc(r.current || '')}</b></div>
      ${r.available ? `<div class="kv"><span>Nouvelle version</span><b>${esc(r.latest?.version || '')}</b></div>` : `<div class="kv"><span>État</span><span>${esc(r.error || (r.checkedAt ? 'À jour (vérifié le ' + fdt(r.checkedAt) + ')' : 'Pas encore vérifié'))}</span></div>`}
      <p class="note">Les mises à jour sont vérifiées toutes les 3 heures et installées automatiquement la nuit (entre 2 h et 5 h), après une sauvegarde.</p>
      <div class="row"><button class="btn" data-chk>${ic('refresh')} Vérifier maintenant</button>${r.available ? '<button class="btn pri" data-inst>Installer maintenant</button>' : ''}</div>`);
    P.onclick = async (e) => {
      if (e.target.closest('[data-chk]')) { try { await http('POST', '/api/updates/check', {}); viewSettings('updates'); } catch (err) { fail(err); } }
      if (e.target.closest('[data-inst]')) { if (await confirmBox('Installer la mise à jour ?', 'Le serveur fait une sauvegarde puis redémarre (1 à 3 minutes).', 'Installer')) { try { await http('POST', '/api/updates/install', {}); toast('Mise à jour en cours…'); } catch (err) { fail(err); } } }
    };
  },
};

// ---------------------------------------------------------------- éditeur de mise en page (aperçu en direct)
const BLOCK_LABEL = { header: 'En-tête (logo, entreprise, numéro, date)', client: 'Client', objet: 'Objet', lines: 'Tableau des articles et totaux', payment: 'Mode de paiement et échéance', conditions: 'Conditions', notes: 'Remarques', sign: 'Signatures', footer: 'Pied de page (identifiants, RIB)' };
const FIELD_LABEL = { logo: 'Logo', activity: 'Activité', address: 'Adresse de l\'entreprise', phone: 'Téléphone', email: 'E-mail / site', legal: 'Forme, capital, RC, NIF, NIS, ART', validity: 'Date de validité', client_phone: 'Téléphone du client', client_address: 'Adresse du client', client_legal: 'RC / NIF / NIS / ART du client', words: 'Montant en lettres', rib: 'RIB', sign_client: 'Case signature client', sign_company: 'Case cachet et signature', stripes: 'Lignes alternées' };
const FORCED = { facture: { blocks: ['header', 'client', 'lines', 'payment', 'footer'], cols: ['designation', 'qty', 'price', 'total'], fields: ['legal', 'address', 'client_legal', 'client_address', 'words'] }, proforma: { blocks: [], cols: [], fields: ['legal'] } };
async function layoutEditor(P, s, card) {
  let type = 'devis'; let L; let dirty = false; let tm;
  const forced = (kind, id) => (FORCED[type]?.[kind] || []).includes(id);
  const load = async () => { const r = await rpc('layout_get', { doc_type: type }); L = JSON.parse(JSON.stringify(r.layout)); L.fields = { ...r.default.fields, ...(L.fields || {}) }; dirty = false; draw(); };
  const move = (arr, i, d) => { const j = i + d; if (j < 0 || j >= arr.length) return; [arr[i], arr[j]] = [arr[j], arr[i]]; };
  const draw = () => {
    P.innerHTML = `<h2 class="ph">${esc(t('Mise en page'))} <small><bdi>${esc(s.company.name || '')}</bdi></small></h2>
      <div class="seg tabs" id="lt">${['devis', 'proforma', 'facture'].map((k) => `<button data-t="${k}" class="${type === k ? 'on' : ''}">${esc(t(DOC[k]))}</button>`).join('')}</div>
      <div class="layout-ed"><div class="card pad led">
        <label class="f"><span>Titre du document</span><input class="in" data-title value="${esc(L.title)}" maxlength="40" placeholder="DEVIS, BON, FACTURE…"></label>
        ${type === 'facture' ? '<div class="banner info">' + ic('info') + '<div>Facture : les mentions obligatoires (en-tête, client, articles, quantités, prix, totaux, paiement, identifiants fiscaux, montant en lettres) restent toujours affichées.</div></div>' : ''}
        <div class="sec">Colonnes du tableau <span class="grow"></span>${L.columns.filter((c) => /^x\d$/.test(c.id)).length < 3 ? `<button class="btn sm link" data-addcol>${ic('plus')} Colonne</button>` : ''}</div>
        <div class="lrows">${L.columns.map((c, i) => `<div class="lrow" data-ci="${i}"><input type="checkbox" data-cshow ${c.show ? 'checked' : ''} ${forced('cols', c.id) || c.id === 'designation' ? 'disabled' : ''} aria-label="Afficher">
          <input class="in sm grow" data-clabel value="${esc(c.label)}" maxlength="40">
          <label class="w">${c.id === 'designation' ? '<small>auto</small>' : `<input class="in sm" data-cw value="${c.width ?? ''}" inputmode="numeric" placeholder="auto"><small>mm</small>`}</label>
          <button class="ib ghost" data-cup aria-label="Monter">${ic('up')}</button><button class="ib ghost" data-cdown aria-label="Descendre">${ic('down')}</button>
          ${/^x\d$/.test(c.id) ? `<button class="ib ghost" data-cdel aria-label="Retirer">${ic('trash')}</button>` : '<span class="ibs"></span>'}</div>`).join('')}</div>
        <p class="note">Monter / descendre change l'ordre des colonnes (de gauche à droite). Les colonnes ajoutées (garantie, marque…) se remplissent dans l'éditeur, ligne par ligne.</p>
        <div class="sec">Blocs du document <span class="grow"></span><button class="btn sm link" data-addtext>${ic('plus')} Texte</button><button class="btn sm link" data-addstamp>${ic('plus')} Case cachet</button></div>
        <div class="lrows">${L.blocks.map((b, i) => `<div class="lrow ${/^(text|stamp)/.test(b.id) ? 'custom' : ''}" data-bi="${i}"><input type="checkbox" data-bshow ${b.show ? 'checked' : ''} ${forced('blocks', b.id) ? 'disabled' : ''} aria-label="Afficher">
          ${/^(text|stamp)/.test(b.id) ? `<div class="grow"><input class="in sm" data-btitle value="${esc(b.title || '')}" placeholder="${b.id.startsWith('stamp') ? 'Titre de la case (ex. Visa du client)' : 'Titre (facultatif)'}" maxlength="80"><textarea class="in sm" data-btext rows="2" maxlength="1000" placeholder="Texte">${esc(b.text || '')}</textarea></div>` : `<span class="grow">${esc(BLOCK_LABEL[b.id] || b.id)}</span>`}
          <button class="ib ghost" data-bup aria-label="Monter">${ic('up')}</button><button class="ib ghost" data-bdown aria-label="Descendre">${ic('down')}</button>
          ${/^(text|stamp)/.test(b.id) ? `<button class="ib ghost" data-bdel aria-label="Retirer">${ic('trash')}</button>` : '<span class="ibs"></span>'}</div>`).join('')}</div>
        <div class="sec">Éléments affichés</div>
        <div class="checks">${Object.entries(FIELD_LABEL).map(([k, l]) => `<label class="switch"><input type="checkbox" data-field="${k}" ${L.fields[k] !== false ? 'checked' : ''} ${forced('fields', k) ? 'disabled checked' : ''}> <span>${esc(l)}</span></label>`).join('')}</div>
        <div class="row sticky2"><button class="btn pri" data-save>${esc(t('Enregistrer'))}</button><button class="btn" data-reset>Modèle par défaut</button></div>
      </div><div class="card prev lprev"><div class="empty"><span class="spin"></span></div></div></div>`;
    preview();
  };
  const preview = () => {
    clearTimeout(tm);
    tm = setTimeout(async () => {
      const box = $('.lprev'); if (!box) return;
      try {
        const r = await http('POST', '/api/layout/preview', { doc_type: type, layout: L }, { blob: true });
        const html = await r.text(); box.innerHTML = '';
        const f = document.createElement('iframe'); f.setAttribute('sandbox', 'allow-same-origin'); f.title = 'Aperçu'; f.srcdoc = html; box.appendChild(f);
        const fit = () => { const w = box.clientWidth; const sc = Math.min(1, w / 794); const h = f.contentDocument?.documentElement?.scrollHeight || 1123; f.style.height = h + 'px'; f.style.transform = `scale(${sc})`; box.style.height = Math.ceil(h * sc) + 'px'; };
        f.onload = () => { fit(); setTimeout(fit, 250); };
      } catch (e) { box.innerHTML = `<div class="empty">${esc(e.message)}</div>`; }
    }, 350);
  };
  const changed = () => { dirty = true; preview(); };
  P.oninput = (e) => {
    const x = e.target;
    if (x.dataset.title !== undefined) L.title = x.value;
    else if (x.dataset.clabel !== undefined) L.columns[+x.closest('[data-ci]').dataset.ci].label = x.value;
    else if (x.dataset.cw !== undefined) L.columns[+x.closest('[data-ci]').dataset.ci].width = x.value === '' ? null : Number(x.value) || null;
    else if (x.dataset.btitle !== undefined) L.blocks[+x.closest('[data-bi]').dataset.bi].title = x.value;
    else if (x.dataset.btext !== undefined) L.blocks[+x.closest('[data-bi]').dataset.bi].text = x.value;
    else return;
    changed();
  };
  P.onchange = (e) => {
    const x = e.target;
    if (x.dataset.cshow !== undefined) L.columns[+x.closest('[data-ci]').dataset.ci].show = x.checked;
    else if (x.dataset.bshow !== undefined) L.blocks[+x.closest('[data-bi]').dataset.bi].show = x.checked;
    else if (x.dataset.field) L.fields[x.dataset.field] = x.checked;
    else return;
    changed();
  };
  P.onclick = async (e) => {
    const b = e.target.closest('button'); if (!b) return;
    const ci = b.closest('[data-ci]'); const bi = b.closest('[data-bi]');
    if (b.dataset.t) { if (dirty && !(await confirmBox('Changer de document ?', 'Les modifications non enregistrées seront perdues.', 'Changer', true))) return; type = b.dataset.t; return load(); }
    if (ci && b.dataset.cup !== undefined) { move(L.columns, +ci.dataset.ci, -1); changed(); draw(); return; }
    if (ci && b.dataset.cdown !== undefined) { move(L.columns, +ci.dataset.ci, 1); changed(); draw(); return; }
    if (ci && b.dataset.cdel !== undefined) { L.columns.splice(+ci.dataset.ci, 1); changed(); draw(); return; }
    if (bi && b.dataset.bup !== undefined) { move(L.blocks, +bi.dataset.bi, -1); changed(); draw(); return; }
    if (bi && b.dataset.bdown !== undefined) { move(L.blocks, +bi.dataset.bi, 1); changed(); draw(); return; }
    if (bi && b.dataset.bdel !== undefined) { L.blocks.splice(+bi.dataset.bi, 1); changed(); draw(); return; }
    if (b.dataset.addcol !== undefined) { const id = ['x1', 'x2', 'x3'].find((k) => !L.columns.some((c) => c.id === k)); const at = L.columns.findIndex((c) => c.id === 'designation') + 1; L.columns.splice(at, 0, { id, label: 'Garantie', show: true, width: 22 }); changed(); draw(); return; }
    if (b.dataset.addtext !== undefined || b.dataset.addstamp !== undefined) {
      const pre = b.dataset.addtext !== undefined ? 'text' : 'stamp'; let n = 1; while (L.blocks.some((x) => x.id === pre + n)) n++;
      const at = Math.max(0, L.blocks.findIndex((x) => x.id === 'sign')); L.blocks.splice(at, 0, { id: pre + n, show: true, title: pre === 'stamp' ? 'Visa' : '', text: '' }); changed(); draw(); return;
    }
    if (b.dataset.save !== undefined) { try { const r = await rpc('layout_set', { doc_type: type, layout: L }); L = r.layout; L.fields = { ...r.default.fields, ...(L.fields || {}) }; dirty = false; toast('Mise en page enregistrée'); draw(); } catch (err) { fail(err); } return; }
    if (b.dataset.reset !== undefined) { if (!(await confirmBox('Revenir au modèle par défaut ?', 'La mise en page de ce type de document reprend les réglages d\'origine.', 'Rétablir'))) return; try { await rpc('layout_set', { doc_type: type, reset: true }); toast('Modèle par défaut rétabli'); load(); } catch (err) { fail(err); } }
  };
  await load();
}

// ---------------------------------------------------------------- utilisateurs et permissions
const PERM_GROUPS = [
  ['Documents', ['devis.edit', 'proforma.edit', 'facture.edit', 'doc.convert', 'doc.cancel']],
  ['Montants et suivi', ['see.amounts', 'see.suivi', 'pay.record']],
  ['Données', ['clients.edit', 'catalog.edit']],
  ['Administration', ['settings.edit', 'users.edit', 'backup']],
];
async function usersSection(P, s, card) {
  const r = await rpc('users_list');
  const label = Object.fromEntries(r.keys.map((k) => [k.key, k.label]));
  const coName = (id) => r.companies.find((c) => c.id === id)?.name || '#' + id;
  P.innerHTML = card(`${r.users.map((u) => `<div class="kv" style="align-items:center"><div><b><bdi>${esc(u.full_name)}</bdi></b> <span class="muted">${esc(u.username)}</span>
      <div class="note">${u.role === 'admin' ? 'Administrateur (tous les droits)' : Object.keys(u.perms || {}).filter((k) => u.perms[k]).length + ' permission(s)'} · ${u.role === 'admin' || !u.companies ? 'toutes les entreprises' : u.companies.map(coName).map(esc).join(', ')}${u.active ? '' : ' · désactivé'}${u.last_login_at ? ' · dernière connexion ' + fdt(u.last_login_at) : ''}</div></div>
      <button class="btn sm" data-u="${u.id}">${esc(t('Modifier'))}</button></div>`).join('')}
    <button class="btn pri" data-nu style="margin-top:12px">${ic('plus')} Ajouter un utilisateur</button>
    <p class="note">Modèles prêts : ${r.templates.map((x) => esc(x.name)).join(', ')} (modifiables). L'administrateur a tous les droits.</p>`);
  P.onclick = (e) => {
    const b = e.target.closest('[data-u],[data-nu]'); if (!b) return;
    const u = b.dataset.u ? r.users.find((x) => x.id === +b.dataset.u) : null;
    const perms = { ...(u?.perms || {}) }; let role = u?.role || 'employee'; let cos = u ? (u.companies ? [...u.companies] : null) : null;
    const sh = sheet(u ? 'Modifier l\'utilisateur' : 'Nouvel utilisateur', '', `<button class="btn" data-x>${esc(t('Annuler'))}</button><button class="btn pri" data-ok>${esc(t('Enregistrer'))}</button>`);
    const draw = () => {
      sh.$('.bd').innerHTML = `<form data-f>${u ? '' : '<label class="f"><span>Identifiant (minuscules, sans espace)</span><input class="in" name="username" autocapitalize="none" required></label>'}
        <label class="f"><span>Nom complet</span><input class="in" name="full_name" value="${esc(sh.$('[name=full_name]')?.value ?? u?.full_name ?? '')}" required></label>
        ${isAdmin() ? `<div class="seg" data-role style="margin-bottom:12px"><button type="button" data-r="employee" class="${role === 'employee' ? 'on' : ''}">Employé</button><button type="button" data-r="admin" class="${role === 'admin' ? 'on' : ''}">Administrateur</button></div>` : ''}
        <label class="f"><span>${u ? 'Nouveau mot de passe provisoire (laisser vide pour ne pas changer)' : 'Mot de passe provisoire (changé à la première connexion)'}</span><input class="in" name="password" type="text" autocomplete="off" value="${esc(sh.$('[name=password]')?.value ?? '')}"></label>
        ${u ? `<label class="switch" style="margin-bottom:12px"><input type="checkbox" name="active" ${u.active ? 'checked' : ''}> <span>Compte actif</span></label>` : ''}
        ${role === 'admin' ? '<div class="banner info">' + ic('info') + '<div>Administrateur : tous les droits, toutes les entreprises.</div></div>' : `
        <div class="sec">Entreprises accessibles</div>
        <label class="switch" style="margin-bottom:8px"><input type="checkbox" data-allco ${cos === null ? 'checked' : ''}> <span>Toutes les entreprises</span></label>
        ${cos === null ? '' : `<div class="checks">${r.companies.map((c) => `<label class="switch"><input type="checkbox" data-co="${c.id}" ${cos.includes(c.id) ? 'checked' : ''}> <span><bdi>${esc(c.name)}</bdi></span></label>`).join('')}</div>`}
        <div class="sec">Permissions <span class="grow"></span></div>
        <div class="row" style="margin-bottom:8px">${r.templates.map((x, i) => `<button type="button" class="chip" data-tpl="${i}">${esc(x.name)}</button>`).join('')}<button type="button" class="chip" data-none>Aucune</button></div>
        ${PERM_GROUPS.map(([g, keys]) => `<div class="pgroup"><b>${esc(g)}</b>${keys.map((k) => `<label class="switch"><input type="checkbox" data-p="${k}" ${perms[k] ? 'checked' : ''}> <span>${esc(label[k] || k)}</span></label>`).join('')}</div>`).join('')}
        <button type="button" class="btn sm link" data-savetpl>Enregistrer ces cases comme modèle…</button>`}</form>`;
    };
    draw();
    sh.el.addEventListener('click', async (e) => {
      const rb = e.target.closest('[data-r]'); if (rb) { role = rb.dataset.r; draw(); return; }
      const tb = e.target.closest('[data-tpl]'); if (tb) { for (const k of Object.keys(label)) perms[k] = !!r.templates[+tb.dataset.tpl].perms[k]; draw(); return; }
      if (e.target.closest('[data-none]')) { for (const k of Object.keys(label)) perms[k] = false; draw(); return; }
      if (e.target.closest('[data-savetpl]')) {
        const n = await promptBox('Modèle de permissions', 'Nom du modèle (un modèle du même nom est remplacé)', { okLabel: 'Enregistrer', min: 2 });
        if (n) { try { const list = r.templates.filter((x) => x.name.toLowerCase() !== n.toLowerCase()).concat([{ name: n, perms: { ...perms } }]); r.templates = await rpc('perm_templates_save', { templates: list }); toast('Modèle enregistré'); draw(); } catch (err) { fail(err); } }
      }
    });
    sh.el.addEventListener('change', (e) => {
      const x = e.target;
      if (x.dataset.p) perms[x.dataset.p] = x.checked;
      if (x.dataset.allco !== undefined) { cos = x.checked ? null : r.companies.map((c) => c.id); draw(); }
      if (x.dataset.co) { const id = +x.dataset.co; cos = x.checked ? [...new Set([...(cos || []), id])] : (cos || []).filter((c) => c !== id); }
    });
    sh.$('[data-ok]').onclick = async () => {
      const d = Object.fromEntries(new FormData(sh.$('[data-f]')));
      const body = { ...d, id: u?.id, role, active: u ? !!d.active : undefined };
      if (role !== 'admin') { body.perms = perms; body.companies = cos; }
      try { await rpc('user_save', body); sh.close(); toast('Utilisateur enregistré'); viewSettings('users'); } catch (err) { fail(err); }
    };
  };
}

// ================================================================== routeur
async function route() {
  const h = location.hash || '#/';
  if (ED && !/^#\/q\/(new(\/\w+)?|\d+\/edit)$/.test(h)) { const e = ED; ED = null; clearInterval(lockTimer); if (e.id) rpc('quote_lock', { id: e.id, release: true }).catch(() => undefined); }
  if (!S.token) { if (h !== '#/login') { location.hash = '#/login'; return; } viewLogin(); return; }
  if (h === '#/login') { location.hash = '#/'; return; }
  try {
    if (!S.me) {
      try { S.me = await rpc('me'); } catch (e) { if (e.status === 403 && S.company) { setCompany(0); S.me = await rpc('me'); } else throw e; }
      if (S.me.lang && S.me.lang !== getLang()) setLang(S.me.lang);
      if (!S.company || S.company !== S.me.company_id) { S.company = S.me.company_id; localStorage.setItem('dv.company', String(S.company)); }
      applyTheme();
    }
    if (S.me.must_change_pw && h !== '#/password') { location.hash = '#/password'; return; }
    // à l'ouverture : dernière entreprise utilisée ; changement depuis l'intérieur (barre latérale ou barre d'entreprise)
    if (h === '#/password') return viewPassword(true);
    if (h === '#/password-change') return viewPassword(false);
    await settings();
    let m;
    if (h === '#/' || h === '#') return await viewList();
    if (h === '#/q/new') return await viewEdit(null, 'devis');
    if ((m = /^#\/q\/new\/(devis|proforma|facture)$/.exec(h))) return await viewEdit(null, m[1]);
    if ((m = /^#\/q\/(\d+)\/edit$/.exec(h))) return await viewEdit(+m[1]);
    if ((m = /^#\/q\/(\d+)\/v\/(\d+)$/.exec(h))) return await viewQuote(+m[1], +m[2]);
    if ((m = /^#\/q\/(\d+)$/.exec(h))) return await viewQuote(+m[1]);
    if (h === '#/suivi') return await viewSuivi();
    if (h === '#/clients') return await viewClients();
    if (h === '#/catalogue') return await viewCatalogue();
    if (h === '#/settings') return await viewSettings();
    if ((m = /^#\/settings\/(\w+)$/.exec(h))) return await viewSettings(m[1]);
    location.hash = '#/';
  } catch (e) {
    if (e.status === 401) return;
    fail(e);
    if (!S.me) app().innerHTML = `<div class="login"><div class="card"><h1>Serveur injoignable</h1><p>${esc(e.message)}</p><button class="btn pri block" id="retry">Réessayer</button></div></div>`, $('#retry').onclick = route;
  }
}
window.addEventListener('hashchange', route);
window.addEventListener('beforeunload', (e) => { if (ED?.dirty) { e.preventDefault(); e.returnValue = ''; } });
route();
