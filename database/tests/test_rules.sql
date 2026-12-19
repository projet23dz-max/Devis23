-- Devis23 — tests des règles (base de TEST vide, superutilisateur). Dernière ligne : « N / N tests réussis »
\set ON_ERROR_STOP 1
SET client_min_messages = warning;
CREATE TEMP TABLE t_res (n serial, name text, ok boolean, info text);
CREATE TEMP TABLE t_ids (k text PRIMARY KEY, v int);
GRANT ALL ON t_res, t_ids TO devis_app; GRANT ALL ON SEQUENCE t_res_n_seq TO devis_app;

CREATE FUNCTION pg_temp.as_user(p_user text) RETURNS int LANGUAGE plpgsql AS $$
DECLARE u dv.users;
BEGIN
  SELECT * INTO u FROM dv.users WHERE username = p_user;
  PERFORM set_config('devis.uid', u.id::text, false), set_config('devis.tv', u.token_version::text, false), set_config('devis.system', '', false);
  RETURN u.id;
END $$;
CREATE FUNCTION pg_temp.ok(p_name text, p_cond boolean, p_info text DEFAULT NULL) RETURNS void LANGUAGE sql AS $$
  INSERT INTO t_res (name, ok, info) VALUES (p_name, coalesce(p_cond, false), p_info) $$;
CREATE FUNCTION pg_temp.fails(p_name text, p_sql text, p_code text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE p_sql;
  INSERT INTO t_res (name, ok, info) VALUES (p_name, false, 'aucune erreur');
EXCEPTION WHEN others THEN
  INSERT INTO t_res (name, ok, info) VALUES (p_name, SQLSTATE = p_code, SQLSTATE || ' ' || SQLERRM);
END $$;
CREATE FUNCTION pg_temp.id(p_k text) RETURNS int LANGUAGE sql AS $$ SELECT v FROM t_ids WHERE k = p_k $$;
CREATE FUNCTION pg_temp.put(p_k text, p_v int) RETURNS int LANGUAGE sql AS $$
  INSERT INTO t_ids VALUES (p_k, p_v) ON CONFLICT (k) DO UPDATE SET v = EXCLUDED.v RETURNING v $$;
CREATE FUNCTION pg_temp.pid(p_ref text) RETURNS int LANGUAGE sql AS $$ SELECT id FROM dv.products WHERE ref = p_ref $$;

-- ------------------------------------------------------------------ montant en lettres
SELECT pg_temp.ok('lettres : 0', dv.int_words(0) = 'zéro');
SELECT pg_temp.ok('lettres : 21 / 71 / 80 / 81 / 91', dv.int_words(21) = 'vingt et un' AND dv.int_words(71) = 'soixante et onze'
  AND dv.int_words(80) = 'quatre-vingts' AND dv.int_words(81) = 'quatre-vingt-un' AND dv.int_words(91) = 'quatre-vingt-onze');
SELECT pg_temp.ok('lettres : 200 / 201 / 1000 / 2000', dv.int_words(200) = 'deux cents' AND dv.int_words(201) = 'deux cent un'
  AND dv.int_words(1000) = 'mille' AND dv.int_words(2000) = 'deux mille', dv.int_words(201));
SELECT pg_temp.ok('lettres : 80 000 / 200 000', dv.int_words(80000) = 'quatre-vingt mille' AND dv.int_words(200000) = 'deux cent mille', dv.int_words(80000));
SELECT pg_temp.ok('lettres : 2 000 000 / 200 000 000', dv.int_words(2000000) = 'deux millions' AND dv.int_words(200000000) = 'deux cents millions');
SELECT pg_temp.ok('lettres : 1 234 567', dv.int_words(1234567) = 'un million deux cent trente-quatre mille cinq cent soixante-sept', dv.int_words(1234567));
SELECT pg_temp.ok('montant : dinars et centimes', dv.amount_words(119595.50) = 'Cent dix-neuf mille cinq cent quatre-vingt-quinze dinars algériens et cinquante centimes', dv.amount_words(119595.50));
SELECT pg_temp.ok('montant : 1 dinar', dv.amount_words(1) = 'Un dinar algérien');

-- ------------------------------------------------------------------ connexion et utilisateurs
SELECT pg_temp.ok('login : mauvais mot de passe refusé', api.login('{"username":"admin","password":"x"}') ? 'error');
SELECT pg_temp.ok('login : admin initial, changement obligatoire', (api.login('{"username":"admin","password":"Admin@2026"}') ->> 'must_change_pw')::boolean);
SELECT pg_temp.fails('appel sans session refusé', $$SELECT api.me('{}')$$, 'DV401');
SELECT pg_temp.as_user('admin');
SELECT pg_temp.fails('mot de passe faible refusé', $$SELECT api.change_password('{"old":"Admin@2026","new":"abc"}')$$, 'DV422');
SELECT pg_temp.ok('changement de mot de passe', api.change_password('{"old":"Admin@2026","new":"Patron2026"}') ? 'tv');
SELECT pg_temp.fails('ancien jeton invalidé après changement', $$SELECT api.me('{}')$$, 'DV401');
SELECT pg_temp.as_user('admin');
SELECT pg_temp.ok('me : rôle admin', api.me('{}') ->> 'role' = 'admin');
SELECT pg_temp.ok('création employé', api.user_save('{"username":"emp","full_name":"Employé Un","role":"employee","password":"Employe2026","perms":{"devis.edit":true,"proforma.edit":true,"clients.edit":true,"see.amounts":true}}') ? 'id');
SELECT pg_temp.fails('identifiant en double', $$SELECT api.user_save('{"username":"emp","full_name":"X Y","password":"Abcdef123"}')$$, 'DV409');
SELECT pg_temp.fails('admin ne peut pas se rétrograder', $$SELECT api.user_save(jsonb_build_object('id', dv.uid(), 'role', 'employee'))$$, 'DV422');
SELECT pg_temp.ok('blocage après 5 essais', (SELECT bool_and(api.login('{"username":"emp","password":"faux"}') ? 'error') FROM generate_series(1, 5))
  AND api.login('{"username":"emp","password":"Employe2026"}') ->> 'error' LIKE 'Compte bloqué%');
UPDATE dv.users SET locked_until = NULL, failed_logins = 0 WHERE username = 'emp';

-- ------------------------------------------------------------------ réglages
SELECT pg_temp.as_user('emp');
SELECT pg_temp.fails('employé : réglages interdits', $$SELECT api.settings_set('{"tva_rate":9}')$$, 'DV403');
SELECT pg_temp.fails('employé : catalogue en lecture seule', $$SELECT api.product_save('{"name":"Test","price":10}')$$, 'DV403');
SELECT pg_temp.ok('employé : lit le catalogue', jsonb_array_length(api.catalogue_get('{}') -> 'products') = 15);
SELECT pg_temp.as_user('admin');
SELECT pg_temp.ok('réglages : entreprise enregistrée', api.settings_set('{"company":{"name":"SARL Test Sécurité","rc":"23B0001","nif":"0012345"}}') -> 'company' ->> 'name' = 'SARL Test Sécurité');
SELECT pg_temp.fails('réglages : TVA > 100 refusée', $$SELECT api.settings_set('{"tva_rate":150}')$$, 'DV422');
SELECT pg_temp.ok('logo PNG accepté', (api.logo_set(jsonb_build_object('data', encode('\x89504e470d0a1a0a0000000d49484452'::bytea, 'base64'))) ->> 'ok')::boolean);
SELECT pg_temp.fails('logo : faux fichier (contenu) refusé', $$SELECT api.logo_set(jsonb_build_object('data', encode('GIF89a....'::bytea, 'base64')))$$, 'DV422');

-- ------------------------------------------------------------------ clients et catalogue
SELECT pg_temp.as_user('emp');
SELECT pg_temp.put('c1', (api.client_save('{"name":"Karim Benali","phone":"0555 12 34 56","city":"Annaba"}') ->> 'id')::int);
SELECT pg_temp.ok('client créé par un employé', pg_temp.id('c1') IS NOT NULL);
SELECT pg_temp.fails('client : nom vide refusé', $$SELECT api.client_save('{"name":" "}')$$, 'DV422');
SELECT pg_temp.fails('client : téléphone invalide', $$SELECT api.client_save('{"name":"Ali","phone":"12"}')$$, 'DV422');
SELECT pg_temp.put('c2', (api.client_save('{"name":"Hôtel El Mountazah"}') ->> 'id')::int);
SELECT pg_temp.ok('client sans téléphone accepté', pg_temp.id('c2') IS NOT NULL);
SELECT pg_temp.ok('recherche client', jsonb_array_length(api.clients_list('{"q":"benali"}')) = 1);
SELECT pg_temp.as_user('admin');
SELECT pg_temp.fails('article : prix négatif refusé', $$SELECT api.product_save('{"name":"Test","price":-5}')$$, 'DV422');
SELECT pg_temp.fails('article : référence en double', $$SELECT api.product_save('{"name":"Autre","ref":"CAM-D4","price":5}')$$, 'DV409');
SELECT pg_temp.ok('pack : total calculé', (SELECT (x ->> 'total')::numeric FROM jsonb_array_elements(api.catalogue_get('{}') -> 'packs') x LIMIT 1)
  = 2*8500 + 2*9500 + 26000 + 11500 + 80*85 + 4*2500 + 5000);

-- ------------------------------------------------------------------ calculs
SELECT pg_temp.as_user('emp');
SELECT pg_temp.put('q1', (api.quote_save(jsonb_build_object('client_id', pg_temp.id('c1'), 'objet', 'Installation 4 caméras',
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(
     jsonb_build_object('product_id', pg_temp.pid('CAM-D4'), 'name', 'Caméra IP dôme 4 MP', 'unit', 'u', 'qty', 4, 'price', 8500),
     jsonb_build_object('product_id', pg_temp.pid('CAB-C6'), 'name', 'Câble FTP Cat6', 'unit', 'm', 'qty', 85.5, 'price', 85),
     jsonb_build_object('name', 'Ligne libre offerte', 'unit', 'forfait', 'qty', 1, 'price', 0)))))) ->> 'id')::int);
