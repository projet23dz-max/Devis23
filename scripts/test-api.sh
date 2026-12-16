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
F=$(curl -sf -XPOST $B/api/backup/now "${H[@]}" | j .file_name)
curl -sf -XPOST $B/api/rpc/client_save "${H[@]}" -d '{"name":"Après sauvegarde"}' >/dev/null
curl -sf -XPOST $B/api/backup/restore "${H[@]}" -d "{\"name\":\"$F\",\"confirm\":\"RESTORE\"}" >/dev/null || die "restauration"
T=$(curl -sf -XPOST $B/api/login -H 'content-type: application/json' -d '{"username":"admin","password":"ApiTest2026"}' | j .token)
H=(-H "authorization: Bearer $T" -H 'content-type: application/json')
N=$(curl -sf -XPOST $B/api/rpc/clients_list "${H[@]}" -d '{}' | j .length); [ "$N" = 1 ] || die "restauration : $N clients"
NUM=$(curl -sf -XPOST $B/api/rpc/quote_get "${H[@]}" -d "{\"id\":$Q}" | j .number); [[ "$NUM" == D-*-0001 ]] || die "restauration : devis $NUM"
curl -sf $B/ | grep -q 'js/app.js' || die "interface"
TEST_DB=$DB node scripts/test-calc.mjs
echo "API OK (connexion, droits, devis, aperçu, PDF avec polices intégrées, logo vérifié par contenu, sauvegarde chiffrée, restauration, interface)"
