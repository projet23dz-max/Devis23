-- Devis23 — fonctions internes : contexte, calculs, numérotation, montant en lettres (rejouable)
SET search_path = dv, public;

-- Erreur métier : SQLSTATE DVxxx (xxx = code HTTP), message affiché tel quel dans l'interface
CREATE OR REPLACE FUNCTION dv.err(code text, msg text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION USING ERRCODE = code, MESSAGE = msg; END $$;

CREATE OR REPLACE FUNCTION dv.is_system() RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT coalesce(current_setting('devis.system', true), '') = 'on' $$;

-- Utilisateur courant : posé par le serveur dans la transaction (devis.uid / devis.tv) et revérifié ici
CREATE OR REPLACE FUNCTION dv.uid() RETURNS int LANGUAGE plpgsql STABLE AS $$
DECLARE v_uid int; v_tv int; u dv.users;
BEGIN
  v_uid := nullif(current_setting('devis.uid', true), '')::int;
  v_tv := nullif(current_setting('devis.tv', true), '')::int;
  IF v_uid IS NULL THEN PERFORM dv.err('DV401', 'Connexion requise'); END IF;
  SELECT * INTO u FROM dv.users WHERE id = v_uid;
  IF NOT FOUND OR NOT u.active OR u.token_version IS DISTINCT FROM v_tv THEN
    PERFORM dv.err('DV401', 'Session expirée, reconnectez-vous');
  END IF;
  RETURN v_uid;
END $$;

CREATE OR REPLACE FUNCTION dv.is_admin(p_uid int) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM dv.users WHERE id = p_uid AND role = 'admin' AND active) $$;

CREATE OR REPLACE FUNCTION dv.need_admin() RETURNS int LANGUAGE plpgsql STABLE AS $$
DECLARE v int := dv.uid();
BEGIN
  IF NOT dv.is_admin(v) THEN PERFORM dv.err('DV403', 'Réservé à l''administrateur'); END IF;
  RETURN v;
END $$;

-- ------------------------------------------------------------------ permissions détaillées (v1.1)
-- L'administrateur a tous les droits ; les autres utilisateurs ont la liste cochée dans leur fiche.
CREATE OR REPLACE FUNCTION dv.perm_keys() RETURNS text[] LANGUAGE sql IMMUTABLE AS $$
  SELECT ARRAY['devis.edit', 'proforma.edit', 'facture.edit', 'doc.convert', 'pay.record', 'doc.cancel',
               'see.amounts', 'see.suivi', 'catalog.edit', 'clients.edit', 'settings.edit', 'users.edit', 'backup'] $$;

CREATE OR REPLACE FUNCTION dv.can(p_uid int, p_key text) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM dv.users WHERE id = p_uid AND active AND (role = 'admin' OR coalesce((perms ->> p_key)::boolean, false))) $$;

CREATE OR REPLACE FUNCTION dv.need(p_key text) RETURNS int LANGUAGE plpgsql STABLE AS $$
DECLARE v int := dv.uid();
BEGIN
  IF NOT dv.can(v, p_key) THEN PERFORM dv.err('DV403', 'Vous n''avez pas l''autorisation : ' || dv.perm_label(p_key)); END IF;
  RETURN v;
END $$;

CREATE OR REPLACE FUNCTION dv.perm_label(p_key text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_key
    WHEN 'devis.edit' THEN 'créer et modifier les devis / bons' WHEN 'proforma.edit' THEN 'créer et modifier les factures proforma'
    WHEN 'facture.edit' THEN 'créer et modifier les factures' WHEN 'doc.convert' THEN 'transformer en facture'
    WHEN 'pay.record' THEN 'enregistrer les paiements' WHEN 'doc.cancel' THEN 'annuler les documents'
    WHEN 'see.amounts' THEN 'voir les prix et montants' WHEN 'see.suivi' THEN 'voir le suivi des factures'
    WHEN 'catalog.edit' THEN 'modifier le catalogue' WHEN 'clients.edit' THEN 'modifier les clients'
    WHEN 'settings.edit' THEN 'modifier les réglages' WHEN 'users.edit' THEN 'gérer les utilisateurs'
    WHEN 'backup' THEN 'sauvegardes' ELSE p_key END $$;

CREATE OR REPLACE FUNCTION dv.perms_of(p_uid int) RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_object_agg(k, dv.can(p_uid, k)) FROM unnest(dv.perm_keys()) k $$;

-- Entreprises accessibles à un utilisateur (companies NULL = toutes)
CREATE OR REPLACE FUNCTION dv.can_company(p_uid int, p_cid int) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM dv.users u JOIN dv.companies c ON c.id = p_cid
                 WHERE u.id = p_uid AND NOT c.archived AND (u.role = 'admin' OR u.companies IS NULL OR p_cid = ANY (u.companies))) $$;