SELECT pg_temp.ok('brouillon : sans numéro', (SELECT number FROM dv.quotes WHERE id = pg_temp.id('q1')) IS NULL);
SELECT pg_temp.ok('calcul : HT = 34000 + 7267.50', (SELECT total_ht FROM dv.quote_options o JOIN dv.quote_versions v ON v.id = o.version_id WHERE v.quote_id = pg_temp.id('q1')) = 41267.50);
SELECT pg_temp.ok('calcul : TVA 19 % et TTC', (SELECT tva = 7840.83 AND ttc = 49108.33 FROM dv.quote_options o JOIN dv.quote_versions v ON v.id = o.version_id WHERE v.quote_id = pg_temp.id('q1')));
-- remise en %
SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('q1'), 'client_id', pg_temp.id('c1'), 'objet', 'Installation 4 caméras',
  'options', jsonb_build_array(jsonb_build_object('discount_type', 'pct', 'discount_value', 10, 'lines', jsonb_build_array(
     jsonb_build_object('name', 'Caméra', 'qty', 3, 'price', 333.33))))));
SELECT pg_temp.ok('remise % : arrondi à chaque étape', (SELECT total_ht = 999.99 AND discount = 100.00 AND ht_net = 899.99 AND tva = 171.00 AND ttc = 1070.99
  FROM dv.quote_options o JOIN dv.quote_versions v ON v.id = o.version_id WHERE v.quote_id = pg_temp.id('q1')));
