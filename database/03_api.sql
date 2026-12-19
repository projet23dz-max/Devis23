-- Devis23 — API (fonctions appelées par le serveur). Chaque fonction vérifie l'utilisateur, l'entreprise et ses droits.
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

-- Compte connecté : droits effectifs, entreprises accessibles, entreprise de travail, langue et thème
CREATE OR REPLACE FUNCTION api.me(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE u dv.users; v_cid int;
BEGIN
  SELECT * INTO u FROM dv.users WHERE id = dv.uid();
  v_cid := dv.cid();
  RETURN jsonb_build_object('id', u.id, 'username', u.username, 'full_name', u.full_name, 'role', u.role,
    'must_change_pw', u.must_change_pw, 'lang', u.lang, 'theme', u.theme,
    'perms', dv.perms_of(u.id),
    'company_id', v_cid,
    'company_name', (SELECT name FROM dv.companies WHERE id = v_cid),
    'company_theme', dv.prefs(v_cid) ->> 'theme',
    'companies', coalesce((SELECT jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name,
                   'has_logo', EXISTS (SELECT 1 FROM dv.company_logos l WHERE l.company_id = c.id)) ORDER BY c.id)
                 FROM dv.companies c WHERE dv.can_company(u.id, c.id)), '[]'));
END $$;

-- Préférences personnelles : nom affiché, langue de l'interface, thème
CREATE OR REPLACE FUNCTION api.me_prefs(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid();
BEGIN
  IF p ? 'lang' AND coalesce(p ->> 'lang', '') NOT IN ('fr', 'ar', 'en') THEN PERFORM dv.err('DV422', 'Langue invalide'); END IF;
  IF p ? 'theme' AND coalesce(p ->> 'theme', '') !~ '^[a-z0-9-]{0,24}$' THEN PERFORM dv.err('DV422', 'Thème invalide'); END IF;
  IF p ? 'full_name' AND length(coalesce(btrim(p ->> 'full_name'), '')) NOT BETWEEN 2 AND 80 THEN PERFORM dv.err('DV422', 'Nom : 2 à 80 caractères'); END IF;
  UPDATE dv.users SET lang = CASE WHEN p ? 'lang' THEN p ->> 'lang' ELSE lang END,
    theme = CASE WHEN p ? 'theme' THEN nullif(p ->> 'theme', '') ELSE theme END,
    full_name = CASE WHEN p ? 'full_name' THEN btrim(p ->> 'full_name') ELSE full_name END
  WHERE id = v_uid;
  RETURN api.me('{}');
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
  PERFORM dv.need('users.edit');
  RETURN jsonb_build_object(
    'users', coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'username', username, 'full_name', full_name, 'role', role,
      'active', active, 'last_login_at', last_login_at, 'perms', perms, 'companies', companies) ORDER BY id) FROM dv.users), '[]'),
    'keys', (SELECT jsonb_agg(jsonb_build_object('key', k, 'label', dv.perm_label(k))) FROM unnest(dv.perm_keys()) k),
    'templates', coalesce(dv.setting('perm_templates'), dv.default_perm_templates()),
    'companies', coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'name', name) ORDER BY id) FROM dv.companies WHERE NOT archived), '[]'));
END $$;

-- Modèles de permissions prêts (modifiables dans les réglages)
CREATE OR REPLACE FUNCTION dv.default_perm_templates() RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
  SELECT jsonb_build_array(
    jsonb_build_object('name', 'Comptable', 'perms', jsonb_build_object('devis.edit', true, 'proforma.edit', true, 'facture.edit', true,
      'doc.convert', true, 'pay.record', true, 'see.amounts', true, 'see.suivi', true, 'clients.edit', true)),
    jsonb_build_object('name', 'Commercial', 'perms', jsonb_build_object('devis.edit', true, 'proforma.edit', true, 'see.amounts', true, 'clients.edit', true)),
    jsonb_build_object('name', 'Technicien', 'perms', jsonb_build_object('clients.edit', true))) $$;

-- Permissions envoyées par l'interface : seules les clés connues, en booléens ; un non-administrateur
-- ne peut pas donner un droit qu'il n'a pas lui-même.
CREATE OR REPLACE FUNCTION dv.clean_perms(p_in jsonb, p_by int) RETURNS jsonb LANGUAGE plpgsql STABLE AS $$
DECLARE k text; r jsonb := '{}';
BEGIN
  FOREACH k IN ARRAY dv.perm_keys() LOOP
    IF coalesce((p_in ->> k)::boolean, false) THEN
      IF NOT dv.can(p_by, k) THEN PERFORM dv.err('DV403', 'Vous ne pouvez pas donner un droit que vous n''avez pas : ' || dv.perm_label(k)); END IF;
      r := r || jsonb_build_object(k, true);
    END IF;
  END LOOP;
  RETURN r;
END $$;

CREATE OR REPLACE FUNCTION api.user_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('users.edit'); v_id int := (p ->> 'id')::int; u dv.users; v_role text; v_perms jsonb; v_cos int[]; v_admin boolean := dv.is_admin(v_uid);
BEGIN
  v_role := coalesce(p ->> 'role', 'employee');
  IF v_role NOT IN ('admin', 'employee') THEN PERFORM dv.err('DV422', 'Rôle invalide'); END IF;
  IF v_role = 'admin' AND NOT v_admin THEN PERFORM dv.err('DV403', 'Seul un administrateur peut nommer un administrateur'); END IF;
  IF p ? 'perms' THEN v_perms := dv.clean_perms(p -> 'perms', v_uid); END IF;
  IF p ? 'companies' THEN
    IF jsonb_typeof(p -> 'companies') = 'array' THEN
      SELECT array_agg(DISTINCT x::int ORDER BY x::int) INTO v_cos FROM jsonb_array_elements_text(p -> 'companies') x;
      IF v_cos IS NULL OR EXISTS (SELECT 1 FROM unnest(v_cos) c WHERE NOT EXISTS (SELECT 1 FROM dv.companies WHERE id = c)) THEN
        PERFORM dv.err('DV422', 'Choisissez au moins une entreprise valide');
      END IF;
      IF NOT v_admin AND EXISTS (SELECT 1 FROM unnest(v_cos) c WHERE NOT dv.can_company(v_uid, c)) THEN
        PERFORM dv.err('DV403', 'Vous ne pouvez pas donner accès à une entreprise que vous ne voyez pas');
      END IF;
    END IF;   -- null = toutes les entreprises
  END IF;
  IF v_id IS NULL THEN
    PERFORM dv.check_new_password(p ->> 'password');
    IF EXISTS (SELECT 1 FROM dv.users WHERE username = lower(btrim(p ->> 'username'))) THEN
      PERFORM dv.err('DV409', 'Cet identifiant existe déjà');
    END IF;
    IF lower(btrim(coalesce(p ->> 'username', ''))) !~ '^[a-z0-9._-]{3,32}$' THEN
      PERFORM dv.err('DV422', 'Identifiant : 3 à 32 caractères (lettres minuscules, chiffres, . _ -)');
    END IF;
    IF NOT v_admin AND (p -> 'companies') IS NULL OR NOT v_admin AND jsonb_typeof(p -> 'companies') <> 'array' THEN
      SELECT companies INTO v_cos FROM dv.users WHERE id = v_uid;   -- même périmètre que le créateur
    END IF;
    INSERT INTO dv.users (username, full_name, role, pass_hash, must_change_pw, perms, companies)
    VALUES (lower(btrim(p ->> 'username')), btrim(p ->> 'full_name'), v_role,
            crypt(p ->> 'password', gen_salt('bf', 10)), true, coalesce(v_perms, '{}'), v_cos) RETURNING * INTO u;
    PERFORM dv.audit(v_uid, 'user_created', u.username, jsonb_build_object('perms', u.perms, 'companies', u.companies));
  ELSE
    SELECT * INTO u FROM dv.users WHERE id = v_id;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Utilisateur introuvable'); END IF;
    IF u.role = 'admin' AND NOT v_admin THEN PERFORM dv.err('DV403', 'Seul un administrateur peut modifier un administrateur'); END IF;
    IF v_id = v_uid AND (coalesce((p ->> 'active')::boolean, true) = false OR (v_admin AND v_role <> 'admin')) THEN
      PERFORM dv.err('DV422', 'Vous ne pouvez pas retirer vos propres droits d''administrateur');
    END IF;
    IF v_id = v_uid AND NOT v_admin AND p ? 'perms' THEN PERFORM dv.err('DV422', 'Vous ne pouvez pas modifier vos propres permissions'); END IF;
    UPDATE dv.users SET full_name = coalesce(btrim(p ->> 'full_name'), full_name), role = v_role,
      active = coalesce((p ->> 'active')::boolean, active),
      perms = coalesce(v_perms, perms),
      companies = CASE WHEN p ? 'companies' THEN v_cos ELSE companies END,
      token_version = token_version + CASE WHEN coalesce((p ->> 'active')::boolean, active) <> active OR v_role <> role THEN 1 ELSE 0 END
    WHERE id = v_id RETURNING * INTO u;
    IF dv.txt(p, 'password') IS NOT NULL THEN
      PERFORM dv.check_new_password(p ->> 'password');
      UPDATE dv.users SET pass_hash = crypt(p ->> 'password', gen_salt('bf', 10)), must_change_pw = true,
        token_version = token_version + 1, failed_logins = 0, locked_until = NULL WHERE id = v_id;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM dv.users WHERE role = 'admin' AND active) THEN
      PERFORM dv.err('DV422', 'Il faut au moins un administrateur actif');
    END IF;
    PERFORM dv.audit(v_uid, 'user_updated', u.username, jsonb_build_object('perms', u.perms, 'companies', u.companies, 'role', u.role));
  END IF;
  RETURN jsonb_build_object('id', u.id);
END $$;

CREATE OR REPLACE FUNCTION api.perm_templates_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('users.edit'); t jsonb; r jsonb := '[]';
BEGIN
  IF jsonb_typeof(p -> 'templates') IS DISTINCT FROM 'array' OR jsonb_array_length(p -> 'templates') > 12 THEN PERFORM dv.err('DV422', 'Modèles invalides'); END IF;
  FOR t IN SELECT * FROM jsonb_array_elements(p -> 'templates') LOOP
    IF length(coalesce(btrim(t ->> 'name'), '')) NOT BETWEEN 2 AND 40 THEN PERFORM dv.err('DV422', 'Nom du modèle : 2 à 40 caractères'); END IF;
    r := r || jsonb_build_array(jsonb_build_object('name', btrim(t ->> 'name'), 'perms', dv.clean_perms(t -> 'perms', v_uid)));
  END LOOP;
  INSERT INTO dv.settings VALUES ('perm_templates', r, now(), v_uid) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now(), updated_by = v_uid;
  PERFORM dv.audit(v_uid, 'perm_templates_saved', NULL);
  RETURN r;
END $$;

-- ================================================================== entreprises
CREATE OR REPLACE FUNCTION dv.company_info_keys() RETURNS text[] LANGUAGE sql IMMUTABLE AS $$
  SELECT ARRAY['activity','address','city','phone','phone2','email','website','forme','capital','rc','nif','nis','art','rib','bank'] $$;

