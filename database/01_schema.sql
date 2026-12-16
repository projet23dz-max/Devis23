-- Devis23 — schéma (PostgreSQL 16+), rejouable.
-- Toutes les règles (calculs, numérotation, statuts, versions, permissions) sont appliquées ICI,
-- dans les fonctions du schéma api ; le serveur Node et l'interface ne font qu'appeler ces fonctions.
-- Rôles : devis_owner (propriétaire des objets), devis_app (serveur : EXECUTE sur api.* uniquement),
--         devis_backup (lecture seule pour les sauvegardes).

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'devis_owner') THEN CREATE ROLE devis_owner NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'devis_app') THEN CREATE ROLE devis_app LOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'devis_backup') THEN CREATE ROLE devis_backup LOGIN; END IF;
END $$;

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE SCHEMA IF NOT EXISTS dv AUTHORIZATION devis_owner;
CREATE SCHEMA IF NOT EXISTS api AUTHORIZATION devis_owner;
SET search_path = dv, public;

-- ------------------------------------------------------------------ utilisateurs
CREATE TABLE IF NOT EXISTS dv.users (
  id             serial PRIMARY KEY,
  username       text NOT NULL UNIQUE CHECK (username ~ '^[a-z0-9._-]{3,32}$'),
  full_name      text NOT NULL CHECK (length(btrim(full_name)) BETWEEN 2 AND 80),
  role           text NOT NULL CHECK (role IN ('admin', 'employee')),
  pass_hash      text NOT NULL,
  active         boolean NOT NULL DEFAULT true,
  must_change_pw boolean NOT NULL DEFAULT true,
  token_version  int NOT NULL DEFAULT 1,
  failed_logins  int NOT NULL DEFAULT 0,
  locked_until   timestamptz,
  last_login_at  timestamptz,
  created_at     timestamptz NOT NULL DEFAULT now()
);

-- ------------------------------------------------------------------ réglages (entreprise, TVA, validité, conditions, numérotation)
CREATE TABLE IF NOT EXISTS dv.settings (
  key        text PRIMARY KEY,
  value      jsonb NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by int REFERENCES dv.users(id)
);