SELECT pg_temp.fails('remise fixe > HT refusée', $$SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('q1'), 'client_id', pg_temp.id('c1'),
  'options', jsonb_build_array(jsonb_build_object('discount_type', 'amount', 'discount_value', 5000, 'lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 100))))))$$, 'DV422');
SELECT pg_temp.fails('remise > 100 % refusée', $$SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('q1'), 'client_id', pg_temp.id('c1'),
  'options', jsonb_build_array(jsonb_build_object('discount_type', 'pct', 'discount_value', 120, 'lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 100))))))$$, 'DV422');
SELECT pg_temp.fails('quantité 0 refusée', $$SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('q1'), 'client_id', pg_temp.id('c1'),
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 0, 'price', 100))))))$$, 'DV422');
SELECT pg_temp.fails('prix texte refusé', $$SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('q1'), 'client_id', pg_temp.id('c1'),
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 'abc'))))))$$, 'DV422');
SELECT pg_temp.fails('sans client refusé', $$SELECT api.quote_save('{"options":[{"lines":[]}]}')$$, 'DV422');

-- deux options A / B, remise fixe sur B, TVA désactivée
SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('q1'), 'client_id', pg_temp.id('c1'), 'objet', 'Vidéosurveillance', 'tva_enabled', false,
  'options', jsonb_build_array(
    jsonb_build_object('title', 'Caméras 4 MP', 'lines', jsonb_build_array(jsonb_build_object('name', 'Caméra 4 MP', 'qty', 4, 'price', 8500))),
    jsonb_build_object('title', 'Caméras PTZ', 'discount_type', 'amount', 'discount_value', 4000, 'lines', jsonb_build_array(jsonb_build_object('name', 'PTZ', 'qty', 2, 'price', 42000))))));
SELECT pg_temp.ok('2 options, chacune ses totaux, TVA désactivée',
  (SELECT array_agg(ttc ORDER BY pos) FROM dv.quote_options o JOIN dv.quote_versions v ON v.id = o.version_id WHERE v.quote_id = pg_temp.id('q1')) = ARRAY[34000.00, 80000.00]);
SELECT pg_temp.ok('modification d''un brouillon : toujours version 1', (SELECT count(*) FROM dv.quote_versions WHERE quote_id = pg_temp.id('q1')) = 1);
SELECT pg_temp.ok('montant en lettres par option', (api.quote_get(jsonb_build_object('id', pg_temp.id('q1'))) #>> '{version,options,1,words}') = 'Quatre-vingt mille dinars algériens');

-- ------------------------------------------------------------------ verrou
SELECT pg_temp.as_user('admin');
SELECT pg_temp.ok('verrou : autre utilisateur informé', api.quote_lock(jsonb_build_object('id', pg_temp.id('q1'))) ->> 'locked_by' = 'Employé Un');
SELECT pg_temp.fails('verrou : enregistrement par un autre refusé', $$SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('q1'), 'client_id', pg_temp.id('c1'),
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1))))))$$, 'DV409');
SELECT pg_temp.as_user('emp');
SELECT api.quote_lock(jsonb_build_object('id', pg_temp.id('q1'), 'release', true));

-- ------------------------------------------------------------------ émission, numérotation, statuts
SELECT pg_temp.fails('accepter un brouillon refusé', $$SELECT api.quote_accept(jsonb_build_object('id', pg_temp.id('q1')))$$, 'DV409');
SELECT pg_temp.ok('émission : numéro D-AAAA-0001', api.quote_issue(jsonb_build_object('id', pg_temp.id('q1'))) ->> 'number' = 'D-' || extract(year FROM dv.today()) || '-0001');
SELECT pg_temp.ok('émission : statut envoyé', dv.eff_status(pg_temp.id('q1')) = 'sent');
SELECT pg_temp.ok('émission répétée : même numéro', api.quote_issue(jsonb_build_object('id', pg_temp.id('q1'))) ->> 'number' = 'D-' || extract(year FROM dv.today()) || '-0001');
SELECT pg_temp.fails('version émise figée (même en SQL direct)', $$UPDATE dv.quote_lines SET price = 1 WHERE option_id IN (SELECT o.id FROM dv.quote_options o JOIN dv.quote_versions v ON v.id = o.version_id WHERE v.quote_id = pg_temp.id('q1'))$$, 'DV409');
SELECT pg_temp.fails('2 options : le choix est obligatoire', $$SELECT api.quote_accept(jsonb_build_object('id', pg_temp.id('q1')))$$, 'DV422');
SELECT pg_temp.fails('option d''un autre devis refusée', $$SELECT api.quote_accept(jsonb_build_object('id', pg_temp.id('q1'), 'option_id', 999999))$$, 'DV422');
SELECT api.quote_accept(jsonb_build_object('id', pg_temp.id('q1'), 'option_id',
  (SELECT o.id FROM dv.quote_options o JOIN dv.quote_versions v ON v.id = o.version_id WHERE v.quote_id = pg_temp.id('q1') AND o.pos = 2)));
SELECT pg_temp.ok('accepté avec option B', dv.eff_status(pg_temp.id('q1')) = 'accepted');
SELECT pg_temp.ok('stats : accepté ce mois = 1, montant de l''option B', (SELECT (s ->> 'month_accepted')::int = 1 AND (s ->> 'month_accepted_ttc')::numeric = 80000 FROM (SELECT api.quotes_list('{}') -> 'stats' AS s) z));
SELECT pg_temp.fails('employé : annulation interdite', $$SELECT api.quote_cancel(jsonb_build_object('id', pg_temp.id('q1'), 'reason', 'test'))$$, 'DV403');
SELECT pg_temp.fails('devis numéroté : suppression interdite', $$SELECT api.quote_delete(jsonb_build_object('id', pg_temp.id('q1')))$$, 'DV409');

-- modification d'un devis accepté → V2 même numéro, V1 lecture seule, retour à « Envoyé » à l'émission
SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('q1'), 'client_id', pg_temp.id('c1'), 'objet', 'Vidéosurveillance (modifié)', 'tva_enabled', true,
  'options', jsonb_build_array(jsonb_build_object('title', 'Caméras 4 MP', 'lines', jsonb_build_array(jsonb_build_object('name', 'Caméra 4 MP', 'qty', 6, 'price', 8500))))));
