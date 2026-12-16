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

-- ------------------------------------------------------------------ numérotation D-AAAA-NNNN
-- Attribuée à la première émission (PDF ou envoi), compteur protégé, repart à 1 chaque année
-- (ou au « numéro de départ » choisi dans les réglages), jamais réutilisée.
CREATE OR REPLACE FUNCTION dv.next_number() RETURNS text LANGUAGE plpgsql AS $$
DECLARE y int := extract(year FROM dv.today()); v int; v_start int;
BEGIN
  v_start := greatest(1, coalesce((dv.setting('number_start') ->> 'n')::int, 1));
  IF coalesce((dv.setting('number_start') ->> 'year')::int, y) <> y THEN v_start := 1; END IF;
  INSERT INTO dv.counters VALUES (y, v_start)
  ON CONFLICT (year) DO UPDATE SET n = dv.counters.n + 1 RETURNING n INTO v;
  RETURN 'D-' || y || '-' || lpad(v::text, 4, '0');
END $$;

-- ------------------------------------------------------------------ calcul d'une option
-- Ordre fixe (arrondi à 2 décimales à chaque étape) :
--   ligne = qté × P.U. HT ; Total HT = somme des lignes ; remise = % de HT ou montant fixe (≤ HT) ;
--   HT net = HT − remise ; TVA = HT net × taux (si activée) ; TTC = HT net + TVA.
CREATE OR REPLACE FUNCTION dv.calc_option(p_option int) RETURNS void LANGUAGE plpgsql AS $$
DECLARE o dv.quote_options; v dv.quote_versions; v_ht numeric; v_disc numeric; v_net numeric; v_tva numeric;
BEGIN
  SELECT * INTO o FROM dv.quote_options WHERE id = p_option;
  SELECT * INTO v FROM dv.quote_versions WHERE id = o.version_id;
  UPDATE dv.quote_lines SET total = round(qty * price, 2) WHERE option_id = p_option;
  SELECT coalesce(sum(total), 0) INTO v_ht FROM dv.quote_lines WHERE option_id = p_option;
  v_disc := CASE o.discount_type
    WHEN 'pct' THEN round(v_ht * o.discount_value / 100, 2)
    WHEN 'amount' THEN o.discount_value
    ELSE 0 END;
  IF v_disc > v_ht THEN PERFORM dv.err('DV422', 'La remise ne peut pas dépasser le total HT'); END IF;
  v_net := v_ht - v_disc;
  v_tva := CASE WHEN v.tva_enabled THEN round(v_net * v.tva_rate / 100, 2) ELSE 0 END;
  UPDATE dv.quote_options SET total_ht = v_ht, discount = v_disc, ht_net = v_net, tva = v_tva, ttc = v_net + v_tva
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
    'options', coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'id', o.id, 'pos', o.pos, 'label', chr(64 + o.pos), 'title', o.title,
        'discount_type', o.discount_type, 'discount_value', o.discount_value,
        'total_ht', o.total_ht, 'discount', o.discount, 'ht_net', o.ht_net, 'tva', o.tva, 'ttc', o.ttc,
        'words', dv.amount_words(o.ttc),
        'lines', coalesce((SELECT jsonb_agg(jsonb_build_object('id', l.id, 'product_id', l.product_id, 'name', l.name,
                   'unit', l.unit, 'qty', l.qty, 'price', l.price, 'total', l.total) ORDER BY l.pos)
                   FROM dv.quote_lines l WHERE l.option_id = o.id), '[]'::jsonb)
      ) ORDER BY o.pos) FROM dv.quote_options o WHERE o.version_id = v.id), '[]'::jsonb))
  FROM dv.quote_versions v JOIN dv.users u ON u.id = v.created_by WHERE v.id = p_version $$;

CREATE OR REPLACE FUNCTION dv.client_json(c dv.clients) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
  SELECT jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone, 'city', c.city, 'address', c.address,
    'email', c.email, 'rc', c.rc, 'nif', c.nif) $$;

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