-- Entreprise de travail : choisie à l'ouverture (posée par le serveur dans devis.cid) et revérifiée ici.
-- Sans choix : la première entreprise accessible.
CREATE OR REPLACE FUNCTION dv.cid() RETURNS int LANGUAGE plpgsql STABLE AS $$
DECLARE v_uid int := dv.uid(); v int := nullif(current_setting('devis.cid', true), '')::int;
BEGIN
  IF v IS NULL THEN
    SELECT c.id INTO v FROM dv.companies c WHERE dv.can_company(v_uid, c.id) ORDER BY c.id LIMIT 1;
    IF v IS NULL THEN PERFORM dv.err('DV403', 'Aucune entreprise accessible pour ce compte'); END IF;
  ELSIF NOT dv.can_company(v_uid, v) THEN
    PERFORM dv.err('DV403', 'Vous n''avez pas accès à cette entreprise');
  END IF;
  RETURN v;
END $$;

-- Partage des clients et du catalogue entre les entreprises (réglage global, partagé par défaut)
CREATE OR REPLACE FUNCTION dv.shared(p_what text) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT coalesce((SELECT (value ->> p_what)::boolean FROM dv.settings WHERE key = 'sharing'), true) $$;

CREATE OR REPLACE FUNCTION dv.audit(p_uid int, p_action text, p_ref text, p_detail jsonb DEFAULT NULL) RETURNS void
LANGUAGE sql AS $$ INSERT INTO dv.audit_log (user_id, action, ref, detail) VALUES (p_uid, p_action, p_ref, p_detail) $$;

CREATE OR REPLACE FUNCTION dv.setting(p_key text) RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT value FROM dv.settings WHERE key = p_key $$;

CREATE OR REPLACE FUNCTION dv.today() RETURNS date LANGUAGE sql STABLE AS $$
  SELECT (now() AT TIME ZONE 'Africa/Algiers')::date $$;