CREATE OR REPLACE FUNCTION api.companies_list(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); v_all boolean := dv.can(v_uid, 'settings.edit') AND dv.is_admin(v_uid);
BEGIN
  RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'archived', c.archived,
      'activity', c.info ->> 'activity', 'has_logo', EXISTS (SELECT 1 FROM dv.company_logos l WHERE l.company_id = c.id)) ORDER BY c.id)
    FROM dv.companies c WHERE dv.can_company(v_uid, c.id) OR (v_all AND c.archived)), '[]');
END $$;

-- Créer / modifier une entreprise (nom, informations légales) ; les autres réglages passent par settings_set
CREATE OR REPLACE FUNCTION api.company_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('settings.edit'); v_id int := (p ->> 'id')::int; c dv.companies; k text; v_info jsonb := '{}';
BEGIN
  IF length(coalesce(btrim(p ->> 'name'), '')) < 2 THEN PERFORM dv.err('DV422', 'Nom de l''entreprise : 2 caractères minimum'); END IF;
  IF length(p ->> 'name') > 200 THEN PERFORM dv.err('DV422', 'Nom trop long'); END IF;
  FOREACH k IN ARRAY dv.company_info_keys() LOOP
    IF length(coalesce(p ->> k, '')) > 200 THEN PERFORM dv.err('DV422', 'Texte trop long : ' || k); END IF;
    IF p ? k THEN v_info := v_info || jsonb_build_object(k, coalesce(btrim(p ->> k), '')); END IF;
  END LOOP;
  IF v_id IS NULL THEN
    IF NOT dv.is_admin(v_uid) THEN PERFORM dv.err('DV403', 'Seul l''administrateur peut ajouter une entreprise'); END IF;
    INSERT INTO dv.companies (name, info) VALUES (btrim(p ->> 'name'), v_info) RETURNING * INTO c;
    PERFORM dv.audit(v_uid, 'company_created', c.name);
  ELSE
    IF NOT dv.can_company(v_uid, v_id) AND NOT dv.is_admin(v_uid) THEN PERFORM dv.err('DV403', 'Vous n''avez pas accès à cette entreprise'); END IF;
    IF coalesce((p ->> 'archived')::boolean, false) AND NOT dv.is_admin(v_uid) THEN PERFORM dv.err('DV403', 'Seul l''administrateur peut archiver une entreprise'); END IF;
    UPDATE dv.companies SET name = btrim(p ->> 'name'), info = info || v_info, archived = coalesce((p ->> 'archived')::boolean, archived)
    WHERE id = v_id RETURNING * INTO c;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Entreprise introuvable'); END IF;
    IF NOT EXISTS (SELECT 1 FROM dv.companies WHERE NOT archived) THEN PERFORM dv.err('DV422', 'Il faut au moins une entreprise active'); END IF;
    PERFORM dv.audit(v_uid, 'company_updated', c.name);
  END IF;
  RETURN jsonb_build_object('id', c.id, 'name', c.name);
END $$;