SELECT pg_temp.ok('modification après envoi : version 2 créée', (SELECT max(n) FROM dv.quote_versions WHERE quote_id = pg_temp.id('q1')) = 2);
SELECT pg_temp.ok('V2 en préparation : statut accepté conservé jusqu''à émission', dv.eff_status(pg_temp.id('q1')) = 'accepted');
SELECT pg_temp.ok('V1 intacte', (SELECT count(*) FROM dv.quote_options o JOIN dv.quote_versions v ON v.id = o.version_id WHERE v.quote_id = pg_temp.id('q1') AND v.n = 1) = 2);
SELECT api.quote_issue(jsonb_build_object('id', pg_temp.id('q1')));
SELECT pg_temp.ok('V2 émise : même numéro, retour à envoyé, acceptation effacée',
  (SELECT number = 'D-' || extract(year FROM dv.today()) || '-0001' AND status = 'sent' AND accepted_option IS NULL FROM dv.quotes WHERE id = pg_temp.id('q1')));
SELECT pg_temp.ok('V2 : mention « remplace la version 1 »', (api.quote_get(jsonb_build_object('id', pg_temp.id('q1'))) #>> '{replaces,n}')::int = 1);
SELECT pg_temp.ok('lecture d''une ancienne version', (api.quote_get(jsonb_build_object('id', pg_temp.id('q1'), 'n', 1)) #>> '{version,objet}') = 'Vidéosurveillance');
SELECT pg_temp.ok('1 seule option : acceptée sans choisir', api.quote_accept(jsonb_build_object('id', pg_temp.id('q1'))) ->> 'status' = 'accepted');

-- nouvelle version abandonnée
SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('q1'), 'client_id', pg_temp.id('c1'),
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1))))));
SELECT pg_temp.ok('V3 abandonnée : retour à V2', (api.quote_discard_version(jsonb_build_object('id', pg_temp.id('q1'))) #>> '{version,n}')::int = 2);

-- refus, expiration, réouverture
SELECT pg_temp.as_user('admin');
SELECT pg_temp.ok('admin : retour à envoyé', api.quote_reopen(jsonb_build_object('id', pg_temp.id('q1'))) ->> 'status' = 'sent');
SELECT pg_temp.ok('refusé', api.quote_refuse(jsonb_build_object('id', pg_temp.id('q1'))) ->> 'status' = 'refused');
SELECT api.quote_reopen(jsonb_build_object('id', pg_temp.id('q1')));
ALTER TABLE dv.quote_options DISABLE TRIGGER frozen_guard;
UPDATE dv.quote_versions SET valid_until = dv.today() - 1 WHERE quote_id = pg_temp.id('q1') AND n = 2;
ALTER TABLE dv.quote_options ENABLE TRIGGER frozen_guard;
SELECT pg_temp.ok('expiré après la date de validité', dv.eff_status(pg_temp.id('q1')) = 'expired');
SELECT pg_temp.ok('filtre « Expirés »', jsonb_array_length(api.quotes_list('{"filter":"expired"}') -> 'items') = 1);
SELECT pg_temp.fails('expiré : acceptation refusée', $$SELECT api.quote_accept(jsonb_build_object('id', pg_temp.id('q1')))$$, 'DV409');

-- second devis : numérotation suivante, duplication, annulation
SELECT pg_temp.as_user('emp');
SELECT pg_temp.put('q2', (api.quote_duplicate(jsonb_build_object('id', pg_temp.id('q1'), 'client_id', pg_temp.id('c2'))) ->> 'id')::int);
SELECT pg_temp.ok('dupliquer : nouveau brouillon sans numéro, autre client', (SELECT number IS NULL AND client_id = pg_temp.id('c2') FROM dv.quotes WHERE id = pg_temp.id('q2')));
SELECT pg_temp.put('q3', (api.quote_save(jsonb_build_object('client_id', pg_temp.id('c2'),
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('product_id', pg_temp.pid('CAM-D4'), 'name', 'Caméra', 'qty', 1, 'price', 1000)))))) ->> 'id')::int);
SELECT pg_temp.ok('dupliquer avec prix du catalogue : 1000 → 8500', (api.quote_duplicate(jsonb_build_object('id', pg_temp.id('q3'), 'update_prices', true)) #>> '{version,options,0,lines,0,price}')::numeric = 8500);
SELECT pg_temp.ok('brouillon supprimable par son auteur', (api.quote_delete(jsonb_build_object('id', pg_temp.id('q3'))) ->> 'ok')::boolean);
SELECT pg_temp.ok('émission du 2e devis : D-AAAA-0002 (numéros jamais réutilisés)', api.quote_issue(jsonb_build_object('id', pg_temp.id('q2'))) ->> 'number' = 'D-' || extract(year FROM dv.today()) || '-0002');
SELECT pg_temp.put('q4', (api.quote_duplicate(jsonb_build_object('id', pg_temp.id('q2'), 'update_prices', true)) ->> 'id')::int);
SELECT pg_temp.as_user('admin');
SELECT pg_temp.fails('annulation sans motif refusée', $$SELECT api.quote_cancel(jsonb_build_object('id', pg_temp.id('q2'), 'reason', ''))$$, 'DV422');
SELECT pg_temp.ok('annulation par l''admin avec motif', api.quote_cancel(jsonb_build_object('id', pg_temp.id('q2'), 'reason', 'Client injoignable')) ->> 'status' = 'cancelled');
SELECT pg_temp.fails('devis annulé : modification refusée', $$SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('q2'), 'client_id', pg_temp.id('c2'),
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1))))))$$, 'DV409');
SELECT pg_temp.ok('annulé masqué de « Tous », visible dans « Annulés »', jsonb_array_length(api.quotes_list('{"filter":"cancelled"}') -> 'items') = 1
  AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(api.quotes_list('{}') -> 'items') x WHERE (x ->> 'id')::int = pg_temp.id('q2')));
SELECT pg_temp.fails('numéro de départ en arrière refusé', $$SELECT api.settings_set('{"number_start":1}')$$, 'DV422');
SELECT pg_temp.ok('numéro de départ vers l''avant', api.settings_set('{"number_start":50}') ->> 'next_number_preview' = 'D-' || extract(year FROM dv.today()) || '-0050');
SELECT pg_temp.ok('émission suivante : D-AAAA-0050', api.quote_issue(jsonb_build_object('id', pg_temp.id('q4'))) ->> 'number' = 'D-' || extract(year FROM dv.today()) || '-0050');