-- Texte facultatif : '' → NULL, espaces retirés
CREATE OR REPLACE FUNCTION dv.txt(j jsonb, k text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT nullif(btrim(j ->> k), '') $$;

-- Nombre décimal lu depuis le JSON (refuse le texte non numérique avec un message clair)
CREATE OR REPLACE FUNCTION dv.num(j jsonb, k text, p_label text) RETURNS numeric LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE s text := btrim(replace(coalesce(j ->> k, ''), ',', '.'));
BEGIN
  IF s !~ '^-?[0-9]+(\.[0-9]+)?$' THEN PERFORM dv.err('DV422', p_label || ' : valeur invalide'); END IF;
  RETURN s::numeric;
END $$;

-- ------------------------------------------------------------------ réglages d'une entreprise (valeurs par défaut + valeurs enregistrées)
CREATE OR REPLACE FUNCTION dv.default_prefs() RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
  SELECT jsonb_build_object(
    'tva_regime', 'tva',            -- 'tva' (assujetti) ou 'ifu' (impôt forfaitaire unique : pas de TVA)
    'tva_rate', 19, 'tva_default', true,
    'validity_days', 30,
    'conditions', 'Validité de l''offre : 30 jours.' || chr(10) || 'Paiement : 50 % à la commande, solde à la fin des travaux.' || chr(10) || 'Délai d''exécution : à convenir.',
    'payment_days', 30,             -- délai d'encaissement par défaut des factures (jours)
    'payment_method', 'virement',
    'payment_methods', jsonb_build_array('especes', 'cheque', 'virement', 'versement'),
    'devis_show_legal', true,       -- devis / bon : afficher RC, NIF… par défaut (modifiable sur chaque devis)
    'proforma_show_legal', true,    -- facture proforma : idem (modifiable sur chaque proforma) ; la facture les affiche toujours
    -- droit de timbre sur les factures payées en espèces (barème modifiable : vérifiez-le avec votre comptable)
    'timbre', jsonb_build_object('enabled', true, 'min', 0, 'max', 0, 'tiers', jsonb_build_array(
        jsonb_build_object('upto', 300, 'per100', 0, 'fixed', 0),
        jsonb_build_object('upto', 30000, 'per100', 0, 'fixed', 1),
        jsonb_build_object('upto', 100000, 'per100', 1.5, 'fixed', 0),
        jsonb_build_object('upto', NULL, 'per100', 2, 'fixed', 0))),
    'prefix', jsonb_build_object('devis', 'D', 'proforma', 'PF', 'facture', 'F'),
    'number_start', '{}'::jsonb,
    'theme', NULL) $$;

CREATE OR REPLACE FUNCTION dv.prefs(p_cid int) RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT dv.default_prefs() || coalesce((SELECT prefs FROM dv.companies WHERE id = p_cid), '{}') $$;

-- Copie de l'entreprise (en-tête et pied du document)
CREATE OR REPLACE FUNCTION dv.company_json(p_cid int) RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object('id', c.id, 'name', c.name) || c.info
         || jsonb_build_object('tva_regime', dv.prefs(c.id) ->> 'tva_regime')
  FROM dv.companies c WHERE c.id = p_cid $$;

CREATE OR REPLACE FUNCTION dv.doc_label(p_type text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_type WHEN 'proforma' THEN 'Facture proforma' WHEN 'facture' THEN 'Facture' ELSE 'Devis' END $$;

-- ------------------------------------------------------------------ numérotation PRÉFIXE-AAAA-NNNN
-- Par entreprise et par type (Devis D-…, Proforma PF-…, Facture F-…) : attribuée à la première émission,
-- compteur protégé, repart à 1 chaque année (ou au numéro de départ choisi), jamais réutilisée.
CREATE OR REPLACE FUNCTION dv.number_fmt(p_cid int, p_type text, p_year int, p_n int) RETURNS text LANGUAGE sql STABLE AS $$
  SELECT coalesce(dv.prefs(p_cid) -> 'prefix' ->> p_type, upper(left(p_type, 1))) || '-' || p_year || '-' || lpad(p_n::text, 4, '0') $$;

CREATE OR REPLACE FUNCTION dv.number_start(p_cid int, p_type text, p_year int) RETURNS int LANGUAGE sql STABLE AS $$
  SELECT CASE WHEN coalesce((dv.prefs(p_cid) -> 'number_start' -> p_type ->> 'year')::int, -1) = p_year
              THEN greatest(1, (dv.prefs(p_cid) -> 'number_start' -> p_type ->> 'n')::int) ELSE 1 END $$;

CREATE OR REPLACE FUNCTION dv.next_number(p_cid int, p_type text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE y int := extract(year FROM dv.today()); v int;
BEGIN
  INSERT INTO dv.doc_counters VALUES (p_cid, p_type, y, dv.number_start(p_cid, p_type, y))
  ON CONFLICT (company_id, doc_type, year) DO UPDATE SET n = dv.doc_counters.n + 1 RETURNING n INTO v;
  RETURN dv.number_fmt(p_cid, p_type, y, v);
END $$;

CREATE OR REPLACE FUNCTION dv.next_number_preview(p_cid int, p_type text) RETURNS text LANGUAGE sql STABLE AS $$
  SELECT dv.number_fmt(p_cid, p_type, y, coalesce((SELECT n + 1 FROM dv.doc_counters WHERE company_id = p_cid AND doc_type = p_type AND year = y),
                                                 dv.number_start(p_cid, p_type, y)))
  FROM (SELECT extract(year FROM dv.today())::int AS y) z $$;

-- ------------------------------------------------------------------ droit de timbre (facture payée en espèces)
-- Barème par tranches : la première tranche dont « upto » ≥ montant s'applique au montant entier :
--   timbre = fixe + arrondi_supérieur(montant / 100) × taux_par_100 DA ; puis minimum / maximum s'ils sont > 0.
CREATE OR REPLACE FUNCTION dv.timbre(p_amount numeric, p_cfg jsonb) RETURNS numeric LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE t jsonb; v numeric := 0;
BEGIN
  IF NOT coalesce((p_cfg ->> 'enabled')::boolean, false) OR p_amount <= 0 THEN RETURN 0; END IF;
  FOR t IN SELECT * FROM jsonb_array_elements(coalesce(p_cfg -> 'tiers', '[]')) LOOP
    IF (t ->> 'upto') IS NULL OR p_amount <= (t ->> 'upto')::numeric THEN
      v := coalesce((t ->> 'fixed')::numeric, 0) + ceil(p_amount / 100) * coalesce((t ->> 'per100')::numeric, 0);
      EXIT;
    END IF;
  END LOOP;
  v := round(v, 2);
  IF v > 0 AND coalesce((p_cfg ->> 'min')::numeric, 0) > 0 THEN v := greatest(v, (p_cfg ->> 'min')::numeric); END IF;
  IF coalesce((p_cfg ->> 'max')::numeric, 0) > 0 THEN v := least(v, (p_cfg ->> 'max')::numeric); END IF;
  RETURN v;
END $$;

-- ------------------------------------------------------------------ calcul d'une option
-- Ordre fixe (arrondi à 2 décimales à chaque étape) :
--   ligne = qté × P.U. HT ; Total HT = somme des lignes ; remise = % de HT ou montant fixe (≤ HT) ;
--   HT net = HT − remise ; TVA = HT net × taux (si activée) ; TTC = HT net + TVA ;
--   facture payée en espèces : droit de timbre calculé sur le TTC ; net à payer = TTC + timbre.
CREATE OR REPLACE FUNCTION dv.calc_option(p_option int) RETURNS void LANGUAGE plpgsql AS $$
DECLARE o dv.quote_options; v dv.quote_versions; q dv.quotes; v_ht numeric; v_disc numeric; v_net numeric; v_tva numeric; v_tim numeric := 0;
BEGIN
  SELECT * INTO o FROM dv.quote_options WHERE id = p_option;
  SELECT * INTO v FROM dv.quote_versions WHERE id = o.version_id;
  SELECT * INTO q FROM dv.quotes WHERE id = v.quote_id;
  UPDATE dv.quote_lines SET total = round(qty * price, 2) WHERE option_id = p_option;
  SELECT coalesce(sum(total), 0) INTO v_ht FROM dv.quote_lines WHERE option_id = p_option;
  v_disc := CASE o.discount_type
    WHEN 'pct' THEN round(v_ht * o.discount_value / 100, 2)
    WHEN 'amount' THEN o.discount_value
    ELSE 0 END;
  IF v_disc > v_ht THEN PERFORM dv.err('DV422', 'La remise ne peut pas dépasser le total HT'); END IF;
  v_net := v_ht - v_disc;
  v_tva := CASE WHEN v.tva_enabled THEN round(v_net * v.tva_rate / 100, 2) ELSE 0 END;
  -- droit de timbre : factures payées en espèces uniquement
  IF q.doc_type = 'facture' AND v.payment_method = 'especes' THEN v_tim := dv.timbre(v_net + v_tva, dv.prefs(q.company_id) -> 'timbre'); END IF;
  UPDATE dv.quote_options SET total_ht = v_ht, discount = v_disc, ht_net = v_net, tva = v_tva, ttc = v_net + v_tva,
    timbre = v_tim, net = v_net + v_tva + v_tim
  WHERE id = p_option;
END $$;

-- ------------------------------------------------------------------ montant en lettres (français)
CREATE OR REPLACE FUNCTION dv.words_below_100(n int) RETURNS text LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
  u text[] := ARRAY['zéro','un','deux','trois','quatre','cinq','six','sept','huit','neuf','dix','onze','douze',
                    'treize','quatorze','quinze','seize','dix-sept','dix-huit','dix-neuf'];
  t text[] := ARRAY['','','vingt','trente','quarante','cinquante','soixante'];
  d int; r int;
BEGIN
  IF n < 20 THEN RETURN u[n + 1]; END IF;
  d := n / 10; r := n % 10;
  IF d IN (7, 9) THEN   -- 70-79 = soixante-dix…, 90-99 = quatre-vingt-dix…
    RETURN CASE WHEN d = 7 THEN 'soixante' ELSE 'quatre-vingt' END
        || CASE WHEN d = 7 AND r = 1 THEN ' et ' ELSE '-' END || u[10 + r + 1];
  END IF;
  IF d = 8 THEN RETURN CASE WHEN r = 0 THEN 'quatre-vingts' ELSE 'quatre-vingt-' || u[r + 1] END; END IF;
  IF r = 0 THEN RETURN t[d + 1]; END IF;
  IF r = 1 THEN RETURN t[d + 1] || ' et un'; END IF;
  RETURN t[d + 1] || '-' || u[r + 1];
END $$;

-- p_plural : « cents » et « quatre-vingts » prennent un s en fin de nombre ou devant million/milliard
CREATE OR REPLACE FUNCTION dv.words_below_1000(n int, p_plural boolean) RETURNS text LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE c int := n / 100; r int := n % 100; s text := '';
BEGIN
  IF c = 1 THEN s := 'cent';
  ELSIF c > 1 THEN s := dv.words_below_100(c) || ' cent' || CASE WHEN r = 0 AND p_plural THEN 's' ELSE '' END;
  END IF;
  IF r > 0 THEN
    s := s || CASE WHEN s = '' THEN '' ELSE ' ' END || dv.words_below_100(r);
    IF r = 80 AND NOT p_plural THEN s := left(s, -1); END IF;
  END IF;
  RETURN s;
END $$;

CREATE OR REPLACE FUNCTION dv.int_words(n bigint) RETURNS text LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE mrd int; mil int; th int; r int; s text := '';
BEGIN
  IF n = 0 THEN RETURN 'zéro'; END IF;
  IF n < 0 OR n > 999999999999 THEN RETURN n::text; END IF;
  mrd := (n / 1000000000)::int; mil := ((n / 1000000) % 1000)::int; th := ((n / 1000) % 1000)::int; r := (n % 1000)::int;
  IF mrd > 0 THEN s := dv.words_below_1000(mrd, true) || ' milliard' || CASE WHEN mrd > 1 THEN 's' ELSE '' END; END IF;
  IF mil > 0 THEN s := s || ' ' || dv.words_below_1000(mil, true) || ' million' || CASE WHEN mil > 1 THEN 's' ELSE '' END; END IF;
  IF th = 1 THEN s := s || ' mille';
  ELSIF th > 1 THEN s := s || ' ' || dv.words_below_1000(th, false) || ' mille'; END IF;
  IF r > 0 THEN s := s || ' ' || dv.words_below_1000(r, true); END IF;
  RETURN btrim(s);
END $$;

CREATE OR REPLACE FUNCTION dv.amount_words(p numeric) RETURNS text LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE da bigint := trunc(round(p, 2)); ct int := ((round(p, 2) - trunc(round(p, 2))) * 100)::int; s text;
BEGIN
  s := dv.int_words(da) || CASE WHEN da <= 1 THEN ' dinar algérien' ELSE ' dinars algériens' END;
  IF ct > 0 THEN s := s || ' et ' || dv.int_words(ct) || ' centime' || CASE WHEN ct > 1 THEN 's' ELSE '' END; END IF;
  RETURN upper(left(s, 1)) || substr(s, 2);
END $$;

-- ------------------------------------------------------------------ état d'un devis
CREATE OR REPLACE FUNCTION dv.cur_version(p_quote int) RETURNS dv.quote_versions LANGUAGE sql STABLE AS $$
  SELECT * FROM dv.quote_versions WHERE quote_id = p_quote ORDER BY n DESC LIMIT 1 $$;

CREATE OR REPLACE FUNCTION dv.issued_version(p_quote int) RETURNS dv.quote_versions LANGUAGE sql STABLE AS $$
  SELECT * FROM dv.quote_versions WHERE quote_id = p_quote AND issued_at IS NOT NULL ORDER BY n DESC LIMIT 1 $$;

-- Statut affiché : « expired » = envoyé dont la date de validité est passée (calculé, jamais stocké)
CREATE OR REPLACE FUNCTION dv.eff_status(p_quote int) RETURNS text LANGUAGE sql STABLE AS $$
  SELECT CASE WHEN q.status = 'sent' AND (dv.issued_version(q.id)).valid_until < dv.today() THEN 'expired' ELSE q.status END
  FROM dv.quotes q WHERE q.id = p_quote $$;

-- Verrou de modification : 10 minutes, renouvelé tant que l'éditeur est ouvert
CREATE OR REPLACE FUNCTION dv.check_lock(p_quote int, p_uid int) RETURNS void LANGUAGE plpgsql AS $$
DECLARE q dv.quotes; v_name text;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = p_quote;
  IF q.lock_user IS NOT NULL AND q.lock_user <> p_uid AND q.lock_at > now() - interval '10 minutes' THEN
    SELECT full_name INTO v_name FROM dv.users WHERE id = q.lock_user;
    PERFORM dv.err('DV409', 'Ce devis est en cours de modification par ' || v_name);
  END IF;
END $$;

-- Options d'une version (avec lignes et montant en lettres), pour l'affichage et le PDF
CREATE OR REPLACE FUNCTION dv.version_json(p_version int) RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object(
    'id', v.id, 'n', v.n, 'objet', v.objet, 'client', v.client, 'tva_enabled', v.tva_enabled, 'tva_rate', v.tva_rate,
    'validity_days', v.validity_days, 'conditions', v.conditions, 'notes', v.notes, 'issued_at', v.issued_at,
    'valid_until', v.valid_until, 'created_at', v.created_at, 'created_by_name', u.full_name,
    'company', v.company, 'show_legal', v.show_legal, 'payment_method', v.payment_method, 'payment_days', v.payment_days, 'due_date', v.due_date,
    'options', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'id', o.id, 'pos', o.pos, 'label', chr(64 + o.pos), 'title', o.title,
        'discount_type', o.discount_type, 'discount_value', o.discount_value,
        'total_ht', o.total_ht, 'discount', o.discount, 'ht_net', o.ht_net, 'tva', o.tva, 'ttc', o.ttc,
        'timbre', o.timbre, 'net', o.net, 'words', dv.amount_words(o.net),
        'lines', coalesce((SELECT jsonb_agg(jsonb_build_object('id', l.id, 'product_id', l.product_id, 'name', l.name, 'ref', l.ref,
                   'extra', l.extra, 'unit', l.unit, 'qty', l.qty, 'price', l.price, 'total', l.total) ORDER BY l.pos)
                   FROM dv.quote_lines l WHERE l.option_id = o.id), '[]'::jsonb)
      ) ORDER BY o.pos) FROM dv.quote_options o WHERE o.version_id = v.id), '[]'::jsonb))
  FROM dv.quote_versions v JOIN dv.users u ON u.id = v.created_by WHERE v.id = p_version $$;

