-- Devis23 — API (fonctions appelées par le serveur). Chaque fonction vérifie l'utilisateur et ses droits.
-- Rejouable : CREATE OR REPLACE.
SET search_path = dv, public;

-- ================================================================== session et utilisateurs
CREATE OR REPLACE FUNCTION api.login(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE u dv.users; v_user text := lower(btrim(coalesce(p ->> 'username', '')));
BEGIN
  SELECT * INTO u FROM dv.users WHERE username = v_user;
  IF NOT FOUND OR NOT u.active THEN RETURN jsonb_build_object('error', 'Identifiant ou mot de passe incorrect'); END IF;
  IF u.locked_until > now() THEN
    RETURN jsonb_build_object('error', 'Compte bloqué quelques minutes après 5 essais. Réessayez plus tard.');
  END IF;
  IF u.pass_hash <> crypt(coalesce(p ->> 'password', ''), u.pass_hash) THEN
    UPDATE dv.users SET failed_logins = failed_logins + 1,
      locked_until = CASE WHEN failed_logins + 1 >= 5 THEN now() + interval '10 minutes' END
    WHERE id = u.id;
    PERFORM dv.audit(u.id, 'login_failed', v_user, jsonb_build_object('ip', p ->> 'ip'));
    RETURN jsonb_build_object('error', 'Identifiant ou mot de passe incorrect');
  END IF;
  UPDATE dv.users SET failed_logins = 0, locked_until = NULL, last_login_at = now() WHERE id = u.id;
  PERFORM dv.audit(u.id, 'login', v_user, jsonb_build_object('ip', p ->> 'ip'));
  RETURN jsonb_build_object('id', u.id, 'tv', u.token_version, 'must_change_pw', u.must_change_pw);
END $$;

CREATE OR REPLACE FUNCTION api.me(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE u dv.users;
BEGIN
  SELECT * INTO u FROM dv.users WHERE id = dv.uid();
  RETURN jsonb_build_object('id', u.id, 'username', u.username, 'full_name', u.full_name, 'role', u.role,
    'must_change_pw', u.must_change_pw,
    'company_name', coalesce(dv.setting('company') ->> 'name', ''));
END $$;

CREATE OR REPLACE FUNCTION dv.check_new_password(p_pw text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF length(coalesce(p_pw, '')) < 8 OR p_pw !~ '[0-9]' OR p_pw !~ '[A-Za-z]' THEN
    PERFORM dv.err('DV422', 'Mot de passe : 8 caractères minimum, avec des lettres et des chiffres');
  END IF;
END $$;

CREATE OR REPLACE FUNCTION api.change_password(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); u dv.users;
BEGIN
  SELECT * INTO u FROM dv.users WHERE id = v_uid;
  IF u.pass_hash <> crypt(coalesce(p ->> 'old', ''), u.pass_hash) THEN PERFORM dv.err('DV422', 'Ancien mot de passe incorrect'); END IF;
  PERFORM dv.check_new_password(p ->> 'new');
  IF p ->> 'new' = p ->> 'old' THEN PERFORM dv.err('DV422', 'Choisissez un mot de passe différent'); END IF;
  UPDATE dv.users SET pass_hash = crypt(p ->> 'new', gen_salt('bf', 10)), must_change_pw = false,
    token_version = token_version + 1 WHERE id = v_uid RETURNING * INTO u;
  PERFORM dv.audit(v_uid, 'password_changed', u.username);
  RETURN jsonb_build_object('tv', u.token_version);
END $$;

CREATE OR REPLACE FUNCTION api.users_list(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
BEGIN
  PERFORM dv.need_admin();
  RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'username', username, 'full_name', full_name, 'role', role,
    'active', active, 'last_login_at', last_login_at) ORDER BY id) FROM dv.users), '[]');
END $$;

CREATE OR REPLACE FUNCTION api.user_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need_admin(); v_id int := (p ->> 'id')::int; u dv.users;
BEGIN
  IF coalesce(p ->> 'role', 'employee') NOT IN ('admin', 'employee') THEN PERFORM dv.err('DV422', 'Rôle invalide'); END IF;
  IF v_id IS NULL THEN
    PERFORM dv.check_new_password(p ->> 'password');
    IF EXISTS (SELECT 1 FROM dv.users WHERE username = lower(btrim(p ->> 'username'))) THEN
      PERFORM dv.err('DV409', 'Cet identifiant existe déjà');
    END IF;
    IF lower(btrim(coalesce(p ->> 'username', ''))) !~ '^[a-z0-9._-]{3,32}$' THEN
      PERFORM dv.err('DV422', 'Identifiant : 3 à 32 caractères (lettres minuscules, chiffres, . _ -)');
    END IF;
    INSERT INTO dv.users (username, full_name, role, pass_hash, must_change_pw)
    VALUES (lower(btrim(p ->> 'username')), btrim(p ->> 'full_name'), coalesce(p ->> 'role', 'employee'),
            crypt(p ->> 'password', gen_salt('bf', 10)), true) RETURNING * INTO u;
    PERFORM dv.audit(v_uid, 'user_created', u.username);
  ELSE
    SELECT * INTO u FROM dv.users WHERE id = v_id;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Utilisateur introuvable'); END IF;
    IF v_id = v_uid AND (coalesce((p ->> 'active')::boolean, true) = false OR coalesce(p ->> 'role', u.role) <> 'admin') THEN
      PERFORM dv.err('DV422', 'Vous ne pouvez pas retirer vos propres droits d''administrateur');
    END IF;
    UPDATE dv.users SET full_name = coalesce(btrim(p ->> 'full_name'), full_name), role = coalesce(p ->> 'role', role),
      active = coalesce((p ->> 'active')::boolean, active),
      token_version = token_version + CASE WHEN coalesce((p ->> 'active')::boolean, active) <> active OR coalesce(p ->> 'role', role) <> role THEN 1 ELSE 0 END
    WHERE id = v_id RETURNING * INTO u;
    IF dv.txt(p, 'password') IS NOT NULL THEN
      PERFORM dv.check_new_password(p ->> 'password');
      UPDATE dv.users SET pass_hash = crypt(p ->> 'password', gen_salt('bf', 10)), must_change_pw = true,
        token_version = token_version + 1, failed_logins = 0, locked_until = NULL WHERE id = v_id;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM dv.users WHERE role = 'admin' AND active) THEN
      PERFORM dv.err('DV422', 'Il faut au moins un administrateur actif');
    END IF;
    PERFORM dv.audit(v_uid, 'user_updated', u.username);
  END IF;
  RETURN jsonb_build_object('id', u.id);