-- ================================================================== v1.1 : entreprises, types de documents, facture, suivi, permissions
CREATE FUNCTION pg_temp.co(p_id int) RETURNS void LANGUAGE sql AS $$ SELECT set_config('devis.cid', coalesce(p_id::text, ''), false) $$;
CREATE FUNCTION pg_temp.y() RETURNS text LANGUAGE sql AS $$ SELECT extract(year FROM dv.today())::text $$;
SELECT pg_temp.as_user('admin');
SELECT pg_temp.ok('entreprise n° 1 : reprise des réglages', (SELECT name FROM dv.companies WHERE id = 1) = 'SARL Test Sécurité' AND (SELECT info ->> 'rc' FROM dv.companies WHERE id = 1) = '23B0001');
SELECT pg_temp.ok('me : entreprise de travail par défaut = 1', (api.me('{}') ->> 'company_id')::int = 1);
SELECT pg_temp.put('co2', (api.company_save('{"name":"EURL Fibre Est","rc":"23B0999","nif":"0998877","address":"Cité 5 Juillet","forme":"EURL","capital":"100 000 DA"}') ->> 'id')::int);
SELECT pg_temp.ok('2e entreprise créée', pg_temp.id('co2') = 2);
SELECT api.company_save(jsonb_build_object('id', pg_temp.id('co2'), 'name', 'EURL Fibre Est', 'archived', true));
SELECT pg_temp.ok('archiver une entreprise garde ses informations', (SELECT archived AND info ->> 'rc' = '23B0999' AND info ->> 'forme' = 'EURL' FROM dv.companies WHERE id = pg_temp.id('co2')));
SELECT api.company_save(jsonb_build_object('id', pg_temp.id('co2'), 'name', 'EURL Fibre Est', 'archived', false));
SELECT pg_temp.co(pg_temp.id('co2'));
SELECT pg_temp.ok('réglages séparés : entreprise 2', api.settings_get('{}') -> 'company' ->> 'name' = 'EURL Fibre Est' AND (api.settings_get('{}') ->> 'company_id')::int = 2);
SELECT pg_temp.ok('clients partagés par défaut : client de l''entreprise 1 visible', jsonb_array_length(api.clients_list('{"q":"benali"}')) = 1);
SELECT api.settings_set('{"sharing":{"clients":false,"catalog":false}}');
SELECT pg_temp.ok('clients séparés : client de l''entreprise 1 masqué', jsonb_array_length(api.clients_list('{"q":"benali"}')) = 0);
SELECT pg_temp.ok('catalogue séparé : vide pour l''entreprise 2', jsonb_array_length(api.catalogue_get('{}') -> 'products') = 0);
SELECT pg_temp.fails('clients séparés : devis avec un client de l''autre entreprise refusé', $$SELECT api.quote_save(jsonb_build_object('client_id', pg_temp.id('c1'),
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1))))))$$, 'DV422');
SELECT pg_temp.put('c3', (api.client_save('{"name":"SPA Est Telecom","rc":"16B111","nif":"111222","nis":"333","art":"444","address":"Annaba"}') ->> 'id')::int);
SELECT pg_temp.ok('client : NIS et article enregistrés', (SELECT nis = '333' AND art = '444' AND company_id = 2 FROM dv.clients WHERE id = pg_temp.id('c3')));
SELECT pg_temp.co(1);
SELECT pg_temp.ok('client de l''entreprise 2 invisible depuis l''entreprise 1', jsonb_array_length(api.clients_list('{"q":"telecom"}')) = 0);
SELECT api.settings_set('{"sharing":{"clients":true,"catalog":true}}');
SELECT pg_temp.ok('partage rétabli : visible', jsonb_array_length(api.clients_list('{"q":"telecom"}')) = 1);

-- numérotation séparée par entreprise et par type
SELECT pg_temp.co(pg_temp.id('co2'));
SELECT pg_temp.put('d2', (api.quote_save(jsonb_build_object('client_id', pg_temp.id('c3'), 'show_legal', false,
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'Câble', 'qty', 10, 'price', 100))))))->> 'id')::int);
SELECT pg_temp.ok('devis : infos légales masquables (bon pour particulier)', (SELECT show_legal = false FROM dv.quote_versions WHERE quote_id = pg_temp.id('d2')));
SELECT pg_temp.ok('entreprise 2 : son propre compteur D-AAAA-0001', api.quote_issue(jsonb_build_object('id', pg_temp.id('d2'))) ->> 'number' = 'D-' || pg_temp.y() || '-0001');
SELECT pg_temp.put('p1', (api.quote_save(jsonb_build_object('client_id', pg_temp.id('c3'), 'doc_type', 'proforma', 'show_legal', false, 'objet', 'Fibre bâtiment A',
  'options', jsonb_build_array(
     jsonb_build_object('title', 'Standard', 'lines', jsonb_build_array(jsonb_build_object('name', 'Fibre', 'qty', 1000, 'price', 100))),
     jsonb_build_object('title', 'Premium', 'lines', jsonb_build_array(jsonb_build_object('name', 'Fibre armée', 'qty', 1000, 'price', 150)))))) ->> 'id')::int);
