#!/usr/bin/env bash
# Essai du serveur sur une base neuve : connexion, devis complet, PDF (polices intégrées), sauvegarde chiffrée, restauration.
# Variables PG* standard (superutilisateur). CHROME_PATH : navigateur pour le PDF (Edge sous Windows, Chromium sous Linux).
set -euo pipefail
cd "$(dirname "$0")/.."
DB=devis_api_test
PGP=${PGPORT:-5432}; PGH=${PGHOST:-localhost}; [[ "$PGH" == /* ]] && PGH=127.0.0.1
psql -q -d postgres -c "DROP DATABASE IF EXISTS $DB" -c "CREATE DATABASE $DB"
for f in database/0*.sql; do PGOPTIONS='-c client_min_messages=warning' psql -q -v ON_ERROR_STOP=1 -d $DB -f "$f" >/dev/null; done
psql -q -d $DB -c "ALTER ROLE devis_app PASSWORD 'app'; ALTER ROLE devis_backup PASSWORD 'bkp'"
(cd server && npm ci --no-audit --no-fund >/dev/null && npx tsc -p tsconfig.json)
D=$(mktemp -d)
export DATA_DIR=$D DEVIS_NO_JOBS=1 PORT=4790 HOST=127.0.0.1 JWT_SECRET=$(openssl rand -hex 32)
export DATABASE_URL=postgresql://devis_app:app@$PGH:$PGP/$DB BACKUP_DATABASE_URL=postgresql://devis_backup:bkp@$PGH:$PGP/$DB
export SUPER_DATABASE_URL=postgresql://${PGUSER:-postgres}:${PGPASSWORD:-postgres}@$PGH:$PGP/$DB
node server/dist/server.js > "$D/api.log" 2>&1 & PID=$!
trap 'kill $PID 2>/dev/null || true' EXIT
B=http://127.0.0.1:4790
for i in $(seq 1 30); do curl -sf $B/api/health >/dev/null && break; sleep 1; done
j() { node -e "let s='';process.stdin.on('data',d=>s+=d).on('end',()=>{const o=JSON.parse(s);console.log(o$1)})"; }
die() { echo "ÉCHEC : $1"; tail -30 "$D/api.log"; exit 1; }
T=$(curl -sf -XPOST $B/api/login -H 'content-type: application/json' -d '{"username":"admin","password":"Admin@2026"}' | j .token)
T=$(curl -sf -XPOST $B/api/change-password -H "authorization: Bearer $T" -H 'content-type: application/json' -d '{"old":"Admin@2026","new":"ApiTest2026"}' | j .token)
H=(-H "authorization: Bearer $T" -H 'content-type: application/json')
code=$(curl -s -o /dev/null -w '%{http_code}' -XPOST $B/api/rpc/users_list -H 'content-type: application/json' -d '{}'); [ "$code" = 401 ] || die "appel sans jeton accepté"
code=$(curl -s -o /dev/null -w '%{http_code}' -XPOST $B/api/rpc/login "${H[@]}" -d '{}'); [ "$code" = 404 ] || die "fonction interne exposée"
curl -sf -XPOST $B/api/rpc/settings_set "${H[@]}" -d '{"company":{"name":"Entreprise Essai","rc":"RC1","nif":"NIF1"}}' >/dev/null
C=$(curl -sf -XPOST $B/api/rpc/client_save "${H[@]}" -d '{"name":"Client Essai · زبون","phone":"0555123456"}' | j .id)
Q=$(curl -sf -XPOST $B/api/rpc/quote_save "${H[@]}" -d "{\"client_id\":$C,\"objet\":\"Essai\",\"options\":[{\"lines\":[{\"name\":\"Caméra\",\"qty\":4,\"price\":8500},{\"name\":\"تركيب\",\"qty\":1,\"price\":5000}]}]}" | j .id)
TTC=$(curl -sf -XPOST $B/api/rpc/quote_get "${H[@]}" -d "{\"id\":$Q}" | j .version.options[0].ttc)
[ "$TTC" = 46410 ] || die "TTC = $TTC (attendu 46410)"
curl -sf "$B/api/quotes/$Q/html" -H "authorization: Bearer $T" | grep -q 'BROUILLON' || die "aperçu du brouillon"
curl -sf -XPOST "$B/api/quotes/$Q/pdf" -H "authorization: Bearer $T" -D "$D/h" -o "$D/q.pdf" || die "PDF"
head -c 5 "$D/q.pdf" | grep -q '%PDF-' || die "PDF invalide"
grep -qi 'filename="Devis-D-[0-9]*-0001-Client-Essai.pdf"' "$D/h" || die "nom du PDF : $(grep -i disposition "$D/h")"
if command -v pdffonts >/dev/null; then
  pdffonts "$D/q.pdf" | grep -q 'Inter' || die "police latine non intégrée"
  pdffonts "$D/q.pdf" | grep -q 'NotoSansArabic' || die "police arabe non intégrée"
  ! pdffonts "$D/q.pdf" | awk 'NR>2 && $(NF-4)=="no"' | grep -q . || die "police non intégrée"
fi
ST=$(curl -sf -XPOST $B/api/rpc/quote_get "${H[@]}" -d "{\"id\":$Q}" | j .status); [ "$ST" = sent ] || die "statut après PDF : $ST"
printf '\x89PNG\r\n\x1a\n0000IHDR' > "$D/logo.png"; printf 'GIF89a' > "$D/x.png"
curl -sf -XPUT $B/api/logo -H "authorization: Bearer $T" -H 'content-type: application/octet-stream' --data-binary @"$D/logo.png" >/dev/null || die "logo PNG refusé"
code=$(curl -s -o /dev/null -w '%{http_code}' -XPUT $B/api/logo -H "authorization: Bearer $T" -H 'content-type: application/octet-stream' --data-binary @"$D/x.png"); [ "$code" = 422 ] || die "faux PNG accepté"
# --- v1.1 : 2e entreprise (en-tête X-Company), proforma -> facture, paiement, mise en page
CO2=$(curl -sf -XPOST $B/api/rpc/company_save "${H[@]}" -d '{"name":"EURL Deux","rc":"RC2","nif":"NIF2","address":"Annaba"}' | j .id)
H2=("${H[@]}" -H "x-company: $CO2")
NM=$(curl -sf -XPOST $B/api/rpc/settings_get "${H2[@]}" -d '{}' | j .company.name); [ "$NM" = "EURL Deux" ] || die "X-Company : $NM"
curl -sf -XPOST $B/api/rpc/settings_set "${H2[@]}" -d '{"company":{"name":"EURL Deux","rc":"RC2","nif":"NIF2","address":"Annaba"}}' >/dev/null
P=$(curl -sf -XPOST $B/api/rpc/quote_save "${H2[@]}" -d "{\"doc_type\":\"proforma\",\"client_id\":$C,\"objet\":\"Fibre\",\"options\":[{\"lines\":[{\"name\":\"Fibre\",\"qty\":2,\"price\":1000}]}]}" | j .id)
curl -sf -XPOST "$B/api/quotes/$P/pdf" "${H2[@]}" -D "$D/h2" -o "$D/p.pdf" || die "PDF proforma"
grep -qi 'filename="Proforma-PF-[0-9]*-0001' "$D/h2" || die "nom proforma : $(grep -i disposition "$D/h2")"
curl -sf -XPOST $B/api/rpc/user_save "${H[@]}" -d '{"username":"emp1","full_name":"Employé Un","password":"Emp1Pass2026","companies":[1],"perms":{"devis.edit":true,"see.amounts":true}}' >/dev/null || die "création employé"
TE=$(curl -sf -XPOST $B/api/login -H 'content-type: application/json' -d '{"username":"emp1","password":"Emp1Pass2026"}' | j .token)
TE=$(curl -sf -XPOST $B/api/change-password -H "authorization: Bearer $TE" -H 'content-type: application/json' -d '{"old":"Emp1Pass2026","new":"Emp1Pass2027"}' | j .token)
code=$(curl -s -o /dev/null -w '%{http_code}' -XPOST $B/api/rpc/quote_get -H "authorization: Bearer $TE" -H 'content-type: application/json' -d "{\"id\":$P}"); [ "$code" = 404 ] || die "proforma de l'entreprise 2 visible par un employé de l'entreprise 1 ($code)"
code=$(curl -s -o /dev/null -w '%{http_code}' -XPOST $B/api/rpc/settings_get -H "authorization: Bearer $TE" -H "x-company: $CO2" -H 'content-type: application/json' -d '{}'); [ "$code" = 403 ] || die "X-Company d'une entreprise non autorisée accepté ($code)"
code=$(curl -s -o /dev/null -w '%{http_code}' -XPOST $B/api/layout/preview -H "authorization: Bearer $TE" -H 'content-type: application/json' -d '{}'); [ "$code" = 403 ] || die "aperçu de mise en page sans droit ($code)"
FA=$(curl -sf -XPOST $B/api/rpc/quote_convert "${H2[@]}" -d "{\"id\":$P,\"payment_method\":\"especes\",\"payment_days\":30}" | j .id)
FQ=$(curl -sf -XPOST $B/api/rpc/quote_get "${H2[@]}" -d "{\"id\":$FA}")
FN=$(echo "$FQ" | j .number); [[ "$FN" == F-*-0001 ]] || die "numéro facture : $FN"
NET=$(echo "$FQ" | j .version.options[0].net); [ "$NET" = 2381 ] || die "net à payer (timbre) : $NET"
curl -sf -XPOST "$B/api/quotes/$FA/pdf" "${H2[@]}" -D "$D/h3" -o "$D/f.pdf" || die "PDF facture"
grep -qi 'filename="Facture-F-[0-9]*-0001' "$D/h3" || die "nom facture : $(grep -i disposition "$D/h3")"
curl -sf "$B/api/quotes/$FA/html" "${H2[@]}" | grep -q 'Net à payer' || die "facture : net à payer absent"
curl -sf -XPOST $B/api/rpc/payment_add "${H2[@]}" -d "{\"quote_id\":$FA,\"amount\":1000,\"method\":\"especes\"}" >/dev/null || die "paiement"
STP=$(curl -sf -XPOST $B/api/rpc/quote_get "${H2[@]}" -d "{\"id\":$FA}" | j .pay.state); [ "$STP" = partial ] || die "état paiement : $STP"
curl -sf -XPOST $B/api/layout/preview "${H2[@]}" -d '{"doc_type":"devis","layout":{"title":"BON","columns":[{"id":"designation","label":"Article","show":true},{"id":"x1","label":"Garantie","show":true,"width":20},{"id":"qty","label":"Qté","show":true,"width":14},{"id":"total","label":"Montant","show":true,"width":30}],"blocks":[{"id":"header","show":true},{"id":"lines","show":true},{"id":"text1","show":true,"title":"Note <b>","text":"Merci"}]}}' > "$D/lp.html" || die "aperçu mise en page"
grep -q '<h2>BON</h2>' "$D/lp.html" && grep -q 'Garantie' "$D/lp.html" && grep -q 'Note &lt;b&gt;' "$D/lp.html" || die "aperçu mise en page : contenu"
F=$(curl -sf -XPOST $B/api/backup/now "${H[@]}" | j .file_name)
curl -sf -XPOST $B/api/rpc/client_save "${H[@]}" -d '{"name":"Après sauvegarde"}' >/dev/null
curl -sf -XPOST $B/api/backup/restore "${H[@]}" -d "{\"name\":\"$F\",\"confirm\":\"RESTORE\"}" >/dev/null || die "restauration"
T=$(curl -sf -XPOST $B/api/login -H 'content-type: application/json' -d '{"username":"admin","password":"ApiTest2026"}' | j .token)
H=(-H "authorization: Bearer $T" -H 'content-type: application/json')
N=$(curl -sf -XPOST $B/api/rpc/clients_list "${H[@]}" -d '{}' | j .length); [ "$N" = 1 ] || die "restauration : $N clients"
NUM=$(curl -sf -XPOST $B/api/rpc/quote_get "${H[@]}" -d "{\"id\":$Q}" | j .number); [[ "$NUM" == D-*-0001 ]] || die "restauration : devis $NUM"
curl -sf $B/ | grep -q 'js/app.js' || die "interface"
node scripts/check-client.mjs
TEST_DB=$DB node scripts/test-calc.mjs
echo "API OK (connexion, 2e entreprise, proforma -> facture avec timbre, paiement, aperçu de mise en page, droits, devis, aperçu, PDF avec polices intégrées, logo vérifié par contenu, sauvegarde chiffrée, restauration, interface)"