CREATE OR REPLACE FUNCTION dv.client_json(c dv.clients) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
  SELECT jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone, 'city', c.city, 'address', c.address,
    'email', c.email, 'rc', c.rc, 'nif', c.nif, 'nis', c.nis, 'art', c.art, 'company_id', c.company_id) $$;

-- Journal immuable : aucune modification ni suppression
CREATE OR REPLACE FUNCTION dv.audit_immutable() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION USING ERRCODE = 'DV409', MESSAGE = 'Le journal ne peut pas être modifié'; END $$;
DROP TRIGGER IF EXISTS audit_immutable ON dv.audit_log;
CREATE TRIGGER audit_immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON dv.audit_log FOR EACH STATEMENT EXECUTE FUNCTION dv.audit_immutable();

-- Version émise = figée : ni ses options ni ses lignes ne peuvent changer (protection en plus des fonctions api)
CREATE OR REPLACE FUNCTION dv.frozen_guard() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE v_issued timestamptz; v_ver int;
BEGIN
  IF TG_TABLE_NAME = 'quote_lines' THEN
    SELECT o.version_id INTO v_ver FROM dv.quote_options o WHERE o.id = coalesce(NEW.option_id, OLD.option_id);
  ELSE v_ver := coalesce(NEW.version_id, OLD.version_id); END IF;
  SELECT issued_at INTO v_issued FROM dv.quote_versions WHERE id = v_ver;
  IF v_issued IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'DV409', MESSAGE = 'Version émise : lecture seule (créez une nouvelle version)';
  END IF;
  RETURN coalesce(NEW, OLD);