END $$;

-- ================================================================== réglages
CREATE OR REPLACE FUNCTION api.settings_get(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
BEGIN
  PERFORM dv.uid();
  RETURN jsonb_build_object(
    'company', coalesce(dv.setting('company'), '{}'),
    'tva_rate', coalesce((dv.setting('tva') ->> 'rate')::numeric, 19),
    'tva_default', coalesce((dv.setting('tva') ->> 'enabled')::boolean, true),
    'validity_days', coalesce((dv.setting('validity_days') #>> '{}')::int, 30),
    'conditions', coalesce(dv.setting('conditions') #>> '{}', ''),
    'number_start', coalesce((dv.setting('number_start') ->> 'n')::int, 1),
    'next_number_preview', (SELECT 'D-' || extract(year FROM dv.today()) || '-' || lpad((coalesce(
        (SELECT n + 1 FROM dv.counters WHERE year = extract(year FROM dv.today())),
        greatest(1, coalesce((dv.setting('number_start') ->> 'n')::int, 1))))::text, 4, '0')),
    'has_logo', EXISTS (SELECT 1 FROM dv.logo),
    'logo_at', (SELECT updated_at FROM dv.logo));
END $$;

CREATE OR REPLACE FUNCTION api.settings_set(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need_admin(); c jsonb; k text; v_n int; v_rate numeric; v_days int;
BEGIN
  IF p ? 'company' THEN
    c := '{}';
    FOREACH k IN ARRAY ARRAY['name','activity','address','city','phone','phone2','email','rc','nif','nis','art','rib','bank'] LOOP
      IF length(coalesce(p -> 'company' ->> k, '')) > 200 THEN PERFORM dv.err('DV422', 'Texte trop long : ' || k); END IF;
      c := c || jsonb_build_object(k, coalesce(btrim(p -> 'company' ->> k), ''));
    END LOOP;
    INSERT INTO dv.settings VALUES ('company', c, now(), v_uid) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now(), updated_by = v_uid;
  END IF;
  IF p ? 'tva_rate' OR p ? 'tva_default' THEN
    v_rate := coalesce(dv.num(p, 'tva_rate', 'Taux de TVA'), 19);
    IF v_rate < 0 OR v_rate > 100 THEN PERFORM dv.err('DV422', 'Taux de TVA invalide'); END IF;
    INSERT INTO dv.settings VALUES ('tva', jsonb_build_object('rate', v_rate, 'enabled', coalesce((p ->> 'tva_default')::boolean, true)), now(), v_uid)
    ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now(), updated_by = v_uid;
  END IF;
  IF p ? 'validity_days' THEN
    v_days := dv.num(p, 'validity_days', 'Validité')::int;
    IF v_days NOT BETWEEN 1 AND 365 THEN PERFORM dv.err('DV422', 'Validité : de 1 à 365 jours'); END IF;
    INSERT INTO dv.settings VALUES ('validity_days', to_jsonb(v_days), now(), v_uid)
    ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now(), updated_by = v_uid;
  END IF;
  IF p ? 'conditions' THEN
    IF length(p ->> 'conditions') > 2000 THEN PERFORM dv.err('DV422', 'Conditions : 2000 caractères maximum'); END IF;
    INSERT INTO dv.settings VALUES ('conditions', to_jsonb(coalesce(p ->> 'conditions', '')), now(), v_uid)
    ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now(), updated_by = v_uid;
  END IF;
  IF p ? 'number_start' THEN
    v_n := dv.num(p, 'number_start', 'Numéro de départ')::int;
    IF v_n NOT BETWEEN 1 AND 9999 THEN PERFORM dv.err('DV422', 'Numéro de départ : de 1 à 9999'); END IF;
    -- jamais en arrière : un numéro déjà attribué cette année ne peut pas être réutilisé
    IF EXISTS (SELECT 1 FROM dv.counters WHERE year = extract(year FROM dv.today()) AND n >= v_n) THEN
      PERFORM dv.err('DV422', 'Ce numéro est déjà utilisé cette année ; choisissez un numéro plus grand');
    END IF;
    INSERT INTO dv.settings VALUES ('number_start', jsonb_build_object('n', v_n, 'year', extract(year FROM dv.today())::int), now(), v_uid)
    ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now(), updated_by = v_uid;
    -- le compteur de l'année reprend au numéro choisi
    UPDATE dv.counters SET n = v_n - 1 WHERE year = extract(year FROM dv.today());
  END IF;
  PERFORM dv.audit(v_uid, 'settings_updated', NULL, p - 'company');
  RETURN api.settings_get('{}');
END $$;

-- Logo : le serveur a déjà vérifié le contenu ; la base revérifie la signature PNG / JPEG
CREATE OR REPLACE FUNCTION api.logo_set(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need_admin(); b bytea; v_mime text;
BEGIN
  IF coalesce(p ->> 'remove', 'false')::boolean THEN
    DELETE FROM dv.logo; PERFORM dv.audit(v_uid, 'logo_removed', NULL); RETURN jsonb_build_object('ok', true);
  END IF;
  b := decode(coalesce(p ->> 'data', ''), 'base64');
  IF substring(b FROM 1 FOR 8) = '\x89504e470d0a1a0a'::bytea THEN v_mime := 'image/png';
  ELSIF substring(b FROM 1 FOR 3) = '\xffd8ff'::bytea THEN v_mime := 'image/jpeg';
  ELSE PERFORM dv.err('DV422', 'Le logo doit être une image PNG ou JPEG'); END IF;
  IF octet_length(b) > 1048576 THEN PERFORM dv.err('DV422', 'Logo : 1 Mo maximum'); END IF;
  INSERT INTO dv.logo VALUES (1, v_mime, b, now()) ON CONFLICT (id) DO UPDATE SET mime = EXCLUDED.mime, data = EXCLUDED.data, updated_at = now();
  PERFORM dv.audit(v_uid, 'logo_updated', NULL);
  RETURN jsonb_build_object('ok', true);
END $$;

CREATE OR REPLACE FUNCTION api.logo_get(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
BEGIN
  PERFORM dv.uid();
  RETURN (SELECT jsonb_build_object('mime', mime, 'data', encode(data, 'base64')) FROM dv.logo);
END $$;

-- ================================================================== clients
CREATE OR REPLACE FUNCTION api.clients_list(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_q text := '%' || lower(coalesce(btrim(p ->> 'q'), '')) || '%';
BEGIN
  PERFORM dv.uid();
  RETURN coalesce((SELECT jsonb_agg(x ORDER BY x ->> 'name') FROM (
    SELECT dv.client_json(c) || jsonb_build_object('archived', c.archived,
      'quotes', (SELECT count(*) FROM dv.quotes q WHERE q.client_id = c.id AND q.status <> 'cancelled')) AS x
    FROM dv.clients c
    WHERE (c.archived = coalesce((p ->> 'archived')::boolean, false))
      AND (lower(c.name) LIKE v_q OR coalesce(c.phone, '') LIKE v_q OR lower(coalesce(c.city, '')) LIKE v_q)
    LIMIT 500) s), '[]');
END $$;

CREATE OR REPLACE FUNCTION api.client_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); v_id int := (p ->> 'id')::int; c dv.clients; v_phone text;
BEGIN
  IF length(coalesce(dv.txt(p, 'name'), '')) < 2 THEN PERFORM dv.err('DV422', 'Nom du client : 2 caractères minimum'); END IF;
  v_phone := nullif(regexp_replace(coalesce(p ->> 'phone', ''), '[^0-9+ ]', '', 'g'), '');
  IF v_phone IS NOT NULL AND v_phone !~ '^\+?[0-9 ]{6,20}$' THEN PERFORM dv.err('DV422', 'Numéro de téléphone invalide'); END IF;
  IF dv.txt(p, 'email') IS NOT NULL AND dv.txt(p, 'email') !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' THEN PERFORM dv.err('DV422', 'Adresse e-mail invalide'); END IF;
  IF v_id IS NULL THEN
    INSERT INTO dv.clients (name, phone, city, address, email, rc, nif, notes, created_by)
    VALUES (dv.txt(p, 'name'), v_phone, dv.txt(p, 'city'), dv.txt(p, 'address'), dv.txt(p, 'email'),
            dv.txt(p, 'rc'), dv.txt(p, 'nif'), dv.txt(p, 'notes'), v_uid) RETURNING * INTO c;
    PERFORM dv.audit(v_uid, 'client_created', c.name);
  ELSE
    UPDATE dv.clients SET name = dv.txt(p, 'name'), phone = v_phone, city = dv.txt(p, 'city'), address = dv.txt(p, 'address'),
      email = dv.txt(p, 'email'), rc = dv.txt(p, 'rc'), nif = dv.txt(p, 'nif'), notes = dv.txt(p, 'notes'),
      archived = coalesce((p ->> 'archived')::boolean, archived)
    WHERE id = v_id RETURNING * INTO c;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Client introuvable'); END IF;
    PERFORM dv.audit(v_uid, 'client_updated', c.name);
  END IF;
  RETURN dv.client_json(c) || jsonb_build_object('archived', c.archived, 'notes', c.notes);
END $$;

CREATE OR REPLACE FUNCTION api.client_get(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE c dv.clients;
BEGIN
  PERFORM dv.uid();
  SELECT * INTO c FROM dv.clients WHERE id = (p ->> 'id')::int;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Client introuvable'); END IF;
  RETURN dv.client_json(c) || jsonb_build_object('archived', c.archived, 'notes', c.notes);
END $$;

-- ================================================================== catalogue
CREATE OR REPLACE FUNCTION api.catalogue_get(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_all boolean := coalesce((p ->> 'all')::boolean, false);
BEGIN
  PERFORM dv.uid();
  RETURN jsonb_build_object(
    'categories', coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'name', name, 'archived', archived) ORDER BY sort, name)
                   FROM dv.categories WHERE v_all OR NOT archived), '[]'),
    'products', coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'name', name, 'ref', ref, 'category_id', category_id,
                   'unit', unit, 'price', price, 'description', description, 'archived', archived) ORDER BY name)
                 FROM dv.products WHERE v_all OR NOT archived), '[]'),
    'packs', coalesce((SELECT jsonb_agg(jsonb_build_object('id', k.id, 'name', k.name, 'description', k.description, 'archived', k.archived,
                 'items', coalesce((SELECT jsonb_agg(jsonb_build_object('product_id', i.product_id, 'qty', i.qty, 'name', pr.name,
                              'unit', pr.unit, 'price', pr.price, 'archived', pr.archived) ORDER BY i.sort)
                            FROM dv.pack_items i JOIN dv.products pr ON pr.id = i.product_id WHERE i.pack_id = k.id), '[]'),
                 'total', (SELECT coalesce(sum(round(i.qty * pr.price, 2)), 0) FROM dv.pack_items i JOIN dv.products pr ON pr.id = i.product_id WHERE i.pack_id = k.id)
               ) ORDER BY k.name) FROM dv.packs k WHERE v_all OR NOT k.archived), '[]'));
END $$;

CREATE OR REPLACE FUNCTION api.category_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need_admin(); v_id int := (p ->> 'id')::int; r dv.categories;
BEGIN
  IF length(coalesce(dv.txt(p, 'name'), '')) < 2 THEN PERFORM dv.err('DV422', 'Nom de catégorie : 2 caractères minimum'); END IF;
  IF v_id IS NULL THEN
    INSERT INTO dv.categories (name, sort) VALUES (dv.txt(p, 'name'), coalesce((SELECT max(sort) + 1 FROM dv.categories), 1)) RETURNING * INTO r;
  ELSE
    UPDATE dv.categories SET name = dv.txt(p, 'name'), archived = coalesce((p ->> 'archived')::boolean, archived)
    WHERE id = v_id RETURNING * INTO r;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Catégorie introuvable'); END IF;
  END IF;
  PERFORM dv.audit(v_uid, 'category_saved', r.name);
  RETURN jsonb_build_object('id', r.id);
END $$;

-- Un article utilisé dans des devis n'est jamais supprimé : il est archivé (les devis gardent leur copie)
CREATE OR REPLACE FUNCTION api.product_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need_admin(); v_id int := (p ->> 'id')::int; r dv.products; v_price numeric;
BEGIN
  IF length(coalesce(dv.txt(p, 'name'), '')) < 2 THEN PERFORM dv.err('DV422', 'Désignation : 2 caractères minimum'); END IF;
  v_price := dv.num(p, 'price', 'Prix');
  IF v_price < 0 OR v_price > 999999999.99 THEN PERFORM dv.err('DV422', 'Prix invalide'); END IF;
  IF coalesce(p ->> 'unit', 'u') NOT IN ('u', 'm', 'ml', 'm2', 'forfait', 'h', 'jour', 'lot') THEN PERFORM dv.err('DV422', 'Unité invalide'); END IF;
  IF (p ->> 'category_id') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dv.categories WHERE id = (p ->> 'category_id')::int) THEN
    PERFORM dv.err('DV422', 'Catégorie introuvable');
  END IF;
  IF dv.txt(p, 'ref') IS NOT NULL AND EXISTS (SELECT 1 FROM dv.products WHERE lower(ref) = lower(dv.txt(p, 'ref')) AND NOT archived AND id IS DISTINCT FROM v_id) THEN
    PERFORM dv.err('DV409', 'Cette référence existe déjà');
  END IF;
  IF v_id IS NULL THEN
    INSERT INTO dv.products (name, ref, category_id, unit, price, description)
    VALUES (dv.txt(p, 'name'), dv.txt(p, 'ref'), (p ->> 'category_id')::int, coalesce(p ->> 'unit', 'u'), v_price, dv.txt(p, 'description'))
    RETURNING * INTO r;
    PERFORM dv.audit(v_uid, 'product_created', r.name, jsonb_build_object('price', r.price));
  ELSE
    UPDATE dv.products SET name = dv.txt(p, 'name'), ref = dv.txt(p, 'ref'), category_id = (p ->> 'category_id')::int,
      unit = coalesce(p ->> 'unit', 'u'), price = v_price, description = dv.txt(p, 'description'),
      archived = coalesce((p ->> 'archived')::boolean, archived), updated_at = now()
    WHERE id = v_id RETURNING * INTO r;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Article introuvable'); END IF;
    PERFORM dv.audit(v_uid, 'product_updated', r.name, jsonb_build_object('price', r.price, 'archived', r.archived));
  END IF;
  RETURN jsonb_build_object('id', r.id, 'name', r.name, 'unit', r.unit, 'price', r.price);