-- Logo de l'entreprise (PNG ou JPEG vérifié par son contenu, < 1 Mo)
CREATE TABLE IF NOT EXISTS dv.logo (
  id         int PRIMARY KEY CHECK (id = 1),
  mime       text NOT NULL CHECK (mime IN ('image/png', 'image/jpeg')),
  data       bytea NOT NULL CHECK (octet_length(data) BETWEEN 1 AND 1048576),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- ------------------------------------------------------------------ clients
CREATE TABLE IF NOT EXISTS dv.clients (
  id         serial PRIMARY KEY,
  name       text NOT NULL CHECK (length(btrim(name)) BETWEEN 2 AND 120),
  phone      text CHECK (phone IS NULL OR phone ~ '^\+?[0-9 ]{6,20}$'),
  city       text CHECK (city IS NULL OR length(city) <= 80),
  address    text CHECK (address IS NULL OR length(address) <= 250),
  email      text CHECK (email IS NULL OR email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  rc         text CHECK (rc IS NULL OR length(rc) <= 40),
  nif        text CHECK (nif IS NULL OR length(nif) <= 40),
  notes      text CHECK (notes IS NULL OR length(notes) <= 1000),
  archived   boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  created_by int REFERENCES dv.users(id)
);

-- ------------------------------------------------------------------ catalogue (aucune image : décision de conception)
CREATE TABLE IF NOT EXISTS dv.categories (
  id       serial PRIMARY KEY,
  name     text NOT NULL UNIQUE CHECK (length(btrim(name)) BETWEEN 2 AND 60),
  sort     int NOT NULL DEFAULT 0,
  archived boolean NOT NULL DEFAULT false
);

CREATE TABLE IF NOT EXISTS dv.products (
  id          serial PRIMARY KEY,
  name        text NOT NULL CHECK (length(btrim(name)) BETWEEN 2 AND 160),
  ref         text CHECK (ref IS NULL OR length(ref) <= 40),
  category_id int REFERENCES dv.categories(id),
  unit        text NOT NULL DEFAULT 'u' CHECK (unit IN ('u', 'm', 'ml', 'm2', 'forfait', 'h', 'jour', 'lot')),
  price       numeric(14,2) NOT NULL CHECK (price >= 0 AND price <= 999999999.99),
  description text CHECK (description IS NULL OR length(description) <= 500),
  archived    boolean NOT NULL DEFAULT false,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS products_ref_uq ON dv.products (lower(ref)) WHERE ref IS NOT NULL AND NOT archived;

CREATE TABLE IF NOT EXISTS dv.packs (
  id          serial PRIMARY KEY,
  name        text NOT NULL CHECK (length(btrim(name)) BETWEEN 2 AND 120),
  description text CHECK (description IS NULL OR length(description) <= 500),
  archived    boolean NOT NULL DEFAULT false,
  created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS dv.pack_items (
  pack_id    int NOT NULL REFERENCES dv.packs(id) ON DELETE CASCADE,
  product_id int NOT NULL REFERENCES dv.products(id),
  qty        numeric(12,3) NOT NULL CHECK (qty > 0),
  sort       int NOT NULL DEFAULT 0,
  PRIMARY KEY (pack_id, product_id)
);

-- ------------------------------------------------------------------ devis
-- Un devis = un numéro (attribué à la première émission : PDF ou envoi) + des versions.
-- Chaque version contient une ou plusieurs options (A, B…) ; chaque option a ses lignes, sa remise et ses totaux.
CREATE TABLE IF NOT EXISTS dv.quotes (
  id              serial PRIMARY KEY,
  number          text UNIQUE,                       -- NULL tant que c'est un brouillon jamais émis
  status          text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'sent', 'accepted', 'refused', 'cancelled')),
  client_id       int NOT NULL REFERENCES dv.clients(id),
  accepted_option int,                               -- option choisie par le client (dans la dernière version émise)
  accepted_at     timestamptz,
  refused_at      timestamptz,
  sent_at         timestamptz,
  cancelled_at    timestamptz,
  cancelled_by    int REFERENCES dv.users(id),
  cancel_reason   text,
  duplicated_from int REFERENCES dv.quotes(id),
  lock_user       int REFERENCES dv.users(id),       -- « en cours de modification par … »
  lock_at         timestamptz,
  created_by      int NOT NULL REFERENCES dv.users(id),
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  CHECK (status = 'draft' OR number IS NOT NULL),
  CHECK (status <> 'cancelled' OR (cancel_reason IS NOT NULL AND cancelled_at IS NOT NULL)),
  CHECK (status <> 'accepted' OR accepted_option IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS quotes_client_idx ON dv.quotes (client_id);
CREATE INDEX IF NOT EXISTS quotes_created_idx ON dv.quotes (created_at DESC);

CREATE TABLE IF NOT EXISTS dv.quote_versions (
  id            serial PRIMARY KEY,
  quote_id      int NOT NULL REFERENCES dv.quotes(id) ON DELETE CASCADE,
  n             int NOT NULL CHECK (n >= 1),
  objet         text NOT NULL DEFAULT '' CHECK (length(objet) <= 200),
  client        jsonb NOT NULL,                     -- copie du client au moment de l'émission
  tva_enabled   boolean NOT NULL,
  tva_rate      numeric(5,2) NOT NULL CHECK (tva_rate >= 0 AND tva_rate <= 100),
  validity_days int NOT NULL CHECK (validity_days BETWEEN 1 AND 365),
  conditions    text NOT NULL DEFAULT '' CHECK (length(conditions) <= 2000),
  notes         text NOT NULL DEFAULT '' CHECK (length(notes) <= 1000),
  issued_at     timestamptz,                        -- NULL = version encore modifiable ; sinon figée (lecture seule)
  valid_until   date,                               -- fixé à l'émission
  created_by    int NOT NULL REFERENCES dv.users(id),
  created_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (quote_id, n)
);

CREATE TABLE IF NOT EXISTS dv.quote_options (
  id             serial PRIMARY KEY,
  version_id     int NOT NULL REFERENCES dv.quote_versions(id) ON DELETE CASCADE,
  pos            int NOT NULL CHECK (pos BETWEEN 1 AND 6),   -- 1 = A, 2 = B…
  title          text NOT NULL DEFAULT '' CHECK (length(title) <= 120),
  discount_type  text NOT NULL DEFAULT 'none' CHECK (discount_type IN ('none', 'pct', 'amount')),
  discount_value numeric(14,2) NOT NULL DEFAULT 0 CHECK (discount_value >= 0),
  -- totaux calculés par dv.calc_option (jamais fournis par l'interface)
  total_ht       numeric(16,2) NOT NULL DEFAULT 0,
  discount       numeric(16,2) NOT NULL DEFAULT 0,
  ht_net         numeric(16,2) NOT NULL DEFAULT 0,
  tva            numeric(16,2) NOT NULL DEFAULT 0,
  ttc            numeric(16,2) NOT NULL DEFAULT 0,
  UNIQUE (version_id, pos),
  CHECK (discount_type <> 'pct' OR discount_value <= 100)
);
DO $$ BEGIN
  ALTER TABLE dv.quotes ADD CONSTRAINT quotes_accepted_option_fk FOREIGN KEY (accepted_option) REFERENCES dv.quote_options(id);
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS dv.quote_lines (
  id         serial PRIMARY KEY,
  option_id  int NOT NULL REFERENCES dv.quote_options(id) ON DELETE CASCADE,
  pos        int NOT NULL,
  product_id int REFERENCES dv.products(id),        -- NULL = ligne libre
  name       text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 200),
  unit       text NOT NULL DEFAULT 'u' CHECK (unit IN ('u', 'm', 'ml', 'm2', 'forfait', 'h', 'jour', 'lot')),
  qty        numeric(12,3) NOT NULL CHECK (qty > 0 AND qty <= 999999),
  price      numeric(14,2) NOT NULL CHECK (price >= 0 AND price <= 999999999.99),
  total      numeric(16,2) NOT NULL,
  UNIQUE (option_id, pos)
);

-- Compteur protégé des numéros : un par année, jamais réutilisé
CREATE TABLE IF NOT EXISTS dv.counters (
  year int PRIMARY KEY,
  n    int NOT NULL
);

-- ------------------------------------------------------------------ journal
CREATE TABLE IF NOT EXISTS dv.audit_log (
  id      bigserial PRIMARY KEY,
  at      timestamptz NOT NULL DEFAULT now(),
  user_id int REFERENCES dv.users(id),
  action  text NOT NULL,
  ref     text,
  detail  jsonb
);
CREATE INDEX IF NOT EXISTS audit_at_idx ON dv.audit_log (at DESC);

-- Sauvegardes enregistrées par le serveur
CREATE TABLE IF NOT EXISTS dv.backups (
  id          serial PRIMARY KEY,
  kind        text NOT NULL,
  at          timestamptz NOT NULL,
  file_name   text NOT NULL UNIQUE,
  size        bigint NOT NULL,
  sha256      text NOT NULL,
  local_ok    boolean NOT NULL DEFAULT true,
  drive_file_id text,
  drive_error text,
  created_by  int REFERENCES dv.users(id)
);
