-- Devis23 — données initiales (uniquement sur une base vide ; rejouable sans effet ensuite)
SET search_path = dv, public;

-- Les réglages de l'entreprise (nom, RC, NIF, TVA, conditions…) sont dans dv.companies (entreprise n° 1 créée par 01_schema.sql).

-- Premier administrateur : changement du mot de passe obligatoire à la première connexion
INSERT INTO dv.users (username, full_name, role, pass_hash, must_change_pw)
SELECT 'admin', 'Administrateur', 'admin', crypt('Admin@2026', gen_salt('bf', 10)), true
WHERE NOT EXISTS (SELECT 1 FROM dv.users);

INSERT INTO dv.settings (key, value) VALUES
  ('company', '{"name":"","activity":"Installation caméras de surveillance, fibre optique, réseaux","address":"","city":"","phone":"","phone2":"","email":"","rc":"","nif":"","nis":"","art":"","rib":"","bank":""}'),
  ('tva', '{"rate":19,"enabled":true}'),
  ('validity_days', '30'),
  ('conditions', '"Validité de l''offre : 30 jours.\nPaiement : 50 % à la commande, solde à la fin des travaux.\nDélai d''exécution : à convenir."'),
  ('number_start', '{"n":1}')
ON CONFLICT (key) DO NOTHING;

-- Catalogue d'exemple (prix indicatifs à remplacer), seulement si le catalogue est vide
DO $$
DECLARE c_cam int; c_rec int; c_net int; c_fib int; c_mo int;
BEGIN
  IF EXISTS (SELECT 1 FROM dv.categories) OR EXISTS (SELECT 1 FROM dv.products) THEN RETURN; END IF;
  INSERT INTO dv.categories (name, sort, company_id) VALUES ('Caméras', 1, 1) RETURNING id INTO c_cam;
  INSERT INTO dv.categories (name, sort, company_id) VALUES ('Enregistreurs', 2, 1) RETURNING id INTO c_rec;
  INSERT INTO dv.categories (name, sort, company_id) VALUES ('Câbles et réseau', 3, 1) RETURNING id INTO c_net;
  INSERT INTO dv.categories (name, sort, company_id) VALUES ('Fibre optique', 4, 1) RETURNING id INTO c_fib;
  INSERT INTO dv.categories (name, sort, company_id) VALUES ('Main-d''œuvre', 5, 1) RETURNING id INTO c_mo;
  INSERT INTO dv.products (name, ref, category_id, unit, price, company_id) SELECT *, 1 FROM (VALUES
    ('Caméra IP dôme 4 MP', 'CAM-D4', c_cam, 'u', 8500),
    ('Caméra IP bullet 4 MP extérieure', 'CAM-B4', c_cam, 'u', 9500),
    ('Caméra PTZ 4 MP', 'CAM-PTZ', c_cam, 'u', 42000),
    ('NVR 8 voies PoE', 'NVR-8', c_rec, 'u', 26000),
    ('NVR 16 voies PoE', 'NVR-16', c_rec, 'u', 41000),
    ('Disque dur 2 To surveillance', 'HDD-2T', c_rec, 'u', 11500),
    ('Câble FTP Cat6', 'CAB-C6', c_net, 'm', 85),
    ('Switch PoE 8 ports', 'SW-P8', c_net, 'u', 12500),
    ('Goulotte 40×25', 'GOU-40', c_net, 'm', 220),
    ('Câble fibre optique 4 brins', 'FO-4', c_fib, 'm', 140),
    ('Soudure fibre (par épissure)', 'FO-SOU', c_fib, 'u', 900),
    ('Boîtier de raccordement fibre', 'FO-BOX', c_fib, 'u', 3500),
    ('Installation et configuration (par caméra)', 'MO-CAM', c_mo, 'u', 2500),
    ('Mise en service et formation', 'MO-MES', c_mo, 'forfait', 5000),
    ('Déplacement', 'MO-DEP', c_mo, 'forfait', 2000)) v;
  INSERT INTO dv.packs (name, description, company_id) VALUES ('Pack 4 caméras', 'Kit complet 4 caméras IP avec enregistreur', 1);
  INSERT INTO dv.pack_items (pack_id, product_id, qty, sort)
  SELECT currval('dv.packs_id_seq'), id, q, s FROM (VALUES ('CAM-D4', 2, 1), ('CAM-B4', 2, 2), ('NVR-8', 1, 3), ('HDD-2T', 1, 4),
    ('CAB-C6', 80, 5), ('MO-CAM', 4, 6), ('MO-MES', 1, 7)) v(r, q, s) JOIN dv.products p ON p.ref = v.r;
END $$;