END $$;

CREATE OR REPLACE FUNCTION api.pack_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need_admin(); v_id int := (p ->> 'id')::int; r dv.packs; it jsonb; i int := 0;
BEGIN
  IF length(coalesce(dv.txt(p, 'name'), '')) < 2 THEN PERFORM dv.err('DV422', 'Nom du pack : 2 caractères minimum'); END IF;
  IF coalesce((p ->> 'archived')::boolean, false) = false AND jsonb_array_length(coalesce(p -> 'items', '[]')) = 0 THEN
    PERFORM dv.err('DV422', 'Un pack doit contenir au moins un article');
  END IF;
  IF v_id IS NULL THEN
    INSERT INTO dv.packs (name, description) VALUES (dv.txt(p, 'name'), dv.txt(p, 'description')) RETURNING * INTO r;
  ELSE
    UPDATE dv.packs SET name = dv.txt(p, 'name'), description = dv.txt(p, 'description'),
      archived = coalesce((p ->> 'archived')::boolean, archived) WHERE id = v_id RETURNING * INTO r;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Pack introuvable'); END IF;
  END IF;
  IF p ? 'items' THEN
    DELETE FROM dv.pack_items WHERE pack_id = r.id;
    FOR it IN SELECT * FROM jsonb_array_elements(p -> 'items') LOOP
      i := i + 1;
      IF NOT EXISTS (SELECT 1 FROM dv.products WHERE id = (it ->> 'product_id')::int AND NOT archived) THEN
        PERFORM dv.err('DV422', 'Article du pack introuvable ou archivé');
      END IF;
      IF dv.num(it, 'qty', 'Quantité') <= 0 THEN PERFORM dv.err('DV422', 'La quantité doit être supérieure à 0'); END IF;
      INSERT INTO dv.pack_items (pack_id, product_id, qty, sort) VALUES (r.id, (it ->> 'product_id')::int, dv.num(it, 'qty', 'Quantité'), i)
      ON CONFLICT (pack_id, product_id) DO UPDATE SET qty = dv.pack_items.qty + EXCLUDED.qty;
    END LOOP;
  END IF;
  PERFORM dv.audit(v_uid, 'pack_saved', r.name);
  RETURN jsonb_build_object('id', r.id);
