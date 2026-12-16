// Interface (JavaScript sans dépendance). Les règles sont dans la base : l'interface affiche et envoie, la base décide.
import { calcOption, lineCents, money, fmtQty, parseDec } from './calc.js';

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
};
const ic = (n, cls = '') => `<svg class="i ${cls}" viewBox="0 0 24 24" aria-hidden="true"><path d="${P[n]}"/></svg>`;
const STATUS = { draft: 'Brouillon', sent: 'Envoyé', accepted: 'Accepté', refused: 'Refusé', expired: 'Expiré', cancelled: 'Annulé' };
const badge = (s) => `<span class="badge b-${s}">${STATUS[s] || s}</span>`;
const UNITS = [['u', 'U'], ['m', 'm'], ['ml', 'ml'], ['m2', 'm²'], ['forfait', 'Forfait'], ['h', 'h'], ['jour', 'Jour'], ['lot', 'Lot']];
const unitLabel = (u) => (UNITS.find((x) => x[0] === u) || [u, u])[1];
const da = (v) => money(v) + ' DA';
const fdate = (v) => v ? new Intl.DateTimeFormat('fr-FR', { day: '2-digit', month: '2-digit', year: 'numeric', timeZone: 'Africa/Algiers' }).format(new Date(String(v).length === 10 ? v + 'T12:00:00' : v)) : '';
const fdt = (v) => v ? new Intl.DateTimeFormat('fr-FR', { dateStyle: 'short', timeStyle: 'short', timeZone: 'Africa/Algiers' }).format(new Date(v)) : '';
const initials = (n) => String(n || '?').trim().split(/\s+/).slice(0, 2).map((x) => x[0]).join('').toUpperCase();

let toastT;
function toast(msg, err = false) {
  let t = $('.toast'); if (!t) { t = document.createElement('div'); t.className = 'toast'; document.body.appendChild(t); }
  t.innerHTML = `<div class="${err ? 'err' : ''}" role="status">${esc(msg)}</div>`;
  clearTimeout(toastT); toastT = setTimeout(() => { t.innerHTML = ''; }, err ? 6000 : 3000);
}

