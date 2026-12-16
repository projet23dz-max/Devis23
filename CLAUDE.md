# Devis23 — consignes pour Claude

- Logiciel de devis (Windows serveur + navigateur/Android). Réponses au propriétaire (moh) en arabe. L'application n'a pas de nom affiché : l'interface montre le nom de l'entreprise.
- Règles (calculs, numérotation D-AAAA-NNNN, statuts, versions, permissions) : dans PostgreSQL (`database/`, schéma `dv`, API `api.*`), jamais seulement dans le serveur ou l'interface. `client/public/js/calc.js` reproduit les calculs à l'identique (vérifié par `scripts/test-calc.mjs`).
- Avant chaque commit : `scripts/test-db.sh` (N/N tests réussis) et `scripts/test-api.sh`.
- Serveur : `server/` (Node 22 + TypeScript + Express + puppeteer-core pour le PDF via Chrome Headless Shell fourni par l'installateur (Edge refuse de tourner en SYSTEM)). Interface : `client/public/` (JS sans dépendance, CSP `script-src 'self'`).
- Design : marine #0B2340, bleu #1769D2, or uniquement pour le Total TTC ; polices Inter + Noto Sans Arabic ; aucune image produit, aucune icône emoji.
- Un devis numéroté ne se supprime jamais (annulation par l'admin avec motif) ; une version émise est figée (nouvelle version, même numéro).
- Installateurs : `scripts/build-windows.sh` (NSIS) → `out/dist/`. Coexiste avec Cash Pro : `C:\Devis23`, port 4710, PostgreSQL 5482+, service `Devis23-PostgreSQL`.
- Vérifier l'interface avec Playwright (captures) avant de livrer. Ne jamais committer de secrets (`devis.env`, `.env`, sauvegardes `.dv23b`).