SELECT pg_temp.ok('proforma : infos légales masquables', (SELECT show_legal = false FROM dv.quote_versions WHERE quote_id = pg_temp.id('p1')));
SELECT pg_temp.put('px1', (api.quote_save(jsonb_build_object('client_id', pg_temp.id('c3'), 'doc_type', 'proforma',
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1)))))) ->> 'id')::int);
SELECT pg_temp.ok('proforma : infos légales affichées par défaut (réglage de l''entreprise)', (SELECT show_legal FROM dv.quote_versions WHERE quote_id = pg_temp.id('px1')));
SELECT api.settings_set('{"proforma_show_legal":false}');
SELECT pg_temp.put('px2', (api.quote_save(jsonb_build_object('client_id', pg_temp.id('c3'), 'doc_type', 'proforma',
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1)))))) ->> 'id')::int);
SELECT pg_temp.ok('proforma : réglage « masquer par défaut » respecté', (SELECT show_legal = false FROM dv.quote_versions WHERE quote_id = pg_temp.id('px2')));
SELECT api.settings_set('{"proforma_show_legal":true}');
SELECT api.quote_delete(jsonb_build_object('id', id)) FROM dv.quotes WHERE doc_type = 'proforma' AND id <> pg_temp.id('p1');
SELECT pg_temp.ok('proforma : numérotation PF-AAAA-0001', api.quote_issue(jsonb_build_object('id', pg_temp.id('p1'))) ->> 'number' = 'PF-' || pg_temp.y() || '-0001');
SELECT pg_temp.ok('liste : filtrée par entreprise et par type', jsonb_array_length(api.quotes_list('{"type":"proforma"}') -> 'items') = 1
  AND jsonb_array_length(api.quotes_list('{}') -> 'items') = 2);

-- transformer en facture
SELECT pg_temp.fails('transformer : option obligatoire si plusieurs', $$SELECT api.quote_convert(jsonb_build_object('id', pg_temp.id('p1')))$$, 'DV422');
SELECT pg_temp.put('f1', (api.quote_convert(jsonb_build_object('id', pg_temp.id('p1'), 'payment_method', 'especes', 'payment_days', 15,
  'option_id', (SELECT o.id FROM dv.quote_options o JOIN dv.quote_versions v ON v.id = o.version_id WHERE v.quote_id = pg_temp.id('p1') AND o.pos = 2))) ->> 'id')::int);
SELECT pg_temp.ok('facture créée : F-AAAA-0001 (numérotation séparée)', (SELECT number = 'F-' || pg_temp.y() || '-0001' AND doc_type = 'facture' AND source_id = pg_temp.id('p1') AND status = 'sent' FROM dv.quotes WHERE id = pg_temp.id('f1')));
SELECT pg_temp.ok('facture : mêmes lignes et même TTC que l''option retenue', (SELECT o.ttc = 178500 AND o.total_ht = 150000 FROM dv.quote_options o JOIN dv.quote_versions v ON v.id = o.version_id WHERE v.quote_id = pg_temp.id('f1')));
SELECT pg_temp.ok('facture en espèces : droit de timbre 2 DA / 100 DA au-delà de 100 000 DA', (SELECT o.timbre = 3570 AND o.net = 182070 FROM dv.quote_options o JOIN dv.quote_versions v ON v.id = o.version_id WHERE v.quote_id = pg_temp.id('f1')));
SELECT pg_temp.ok('facture : infos légales forcées et copie de l''entreprise', (SELECT show_legal AND company ->> 'nif' = '0998877' AND due_date = dv.today() + 15 FROM dv.quote_versions WHERE quote_id = pg_temp.id('f1')));
SELECT pg_temp.ok('original : accepté, lié à la facture', (SELECT status = 'accepted' AND converted_to = pg_temp.id('f1') FROM dv.quotes WHERE id = pg_temp.id('p1')));
SELECT pg_temp.fails('original transformé : lecture seule', $$SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('p1'), 'client_id', pg_temp.id('c3'),
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1))))))$$, 'DV409');
SELECT pg_temp.fails('transformer deux fois refusé', $$SELECT api.quote_convert(jsonb_build_object('id', pg_temp.id('p1')))$$, 'DV409');
SELECT pg_temp.fails('facture émise : modification refusée', $$SELECT api.quote_save(jsonb_build_object('id', pg_temp.id('f1'), 'client_id', pg_temp.id('c3'),
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1))))))$$, 'DV409');
SELECT pg_temp.fails('facture : une seule option', $$SELECT api.quote_save(jsonb_build_object('client_id', pg_temp.id('c3'), 'doc_type', 'facture',
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1))), jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'Y', 'qty', 1, 'price', 1))))))$$, 'DV422');
SELECT pg_temp.ok('timbre : barème (≤ 300 : 0 ; 5 000 : 1 DA ; 50 000 : 750 DA)', dv.timbre(250, dv.default_prefs() -> 'timbre') = 0
  AND dv.timbre(5000, dv.default_prefs() -> 'timbre') = 1 AND dv.timbre(50000, dv.default_prefs() -> 'timbre') = 750);