END $$;
DROP TRIGGER IF EXISTS frozen_guard ON dv.quote_options;
CREATE TRIGGER frozen_guard BEFORE INSERT OR UPDATE OR DELETE ON dv.quote_options FOR EACH ROW EXECUTE FUNCTION dv.frozen_guard();
DROP TRIGGER IF EXISTS frozen_guard ON dv.quote_lines;
CREATE TRIGGER frozen_guard BEFORE INSERT OR UPDATE OR DELETE ON dv.quote_lines FOR EACH ROW EXECUTE FUNCTION dv.frozen_guard();


-- ------------------------------------------------------------------ suivi d'une facture : payé, reste, état
-- état : unpaid (non payée), partial (partiellement payée), paid (payée), overdue (en retard : échéance passée et reste > 0)
CREATE OR REPLACE FUNCTION dv.pay_state(p_quote int) RETURNS jsonb LANGUAGE sql STABLE AS $$
  WITH f AS (
    SELECT q.id, q.status, iv.due_date, coalesce((SELECT o.net FROM dv.quote_options o WHERE o.version_id = iv.id ORDER BY o.pos LIMIT 1), 0) AS total,
           coalesce((SELECT sum(amount) FROM dv.payments p WHERE p.quote_id = q.id AND p.cancelled_at IS NULL), 0) AS paid
    FROM dv.quotes q
    LEFT JOIN LATERAL (SELECT * FROM dv.quote_versions WHERE quote_id = q.id AND issued_at IS NOT NULL ORDER BY n DESC LIMIT 1) iv ON true
    WHERE q.id = p_quote)
  SELECT jsonb_build_object('total', total, 'paid', paid, 'remaining', total - paid, 'due_date', due_date,
    'days_late', CASE WHEN due_date < dv.today() AND total - paid > 0 THEN dv.today() - due_date ELSE 0 END,
    'state', CASE WHEN status = 'cancelled' THEN 'cancelled' WHEN status = 'draft' THEN 'draft'
                  WHEN total - paid <= 0 THEN 'paid' WHEN due_date < dv.today() THEN 'overdue'
                  WHEN paid > 0 THEN 'partial' ELSE 'unpaid' END)
  FROM f $$;