-- ================================================================== réglages (de l'entreprise de travail, sauf « partage »)
CREATE OR REPLACE FUNCTION api.settings_get(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_cid int := coalesce((p ->> 'company_id')::int, dv.cid()); pr jsonb; c dv.companies;
BEGIN
  IF NOT dv.can_company(dv.uid(), v_cid) THEN PERFORM dv.err('DV403', 'Vous n''avez pas accès à cette entreprise'); END IF;
  SELECT * INTO c FROM dv.companies WHERE id = v_cid;
  pr := dv.prefs(v_cid);
  RETURN jsonb_build_object(
    'company_id', v_cid,
    'company', jsonb_build_object('name', c.name) || c.info,
    'prefs', pr,
    'tva_regime', pr ->> 'tva_regime',
    'tva_rate', (pr ->> 'tva_rate')::numeric,
    'tva_default', (pr ->> 'tva_default')::boolean AND pr ->> 'tva_regime' = 'tva',
    'validity_days', (pr ->> 'validity_days')::int,
    'conditions', pr ->> 'conditions',
    'number_start', coalesce((pr -> 'number_start' -> 'devis' ->> 'n')::int, 1),
    'next_number_preview', dv.next_number_preview(v_cid, 'devis'),
    'next_numbers', jsonb_build_object('devis', dv.next_number_preview(v_cid, 'devis'), 'proforma', dv.next_number_preview(v_cid, 'proforma'),
                                       'facture', dv.next_number_preview(v_cid, 'facture')),
    'sharing', jsonb_build_object('clients', dv.shared('clients'), 'catalog', dv.shared('catalog')),
    'has_logo', EXISTS (SELECT 1 FROM dv.company_logos WHERE company_id = v_cid),
    'logo_at', (SELECT updated_at FROM dv.company_logos WHERE company_id = v_cid));
END $$;

CREATE OR REPLACE FUNCTION api.settings_set(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('settings.edit'); v_cid int := coalesce((p ->> 'company_id')::int, dv.cid());
        pr jsonb := '{}'; v_n int; v_rate numeric; v_days int; v_type text; t jsonb; k text; v_methods jsonb;
BEGIN
  IF NOT dv.can_company(v_uid, v_cid) THEN PERFORM dv.err('DV403', 'Vous n''avez pas accès à cette entreprise'); END IF;
  IF p ? 'company' THEN
    PERFORM api.company_save(p -> 'company' || jsonb_build_object('id', v_cid,
      'name', coalesce(nullif(btrim(p -> 'company' ->> 'name'), ''), (SELECT name FROM dv.companies WHERE id = v_cid))));
  END IF;
  IF p ? 'tva_regime' THEN
    IF p ->> 'tva_regime' NOT IN ('tva', 'ifu') THEN PERFORM dv.err('DV422', 'Régime : TVA ou IFU'); END IF;
    pr := pr || jsonb_build_object('tva_regime', p ->> 'tva_regime');
  END IF;
  IF p ? 'tva_rate' THEN
    v_rate := dv.num(p, 'tva_rate', 'Taux de TVA');
    IF v_rate < 0 OR v_rate > 100 THEN PERFORM dv.err('DV422', 'Taux de TVA invalide'); END IF;
    pr := pr || jsonb_build_object('tva_rate', v_rate);
  END IF;
  IF p ? 'tva_default' THEN pr := pr || jsonb_build_object('tva_default', coalesce((p ->> 'tva_default')::boolean, true)); END IF;
  IF p ? 'devis_show_legal' THEN pr := pr || jsonb_build_object('devis_show_legal', coalesce((p ->> 'devis_show_legal')::boolean, true)); END IF;
  IF p ? 'proforma_show_legal' THEN pr := pr || jsonb_build_object('proforma_show_legal', coalesce((p ->> 'proforma_show_legal')::boolean, true)); END IF;
  IF p ? 'validity_days' THEN
    v_days := dv.num(p, 'validity_days', 'Validité')::int;
    IF v_days NOT BETWEEN 1 AND 365 THEN PERFORM dv.err('DV422', 'Validité : de 1 à 365 jours'); END IF;
    pr := pr || jsonb_build_object('validity_days', v_days);
  END IF;
  IF p ? 'payment_days' THEN
    v_days := dv.num(p, 'payment_days', 'Délai d''encaissement')::int;
    IF v_days NOT BETWEEN 0 AND 365 THEN PERFORM dv.err('DV422', 'Délai d''encaissement : de 0 à 365 jours'); END IF;
    pr := pr || jsonb_build_object('payment_days', v_days);
  END IF;
  IF p ? 'payment_methods' THEN
    SELECT jsonb_agg(x ORDER BY x) INTO v_methods FROM jsonb_array_elements_text(p -> 'payment_methods') x
      WHERE x IN ('especes', 'cheque', 'virement', 'versement', 'carte', 'traite', 'autre');
    IF v_methods IS NULL THEN PERFORM dv.err('DV422', 'Choisissez au moins un mode de paiement'); END IF;
    pr := pr || jsonb_build_object('payment_methods', v_methods);
  END IF;
  IF p ? 'payment_method' THEN
    IF p ->> 'payment_method' NOT IN ('especes', 'cheque', 'virement', 'versement', 'carte', 'traite', 'autre') THEN PERFORM dv.err('DV422', 'Mode de paiement invalide'); END IF;
    pr := pr || jsonb_build_object('payment_method', p ->> 'payment_method');
  END IF;
  IF p ? 'conditions' THEN
    IF length(p ->> 'conditions') > 2000 THEN PERFORM dv.err('DV422', 'Conditions : 2000 caractères maximum'); END IF;
    pr := pr || jsonb_build_object('conditions', coalesce(p ->> 'conditions', ''));
  END IF;
  IF p ? 'theme' THEN
    IF coalesce(p ->> 'theme', '') !~ '^[a-z0-9-]{0,24}$' THEN PERFORM dv.err('DV422', 'Thème invalide'); END IF;
    pr := pr || jsonb_build_object('theme', nullif(p ->> 'theme', ''));
  END IF;
  IF p ? 'timbre' THEN
    IF jsonb_typeof(p -> 'timbre' -> 'tiers') IS DISTINCT FROM 'array' OR jsonb_array_length(p -> 'timbre' -> 'tiers') NOT BETWEEN 1 AND 8 THEN
      PERFORM dv.err('DV422', 'Barème du timbre : de 1 à 8 tranches');
    END IF;
    FOR t IN SELECT * FROM jsonb_array_elements(p -> 'timbre' -> 'tiers') LOOP
      IF ((t ->> 'upto') IS NOT NULL AND dv.num(t, 'upto', 'Tranche') < 0) OR dv.num(t, 'per100', 'Taux du timbre') < 0 OR dv.num(t, 'fixed', 'Montant fixe du timbre') < 0 THEN
        PERFORM dv.err('DV422', 'Barème du timbre : valeurs positives');
      END IF;
    END LOOP;
    pr := pr || jsonb_build_object('timbre', jsonb_build_object('enabled', coalesce((p -> 'timbre' ->> 'enabled')::boolean, true),
      'min', coalesce(dv.num(p -> 'timbre', 'min', 'Timbre minimum'), 0), 'max', coalesce(dv.num(p -> 'timbre', 'max', 'Timbre maximum'), 0),
      'tiers', (SELECT jsonb_agg(jsonb_build_object('upto', CASE WHEN (x ->> 'upto') IS NULL OR x ->> 'upto' = '' THEN NULL ELSE (x ->> 'upto')::numeric END,
                  'per100', (x ->> 'per100')::numeric, 'fixed', (x ->> 'fixed')::numeric)) FROM jsonb_array_elements(p -> 'timbre' -> 'tiers') x)));
  END IF;
  IF p ? 'prefix' THEN
    FOREACH k IN ARRAY ARRAY['devis', 'proforma', 'facture'] LOOP
      IF coalesce(p -> 'prefix' ->> k, '') !~ '^[A-Z0-9]{1,6}$' THEN PERFORM dv.err('DV422', 'Préfixe : 1 à 6 lettres majuscules ou chiffres'); END IF;
    END LOOP;
    pr := pr || jsonb_build_object('prefix', jsonb_build_object('devis', p -> 'prefix' ->> 'devis', 'proforma', p -> 'prefix' ->> 'proforma', 'facture', p -> 'prefix' ->> 'facture'));
  END IF;
  IF p ? 'number_start' THEN
    v_type := coalesce(p ->> 'number_type', 'devis');
    IF v_type NOT IN ('devis', 'proforma', 'facture') THEN PERFORM dv.err('DV422', 'Type de document invalide'); END IF;
    v_n := dv.num(p, 'number_start', 'Numéro de départ')::int;
    IF v_n NOT BETWEEN 1 AND 9999 THEN PERFORM dv.err('DV422', 'Numéro de départ : de 1 à 9999'); END IF;
    -- jamais en arrière : un numéro déjà attribué cette année ne peut pas être réutilisé
    IF EXISTS (SELECT 1 FROM dv.doc_counters WHERE company_id = v_cid AND doc_type = v_type AND year = extract(year FROM dv.today()) AND n >= v_n) THEN
      PERFORM dv.err('DV422', 'Ce numéro est déjà utilisé cette année ; choisissez un numéro plus grand');
    END IF;
    pr := pr || jsonb_build_object('number_start', (dv.prefs(v_cid) -> 'number_start') || jsonb_build_object(v_type,
      jsonb_build_object('n', v_n, 'year', extract(year FROM dv.today())::int)));
    UPDATE dv.doc_counters SET n = v_n - 1 WHERE company_id = v_cid AND doc_type = v_type AND year = extract(year FROM dv.today());
  END IF;
  IF pr <> '{}' THEN UPDATE dv.companies SET prefs = prefs || pr WHERE id = v_cid; END IF;
  IF p ? 'sharing' THEN
    IF NOT dv.is_admin(v_uid) THEN PERFORM dv.err('DV403', 'Seul l''administrateur règle le partage entre entreprises'); END IF;
    INSERT INTO dv.settings VALUES ('sharing', jsonb_build_object('clients', coalesce((p -> 'sharing' ->> 'clients')::boolean, dv.shared('clients')),
      'catalog', coalesce((p -> 'sharing' ->> 'catalog')::boolean, dv.shared('catalog'))), now(), v_uid)
    ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now(), updated_by = v_uid;
  END IF;
  PERFORM dv.audit(v_uid, 'settings_updated', (SELECT name FROM dv.companies WHERE id = v_cid), p - 'company');
  RETURN api.settings_get(jsonb_build_object('company_id', v_cid));
END $$;

-- Logo de l'entreprise : le serveur a déjà vérifié le contenu ; la base revérifie la signature PNG / JPEG
CREATE OR REPLACE FUNCTION api.logo_set(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('settings.edit'); v_cid int := coalesce((p ->> 'company_id')::int, dv.cid()); b bytea; v_mime text;
BEGIN
  IF NOT dv.can_company(v_uid, v_cid) THEN PERFORM dv.err('DV403', 'Vous n''avez pas accès à cette entreprise'); END IF;
  IF coalesce(p ->> 'remove', 'false')::boolean THEN
    DELETE FROM dv.company_logos WHERE company_id = v_cid; PERFORM dv.audit(v_uid, 'logo_removed', v_cid::text); RETURN jsonb_build_object('ok', true);
  END IF;
  b := decode(coalesce(p ->> 'data', ''), 'base64');
  IF substring(b FROM 1 FOR 8) = '\x89504e470d0a1a0a'::bytea THEN v_mime := 'image/png';
  ELSIF substring(b FROM 1 FOR 3) = '\xffd8ff'::bytea THEN v_mime := 'image/jpeg';
  ELSE PERFORM dv.err('DV422', 'Le logo doit être une image PNG ou JPEG'); END IF;
  IF octet_length(b) > 1048576 THEN PERFORM dv.err('DV422', 'Logo : 1 Mo maximum'); END IF;
  INSERT INTO dv.company_logos VALUES (v_cid, v_mime, b, now())
  ON CONFLICT (company_id) DO UPDATE SET mime = EXCLUDED.mime, data = EXCLUDED.data, updated_at = now();
  PERFORM dv.audit(v_uid, 'logo_updated', v_cid::text);
  RETURN jsonb_build_object('ok', true);
END $$;

CREATE OR REPLACE FUNCTION api.logo_get(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_cid int := coalesce((p ->> 'company_id')::int, dv.cid());
BEGIN
  IF NOT dv.can_company(dv.uid(), v_cid) THEN PERFORM dv.err('DV403', 'Vous n''avez pas accès à cette entreprise'); END IF;
  RETURN (SELECT jsonb_build_object('mime', mime, 'data', encode(data, 'base64')) FROM dv.company_logos WHERE company_id = v_cid);
END $$;

-- ================================================================== clients (partagés entre entreprises ou séparés selon le réglage)
CREATE OR REPLACE FUNCTION dv.client_visible(p_client_company int, p_cid int) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT dv.shared('clients') OR p_client_company = p_cid $$;

CREATE OR REPLACE FUNCTION api.clients_list(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_q text := '%' || lower(coalesce(btrim(p ->> 'q'), '')) || '%'; v_cid int := dv.cid();
BEGIN
  RETURN coalesce((SELECT jsonb_agg(x ORDER BY x ->> 'name') FROM (
    SELECT dv.client_json(c) || jsonb_build_object('archived', c.archived,
      'quotes', (SELECT count(*) FROM dv.quotes q WHERE q.client_id = c.id AND q.status <> 'cancelled' AND q.company_id = v_cid)) AS x
    FROM dv.clients c
    WHERE (c.archived = coalesce((p ->> 'archived')::boolean, false)) AND dv.client_visible(c.company_id, v_cid)
      AND (lower(c.name) LIKE v_q OR coalesce(c.phone, '') LIKE v_q OR lower(coalesce(c.city, '')) LIKE v_q)
    LIMIT 500) s), '[]');
END $$;

CREATE OR REPLACE FUNCTION api.client_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('clients.edit'); v_cid int := dv.cid(); v_id int := (p ->> 'id')::int; c dv.clients; v_phone text;
BEGIN
  IF length(coalesce(dv.txt(p, 'name'), '')) < 2 THEN PERFORM dv.err('DV422', 'Nom du client : 2 caractères minimum'); END IF;
  v_phone := nullif(regexp_replace(coalesce(p ->> 'phone', ''), '[^0-9+ ]', '', 'g'), '');
  IF v_phone IS NOT NULL AND v_phone !~ '^\+?[0-9 ]{6,20}$' THEN PERFORM dv.err('DV422', 'Numéro de téléphone invalide'); END IF;
  IF dv.txt(p, 'email') IS NOT NULL AND dv.txt(p, 'email') !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' THEN PERFORM dv.err('DV422', 'Adresse e-mail invalide'); END IF;
  IF v_id IS NULL THEN
    INSERT INTO dv.clients (name, phone, city, address, email, rc, nif, nis, art, notes, created_by, company_id)
    VALUES (dv.txt(p, 'name'), v_phone, dv.txt(p, 'city'), dv.txt(p, 'address'), dv.txt(p, 'email'),
            dv.txt(p, 'rc'), dv.txt(p, 'nif'), dv.txt(p, 'nis'), dv.txt(p, 'art'), dv.txt(p, 'notes'), v_uid, v_cid) RETURNING * INTO c;
    PERFORM dv.audit(v_uid, 'client_created', c.name);
  ELSE
    SELECT * INTO c FROM dv.clients WHERE id = v_id;
    IF NOT FOUND OR NOT dv.client_visible(c.company_id, v_cid) THEN PERFORM dv.err('DV404', 'Client introuvable'); END IF;
    UPDATE dv.clients SET name = dv.txt(p, 'name'), phone = v_phone, city = dv.txt(p, 'city'), address = dv.txt(p, 'address'),
      email = dv.txt(p, 'email'), rc = dv.txt(p, 'rc'), nif = dv.txt(p, 'nif'), nis = dv.txt(p, 'nis'), art = dv.txt(p, 'art'),
      notes = dv.txt(p, 'notes'), archived = coalesce((p ->> 'archived')::boolean, archived)
    WHERE id = v_id RETURNING * INTO c;
    PERFORM dv.audit(v_uid, 'client_updated', c.name);
  END IF;
  RETURN dv.client_json(c) || jsonb_build_object('archived', c.archived, 'notes', c.notes);
END $$;

CREATE OR REPLACE FUNCTION api.client_get(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE c dv.clients; v_cid int := dv.cid();
BEGIN
  SELECT * INTO c FROM dv.clients WHERE id = (p ->> 'id')::int;
  IF NOT FOUND OR NOT dv.client_visible(c.company_id, v_cid) THEN PERFORM dv.err('DV404', 'Client introuvable'); END IF;
  RETURN dv.client_json(c) || jsonb_build_object('archived', c.archived, 'notes', c.notes);
END $$;

-- ================================================================== catalogue (partagé ou séparé, même principe que les clients)
CREATE OR REPLACE FUNCTION dv.cat_visible(p_company int, p_cid int) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT dv.shared('catalog') OR p_company = p_cid $$;

CREATE OR REPLACE FUNCTION api.catalogue_get(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_all boolean := coalesce((p ->> 'all')::boolean, false); v_cid int := dv.cid(); v_amt boolean := dv.can(dv.uid(), 'see.amounts');
BEGIN
  RETURN jsonb_build_object(
    'categories', coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'name', name, 'archived', archived) ORDER BY sort, name)
                   FROM dv.categories WHERE (v_all OR NOT archived) AND dv.cat_visible(company_id, v_cid)), '[]'),
    'products', coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'name', name, 'ref', ref, 'category_id', category_id,
                   'unit', unit, 'price', CASE WHEN v_amt THEN price END, 'description', description, 'archived', archived) ORDER BY name)
                 FROM dv.products WHERE (v_all OR NOT archived) AND dv.cat_visible(company_id, v_cid)), '[]'),
    'packs', coalesce((SELECT jsonb_agg(jsonb_build_object('id', k.id, 'name', k.name, 'description', k.description, 'archived', k.archived,
                 'items', coalesce((SELECT jsonb_agg(jsonb_build_object('product_id', i.product_id, 'qty', i.qty, 'name', pr.name, 'ref', pr.ref,
                              'unit', pr.unit, 'price', CASE WHEN v_amt THEN pr.price END, 'archived', pr.archived) ORDER BY i.sort)
                            FROM dv.pack_items i JOIN dv.products pr ON pr.id = i.product_id WHERE i.pack_id = k.id), '[]'),
                 'total', CASE WHEN v_amt THEN (SELECT coalesce(sum(round(i.qty * pr.price, 2)), 0) FROM dv.pack_items i JOIN dv.products pr ON pr.id = i.product_id WHERE i.pack_id = k.id) END
               ) ORDER BY k.name) FROM dv.packs k WHERE (v_all OR NOT k.archived) AND dv.cat_visible(k.company_id, v_cid)), '[]'));
END $$;

CREATE OR REPLACE FUNCTION api.category_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('catalog.edit'); v_cid int := dv.cid(); v_id int := (p ->> 'id')::int; r dv.categories;
BEGIN
  IF length(coalesce(dv.txt(p, 'name'), '')) < 2 THEN PERFORM dv.err('DV422', 'Nom de catégorie : 2 caractères minimum'); END IF;
  IF EXISTS (SELECT 1 FROM dv.categories WHERE lower(name) = lower(dv.txt(p, 'name')) AND dv.cat_visible(company_id, v_cid) AND id IS DISTINCT FROM v_id) THEN
    PERFORM dv.err('DV409', 'Cette catégorie existe déjà');
  END IF;
  IF v_id IS NULL THEN
    INSERT INTO dv.categories (name, sort, company_id) VALUES (dv.txt(p, 'name'), coalesce((SELECT max(sort) + 1 FROM dv.categories), 1), v_cid) RETURNING * INTO r;
  ELSE
    UPDATE dv.categories SET name = dv.txt(p, 'name'), archived = coalesce((p ->> 'archived')::boolean, archived)
    WHERE id = v_id AND dv.cat_visible(company_id, v_cid) RETURNING * INTO r;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Catégorie introuvable'); END IF;
  END IF;
  PERFORM dv.audit(v_uid, 'category_saved', r.name);
  RETURN jsonb_build_object('id', r.id);
