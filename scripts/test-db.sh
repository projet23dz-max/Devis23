#!/usr/bin/env bash
# Base de test neuve + scripts (deux fois : rejouables) + tests. Variables PG* standard (superutilisateur).
set -euo pipefail
cd "$(dirname "$0")/.."
DB=${TEST_DB:-devis_test}
psql -q -v ON_ERROR_STOP=1 -d postgres -c "DROP DATABASE IF EXISTS $DB" -c "CREATE DATABASE $DB"
for f in database/0*.sql; do psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f" >/dev/null 2>&1 || psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f"; done
for f in database/0*.sql; do PGOPTIONS='-c client_min_messages=warning' psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f" >/dev/null; done
psql -q -X -d "$DB" -f database/tests/test_rules.sql | tee /tmp/dv-test.txt | grep -E "ÉCHEC|tests réussis"
N=$(grep -oE "[0-9]+ / [0-9]+ tests réussis" /tmp/dv-test.txt)
a=${N%% /*}; b=$(echo "$N" | sed -E 's#.*/ ([0-9]+).*#\1#'); [ "$a" = "$b" ]