END $$;

-- ================================================================== devis : liste et lecture
CREATE OR REPLACE FUNCTION api.quotes_list(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_q text := '%' || lower(coalesce(btrim(p ->> 'q'), '')) || '%'; v_f text := coalesce(p ->> 'filter', 'all');
        m0 timestamptz := date_trunc('month', now() AT TIME ZONE 'Africa/Algiers') AT TIME ZONE 'Africa/Algiers';
BEGIN
  PERFORM dv.uid();
  RETURN jsonb_build_object(
    'stats', jsonb_build_object(
      'month_count', (SELECT count(*) FROM dv.quotes WHERE created_at >= m0 AND status <> 'cancelled'),
      'month_accepted', (SELECT count(*) FROM dv.quotes WHERE accepted_at >= m0 AND status = 'accepted'),
      'month_accepted_ttc', (SELECT coalesce(sum(o.ttc), 0) FROM dv.quotes q JOIN dv.quote_options o ON o.id = q.accepted_option
                             WHERE q.accepted_at >= m0 AND q.status = 'accepted')),
    'items', coalesce((SELECT jsonb_agg(x ORDER BY (x ->> 'updated_at') DESC) FROM (
      SELECT jsonb_build_object('id', q.id, 'number', q.number, 'status', s.st, 'client', c.name, 'client_phone', c.phone,
        'objet', v.objet, 'version', v.n, 'pending_version', v.issued_at IS NULL AND v.n > 1,
        'options', (SELECT count(*) FROM dv.quote_options WHERE version_id = v.id),
        'ttc', coalesce((SELECT ttc FROM dv.quote_options WHERE id = q.accepted_option),
                        (SELECT min(ttc) FROM dv.quote_options WHERE version_id = coalesce(iv.id, v.id))),
        'ttc_max', (SELECT max(ttc) FROM dv.quote_options WHERE version_id = coalesce(iv.id, v.id)),
        'created_at', q.created_at, 'updated_at', q.updated_at, 'valid_until', iv.valid_until) AS x
      FROM dv.quotes q
      JOIN dv.clients c ON c.id = q.client_id
      JOIN LATERAL (SELECT * FROM dv.quote_versions WHERE quote_id = q.id ORDER BY n DESC LIMIT 1) v ON true
      LEFT JOIN LATERAL (SELECT * FROM dv.quote_versions WHERE quote_id = q.id AND issued_at IS NOT NULL ORDER BY n DESC LIMIT 1) iv ON true
      CROSS JOIN LATERAL (SELECT CASE WHEN q.status = 'sent' AND iv.valid_until < dv.today() THEN 'expired' ELSE q.status END AS st) s
      WHERE (lower(c.name) LIKE v_q OR lower(coalesce(q.number, '')) LIKE v_q OR lower(v.objet) LIKE v_q OR coalesce(c.phone, '') LIKE v_q)
        AND CASE v_f WHEN 'pending' THEN s.st IN ('draft', 'sent')
                     WHEN 'accepted' THEN s.st = 'accepted'
                     WHEN 'refused' THEN s.st = 'refused'
                     WHEN 'expired' THEN s.st = 'expired'
                     WHEN 'cancelled' THEN s.st = 'cancelled'
                     WHEN 'all_inc' THEN true
                     ELSE s.st <> 'cancelled' END
        AND ((p ->> 'client_id') IS NULL OR q.client_id = (p ->> 'client_id')::int)
      ORDER BY q.updated_at DESC LIMIT least(coalesce((p ->> 'limit')::int, 200), 500)) s), '[]'));
END $$;

CREATE OR REPLACE FUNCTION api.quote_get(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes; v dv.quote_versions; iv dv.quote_versions; v_st text; v_lock text; v_admin boolean;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
  IF (p ->> 'n') IS NOT NULL THEN
    SELECT * INTO v FROM dv.quote_versions WHERE quote_id = q.id AND n = (p ->> 'n')::int;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Version introuvable'); END IF;
  ELSE v := dv.cur_version(q.id); END IF;
  iv := dv.issued_version(q.id);
  v_st := dv.eff_status(q.id);
  v_admin := dv.is_admin(v_uid);
  IF q.lock_user IS NOT NULL AND q.lock_user <> v_uid AND q.lock_at > now() - interval '10 minutes' THEN
    SELECT full_name INTO v_lock FROM dv.users WHERE id = q.lock_user;
  END IF;
  RETURN jsonb_build_object(
    'id', q.id, 'number', q.number, 'status', v_st, 'client_id', q.client_id,
    'client', (SELECT dv.client_json(c) FROM dv.clients c WHERE c.id = q.client_id),
    'accepted_option', q.accepted_option, 'accepted_at', q.accepted_at, 'refused_at', q.refused_at, 'sent_at', q.sent_at,
    'cancelled_at', q.cancelled_at, 'cancel_reason', q.cancel_reason, 'created_at', q.created_at,
    'created_by_name', (SELECT full_name FROM dv.users WHERE id = q.created_by),
    'locked_by', v_lock,
    'version', dv.version_json(v.id),
    'is_current', v.id = (dv.cur_version(q.id)).id,
    'issued_n', iv.n,
    -- version remplacée (pour la mention « remplace la version du … » sur le PDF)
    'replaces', (SELECT jsonb_build_object('n', x.n, 'issued_at', x.issued_at) FROM dv.quote_versions x
                 WHERE x.quote_id = q.id AND x.n < v.n AND x.issued_at IS NOT NULL ORDER BY x.n DESC LIMIT 1),
    'versions', (SELECT jsonb_agg(jsonb_build_object('n', x.n, 'issued_at', x.issued_at, 'created_at', x.created_at) ORDER BY x.n)
                 FROM dv.quote_versions x WHERE x.quote_id = q.id),
    'can', jsonb_build_object(
      'edit', q.status <> 'cancelled',
      'issue', q.status <> 'cancelled' AND v.issued_at IS NULL AND v.id = (dv.cur_version(q.id)).id,
      'accept', v_st = 'sent' AND iv.id = (dv.cur_version(q.id)).id,
      'refuse', v_st IN ('sent', 'expired') AND iv.id = (dv.cur_version(q.id)).id,
      'reopen', v_admin AND v_st IN ('accepted', 'refused'),
      'cancel', v_admin AND q.number IS NOT NULL AND q.status <> 'cancelled',
      'delete', q.number IS NULL AND (v_admin OR q.created_by = v_uid),
      'discard_version', v.issued_at IS NULL AND v.n > 1 AND q.status <> 'cancelled'));
END $$;

-- ================================================================== devis : enregistrement
-- Brouillon jamais émis ou nouvelle version non émise : modifiée sur place.
-- Version déjà émise (envoyée, acceptée, refusée, expirée) : une NOUVELLE version est créée, l'ancienne reste en lecture seule.
CREATE OR REPLACE FUNCTION api.quote_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes; v dv.quote_versions; c dv.clients; v_id int := (p ->> 'id')::int;
        o jsonb; l jsonb; v_opt int; i int; j int; v_days int; v_rate numeric; v_unit text; v_qty numeric; v_price numeric;
        v_dtype text; v_dval numeric;
BEGIN
  SELECT * INTO c FROM dv.clients WHERE id = (p ->> 'client_id')::int;
  IF NOT FOUND THEN PERFORM dv.err('DV422', 'Choisissez un client'); END IF;
  IF jsonb_typeof(p -> 'options') IS DISTINCT FROM 'array' OR jsonb_array_length(p -> 'options') = 0 THEN
    PERFORM dv.err('DV422', 'Le devis doit contenir au moins une option');
  END IF;
  IF jsonb_array_length(p -> 'options') > 6 THEN PERFORM dv.err('DV422', '6 options au maximum'); END IF;
  v_days := coalesce(nullif(p ->> 'validity_days', '')::int, (dv.setting('validity_days') #>> '{}')::int, 30);
  IF v_days NOT BETWEEN 1 AND 365 THEN PERFORM dv.err('DV422', 'Validité : de 1 à 365 jours'); END IF;
  IF length(coalesce(p ->> 'objet', '')) > 200 THEN PERFORM dv.err('DV422', 'Objet : 200 caractères maximum'); END IF;
  v_rate := coalesce((dv.setting('tva') ->> 'rate')::numeric, 19);

  IF v_id IS NULL THEN
    INSERT INTO dv.quotes (client_id, created_by) VALUES (c.id, v_uid) RETURNING * INTO q;
    INSERT INTO dv.quote_versions (quote_id, n, objet, client, tva_enabled, tva_rate, validity_days, conditions, notes, created_by)
    VALUES (q.id, 1, coalesce(btrim(p ->> 'objet'), ''), dv.client_json(c),
            coalesce((p ->> 'tva_enabled')::boolean, (dv.setting('tva') ->> 'enabled')::boolean, true), v_rate, v_days,
            coalesce(p ->> 'conditions', dv.setting('conditions') #>> '{}', ''), coalesce(p ->> 'notes', ''), v_uid)
    RETURNING * INTO v;
    PERFORM dv.audit(v_uid, 'quote_created', 'brouillon #' || q.id);
  ELSE
    SELECT * INTO q FROM dv.quotes WHERE id = v_id FOR UPDATE;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
    IF q.status = 'cancelled' THEN PERFORM dv.err('DV409', 'Un devis annulé ne peut plus être modifié'); END IF;
    PERFORM dv.check_lock(q.id, v_uid);
    v := dv.cur_version(q.id);
    IF (p ->> 'base_n') IS NOT NULL AND (p ->> 'base_n')::int <> v.n THEN
      PERFORM dv.err('DV409', 'Ce devis a été modifié entre-temps (version ' || v.n || '). Rouvrez-le.');
    END IF;
    IF v.issued_at IS NULL THEN
      -- modification sur place
      UPDATE dv.quote_versions SET objet = coalesce(btrim(p ->> 'objet'), ''), client = dv.client_json(c),
        tva_enabled = coalesce((p ->> 'tva_enabled')::boolean, tva_enabled), tva_rate = v_rate, validity_days = v_days,
        conditions = coalesce(p ->> 'conditions', conditions), notes = coalesce(p ->> 'notes', notes)
      WHERE id = v.id RETURNING * INTO v;
      DELETE FROM dv.quote_options WHERE version_id = v.id;
    ELSE
      -- nouvelle version (même numéro)
      INSERT INTO dv.quote_versions (quote_id, n, objet, client, tva_enabled, tva_rate, validity_days, conditions, notes, created_by)
      VALUES (q.id, v.n + 1, coalesce(btrim(p ->> 'objet'), ''), dv.client_json(c),
              coalesce((p ->> 'tva_enabled')::boolean, v.tva_enabled), v_rate, v_days,
              coalesce(p ->> 'conditions', v.conditions), coalesce(p ->> 'notes', v.notes), v_uid)
      RETURNING * INTO v;
      PERFORM dv.audit(v_uid, 'quote_new_version', q.number, jsonb_build_object('n', v.n));
    END IF;
    UPDATE dv.quotes SET client_id = c.id, updated_at = now(), lock_user = v_uid, lock_at = now() WHERE id = q.id;
  END IF;

  i := 0;
  FOR o IN SELECT * FROM jsonb_array_elements(p -> 'options') LOOP
    i := i + 1;
    v_dtype := coalesce(nullif(o ->> 'discount_type', ''), 'none');
    IF v_dtype NOT IN ('none', 'pct', 'amount') THEN PERFORM dv.err('DV422', 'Type de remise invalide'); END IF;
    v_dval := CASE WHEN v_dtype = 'none' THEN 0 ELSE dv.num(o, 'discount_value', 'Remise') END;
    IF v_dval < 0 THEN PERFORM dv.err('DV422', 'La remise ne peut pas être négative'); END IF;
    IF v_dtype = 'pct' AND v_dval > 100 THEN PERFORM dv.err('DV422', 'Remise : 100 % maximum'); END IF;
    IF v_dval = 0 THEN v_dtype := 'none'; END IF;
    INSERT INTO dv.quote_options (version_id, pos, title, discount_type, discount_value)
    VALUES (v.id, i, left(coalesce(btrim(o ->> 'title'), ''), 120), v_dtype, v_dval) RETURNING id INTO v_opt;
    IF jsonb_array_length(coalesce(o -> 'lines', '[]')) > 300 THEN PERFORM dv.err('DV422', '300 lignes au maximum par option'); END IF;
    j := 0;
    FOR l IN SELECT * FROM jsonb_array_elements(coalesce(o -> 'lines', '[]')) LOOP
      j := j + 1;
      IF length(coalesce(btrim(l ->> 'name'), '')) = 0 THEN PERFORM dv.err('DV422', 'Ligne ' || j || ' : désignation vide'); END IF;
      v_qty := dv.num(l, 'qty', 'Quantité ligne ' || j);
      IF v_qty <= 0 OR v_qty > 999999 THEN PERFORM dv.err('DV422', 'Ligne ' || j || ' : la quantité doit être supérieure à 0'); END IF;
      IF v_qty <> round(v_qty, 3) THEN PERFORM dv.err('DV422', 'Ligne ' || j || ' : 3 décimales au maximum pour la quantité'); END IF;
      v_price := dv.num(l, 'price', 'Prix ligne ' || j);
      IF v_price < 0 OR v_price > 999999999.99 THEN PERFORM dv.err('DV422', 'Ligne ' || j || ' : prix invalide'); END IF;
      IF v_price <> round(v_price, 2) THEN PERFORM dv.err('DV422', 'Ligne ' || j || ' : 2 décimales au maximum pour le prix'); END IF;
      v_unit := coalesce(nullif(l ->> 'unit', ''), 'u');
      IF v_unit NOT IN ('u', 'm', 'ml', 'm2', 'forfait', 'h', 'jour', 'lot') THEN PERFORM dv.err('DV422', 'Ligne ' || j || ' : unité invalide'); END IF;
      INSERT INTO dv.quote_lines (option_id, pos, product_id, name, unit, qty, price, total)
      VALUES (v_opt, j, (SELECT id FROM dv.products WHERE id = (l ->> 'product_id')::int), left(btrim(l ->> 'name'), 200),
              v_unit, v_qty, v_price, round(v_qty * v_price, 2));
    END LOOP;
    PERFORM dv.calc_option(v_opt);
  END LOOP;
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

-- Verrou « en cours de modification » (appelé à l'ouverture de l'éditeur puis toutes les 2 minutes)
CREATE OR REPLACE FUNCTION api.quote_lock(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes; v_name text;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
  IF coalesce((p ->> 'release')::boolean, false) THEN
    UPDATE dv.quotes SET lock_user = NULL, lock_at = NULL WHERE id = q.id AND lock_user = v_uid;
    RETURN jsonb_build_object('ok', true);
  END IF;
  IF q.lock_user IS NOT NULL AND q.lock_user <> v_uid AND q.lock_at > now() - interval '10 minutes' THEN
    SELECT full_name INTO v_name FROM dv.users WHERE id = q.lock_user;
    RETURN jsonb_build_object('ok', false, 'locked_by', v_name);
  END IF;
  UPDATE dv.quotes SET lock_user = v_uid, lock_at = now() WHERE id = q.id;
  RETURN jsonb_build_object('ok', true);
END $$;

-- ================================================================== devis : émission (PDF / envoi) et statuts
-- Première émission : numéro attribué. Toute émission fige la version et fixe sa date de validité.
CREATE OR REPLACE FUNCTION api.quote_issue(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes; v dv.quote_versions; c dv.clients;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
  IF q.status = 'cancelled' THEN PERFORM dv.err('DV409', 'Devis annulé'); END IF;
  v := dv.cur_version(q.id);
  IF v.issued_at IS NOT NULL THEN RETURN api.quote_get(jsonb_build_object('id', q.id)); END IF;
  PERFORM dv.check_lock(q.id, v_uid);
  IF NOT EXISTS (SELECT 1 FROM dv.quote_options o JOIN dv.quote_lines l ON l.option_id = o.id WHERE o.version_id = v.id) THEN
    PERFORM dv.err('DV422', 'Ajoutez au moins une ligne avant d''émettre le devis');
  END IF;
  IF EXISTS (SELECT 1 FROM dv.quote_options o WHERE o.version_id = v.id AND NOT EXISTS (SELECT 1 FROM dv.quote_lines l WHERE l.option_id = o.id)) THEN
    PERFORM dv.err('DV422', 'Une option est vide : ajoutez des lignes ou supprimez-la');
  END IF;
  SELECT * INTO c FROM dv.clients WHERE id = q.client_id;
  IF q.number IS NULL THEN q.number := dv.next_number(); END IF;
  UPDATE dv.quote_versions SET issued_at = now(), valid_until = dv.today() + validity_days, client = dv.client_json(c) WHERE id = v.id;
  UPDATE dv.quotes SET number = q.number, status = 'sent', sent_at = now(), accepted_option = NULL, accepted_at = NULL,
    refused_at = NULL, updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'quote_issued', q.number, jsonb_build_object('n', v.n, 'was', q.status));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

CREATE OR REPLACE FUNCTION api.quote_accept(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes; iv dv.quote_versions; v_opt int := (p ->> 'option_id')::int; v_n int;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
  IF dv.eff_status(q.id) = 'expired' THEN PERFORM dv.err('DV409', 'Devis expiré : prolongez-le (nouvelle version) avant de l''accepter'); END IF;
  IF q.status <> 'sent' THEN PERFORM dv.err('DV409', 'Seul un devis envoyé peut être accepté'); END IF;
  iv := dv.issued_version(q.id);
  IF iv.id <> (dv.cur_version(q.id)).id THEN
    PERFORM dv.err('DV409', 'Une nouvelle version est en préparation : émettez-la ou abandonnez-la d''abord');
  END IF;
  SELECT count(*) INTO v_n FROM dv.quote_options WHERE version_id = iv.id;
  IF v_opt IS NULL AND v_n = 1 THEN SELECT id INTO v_opt FROM dv.quote_options WHERE version_id = iv.id; END IF;
  IF v_opt IS NULL THEN PERFORM dv.err('DV422', 'Indiquez l''option choisie par le client'); END IF;
  IF NOT EXISTS (SELECT 1 FROM dv.quote_options WHERE id = v_opt AND version_id = iv.id) THEN
    PERFORM dv.err('DV422', 'Cette option n''appartient pas à la version envoyée');
  END IF;
  UPDATE dv.quotes SET status = 'accepted', accepted_option = v_opt, accepted_at = now(), updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'quote_accepted', q.number, jsonb_build_object('option', (SELECT chr(64 + pos) FROM dv.quote_options WHERE id = v_opt)));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

CREATE OR REPLACE FUNCTION api.quote_refuse(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
  IF q.status <> 'sent' THEN PERFORM dv.err('DV409', 'Seul un devis envoyé (ou expiré) peut être marqué refusé'); END IF;
  IF (dv.issued_version(q.id)).id <> (dv.cur_version(q.id)).id THEN
    PERFORM dv.err('DV409', 'Une nouvelle version est en préparation : émettez-la ou abandonnez-la d''abord');
  END IF;
  UPDATE dv.quotes SET status = 'refused', refused_at = now(), updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'quote_refused', q.number, jsonb_build_object('reason', dv.txt(p, 'reason')));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

-- Retour à « Envoyé » (erreur de saisie de l'acceptation ou du refus) : administrateur
CREATE OR REPLACE FUNCTION api.quote_reopen(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need_admin(); q dv.quotes;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
  IF q.status NOT IN ('accepted', 'refused') THEN PERFORM dv.err('DV409', 'Seul un devis accepté ou refusé peut revenir à « Envoyé »'); END IF;
  UPDATE dv.quotes SET status = 'sent', accepted_option = NULL, accepted_at = NULL, refused_at = NULL, updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'quote_reopened', q.number, jsonb_build_object('was', q.status));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

-- Annulation : administrateur, motif obligatoire ; un devis numéroté n'est jamais supprimé
CREATE OR REPLACE FUNCTION api.quote_cancel(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need_admin(); q dv.quotes;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
  IF q.number IS NULL THEN PERFORM dv.err('DV409', 'Un brouillon jamais envoyé se supprime, il ne s''annule pas'); END IF;
  IF q.status = 'cancelled' THEN PERFORM dv.err('DV409', 'Devis déjà annulé'); END IF;
  IF length(coalesce(dv.txt(p, 'reason'), '')) < 3 THEN PERFORM dv.err('DV422', 'Indiquez le motif de l''annulation'); END IF;
  -- une nouvelle version non émise est abandonnée : seule la dernière version émise reste
  DELETE FROM dv.quote_versions WHERE quote_id = q.id AND issued_at IS NULL;
  UPDATE dv.quotes SET status = 'cancelled', cancelled_at = now(), cancelled_by = v_uid, cancel_reason = dv.txt(p, 'reason'),
    lock_user = NULL, lock_at = NULL, updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'quote_cancelled', q.number, jsonb_build_object('reason', dv.txt(p, 'reason'), 'was', q.status));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

-- Suppression : uniquement un brouillon jamais émis (sans numéro), par son auteur ou l'administrateur
CREATE OR REPLACE FUNCTION api.quote_delete(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
  IF q.number IS NOT NULL THEN PERFORM dv.err('DV409', 'Un devis numéroté ne se supprime jamais : il peut être annulé'); END IF;
  IF q.created_by <> v_uid AND NOT dv.is_admin(v_uid) THEN PERFORM dv.err('DV403', 'Seul l''auteur ou l''administrateur peut supprimer ce brouillon'); END IF;
  PERFORM dv.check_lock(q.id, v_uid);
  UPDATE dv.quotes SET duplicated_from = NULL WHERE duplicated_from = q.id;
  DELETE FROM dv.quotes WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'draft_deleted', 'brouillon #' || q.id);
  RETURN jsonb_build_object('ok', true);
END $$;

-- Abandonner une nouvelle version non émise : on revient à la dernière version émise
CREATE OR REPLACE FUNCTION api.quote_discard_version(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes; v dv.quote_versions;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
  v := dv.cur_version(q.id);
  IF v.issued_at IS NOT NULL OR v.n = 1 THEN PERFORM dv.err('DV409', 'Aucune nouvelle version à abandonner'); END IF;
  PERFORM dv.check_lock(q.id, v_uid);
  DELETE FROM dv.quote_versions WHERE id = v.id;
  UPDATE dv.quotes SET updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'version_discarded', q.number, jsonb_build_object('n', v.n));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

-- Dupliquer : nouveau brouillon (nouveau numéro à l'émission), même contenu ; prix du catalogue en option
CREATE OR REPLACE FUNCTION api.quote_duplicate(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); src dv.quotes; sv dv.quote_versions; nq dv.quotes; nv dv.quote_versions; c dv.clients;
        o dv.quote_options; v_opt int; v_upd boolean := coalesce((p ->> 'update_prices')::boolean, false);
BEGIN
  SELECT * INTO src FROM dv.quotes WHERE id = (p ->> 'id')::int;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
  sv := coalesce(dv.issued_version(src.id), dv.cur_version(src.id));
  SELECT * INTO c FROM dv.clients WHERE id = coalesce((p ->> 'client_id')::int, src.client_id);
  IF NOT FOUND THEN PERFORM dv.err('DV422', 'Client introuvable'); END IF;
  INSERT INTO dv.quotes (client_id, created_by, duplicated_from) VALUES (c.id, v_uid, src.id) RETURNING * INTO nq;
  INSERT INTO dv.quote_versions (quote_id, n, objet, client, tva_enabled, tva_rate, validity_days, conditions, notes, created_by)
  VALUES (nq.id, 1, sv.objet, dv.client_json(c), sv.tva_enabled, coalesce((dv.setting('tva') ->> 'rate')::numeric, 19),
          sv.validity_days, sv.conditions, sv.notes, v_uid) RETURNING * INTO nv;
  FOR o IN SELECT * FROM dv.quote_options WHERE version_id = sv.id ORDER BY pos LOOP
    INSERT INTO dv.quote_options (version_id, pos, title, discount_type, discount_value)
    VALUES (nv.id, o.pos, o.title, o.discount_type, o.discount_value) RETURNING id INTO v_opt;
    INSERT INTO dv.quote_lines (option_id, pos, product_id, name, unit, qty, price, total)
    SELECT v_opt, l.pos, l.product_id, l.name, l.unit, l.qty,
           CASE WHEN v_upd AND pr.id IS NOT NULL AND NOT pr.archived THEN pr.price ELSE l.price END, 0
    FROM dv.quote_lines l LEFT JOIN dv.products pr ON pr.id = l.product_id WHERE l.option_id = o.id;
    BEGIN
      PERFORM dv.calc_option(v_opt);
    EXCEPTION WHEN SQLSTATE 'DV422' THEN   -- remise fixe devenue supérieure au total : remise retirée
      UPDATE dv.quote_options SET discount_type = 'none', discount_value = 0 WHERE id = v_opt;
      PERFORM dv.calc_option(v_opt);
    END;
  END LOOP;
  PERFORM dv.audit(v_uid, 'quote_duplicated', coalesce(src.number, 'brouillon #' || src.id), jsonb_build_object('new', nq.id, 'update_prices', v_upd));
  RETURN api.quote_get(jsonb_build_object('id', nq.id));
END $$;

-- ================================================================== journal, sauvegardes, contrôle (serveur)
CREATE OR REPLACE FUNCTION api.audit_list(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
BEGIN
  PERFORM dv.need_admin();
  RETURN coalesce((SELECT jsonb_agg(x) FROM (
    SELECT jsonb_build_object('at', a.at, 'user', u.full_name, 'action', a.action, 'ref', a.ref, 'detail', a.detail) AS x
    FROM dv.audit_log a LEFT JOIN dv.users u ON u.id = a.user_id ORDER BY a.id DESC LIMIT least(coalesce((p ->> 'limit')::int, 200), 1000)) s), '[]');
END $$;

CREATE OR REPLACE FUNCTION api.check_admin(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
BEGIN PERFORM dv.need_admin(); RETURN jsonb_build_object('ok', true); END $$;

CREATE OR REPLACE FUNCTION api.log_event(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int;
BEGIN
  IF NOT dv.is_system() THEN v_uid := dv.uid(); END IF;
  PERFORM dv.audit(v_uid, left(coalesce(p ->> 'action', 'event'), 80), left(p ->> 'ref', 120), p -> 'detail');
  RETURN jsonb_build_object('ok', true);
END $$;

CREATE OR REPLACE FUNCTION api.backup_register(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int;
BEGIN
  IF NOT dv.is_system() THEN v_uid := dv.need_admin(); END IF;
  INSERT INTO dv.backups (kind, at, file_name, size, sha256, local_ok, drive_file_id, drive_error, created_by)
  VALUES (p ->> 'kind', coalesce((p ->> 'at')::timestamptz, now()), p ->> 'file_name', (p ->> 'size')::bigint, p ->> 'sha256',
          coalesce((p ->> 'local_ok')::boolean, true), p ->> 'drive_file_id', p ->> 'drive_error', v_uid)
  ON CONFLICT (file_name) DO UPDATE SET drive_file_id = coalesce(EXCLUDED.drive_file_id, dv.backups.drive_file_id), drive_error = EXCLUDED.drive_error;
  RETURN jsonb_build_object('ok', true);
END $$;

CREATE OR REPLACE FUNCTION api.backups_list(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
BEGIN
  IF NOT dv.is_system() THEN PERFORM dv.need_admin(); END IF;
  RETURN coalesce((SELECT jsonb_agg(x) FROM (SELECT to_jsonb(b) AS x FROM dv.backups b ORDER BY b.at DESC
    LIMIT least(coalesce((p ->> 'limit')::int, 100), 5000)) s), '[]');
END $$;

CREATE OR REPLACE FUNCTION api.backup_forget(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
BEGIN
  IF NOT dv.is_system() THEN PERFORM dv.need_admin(); END IF;
  DELETE FROM dv.backups WHERE id IN (SELECT (jsonb_array_elements_text(p -> 'ids'))::int);
  RETURN jsonb_build_object('ok', true);
END $$;

-- ================================================================== droits SQL
REVOKE ALL ON SCHEMA dv FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA dv FROM PUBLIC;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA api FROM PUBLIC;
GRANT USAGE ON SCHEMA api TO devis_app;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA api TO devis_app;
GRANT USAGE ON SCHEMA dv TO devis_backup;
GRANT SELECT ON ALL TABLES IN SCHEMA dv TO devis_backup;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA dv TO devis_backup;
