#!/usr/bin/env bash
# Devis23 — construit les deux installateurs Windows (fonctionne sous Linux ou dans GitHub Actions, avec makensis).
#   out/dist/Devis23-Server-Setup-<v>.exe : serveur complet (PostgreSQL 18 + Node.js 22 + base + interface + navigateur PDF)
#   out/dist/Devis23-Setup-<v>.exe        : postes des employés (léger)
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
V=$(node -p "require('./server/package.json').version")
CACHE=${CACHE_DIR:-$ROOT/.build-cache}
OUT=$ROOT/out
PG_VERSION=${PG_VERSION:-18.7.0}
NODE_LINE=${NODE_LINE:-latest-v22.x}
mkdir -p "$CACHE"; rm -rf "$OUT"; mkdir -p "$OUT/dist" "$OUT/bundle" "$OUT/launcher"
echo "== Devis23 v$V"

# ---------------------------------------------------------------- binaires Windows (mis en cache)
if [ ! -f "$CACHE/node.exe" ]; then
  line=$(curl -fsSL "https://nodejs.org/dist/$NODE_LINE/SHASUMS256.txt" | grep -E 'node-v[0-9.]+-win-x64\.zip$' | head -1)
  sum=${line%% *}; zip=${line##* }
  curl -fsSL "https://nodejs.org/dist/$NODE_LINE/$zip" -o "$CACHE/node.zip"
  echo "$sum  $CACHE/node.zip" | sha256sum -c -
  unzip -q -o -j "$CACHE/node.zip" '*/node.exe' -d "$CACHE"
  echo "${zip%.zip}" > "$CACHE/node.version"
fi
if [ ! -d "$CACHE/pgsql/bin" ]; then
  base="https://repo1.maven.org/maven2/io/zonky/test/postgres/embedded-postgres-binaries-windows-amd64/$PG_VERSION"
  for i in 1 2 3 4 5; do
    curl -fsSL "$base/embedded-postgres-binaries-windows-amd64-$PG_VERSION.jar" -o "$CACHE/pg.jar" && [ "$(stat -c %s "$CACHE/pg.jar")" -gt 1000000 ] && break
    echo "retry $i"; sleep $((i * 20))
  done
  want=$(curl -fsSL "$base/embedded-postgres-binaries-windows-amd64-$PG_VERSION.jar.sha1")
  echo "$want  $CACHE/pg.jar" | sha1sum -c -
  rm -rf "$CACHE/pgjar" "$CACHE/pgsql"; mkdir -p "$CACHE/pgjar" "$CACHE/pgsql"
  unzip -q -o "$CACHE/pg.jar" -d "$CACHE/pgjar"
  tar -xJf "$CACHE"/pgjar/*.txz -C "$CACHE/pgsql"
  rm -f "$CACHE"/pgsql/bin/wx*.dll "$CACHE"/pgsql/bin/testplug.dll
fi

# Navigateur d'impression PDF (Chrome Headless Shell, version de puppeteer-core) : fonctionne en service SYSTEM,
# ce que Microsoft Edge refuse. Empreinte SHA-256 vérifiée.
CHS_VERSION=148.0.7778.97; CHS_SHA256=70b6d361c919a1629df580ad0e120f6af8fb5abc25763d2bac739d9f049de9cd
if [ ! -f "$CACHE/chs-$CHS_VERSION/chrome-headless-shell.exe" ]; then
  curl -fsSL "https://storage.googleapis.com/chrome-for-testing-public/$CHS_VERSION/win64/chrome-headless-shell-win64.zip" -o "$CACHE/chs.zip"
  echo "$CHS_SHA256  $CACHE/chs.zip" | sha256sum -c -
  rm -rf "$CACHE/chs-tmp" "$CACHE/chs-$CHS_VERSION"; mkdir -p "$CACHE/chs-tmp"
  unzip -q -o "$CACHE/chs.zip" -d "$CACHE/chs-tmp" && mv "$CACHE/chs-tmp/chrome-headless-shell-win64" "$CACHE/chs-$CHS_VERSION" && rm -rf "$CACHE/chs-tmp" "$CACHE/chs.zip"
fi

# Visual C++ 2015-2022 x64 (requis par PostgreSQL : sans lui initdb échoue avec 0xC0000135 sur un Windows « nu »)
if [ ! -f "$CACHE/vc_redist.x64.exe" ]; then
  curl -fsSL "https://aka.ms/vs/17/release/vc_redist.x64.exe" -o "$CACHE/vc_redist.tmp"
  [ "$(head -c 2 "$CACHE/vc_redist.tmp")" = "MZ" ] && [ "$(stat -c %s "$CACHE/vc_redist.tmp")" -gt 10000000 ] || { echo "vc_redist invalide"; exit 1; }
  mv "$CACHE/vc_redist.tmp" "$CACHE/vc_redist.x64.exe"
fi

# ---------------------------------------------------------------- serveur (TypeScript → dist, dépendances de production)
(cd server && npm ci --no-audit --no-fund >/dev/null && npx tsc -p tsconfig.json)
B=$OUT/bundle
mkdir -p "$B/chrome" "$B/server" "$B/client" "$B/database" "$B/setup" "$B/node" "$B/pgsql" "$B/launcher" "$B/updates/client"
cp -r server/dist server/package.json server/package-lock.json "$B/server/"
rm -rf "$B/server/dist/test"
(cd "$B/server" && npm ci --omit=dev --no-audit --no-fund >/dev/null && rm -f package-lock.json)
if find "$B/server/node_modules" -name '*.node' | grep -q .; then echo "module natif inattendu"; exit 1; fi
cp -r client/public "$B/client/"
cp database/0*.sql "$B/database/"
cp "$CACHE/node.exe" "$B/node/"
cp -r "$CACHE/chs-$CHS_VERSION/." "$B/chrome/"
cp -r "$CACHE/pgsql/bin" "$CACHE/pgsql/lib" "$CACHE/pgsql/share" "$B/pgsql/"
cp installer/icon.ico "$B/" ; cp installer/icon.ico "$OUT/"
# scripts PowerShell : UTF-8 avec BOM (lu correctement par Windows PowerShell 5.1)
bom() { printf '\xef\xbb\xbf' > "$2"; sed '1s/^\xef\xbb\xbf//' "$1" >> "$2"; }
for f in installer/setup/*.ps1; do bom "$f" "$B/setup/$(basename "$f")"; done
cp "$CACHE/vc_redist.x64.exe" "$B/setup/"
for d in "$B/launcher" "$OUT/launcher"; do bom installer/launcher/Devis23.ps1 "$d/Devis23.ps1"; cp installer/launcher/Devis23.vbs "$d/"; done
echo "$V" > "$B/launcher/version.txt"

# ---------------------------------------------------------------- installateur des postes (+ latest.yml pour la mise à jour par le serveur)
makensis -V2 -DVERSION="$V" -DLAUNCHER="$OUT/launcher" -DOUTDIR="$OUT/dist" installer/client.nsi
C=Devis23-Setup-$V.exe
sha=$(openssl dgst -sha512 -binary "$OUT/dist/$C" | base64 -w0)
printf 'version: %s\npath: %s\nsha512: %s\nsize: %s\nreleaseDate: %s\n' "$V" "$C" "$sha" "$(stat -c %s "$OUT/dist/$C")" "$(date -u +%FT%TZ)" > "$OUT/dist/latest.yml"
cp "$OUT/dist/$C" "$OUT/dist/latest.yml" "$B/updates/client/"

# ---------------------------------------------------------------- installateur du serveur
makensis -V2 -DVERSION="$V" -DBUNDLE="$B" -DOUTDIR="$OUT/dist" installer/server.nsi
(cd "$OUT/dist" && for f in *.exe; do sha256sum "$f" | cut -d' ' -f1 > "$f.sha256"; done)
ls -lh "$OUT/dist"