-- suivi et paiements
SELECT pg_temp.ok('suivi : non payée', dv.pay_state(pg_temp.id('f1')) ->> 'state' = 'unpaid' AND (dv.pay_state(pg_temp.id('f1')) ->> 'remaining')::numeric = 182070);
SELECT pg_temp.ok('paiement partiel', api.payment_add(jsonb_build_object('quote_id', pg_temp.id('f1'), 'amount', 100000, 'method', 'especes')) #>> '{pay,state}' = 'partial');
SELECT pg_temp.fails('paiement > reste refusé', $$SELECT api.payment_add(jsonb_build_object('quote_id', pg_temp.id('f1'), 'amount', 90000))$$, 'DV422');
SELECT pg_temp.fails('paiement daté dans le futur refusé', $$SELECT api.payment_add(jsonb_build_object('quote_id', pg_temp.id('f1'), 'amount', 10, 'paid_on', (dv.today() + 3)::text))$$, 'DV422');
SELECT pg_temp.fails('paiement sur un devis refusé', $$SELECT api.payment_add(jsonb_build_object('quote_id', pg_temp.id('p1'), 'amount', 10))$$, 'DV409');
UPDATE dv.quote_versions SET due_date = dv.today() - 5 WHERE quote_id = pg_temp.id('f1');
SELECT pg_temp.ok('en retard : échéance passée et reste > 0', dv.pay_state(pg_temp.id('f1')) ->> 'state' = 'overdue' AND (dv.pay_state(pg_temp.id('f1')) ->> 'days_late')::int = 5);
SELECT pg_temp.ok('suivi : alerte retard et reste à encaisser', (SELECT (s ->> 'overdue_count')::int = 1 AND (s ->> 'remaining')::numeric = 82070 AND (s ->> 'month_collected')::numeric = 100000
  FROM (SELECT api.suivi_list('{}') -> 'stats' AS s) z));
SELECT pg_temp.ok('solde : payée', api.payment_add(jsonb_build_object('quote_id', pg_temp.id('f1'), 'amount', 82070, 'method', 'cheque', 'reference', 'CH 12345')) #>> '{pay,state}' = 'paid');
SELECT pg_temp.fails('annuler une facture avec paiements refusé', $$SELECT api.quote_cancel(jsonb_build_object('id', pg_temp.id('f1'), 'reason', 'Erreur'))$$, 'DV409');
SELECT pg_temp.fails('annuler un paiement sans motif refusé', $$SELECT api.payment_cancel(jsonb_build_object('id', (SELECT min(id) FROM dv.payments)))$$, 'DV422');
SELECT api.payment_cancel(jsonb_build_object('id', id, 'reason', 'Erreur de saisie')) FROM dv.payments WHERE quote_id = pg_temp.id('f1');
SELECT pg_temp.ok('paiements annulés (conservés) : non payée', dv.pay_state(pg_temp.id('f1')) ->> 'state' = 'overdue' AND (SELECT count(*) FROM dv.payments WHERE quote_id = pg_temp.id('f1')) = 2);
SELECT pg_temp.ok('facture annulée avec motif', (api.quote_cancel(jsonb_build_object('id', pg_temp.id('f1'), 'reason', 'Erreur de mode de paiement')) ->> 'status') = 'cancelled');
SELECT pg_temp.ok('facture annulée : l''original redevient transformable', (SELECT converted_to IS NULL FROM dv.quotes WHERE id = pg_temp.id('p1')));
SELECT pg_temp.put('f2', (api.quote_convert(jsonb_build_object('id', pg_temp.id('p1'), 'payment_method', 'virement')) ->> 'id')::int);
SELECT pg_temp.ok('nouvelle facture : F-AAAA-0002 (numéro jamais réutilisé), option retenue reprise, virement sans timbre',
  (SELECT number = 'F-' || pg_temp.y() || '-0002' FROM dv.quotes WHERE id = pg_temp.id('f2'))
  AND (SELECT o.timbre = 0 AND o.net = 178500 FROM dv.quote_versions v JOIN dv.quote_options o ON o.version_id = v.id WHERE v.quote_id = pg_temp.id('f2')));

-- entreprise incomplète : facture refusée
SELECT pg_temp.co(1);
SELECT pg_temp.put('f9', (api.quote_save(jsonb_build_object('client_id', pg_temp.id('c1'), 'doc_type', 'facture',
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1000)))))) ->> 'id')::int);
SELECT pg_temp.fails('facture : adresse de l''entreprise obligatoire avant émission', $$SELECT api.quote_issue(jsonb_build_object('id', pg_temp.id('f9')))$$, 'DV422');
SELECT api.settings_set('{"company":{"name":"SARL Test Sécurité","rc":"23B0001","nif":"0012345","address":"12 rue Didouche"}}');
SELECT pg_temp.ok('facture directe : F-AAAA-0001 pour l''entreprise 1, mode de paiement par défaut', (api.quote_issue(jsonb_build_object('id', pg_temp.id('f9'))) ->> 'number') = 'F-' || pg_temp.y() || '-0001'
  AND (SELECT payment_method = 'virement' FROM dv.quote_versions WHERE quote_id = pg_temp.id('f9')));

-- régime IFU, préfixes, mise en page
SELECT api.settings_set('{"tva_regime":"ifu","prefix":{"devis":"DV","proforma":"PRO","facture":"FA"}}');
SELECT pg_temp.ok('IFU : TVA non appliquée même si demandée', (api.quote_save(jsonb_build_object('client_id', pg_temp.id('c1'), 'tva_enabled', true,
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1000)))))) #>> '{version,options,0,ttc}')::numeric = 1000);
SELECT pg_temp.ok('préfixe personnalisé', api.settings_get('{}') #>> '{next_numbers,proforma}' = 'PRO-' || pg_temp.y() || '-0001');
SELECT api.settings_set('{"tva_regime":"tva"}');
SELECT pg_temp.fails('préfixe invalide refusé', $$SELECT api.settings_set('{"prefix":{"devis":"d-1","proforma":"P","facture":"F"}}')$$, 'DV422');
SELECT pg_temp.fails('mise en page : colonne inconnue refusée', $$SELECT api.layout_set('{"doc_type":"devis","layout":{"blocks":[],"columns":[{"id":"hack"}]}}')$$, 'DV422');
SELECT pg_temp.fails('mise en page : Désignation obligatoire', $$SELECT api.layout_set('{"doc_type":"devis","layout":{"blocks":[],"columns":[{"id":"qty"}]}}')$$, 'DV422');
SELECT pg_temp.ok('mise en page enregistrée (colonnes déplacées, largeur, colonne ajoutée)', api.layout_set(jsonb_build_object('doc_type', 'devis', 'layout', jsonb_build_object('title', 'BON',
  'blocks', jsonb_build_array(jsonb_build_object('id', 'header'), jsonb_build_object('id', 'lines'), jsonb_build_object('id', 'text1', 'title', 'Garantie', 'text', '1 an')),
  'columns', jsonb_build_array(jsonb_build_object('id', 'designation'), jsonb_build_object('id', 'x1', 'label', 'Garantie', 'width', 22), jsonb_build_object('id', 'total', 'width', 35)),
  'fields', jsonb_build_object('logo', false)))) #>> '{layout,columns,1,label}' = 'Garantie');
SELECT pg_temp.ok('mise en page par entreprise : l''entreprise 2 garde la sienne', (SELECT count(*) FROM dv.doc_layouts WHERE company_id = 2) = 0);
SELECT pg_temp.ok('mise en page : retour au modèle par défaut', NOT (api.layout_set('{"doc_type":"devis","reset":true}') ->> 'custom')::boolean);
SELECT pg_temp.ok('colonne ajoutée : valeur enregistrée sur la ligne', (api.quote_save(jsonb_build_object('client_id', pg_temp.id('c1'),
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'Caméra', 'ref', 'CAM-D4', 'qty', 1, 'price', 10, 'extra', jsonb_build_object('x1', '2 ans', 'zz', 'ignoré')))))))
  #> '{version,options,0,lines,0}') @> '{"ref":"CAM-D4","extra":{"x1":"2 ans"}}');