END $$;

-- Un article utilisé dans des documents n'est jamais supprimé : il est archivé (les documents gardent leur copie)
CREATE OR REPLACE FUNCTION api.product_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('catalog.edit'); v_cid int := dv.cid(); v_id int := (p ->> 'id')::int; r dv.products; v_price numeric;
BEGIN
  PERFORM dv.need('see.amounts');
  IF length(coalesce(dv.txt(p, 'name'), '')) < 2 THEN PERFORM dv.err('DV422', 'Désignation : 2 caractères minimum'); END IF;
  v_price := dv.num(p, 'price', 'Prix');
  IF v_price < 0 OR v_price > 999999999.99 THEN PERFORM dv.err('DV422', 'Prix invalide'); END IF;
  IF coalesce(p ->> 'unit', 'u') NOT IN ('u', 'm', 'ml', 'm2', 'forfait', 'h', 'jour', 'lot') THEN PERFORM dv.err('DV422', 'Unité invalide'); END IF;
  IF (p ->> 'category_id') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dv.categories WHERE id = (p ->> 'category_id')::int AND dv.cat_visible(company_id, v_cid)) THEN
    PERFORM dv.err('DV422', 'Catégorie introuvable');
  END IF;
  IF dv.txt(p, 'ref') IS NOT NULL AND EXISTS (SELECT 1 FROM dv.products WHERE lower(ref) = lower(dv.txt(p, 'ref')) AND NOT archived
       AND dv.cat_visible(company_id, v_cid) AND id IS DISTINCT FROM v_id) THEN
    PERFORM dv.err('DV409', 'Cette référence existe déjà');
  END IF;
  IF v_id IS NULL THEN
    INSERT INTO dv.products (name, ref, category_id, unit, price, description, company_id)
    VALUES (dv.txt(p, 'name'), dv.txt(p, 'ref'), (p ->> 'category_id')::int, coalesce(p ->> 'unit', 'u'), v_price, dv.txt(p, 'description'), v_cid)
    RETURNING * INTO r;
    PERFORM dv.audit(v_uid, 'product_created', r.name, jsonb_build_object('price', r.price));
  ELSE
    UPDATE dv.products SET name = dv.txt(p, 'name'), ref = dv.txt(p, 'ref'), category_id = (p ->> 'category_id')::int,
      unit = coalesce(p ->> 'unit', 'u'), price = v_price, description = dv.txt(p, 'description'),
      archived = coalesce((p ->> 'archived')::boolean, archived), updated_at = now()
    WHERE id = v_id AND dv.cat_visible(company_id, v_cid) RETURNING * INTO r;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Article introuvable'); END IF;
    PERFORM dv.audit(v_uid, 'product_updated', r.name, jsonb_build_object('price', r.price, 'archived', r.archived));
  END IF;
  RETURN jsonb_build_object('id', r.id, 'name', r.name, 'unit', r.unit, 'price', r.price, 'ref', r.ref);
END $$;

CREATE OR REPLACE FUNCTION api.pack_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('catalog.edit'); v_cid int := dv.cid(); v_id int := (p ->> 'id')::int; r dv.packs; it jsonb; i int := 0;
BEGIN
  IF length(coalesce(dv.txt(p, 'name'), '')) < 2 THEN PERFORM dv.err('DV422', 'Nom du pack : 2 caractères minimum'); END IF;
  IF coalesce((p ->> 'archived')::boolean, false) = false AND jsonb_array_length(coalesce(p -> 'items', '[]')) = 0 THEN
    PERFORM dv.err('DV422', 'Un pack doit contenir au moins un article');
  END IF;
  IF v_id IS NULL THEN
    INSERT INTO dv.packs (name, description, company_id) VALUES (dv.txt(p, 'name'), dv.txt(p, 'description'), v_cid) RETURNING * INTO r;
  ELSE
    UPDATE dv.packs SET name = dv.txt(p, 'name'), description = dv.txt(p, 'description'),
      archived = coalesce((p ->> 'archived')::boolean, archived) WHERE id = v_id AND dv.cat_visible(company_id, v_cid) RETURNING * INTO r;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Pack introuvable'); END IF;
  END IF;
  IF p ? 'items' THEN
    DELETE FROM dv.pack_items WHERE pack_id = r.id;
    FOR it IN SELECT * FROM jsonb_array_elements(p -> 'items') LOOP
      i := i + 1;
      IF NOT EXISTS (SELECT 1 FROM dv.products WHERE id = (it ->> 'product_id')::int AND NOT archived AND dv.cat_visible(company_id, v_cid)) THEN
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