-- ------------------------------------------------------------------ mise en page par défaut d'un type de document
-- blocks : ordre des blocs ; columns : ordre, libellé et largeur (mm) des colonnes du tableau ; fields : éléments affichés.
CREATE OR REPLACE FUNCTION dv.default_layout(p_type text) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
  SELECT jsonb_build_object(
    'title', CASE p_type WHEN 'proforma' THEN 'FACTURE PROFORMA' WHEN 'facture' THEN 'FACTURE' ELSE 'DEVIS' END,
    'blocks', jsonb_build_array(
      jsonb_build_object('id', 'header', 'show', true), jsonb_build_object('id', 'client', 'show', true),
      jsonb_build_object('id', 'objet', 'show', true), jsonb_build_object('id', 'lines', 'show', true),
      jsonb_build_object('id', 'payment', 'show', p_type <> 'devis'), jsonb_build_object('id', 'conditions', 'show', p_type <> 'facture'),
      jsonb_build_object('id', 'notes', 'show', true), jsonb_build_object('id', 'sign', 'show', true),
      jsonb_build_object('id', 'footer', 'show', true)),
    'columns', jsonb_build_array(
      jsonb_build_object('id', 'n', 'label', '#', 'show', true, 'width', 8),
      jsonb_build_object('id', 'ref', 'label', 'Réf.', 'show', false, 'width', 20),
      jsonb_build_object('id', 'designation', 'label', 'Désignation', 'show', true, 'width', NULL),
      jsonb_build_object('id', 'qty', 'label', 'Qté', 'show', true, 'width', 17),
      jsonb_build_object('id', 'unit', 'label', 'Unité', 'show', true, 'width', 17),
      jsonb_build_object('id', 'price', 'label', 'P.U. HT', 'show', true, 'width', 28),
      jsonb_build_object('id', 'total', 'label', 'Montant HT', 'show', true, 'width', 30)),
    'fields', jsonb_build_object('logo', true, 'activity', true, 'address', true, 'phone', true, 'email', true,
      'legal', true, 'validity', p_type <> 'facture', 'client_phone', true, 'client_address', true, 'client_legal', true,
      'words', true, 'rib', true, 'sign_client', p_type <> 'facture', 'sign_company', true, 'stripes', true)) $$;