-- permissions détaillées et accès aux entreprises
SELECT api.user_save('{"username":"tech","full_name":"Technicien Deux","password":"Technic2026","perms":{"clients.edit":true}}');
SELECT api.user_save(jsonb_build_object('username', 'compta2', 'full_name', 'Comptable Deux', 'password', 'Compta2026', 'companies', jsonb_build_array(pg_temp.id('co2')),
  'perms', '{"facture.edit":true,"pay.record":true,"see.amounts":true,"see.suivi":true,"users.edit":true,"doc.convert":true}'::jsonb));
SELECT pg_temp.as_user('tech'); SELECT pg_temp.co(NULL);
SELECT pg_temp.ok('sans « voir les montants » : montants masqués dans la liste', (SELECT bool_and(x -> 'ttc' = 'null'::jsonb) FROM jsonb_array_elements(api.quotes_list('{}') -> 'items') x)
  AND api.quotes_list('{}') #> '{stats,month_accepted_ttc}' = 'null'::jsonb);
SELECT pg_temp.ok('sans « voir les montants » : document sans prix', NOT (api.quote_get(jsonb_build_object('id', pg_temp.id('q1'))) #> '{version,options,0}' ? 'ttc')
  AND NOT (api.quote_get(jsonb_build_object('id', pg_temp.id('q1'))) #> '{version,options,0,lines,0}' ? 'price'));
SELECT pg_temp.ok('sans « voir les montants » : catalogue sans prix', (SELECT bool_and(x -> 'price' = 'null'::jsonb) FROM jsonb_array_elements(api.catalogue_get('{}') -> 'products') x));
SELECT pg_temp.fails('technicien : création de devis refusée', $$SELECT api.quote_save(jsonb_build_object('client_id', pg_temp.id('c1'),
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1))))))$$, 'DV403');
SELECT pg_temp.fails('technicien : suivi refusé', $$SELECT api.suivi_list('{}')$$, 'DV403');
SELECT pg_temp.ok('technicien : clients autorisés', api.client_save('{"name":"Client du technicien"}') ? 'id');
SELECT pg_temp.as_user('emp');
SELECT pg_temp.fails('employé sans « factures » : création refusée', $$SELECT api.quote_save(jsonb_build_object('client_id', pg_temp.id('c1'), 'doc_type', 'facture',
  'options', jsonb_build_array(jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('name', 'X', 'qty', 1, 'price', 1))))))$$, 'DV403');
SELECT pg_temp.fails('employé sans « transformer » : refusé', $$SELECT api.quote_convert(jsonb_build_object('id', pg_temp.id('q1')))$$, 'DV403');
SELECT pg_temp.as_user('compta2'); SELECT pg_temp.co(NULL);
SELECT pg_temp.ok('accès limité : entreprise 2 seulement', (api.me('{}') ->> 'company_id')::int = pg_temp.id('co2') AND jsonb_array_length(api.me('{}') -> 'companies') = 1);
SELECT pg_temp.co(1);
SELECT pg_temp.fails('accès limité : entreprise 1 refusée', $$SELECT api.quotes_list('{}')$$, 'DV403');
SELECT pg_temp.co(pg_temp.id('co2'));
SELECT pg_temp.fails('accès limité : document de l''entreprise 1 introuvable', $$SELECT api.quote_get(jsonb_build_object('id', pg_temp.id('q1')))$$, 'DV404');
SELECT pg_temp.ok('comptable : suivi de l''entreprise 2', jsonb_array_length(api.suivi_list('{"filter":"all"}') -> 'items') = 1);
SELECT pg_temp.fails('gestion des utilisateurs : nommer un administrateur refusé', $$SELECT api.user_save('{"username":"usr2","full_name":"X Deux","password":"Abcdef123","role":"admin"}')$$, 'DV403');
SELECT pg_temp.fails('gestion des utilisateurs : donner un droit qu''on n''a pas refusé', $$SELECT api.user_save('{"username":"usr3","full_name":"X Trois","password":"Abcdef123","perms":{"settings.edit":true}}')$$, 'DV403');
SELECT pg_temp.put('usr4', (api.user_save('{"username":"usr4","full_name":"X Quatre","password":"Abcdef123","perms":{"see.amounts":true}}') ->> 'id')::int);
SELECT pg_temp.ok('gestion des utilisateurs : nouvel utilisateur limité au même périmètre', (SELECT companies = ARRAY[pg_temp.id('co2')] FROM dv.users WHERE id = pg_temp.id('usr4')));
SELECT pg_temp.as_user('admin'); SELECT pg_temp.co(NULL);

-- ------------------------------------------------------------------ journal et droits SQL
SELECT pg_temp.ok('journal alimenté', jsonb_array_length(api.audit_list('{}')) > 20);
SELECT pg_temp.fails('journal immuable', $$DELETE FROM dv.audit_log$$, 'DV409');
SET ROLE devis_app;
SELECT pg_temp.fails('rôle serveur : lecture directe des tables interdite', $$SELECT count(*) FROM dv.quotes$$, '42501');
SELECT pg_temp.ok('rôle serveur : fonctions api autorisées', api.me('{}') ? 'role');
RESET ROLE;

SELECT n, CASE WHEN ok THEN 'OK ' ELSE 'ÉCHEC' END AS r, name, CASE WHEN NOT ok THEN info END AS info FROM t_res ORDER BY n;
SELECT (SELECT count(*) FILTER (WHERE ok) FROM t_res) || ' / ' || (SELECT count(*) FROM t_res) || ' tests réussis' AS resultat;
