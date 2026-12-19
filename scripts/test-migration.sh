#!/usr/bin/env bash
# Mise à jour d'une base v1.0 réelle vers la version actuelle : aucune donnée perdue, tout rattaché à l'entreprise n° 1.
# Variables PG* standard (superutilisateur). Les scripts v1.0 sont lus depuis git (étiquette/commit MIG_FROM, par défaut f7b2559).
set -euo pipefail
cd "$(dirname "$0")/.."
DB=devis_mig_test; FROM=${MIG_FROM:-f7b2559}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
for f in 01_schema 02_logic 03_api 04_seed; do git show "$FROM:database/$f.sql" > "$T/$f.sql"; done
psql -q -d postgres -c "DROP DATABASE IF EXISTS $DB" -c "CREATE DATABASE $DB"
for f in "$T"/0*.sql; do PGOPTIONS='-c client_min_messages=warning' psql -q -v ON_ERROR_STOP=1 -d $DB -f "$f" >/dev/null; done
# données v1.0 : réglages, logo, employé, client, devis émis (V1) + nouvelle version, brouillon, compteur
psql -q -v ON_ERROR_STOP=1 -d $DB >/dev/null <<'SQL'
SELECT set_config('devis.uid', '1', false), set_config('devis.tv', '1', false);
UPDATE dv.users SET must_change_pw = false;
SELECT api.settings_set('{"company":{"name":"SARL Ancienne","rc":"RC-OLD","nif":"NIF-OLD","address":"Annaba"},"tva_rate":19,"validity_days":45,"conditions":"Mes conditions"}');
SELECT api.logo_set(jsonb_build_object('data', encode('\x89504e470d0a1a0a0000000d49484452'::bytea, 'base64')));
SELECT api.user_save('{"username":"emp","full_name":"Employé Ancien","role":"employee","password":"Employe2026"}');
SELECT api.client_save('{"name":"Client Ancien","phone":"0555000000"}');
SELECT api.quote_save(jsonb_build_object('client_id', (SELECT id FROM dv.clients LIMIT 1), 'objet', 'Ancien devis',
  'options', '[{"lines":[{"name":"Caméra","qty":4,"price":8500},{"name":"Pose","qty":1,"price":5000}]}]'::jsonb));
SELECT api.quote_issue('{"id":1}');
SELECT api.quote_save(jsonb_build_object('id', 1, 'client_id', (SELECT id FROM dv.clients LIMIT 1), 'objet', 'Ancien devis V2',
  'options', '[{"lines":[{"name":"Caméra","qty":5,"price":8500}]}]'::jsonb));
SELECT api.quote_lock('{"id":1,"release":true}');
SELECT api.quote_save(jsonb_build_object('client_id', (SELECT id FROM dv.clients LIMIT 1), 'options', '[{"lines":[{"name":"X","qty":1,"price":10}]}]'::jsonb));
SQL
before=$(psql -X -At -d $DB -c "SELECT (SELECT count(*) FROM dv.quotes)||'|'||(SELECT count(*) FROM dv.quote_versions)||'|'||(SELECT count(*) FROM dv.quote_lines)||'|'||(SELECT sum(ttc) FROM dv.quote_options)||'|'||(SELECT count(*) FROM dv.clients)||'|'||(SELECT count(*) FROM dv.products)||'|'||(SELECT count(*) FROM dv.audit_log)")
# mise à jour (deux fois : scripts rejouables)
for i in 1 2; do for f in database/0*.sql; do PGOPTIONS='-c client_min_messages=warning' psql -q -v ON_ERROR_STOP=1 -d $DB -f "$f" >/dev/null; done; done
after=$(psql -X -At -d $DB -c "SELECT (SELECT count(*) FROM dv.quotes)||'|'||(SELECT count(*) FROM dv.quote_versions)||'|'||(SELECT count(*) FROM dv.quote_lines)||'|'||(SELECT sum(ttc) FROM dv.quote_options)||'|'||(SELECT count(*) FROM dv.clients)||'|'||(SELECT count(*) FROM dv.products)||'|'||(SELECT count(*) FROM dv.audit_log)")
ok=0; bad=0
chk() { if [ "$2" = t ]; then ok=$((ok+1)); echo "OK    $1"; else bad=$((bad+1)); echo "ÉCHEC $1 ($2)"; fi; }
q() { psql -X -At -d $DB -c "$1"; }
chk "aucune donnée perdue ($before)" "$([ "$before" = "$after" ] && echo t || echo "$after")"
chk "entreprise n° 1 = anciens réglages" "$(q "SELECT name = 'SARL Ancienne' AND info ->> 'rc' = 'RC-OLD' AND (prefs ->> 'validity_days')::int = 45 AND prefs ->> 'conditions' = 'Mes conditions' FROM dv.companies WHERE id = 1")"
chk "une seule entreprise" "$(q "SELECT count(*) = 1 FROM dv.companies")"
chk "logo repris" "$(q "SELECT EXISTS (SELECT 1 FROM dv.company_logos WHERE company_id = 1)")"
chk "devis, clients, catalogue rattachés à l'entreprise 1" "$(q "SELECT NOT EXISTS (SELECT 1 FROM dv.quotes WHERE company_id <> 1 OR doc_type <> 'devis') AND NOT EXISTS (SELECT 1 FROM dv.clients WHERE company_id <> 1) AND NOT EXISTS (SELECT 1 FROM dv.products WHERE company_id <> 1)")"
chk "net à payer = TTC pour les anciens devis" "$(q "SELECT bool_and(net = ttc AND timbre = 0) FROM dv.quote_options")"
chk "compteur repris : prochain numéro D-AAAA-0002" "$(q "SELECT dv.next_number_preview(1, 'devis') = 'D-' || extract(year FROM dv.today()) || '-0002'")"
chk "employé : mêmes droits qu'avant" "$(q "SELECT perms = '{\"devis.edit\":true,\"proforma.edit\":true,\"clients.edit\":true,\"see.amounts\":true}'::jsonb FROM dv.users WHERE username = 'emp'")"
chk "version émise toujours figée" "$(q "DO \$\$ BEGIN UPDATE dv.quote_lines SET price = 1 WHERE option_id IN (SELECT o.id FROM dv.quote_options o JOIN dv.quote_versions v ON v.id = o.version_id WHERE v.issued_at IS NOT NULL); RAISE EXCEPTION 'non figée'; EXCEPTION WHEN SQLSTATE 'DV409' THEN NULL; END \$\$; SELECT true" | tail -1)"
chk "lecture par l'API après mise à jour" "$(q "SELECT set_config('devis.uid', '1', false), set_config('devis.tv', (SELECT token_version FROM dv.users WHERE id = 1)::text, false); SELECT (api.quote_get('{\"id\":1}') #>> '{version,n}') = '2' AND (api.quote_get('{\"id\":1,\"n\":1}') #>> '{version,options,0,ttc}')::numeric = 46410" | tail -1)"
psql -q -d postgres -c "DROP DATABASE $DB"
echo "$ok / $((ok+bad)) contrôles de migration réussis"
[ $bad = 0 ]
