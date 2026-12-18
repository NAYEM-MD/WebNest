-- WebNest optional demo seed data.
--
-- Run AFTER files/webnest_all.sql (which creates the webnest database,
-- all tables, plans/templates, and its own demo data):
--   mysql -u root -p < files/webnest_all.sql
--   mysql -u root -p webnest < db/seed.sql
--
-- This script is safe to re-run: every insert is guarded by NOT EXISTS
-- on the unique email / slug / product name, so running it twice does
-- not create duplicates.
--
-- DEMO ONLY: the password_hash values below are placeholders in the same
-- pbkdf2 format used by webnest_all.sql. They are not real credentials
-- and will not log in. Replace them with a real hash before any use
-- outside a local demo.

USE webnest;

SET @demo_password_hash = 'pbkdf2$210000$REPLACE_WITH_REAL_SALT$REPLACE_WITH_REAL_HASH';

-- One platform admin (demo).
INSERT INTO users (email, password_hash, name, role, language)
SELECT 'demo-admin@example.com', @demo_password_hash, 'Demo Admin', 'SUPER_ADMIN', 'en'
WHERE NOT EXISTS (SELECT 1 FROM users WHERE email = 'demo-admin@example.com');

-- One shop owner (demo).
INSERT INTO users (email, password_hash, name, role, language)
SELECT 'demo-owner@example.com', @demo_password_hash, 'Demo Owner', 'SHOP_OWNER', 'en'
WHERE NOT EXISTS (SELECT 1 FROM users WHERE email = 'demo-owner@example.com');

SET @demo_owner_id = (SELECT id FROM users WHERE email = 'demo-owner@example.com');
SET @free_plan_id = (SELECT id FROM plans WHERE code = 'FREE');

-- One demo shop on the FREE plan with the minimal template.
INSERT INTO stores (
    owner_id, name, slug, description, plan_id, template_key, status,
    logo_text, hero_title, hero_subtitle, contact_email, store_category, is_public
)
SELECT
    @demo_owner_id, 'Demo Seed Store', 'demo-seed-store',
    'Demo store created by db/seed.sql for local development.',
    @free_plan_id, 'minimal', 'ACTIVE',
    'Demo Seed Store', 'Welcome to Demo Seed Store',
    'Sample products for local development.',
    'demo-owner@example.com', 'general', 1
WHERE NOT EXISTS (SELECT 1 FROM stores WHERE slug = 'demo-seed-store');

SET @demo_store_id = (SELECT id FROM stores WHERE slug = 'demo-seed-store');

-- A few demo products.
INSERT INTO products (store_id, name, description, price, stock, is_public, sort_order)
SELECT @demo_store_id, 'Demo Notebook', 'Sample product from db/seed.sql.', 1200, 50, 1, 1
WHERE NOT EXISTS (
    SELECT 1 FROM products WHERE store_id = @demo_store_id AND name = 'Demo Notebook'
);

INSERT INTO products (store_id, name, description, price, stock, is_public, sort_order)
SELECT @demo_store_id, 'Demo Mug', 'Sample product from db/seed.sql.', 1800, 30, 1, 2
WHERE NOT EXISTS (
    SELECT 1 FROM products WHERE store_id = @demo_store_id AND name = 'Demo Mug'
);

INSERT INTO products (store_id, name, description, price, stock, is_public, sort_order)
SELECT @demo_store_id, 'Demo Tote Bag', 'Sample product from db/seed.sql.', 2500, 20, 1, 3
WHERE NOT EXISTS (
    SELECT 1 FROM products WHERE store_id = @demo_store_id AND name = 'Demo Tote Bag'
);