// ================================================================== API
const S = { token: localStorage.getItem('dv.token') || '', me: null, settings: null, catalogue: null };
class ApiError extends Error { constructor(status, msg) { super(msg); this.status = status; } }
async function http(method, url, body, opts = {}) {
  let r;
  try {
    r = await fetch(url, {
      method, headers: { ...(S.token ? { authorization: 'Bearer ' + S.token } : {}), ...(body !== undefined && !opts.raw ? { 'content-type': 'application/json' } : {}), ...(opts.headers || {}) },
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
  S.token = ''; S.me = null; localStorage.removeItem('dv.token');
  if (!location.hash.startsWith('#/login')) location.hash = '#/login';
}
async function settings(force = false) { if (!S.settings || force) S.settings = await rpc('settings_get'); return S.settings; }
async function catalogue(force = false) { if (!S.catalogue || force) S.catalogue = await rpc('catalogue_get'); return S.catalogue; }
const isAdmin = () => S.me?.role === 'admin';

// ================================================================== structure
const NAV = [['#/', 'doc', 'Devis'], ['#/clients', 'users', 'Clients'], ['#/catalogue', 'box', 'Catalogue'], ['#/settings', 'gear', 'Réglages']];
function shell(active, inner, wide = false) {
  const co = S.settings?.company?.name || 'Votre entreprise';
  app().innerHTML = `<div class="shell">
    <aside class="side"><div class="co"><bdi>${esc(co)}</bdi><small>Devis et clients</small></div>
      ${NAV.map(([h, i, l]) => `<a href="${h}" class="${active === h ? 'on' : ''}">${ic(i)}${l}</a>`).join('')}
      <div class="grow"></div><div class="me">${ic('user')} <bdi>${esc(S.me?.full_name || '')}</bdi></div></aside>
    <main class="main ${wide ? 'wide' : ''}"><div class="wrap" id="view">${inner}</div></main>
    <nav class="nav" aria-label="Navigation">${NAV.map(([h, i, l]) => `<a href="${h}" class="${active === h ? 'on' : ''}">${ic(i)}<span>${l}</span></a>`).join('')}</nav>
  </div>`;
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
    ${forced ? '' : '<a href="#/settings" class="btn link block" style="margin-top:8px">Annuler</a>'}</form></div>`;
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

// ================================================================== Mes devis
const LS = { filter: 'all', q: '' };
async function viewList() {
  shell('#/', `<div class="top"><div style="flex:1;min-width:0"><p class="hello">Bonjour, <bdi>${esc((S.me.full_name || '').split(' ')[0])}</bdi></p><h1>Mes devis</h1></div>
      <button class="fab" data-new>${ic('plus')}<span>Nouveau devis</span></button></div>
    <div class="stats" id="stats"><div class="card stat"><div class="k">Devis ce mois</div><div class="v">…</div></div><div class="card stat dark"><div class="k">Acceptés ce mois</div><div class="v">…</div></div></div>
    <div class="search">${ic('search')}<input type="search" id="q" placeholder="Client, numéro, objet, téléphone" value="${esc(LS.q)}" aria-label="Rechercher"></div>
    <div class="chips" id="chips">${[['all', 'Tous'], ['pending', 'En attente'], ['accepted', 'Acceptés'], ['refused', 'Refusés'], ['expired', 'Expirés'], ['cancelled', 'Annulés']]
      .map(([k, l]) => `<button class="chip ${LS.filter === k ? 'on' : ''}" data-f="${k}">${l}</button>`).join('')}</div>
    <div class="list" id="list"><div class="empty"><span class="spin"></span></div></div>`, true);
  $('[data-new]').onclick = () => { location.hash = '#/q/new'; };
  $('#chips').onclick = (e) => { const b = e.target.closest('[data-f]'); if (!b) return; LS.filter = b.dataset.f; $$('.chip').forEach((c) => c.classList.toggle('on', c === b)); load(); };
  let t; $('#q').oninput = (e) => { LS.q = e.target.value; clearTimeout(t); t = setTimeout(load, 250); };
  async function load() {
    try {
      const r = await rpc('quotes_list', { q: LS.q, filter: LS.filter });
      $('#stats').innerHTML = `<div class="card stat"><div class="k">Devis ce mois</div><div class="v">${r.stats.month_count}</div><div class="s">hors annulés</div></div>
        <div class="card stat dark"><div class="k">Acceptés ce mois</div><div class="v">${r.stats.month_accepted}</div><div class="s">${da(r.stats.month_accepted_ttc)}</div></div>`;
      $('#list').innerHTML = r.items.length ? r.items.map((q) => `<a class="card qi" href="#/q/${q.id}">
          <div class="avatar">${esc(initials(q.client))}</div>
          <div class="l"><div class="num">${q.number ? esc(q.number) + (q.version > 1 ? ' · V' + (q.pending_version ? q.version - 1 : q.version) : '') : 'Brouillon'}${q.pending_version ? ' · modification en cours' : ''}</div>
            <div class="t"><bdi>${esc(q.client)}</bdi></div><div class="m"><bdi>${esc(q.objet || '—')}</bdi></div></div>
          <div class="r"><div class="amt">${q.options > 1 && q.status !== 'accepted' ? 'dès ' : ''}${da(q.ttc)}</div><div style="margin-top:4px">${badge(q.status)}</div><div class="num" style="margin-top:4px">${fdate(q.updated_at)}</div></div></a>`).join('')
        : `<div class="empty">${ic('doc')}<div>${LS.q || LS.filter !== 'all' ? 'Aucun devis trouvé.' : 'Aucun devis pour le moment.<br>Appuyez sur « Nouveau devis » pour commencer.'}</div></div>`;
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
    id: q.id, base_n: v.n, number: q.number, status: q.status, issued: !!v.issued_at, client: q.client,
    objet: v.objet, tva_enabled: v.tva_enabled, tva_rate: v.tva_rate, validity_days: v.validity_days, conditions: v.conditions, notes: v.notes,
    options: v.options.map((o) => ({ title: o.title, discount_type: o.discount_type, discount_value: o.discount_type === 'none' ? '' : String(Number(o.discount_value)).replace('.', ','),
      lines: o.lines.map((l) => ({ product_id: l.product_id, name: l.name, unit: l.unit, qty: fmtQty(l.qty), price: String(Number(l.price).toFixed(2)).replace('.', ',') })) })),
    cur: 0, dirty: false,
  };
}
async function viewEdit(id) {
  const s = await settings();
  if (id) {
    const q = await rpc('quote_get', { id });
    if (q.status === 'cancelled') { toast('Devis annulé : lecture seule', true); location.hash = '#/q/' + id; return; }
    const lk = await rpc('quote_lock', { id });
    if (!lk.ok) { toast('Ce devis est en cours de modification par ' + lk.locked_by, true); location.hash = '#/q/' + id; return; }
    ED = edFromQuote(q);
    clearInterval(lockTimer); lockTimer = setInterval(() => { if (ED?.id) rpc('quote_lock', { id: ED.id }).catch(() => undefined); }, 120000);
  } else {
    ED = { id: null, client: S.pendingClient || null, objet: '', tva_enabled: s.tva_default, tva_rate: s.tva_rate, validity_days: s.validity_days, conditions: s.conditions, notes: '', options: [emptyOption()], cur: 0, dirty: false, issued: false };
  }
  S.pendingClient = null;
  ED.tva_rate = s.tva_rate;
  renderEditor();
}
function renderEditor() {
  const e = ED;
  const title = e.id ? (e.number ? 'Modifier ' + e.number : 'Modifier le brouillon') : 'Nouveau devis';
  shell('#/', `<div class="top"><button class="ib" data-back aria-label="Retour">${ic('back')}</button><h1>${esc(title)}</h1></div>
    ${e.issued ? `<div class="banner info">${ic('info')}<div>Ce devis a déjà été envoyé au client. En enregistrant, une <b>nouvelle version</b> sera créée avec le même numéro ; l'ancienne version reste consultable${e.status === 'accepted' ? ' et le devis repassera à « Envoyé » quand la nouvelle version sera envoyée' : ''}.</div></div>` : ''}
    <div class="sec">Client · <span class="ar">الزبون</span></div>
    <div class="card client-card" id="cl"></div>
    <div class="sec">Objet</div>
    <input class="in" id="objet" maxlength="200" placeholder="Ex. : Installation de 4 caméras — villa" value="${esc(e.objet)}">
    <div class="sec"><span>Articles</span><span class="grow"></span><button class="btn link sm" data-addopt>${ic('plus')} Option</button></div>
    <div id="opts"></div>
    <div class="card" id="optcard"></div>
    <div id="tot"></div>
    <div class="sec">Plus d'options</div>
    <div class="card pad">
      <label class="switch" style="margin-bottom:14px"><input type="checkbox" id="tva" ${e.tva_enabled ? 'checked' : ''}> <span>Appliquer la TVA (${String(e.tva_rate).replace('.', ',')} %)</span></label>
      <label class="f"><span>Validité (jours)</span><input class="in" id="vdays" inputmode="numeric" value="${esc(e.validity_days)}" style="max-width:140px"></label>
      <label class="f"><span>Conditions (imprimées sur le devis)</span><textarea class="in" id="cond" rows="4">${esc(e.conditions)}</textarea></label>
      <label class="f" style="margin:0"><span>Remarques (facultatif)</span><textarea class="in" id="notes" rows="2">${esc(e.notes)}</textarea></label>
      ${e.options.some((o) => o.lines.some((l) => l.product_id)) ? `<button class="btn sm" data-refresh style="margin-top:12px">${ic('refresh')} Reprendre les prix actuels du catalogue</button>` : ''}
    </div>
    <div class="sticky"><button class="btn" data-save>Enregistrer</button><button class="btn pri" data-preview>${ic('doc')} Aperçu et envoi</button></div>`);
  renderClient(); renderOptTabs(); renderOption(); renderTotals();
  const v = $('#view');
  v.addEventListener('input', (ev) => {
    const t = ev.target; e.dirty = true;
    if (t.id === 'objet') e.objet = t.value;
    else if (t.id === 'cond') e.conditions = t.value;
    else if (t.id === 'notes') e.notes = t.value;
    else if (t.id === 'vdays') e.validity_days = t.value;
    else if (t.id === 'otitle') e.options[e.cur].title = t.value;
    else if (t.id === 'dval') { e.options[e.cur].discount_value = t.value; renderTotals(); }
    else if (t.dataset.f) {
      const i = +t.closest('[data-i]').dataset.i; const l = e.options[e.cur].lines[i];
      l[t.dataset.f] = t.value;
      if (t.dataset.f === 'qty' || t.dataset.f === 'price') { updLine(i); renderTotals(); }
    }
  });
  v.addEventListener('change', (ev) => {
    const t = ev.target;
    if (t.id === 'tva') { e.tva_enabled = t.checked; e.dirty = true; renderTotals(); }
    if (t.dataset.f === 'unit') { e.options[e.cur].lines[+t.closest('[data-i]').dataset.i].unit = t.value; e.dirty = true; }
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
    if (b.dataset.free !== undefined) { o.lines.push({ product_id: null, name: '', unit: 'u', qty: '1', price: '' }); e.dirty = true; renderOption(); renderTotals(); $$('#optcard .name').pop()?.focus(); return; }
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
    <div class="ctl">
      <label class="price"><input data-f="price" inputmode="decimal" value="${esc(l.price)}" placeholder="0,00" aria-label="Prix unitaire HT"><small>DA</small></label>
      <select class="unit" data-f="unit" aria-label="Unité">${UNITS.map(([k, t]) => `<option value="${k}" ${l.unit === k ? 'selected' : ''}>${t}</option>`).join('')}</select>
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
  const e = ED; const o = e.options[e.cur]; const t = calcOption(o, e.tva_enabled, e.tva_rate);
  $('#tot').innerHTML = `<div class="totals" aria-live="polite">
    ${e.options.length > 1 ? `<div class="tr"><span>Option ${String.fromCharCode(65 + e.cur)}</span><b></b></div>` : ''}
    <div class="tr"><span>Total HT</span><b>${da(t.ht)}</b></div>
    ${o.discount_type !== 'none' ? `<div class="tr"><span>Remise${o.discount_type === 'pct' && !t.discErr ? ' (' + esc(o.discount_value || 0) + ' %)' : ''}</span><b>${t.discErr ? `<span style="color:#FFB4B8">${esc(t.discErr)}</span>` : '− ' + da(t.disc)}</b></div><div class="tr"><span>Total HT net</span><b>${da(t.net)}</b></div>` : ''}
    <div class="tr"><span>TVA ${e.tva_enabled ? String(e.tva_rate).replace('.', ',') + ' %' : '(non appliquée)'}</span><b>${da(t.tva)}</b></div>
    <div class="ttc"><span>Total ${e.tva_enabled ? 'TTC' : 'à payer'}</span><b>${da(t.ttc)}</b></div>
    ${t.bad ? '<div class="words">Une quantité ou un prix est invalide : corrigez la ligne marquée « — ».</div>' : ''}</div>`;
}
function edPayload() {
  const e = ED;
  return { id: e.id || undefined, base_n: e.id ? e.base_n : undefined, client_id: e.client?.id, objet: e.objet, tva_enabled: e.tva_enabled,
    validity_days: e.validity_days, conditions: e.conditions, notes: e.notes,
    options: e.options.map((o) => ({ title: o.title, discount_type: o.discount_type, discount_value: o.discount_type === 'none' ? 0 : String(o.discount_value || '0').replace(',', '.'),
      lines: o.lines.map((l) => ({ product_id: l.product_id || null, name: l.name, unit: l.unit, qty: String(l.qty).replace(',', '.').replace(/\s/g, ''), price: String(l.price || '0').replace(',', '.').replace(/[\s ]/g, '') })) })) };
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
  if (!isAdmin()) return toast('Seul l\'administrateur peut ajouter au catalogue', true);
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
  let t; s.$('[data-q]').oninput = () => { clearTimeout(t); t = setTimeout(load, 200); };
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
  o.lines.push({ product_id: p.id, name: p.name, unit: p.unit, qty: fmtQty(n), price: Number(p.price).toFixed(2).replace('.', ',') });
}
async function pickPack() {
  const c = await catalogue(true);
  const s = sheet('Ajouter un pack', c.packs.length ? c.packs.map((k, i) => `<div class="pi" data-k="${i}"><div class="avatar">${ic('layers')}</div>
      <div class="l"><div class="t"><bdi>${esc(k.name)}</bdi></div><div class="m">${k.items.length} article(s)${k.description ? ' · ' + esc(k.description) : ''}</div></div><div class="p">${da(k.total)}</div></div>`).join('')
    : '<div class="empty">Aucun pack. L\'administrateur crée les packs dans l\'onglet Catalogue.</div>');
  s.$$('[data-k]').forEach((el) => {
    el.onclick = () => {
      const k = c.packs[+el.dataset.k]; const o = ED.options[ED.cur];
      for (const it of k.items) if (!it.archived) addProduct(o, { id: it.product_id, name: it.name, unit: it.unit, price: it.price }, it.qty);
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
      <div style="flex:1;min-width:0"><div class="sub">${q.number ? esc(q.number) : 'Brouillon'}${v.n > 1 || q.versions.length > 1 ? ' · Version ' + v.n : ''}</div><h1><bdi>${esc(q.client.name)}</bdi></h1></div>${badge(q.status)}</div>
    ${q.locked_by ? `<div class="banner warn">${ic('clock')}<div>En cours de modification par <b>${esc(q.locked_by)}</b>.</div></div>` : ''}
    ${old ? `<div class="banner warn">${ic('clock')}<div>Ancienne version (lecture seule). <a href="#/q/${q.id}">Voir la version actuelle</a></div></div>` : ''}
    ${!old && q.can.discard_version ? `<div class="banner info">${ic('info')}<div>Version ${v.n} en préparation : elle sera envoyée au client à la prochaine génération du PDF. La version ${q.issued_n} reste la version envoyée.</div></div>` : ''}
    ${q.status === 'cancelled' ? `<div class="banner bad">${ic('ban')}<div>Annulé le ${fdate(q.cancelled_at)} : <bdi>${esc(q.cancel_reason)}</bdi></div></div>` : ''}
    ${acc ? `<div class="banner ok">${ic('ok')}<div>Accepté le ${fdate(q.accepted_at)}${many ? ' : option ' + acc.label + (acc.title ? ' (' + esc(acc.title) + ')' : '') : ''} · ${da(acc.ttc)}</div></div>` : ''}
    ${!v.issued_at && !old && !q.number ? `<div class="banner info">${ic('info')}<div>${q.number ? '' : 'Brouillon : le numéro sera attribué au téléchargement du PDF ou à l\'envoi.'}</div></div>` : ''}
    <div class="actions">
      <button class="btn dark" data-pdf>${ic('download')} Télécharger PDF</button>
      <button class="btn wa" data-wa>${ic('send')} Envoyer WhatsApp</button>
    </div>
    <div class="prev card" id="prev"><div class="empty"><span class="spin"></span></div></div>
    <div class="sec">Actions</div>
    <div class="card pad menu">
      ${q.can.edit && !old ? `<button class="btn" data-edit>${ic('edit')} Modifier${v.issued_at ? ' (nouvelle version)' : ''}</button>` : ''}
      ${q.can.accept && !old ? `<button class="btn" data-accept style="color:var(--ok)">${ic('ok')} Marquer accepté</button>` : ''}
      ${q.can.refuse && !old ? `<button class="btn" data-refuse style="color:var(--bad)">${ic('no')} Marquer refusé</button>` : ''}
      ${q.status === 'expired' && !old ? `<div class="note">Devis expiré : « Modifier » permet de le prolonger avec une nouvelle version et une nouvelle date de validité.</div>` : ''}
      <button class="btn" data-dup>${ic('copy')} Dupliquer (nouveau devis)</button>
      ${q.versions.length > 1 ? `<button class="btn" data-hist>${ic('clock')} Historique des versions (${q.versions.length})</button>` : ''}
      ${q.can.discard_version && !old ? `<button class="btn" data-discard>${ic('x')} Abandonner la version ${v.n}</button>` : ''}
      ${q.can.reopen && !old ? `<button class="btn" data-reopen>${ic('refresh')} Remettre à « Envoyé »</button>` : ''}
      ${q.can.delete ? `<button class="btn danger" data-del>${ic('trash')} Supprimer le brouillon</button>` : ''}
      ${q.can.cancel ? `<button class="btn danger" data-cancel>${ic('ban')} Annuler le devis</button>` : ''}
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
    else if (b.dataset.cancel !== undefined) { const r = await promptBox('Annuler le devis ' + q.number, 'Motif de l\'annulation', { okLabel: 'Annuler le devis', danger: true, min: 3 }); if (r) run('quote_cancel', { id, reason: r }, 'Devis annulé (conservé dans l\'historique)'); }
    else if (b.dataset.hist !== undefined) {
      const s = sheet('Historique des versions', q.versions.slice().reverse().map((x) => `<a class="pi" href="#/q/${id}${x.n === q.versions.length ? '' : '/v/' + x.n}" style="text-decoration:none;color:inherit">
        <div class="avatar">V${x.n}</div><div class="l"><div class="t">Version ${x.n}${x.n === v.n ? ' (affichée)' : ''}</div><div class="m">${x.issued_at ? 'Envoyée le ' + fdt(x.issued_at) : 'Non envoyée'}</div></div>${ic('chev')}</a>`).join(''));
      s.$$('a').forEach((a) => { a.onclick = () => s.close(); });
    }
    else if (b.dataset.dup !== undefined) {
      const s = sheet('Dupliquer le devis', `<p class="note" style="margin-top:0">Un nouveau brouillon est créé avec le même contenu. Il recevra son propre numéro à l'envoi.</p>
        <div class="card client-card" style="margin-bottom:12px"><div class="avatar">${esc(initials(q.client.name))}</div><div class="l"><div class="t" data-cn><bdi>${esc(q.client.name)}</bdi></div><div class="m">Client du nouveau devis</div></div><button class="btn sm" data-ch>Changer</button></div>
        <label class="switch"><input type="checkbox" data-up> <span>Reprendre les prix actuels du catalogue</span></label>`,
      `<button class="btn" data-x>Annuler</button><button class="btn pri" data-ok>Dupliquer</button>`);
      let cid = q.client.id;
      s.$('[data-ch]').onclick = () => pickClient((c) => { cid = c.id; s.$('[data-cn]').innerHTML = `<bdi>${esc(c.name)}</bdi>`; });
      s.$('[data-ok]').onclick = async () => { try { const r = await rpc('quote_duplicate', { id, client_id: cid, update_prices: s.$('[data-up]').checked }); s.close(); toast('Devis dupliqué'); location.hash = '#/q/' + r.id + '/edit'; } catch (e) { fail(e); } };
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
      : `Le devis recevra son numéro définitif (${esc(S.settings?.next_number_preview || 'D-…')}) et passera à « Envoyé ». Il ne pourra plus être supprimé, seulement annulé.`;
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
  const text = `Bonjour ${fresh.client.name},\nVeuillez trouver ci-joint notre devis N° ${fresh.number}${v.objet ? ' — ' + v.objet : ''}.\n`
    + (many ? v.options.map((o) => `Option ${o.label}${o.title ? ' (' + o.title + ')' : ''} : ${da(o.ttc)}`).join('\n') : `Montant : ${da(v.options[0].ttc)}${v.tva_enabled ? ' TTC' : ''}`)
    + `\nValable jusqu'au ${fdate(v.valid_until)}.\nCordialement${co ? ',\n' + co : '.'}`;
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

// ================================================================== clients
async function viewClients() {
  shell('#/clients', `<div class="top"><h1>Clients</h1><button class="btn pri" data-new>${ic('plus')} Nouveau</button></div>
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
  $('[data-new]').onclick = () => clientForm(null, load);
  let t; $('#q').oninput = () => { clearTimeout(t); t = setTimeout(load, 200); };
  $('.chips').onclick = (e) => { const b = e.target.closest('[data-a]'); if (!b) return; arch = b.dataset.a === '1'; $$('.chips .chip').forEach((x) => x.classList.toggle('on', x === b)); load(); };
  $('#list').onclick = async (e) => {
    const el = e.target.closest('[data-i]'); if (!el) return; const c = rows[+el.dataset.i];
    const full = await rpc('client_get', { id: c.id }); const ql = await rpc('quotes_list', { client_id: c.id, filter: 'all_inc' });
    const s = sheet(c.name, `<div class="card pad" style="margin-bottom:12px">${[['Téléphone', full.phone], ['Ville', full.city], ['Adresse', full.address], ['E-mail', full.email], ['RC', full.rc], ['NIF', full.nif], ['Notes', full.notes]].filter(([, v]) => v).map(([k, v]) => `<div class="kv"><span>${k}</span><bdi>${esc(v)}</bdi></div>`).join('') || '<div class="note">Aucune information complémentaire</div>'}</div>
      <div class="row" style="margin-bottom:12px"><button class="btn grow" data-ed>${ic('edit')} Modifier</button><button class="btn pri grow" data-nq>${ic('plus')} Nouveau devis</button>${full.phone ? `<a class="btn" href="tel:${esc(full.phone.replace(/\s/g, ''))}" aria-label="Appeler">${ic('phone')}</a>` : ''}</div>
      <div class="sec">Devis du client</div><div class="list">${ql.items.length ? ql.items.map((q) => `<a class="card qi" href="#/q/${q.id}"><div class="l"><div class="num">${esc(q.number || 'Brouillon')}</div><div class="m"><bdi>${esc(q.objet || '—')}</bdi></div></div><div class="r"><div class="amt">${da(q.ttc)}</div>${badge(q.status)}</div></a>`).join('') : '<div class="note">Aucun devis</div>'}</div>`);
    s.$$('a.qi').forEach((a) => { a.onclick = () => s.close(); });
    s.$('[data-ed]').onclick = () => { s.close(); clientForm(full, load); };
    s.$('[data-nq]').onclick = () => { s.close(); S.pendingClient = full; location.hash = '#/q/new'; };
  };
  load();
}

// ================================================================== catalogue
async function viewCatalogue() {
  const admin = isAdmin();
  shell('#/catalogue', `<div class="top"><h1>Catalogue</h1>${admin ? `<button class="btn pri" data-new>${ic('plus')} Article</button>` : ''}</div>
    <div class="chips" id="tabs"><button class="chip on" data-t="p">Articles</button><button class="chip" data-t="k">Packs</button>${admin ? '<button class="chip" data-t="c">Catégories</button><button class="chip" data-t="a">Archivés</button>' : ''}</div>
    <div id="cbody"></div>`, true);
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
    <label class="f"><span>Unité</span><select class="in" name="unit">${UNITS.map(([k, t]) => `<option value="${k}" ${p.unit === k ? 'selected' : ''}>${t}</option>`).join('')}</select></label></div>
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

// ================================================================== réglages
async function viewSettings() {
  const admin = isAdmin();
  const s = await settings(true); const c = s.company || {};
  const fi = (k, l, attrs = '') => `<label class="f"><span>${l}</span><input class="in" name="${k}" value="${esc(c[k])}" ${attrs}></label>`;
  shell('#/settings', `<div class="top"><h1>Réglages</h1></div>
    ${admin ? `<div class="sec">Entreprise</div><form class="card pad" id="cof">
      <div class="row" style="margin-bottom:14px;align-items:center"><div class="logo-prev" id="lp">${s.has_logo ? `<span class="spin"></span>` : '<span class="note">Logo</span>'}</div>
        <div><label class="btn sm">${ic('download')} Choisir le logo<input type="file" id="logo" accept="image/png,image/jpeg" class="sr"></label>
        ${s.has_logo ? '<button type="button" class="btn sm link" id="nologo">Retirer</button>' : ''}<div class="note">PNG ou JPEG, 1 Mo maximum</div></div></div>
      ${fi('name', 'Nom de l\'entreprise *')}${fi('activity', 'Activité')}
      <div class="grid2">${fi('address', 'Adresse')}${fi('city', 'Ville')}</div>
      <div class="grid2">${fi('phone', 'Téléphone')}${fi('phone2', 'Téléphone 2')}</div>${fi('email', 'E-mail', 'type="email"')}
      <div class="grid2">${fi('rc', 'RC')}${fi('nif', 'NIF')}</div><div class="grid2">${fi('nis', 'NIS')}${fi('art', 'Article d\'imposition (ART)')}</div>
      <div class="grid2">${fi('rib', 'RIB (facultatif)')}${fi('bank', 'Banque (facultatif)')}</div>
      <button class="btn pri" type="submit">Enregistrer</button></form>
    <div class="sec">Devis</div><form class="card pad" id="qf">
      <div class="grid2"><label class="f"><span>Taux de TVA (%)</span><input class="in" name="tva_rate" inputmode="decimal" value="${esc(String(s.tva_rate).replace('.', ','))}"></label>
      <label class="f"><span>Validité par défaut (jours)</span><input class="in" name="validity_days" inputmode="numeric" value="${esc(s.validity_days)}"></label></div>
      <label class="switch" style="margin-bottom:14px"><input type="checkbox" name="tva_default" ${s.tva_default ? 'checked' : ''}> <span>TVA appliquée par défaut aux nouveaux devis</span></label>
      <label class="f"><span>Conditions par défaut</span><textarea class="in" name="conditions" rows="4">${esc(s.conditions)}</textarea></label>
      <label class="f"><span>Prochain numéro : <b>${esc(s.next_number_preview)}</b> — pour continuer une numérotation existante, indiquez le numéro de départ</span><input class="in" name="number_start" inputmode="numeric" placeholder="${esc(s.number_start)}" style="max-width:160px"></label>
      <button class="btn pri" type="submit">Enregistrer</button></form>
    <div class="sec">Utilisateurs</div><div class="card pad" id="users"><span class="spin"></span></div>
    <div class="sec">Sauvegardes</div><div class="card pad" id="bk"><span class="spin"></span></div>
    <div class="sec">Mises à jour</div><div class="card pad" id="upd"><span class="spin"></span></div>
    <div class="sec">Journal</div><div class="card pad"><button class="btn" id="audit">${ic('shield')} Voir le journal des opérations</button></div>`
    : `<div class="banner info">${ic('info')}<div>Les réglages de l'entreprise, du catalogue et des utilisateurs sont gérés par l'administrateur.</div></div>`}
    <div class="sec">Mon compte</div><div class="card pad"><div class="kv"><span>Connecté</span><bdi>${esc(S.me.full_name)} (${esc(S.me.username)})</bdi></div>
      <div class="row" style="margin-top:12px"><a class="btn" href="#/password-change">Changer le mot de passe</a><button class="btn danger" id="out">${ic('logout')} Se déconnecter</button></div></div>`);
  $('#out').onclick = () => { logout(); route(); };
  if (!admin) return;
  if (s.has_logo) http('GET', '/api/logo', undefined, { blob: true }).then((r) => r.blob()).then((b) => { $('#lp').innerHTML = `<img alt="Logo" src="${URL.createObjectURL(b)}">`; }).catch(() => undefined);
  $('#cof').onsubmit = async (e) => { e.preventDefault(); try { await rpc('settings_set', { company: Object.fromEntries(new FormData(e.target)) }); S.settings = null; toast('Entreprise enregistrée'); viewSettings(); } catch (err) { fail(err); } };
  $('#qf').onsubmit = async (e) => {
    e.preventDefault(); const d = Object.fromEntries(new FormData(e.target));
    const p = { tva_rate: String(d.tva_rate).replace(',', '.'), tva_default: !!d.tva_default, validity_days: d.validity_days, conditions: d.conditions };
    if (String(d.number_start || '').trim()) p.number_start = d.number_start.trim();
    try { await rpc('settings_set', p); S.settings = null; toast('Réglages enregistrés'); viewSettings(); } catch (err) { fail(err); }
  };
  $('#logo').onchange = async (e) => {
    const f = e.target.files[0]; if (!f) return;
    if (f.size > 1048576) return toast('Logo : 1 Mo maximum', true);
    try { await http('PUT', '/api/logo', f, { raw: true, headers: { 'content-type': 'application/octet-stream' } }); toast('Logo enregistré'); viewSettings(); } catch (err) { fail(err); }
  };
  if ($('#nologo')) $('#nologo').onclick = async () => { try { await rpc('logo_set', { remove: true }); viewSettings(); } catch (err) { fail(err); } };
  $('#audit').onclick = async () => {
    const l = await rpc('audit_list', { limit: 300 });
    sheet('Journal des opérations', `<table class="tbl"><tbody>${l.map((a) => `<tr><td class="muted" style="white-space:nowrap">${fdt(a.at)}</td><td><bdi>${esc(a.user || 'système')}</bdi></td><td>${esc(a.action)}</td><td><bdi>${esc(a.ref || '')}</bdi></td></tr>`).join('')}</tbody></table>`);
  };
  // utilisateurs
  const users = async () => {
    const l = await rpc('users_list');
    $('#users').innerHTML = `${l.map((u) => `<div class="kv" style="align-items:center"><div><b><bdi>${esc(u.full_name)}</bdi></b> <span class="muted">${esc(u.username)}</span><div class="note">${u.role === 'admin' ? 'Administrateur' : 'Employé'}${u.active ? '' : ' · désactivé'}${u.last_login_at ? ' · dernière connexion ' + fdt(u.last_login_at) : ''}</div></div><button class="btn sm" data-u="${u.id}">Modifier</button></div>`).join('')}
      <button class="btn" data-nu style="margin-top:12px">${ic('plus')} Ajouter un utilisateur</button>
      <p class="note">Employé : crée et envoie les devis, gère les clients. Administrateur : en plus le catalogue, les réglages, les utilisateurs et l'annulation des devis.</p>`;
    $('#users').onclick = (e) => {
      const b = e.target.closest('[data-u],[data-nu]'); if (!b) return;
      const u = b.dataset.u ? l.find((x) => x.id === +b.dataset.u) : null;
      const sh = sheet(u ? 'Modifier l\'utilisateur' : 'Nouvel utilisateur', `<form data-f>
        ${u ? '' : '<label class="f"><span>Identifiant (minuscules, sans espace)</span><input class="in" name="username" autocapitalize="none" required></label>'}
        <label class="f"><span>Nom complet</span><input class="in" name="full_name" value="${esc(u?.full_name)}" required></label>
        <label class="f"><span>Rôle</span><select class="in" name="role"><option value="employee" ${u?.role === 'employee' ? 'selected' : ''}>Employé</option><option value="admin" ${u?.role === 'admin' ? 'selected' : ''}>Administrateur</option></select></label>
        <label class="f"><span>${u ? 'Nouveau mot de passe provisoire (laisser vide pour ne pas changer)' : 'Mot de passe provisoire (changé à la première connexion)'}</span><input class="in" name="password" type="text" autocomplete="off"></label>
        ${u ? `<label class="switch"><input type="checkbox" name="active" ${u.active ? 'checked' : ''}> <span>Compte actif</span></label>` : ''}</form>`,
      `<button class="btn" data-x>Annuler</button><button class="btn pri" data-ok>Enregistrer</button>`);
      sh.$('[data-ok]').onclick = async () => {
        const d = Object.fromEntries(new FormData(sh.$('[data-f]')));
        try { await rpc('user_save', { ...d, id: u?.id, active: u ? !!d.active : undefined }); sh.close(); toast('Utilisateur enregistré'); users(); } catch (err) { fail(err); }
      };
    };
  };
  users().catch(fail);
  // sauvegardes
  const bk = async () => {
    const r = await http('GET', '/api/backup/status');
    $('#bk').innerHTML = `<p class="note" style="margin-top:0">Sauvegarde chiffrée automatique toutes les heures sur le serveur${r.drive?.connected ? ' et sur Google Drive (' + esc(r.drive.account || '') + ')' : ''}.</p>
      ${r.list.slice(0, 5).map((b) => `<div class="kv"><span>${fdt(b.at)} · ${esc(b.kind)}</span><span>${Math.round(b.size / 1024)} Ko${b.drive_file_id ? ' · Drive' : ''}</span></div>`).join('') || '<div class="note">Aucune sauvegarde pour le moment</div>'}
      <div class="row" style="margin-top:12px"><button class="btn" data-now>${ic('shield')} Sauvegarder maintenant</button><button class="btn" data-code>Code de récupération</button></div>`;
    $('#bk').onclick = async (e) => {
      if (e.target.closest('[data-now]')) { try { toast('Sauvegarde en cours…'); await http('POST', '/api/backup/now', {}); toast('Sauvegarde terminée'); bk(); } catch (err) { fail(err); } }
      if (e.target.closest('[data-code]')) { try { const c2 = await http('GET', '/api/backup/recovery-code'); sheet('Code de récupération', `<p>Gardez ce code en lieu sûr (papier, coffre). Sans lui, une sauvegarde ne peut pas être ouverte sur un autre serveur.</p><div class="card pad" style="font-family:monospace;font-size:15px;word-break:break-all">${esc(c2.code)}</div>`); } catch (err) { fail(err); } }
    };
  };
  bk().catch((e) => { $('#bk').innerHTML = `<div class="note">${esc(e.message)}</div>`; });
  const upd = async () => {
    const r = await http('GET', '/api/updates/status');
    $('#upd').innerHTML = `<div class="kv"><span>Version installée</span><b>${esc(r.current || '')}</b></div>
      ${r.available ? `<div class="kv"><span>Nouvelle version</span><b>${esc(r.latest?.version || '')}</b></div>` : `<div class="kv"><span>État</span><span>${esc(r.error || (r.checkedAt ? 'À jour (vérifié le ' + fdt(r.checkedAt) + ')' : 'Pas encore vérifié'))}</span></div>`}
      <p class="note">Les mises à jour sont vérifiées toutes les 3 heures et installées automatiquement la nuit (entre 2 h et 5 h), après une sauvegarde.</p>
      <div class="row"><button class="btn" data-chk>${ic('refresh')} Vérifier maintenant</button>${r.available ? '<button class="btn pri" data-inst>Installer maintenant</button>' : ''}</div>`;
    $('#upd').onclick = async (e) => {
      if (e.target.closest('[data-chk]')) { try { await http('POST', '/api/updates/check', {}); upd(); } catch (err) { fail(err); } }
      if (e.target.closest('[data-inst]')) { if (await confirmBox('Installer la mise à jour ?', 'Le serveur fait une sauvegarde puis redémarre (1 à 3 minutes).', 'Installer')) { try { await http('POST', '/api/updates/install', {}); toast('Mise à jour en cours…'); } catch (err) { fail(err); } } }
    };
  };
  upd().catch((e) => { $('#upd').innerHTML = `<div class="note">${esc(e.message)}</div>`; });
}

// ================================================================== routeur
async function route() {
  const h = location.hash || '#/';
  if (ED && !/^#\/q\/(new|\d+\/edit)$/.test(h)) { const e = ED; ED = null; clearInterval(lockTimer); if (e.id) rpc('quote_lock', { id: e.id, release: true }).catch(() => undefined); }
  if (!S.token) { if (h !== '#/login') { location.hash = '#/login'; return; } viewLogin(); return; }
  if (h === '#/login') { location.hash = '#/'; return; }
  try {
    if (!S.me) S.me = await rpc('me');
    if (S.me.must_change_pw && h !== '#/password') { location.hash = '#/password'; return; }
    if (h === '#/password') return viewPassword(true);
    if (h === '#/password-change') return viewPassword(false);
    await settings();
    let m;
    if (h === '#/' || h === '#') return await viewList();
    if (h === '#/q/new') return await viewEdit(null);
    if ((m = /^#\/q\/(\d+)\/edit$/.exec(h))) return await viewEdit(+m[1]);
    if ((m = /^#\/q\/(\d+)\/v\/(\d+)$/.exec(h))) return await viewQuote(+m[1], +m[2]);
    if ((m = /^#\/q\/(\d+)$/.exec(h))) return await viewQuote(+m[1]);
    if (h === '#/clients') return await viewClients();
    if (h === '#/catalogue') return await viewCatalogue();
    if (h === '#/settings') return await viewSettings();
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