-- ================================================================== documents : liste et lecture
-- Montants retirés pour un utilisateur qui n'a pas le droit « voir les prix et montants »
CREATE OR REPLACE FUNCTION dv.strip_amounts(j jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
  SELECT j || jsonb_build_object('options', coalesce((
    SELECT jsonb_agg((o - ARRAY['total_ht', 'discount', 'ht_net', 'tva', 'ttc', 'timbre', 'net', 'words', 'discount_value'])
      || jsonb_build_object('lines', coalesce((SELECT jsonb_agg(l - ARRAY['price', 'total'] ORDER BY li) FROM jsonb_array_elements(o -> 'lines') WITH ORDINALITY x(l, li)), '[]'))
      ORDER BY oi)
    FROM jsonb_array_elements(j -> 'options') WITH ORDINALITY y(o, oi)), '[]')) $$;

CREATE OR REPLACE FUNCTION dv.check_doc_access(q dv.quotes, p_uid int) RETURNS void LANGUAGE plpgsql STABLE AS $$
BEGIN
  IF NOT dv.can_company(p_uid, q.company_id) THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
END $$;

CREATE OR REPLACE FUNCTION api.quotes_list(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); v_cid int := dv.cid(); v_amt boolean := dv.can(v_uid, 'see.amounts');
        v_q text := '%' || lower(coalesce(btrim(p ->> 'q'), '')) || '%'; v_f text := coalesce(p ->> 'filter', 'all'); v_t text := nullif(p ->> 'type', '');
        m0 timestamptz := date_trunc('month', now() AT TIME ZONE 'Africa/Algiers') AT TIME ZONE 'Africa/Algiers';
BEGIN
  RETURN jsonb_build_object(
    'stats', jsonb_build_object(
      'month_count', (SELECT count(*) FROM dv.quotes WHERE company_id = v_cid AND doc_type <> 'facture' AND created_at >= m0 AND status <> 'cancelled'),
      'month_accepted', (SELECT count(*) FROM dv.quotes WHERE company_id = v_cid AND doc_type <> 'facture' AND accepted_at >= m0 AND status = 'accepted'),
      'month_accepted_ttc', CASE WHEN v_amt THEN (SELECT coalesce(sum(o.ttc), 0) FROM dv.quotes q JOIN dv.quote_options o ON o.id = q.accepted_option
                             WHERE q.company_id = v_cid AND q.accepted_at >= m0 AND q.status = 'accepted') END,
      'counts', (SELECT jsonb_object_agg(t, (SELECT count(*) FROM dv.quotes WHERE company_id = v_cid AND doc_type = t AND status <> 'cancelled'))
                 FROM unnest(ARRAY['devis', 'proforma', 'facture']) t)),
    'items', coalesce((SELECT jsonb_agg(x ORDER BY (x ->> 'updated_at') DESC) FROM (
      SELECT jsonb_build_object('id', q.id, 'number', q.number, 'doc_type', q.doc_type, 'status', s.st, 'client', c.name, 'client_phone', c.phone,
        'objet', v.objet, 'version', v.n, 'pending_version', v.issued_at IS NULL AND v.n > 1,
        'converted_to', q.converted_to, 'source_id', q.source_id,
        'options', (SELECT count(*) FROM dv.quote_options WHERE version_id = v.id),
        'ttc', CASE WHEN v_amt THEN coalesce((SELECT net FROM dv.quote_options WHERE id = q.accepted_option),
                        (SELECT min(net) FROM dv.quote_options WHERE version_id = coalesce(iv.id, v.id))) END,
        'ttc_max', CASE WHEN v_amt THEN (SELECT max(net) FROM dv.quote_options WHERE version_id = coalesce(iv.id, v.id)) END,
        'pay', CASE WHEN q.doc_type = 'facture' AND v_amt THEN dv.pay_state(q.id) END,
        'created_at', q.created_at, 'updated_at', q.updated_at, 'valid_until', iv.valid_until) AS x
      FROM dv.quotes q
      JOIN dv.clients c ON c.id = q.client_id
      JOIN LATERAL (SELECT * FROM dv.quote_versions WHERE quote_id = q.id ORDER BY n DESC LIMIT 1) v ON true
      LEFT JOIN LATERAL (SELECT * FROM dv.quote_versions WHERE quote_id = q.id AND issued_at IS NOT NULL ORDER BY n DESC LIMIT 1) iv ON true
      CROSS JOIN LATERAL (SELECT CASE WHEN q.status = 'sent' AND iv.valid_until < dv.today() THEN 'expired' ELSE q.status END AS st) s
      WHERE q.company_id = v_cid AND (v_t IS NULL OR q.doc_type = v_t)
        AND (lower(c.name) LIKE v_q OR lower(coalesce(q.number, '')) LIKE v_q OR lower(v.objet) LIKE v_q OR coalesce(c.phone, '') LIKE v_q)
        AND CASE v_f WHEN 'pending' THEN s.st IN ('draft', 'sent')
                     WHEN 'accepted' THEN s.st = 'accepted'
                     WHEN 'refused' THEN s.st = 'refused'
                     WHEN 'expired' THEN s.st = 'expired'
                     WHEN 'cancelled' THEN s.st = 'cancelled'
                     WHEN 'converted' THEN q.converted_to IS NOT NULL
                     WHEN 'all_inc' THEN true
                     ELSE s.st <> 'cancelled' END
        AND ((p ->> 'client_id') IS NULL OR q.client_id = (p ->> 'client_id')::int)
      ORDER BY q.updated_at DESC LIMIT least(coalesce((p ->> 'limit')::int, 200), 500)) s), '[]'));
END $$;

CREATE OR REPLACE FUNCTION api.quote_get(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes; v dv.quote_versions; iv dv.quote_versions; v_st text; v_lock text;
        v_amt boolean; v_edit boolean; v_cancel boolean; v_ver jsonb; v_cur boolean;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
  PERFORM dv.check_doc_access(q, v_uid);
  IF (p ->> 'n') IS NOT NULL THEN
    SELECT * INTO v FROM dv.quote_versions WHERE quote_id = q.id AND n = (p ->> 'n')::int;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Version introuvable'); END IF;
  ELSE v := dv.cur_version(q.id); END IF;
  iv := dv.issued_version(q.id);
  v_st := dv.eff_status(q.id);
  v_cur := v.id = (dv.cur_version(q.id)).id;
  v_amt := dv.can(v_uid, 'see.amounts');
  v_edit := dv.can(v_uid, q.doc_type || '.edit') AND v_amt;
  v_cancel := dv.can(v_uid, 'doc.cancel');
  IF q.lock_user IS NOT NULL AND q.lock_user <> v_uid AND q.lock_at > now() - interval '10 minutes' THEN
    SELECT full_name INTO v_lock FROM dv.users WHERE id = q.lock_user;
  END IF;
  v_ver := dv.version_json(v.id);
  IF NOT v_amt THEN v_ver := dv.strip_amounts(v_ver); END IF;
  RETURN jsonb_build_object(
    'id', q.id, 'number', q.number, 'doc_type', q.doc_type, 'doc_label', dv.doc_label(q.doc_type),
    'status', v_st, 'client_id', q.client_id, 'company_id', q.company_id,
    'company', dv.company_json(q.company_id),
    'client', (SELECT dv.client_json(c) FROM dv.clients c WHERE c.id = q.client_id),
    'accepted_option', q.accepted_option, 'accepted_at', q.accepted_at, 'refused_at', q.refused_at, 'sent_at', q.sent_at,
    'cancelled_at', q.cancelled_at, 'cancel_reason', q.cancel_reason, 'created_at', q.created_at,
    'created_by_name', (SELECT full_name FROM dv.users WHERE id = q.created_by),
    'locked_by', v_lock,
    'source', (SELECT jsonb_build_object('id', s.id, 'number', s.number, 'doc_type', s.doc_type) FROM dv.quotes s WHERE s.id = q.source_id),
    'converted', (SELECT jsonb_build_object('id', f.id, 'number', f.number, 'status', f.status) FROM dv.quotes f WHERE f.id = q.converted_to),
    'version', v_ver,
    'is_current', v_cur,
    'issued_n', iv.n,
    'replaces', (SELECT jsonb_build_object('n', x.n, 'issued_at', x.issued_at) FROM dv.quote_versions x
                 WHERE x.quote_id = q.id AND x.n < v.n AND x.issued_at IS NOT NULL ORDER BY x.n DESC LIMIT 1),
    'versions', (SELECT jsonb_agg(jsonb_build_object('n', x.n, 'issued_at', x.issued_at, 'created_at', x.created_at) ORDER BY x.n)
                 FROM dv.quote_versions x WHERE x.quote_id = q.id),
    'pay', CASE WHEN q.doc_type = 'facture' AND dv.can(v_uid, 'see.suivi') AND v_amt THEN dv.pay_state(q.id) END,
    'payments', CASE WHEN q.doc_type = 'facture' AND dv.can(v_uid, 'see.suivi') AND v_amt THEN coalesce((SELECT jsonb_agg(jsonb_build_object(
        'id', y.id, 'paid_on', y.paid_on, 'amount', y.amount, 'method', y.method, 'reference', y.reference, 'note', y.note,
        'created_by_name', u.full_name, 'cancelled_at', y.cancelled_at, 'cancel_reason', y.cancel_reason) ORDER BY y.paid_on, y.id)
      FROM dv.payments y JOIN dv.users u ON u.id = y.created_by WHERE y.quote_id = q.id), '[]') END,
    'can', jsonb_build_object(
      'see_amounts', v_amt,
      'edit', v_edit AND q.status <> 'cancelled' AND q.converted_to IS NULL AND NOT (q.doc_type = 'facture' AND iv.id IS NOT NULL),
      'issue', v_edit AND q.status <> 'cancelled' AND v.issued_at IS NULL AND v_cur,
      'accept', v_edit AND q.doc_type <> 'facture' AND v_st = 'sent' AND iv.id = (dv.cur_version(q.id)).id,
      'refuse', v_edit AND q.doc_type <> 'facture' AND v_st IN ('sent', 'expired') AND iv.id = (dv.cur_version(q.id)).id AND q.converted_to IS NULL,
      'convert', dv.can(v_uid, 'doc.convert') AND v_amt AND q.doc_type <> 'facture' AND q.status IN ('sent', 'accepted') AND q.converted_to IS NULL
                 AND iv.id = (dv.cur_version(q.id)).id,
      'reopen', v_cancel AND q.doc_type <> 'facture' AND v_st IN ('accepted', 'refused') AND q.converted_to IS NULL,
      'cancel', v_cancel AND q.number IS NOT NULL AND q.status <> 'cancelled' AND q.converted_to IS NULL,
      'delete', q.number IS NULL AND dv.can(v_uid, q.doc_type || '.edit') AND (v_cancel OR q.created_by = v_uid),
      'pay', q.doc_type = 'facture' AND q.status = 'sent' AND dv.can(v_uid, 'pay.record') AND v_amt,
      'discard_version', v_edit AND v.issued_at IS NULL AND v.n > 1 AND q.status <> 'cancelled'));
END $$;

-- ================================================================== documents : enregistrement
-- Brouillon jamais émis ou nouvelle version non émise : modifiée sur place.
-- Devis / proforma déjà émis : une NOUVELLE version est créée, l'ancienne reste en lecture seule.
-- Facture émise : jamais modifiée (elle s'annule). Document transformé en facture : lecture seule.
CREATE OR REPLACE FUNCTION api.quote_save(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes; v dv.quote_versions; c dv.clients; v_id int := (p ->> 'id')::int;
        o jsonb; l jsonb; v_opt int; i int; j int; v_days int; v_rate numeric; v_unit text; v_qty numeric; v_price numeric;
        v_dtype text; v_dval numeric; v_type text; v_cid int; pr jsonb; v_tva boolean; v_legal boolean; v_pm text; v_pdays int; v_extra jsonb;
BEGIN
  IF v_id IS NULL THEN
    v_cid := dv.cid();
    v_type := coalesce(nullif(p ->> 'doc_type', ''), 'devis');
    IF v_type NOT IN ('devis', 'proforma', 'facture') THEN PERFORM dv.err('DV422', 'Type de document invalide'); END IF;
  ELSE
    SELECT * INTO q FROM dv.quotes WHERE id = v_id FOR UPDATE;
    IF NOT FOUND THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
    PERFORM dv.check_doc_access(q, v_uid);
    v_cid := q.company_id; v_type := q.doc_type;
  END IF;
  PERFORM dv.need(v_type || '.edit');
  PERFORM dv.need('see.amounts');
  pr := dv.prefs(v_cid);
  SELECT * INTO c FROM dv.clients WHERE id = (p ->> 'client_id')::int;
  IF NOT FOUND OR NOT dv.client_visible(c.company_id, v_cid) THEN PERFORM dv.err('DV422', 'Choisissez un client'); END IF;
  IF jsonb_typeof(p -> 'options') IS DISTINCT FROM 'array' OR jsonb_array_length(p -> 'options') = 0 THEN
    PERFORM dv.err('DV422', 'Le document doit contenir au moins une option');
  END IF;
  IF jsonb_array_length(p -> 'options') > 6 THEN PERFORM dv.err('DV422', '6 options au maximum'); END IF;
  IF v_type = 'facture' AND jsonb_array_length(p -> 'options') > 1 THEN PERFORM dv.err('DV422', 'Une facture n''a qu''une seule option'); END IF;
  v_days := coalesce(nullif(p ->> 'validity_days', '')::int, (pr ->> 'validity_days')::int, 30);
  IF v_days NOT BETWEEN 1 AND 365 THEN PERFORM dv.err('DV422', 'Validité : de 1 à 365 jours'); END IF;
  IF length(coalesce(p ->> 'objet', '')) > 200 THEN PERFORM dv.err('DV422', 'Objet : 200 caractères maximum'); END IF;
  v_rate := (pr ->> 'tva_rate')::numeric;
  -- régime IFU : pas de TVA
  v_tva := CASE WHEN pr ->> 'tva_regime' = 'ifu' THEN false ELSE coalesce((p ->> 'tva_enabled')::boolean, (pr ->> 'tva_default')::boolean, true) END;
  -- informations légales : modifiables sur un devis / bon et sur une proforma ; toujours affichées sur une facture
  v_legal := CASE WHEN v_type IN ('devis', 'proforma') THEN coalesce((p ->> 'show_legal')::boolean, (pr ->> (v_type || '_show_legal'))::boolean, true) ELSE true END;
  v_pm := nullif(p ->> 'payment_method', '');
  IF v_pm IS NOT NULL AND v_pm NOT IN ('especes', 'cheque', 'virement', 'versement', 'carte', 'traite', 'autre') THEN PERFORM dv.err('DV422', 'Mode de paiement invalide'); END IF;
  IF v_type = 'facture' AND v_pm IS NULL THEN v_pm := pr ->> 'payment_method'; END IF;
  v_pdays := coalesce(nullif(p ->> 'payment_days', '')::int, CASE WHEN v_type = 'facture' THEN (pr ->> 'payment_days')::int END);
  IF v_pdays IS NOT NULL AND v_pdays NOT BETWEEN 0 AND 365 THEN PERFORM dv.err('DV422', 'Délai d''encaissement : de 0 à 365 jours'); END IF;

  IF v_id IS NULL THEN
    INSERT INTO dv.quotes (client_id, created_by, company_id, doc_type) VALUES (c.id, v_uid, v_cid, v_type) RETURNING * INTO q;
    INSERT INTO dv.quote_versions (quote_id, n, objet, client, company, tva_enabled, tva_rate, validity_days, conditions, notes, created_by,
                                   show_legal, payment_method, payment_days)
    VALUES (q.id, 1, coalesce(btrim(p ->> 'objet'), ''), dv.client_json(c), dv.company_json(v_cid), v_tva, v_rate, v_days,
            coalesce(p ->> 'conditions', pr ->> 'conditions', ''), coalesce(p ->> 'notes', ''), v_uid, v_legal, v_pm, v_pdays)
    RETURNING * INTO v;
    PERFORM dv.audit(v_uid, 'quote_created', dv.doc_label(v_type) || ' brouillon #' || q.id);
  ELSE
    IF q.status = 'cancelled' THEN PERFORM dv.err('DV409', 'Un document annulé ne peut plus être modifié'); END IF;
    IF q.converted_to IS NOT NULL THEN PERFORM dv.err('DV409', 'Document transformé en facture : lecture seule'); END IF;
    IF q.doc_type = 'facture' AND (dv.issued_version(q.id)).id IS NOT NULL THEN
      PERFORM dv.err('DV409', 'Une facture émise ne peut plus être modifiée : annulez-la si nécessaire');
    END IF;
    PERFORM dv.check_lock(q.id, v_uid);
    v := dv.cur_version(q.id);
    IF (p ->> 'base_n') IS NOT NULL AND (p ->> 'base_n')::int <> v.n THEN
      PERFORM dv.err('DV409', 'Ce document a été modifié entre-temps (version ' || v.n || '). Rouvrez-le.');
    END IF;
    IF v.issued_at IS NULL THEN
      UPDATE dv.quote_versions SET objet = coalesce(btrim(p ->> 'objet'), ''), client = dv.client_json(c), company = dv.company_json(v_cid),
        tva_enabled = v_tva, tva_rate = v_rate, validity_days = v_days,
        conditions = coalesce(p ->> 'conditions', conditions), notes = coalesce(p ->> 'notes', notes),
        show_legal = v_legal, payment_method = v_pm, payment_days = v_pdays
      WHERE id = v.id RETURNING * INTO v;
      DELETE FROM dv.quote_options WHERE version_id = v.id;
    ELSE
      INSERT INTO dv.quote_versions (quote_id, n, objet, client, company, tva_enabled, tva_rate, validity_days, conditions, notes, created_by,
                                     show_legal, payment_method, payment_days)
      VALUES (q.id, v.n + 1, coalesce(btrim(p ->> 'objet'), ''), dv.client_json(c), dv.company_json(v_cid), v_tva, v_rate, v_days,
              coalesce(p ->> 'conditions', v.conditions), coalesce(p ->> 'notes', v.notes), v_uid, v_legal, v_pm, v_pdays)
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
      -- colonnes ajoutées (x1, x2, x3) : texte court
      SELECT coalesce(jsonb_object_agg(k, left(btrim(val), 80)), '{}') INTO v_extra
        FROM jsonb_each_text(CASE WHEN jsonb_typeof(l -> 'extra') = 'object' THEN l -> 'extra' ELSE '{}' END) e(k, val)
        WHERE k IN ('x1', 'x2', 'x3') AND btrim(val) <> '';
      INSERT INTO dv.quote_lines (option_id, pos, product_id, name, ref, extra, unit, qty, price, total)
      VALUES (v_opt, j, (SELECT id FROM dv.products WHERE id = (l ->> 'product_id')::int), left(btrim(l ->> 'name'), 200),
              left(nullif(btrim(l ->> 'ref'), ''), 40), v_extra, v_unit, v_qty, v_price, round(v_qty * v_price, 2));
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
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
  PERFORM dv.check_doc_access(q, v_uid);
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


-- ================================================================== documents : émission (PDF / envoi) et statuts
-- Première émission : numéro attribué (par entreprise et par type). Toute émission fige la version.
-- Devis / proforma : date de validité. Facture : échéance = date d'émission + délai d'encaissement.
CREATE OR REPLACE FUNCTION dv.issue_doc(p_quote int, p_uid int) RETURNS void LANGUAGE plpgsql AS $$
DECLARE q dv.quotes; v dv.quote_versions; c dv.clients; co jsonb;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = p_quote FOR UPDATE;
  v := dv.cur_version(q.id);
  IF v.issued_at IS NOT NULL THEN RETURN; END IF;
  IF NOT EXISTS (SELECT 1 FROM dv.quote_options o JOIN dv.quote_lines l ON l.option_id = o.id WHERE o.version_id = v.id) THEN
    PERFORM dv.err('DV422', 'Ajoutez au moins une ligne avant d''émettre le document');
  END IF;
  IF EXISTS (SELECT 1 FROM dv.quote_options o WHERE o.version_id = v.id AND NOT EXISTS (SELECT 1 FROM dv.quote_lines l WHERE l.option_id = o.id)) THEN
    PERFORM dv.err('DV422', 'Une option est vide : ajoutez des lignes ou supprimez-la');
  END IF;
  co := dv.company_json(q.company_id);
  -- mentions obligatoires d'une facture (décret exécutif 05-468) : identité et identifiants fiscaux du vendeur
  -- (proforma sans informations légales affichées : nom et adresse suffisent ; la facture les exige toujours)
  IF (q.doc_type = 'facture' OR (q.doc_type = 'proforma' AND v.show_legal))
     AND (coalesce(co ->> 'name', '') = '' OR coalesce(co ->> 'rc', '') = '' OR coalesce(co ->> 'nif', '') = '' OR coalesce(co ->> 'address', '') = '') THEN
    PERFORM dv.err('DV422', 'Complétez d''abord le nom, l''adresse, le RC et le NIF de l''entreprise (Réglages → Entreprises)');
  END IF;
  IF q.doc_type = 'proforma' AND (coalesce(co ->> 'name', '') = '' OR coalesce(co ->> 'address', '') = '') THEN
    PERFORM dv.err('DV422', 'Complétez d''abord le nom et l''adresse de l''entreprise (Réglages → Entreprises)');
  END IF;
  IF q.doc_type = 'facture' AND v.payment_method IS NULL THEN PERFORM dv.err('DV422', 'Indiquez le mode de paiement de la facture'); END IF;
  SELECT * INTO c FROM dv.clients WHERE id = q.client_id;
  IF q.number IS NULL THEN q.number := dv.next_number(q.company_id, q.doc_type); END IF;
  UPDATE dv.quote_versions SET issued_at = now(), client = dv.client_json(c), company = co,
    valid_until = CASE WHEN q.doc_type = 'facture' THEN NULL ELSE dv.today() + validity_days END,
    due_date = CASE WHEN q.doc_type = 'facture' THEN dv.today() + coalesce(payment_days, 0) END
  WHERE id = v.id;
  UPDATE dv.quotes SET number = q.number, status = 'sent', sent_at = now(), accepted_option = NULL, accepted_at = NULL,
    refused_at = NULL, updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(p_uid, 'quote_issued', q.number, jsonb_build_object('n', v.n, 'was', q.status, 'type', q.doc_type));
END $$;

CREATE OR REPLACE FUNCTION api.quote_issue(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
  PERFORM dv.check_doc_access(q, v_uid);
  IF q.status = 'cancelled' THEN PERFORM dv.err('DV409', 'Document annulé'); END IF;
  IF (dv.cur_version(q.id)).issued_at IS NOT NULL THEN RETURN api.quote_get(jsonb_build_object('id', q.id)); END IF;
  PERFORM dv.need(q.doc_type || '.edit');
  PERFORM dv.check_lock(q.id, v_uid);
  PERFORM dv.issue_doc(q.id, v_uid);
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

CREATE OR REPLACE FUNCTION api.quote_accept(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes; iv dv.quote_versions; v_opt int := (p ->> 'option_id')::int; v_n int;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
  PERFORM dv.check_doc_access(q, v_uid);
  IF q.doc_type = 'facture' THEN PERFORM dv.err('DV409', 'Une facture ne s''accepte pas : enregistrez les paiements'); END IF;
  PERFORM dv.need(q.doc_type || '.edit');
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
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
  PERFORM dv.check_doc_access(q, v_uid);
  IF q.doc_type = 'facture' THEN PERFORM dv.err('DV409', 'Une facture ne se refuse pas : elle s''annule'); END IF;
  PERFORM dv.need(q.doc_type || '.edit');
  IF q.status <> 'sent' THEN PERFORM dv.err('DV409', 'Seul un devis envoyé (ou expiré) peut être marqué refusé'); END IF;
  IF (dv.issued_version(q.id)).id <> (dv.cur_version(q.id)).id THEN
    PERFORM dv.err('DV409', 'Une nouvelle version est en préparation : émettez-la ou abandonnez-la d''abord');
  END IF;
  UPDATE dv.quotes SET status = 'refused', refused_at = now(), updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'quote_refused', q.number, jsonb_build_object('reason', dv.txt(p, 'reason')));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

-- Retour à « Envoyé » (erreur de saisie de l'acceptation ou du refus) : droit « annuler les documents »
CREATE OR REPLACE FUNCTION api.quote_reopen(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('doc.cancel'); q dv.quotes;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
  PERFORM dv.check_doc_access(q, v_uid);
  IF q.status NOT IN ('accepted', 'refused') OR q.doc_type = 'facture' THEN PERFORM dv.err('DV409', 'Seul un devis accepté ou refusé peut revenir à « Envoyé »'); END IF;
  IF q.converted_to IS NOT NULL THEN PERFORM dv.err('DV409', 'Déjà transformé en facture : annulez d''abord la facture'); END IF;
  UPDATE dv.quotes SET status = 'sent', accepted_option = NULL, accepted_at = NULL, refused_at = NULL, updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'quote_reopened', q.number, jsonb_build_object('was', q.status));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

-- Annulation : motif obligatoire ; un document numéroté n'est jamais supprimé.
-- Facture : seulement sans paiement actif ; le devis / proforma d'origine redevient transformable.
CREATE OR REPLACE FUNCTION api.quote_cancel(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('doc.cancel'); q dv.quotes;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
  PERFORM dv.check_doc_access(q, v_uid);
  IF q.number IS NULL THEN PERFORM dv.err('DV409', 'Un brouillon jamais envoyé se supprime, il ne s''annule pas'); END IF;
  IF q.status = 'cancelled' THEN PERFORM dv.err('DV409', 'Document déjà annulé'); END IF;
  IF q.converted_to IS NOT NULL THEN PERFORM dv.err('DV409', 'Ce document a été transformé en facture : annulez d''abord la facture'); END IF;
  IF length(coalesce(dv.txt(p, 'reason'), '')) < 3 THEN PERFORM dv.err('DV422', 'Indiquez le motif de l''annulation'); END IF;
  IF EXISTS (SELECT 1 FROM dv.payments WHERE quote_id = q.id AND cancelled_at IS NULL) THEN
    PERFORM dv.err('DV409', 'Cette facture a des paiements enregistrés : annulez-les d''abord');
  END IF;
  DELETE FROM dv.quote_versions WHERE quote_id = q.id AND issued_at IS NULL;
  UPDATE dv.quotes SET status = 'cancelled', cancelled_at = now(), cancelled_by = v_uid, cancel_reason = dv.txt(p, 'reason'),
    lock_user = NULL, lock_at = NULL, updated_at = now() WHERE id = q.id;
  UPDATE dv.quotes SET converted_to = NULL, updated_at = now() WHERE converted_to = q.id;
  PERFORM dv.audit(v_uid, 'quote_cancelled', q.number, jsonb_build_object('reason', dv.txt(p, 'reason'), 'was', q.status, 'type', q.doc_type));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

-- Suppression : uniquement un brouillon jamais émis (sans numéro), par son auteur ou un utilisateur qui peut annuler
CREATE OR REPLACE FUNCTION api.quote_delete(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
  PERFORM dv.check_doc_access(q, v_uid);
  IF q.number IS NOT NULL THEN PERFORM dv.err('DV409', 'Un document numéroté ne se supprime jamais : il peut être annulé'); END IF;
  PERFORM dv.need(q.doc_type || '.edit');
  IF q.created_by <> v_uid AND NOT dv.can(v_uid, 'doc.cancel') THEN PERFORM dv.err('DV403', 'Seul l''auteur ou un responsable peut supprimer ce brouillon'); END IF;
  PERFORM dv.check_lock(q.id, v_uid);
  UPDATE dv.quotes SET duplicated_from = NULL WHERE duplicated_from = q.id;
  DELETE FROM dv.quotes WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'draft_deleted', 'brouillon #' || q.id);
  RETURN jsonb_build_object('ok', true);
END $$;

-- Dupliquer : nouveau brouillon (même type ou autre type : devis → proforma…), même contenu ; prix du catalogue en option
CREATE OR REPLACE FUNCTION api.quote_duplicate(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); src dv.quotes; sv dv.quote_versions; nq dv.quotes; nv dv.quote_versions; c dv.clients;
        o dv.quote_options; v_opt int; v_upd boolean := coalesce((p ->> 'update_prices')::boolean, false); v_type text; pr jsonb;
BEGIN
  SELECT * INTO src FROM dv.quotes WHERE id = (p ->> 'id')::int;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
  PERFORM dv.check_doc_access(src, v_uid);
  v_type := coalesce(nullif(p ->> 'doc_type', ''), src.doc_type);
  IF v_type NOT IN ('devis', 'proforma', 'facture') THEN PERFORM dv.err('DV422', 'Type de document invalide'); END IF;
  PERFORM dv.need(v_type || '.edit'); PERFORM dv.need('see.amounts');
  pr := dv.prefs(src.company_id);
  sv := coalesce(dv.issued_version(src.id), dv.cur_version(src.id));
  SELECT * INTO c FROM dv.clients WHERE id = coalesce((p ->> 'client_id')::int, src.client_id);
  IF NOT FOUND OR NOT dv.client_visible(c.company_id, src.company_id) THEN PERFORM dv.err('DV422', 'Client introuvable'); END IF;
  IF v_type = 'facture' AND (SELECT count(*) FROM dv.quote_options WHERE version_id = sv.id) > 1 THEN
    PERFORM dv.err('DV422', 'Ce document a plusieurs options : utilisez « Transformer en facture » pour choisir l''option');
  END IF;
  INSERT INTO dv.quotes (client_id, created_by, duplicated_from, company_id, doc_type) VALUES (c.id, v_uid, src.id, src.company_id, v_type) RETURNING * INTO nq;
  INSERT INTO dv.quote_versions (quote_id, n, objet, client, company, tva_enabled, tva_rate, validity_days, conditions, notes, created_by,
                                 show_legal, payment_method, payment_days)
  VALUES (nq.id, 1, sv.objet, dv.client_json(c), dv.company_json(src.company_id), sv.tva_enabled AND pr ->> 'tva_regime' = 'tva', (pr ->> 'tva_rate')::numeric,
          sv.validity_days, sv.conditions, sv.notes, v_uid, CASE WHEN v_type IN ('devis', 'proforma') THEN sv.show_legal ELSE true END,
          coalesce(sv.payment_method, CASE WHEN v_type = 'facture' THEN pr ->> 'payment_method' END),
          coalesce(sv.payment_days, CASE WHEN v_type = 'facture' THEN (pr ->> 'payment_days')::int END)) RETURNING * INTO nv;
  FOR o IN SELECT * FROM dv.quote_options WHERE version_id = sv.id ORDER BY pos LOOP
    INSERT INTO dv.quote_options (version_id, pos, title, discount_type, discount_value)
    VALUES (nv.id, o.pos, o.title, o.discount_type, o.discount_value) RETURNING id INTO v_opt;
    INSERT INTO dv.quote_lines (option_id, pos, product_id, name, ref, extra, unit, qty, price, total)
    SELECT v_opt, l.pos, l.product_id, l.name, l.ref, l.extra, l.unit, l.qty,
           CASE WHEN v_upd AND pr2.id IS NOT NULL AND NOT pr2.archived THEN pr2.price ELSE l.price END, 0
    FROM dv.quote_lines l LEFT JOIN dv.products pr2 ON pr2.id = l.product_id WHERE l.option_id = o.id;
    BEGIN
      PERFORM dv.calc_option(v_opt);
    EXCEPTION WHEN SQLSTATE 'DV422' THEN   -- remise fixe devenue supérieure au total : remise retirée
      UPDATE dv.quote_options SET discount_type = 'none', discount_value = 0 WHERE id = v_opt;
      PERFORM dv.calc_option(v_opt);
    END;
  END LOOP;
  PERFORM dv.audit(v_uid, 'quote_duplicated', coalesce(src.number, 'brouillon #' || src.id), jsonb_build_object('new', nq.id, 'type', v_type, 'update_prices', v_upd));
  RETURN api.quote_get(jsonb_build_object('id', nq.id));
END $$;

-- ================================================================== transformer un devis / une proforma en facture
-- Crée une facture (son propre numéro, numérotation séparée) avec le même client, les mêmes lignes et les mêmes montants
-- (option retenue). Les informations légales y figurent toujours. L'original reste lié et passe en lecture seule.
CREATE OR REPLACE FUNCTION api.quote_convert(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('doc.convert'); q dv.quotes; iv dv.quote_versions; c dv.clients; f dv.quotes; fv dv.quote_versions;
        o dv.quote_options; v_opt int; v_new int; v_pm text; v_days int; pr jsonb; n int;
BEGIN
  PERFORM dv.need('see.amounts');
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Document introuvable'); END IF;
  PERFORM dv.check_doc_access(q, v_uid);
  IF q.doc_type = 'facture' THEN PERFORM dv.err('DV409', 'C''est déjà une facture'); END IF;
  IF q.converted_to IS NOT NULL THEN PERFORM dv.err('DV409', 'Déjà transformé en facture'); END IF;
  IF q.status NOT IN ('sent', 'accepted') THEN
    PERFORM dv.err('DV409', CASE q.status WHEN 'draft' THEN 'Émettez d''abord le document (PDF ou envoi)' WHEN 'refused' THEN 'Document refusé : remettez-le à « Envoyé » d''abord'
                                          ELSE 'Document annulé' END);
  END IF;
  iv := dv.issued_version(q.id);
  IF iv.id <> (dv.cur_version(q.id)).id THEN
    PERFORM dv.err('DV409', 'Une nouvelle version est en préparation : émettez-la ou abandonnez-la d''abord');
  END IF;
  v_opt := coalesce(q.accepted_option, (p ->> 'option_id')::int);
  SELECT count(*) INTO n FROM dv.quote_options WHERE version_id = iv.id;
  IF v_opt IS NULL AND n = 1 THEN SELECT id INTO v_opt FROM dv.quote_options WHERE version_id = iv.id; END IF;
  IF v_opt IS NULL THEN PERFORM dv.err('DV422', 'Indiquez l''option retenue par le client'); END IF;
  SELECT * INTO o FROM dv.quote_options WHERE id = v_opt AND version_id = iv.id;
  IF NOT FOUND THEN PERFORM dv.err('DV422', 'Cette option n''appartient pas à la version envoyée'); END IF;
  pr := dv.prefs(q.company_id);
  v_pm := coalesce(nullif(p ->> 'payment_method', ''), iv.payment_method, pr ->> 'payment_method');
  IF v_pm NOT IN ('especes', 'cheque', 'virement', 'versement', 'carte', 'traite', 'autre') THEN PERFORM dv.err('DV422', 'Mode de paiement invalide'); END IF;
  v_days := coalesce(nullif(p ->> 'payment_days', '')::int, iv.payment_days, (pr ->> 'payment_days')::int);
  IF v_days NOT BETWEEN 0 AND 365 THEN PERFORM dv.err('DV422', 'Délai d''encaissement : de 0 à 365 jours'); END IF;
  SELECT * INTO c FROM dv.clients WHERE id = q.client_id;

  INSERT INTO dv.quotes (client_id, created_by, company_id, doc_type, source_id) VALUES (q.client_id, v_uid, q.company_id, 'facture', q.id) RETURNING * INTO f;
  INSERT INTO dv.quote_versions (quote_id, n, objet, client, company, tva_enabled, tva_rate, validity_days, conditions, notes, created_by,
                                 show_legal, payment_method, payment_days)
  VALUES (f.id, 1, iv.objet, dv.client_json(c), dv.company_json(q.company_id), iv.tva_enabled, iv.tva_rate, iv.validity_days,
          '', iv.notes, v_uid, true, v_pm, v_days) RETURNING * INTO fv;
  INSERT INTO dv.quote_options (version_id, pos, title, discount_type, discount_value) VALUES (fv.id, 1, '', o.discount_type, o.discount_value) RETURNING id INTO v_new;
  INSERT INTO dv.quote_lines (option_id, pos, product_id, name, ref, extra, unit, qty, price, total)
  SELECT v_new, l.pos, l.product_id, l.name, l.ref, l.extra, l.unit, l.qty, l.price, l.total FROM dv.quote_lines l WHERE l.option_id = o.id;
  PERFORM dv.calc_option(v_new);
  PERFORM dv.issue_doc(f.id, v_uid);
  UPDATE dv.quotes SET status = 'accepted', accepted_option = v_opt, accepted_at = coalesce(accepted_at, now()),
    converted_to = f.id, lock_user = NULL, lock_at = NULL, updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'quote_converted', q.number, jsonb_build_object('facture', (SELECT number FROM dv.quotes WHERE id = f.id), 'option', o.pos));
  RETURN api.quote_get(jsonb_build_object('id', f.id));
END $$;

-- ================================================================== suivi des factures : paiements
CREATE OR REPLACE FUNCTION api.payment_add(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('pay.record'); q dv.quotes; v_amt numeric; v_on date; v_m text; st jsonb;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'quote_id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Facture introuvable'); END IF;
  PERFORM dv.check_doc_access(q, v_uid);
  IF q.doc_type <> 'facture' THEN PERFORM dv.err('DV409', 'Les paiements s''enregistrent sur une facture'); END IF;
  IF q.status <> 'sent' THEN PERFORM dv.err('DV409', CASE WHEN q.status = 'cancelled' THEN 'Facture annulée' ELSE 'Émettez d''abord la facture' END); END IF;
  v_amt := dv.num(p, 'amount', 'Montant');
  IF v_amt <= 0 OR v_amt <> round(v_amt, 2) THEN PERFORM dv.err('DV422', 'Montant : supérieur à 0, 2 décimales au maximum'); END IF;
  st := dv.pay_state(q.id);
  IF v_amt > (st ->> 'remaining')::numeric THEN
    PERFORM dv.err('DV422', 'Le montant dépasse le reste à payer (' || to_char((st ->> 'remaining')::numeric, 'FM999G999G999G990D00') || ' DA)');
  END IF;
  v_on := coalesce(nullif(p ->> 'paid_on', '')::date, dv.today());
  IF v_on > dv.today() THEN PERFORM dv.err('DV422', 'La date du paiement ne peut pas être dans le futur'); END IF;
  v_m := coalesce(nullif(p ->> 'method', ''), 'especes');
  IF v_m NOT IN ('especes', 'cheque', 'virement', 'versement', 'carte', 'traite', 'autre') THEN PERFORM dv.err('DV422', 'Mode de paiement invalide'); END IF;
  INSERT INTO dv.payments (quote_id, paid_on, amount, method, reference, note, created_by)
  VALUES (q.id, v_on, v_amt, v_m, left(dv.txt(p, 'reference'), 80), left(dv.txt(p, 'note'), 300), v_uid);
  UPDATE dv.quotes SET updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'payment_added', q.number, jsonb_build_object('amount', v_amt, 'method', v_m, 'on', v_on));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

CREATE OR REPLACE FUNCTION api.payment_cancel(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('pay.record'); y dv.payments; q dv.quotes;
BEGIN
  SELECT * INTO y FROM dv.payments WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Paiement introuvable'); END IF;
  SELECT * INTO q FROM dv.quotes WHERE id = y.quote_id;
  PERFORM dv.check_doc_access(q, v_uid);
  IF y.cancelled_at IS NOT NULL THEN PERFORM dv.err('DV409', 'Paiement déjà annulé'); END IF;
  IF length(coalesce(dv.txt(p, 'reason'), '')) < 3 THEN PERFORM dv.err('DV422', 'Indiquez le motif de l''annulation'); END IF;
  UPDATE dv.payments SET cancelled_at = now(), cancelled_by = v_uid, cancel_reason = dv.txt(p, 'reason') WHERE id = y.id;
  UPDATE dv.quotes SET updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'payment_cancelled', q.number, jsonb_build_object('amount', y.amount, 'reason', dv.txt(p, 'reason')));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
END $$;

-- Suivi : factures émises de l'entreprise avec payé / reste / échéance / état, et les totaux
CREATE OR REPLACE FUNCTION api.suivi_list(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('see.suivi'); v_cid int := dv.cid(); v_f text := coalesce(p ->> 'filter', 'open');
        v_q text := '%' || lower(coalesce(btrim(p ->> 'q'), '')) || '%';
        m0 date := date_trunc('month', dv.today())::date;
BEGIN
  PERFORM dv.need('see.amounts');
  RETURN (WITH f AS (
      SELECT q.id, q.number, q.client_id, c.name AS client, c.phone, q.sent_at, dv.pay_state(q.id) AS st
      FROM dv.quotes q JOIN dv.clients c ON c.id = q.client_id
      WHERE q.company_id = v_cid AND q.doc_type = 'facture' AND q.status = 'sent'
        AND (lower(c.name) LIKE v_q OR lower(coalesce(q.number, '')) LIKE v_q OR coalesce(c.phone, '') LIKE v_q))
    SELECT jsonb_build_object(
      'stats', jsonb_build_object(
        'remaining', coalesce((SELECT sum((st ->> 'remaining')::numeric) FROM f), 0),
        'overdue_count', (SELECT count(*) FROM f WHERE st ->> 'state' = 'overdue'),
        'overdue_amount', coalesce((SELECT sum((st ->> 'remaining')::numeric) FROM f WHERE st ->> 'state' = 'overdue'), 0),
        'open_count', (SELECT count(*) FROM f WHERE st ->> 'state' <> 'paid'),
        'month_collected', coalesce((SELECT sum(y.amount) FROM dv.payments y JOIN dv.quotes q ON q.id = y.quote_id
                                     WHERE q.company_id = v_cid AND y.cancelled_at IS NULL AND y.paid_on >= m0), 0)),
      'items', coalesce((SELECT jsonb_agg(jsonb_build_object('id', id, 'number', number, 'client', client, 'client_phone', phone,
          'issued_at', sent_at) || st ORDER BY (st ->> 'state') = 'overdue' DESC, (st ->> 'due_date') NULLS LAST, number)
        FROM f WHERE CASE v_f WHEN 'open' THEN st ->> 'state' <> 'paid' WHEN 'all' THEN true ELSE st ->> 'state' = v_f END), '[]')));
END $$;

-- ================================================================== mise en page des documents
CREATE OR REPLACE FUNCTION dv.layout(p_cid int, p_type text) RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT coalesce((SELECT layout FROM dv.doc_layouts WHERE company_id = p_cid AND doc_type = p_type), dv.default_layout(p_type)) $$;

CREATE OR REPLACE FUNCTION api.layout_get(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_cid int := coalesce((p ->> 'company_id')::int, dv.cid()); v_type text := coalesce(p ->> 'doc_type', 'devis');
BEGIN
  IF NOT dv.can_company(dv.uid(), v_cid) THEN PERFORM dv.err('DV403', 'Vous n''avez pas accès à cette entreprise'); END IF;
  IF v_type NOT IN ('devis', 'proforma', 'facture') THEN PERFORM dv.err('DV422', 'Type de document invalide'); END IF;
  RETURN jsonb_build_object('layout', dv.layout(v_cid, v_type), 'default', dv.default_layout(v_type),
    'custom', EXISTS (SELECT 1 FROM dv.doc_layouts WHERE company_id = v_cid AND doc_type = v_type));
END $$;

-- Validation : identifiants connus, textes courts, largeurs de 5 à 120 mm (le document échappe tout le texte)
CREATE OR REPLACE FUNCTION dv.check_layout(j jsonb) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE b jsonb; c jsonb; v_blocks jsonb := '[]'; v_cols jsonb := '[]'; k text; v_fields jsonb := '{}'; w numeric; v_ids text[] := '{}';
BEGIN
  IF jsonb_typeof(j) <> 'object' OR jsonb_typeof(j -> 'blocks') <> 'array' OR jsonb_typeof(j -> 'columns') <> 'array' THEN
    PERFORM dv.err('DV422', 'Mise en page invalide');
  END IF;
  IF jsonb_array_length(j -> 'blocks') > 24 OR jsonb_array_length(j -> 'columns') > 12 THEN PERFORM dv.err('DV422', 'Trop d''éléments dans la mise en page'); END IF;
  FOR b IN SELECT * FROM jsonb_array_elements(j -> 'blocks') LOOP
    k := b ->> 'id';
    IF k IS NULL OR k = ANY (v_ids) THEN PERFORM dv.err('DV422', 'Bloc en double ou sans identifiant'); END IF;
    v_ids := v_ids || k;
    IF k IN ('header', 'client', 'objet', 'lines', 'payment', 'conditions', 'notes', 'sign', 'footer') THEN
      v_blocks := v_blocks || jsonb_build_array(jsonb_build_object('id', k, 'show', coalesce((b ->> 'show')::boolean, true)));
    ELSIF k ~ '^(text|stamp)[0-9]{1,2}$' THEN
      IF length(coalesce(b ->> 'title', '')) > 80 OR length(coalesce(b ->> 'text', '')) > 1000 THEN PERFORM dv.err('DV422', 'Texte du bloc trop long'); END IF;
      v_blocks := v_blocks || jsonb_build_array(jsonb_build_object('id', k, 'show', coalesce((b ->> 'show')::boolean, true),
        'title', coalesce(b ->> 'title', ''), 'text', coalesce(b ->> 'text', '')));
    ELSE PERFORM dv.err('DV422', 'Bloc inconnu : ' || k); END IF;
  END LOOP;
  v_ids := '{}';
  FOR c IN SELECT * FROM jsonb_array_elements(j -> 'columns') LOOP
    k := c ->> 'id';
    IF k IS NULL OR k = ANY (v_ids) OR k NOT IN ('n', 'ref', 'designation', 'qty', 'unit', 'price', 'total', 'x1', 'x2', 'x3') THEN
      PERFORM dv.err('DV422', 'Colonne inconnue ou en double : ' || coalesce(k, '?'));
    END IF;
    v_ids := v_ids || k;
    w := CASE WHEN c ->> 'width' IS NULL OR c ->> 'width' = '' THEN NULL ELSE dv.num(c, 'width', 'Largeur') END;
    IF w IS NOT NULL AND (w < 5 OR w > 120) THEN PERFORM dv.err('DV422', 'Largeur de colonne : de 5 à 120 mm'); END IF;
    IF length(coalesce(c ->> 'label', '')) > 40 THEN PERFORM dv.err('DV422', 'Titre de colonne : 40 caractères maximum'); END IF;
    v_cols := v_cols || jsonb_build_array(jsonb_build_object('id', k, 'label', coalesce(nullif(btrim(c ->> 'label'), ''), k),
      'show', coalesce((c ->> 'show')::boolean, true), 'width', w));
  END LOOP;
  IF NOT v_ids @> ARRAY['designation'] THEN PERFORM dv.err('DV422', 'La colonne « Désignation » est obligatoire'); END IF;
  FOR k IN SELECT * FROM jsonb_object_keys(coalesce(j -> 'fields', '{}')) LOOP
    IF k IN ('logo', 'activity', 'address', 'phone', 'email', 'legal', 'validity', 'client_phone', 'client_address', 'client_legal',
             'words', 'rib', 'sign_client', 'sign_company', 'stripes') THEN
      v_fields := v_fields || jsonb_build_object(k, coalesce((j -> 'fields' ->> k)::boolean, true));
    END IF;
  END LOOP;
  IF length(coalesce(j ->> 'title', '')) > 40 THEN PERFORM dv.err('DV422', 'Titre du document : 40 caractères maximum'); END IF;
  RETURN jsonb_build_object('title', coalesce(nullif(btrim(j ->> 'title'), ''), 'DEVIS'), 'blocks', v_blocks, 'columns', v_cols, 'fields', v_fields);
END $$;

CREATE OR REPLACE FUNCTION api.layout_set(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.need('settings.edit'); v_cid int := coalesce((p ->> 'company_id')::int, dv.cid()); v_type text := p ->> 'doc_type'; v_l jsonb;
BEGIN
  IF NOT dv.can_company(v_uid, v_cid) THEN PERFORM dv.err('DV403', 'Vous n''avez pas accès à cette entreprise'); END IF;
  IF v_type NOT IN ('devis', 'proforma', 'facture') THEN PERFORM dv.err('DV422', 'Type de document invalide'); END IF;
  IF coalesce((p ->> 'reset')::boolean, false) THEN
    DELETE FROM dv.doc_layouts WHERE company_id = v_cid AND doc_type = v_type;
    PERFORM dv.audit(v_uid, 'layout_reset', v_type);
  ELSE
    v_l := dv.check_layout(p -> 'layout');
    INSERT INTO dv.doc_layouts VALUES (v_cid, v_type, v_l, now(), v_uid)
    ON CONFLICT (company_id, doc_type) DO UPDATE SET layout = EXCLUDED.layout, updated_at = now(), updated_by = v_uid;
    PERFORM dv.audit(v_uid, 'layout_saved', v_type);
  END IF;
  RETURN api.layout_get(jsonb_build_object('company_id', v_cid, 'doc_type', v_type));
END $$;

-- Contrôle d'un droit (routes du serveur : PDF, sauvegardes, mises à jour…)
CREATE OR REPLACE FUNCTION api.check_perm(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
BEGIN
  IF p ->> 'key' = 'admin' THEN PERFORM dv.need_admin(); ELSE PERFORM dv.need(p ->> 'key'); END IF;
  RETURN jsonb_build_object('ok', true);
END $$;

-- Abandonner une nouvelle version non émise : on revient à la dernière version émise
CREATE OR REPLACE FUNCTION api.quote_discard_version(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
DECLARE v_uid int := dv.uid(); q dv.quotes; v dv.quote_versions;
BEGIN
  SELECT * INTO q FROM dv.quotes WHERE id = (p ->> 'id')::int FOR UPDATE;
  IF NOT FOUND THEN PERFORM dv.err('DV404', 'Devis introuvable'); END IF;
  PERFORM dv.check_doc_access(q, v_uid);
  PERFORM dv.need(q.doc_type || '.edit');
  v := dv.cur_version(q.id);
  IF v.issued_at IS NOT NULL OR v.n = 1 THEN PERFORM dv.err('DV409', 'Aucune nouvelle version à abandonner'); END IF;
  PERFORM dv.check_lock(q.id, v_uid);
  DELETE FROM dv.quote_versions WHERE id = v.id;
  UPDATE dv.quotes SET updated_at = now() WHERE id = q.id;
  PERFORM dv.audit(v_uid, 'version_discarded', q.number, jsonb_build_object('n', v.n));
  RETURN api.quote_get(jsonb_build_object('id', q.id));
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
  IF NOT dv.is_system() THEN v_uid := dv.need('backup'); END IF;
  INSERT INTO dv.backups (kind, at, file_name, size, sha256, local_ok, drive_file_id, drive_error, created_by)
  VALUES (p ->> 'kind', coalesce((p ->> 'at')::timestamptz, now()), p ->> 'file_name', (p ->> 'size')::bigint, p ->> 'sha256',
          coalesce((p ->> 'local_ok')::boolean, true), p ->> 'drive_file_id', p ->> 'drive_error', v_uid)
  ON CONFLICT (file_name) DO UPDATE SET drive_file_id = coalesce(EXCLUDED.drive_file_id, dv.backups.drive_file_id), drive_error = EXCLUDED.drive_error;
  RETURN jsonb_build_object('ok', true);
END $$;

CREATE OR REPLACE FUNCTION api.backups_list(p jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = dv, public AS $$
BEGIN
  IF NOT dv.is_system() THEN PERFORM dv.need('backup'); END IF;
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
