-- =====================================================================
--  WebNest - COMPLETE DATABASE IN ONE FILE (卒業制作 demo)
--  Everything at once: tables, templates (3 free + 2 premium), plans,
--  admin, 12 Japan-themed stores, 60 products, 5 customers, 16 orders
--  with platform commission, subscription payments, and all store /
--  product texts in English, Japanese, Nepali, Sinhala and Bengali.
--
--  Revenue model: platform income = sales commission + monthly plan fees
--    FREE ¥0 (10% commission, 10 products) / STANDARD ¥980 (5%, 100)
--    PREMIUM ¥2,980 (3%, unlimited, premium templates, custom domain)
--
--  !! WARNING: this DELETES the old 'webnest' database first !!
--  Easiest: double-click WEB-INF/tools/setup_database.bat
--
--  Accounts:  Super Admin  cartn040@gmail.com / admin12345678  (login: /admin/login)
--             -> 2-step login: a 6-digit code is emailed to cartn040@gmail.com
--             owner1..12@example.com, customer1..5@example.com / sample1234
--  v9: shopping cart, more sample products (10 per store, 9 for FREE stores).
--  v8: customers are members of ONE store (店舗ごとの会員).
--  v7: coupons, reviews, wishlists, order status history, audit log,
--      2 more free templates (Cafe, Pop).
--  Everything is made up. Card payments keep only the card type + last 4 digits.
-- =====================================================================

SET NAMES utf8mb4;
DROP DATABASE IF EXISTS webnest;
CREATE DATABASE webnest CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE webnest;

-- ---------------------------------------------------------------- tables
CREATE TABLE users (
  id            INT AUTO_INCREMENT PRIMARY KEY,
  email         VARCHAR(191) NOT NULL,
  password_hash VARCHAR(200) NOT NULL,
  name          VARCHAR(100) NOT NULL,
  role          ENUM('SUPER_ADMIN','OWNER','CUSTOMER') NOT NULL DEFAULT 'CUSTOMER',
  is_active     BOOLEAN NOT NULL DEFAULT TRUE,
  language      VARCHAR(5) NOT NULL DEFAULT 'en',   -- en, ja, ne, si, bn
  email_notify  BOOLEAN NOT NULL DEFAULT TRUE,
  email_verified BOOLEAN NOT NULL DEFAULT FALSE,     -- TRUE after the 6-digit code from the email was entered
  created_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  -- 店舗ごとの会員: a customer is a member of ONE store (NULL = owner / Super Admin = platform account)
  store_id      INT NULL,
  scope_id      INT AS (IFNULL(store_id, 0)) STORED,  -- 0 = platform
  -- the same email may be a member of two stores, but only once per store (and once on the platform)
  UNIQUE KEY uq_user_email_scope (email, scope_id),
  INDEX idx_user_store (store_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Revenue model: monthly subscription plans. The platform also takes a commission from every sale.
CREATE TABLE plans (
  id                INT AUTO_INCREMENT PRIMARY KEY,
  code              VARCHAR(20) NOT NULL UNIQUE,      -- FREE, STANDARD, PREMIUM
  monthly_price     INT NOT NULL,                     -- yen per month
  commission_rate   DECIMAL(5,2) NOT NULL,            -- % of each sale that goes to the platform
  product_limit     INT NOT NULL,                     -- 0 = unlimited
  premium_templates BOOLEAN NOT NULL DEFAULT FALSE,
  custom_domain     BOOLEAN NOT NULL DEFAULT FALSE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE templates (
  id           INT AUTO_INCREMENT PRIMARY KEY,
  template_key VARCHAR(50)  NOT NULL UNIQUE,   -- used as CSS class: tpl-<key>
  name         VARCHAR(100) NOT NULL,
  description  VARCHAR(255) NOT NULL,
  is_premium   BOOLEAN NOT NULL DEFAULT FALSE   -- premium templates need a plan with premium_templates
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE stores (
  id             INT AUTO_INCREMENT PRIMARY KEY,
  slug           VARCHAR(60)  NOT NULL UNIQUE,  -- /s/<slug> and <slug>.<platform domain>
  name           VARCHAR(100) NOT NULL,
  description    TEXT NOT NULL,
  phone          VARCHAR(30),
  address        VARCHAR(255),
  primary_color  CHAR(7) NOT NULL DEFAULT '#2563eb',
  is_active      BOOLEAN NOT NULL DEFAULT TRUE,
  owner_id       INT NOT NULL UNIQUE,           -- one owner = one store
  template_id    INT NOT NULL,
  plan_id        INT NOT NULL,
  plan_renews_at DATE NULL,                     -- next billing date (paid plans)
  custom_domain  VARCHAR(191) NULL UNIQUE,      -- premium: e.g. shop.example.com
  created_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_store_owner    FOREIGN KEY (owner_id)    REFERENCES users(id),
  CONSTRAINT fk_store_template FOREIGN KEY (template_id) REFERENCES templates(id),
  CONSTRAINT fk_store_plan     FOREIGN KEY (plan_id)     REFERENCES plans(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- users.store_id -> stores (added here because stores is created after users)
ALTER TABLE users ADD CONSTRAINT fk_user_store FOREIGN KEY (store_id) REFERENCES stores(id);

CREATE TABLE store_translations (
  store_id    INT NOT NULL,
  lang        VARCHAR(5) NOT NULL,
  name        VARCHAR(100) NOT NULL,
  description TEXT NOT NULL,
  PRIMARY KEY (store_id, lang),
  CONSTRAINT fk_st_store FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE products (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  store_id    INT NOT NULL,
  name        VARCHAR(100) NOT NULL,
  description TEXT NOT NULL,
  price       INT NOT NULL,                    -- yen
  stock       INT NOT NULL DEFAULT 0,
  image_file  VARCHAR(100),
  is_active   BOOLEAN NOT NULL DEFAULT TRUE,
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_product_store FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
  CONSTRAINT chk_price CHECK (price >= 0),
  CONSTRAINT chk_stock CHECK (stock >= 0),
  INDEX idx_product_store (store_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE product_translations (
  product_id  INT NOT NULL,
  lang        VARCHAR(5) NOT NULL,
  name        VARCHAR(100) NOT NULL,
  description TEXT NOT NULL,
  PRIMARY KEY (product_id, lang),
  CONSTRAINT fk_pt_product FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Discount codes of a store (クーポン). One code is unique inside one store.
CREATE TABLE coupons (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  store_id    INT NOT NULL,
  code        VARCHAR(20) NOT NULL,              -- A-Z and 0-9 only, e.g. WELCOME10
  percent_off INT NOT NULL,                      -- 1..90
  min_total   INT NOT NULL DEFAULT 0,            -- yen
  max_uses    INT NULL,                          -- NULL = no limit
  used_count  INT NOT NULL DEFAULT 0,
  expires_at  DATE NULL,                         -- NULL = never
  is_active   BOOLEAN NOT NULL DEFAULT TRUE,
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_coupon_store_code (store_id, code),
  CONSTRAINT fk_coupon_store FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
  CONSTRAINT chk_coupon_percent CHECK (percent_off BETWEEN 1 AND 90)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE orders (
  id               INT AUTO_INCREMENT PRIMARY KEY,
  store_id         INT NOT NULL,
  customer_id      INT NOT NULL,
  status           ENUM('PENDING','CONFIRMED','SHIPPED','COMPLETED','CANCELLED') NOT NULL DEFAULT 'PENDING',
  payment_method   ENUM('COD','CARD','KONBINI','BANK','QR','PICKUP') NOT NULL DEFAULT 'COD',
  total            INT NOT NULL,
  commission_rate  DECIMAL(5,2) NOT NULL DEFAULT 0,  -- copied from the store's plan at order time
  commission       INT NOT NULL DEFAULT 0,           -- platform income from this sale (yen)
  card_brand       VARCHAR(10) NULL,                 -- card payments: VISA, JCB ...
  card_last4       CHAR(4) NULL,                     -- only the last 4 digits; the full number is NEVER stored
  subtotal         INT NOT NULL DEFAULT 0,           -- before the coupon discount
  discount         INT NOT NULL DEFAULT 0,           -- coupon discount (yen); total = subtotal - discount
  coupon_id        INT NULL,
  coupon_code      VARCHAR(20) NULL,
  tracking_no      VARCHAR(40) NULL,                 -- delivery tracking number (set by the owner)
  shipping_name    VARCHAR(100) NOT NULL,
  shipping_address VARCHAR(255) NOT NULL,
  shipping_phone   VARCHAR(30)  NOT NULL,
  created_at       TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_order_store    FOREIGN KEY (store_id)    REFERENCES stores(id) ON DELETE CASCADE,
  CONSTRAINT fk_order_customer FOREIGN KEY (customer_id) REFERENCES users(id),
  CONSTRAINT fk_order_coupon   FOREIGN KEY (coupon_id)   REFERENCES coupons(id) ON DELETE SET NULL,
  INDEX idx_order_store (store_id),
  INDEX idx_order_customer (customer_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE order_items (
  id           INT AUTO_INCREMENT PRIMARY KEY,
  order_id     INT NOT NULL,
  product_id   INT NULL,
  product_name VARCHAR(100) NOT NULL,
  unit_price   INT NOT NULL,
  quantity     INT NOT NULL,
  CONSTRAINT fk_item_order   FOREIGN KEY (order_id)   REFERENCES orders(id)   ON DELETE CASCADE,
  CONSTRAINT fk_item_product FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Subscription payments (demo billing): platform income from monthly plans.
CREATE TABLE subscription_payments (
  id             INT AUTO_INCREMENT PRIMARY KEY,
  store_id       INT NOT NULL,
  plan_id        INT NOT NULL,
  amount         INT NOT NULL,
  payment_method ENUM('CARD','KONBINI','BANK','QR') NOT NULL,
  card_brand     VARCHAR(10) NULL,
  card_last4     CHAR(4) NULL,
  period_start   DATE NOT NULL,
  period_end     DATE NOT NULL,
  created_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_sub_store FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE,
  CONSTRAINT fk_sub_plan  FOREIGN KEY (plan_id)  REFERENCES plans(id),
  INDEX idx_sub_store (store_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 6-digit confirmation codes sent by email (確認コード):
--   REGISTER = confirm the email address of a new account, RESET = forgot password,
--   ADMIN = 2-step login of the Super Admin, EMAIL = confirm a new email address.
-- Only the SHA-256 hash of the code is stored. Valid 10 minutes, max 5 wrong tries.
CREATE TABLE verification_codes (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  user_id     INT NOT NULL,
  purpose     ENUM('REGISTER','RESET','ADMIN','EMAIL') NOT NULL,  -- ADMIN = 2-step admin login, EMAIL = new email address
  code_hash   CHAR(64) NOT NULL,
  expires_at  DATETIME NOT NULL,
  attempts    INT NOT NULL DEFAULT 0,
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_code_user_purpose (user_id, purpose),
  CONSTRAINT fk_code_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;


-- In-app notifications (お知らせ). The text is saved as a message key + arguments,
-- so it is shown in the language the user is using now.
CREATE TABLE notifications (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  user_id     INT NOT NULL,
  type        VARCHAR(20) NOT NULL,            -- ORDER, STATUS, STOCK, ACCOUNT, PLAN, STORE, ANNOUNCE
  message_key VARCHAR(60) NOT NULL,            -- key in messages_xx.properties
  args        VARCHAR(1000) NOT NULL DEFAULT '',  -- arguments separated by a control character
  link        VARCHAR(255) NULL,               -- page inside this site (set by the server only)
  is_read     BOOLEAN NOT NULL DEFAULT FALSE,
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_notification_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_notification_user (user_id, is_read, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Announcements written by the Super Admin (history). Each one is copied into notifications.
CREATE TABLE announcements (
  id         INT AUTO_INCREMENT PRIMARY KEY,
  title      VARCHAR(100) NOT NULL,
  body       VARCHAR(800) NOT NULL,
  audience   ENUM('ALL','OWNER','CUSTOMER') NOT NULL,
  sent_count INT NOT NULL DEFAULT 0,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Order progress (注文状況): one row every time the status changes.
CREATE TABLE order_status_history (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  order_id    INT NOT NULL,
  status      ENUM('PENDING','CONFIRMED','SHIPPED','COMPLETED','CANCELLED') NOT NULL,
  changed_by  ENUM('CUSTOMER','OWNER','ADMIN','SYSTEM') NOT NULL,
  changed_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_hist_order FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE,
  INDEX idx_hist_order (order_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Product reviews (レビュー). Only customers who received the product can write one (checked in Java).
CREATE TABLE reviews (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  product_id  INT NOT NULL,
  store_id    INT NOT NULL,
  customer_id INT NOT NULL,
  rating      TINYINT NOT NULL,                  -- 1..5 stars
  comment     VARCHAR(1000) NOT NULL DEFAULT '',
  reply       VARCHAR(1000) NULL,                -- answer from the store owner
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_review_once (product_id, customer_id),
  CONSTRAINT fk_review_product  FOREIGN KEY (product_id)  REFERENCES products(id) ON DELETE CASCADE,
  CONSTRAINT fk_review_store    FOREIGN KEY (store_id)    REFERENCES stores(id)   ON DELETE CASCADE,
  CONSTRAINT fk_review_customer FOREIGN KEY (customer_id) REFERENCES users(id)    ON DELETE CASCADE,
  CONSTRAINT chk_review_rating CHECK (rating BETWEEN 1 AND 5),
  INDEX idx_review_store (store_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Wishlist (お気に入り) of customers.
CREATE TABLE wishlists (
  customer_id INT NOT NULL,
  product_id  INT NOT NULL,
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (customer_id, product_id),
  CONSTRAINT fk_wish_customer FOREIGN KEY (customer_id) REFERENCES users(id)    ON DELETE CASCADE,
  CONSTRAINT fk_wish_product  FOREIGN KEY (product_id)  REFERENCES products(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Shopping cart (カート). One row per customer and product; emptied when the order is placed.
CREATE TABLE cart_items (
  customer_id INT NOT NULL,
  product_id  INT NOT NULL,
  quantity    INT NOT NULL,
  added_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (customer_id, product_id),
  CONSTRAINT fk_cart_customer FOREIGN KEY (customer_id) REFERENCES users(id)    ON DELETE CASCADE,
  CONSTRAINT fk_cart_product  FOREIGN KEY (product_id)  REFERENCES products(id) ON DELETE CASCADE,
  CONSTRAINT chk_cart_qty CHECK (quantity BETWEEN 1 AND 99)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Audit log (操作ログ): logins, failed logins, admin actions, password / email changes.
CREATE TABLE audit_logs (
  id          BIGINT AUTO_INCREMENT PRIMARY KEY,
  actor_id    INT NULL,                          -- NULL for failed logins (no user yet)
  actor_email VARCHAR(191) NULL,
  action      VARCHAR(40) NOT NULL,              -- LOGIN, LOGIN_FAIL, ADMIN_LOGIN, ADMIN_TOGGLESTORE ...
  detail      VARCHAR(500) NULL,
  ip          VARCHAR(45) NULL,
  created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_audit_time (created_at),
  INDEX idx_audit_action (action)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- ---------------------------------------------------------------- plans (revenue model)
INSERT INTO plans (code, monthly_price, commission_rate, product_limit, premium_templates, custom_domain) VALUES
  ('FREE', 0, 10.00, 10, FALSE, FALSE),
  ('STANDARD', 980, 5.00, 100, FALSE, FALSE),
  ('PREMIUM', 2980, 3.00, 0, TRUE, TRUE);

-- ---------------------------------------------------------------- templates (designs are in css/style.css)
INSERT INTO templates (template_key, name, description, is_premium) VALUES
  ('classic', 'Classic', 'Simple, clean layout with a colored header banner.', FALSE),
  ('modern',  'Modern',  'Dark hero section with large product cards.', FALSE),
  ('fresh',   'Fresh',   'Bright, rounded layout good for food and cafes.', FALSE),
  ('wa',      'Wa',      'Japanese style with washi colors and a crest mark.', TRUE),
  ('luxe',    'Luxe',    'Elegant black and gold design.', TRUE),
  ('cafe',    'Cafe',    'Warm coffee colors for cafes and bakeries.', FALSE),
  ('pop',     'Pop',     'Bold, colorful and fun design.', FALSE);

-- ---------------------------------------------------------------- Super Admin
INSERT INTO users (email, password_hash, name, role, language) VALUES ('cartn040@gmail.com', 'pbkdf2$210000$4Lb0uKNl6ZzZ6OHsJ6jrvg==$UB4Be2ZV9ddcWIipYXaMW4mSYToo0EF48L/om2t2OzU=', 'Super Admin', 'SUPER_ADMIN', 'en');

START TRANSACTION;

-- ---------------------------------------------------------------- store 1: Kyoto Matcha Garden / 京都抹茶園  [PREMIUM]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner1@example.com', 'pbkdf2$210000$b/JQyoFQITAJNfKNhq7pBw==$bo5p2aKveNRdR66Vh388ky5WAwV8kS9dmw8XQb4/Bcg=', 'Kyoto Matcha Garden Owner', 'OWNER', 'ja');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('kyoto-matcha', 'Kyoto Matcha Garden', 'Stone-ground matcha and green tea sweets from Uji, Kyoto.', '075-201-1001', 'Uji, Kyoto', '#4d7c0f', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'wa'), (SELECT id FROM plans WHERE code = 'PREMIUM'), DATE_ADD(CURDATE(), INTERVAL 7 DAY), 'kyoto-matcha.example', DATE_SUB(NOW(), INTERVAL 197 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', '京都抹茶園', '京都・宇治の石臼挽き抹茶と抹茶スイーツ。'),
  (@sid, 'ne', 'क्योटो माच्चा गार्डेन', 'क्योटोको उजीबाट ढुंगाको जाँतोमा पिसेको माच्चा र मिठाई।'),
  (@sid, 'si', 'කියෝතෝ මචා උයන', 'කියෝතෝ උජි හි ගල් ඇඹරුම් මචා සහ කොළ තේ රසකැවිලි.'),
  (@sid, 'bn', 'কিয়োটো মাচা গার্ডেন', 'কিয়োটোর উজি থেকে পাথরে পেষা মাচা ও মিষ্টি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Uji Matcha 40g', 'Ceremonial grade, stone-ground.', 2600, 30);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '宇治抹茶 40g', 'お点前用、石臼挽き。'), (LAST_INSERT_ID(), 'ne', 'उजी माच्चा ४० ग्राम', 'उच्च गुणस्तर, ढुंगामा पिसेको।'), (LAST_INSERT_ID(), 'si', 'උජි මචා 40g', 'උත්සව ශ්‍රේණිය, ගලෙන් ඇඹරූ.'), (LAST_INSERT_ID(), 'bn', 'উজি মাচা ৪০ গ্রাম', 'উচ্চমানের, পাথরে পেষা।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Matcha Roll Cake', 'Soft sponge with matcha cream.', 1200, 40);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '抹茶ロールケーキ', '抹茶クリームたっぷりのふわふわロール。'), (LAST_INSERT_ID(), 'ne', 'माच्चा रोल केक', 'माच्चा क्रिम भएको नरम केक।'), (LAST_INSERT_ID(), 'si', 'මචා රෝල් කේක්', 'මචා ක්‍රීම් සහිත මෘදු කේක්.'), (LAST_INSERT_ID(), 'bn', 'মাচা রোল কেক', 'মাচা ক্রিমসহ নরম কেক।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Hojicha Tea Bags (20)', 'Roasted green tea, low caffeine.', 1500, 35);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'ほうじ茶ティーバッグ（20包）', '香ばしい焙じ茶、カフェイン控えめ。'), (LAST_INSERT_ID(), 'ne', 'होजिचा टी ब्याग (२०)', 'भुटेको हरियो चिया, कम क्याफिन।'), (LAST_INSERT_ID(), 'si', 'හොජිචා තේ බෑග් (20)', 'බැදපු කොළ තේ, අඩු කැෆේන්.'), (LAST_INSERT_ID(), 'bn', 'হোজিচা টি ব্যাগ (২০টি)', 'ভাজা সবুজ চা, কম ক্যাফেইন।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Matcha Warabi Mochi', 'Jelly-like mochi with kinako.', 900, 50);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '抹茶わらび餅', 'きな粉をかけたぷるぷる食感のわらび餅。'), (LAST_INSERT_ID(), 'ne', 'माच्चा वाराबी मोची', 'किनाको छर्केको जेलीजस्तो मोची।'), (LAST_INSERT_ID(), 'si', 'මචා වරාබි මොචි', 'කිනකෝ සමඟ ජෙලි වැනි මොචි.'), (LAST_INSERT_ID(), 'bn', 'মাচা ওয়ারাবি মোচি', 'কিনাকো ছড়ানো জেলির মতো মোচি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Tea Bowl (Kiyomizu ware)', 'Handmade bowl for matcha.', 4800, 8);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '抹茶碗（清水焼）', '手づくりの抹茶碗。'), (LAST_INSERT_ID(), 'ne', 'चिया बाटा (कियोमिजु)', 'माच्चाका लागि हातले बनाएको बाटा।'), (LAST_INSERT_ID(), 'si', 'තේ බඳුන (කියෝමිසු)', 'මචා සඳහා අතින් සෑදූ බඳුන.'), (LAST_INSERT_ID(), 'bn', 'চায়ের বাটি (কিয়োমিজু)', 'মাচার জন্য হাতে তৈরি বাটি।');
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'PREMIUM'), 2980, 'KONBINI', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 4 MONTH), DATE_SUB(CURDATE(), INTERVAL 3 MONTH), DATE_SUB(NOW(), INTERVAL 4 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'PREMIUM'), 2980, 'CARD', 'VISA', '4242', DATE_SUB(CURDATE(), INTERVAL 3 MONTH), DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(NOW(), INTERVAL 3 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'PREMIUM'), 2980, 'QR', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(NOW(), INTERVAL 2 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'PREMIUM'), 2980, 'BANK', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(CURDATE(), INTERVAL 0 MONTH), DATE_SUB(NOW(), INTERVAL 1 MONTH));

-- ---------------------------------------------------------------- store 2: Naniwa Takoyaki Stand / なにわたこ焼き屋  [FREE]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner2@example.com', 'pbkdf2$210000$LoThMmDyujlObjfTq7a75g==$ubrWqbZOTASRvx/XUrdZEvF0yGI14gO8JqvFZiZk9v0=', 'Naniwa Takoyaki Owner', 'OWNER', 'ja');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('naniwa-takoyaki', 'Naniwa Takoyaki Stand', 'Osaka street food: hot takoyaki and okonomiyaki.', '06-6201-1002', 'Dotonbori, Osaka', '#ea580c', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'fresh'), (SELECT id FROM plans WHERE code = 'FREE'), NULL, NULL, DATE_SUB(NOW(), INTERVAL 194 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', 'なにわたこ焼き屋', '大阪の味！アツアツのたこ焼きとお好み焼き。'),
  (@sid, 'ne', 'नानिवा ताकोयाकी पसल', 'ओसाकाको सडक खाना: तातो ताकोयाकी र ओकोनोमियाकी।'),
  (@sid, 'si', 'නනිවා ටකෝයාකි කඩය', 'ඔසාකා වීදි ආහාර: උණු ටකෝයාකි සහ ඔකොනොමියාකි.'),
  (@sid, 'bn', 'নানিওয়া তাকোয়াকি স্টল', 'ওসাকার স্ট্রিট ফুড: গরম তাকোয়াকি ও ওকোনোমিয়াকি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Takoyaki (8 pcs)', 'Octopus balls with sauce and bonito flakes.', 600, 60);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'たこ焼き（8個）', 'ソースとかつお節のたこ焼き。'), (LAST_INSERT_ID(), 'ne', 'ताकोयाकी (८ वटा)', 'सस र बोनिटो छर्केको अक्टोपस बल।'), (LAST_INSERT_ID(), 'si', 'ටකෝයාකි (8)', 'සෝස් සහ බොනිටෝ සහිත දැල්ලෝ බෝල.'), (LAST_INSERT_ID(), 'bn', 'তাকোয়াকি (৮টি)', 'সস ও বোনিটো দেওয়া অক্টোপাস বল।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Okonomiyaki (Pork)', 'Cabbage pancake with pork.', 1100, 40);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '豚玉お好み焼き', 'キャベツたっぷり豚玉。'), (LAST_INSERT_ID(), 'ne', 'ओकोनोमियाकी (सुँगुर)', 'सुँगुरको मासु हालेको बन्दाको प्यानकेक।'), (LAST_INSERT_ID(), 'si', 'ඔකොනොමියාකි (ඌරුමස්)', 'ඌරුමස් සහිත ගෝවා පැන්කේක්.'), (LAST_INSERT_ID(), 'bn', 'ওকোনোমিয়াকি (পর্ক)', 'শূকরের মাংসসহ বাঁধাকপির প্যানকেক।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Frozen Takoyaki (30 pcs)', 'Heat in the microwave at home.', 1800, 25);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '冷凍たこ焼き（30個）', 'おうちでレンジでチン。'), (LAST_INSERT_ID(), 'ne', 'फ्रोजन ताकोयाकी (३०)', 'घरमै माइक्रोवेभमा तताउनुहोस्।'), (LAST_INSERT_ID(), 'si', 'ශීත කළ ටකෝයාකි (30)', 'ගෙදරදී මයික්‍රෝවේව් එකේ රත් කරන්න.'), (LAST_INSERT_ID(), 'bn', 'ফ্রোজেন তাকোয়াকি (৩০টি)', 'বাসায় মাইক্রোওয়েভে গরম করুন।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Special Sauce 300ml', 'Sweet and rich Osaka-style sauce.', 500, 70);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '特製ソース 300ml', '甘くてコクのある大阪風ソース。'), (LAST_INSERT_ID(), 'ne', 'विशेष सस ३०० मि.लि.', 'गुलियो र गाढा ओसाका शैलीको सस।'), (LAST_INSERT_ID(), 'si', 'විශේෂ සෝස් 300ml', 'පැණිරස හා ඝන ඔසාකා ආකාරයේ සෝස්.'), (LAST_INSERT_ID(), 'bn', 'বিশেষ সস ৩০০ মিলি', 'মিষ্টি ও ঘন ওসাকা স্টাইলের সস।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Takoyaki Pan', 'Cast iron pan for 18 balls.', 3200, 12);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'たこ焼き器', '18穴の鉄板たこ焼き器。'), (LAST_INSERT_ID(), 'ne', 'ताकोयाकी प्यान', '१८ वटा बल बन्ने फलामको प्यान।'), (LAST_INSERT_ID(), 'si', 'ටකෝයාකි තැටිය', 'බෝල 18ක් සඳහා යකඩ තැටිය.'), (LAST_INSERT_ID(), 'bn', 'তাকোয়াকি প্যান', '১৮টি বলের লোহার প্যান।');

-- ---------------------------------------------------------------- store 3: Hokkaido Milk Farm / 北海道ミルク牧場  [STANDARD]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner3@example.com', 'pbkdf2$210000$B717QTaxC6ke7rhYCbwBRQ==$rRIWT/8bjm8J2d3k50tcw8YN2jO0XEaSNLaCQ8Yl1k0=', 'Hokkaido Milk Farm Owner', 'OWNER', 'ja');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('hokkaido-milk', 'Hokkaido Milk Farm', 'Fresh milk, butter and cheese from Hokkaido farms.', '011-201-1003', 'Sapporo, Hokkaido', '#0284c7', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'fresh'), (SELECT id FROM plans WHERE code = 'STANDARD'), DATE_ADD(CURDATE(), INTERVAL 11 DAY), NULL, DATE_SUB(NOW(), INTERVAL 191 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', '北海道ミルク牧場', '北海道の牧場から新鮮な牛乳・バター・チーズ。'),
  (@sid, 'ne', 'होक्काइदो दूध फार्म', 'होक्काइदोका फार्मबाट ताजा दूध, बटर र चिज।'),
  (@sid, 'si', 'හොක්කයිඩෝ කිරි ගොවිපළ', 'හොක්කයිඩෝ ගොවිපළවලින් නැවුම් කිරි, බටර් සහ චීස්.'),
  (@sid, 'bn', 'হোক্কাইদো মিল্ক ফার্ম', 'হোক্কাইদোর খামারের তাজা দুধ, মাখন ও পনির।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Farm Milk 1L', 'Rich and creamy, low-heat pasteurized.', 450, 50);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '牧場牛乳 1L', '低温殺菌の濃厚な牛乳。'), (LAST_INSERT_ID(), 'ne', 'फार्मको दूध १ लिटर', 'कम तापमा पास्चराइज गरिएको बाक्लो दूध।'), (LAST_INSERT_ID(), 'si', 'ගොවිපළ කිරි 1L', 'අඩු උෂ්ණත්වයෙන් පැස්චරීකරණය කළ ඝන කිරි.'), (LAST_INSERT_ID(), 'bn', 'খামারের দুধ ১ লিটার', 'কম তাপে পাস্তুরিত ঘন দুধ।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Salted Butter 200g', 'Made from fresh cream.', 980, 30);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '有塩バター 200g', '生クリームから作ったバター。'), (LAST_INSERT_ID(), 'ne', 'नुनिलो बटर २०० ग्राम', 'ताजा क्रिमबाट बनेको।'), (LAST_INSERT_ID(), 'si', 'ලුණු බටර් 200g', 'නැවුම් ක්‍රීම්වලින් සාදන ලදී.'), (LAST_INSERT_ID(), 'bn', 'লবণাক্ত মাখন ২০০ গ্রাম', 'তাজা ক্রিম থেকে তৈরি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Camembert Cheese', 'Soft white cheese made on the farm.', 1600, 20);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'カマンベールチーズ', '牧場で作ったやわらかいチーズ。'), (LAST_INSERT_ID(), 'ne', 'कामेम्बेर चिज', 'फार्ममै बनाएको नरम सेतो चिज।'), (LAST_INSERT_ID(), 'si', 'කැමම්බර් චීස්', 'ගොවිපළේ සෑදූ මෘදු සුදු චීස්.'), (LAST_INSERT_ID(), 'bn', 'ক্যামেমবার্ট পনির', 'খামারে তৈরি নরম সাদা পনির।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Ice Cream Set (6)', 'Milk, melon and corn flavors.', 2400, 15);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'アイスクリームセット（6個）', 'ミルク・メロン・コーン味。'), (LAST_INSERT_ID(), 'ne', 'आइसक्रिम सेट (६)', 'दूध, खरबुजा र मकैको स्वाद।'), (LAST_INSERT_ID(), 'si', 'අයිස්ක්‍රීම් කට්ටලය (6)', 'කිරි, කොමඩු සහ බඩඉරිඟු රස.'), (LAST_INSERT_ID(), 'bn', 'আইসক্রিম সেট (৬টি)', 'দুধ, তরমুজ ও ভুট্টার স্বাদ।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Milk Jam', 'Sweet milk spread for toast.', 750, 40);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'ミルクジャム', 'トーストにぴったりのミルクジャム。'), (LAST_INSERT_ID(), 'ne', 'मिल्क ज्याम', 'टोस्टमा लगाउने गुलियो दूधको ज्याम।'), (LAST_INSERT_ID(), 'si', 'කිරි ජෑම්', 'ටෝස්ට් සඳහා පැණිරස කිරි ජෑම්.'), (LAST_INSERT_ID(), 'bn', 'মিল্ক জ্যাম', 'টোস্টের জন্য মিষ্টি দুধের জ্যাম।');
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'BANK', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 3 MONTH), DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(NOW(), INTERVAL 3 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'KONBINI', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(NOW(), INTERVAL 2 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'CARD', 'VISA', '4242', DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(CURDATE(), INTERVAL 0 MONTH), DATE_SUB(NOW(), INTERVAL 1 MONTH));

-- ---------------------------------------------------------------- store 4: Asakusa Melon Pan Bakery / 浅草メロンパン工房  [STANDARD]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner4@example.com', 'pbkdf2$210000$2k1hBQ07kDYwHO8HRaAdLg==$3zEJ5VSfa1odpXpAYq5UiDQRs0JlCBkCqecPu/F+QTw=', 'Asakusa Bakery Owner', 'OWNER', 'ja');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('asakusa-bakery', 'Asakusa Melon Pan Bakery', 'Fresh Japanese breads baked every morning in Asakusa.', '03-3201-1004', 'Asakusa, Tokyo', '#b45309', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'classic'), (SELECT id FROM plans WHERE code = 'STANDARD'), DATE_ADD(CURDATE(), INTERVAL 13 DAY), NULL, DATE_SUB(NOW(), INTERVAL 188 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', '浅草メロンパン工房', '浅草で毎朝焼き上げる日本のパン。'),
  (@sid, 'ne', 'असाकुसा मेलन पान बेकरी', 'असाकुसामा हरेक बिहान पकाइने जापानी पाउरोटी।'),
  (@sid, 'si', 'අසකුසා මෙලන් පාන් බේකරිය', 'අසකුසාහි සෑම උදෑසනකම පුළුස්සන ජපන් පාන්.'),
  (@sid, 'bn', 'আসাকুসা মেলন পান বেকারি', 'আসাকুসায় প্রতিদিন সকালে বানানো জাপানি রুটি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Melon Pan', 'Crispy cookie top, soft inside.', 280, 80);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'メロンパン', '外はサクサク、中はふんわり。'), (LAST_INSERT_ID(), 'ne', 'मेलन पान', 'माथि कुरकुरे, भित्र नरम।'), (LAST_INSERT_ID(), 'si', 'මෙලන් පාන්', 'ඉහළ කරකර, ඇතුළත මෘදු.'), (LAST_INSERT_ID(), 'bn', 'মেলন পান', 'উপরে মচমচে, ভেতরে নরম।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Curry Pan', 'Fried bread filled with curry.', 300, 60);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'カレーパン', 'カレーを包んで揚げたパン。'), (LAST_INSERT_ID(), 'ne', 'करी पान', 'करी भरेर तारेको पाउरोटी।'), (LAST_INSERT_ID(), 'si', 'කරි පාන්', 'කරි පුරවා බැදපු පාන්.'), (LAST_INSERT_ID(), 'bn', 'কারি পান', 'কারি ভরা ভাজা রুটি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Anpan', 'Sweet red bean bread.', 220, 70);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'あんパン', '甘いあんこ入りのパン。'), (LAST_INSERT_ID(), 'ne', 'आनपान', 'गुलियो रातो सिमी भरेको पाउरोटी।'), (LAST_INSERT_ID(), 'si', 'අන්පාන්', 'පැණිරස රතු බෝංචි පාන්.'), (LAST_INSERT_ID(), 'bn', 'আনপান', 'মিষ্টি লাল শিমের রুটি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Shokupan (Milk Bread)', 'Fluffy Japanese loaf.', 450, 40);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '食パン（1斤）', 'ふわふわの日本の食パン。'), (LAST_INSERT_ID(), 'ne', 'शोकुपान (दूधको पाउरोटी)', 'फुकेको नरम जापानी पाउरोटी।'), (LAST_INSERT_ID(), 'si', 'ෂොකුපාන් (කිරි පාන්)', 'මෘදු ජපන් පාන් ගෙඩිය.'), (LAST_INSERT_ID(), 'bn', 'শোকুপান (দুধের রুটি)', 'তুলতুলে জাপানি পাউরুটি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Cream Pan', 'Filled with custard cream.', 260, 60);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'クリームパン', 'カスタードクリーム入り。'), (LAST_INSERT_ID(), 'ne', 'क्रिम पान', 'कस्टर्ड क्रिम भरेको।'), (LAST_INSERT_ID(), 'si', 'ක්‍රීම් පාන්', 'කස්ටර්ඩ් ක්‍රීම් පිරවූ.'), (LAST_INSERT_ID(), 'bn', 'ক্রিম পান', 'কাস্টার্ড ক্রিম ভরা।');
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'KONBINI', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 5 MONTH), DATE_SUB(CURDATE(), INTERVAL 4 MONTH), DATE_SUB(NOW(), INTERVAL 5 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'CARD', 'VISA', '4242', DATE_SUB(CURDATE(), INTERVAL 4 MONTH), DATE_SUB(CURDATE(), INTERVAL 3 MONTH), DATE_SUB(NOW(), INTERVAL 4 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'QR', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 3 MONTH), DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(NOW(), INTERVAL 3 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'BANK', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(NOW(), INTERVAL 2 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'KONBINI', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(CURDATE(), INTERVAL 0 MONTH), DATE_SUB(NOW(), INTERVAL 1 MONTH));

-- ---------------------------------------------------------------- store 5: Kanazawa Gold Leaf Crafts / 金沢金箔工芸  [PREMIUM]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner5@example.com', 'pbkdf2$210000$lIZPXIauTzvFbAIZmm7zaQ==$uNEmodEvREZko55olOuydfqJgceHMzBC0qXBVfDjxTQ=', 'Kanazawa Gold Leaf Owner', 'OWNER', 'ja');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('kanazawa-gold', 'Kanazawa Gold Leaf Crafts', 'Traditional crafts decorated with Kanazawa gold leaf.', '076-201-1005', 'Higashi Chaya, Kanazawa', '#ca8a04', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'luxe'), (SELECT id FROM plans WHERE code = 'PREMIUM'), DATE_ADD(CURDATE(), INTERVAL 15 DAY), NULL, DATE_SUB(NOW(), INTERVAL 185 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', '金沢金箔工芸', '金沢の金箔をあしらった伝統工芸品。'),
  (@sid, 'ne', 'कानाजावा सुनपाता हस्तकला', 'कानाजावाको सुनपाताले सजाइएका परम्परागत हस्तकला।'),
  (@sid, 'si', 'කනසවා රන් පත්‍ර අත්කම්', 'කනසවා රන් පත්‍රවලින් සැරසූ සාම්ප්‍රදායික අත්කම්.'),
  (@sid, 'bn', 'কানাজাওয়া সোনার পাতার কারুশিল্প', 'কানাজাওয়ার সোনার পাতায় সাজানো ঐতিহ্যবাহী কারুশিল্প।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Gold Leaf Chopsticks', 'Lacquered chopsticks with gold leaf.', 3800, 15);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '金箔箸', '金箔をあしらった漆塗りのお箸。'), (LAST_INSERT_ID(), 'ne', 'सुनपाताको चपस्टिक', 'सुनपाता लगाएको लाह चपस्टिक।'), (LAST_INSERT_ID(), 'si', 'රන් පත්‍ර කෑම කූරු', 'රන් පත්‍ර සහිත ලාකර් කෑම කූරු.'), (LAST_INSERT_ID(), 'bn', 'সোনার পাতার চপস্টিক', 'সোনার পাতা দেওয়া গালার চপস্টিক।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Gold Sake Cup', 'Gold leaf inside a small cup.', 5500, 10);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '金箔ぐい呑み', '内側に金箔を貼った盃。'), (LAST_INSERT_ID(), 'ne', 'सुनको साके कप', 'भित्रपट्टि सुनपाता भएको सानो कप।'), (LAST_INSERT_ID(), 'si', 'රන් සාකේ කෝප්පය', 'ඇතුළත රන් පත්‍ර සහිත කුඩා කෝප්පය.'), (LAST_INSERT_ID(), 'bn', 'সোনালি সাকে কাপ', 'ভেতরে সোনার পাতা দেওয়া ছোট কাপ।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Hand Mirror', 'Small mirror with gold flower design.', 2200, 20);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '手鏡', '金の花柄の小さな手鏡。'), (LAST_INSERT_ID(), 'ne', 'हाते ऐना', 'सुनको फूल बुट्टा भएको सानो ऐना।'), (LAST_INSERT_ID(), 'si', 'අත් කැඩපත', 'රන් මල් රටා සහිත කුඩා කැඩපත.'), (LAST_INSERT_ID(), 'bn', 'হাত আয়না', 'সোনার ফুলের নকশার ছোট আয়না।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Gold Leaf Green Tea', 'Green tea with edible gold flakes.', 1300, 30);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '金箔入り緑茶', '食用金箔入りの緑茶。'), (LAST_INSERT_ID(), 'ne', 'सुनपाता भएको हरियो चिया', 'खान मिल्ने सुनका टुक्रा भएको हरियो चिया।'), (LAST_INSERT_ID(), 'si', 'රන් පත්‍ර සහිත කොළ තේ', 'ආහාරයට ගත හැකි රන් පතුරු සහිත කොළ තේ.'), (LAST_INSERT_ID(), 'bn', 'সোনার পাতার সবুজ চা', 'খাওয়ার উপযোগী সোনার টুকরাসহ সবুজ চা।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Gold Leaf Postcards (5)', 'Kanazawa scenery with gold accents.', 1800, 25);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '金箔ポストカード（5枚）', '金箔で彩った金沢の風景。'), (LAST_INSERT_ID(), 'ne', 'सुनपाता पोस्टकार्ड (५)', 'सुनले सजिएका कानाजावाका दृश्य।'), (LAST_INSERT_ID(), 'si', 'රන් පත්‍ර තැපැල්පත් (5)', 'රන් සැරසිලි සහිත කනසවා දසුන්.'), (LAST_INSERT_ID(), 'bn', 'সোনার পাতার পোস্টকার্ড (৫টি)', 'সোনায় সাজানো কানাজাওয়ার দৃশ্য।');
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'PREMIUM'), 2980, 'CARD', 'VISA', '4242', DATE_SUB(CURDATE(), INTERVAL 3 MONTH), DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(NOW(), INTERVAL 3 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'PREMIUM'), 2980, 'QR', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(NOW(), INTERVAL 2 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'PREMIUM'), 2980, 'BANK', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(CURDATE(), INTERVAL 0 MONTH), DATE_SUB(NOW(), INTERVAL 1 MONTH));

-- ---------------------------------------------------------------- store 6: Okinawa Island Market / 沖縄アイランドマーケット  [FREE]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner6@example.com', 'pbkdf2$210000$7ATngTFxLfvfCDrF1MKO8g==$oYybWx/VJdgdkcKcRJ2P+8fJtcaiLoLis2+rqwDl3v0=', 'Okinawa Island Market Owner', 'OWNER', 'ja');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('okinawa-island', 'Okinawa Island Market', 'Tropical tastes and souvenirs from Okinawa.', '098-201-1006', 'Naha, Okinawa', '#0d9488', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'fresh'), (SELECT id FROM plans WHERE code = 'FREE'), NULL, NULL, DATE_SUB(NOW(), INTERVAL 182 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', '沖縄アイランドマーケット', '沖縄の南国の味とおみやげ。'),
  (@sid, 'ne', 'ओकिनावा आइल्यान्ड मार्केट', 'ओकिनावाको उष्ण स्वाद र उपहार।'),
  (@sid, 'si', 'ඔකිනාවා දූපත් වෙළඳපොළ', 'ඔකිනාවා හි නිවර්තන රස සහ සිහිවටන.'),
  (@sid, 'bn', 'ওকিনাওয়া আইল্যান্ড মার্কেট', 'ওকিনাওয়ার গ্রীষ্মমণ্ডলীয় স্বাদ ও স্মৃতিচিহ্ন।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Brown Sugar Blocks', 'Natural Okinawan cane sugar.', 650, 50);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '黒糖', '沖縄の自然な黒糖。'), (LAST_INSERT_ID(), 'ne', 'काँचो सख्खर', 'ओकिनावाको प्राकृतिक उखुको सख्खर।'), (LAST_INSERT_ID(), 'si', 'කළු සීනි කැට', 'ඔකිනාවා ස්වාභාවික උක් සීනි.'), (LAST_INSERT_ID(), 'bn', 'কালো চিনির টুকরো', 'ওকিনাওয়ার প্রাকৃতিক আখের চিনি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Shikuwasa Juice 500ml', 'Sour citrus from Okinawa.', 980, 30);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'シークヮーサージュース 500ml', '沖縄の酸っぱい柑橘。'), (LAST_INSERT_ID(), 'ne', 'सिकुवासा जुस ५०० मि.लि.', 'ओकिनावाको अमिलो सुन्तला जात।'), (LAST_INSERT_ID(), 'si', 'ෂිකුවාසා යුෂ 500ml', 'ඔකිනාවා ඇඹුල් පැඟිරි වර්ගයකි.'), (LAST_INSERT_ID(), 'bn', 'শিকুওয়াসা জুস ৫০০ মিলি', 'ওকিনাওয়ার টক লেবুজাতীয় ফল।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Beni-imo Tart (6)', 'Purple sweet potato tarts.', 1200, 40);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '紅いもタルト（6個）', '紅いものタルト。'), (LAST_INSERT_ID(), 'ne', 'बेनी-इमो टार्ट (६)', 'बैजनी सखरखण्डको टार्ट।'), (LAST_INSERT_ID(), 'si', 'බෙනි-ඉමෝ ටාට් (6)', 'දම් පැහැති බතල ටාට්.'), (LAST_INSERT_ID(), 'bn', 'বেনি-ইমো টার্ট (৬টি)', 'বেগুনি মিষ্টি আলুর টার্ট।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Chinsuko Cookies (12)', 'Traditional Okinawan shortbread.', 700, 60);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'ちんすこう（12個）', '沖縄の伝統菓子。'), (LAST_INSERT_ID(), 'ne', 'चिन्सुको बिस्कुट (१२)', 'ओकिनावाको परम्परागत बिस्कुट।'), (LAST_INSERT_ID(), 'si', 'චින්සුකෝ බිස්කට් (12)', 'සාම්ප්‍රදායික ඔකිනාවා බිස්කට්.'), (LAST_INSERT_ID(), 'bn', 'চিনসুকো কুকিজ (১২টি)', 'ঐতিহ্যবাহী ওকিনাওয়ান বিস্কুট।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Sea Salt 200g', 'Salt from the Okinawan sea.', 550, 45);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '島マース（塩）200g', '沖縄の海の塩。'), (LAST_INSERT_ID(), 'ne', 'समुद्री नुन २०० ग्राम', 'ओकिनावाको समुद्रको नुन।'), (LAST_INSERT_ID(), 'si', 'මුහුදු ලුණු 200g', 'ඔකිනාවා මුහුදෙන් ලුණු.'), (LAST_INSERT_ID(), 'bn', 'সমুদ্রের লবণ ২০০ গ্রাম', 'ওকিনাওয়ার সমুদ্রের লবণ।');

-- ---------------------------------------------------------------- store 7: Hakata Mentaiko House / 博多明太子屋  [STANDARD]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner7@example.com', 'pbkdf2$210000$qasAij+X3c1phxoiHSUw8w==$7o8B9F2D07f+/hVESuxOlDtwfgGvcVI48IiLaT7EkjE=', 'Hakata Mentaiko House Owner', 'OWNER', 'ne');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('hakata-mentaiko', 'Hakata Mentaiko House', 'Spicy cod roe and Hakata ramen from Fukuoka.', '092-201-1007', 'Hakata, Fukuoka', '#dc2626', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'modern'), (SELECT id FROM plans WHERE code = 'STANDARD'), DATE_ADD(CURDATE(), INTERVAL 19 DAY), NULL, DATE_SUB(NOW(), INTERVAL 179 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', '博多明太子屋', '福岡の辛子明太子と博多ラーメン。'),
  (@sid, 'ne', 'हाकाता मेन्ताइको घर', 'फुकुओकाको पिरो माछाको फुल र हाकाता रामेन।'),
  (@sid, 'si', 'හකාටා මෙන්ටයිකෝ නිවස', 'ෆුකුඕකා හි සැර කොඩ් බිත්තර සහ හකාටා රාමෙන්.'),
  (@sid, 'bn', 'হাকাতা মেনতাইকো হাউস', 'ফুকুওকার ঝাল মাছের ডিম ও হাকাতা রামেন।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Spicy Mentaiko 200g', 'Classic Hakata cod roe.', 2800, 20);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '辛子明太子 200g', '定番の博多明太子。'), (LAST_INSERT_ID(), 'ne', 'पिरो मेन्ताइको २०० ग्राम', 'हाकाताको परम्परागत माछाको फुल।'), (LAST_INSERT_ID(), 'si', 'සැර මෙන්ටයිකෝ 200g', 'සම්භාව්‍ය හකාටා කොඩ් බිත්තර.'), (LAST_INSERT_ID(), 'bn', 'ঝাল মেনতাইকো ২০০ গ্রাম', 'ক্লাসিক হাকাতা মাছের ডিম।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Mentai Mayo', 'Mayonnaise with mentaiko.', 650, 40);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '明太マヨ', '明太子入りマヨネーズ。'), (LAST_INSERT_ID(), 'ne', 'मेन्ताइ मायो', 'मेन्ताइको मिसाएको मेयोनिज।'), (LAST_INSERT_ID(), 'si', 'මෙන්ටයි මයෝ', 'මෙන්ටයිකෝ සහිත මයෝනීස්.'), (LAST_INSERT_ID(), 'bn', 'মেনতাই মেয়ো', 'মেনতাইকো দেওয়া মেয়োনিজ।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Hakata Ramen Kit (3)', 'Thin noodles with tonkotsu soup.', 1600, 35);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '博多ラーメンセット（3食）', '極細麺と豚骨スープ。'), (LAST_INSERT_ID(), 'ne', 'हाकाता रामेन किट (३)', 'पातलो चाउचाउ र तोन्कोत्सु झोल।'), (LAST_INSERT_ID(), 'si', 'හකාටා රාමෙන් කට්ටලය (3)', 'තුනී නූඩ්ල්ස් සහ ටොන්කොට්සු සුප්.'), (LAST_INSERT_ID(), 'bn', 'হাকাতা রামেন কিট (৩)', 'পাতলা নুডলস ও তোনকোৎসু স্যুপ।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Mentaiko Rice Crackers', 'Crispy and a little spicy.', 800, 30);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '明太せんべい', 'サクサクでピリ辛。'), (LAST_INSERT_ID(), 'ne', 'मेन्ताइको राइस क्र्याकर', 'कुरकुरे र अलि पिरो।'), (LAST_INSERT_ID(), 'si', 'මෙන්ටයිකෝ බත් බිස්කට්', 'කරකර සහ ටිකක් සැර.'), (LAST_INSERT_ID(), 'bn', 'মেনতাইকো রাইস ক্র্যাকার', 'মচমচে ও একটু ঝাল।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Yuzu Kosho', 'Citrus and green chili paste.', 600, 50);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '柚子胡椒', '柚子と青唐辛子の調味料。'), (LAST_INSERT_ID(), 'ne', 'युजु कोशो', 'युजु र हरियो खुर्सानीको पेस्ट।'), (LAST_INSERT_ID(), 'si', 'යුසු කොෂෝ', 'යුසු සහ අමු මිරිස් පේස්ට්.'), (LAST_INSERT_ID(), 'bn', 'ইউজু কোশো', 'ইউজু ও কাঁচা মরিচের পেস্ট।');
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'KONBINI', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(NOW(), INTERVAL 2 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'CARD', 'VISA', '4242', DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(CURDATE(), INTERVAL 0 MONTH), DATE_SUB(NOW(), INTERVAL 1 MONTH));

-- ---------------------------------------------------------------- store 8: Nara Deer Souvenirs / 奈良しかみやげ  [FREE]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner8@example.com', 'pbkdf2$210000$MBlF93YRcp/ISrw68n+g7Q==$5MzvQVuw2zpeONdJUA/WDJW8/ir6Gp9tVb65arEI4vA=', 'Nara Deer Souvenirs Owner', 'OWNER', 'ja');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('nara-deer', 'Nara Deer Souvenirs', 'Cute souvenirs from Nara, the city of deer.', '0742-20-1008', 'Nara Park, Nara', '#92400e', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'classic'), (SELECT id FROM plans WHERE code = 'FREE'), NULL, NULL, DATE_SUB(NOW(), INTERVAL 176 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', '奈良しかみやげ', '鹿の街・奈良のかわいいおみやげ。'),
  (@sid, 'ne', 'नारा हरिण उपहार पसल', 'हरिणको सहर नाराका राम्रा उपहार।'),
  (@sid, 'si', 'නාරා මුව සිහිවටන', 'මුවන්ගේ නගරය වන නාරාහි සුරතල් සිහිවටන.'),
  (@sid, 'bn', 'নারা হরিণ স্মারক', 'হরিণের শহর নারার সুন্দর স্মারক।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Deer Cookies (for people)', 'Butter cookies shaped like deer.', 800, 50);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '鹿サブレ（人間用）', '鹿の形のバタークッキー。'), (LAST_INSERT_ID(), 'ne', 'हरिण बिस्कुट (मानिसका लागि)', 'हरिणको आकारको बटर बिस्कुट।'), (LAST_INSERT_ID(), 'si', 'මුව බිස්කට් (මිනිසුන්ට)', 'මුව හැඩැති බටර් බිස්කට්.'), (LAST_INSERT_ID(), 'bn', 'হরিণ কুকিজ (মানুষের জন্য)', 'হরিণের আকারের বাটার কুকিজ।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Deer Plush Toy', 'Soft toy, 20 cm.', 1500, 30);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '鹿のぬいぐるみ', 'ふわふわのぬいぐるみ、20cm。'), (LAST_INSERT_ID(), 'ne', 'हरिणको खेलौना', 'नरम खेलौना, २० से.मि.'), (LAST_INSERT_ID(), 'si', 'මුව සෙල්ලම් බෝනික්කා', 'මෘදු සෙල්ලම් බඩුව, සෙ.මී. 20.'), (LAST_INSERT_ID(), 'bn', 'হরিণের পুতুল', 'নরম খেলনা, ২০ সেমি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Kakinoha Sushi (7)', 'Sushi wrapped in persimmon leaves.', 1400, 20);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '柿の葉寿司（7個）', '柿の葉で包んだ押し寿司。'), (LAST_INSERT_ID(), 'ne', 'काकिनोहा सुशी (७)', 'हलुवाबेदको पातमा बेरेको सुशी।'), (LAST_INSERT_ID(), 'si', 'කකිනොහා සුෂි (7)', 'පර්සිමන් කොළවල ඔතා ඇති සුෂි.'), (LAST_INSERT_ID(), 'bn', 'কাকিনোহা সুশি (৭টি)', 'পার্সিমন পাতায় মোড়ানো সুশি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Narazuke Pickles', 'Vegetables pickled in sake lees.', 1100, 25);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '奈良漬', '酒粕に漬けた野菜。'), (LAST_INSERT_ID(), 'ne', 'नाराजुके अचार', 'साकेको लेदोमा राखेको तरकारीको अचार।'), (LAST_INSERT_ID(), 'si', 'නාරාසුකේ අච්චාරු', 'සාකේ රොන්මඩවල දැමූ එළවළු.'), (LAST_INSERT_ID(), 'bn', 'নারাজুকে আচার', 'সাকের তলানিতে জারানো সবজি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Nara Postcard Set (8)', 'Temples and deer of Nara.', 600, 40);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '奈良ポストカード（8枚）', '奈良のお寺と鹿。'), (LAST_INSERT_ID(), 'ne', 'नारा पोस्टकार्ड सेट (८)', 'नाराका मन्दिर र हरिण।'), (LAST_INSERT_ID(), 'si', 'නාරා තැපැල්පත් කට්ටලය (8)', 'නාරාහි පන්සල් සහ මුවන්.'), (LAST_INSERT_ID(), 'bn', 'নারা পোস্টকার্ড সেট (৮টি)', 'নারার মন্দির ও হরিণ।');

-- ---------------------------------------------------------------- store 9: Akihabara Gadget Lab / 秋葉原ガジェットラボ  [PREMIUM]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner9@example.com', 'pbkdf2$210000$HirgE3joI0vtKSQWv5Ptyw==$B/NPJCd6TKLEURGDHqlRvAIpPqS97KCE7vnpjZAxLU8=', 'Akihabara Gadget Lab Owner', 'OWNER', 'si');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('akihabara-gadget', 'Akihabara Gadget Lab', 'Useful gadgets and PC parts from Akihabara.', '03-3201-1009', 'Akihabara, Tokyo', '#7c3aed', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'modern'), (SELECT id FROM plans WHERE code = 'PREMIUM'), DATE_ADD(CURDATE(), INTERVAL 23 DAY), NULL, DATE_SUB(NOW(), INTERVAL 173 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', '秋葉原ガジェットラボ', '秋葉原の便利ガジェットとPCパーツ。'),
  (@sid, 'ne', 'अकिहाबारा ग्याजेट ल्याब', 'अकिहाबाराका उपयोगी ग्याजेट र कम्प्युटर पार्ट्स।'),
  (@sid, 'si', 'අකිහබාරා ගැජට් ලැබ්', 'අකිහබාරා හි ප්‍රයෝජනවත් ගැජට් සහ පරිගණක කොටස්.'),
  (@sid, 'bn', 'আকিহাবারা গ্যাজেট ল্যাব', 'আকিহাবারার দরকারি গ্যাজেট ও পিসি যন্ত্রাংশ।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'USB-C Cable 1m', 'Fast charging and data.', 980, 80);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'USB-Cケーブル 1m', '急速充電・データ転送対応。'), (LAST_INSERT_ID(), 'ne', 'USB-C केबल १ मिटर', 'छिटो चार्ज र डाटा।'), (LAST_INSERT_ID(), 'si', 'USB-C කේබලය 1m', 'වේගවත් ආරෝපණය සහ දත්ත.'), (LAST_INSERT_ID(), 'bn', 'USB-C কেবল ১ মিটার', 'দ্রুত চার্জ ও ডেটা।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Mobile Battery 10000mAh', 'Charge your phone 2-3 times.', 3500, 40);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'モバイルバッテリー 10000mAh', 'スマホを2〜3回充電。'), (LAST_INSERT_ID(), 'ne', 'मोबाइल ब्याट्री १००००mAh', 'फोन २-३ पटक चार्ज गर्न सकिन्छ।'), (LAST_INSERT_ID(), 'si', 'ජංගම බැටරිය 10000mAh', 'දුරකථනය 2-3 වරක් ආරෝපණය කළ හැක.'), (LAST_INSERT_ID(), 'bn', 'মোবাইল ব্যাটারি ১০০০০mAh', 'ফোন ২-৩ বার চার্জ করা যায়।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Mechanical Keyboard', 'Japanese layout, quiet switches.', 8800, 15);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'メカニカルキーボード', '日本語配列、静音スイッチ。'), (LAST_INSERT_ID(), 'ne', 'मेकानिकल किबोर्ड', 'जापानी लेआउट, शान्त स्विच।'), (LAST_INSERT_ID(), 'si', 'යාන්ත්‍රික යතුරු පුවරුව', 'ජපන් පිරිසැලසුම, නිහඬ ස්විච.'), (LAST_INSERT_ID(), 'bn', 'মেকানিক্যাল কিবোর্ড', 'জাপানি লেআউট, নীরব সুইচ।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Wireless Earbuds', 'Bluetooth, 20 hours with case.', 4200, 25);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'ワイヤレスイヤホン', 'Bluetooth、ケース込み20時間。'), (LAST_INSERT_ID(), 'ne', 'वायरलेस इयरबड', 'ब्लुटुथ, केससहित २० घण्टा।'), (LAST_INSERT_ID(), 'si', 'රැහැන් රහිත ඉයර්බඩ්', 'බ්ලූටූත්, කේස් සමඟ පැය 20.'), (LAST_INSERT_ID(), 'bn', 'ওয়্যারলেস ইয়ারবাড', 'ব্লুটুথ, কেসসহ ২০ ঘণ্টা।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Electronics Starter Kit', 'LEDs, sensors and a small board.', 5800, 10);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '電子工作スターターキット', 'LED・センサー・小型ボード入り。'), (LAST_INSERT_ID(), 'ne', 'इलेक्ट्रोनिक्स स्टार्टर किट', 'LED, सेन्सर र सानो बोर्ड।'), (LAST_INSERT_ID(), 'si', 'ඉලෙක්ට්‍රොනික ආරම්භක කට්ටලය', 'LED, සංවේදක සහ කුඩා පුවරුවක්.'), (LAST_INSERT_ID(), 'bn', 'ইলেকট্রনিক্স স্টার্টার কিট', 'LED, সেন্সর ও ছোট বোর্ড।');
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'PREMIUM'), 2980, 'QR', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(NOW(), INTERVAL 2 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'PREMIUM'), 2980, 'BANK', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(CURDATE(), INTERVAL 0 MONTH), DATE_SUB(NOW(), INTERVAL 1 MONTH));

-- ---------------------------------------------------------------- store 10: Shizuoka Wasabi & Tea / 静岡わさびとお茶  [STANDARD]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner10@example.com', 'pbkdf2$210000$BDi8Wlnl23nCVZNDBZY9nA==$BMaC3x/vjubRRzitkHKCVVJZg474HzjtT0l5c/uRFW0=', 'Shizuoka Wasabi Farm Owner', 'OWNER', 'ja');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('shizuoka-wasabi', 'Shizuoka Wasabi & Tea', 'Real wasabi and green tea from the farms of Shizuoka.', '054-201-1010', 'Izu, Shizuoka', '#15803d', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'classic'), (SELECT id FROM plans WHERE code = 'STANDARD'), DATE_ADD(CURDATE(), INTERVAL 25 DAY), NULL, DATE_SUB(NOW(), INTERVAL 170 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', '静岡わさびとお茶', '静岡の農園から本わさびと緑茶。'),
  (@sid, 'ne', 'शिजुओका वासाबी र चिया', 'शिजुओकाका खेतबाट असली वासाबी र हरियो चिया।'),
  (@sid, 'si', 'ෂිසුඕකා වසාබි සහ තේ', 'ෂිසුඕකා ගොවිපළවලින් සැබෑ වසාබි සහ කොළ තේ.'),
  (@sid, 'bn', 'শিজুওকা ওয়াসাবি ও চা', 'শিজুওকার খামারের আসল ওয়াসাবি ও সবুজ চা।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Fresh Wasabi Root', 'Grate it just before eating.', 1800, 20);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '生わさび', '食べる直前にすりおろして。'), (LAST_INSERT_ID(), 'ne', 'ताजा वासाबी जरा', 'खानुअघि मात्र कोर्नुहोस्।'), (LAST_INSERT_ID(), 'si', 'නැවුම් වසාබි මුල', 'කෑමට පෙර ගාන්න.'), (LAST_INSERT_ID(), 'bn', 'তাজা ওয়াসাবি মূল', 'খাওয়ার ঠিক আগে কুরিয়ে নিন।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Sharkskin Grater', 'Makes wasabi smooth and sweet.', 2500, 15);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '鮫皮おろし', 'わさびがなめらかに。'), (LAST_INSERT_ID(), 'ne', 'शार्क छालाको कोर्ने', 'वासाबी चिल्लो र मीठो बनाउँछ।'), (LAST_INSERT_ID(), 'si', 'මෝරු සම ගාන්නා', 'වසාබි සිනිඳු සහ මිහිරි කරයි.'), (LAST_INSERT_ID(), 'bn', 'হাঙরের চামড়ার গ্রেটার', 'ওয়াসাবি মসৃণ ও মিষ্টি করে।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Wasabi Pickles', 'Wasabi with sake lees.', 600, 40);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'わさび漬け', '酒粕とわさびの漬物。'), (LAST_INSERT_ID(), 'ne', 'वासाबी अचार', 'साकेको लेदोसँग वासाबी।'), (LAST_INSERT_ID(), 'si', 'වසාබි අච්චාරු', 'සාකේ රොන්මඩ සමඟ වසාබි.'), (LAST_INSERT_ID(), 'bn', 'ওয়াসাবি আচার', 'সাকের তলানির সাথে ওয়াসাবি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Shizuoka Sencha 100g', 'Deep-steamed green tea.', 1400, 35);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '静岡煎茶 100g', '深蒸し煎茶。'), (LAST_INSERT_ID(), 'ne', 'शिजुओका सेन्चा १०० ग्राम', 'धेरै बाफमा पकाएको हरियो चिया।'), (LAST_INSERT_ID(), 'si', 'ෂිසුඕකා සෙන්චා 100g', 'ගැඹුරින් හුමාලයෙන් පිසූ කොළ තේ.'), (LAST_INSERT_ID(), 'bn', 'শিজুওকা সেঞ্চা ১০০ গ্রাম', 'গভীর ভাপে তৈরি সবুজ চা।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Wasabi Chips', 'Potato chips with a wasabi kick.', 450, 60);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'わさびチップス', 'ツーンとくるわさび味のポテトチップス。'), (LAST_INSERT_ID(), 'ne', 'वासाबी चिप्स', 'वासाबीको पिरो स्वादको आलु चिप्स।'), (LAST_INSERT_ID(), 'si', 'වසාබි චිප්ස්', 'වසාබි සැර සහිත අර්තාපල් චිප්ස්.'), (LAST_INSERT_ID(), 'bn', 'ওয়াসাবি চিপস', 'ওয়াসাবির ঝাঁঝসহ আলুর চিপস।');
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'BANK', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 4 MONTH), DATE_SUB(CURDATE(), INTERVAL 3 MONTH), DATE_SUB(NOW(), INTERVAL 4 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'KONBINI', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 3 MONTH), DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(NOW(), INTERVAL 3 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'CARD', 'VISA', '4242', DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(NOW(), INTERVAL 2 MONTH));
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'STANDARD'), 980, 'QR', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(CURDATE(), INTERVAL 0 MONTH), DATE_SUB(NOW(), INTERVAL 1 MONTH));

-- ---------------------------------------------------------------- store 11: Miyajima Momiji Sweets / 宮島もみじ菓子処  [FREE]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner11@example.com', 'pbkdf2$210000$SiIZeHwW5Ie45wypKtrdvg==$RmHHIRw4mFZnB0pozjNrQdEqH2K80qbcGuirQfBfI6c=', 'Miyajima Momiji Sweets Owner', 'OWNER', 'bn');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('miyajima-momiji', 'Miyajima Momiji Sweets', 'Maple-leaf cakes and sweets from Miyajima island.', '0829-44-1011', 'Miyajima, Hiroshima', '#be123c', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'fresh'), (SELECT id FROM plans WHERE code = 'FREE'), NULL, NULL, DATE_SUB(NOW(), INTERVAL 167 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', '宮島もみじ菓子処', '宮島名物のもみじ饅頭とお菓子。'),
  (@sid, 'ne', 'मियाजिमा मोमिजी मिठाई', 'मियाजिमा टापुको म्यापल पात आकारको केक र मिठाई।'),
  (@sid, 'si', 'මියජිමා මොමිජි රසකැවිලි', 'මියජිමා දූපතේ මේපල් කොළ හැඩැති කේක් සහ රසකැවිලි.'),
  (@sid, 'bn', 'মিয়াজিমা মোমিজি মিষ্টি', 'মিয়াজিমা দ্বীপের ম্যাপল পাতার কেক ও মিষ্টি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Momiji Manju (10)', 'Maple-leaf cakes with red bean.', 1200, 50);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'もみじ饅頭（10個）', 'こしあん入りのもみじ饅頭。'), (LAST_INSERT_ID(), 'ne', 'मोमिजी मान्जु (१०)', 'रातो सिमी भरेको म्यापल पात केक।'), (LAST_INSERT_ID(), 'si', 'මොමිජි මංජු (10)', 'රතු බෝංචි සහිත මේපල් කොළ කේක්.'), (LAST_INSERT_ID(), 'bn', 'মোমিজি মানজু (১০টি)', 'লাল শিম ভরা ম্যাপল পাতা কেক।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Momiji Manju Mix (10)', 'Custard, chocolate and matcha.', 1300, 40);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'もみじ饅頭 詰め合わせ（10個）', 'カスタード・チョコ・抹茶。'), (LAST_INSERT_ID(), 'ne', 'मोमिजी मान्जु मिक्स (१०)', 'कस्टर्ड, चकलेट र माच्चा।'), (LAST_INSERT_ID(), 'si', 'මොමිජි මංජු මිශ්‍ර (10)', 'කස්ටර්ඩ්, චොකලට් සහ මචා.'), (LAST_INSERT_ID(), 'bn', 'মোমিজি মানজু মিক্স (১০টি)', 'কাস্টার্ড, চকলেট ও মাচা।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Fried Momiji', 'Crispy fried manju, eat it hot.', 300, 80);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '揚げもみじ', '揚げたてサクサク。'), (LAST_INSERT_ID(), 'ne', 'तारेको मोमिजी', 'कुरकुरे तारेको मान्जु, तातै खानुहोस्।'), (LAST_INSERT_ID(), 'si', 'බැදපු මොමිජි', 'කරකර බැදපු මංජු, උණුවෙන් කන්න.'), (LAST_INSERT_ID(), 'bn', 'ভাজা মোমিজি', 'মচমচে ভাজা মানজু, গরম খান।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Lemon Cake', 'Made with Hiroshima lemons.', 900, 30);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'レモンケーキ', '広島レモン使用。'), (LAST_INSERT_ID(), 'ne', 'लेमन केक', 'हिरोसिमाको कागतीबाट बनेको।'), (LAST_INSERT_ID(), 'si', 'ලෙමන් කේක්', 'හිරෝෂිමා ලෙමන් භාවිතයෙන්.'), (LAST_INSERT_ID(), 'bn', 'লেমন কেক', 'হিরোশিমার লেবু দিয়ে তৈরি।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Shamoji Spoon', 'Wooden rice paddle, a Miyajima symbol.', 700, 45);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'しゃもじ', '宮島名物の木のしゃもじ。'), (LAST_INSERT_ID(), 'ne', 'शामोजी चम्चा', 'मियाजिमाको प्रतीक, काठको भात पस्कने चम्चा।'), (LAST_INSERT_ID(), 'si', 'ෂමොජි හැන්ද', 'මියජිමා සංකේතය, ලී බත් හැන්ද.'), (LAST_INSERT_ID(), 'bn', 'শামোজি চামচ', 'মিয়াজিমার প্রতীক, কাঠের ভাতের চামচ।');

-- ---------------------------------------------------------------- store 12: Sendai Gyutan Grill / 仙台牛たん焼  [PREMIUM]
INSERT INTO users (email, password_hash, name, role, language) VALUES ('owner12@example.com', 'pbkdf2$210000$Y6M6L5HuJKeqwtx5LDEKdA==$f8TaJ9tzQAMhd9jrfaMbMpdM/cWMlhhaWATDJ9T8zHU=', 'Sendai Gyutan Grill Owner', 'OWNER', 'ja');
INSERT INTO stores (slug, name, description, phone, address, primary_color, owner_id, template_id, plan_id, plan_renews_at, custom_domain, created_at) VALUES ('sendai-gyutan', 'Sendai Gyutan Grill', 'Thick-cut grilled beef tongue, Sendai''s famous dish.', '022-201-1012', 'Sendai, Miyagi', '#991b1b', LAST_INSERT_ID(), (SELECT id FROM templates WHERE template_key = 'luxe'), (SELECT id FROM plans WHERE code = 'PREMIUM'), DATE_ADD(CURDATE(), INTERVAL 29 DAY), NULL, DATE_SUB(NOW(), INTERVAL 164 DAY));
SET @sid = LAST_INSERT_ID();
INSERT INTO store_translations (store_id, lang, name, description) VALUES
  (@sid, 'ja', '仙台牛たん焼', '仙台名物、厚切り牛たん焼き。'),
  (@sid, 'ne', 'सेन्दाई ग्युतान ग्रिल', 'सेन्दाईको प्रसिद्ध बाक्लो ग्रिल गरिएको गाईको जिब्रो।'),
  (@sid, 'si', 'සෙන්ඩයි ග්‍යුටන් ග්‍රිල්', 'සෙන්ඩයි හි ප්‍රසිද්ධ ඝන කපන ලද ග්‍රිල් කළ හරක් දිව.'),
  (@sid, 'bn', 'সেন্দাই গিউতান গ্রিল', 'সেন্দাইয়ের বিখ্যাত মোটা করে কাটা গ্রিল করা গরুর জিভ।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Gyutan Set Meal', 'Beef tongue, barley rice and oxtail soup.', 2600, 25);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '牛たん定食', '牛たん・麦飯・テールスープ。'), (LAST_INSERT_ID(), 'ne', 'ग्युतान सेट', 'गाईको जिब्रो, जौको भात र पुच्छरको सुप।'), (LAST_INSERT_ID(), 'si', 'ග්‍යුටන් කෑම කට්ටලය', 'හරක් දිව, බාර්ලි බත් සහ වලිග සුප්.'), (LAST_INSERT_ID(), 'bn', 'গিউতান সেট মিল', 'গরুর জিভ, যবের ভাত ও লেজের স্যুপ।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Frozen Gyutan 300g', 'Grill at home.', 3800, 20);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '冷凍牛たん 300g', 'おうちで焼くだけ。'), (LAST_INSERT_ID(), 'ne', 'फ्रोजन ग्युतान ३०० ग्राम', 'घरमै ग्रिल गर्नुहोस्।'), (LAST_INSERT_ID(), 'si', 'ශීත කළ ග්‍යුටන් 300g', 'ගෙදරදී ග්‍රිල් කරන්න.'), (LAST_INSERT_ID(), 'bn', 'ফ্রোজেন গিউতান ৩০০ গ্রাম', 'বাসায় গ্রিল করুন।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Oxtail Soup', 'Clear beef soup with green onion.', 900, 40);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'テールスープ', 'ねぎ入りの澄んだスープ。'), (LAST_INSERT_ID(), 'ne', 'पुच्छरको सुप', 'हरियो प्याज भएको सफा गाईको सुप।'), (LAST_INSERT_ID(), 'si', 'වලිග සුප්', 'ලූනු කොළ සහිත පැහැදිලි හරක් සුප්.'), (LAST_INSERT_ID(), 'bn', 'লেজের স্যুপ', 'পেঁয়াজকলিসহ পরিষ্কার গরুর স্যুপ।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Green Chili Miso', 'Spicy side dish for gyutan.', 500, 50);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', '南蛮味噌', '牛たんに添える辛い味噌。'), (LAST_INSERT_ID(), 'ne', 'हरियो खुर्सानी मिसो', 'ग्युतानसँग खाने पिरो मिसो।'), (LAST_INSERT_ID(), 'si', 'අමු මිරිස් මිසෝ', 'ග්‍යුටන් සමඟ කන සැර මිසෝ.'), (LAST_INSERT_ID(), 'bn', 'কাঁচা মরিচের মিসো', 'গিউতানের সাথে ঝাল মিসো।');
INSERT INTO products (store_id, name, description, price, stock) VALUES (@sid, 'Zunda Mochi (6)', 'Mochi with sweet green soybean paste.', 1100, 30);
INSERT INTO product_translations (product_id, lang, name, description) VALUES (LAST_INSERT_ID(), 'ja', 'ずんだ餅（6個）', '枝豆あんのお餅。'), (LAST_INSERT_ID(), 'ne', 'जुन्दा मोची (६)', 'गुलियो हरियो भटमासको लेप भएको मोची।'), (LAST_INSERT_ID(), 'si', 'සුන්ඩා මොචි (6)', 'පැණිරස කොළ සෝයා පේස්ට් සහිත මොචි.'), (LAST_INSERT_ID(), 'bn', 'জুন্দা মোচি (৬টি)', 'মিষ্টি সবুজ সয়াবিনের পেস্টসহ মোচি।');
INSERT INTO subscription_payments (store_id, plan_id, amount, payment_method, card_brand, card_last4, period_start, period_end, created_at) VALUES (@sid, (SELECT id FROM plans WHERE code = 'PREMIUM'), 2980, 'KONBINI', NULL, NULL, DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(CURDATE(), INTERVAL 0 MONTH), DATE_SUB(NOW(), INTERVAL 1 MONTH));

-- ---------------------------------------------------------------- customers
INSERT INTO users (email, password_hash, name, role, language) VALUES ('customer1@example.com', 'pbkdf2$210000$I3Pd7paCO7rFvhNom9gF3w==$yJFAZkC/0GGWwD8MHy6/+wS+2tXVY1L1fkZ1AiLb0nE=', 'Haruto Sato', 'CUSTOMER', 'ja');
INSERT INTO users (email, password_hash, name, role, language) VALUES ('customer2@example.com', 'pbkdf2$210000$z/LOB+P3jIzZtBxfx8HzMQ==$PiCXC3/1j9uoz8+b3x5V8+oEMp53N/J5w2R3DVw2COc=', 'Yui Suzuki', 'CUSTOMER', 'ja');
INSERT INTO users (email, password_hash, name, role, language) VALUES ('customer3@example.com', 'pbkdf2$210000$uef+NGa0+L29yieXg2TXKg==$DKhuj6+0yAkwqbZqTWSMeY++Aiu3WW+n18nkS+ke2sw=', 'Bikash Gurung', 'CUSTOMER', 'ne');
INSERT INTO users (email, password_hash, name, role, language) VALUES ('customer4@example.com', 'pbkdf2$210000$hQQifE1cHpXkqu9oN761jw==$seKodsYq0whRKo6u4+dL9gCVsFsrAP1xZuRhfk2ZfQ0=', 'Kasun Perera', 'CUSTOMER', 'si');
INSERT INTO users (email, password_hash, name, role, language) VALUES ('customer5@example.com', 'pbkdf2$210000$mWXjj3dnySTluWKXnc25mQ==$RTtYRDJ75ZwSZubJp2k35JGkQ9kXA9ssldqEGT+sjK4=', 'Farhana Akter', 'CUSTOMER', 'bn');

-- ---------------------------------------------------------------- orders (commission = total x plan rate, like a real order)
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'kyoto-matcha'), (SELECT id FROM users WHERE email = 'customer1@example.com'), 'COMPLETED', 'CARD', 5000, 3.00, 150, 'VISA', '4242', 'Haruto Sato', '1-2-3 Shinjuku, Shinjuku-ku, Tokyo', '090-1111-0001', DATE_SUB(NOW(), INTERVAL 150 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'kyoto-matcha') AND name = 'Uji Matcha 40g'), 'Uji Matcha 40g', 2600, 1),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'kyoto-matcha') AND name = 'Matcha Roll Cake'), 'Matcha Roll Cake', 1200, 2);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'kyoto-matcha'), (SELECT id FROM users WHERE email = 'customer4@example.com'), 'PENDING', 'KONBINI', 1800, 3.00, 54, NULL, NULL, 'Kasun Perera', '2-3-4 Ikebukuro, Toshima-ku, Tokyo', '090-1111-0004', DATE_SUB(NOW(), INTERVAL 120 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'kyoto-matcha') AND name = 'Matcha Warabi Mochi'), 'Matcha Warabi Mochi', 900, 2);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'naniwa-takoyaki'), (SELECT id FROM users WHERE email = 'customer2@example.com'), 'SHIPPED', 'COD', 2300, 10.00, 230, NULL, NULL, 'Yui Suzuki', '4-5-6 Umeda, Kita-ku, Osaka', '090-1111-0002', DATE_SUB(NOW(), INTERVAL 95 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'naniwa-takoyaki') AND name = 'Takoyaki (8 pcs)'), 'Takoyaki (8 pcs)', 600, 3),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'naniwa-takoyaki') AND name = 'Special Sauce 300ml'), 'Special Sauce 300ml', 500, 1);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'hokkaido-milk'), (SELECT id FROM users WHERE email = 'customer5@example.com'), 'CONFIRMED', 'BANK', 2630, 5.00, 132, NULL, NULL, 'Farhana Akter', '5-6-7 Nishi-Kasai, Edogawa-ku, Tokyo', '090-1111-0005', DATE_SUB(NOW(), INTERVAL 80 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'hokkaido-milk') AND name = 'Farm Milk 1L'), 'Farm Milk 1L', 450, 2),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'hokkaido-milk') AND name = 'Salted Butter 200g'), 'Salted Butter 200g', 980, 1),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'hokkaido-milk') AND name = 'Milk Jam'), 'Milk Jam', 750, 1);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'asakusa-bakery'), (SELECT id FROM users WHERE email = 'customer3@example.com'), 'COMPLETED', 'PICKUP', 1720, 5.00, 86, NULL, NULL, 'Bikash Gurung', '7-8-9 Shin-Okubo, Shinjuku-ku, Tokyo', '090-1111-0003', DATE_SUB(NOW(), INTERVAL 64 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'asakusa-bakery') AND name = 'Melon Pan'), 'Melon Pan', 280, 4),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'asakusa-bakery') AND name = 'Curry Pan'), 'Curry Pan', 300, 2);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'asakusa-bakery'), (SELECT id FROM users WHERE email = 'customer1@example.com'), 'PENDING', 'QR', 1230, 5.00, 62, NULL, NULL, 'Haruto Sato', '1-2-3 Shinjuku, Shinjuku-ku, Tokyo', '090-1111-0001', DATE_SUB(NOW(), INTERVAL 50 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'asakusa-bakery') AND name = 'Shokupan (Milk Bread)'), 'Shokupan (Milk Bread)', 450, 1),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'asakusa-bakery') AND name = 'Cream Pan'), 'Cream Pan', 260, 3);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'kanazawa-gold'), (SELECT id FROM users WHERE email = 'customer2@example.com'), 'SHIPPED', 'CARD', 5600, 3.00, 168, 'VISA', '4242', 'Yui Suzuki', '4-5-6 Umeda, Kita-ku, Osaka', '090-1111-0002', DATE_SUB(NOW(), INTERVAL 41 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'kanazawa-gold') AND name = 'Gold Leaf Chopsticks'), 'Gold Leaf Chopsticks', 3800, 1),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'kanazawa-gold') AND name = 'Gold Leaf Postcards (5)'), 'Gold Leaf Postcards (5)', 1800, 1);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'okinawa-island'), (SELECT id FROM users WHERE email = 'customer4@example.com'), 'CONFIRMED', 'COD', 3100, 10.00, 310, NULL, NULL, 'Kasun Perera', '2-3-4 Ikebukuro, Toshima-ku, Tokyo', '090-1111-0004', DATE_SUB(NOW(), INTERVAL 33 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'okinawa-island') AND name = 'Beni-imo Tart (6)'), 'Beni-imo Tart (6)', 1200, 2),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'okinawa-island') AND name = 'Chinsuko Cookies (12)'), 'Chinsuko Cookies (12)', 700, 1);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'hakata-mentaiko'), (SELECT id FROM users WHERE email = 'customer3@example.com'), 'PENDING', 'BANK', 4400, 5.00, 220, NULL, NULL, 'Bikash Gurung', '7-8-9 Shin-Okubo, Shinjuku-ku, Tokyo', '090-1111-0003', DATE_SUB(NOW(), INTERVAL 26 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'hakata-mentaiko') AND name = 'Spicy Mentaiko 200g'), 'Spicy Mentaiko 200g', 2800, 1),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'hakata-mentaiko') AND name = 'Hakata Ramen Kit (3)'), 'Hakata Ramen Kit (3)', 1600, 1);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'nara-deer'), (SELECT id FROM users WHERE email = 'customer5@example.com'), 'COMPLETED', 'KONBINI', 3100, 10.00, 310, NULL, NULL, 'Farhana Akter', '5-6-7 Nishi-Kasai, Edogawa-ku, Tokyo', '090-1111-0005', DATE_SUB(NOW(), INTERVAL 20 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'nara-deer') AND name = 'Deer Cookies (for people)'), 'Deer Cookies (for people)', 800, 2),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'nara-deer') AND name = 'Deer Plush Toy'), 'Deer Plush Toy', 1500, 1);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'akihabara-gadget'), (SELECT id FROM users WHERE email = 'customer4@example.com'), 'SHIPPED', 'CARD', 5460, 3.00, 164, 'JCB', '0505', 'Kasun Perera', '2-3-4 Ikebukuro, Toshima-ku, Tokyo', '090-1111-0004', DATE_SUB(NOW(), INTERVAL 15 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'akihabara-gadget') AND name = 'Mobile Battery 10000mAh'), 'Mobile Battery 10000mAh', 3500, 1),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'akihabara-gadget') AND name = 'USB-C Cable 1m'), 'USB-C Cable 1m', 980, 2);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'akihabara-gadget'), (SELECT id FROM users WHERE email = 'customer1@example.com'), 'CANCELLED', 'QR', 8800, 3.00, 264, NULL, NULL, 'Haruto Sato', '1-2-3 Shinjuku, Shinjuku-ku, Tokyo', '090-1111-0001', DATE_SUB(NOW(), INTERVAL 11 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'akihabara-gadget') AND name = 'Mechanical Keyboard'), 'Mechanical Keyboard', 8800, 1);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'shizuoka-wasabi'), (SELECT id FROM users WHERE email = 'customer2@example.com'), 'CONFIRMED', 'COD', 4300, 5.00, 215, NULL, NULL, 'Yui Suzuki', '4-5-6 Umeda, Kita-ku, Osaka', '090-1111-0002', DATE_SUB(NOW(), INTERVAL 7 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'shizuoka-wasabi') AND name = 'Fresh Wasabi Root'), 'Fresh Wasabi Root', 1800, 1),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'shizuoka-wasabi') AND name = 'Sharkskin Grater'), 'Sharkskin Grater', 2500, 1);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'miyajima-momiji'), (SELECT id FROM users WHERE email = 'customer5@example.com'), 'PENDING', 'PICKUP', 3000, 10.00, 300, NULL, NULL, 'Farhana Akter', '5-6-7 Nishi-Kasai, Edogawa-ku, Tokyo', '090-1111-0005', DATE_SUB(NOW(), INTERVAL 4 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'miyajima-momiji') AND name = 'Momiji Manju (10)'), 'Momiji Manju (10)', 1200, 1),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'miyajima-momiji') AND name = 'Lemon Cake'), 'Lemon Cake', 900, 2);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'sendai-gyutan'), (SELECT id FROM users WHERE email = 'customer3@example.com'), 'COMPLETED', 'CARD', 6300, 3.00, 189, 'MASTERCARD', '4444', 'Bikash Gurung', '7-8-9 Shin-Okubo, Shinjuku-ku, Tokyo', '090-1111-0003', DATE_SUB(NOW(), INTERVAL 2 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'sendai-gyutan') AND name = 'Gyutan Set Meal'), 'Gyutan Set Meal', 2600, 2),
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'sendai-gyutan') AND name = 'Zunda Mochi (6)'), 'Zunda Mochi (6)', 1100, 1);
INSERT INTO orders (store_id, customer_id, status, payment_method, total, commission_rate, commission, card_brand, card_last4, shipping_name, shipping_address, shipping_phone, created_at) VALUES ((SELECT id FROM stores WHERE slug = 'sendai-gyutan'), (SELECT id FROM users WHERE email = 'customer1@example.com'), 'PENDING', 'KONBINI', 3800, 3.00, 114, NULL, NULL, 'Haruto Sato', '1-2-3 Shinjuku, Shinjuku-ku, Tokyo', '090-1111-0001', DATE_SUB(NOW(), INTERVAL 0 DAY));
SET @oid = LAST_INSERT_ID();
INSERT INTO order_items (order_id, product_id, product_name, unit_price, quantity) VALUES
  (@oid, (SELECT id FROM products WHERE store_id = (SELECT id FROM stores WHERE slug = 'sendai-gyutan') AND name = 'Frozen Gyutan 300g'), 'Frozen Gyutan 300g', 3800, 1);

-- ---------------------------------------------------------------- notifications (お知らせ) and an announcement
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'kyoto-matcha' AND u.email = 'customer1@example.com') AS CHAR), CHAR(31), 'Haruto Sato', CHAR(31), '¥5,000'), '/dashboard/orders', TRUE, DATE_SUB(NOW(), INTERVAL 150 DAY) FROM stores WHERE slug = 'kyoto-matcha';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT id, 'STATUS', 'notify.status', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'kyoto-matcha' AND u.email = 'customer1@example.com') AS CHAR), CHAR(31), 'Kyoto Matcha Garden', CHAR(31), '@status.COMPLETED'), '/account', TRUE, DATE_SUB(NOW(), INTERVAL 149 DAY) FROM users WHERE email = 'customer1@example.com';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'kyoto-matcha' AND u.email = 'customer4@example.com') AS CHAR), CHAR(31), 'Kasun Perera', CHAR(31), '¥1,800'), '/dashboard/orders', TRUE, DATE_SUB(NOW(), INTERVAL 120 DAY) FROM stores WHERE slug = 'kyoto-matcha';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'naniwa-takoyaki' AND u.email = 'customer2@example.com') AS CHAR), CHAR(31), 'Yui Suzuki', CHAR(31), '¥2,300'), '/dashboard/orders', TRUE, DATE_SUB(NOW(), INTERVAL 95 DAY) FROM stores WHERE slug = 'naniwa-takoyaki';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT id, 'STATUS', 'notify.status', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'naniwa-takoyaki' AND u.email = 'customer2@example.com') AS CHAR), CHAR(31), 'Naniwa Takoyaki Stand', CHAR(31), '@status.SHIPPED'), '/account', TRUE, DATE_SUB(NOW(), INTERVAL 94 DAY) FROM users WHERE email = 'customer2@example.com';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'hokkaido-milk' AND u.email = 'customer5@example.com') AS CHAR), CHAR(31), 'Farhana Akter', CHAR(31), '¥2,630'), '/dashboard/orders', TRUE, DATE_SUB(NOW(), INTERVAL 80 DAY) FROM stores WHERE slug = 'hokkaido-milk';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT id, 'STATUS', 'notify.status', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'hokkaido-milk' AND u.email = 'customer5@example.com') AS CHAR), CHAR(31), 'Hokkaido Milk Farm', CHAR(31), '@status.CONFIRMED'), '/account', TRUE, DATE_SUB(NOW(), INTERVAL 79 DAY) FROM users WHERE email = 'customer5@example.com';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'asakusa-bakery' AND u.email = 'customer3@example.com') AS CHAR), CHAR(31), 'Bikash Gurung', CHAR(31), '¥1,720'), '/dashboard/orders', TRUE, DATE_SUB(NOW(), INTERVAL 64 DAY) FROM stores WHERE slug = 'asakusa-bakery';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT id, 'STATUS', 'notify.status', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'asakusa-bakery' AND u.email = 'customer3@example.com') AS CHAR), CHAR(31), 'Asakusa Melon Pan Bakery', CHAR(31), '@status.COMPLETED'), '/account', TRUE, DATE_SUB(NOW(), INTERVAL 63 DAY) FROM users WHERE email = 'customer3@example.com';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'asakusa-bakery' AND u.email = 'customer1@example.com') AS CHAR), CHAR(31), 'Haruto Sato', CHAR(31), '¥1,230'), '/dashboard/orders', TRUE, DATE_SUB(NOW(), INTERVAL 50 DAY) FROM stores WHERE slug = 'asakusa-bakery';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'kanazawa-gold' AND u.email = 'customer2@example.com') AS CHAR), CHAR(31), 'Yui Suzuki', CHAR(31), '¥5,600'), '/dashboard/orders', TRUE, DATE_SUB(NOW(), INTERVAL 41 DAY) FROM stores WHERE slug = 'kanazawa-gold';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT id, 'STATUS', 'notify.status', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'kanazawa-gold' AND u.email = 'customer2@example.com') AS CHAR), CHAR(31), 'Kanazawa Gold Leaf Crafts', CHAR(31), '@status.SHIPPED'), '/account', TRUE, DATE_SUB(NOW(), INTERVAL 40 DAY) FROM users WHERE email = 'customer2@example.com';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'okinawa-island' AND u.email = 'customer4@example.com') AS CHAR), CHAR(31), 'Kasun Perera', CHAR(31), '¥3,100'), '/dashboard/orders', TRUE, DATE_SUB(NOW(), INTERVAL 33 DAY) FROM stores WHERE slug = 'okinawa-island';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT id, 'STATUS', 'notify.status', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'okinawa-island' AND u.email = 'customer4@example.com') AS CHAR), CHAR(31), 'Okinawa Island Market', CHAR(31), '@status.CONFIRMED'), '/account', TRUE, DATE_SUB(NOW(), INTERVAL 32 DAY) FROM users WHERE email = 'customer4@example.com';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'hakata-mentaiko' AND u.email = 'customer3@example.com') AS CHAR), CHAR(31), 'Bikash Gurung', CHAR(31), '¥4,400'), '/dashboard/orders', TRUE, DATE_SUB(NOW(), INTERVAL 26 DAY) FROM stores WHERE slug = 'hakata-mentaiko';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'nara-deer' AND u.email = 'customer5@example.com') AS CHAR), CHAR(31), 'Farhana Akter', CHAR(31), '¥3,100'), '/dashboard/orders', TRUE, DATE_SUB(NOW(), INTERVAL 20 DAY) FROM stores WHERE slug = 'nara-deer';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT id, 'STATUS', 'notify.status', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'nara-deer' AND u.email = 'customer5@example.com') AS CHAR), CHAR(31), 'Nara Deer Souvenirs', CHAR(31), '@status.COMPLETED'), '/account', TRUE, DATE_SUB(NOW(), INTERVAL 19 DAY) FROM users WHERE email = 'customer5@example.com';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'akihabara-gadget' AND u.email = 'customer4@example.com') AS CHAR), CHAR(31), 'Kasun Perera', CHAR(31), '¥5,460'), '/dashboard/orders', FALSE, DATE_SUB(NOW(), INTERVAL 15 DAY) FROM stores WHERE slug = 'akihabara-gadget';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT id, 'STATUS', 'notify.status', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'akihabara-gadget' AND u.email = 'customer4@example.com') AS CHAR), CHAR(31), 'Akihabara Gadget Lab', CHAR(31), '@status.SHIPPED'), '/account', FALSE, DATE_SUB(NOW(), INTERVAL 14 DAY) FROM users WHERE email = 'customer4@example.com';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'akihabara-gadget' AND u.email = 'customer1@example.com') AS CHAR), CHAR(31), 'Haruto Sato', CHAR(31), '¥8,800'), '/dashboard/orders', FALSE, DATE_SUB(NOW(), INTERVAL 11 DAY) FROM stores WHERE slug = 'akihabara-gadget';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT id, 'STATUS', 'notify.status', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'akihabara-gadget' AND u.email = 'customer1@example.com') AS CHAR), CHAR(31), 'Akihabara Gadget Lab', CHAR(31), '@status.CANCELLED'), '/account', FALSE, DATE_SUB(NOW(), INTERVAL 10 DAY) FROM users WHERE email = 'customer1@example.com';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'shizuoka-wasabi' AND u.email = 'customer2@example.com') AS CHAR), CHAR(31), 'Yui Suzuki', CHAR(31), '¥4,300'), '/dashboard/orders', FALSE, DATE_SUB(NOW(), INTERVAL 7 DAY) FROM stores WHERE slug = 'shizuoka-wasabi';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT id, 'STATUS', 'notify.status', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'shizuoka-wasabi' AND u.email = 'customer2@example.com') AS CHAR), CHAR(31), 'Shizuoka Wasabi & Tea', CHAR(31), '@status.CONFIRMED'), '/account', FALSE, DATE_SUB(NOW(), INTERVAL 6 DAY) FROM users WHERE email = 'customer2@example.com';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'miyajima-momiji' AND u.email = 'customer5@example.com') AS CHAR), CHAR(31), 'Farhana Akter', CHAR(31), '¥3,000'), '/dashboard/orders', FALSE, DATE_SUB(NOW(), INTERVAL 4 DAY) FROM stores WHERE slug = 'miyajima-momiji';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'sendai-gyutan' AND u.email = 'customer3@example.com') AS CHAR), CHAR(31), 'Bikash Gurung', CHAR(31), '¥6,300'), '/dashboard/orders', FALSE, DATE_SUB(NOW(), INTERVAL 2 DAY) FROM stores WHERE slug = 'sendai-gyutan';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT id, 'STATUS', 'notify.status', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'sendai-gyutan' AND u.email = 'customer3@example.com') AS CHAR), CHAR(31), 'Sendai Gyutan Grill', CHAR(31), '@status.COMPLETED'), '/account', FALSE, DATE_SUB(NOW(), INTERVAL 1 DAY) FROM users WHERE email = 'customer3@example.com';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read, created_at) SELECT owner_id, 'ORDER', 'notify.newOrder', CONCAT(CAST((SELECT MAX(o.id) FROM orders o JOIN users u ON u.id = o.customer_id JOIN stores st ON st.id = o.store_id WHERE st.slug = 'sendai-gyutan' AND u.email = 'customer1@example.com') AS CHAR), CHAR(31), 'Haruto Sato', CHAR(31), '¥3,800'), '/dashboard/orders', FALSE, DATE_SUB(NOW(), INTERVAL 0 DAY) FROM stores WHERE slug = 'sendai-gyutan';
INSERT INTO notifications (user_id, type, message_key, args, link, is_read) SELECT owner_id, 'STOCK', 'notify.lowStock', CONCAT('Fresh Wasabi Root', CHAR(31), '3'), '/dashboard/products', FALSE FROM stores WHERE slug = 'shizuoka-wasabi';
INSERT INTO announcements (title, body, audience, sent_count) VALUES ('Welcome to WebNest / WebNestへようこそ', 'Thank you for using our platform. New premium templates (Wa, Luxe) are now available. / 新しいプレミアムテンプレート（和モダン・ラグジュアリー）が使えるようになりました。', 'ALL', (SELECT COUNT(*) FROM users WHERE role <> 'SUPER_ADMIN'));
INSERT INTO notifications (user_id, type, message_key, args, link) SELECT id, 'ANNOUNCE', 'notify.announce', CONCAT('Welcome to WebNest / WebNestへようこそ', CHAR(31), 'Thank you for using our platform. New premium templates (Wa, Luxe) are now available. / 新しいプレミアムテンプレート（和モダン・ラグジュアリー）が使えるようになりました。'), '/notifications' FROM users WHERE role <> 'SUPER_ADMIN';

-- ---------------------------------------------------------------- more sample products (v9)
-- 5 more products per store (4 for FREE stores, whose limit is 10). Added only if missing.
-- kyoto-matcha
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Matcha Latte Powder 200g', 'Just add milk for a matcha latte.', 1400, 45 FROM stores s WHERE s.slug = 'kyoto-matcha' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Matcha Latte Powder 200g');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '抹茶ラテの素 200g' AS n, '牛乳を入れるだけで抹茶ラテに。' AS d UNION ALL SELECT 'ne', 'माच्चा लाटे पाउडर २०० ग्राम', 'दूध मात्र थपे माच्चा लाटे बन्छ।' UNION ALL SELECT 'si', 'මචා ලාටේ කුඩු 200g', 'කිරි එකතු කළ විට මචා ලාටේ.' UNION ALL SELECT 'bn', 'মাচা লাতে পাউডার ২০০ গ্রাম', 'শুধু দুধ মেশালেই মাচা লাতে।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Matcha Cookies (12)', 'Crispy butter cookies with matcha.', 1000, 50 FROM stores s WHERE s.slug = 'kyoto-matcha' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Matcha Cookies (12)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '抹茶クッキー（12枚）' AS n, '抹茶入りのサクサクバタークッキー。' AS d UNION ALL SELECT 'ne', 'माच्चा कुकिज (१२)', 'माच्चा हालेको कुरकुरे बटर कुकिज।' UNION ALL SELECT 'si', 'මචා කුකීස් (12)', 'මචා සහිත හැපෙන බටර් කුකීස්.' UNION ALL SELECT 'bn', 'মাচা কুকিজ (১২টি)', 'মাচা দেওয়া মচমচে বাটার কুকিজ।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Bamboo Tea Whisk', 'Chasen for making matcha.', 2200, 20 FROM stores s WHERE s.slug = 'kyoto-matcha' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Bamboo Tea Whisk');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '茶筅（ちゃせん）' AS n, '抹茶を点てるための竹の茶筅。' AS d UNION ALL SELECT 'ne', 'बाँसको चिया मथानी', 'माच्चा बनाउने बाँसको चासेन।' UNION ALL SELECT 'si', 'උණ බම්බු තේ කලවම්කරුව', 'මචා සෑදීමට චසෙන්.' UNION ALL SELECT 'bn', 'বাঁশের চা হুইস্ক', 'মাচা বানানোর বাঁশের চাসেন।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Gyokuro Green Tea 50g', 'Sweet, rich premium green tea.', 2400, 25 FROM stores s WHERE s.slug = 'kyoto-matcha' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Gyokuro Green Tea 50g');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '玉露 50g' AS n, '甘みとコクのある高級緑茶。' AS d UNION ALL SELECT 'ne', 'ग्योकुरो हरियो चिया ५० ग्राम', 'गुलियो र गाढा उच्च गुणस्तरको हरियो चिया।' UNION ALL SELECT 'si', 'ග්‍යොකුරෝ කොළ තේ 50g', 'පැණිරස, ඝන උසස් කොළ තේ.' UNION ALL SELECT 'bn', 'গিয়োকুরো সবুজ চা ৫০ গ্রাম', 'মিষ্টি ও ঘন প্রিমিয়াম সবুজ চা।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Matcha Ice Cream (4)', 'Deep matcha flavor ice cream cups.', 1600, 30 FROM stores s WHERE s.slug = 'kyoto-matcha' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Matcha Ice Cream (4)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '抹茶アイス（4個）' AS n, '濃い抹茶味のカップアイス。' AS d UNION ALL SELECT 'ne', 'माच्चा आइसक्रिम (४)', 'गाढा माच्चा स्वादको आइसक्रिम।' UNION ALL SELECT 'si', 'මචා අයිස්ක්‍රීම් (4)', 'ගැඹුරු මචා රසැති අයිස්ක්‍රීම්.' UNION ALL SELECT 'bn', 'মাচা আইসক্রিম (৪টি)', 'গাঢ় মাচা স্বাদের আইসক্রিম।') t WHERE @pid IS NOT NULL;
-- naniwa-takoyaki
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Kushikatsu Set (10)', 'Deep-fried skewers, Osaka style.', 1500, 30 FROM stores s WHERE s.slug = 'naniwa-takoyaki' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Kushikatsu Set (10)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '串カツセット（10本）' AS n, '大阪名物の串カツ。' AS d UNION ALL SELECT 'ne', 'कुशिकात्सु सेट (१०)', 'ओसाका शैलीका तारेका सिख।' UNION ALL SELECT 'si', 'කුෂිකට්සු කට්ටලය (10)', 'ඔසාකා ආකාරයේ බැදපු කූරු.' UNION ALL SELECT 'bn', 'কুশিকাৎসু সেট (১০টি)', 'ওসাকা স্টাইলের ভাজা কাবাব।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Takoyaki Flour 500g', 'Make takoyaki easily at home.', 450, 60 FROM stores s WHERE s.slug = 'naniwa-takoyaki' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Takoyaki Flour 500g');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'たこ焼き粉 500g' AS n, 'おうちで簡単にたこ焼きが作れる。' AS d UNION ALL SELECT 'ne', 'ताकोयाकी पिठो ५०० ग्राम', 'घरमै सजिलै ताकोयाकी बनाउनुहोस्।' UNION ALL SELECT 'si', 'ටකෝයාකි පිටි 500g', 'ගෙදරදීම පහසුවෙන් ටකෝයාකි සාදන්න.' UNION ALL SELECT 'bn', 'তাকোয়াকি আটা ৫০০ গ্রাম', 'বাসায় সহজে তাকোয়াকি বানান।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Bonito Flakes 50g', 'Katsuobushi for topping.', 600, 50 FROM stores s WHERE s.slug = 'naniwa-takoyaki' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Bonito Flakes 50g');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'かつお節 50g' AS n, 'トッピング用のかつお節。' AS d UNION ALL SELECT 'ne', 'बोनिटो फ्लेक्स ५० ग्राम', 'माथि छर्कने कात्सुओबुशी।' UNION ALL SELECT 'si', 'බොනිටෝ පතුරු 50g', 'උඩින් දැමීමට කට්සුඕබුෂි.' UNION ALL SELECT 'bn', 'বোনিটো ফ্লেক্স ৫০ গ্রাম', 'উপরে ছড়ানোর কাতসুওবুশি।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Osaka Mixed Okonomiyaki', 'Pork, squid and shrimp.', 1400, 35 FROM stores s WHERE s.slug = 'naniwa-takoyaki' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Osaka Mixed Okonomiyaki');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'ミックスお好み焼き' AS n, '豚・イカ・エビ入り。' AS d UNION ALL SELECT 'ne', 'मिक्स ओकोनोमियाकी', 'सुँगुर, स्क्विड र झिंगा भएको।' UNION ALL SELECT 'si', 'මිශ්‍ර ඔකොනොමියාකි', 'ඌරුමස්, දැල්ලෝ සහ ඉස්සන් සමඟ.' UNION ALL SELECT 'bn', 'মিক্সড ওকোনোমিয়াকি', 'শূকর, স্কুইড ও চিংড়িসহ।') t WHERE @pid IS NOT NULL;
-- hokkaido-milk
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Yogurt Drink 500ml', 'Smooth drinking yogurt.', 480, 40 FROM stores s WHERE s.slug = 'hokkaido-milk' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Yogurt Drink 500ml');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'のむヨーグルト 500ml' AS n, 'なめらかな飲むヨーグルト。' AS d UNION ALL SELECT 'ne', 'पिउने दही ५०० मि.लि.', 'चिल्लो पिउने दही।' UNION ALL SELECT 'si', 'බොන යෝගට් 500ml', 'මෘදු බොන යෝගට්.' UNION ALL SELECT 'bn', 'পানীয় দই ৫০০ মিলি', 'মসৃণ পানীয় দই।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Cheesecake (Whole)', 'Baked cheesecake with farm cream cheese.', 2800, 15 FROM stores s WHERE s.slug = 'hokkaido-milk' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Cheesecake (Whole)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'チーズケーキ（ホール）' AS n, '牧場のクリームチーズを使った焼きチーズケーキ。' AS d UNION ALL SELECT 'ne', 'चिजकेक (पूरै)', 'फार्मको क्रिम चिजबाट बनेको चिजकेक।' UNION ALL SELECT 'si', 'චීස් කේක් (සම්පූර්ණ)', 'ගොවිපොළ ක්‍රීම් චීස් සහිත බේක් කළ කේක්.' UNION ALL SELECT 'bn', 'চিজকেক (পুরো)', 'খামারের ক্রিম চিজের বেকড চিজকেক।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Milk Caramels (20)', 'Soft caramels made with fresh milk.', 700, 60 FROM stores s WHERE s.slug = 'hokkaido-milk' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Milk Caramels (20)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'ミルクキャラメル（20粒）' AS n, '生乳で作ったやわらかキャラメル。' AS d UNION ALL SELECT 'ne', 'दूधको क्यारामेल (२०)', 'ताजा दूधबाट बनेको नरम क्यारामेल।' UNION ALL SELECT 'si', 'කිරි කැරමල් (20)', 'නැවුම් කිරියෙන් සෑදූ මෘදු කැරමල්.' UNION ALL SELECT 'bn', 'দুধের ক্যারামেল (২০টি)', 'তাজা দুধে তৈরি নরম ক্যারামেল।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Fresh Cream 200ml', 'For cakes and coffee.', 520, 30 FROM stores s WHERE s.slug = 'hokkaido-milk' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Fresh Cream 200ml');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '生クリーム 200ml' AS n, 'ケーキやコーヒーに。' AS d UNION ALL SELECT 'ne', 'ताजा क्रिम २०० मि.लि.', 'केक र कफीका लागि।' UNION ALL SELECT 'si', 'නැවුම් ක්‍රීම් 200ml', 'කේක් සහ කෝපි සඳහා.' UNION ALL SELECT 'bn', 'তাজা ক্রিম ২০০ মিলি', 'কেক ও কফির জন্য।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Hokkaido Corn Soup (5)', 'Sweet corn soup packs.', 900, 45 FROM stores s WHERE s.slug = 'hokkaido-milk' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Hokkaido Corn Soup (5)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '北海道コーンスープ（5袋）' AS n, '甘いとうもろこしのスープ。' AS d UNION ALL SELECT 'ne', 'होक्काइदो मकै सुप (५)', 'गुलियो मकैको सुप।' UNION ALL SELECT 'si', 'හොක්කයිඩෝ බඩඉරිඟු සුප් (5)', 'පැණිරස බඩඉරිඟු සුප්.' UNION ALL SELECT 'bn', 'হোক্কাইদো কর্ন স্যুপ (৫টি)', 'মিষ্টি ভুট্টার স্যুপ।') t WHERE @pid IS NOT NULL;
-- asakusa-bakery
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Chocolate Melon Pan', 'Melon pan with chocolate chips.', 320, 40 FROM stores s WHERE s.slug = 'asakusa-bakery' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Chocolate Melon Pan');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'チョコメロンパン' AS n, 'チョコチップ入りのメロンパン。' AS d UNION ALL SELECT 'ne', 'चकलेट मेलोन पान', 'चकलेट चिप्स भएको मेलोन पान।' UNION ALL SELECT 'si', 'චොකලට් මෙලන් පාන්', 'චොකලට් කැබලි සහිත මෙලන් පාන්.' UNION ALL SELECT 'bn', 'চকোলেট মেলন পান', 'চকোলেট চিপসহ মেলন পান।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Croissant', 'Buttery and flaky.', 250, 50 FROM stores s WHERE s.slug = 'asakusa-bakery' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Croissant');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'クロワッサン' AS n, 'バターたっぷりのサクサク生地。' AS d UNION ALL SELECT 'ne', 'क्रोइसाँ', 'धेरै बटर भएको पत्रेदार रोटी।' UNION ALL SELECT 'si', 'ක්‍රොයිසන්ට්', 'බටර් බහුල, පත්‍ර සහිත.' UNION ALL SELECT 'bn', 'ক্রোয়াসাঁ', 'মাখনে ভরা মচমচে রুটি।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Yakisoba Pan', 'Fried noodles in a soft bun.', 330, 30 FROM stores s WHERE s.slug = 'asakusa-bakery' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Yakisoba Pan');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '焼きそばパン' AS n, 'やわらかいパンに焼きそばをはさみました。' AS d UNION ALL SELECT 'ne', 'याकिसोबा पान', 'नरम पाउरोटीमा तारेको चाउचाउ।' UNION ALL SELECT 'si', 'යකිසෝබා පාන්', 'මෘදු බනිස් එකක බැදපු නූඩ්ල්ස්.' UNION ALL SELECT 'bn', 'ইয়াকিসোবা পান', 'নরম বানে ভাজা নুডলস।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Bread Rusk (Sugar)', 'Crunchy sweet rusk.', 400, 45 FROM stores s WHERE s.slug = 'asakusa-bakery' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Bread Rusk (Sugar)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'ラスク（シュガー）' AS n, 'カリカリの甘いラスク。' AS d UNION ALL SELECT 'ne', 'सुगर रस्क', 'कुरकुरे गुलियो रस्क।' UNION ALL SELECT 'si', 'සීනි රස්ක්', 'හැපෙන පැණිරස රස්ක්.' UNION ALL SELECT 'bn', 'চিনির রাস্ক', 'মচমচে মিষ্টি রাস্ক।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Melon Pan Box (6)', 'Gift box of six melon pan.', 1600, 20 FROM stores s WHERE s.slug = 'asakusa-bakery' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Melon Pan Box (6)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'メロンパン詰め合わせ（6個）' AS n, 'メロンパン6個のギフトボックス。' AS d UNION ALL SELECT 'ne', 'मेलोन पान बक्स (६)', '६ वटा मेलोन पानको उपहार बक्स।' UNION ALL SELECT 'si', 'මෙලන් පාන් පෙට්ටිය (6)', 'මෙලන් පාන් 6ක තෑගි පෙට්ටිය.' UNION ALL SELECT 'bn', 'মেলন পান বক্স (৬টি)', '৬টি মেলন পানের উপহার বাক্স।') t WHERE @pid IS NOT NULL;
-- kanazawa-gold
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Gold Leaf Hand Cream', 'Moisturizing cream with gold leaf.', 1900, 25 FROM stores s WHERE s.slug = 'kanazawa-gold' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Gold Leaf Hand Cream');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '金箔ハンドクリーム' AS n, '金箔入りの保湿クリーム。' AS d UNION ALL SELECT 'ne', 'सुनको पाताको ह्यान्ड क्रिम', 'सुनको पाता भएको मोइस्चराइजिङ क्रिम।' UNION ALL SELECT 'si', 'රන් පත්‍ර අත් ක්‍රීම්', 'රන් පත්‍ර සහිත තෙතමනය ක්‍රීම්.' UNION ALL SELECT 'bn', 'সোনার পাতার হ্যান্ড ক্রিম', 'সোনার পাতাসহ ময়েশ্চারাইজিং ক্রিম।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Gold Leaf Castella', 'Sponge cake topped with gold leaf.', 2400, 15 FROM stores s WHERE s.slug = 'kanazawa-gold' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Gold Leaf Castella');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '金箔カステラ' AS n, '金箔をのせたカステラ。' AS d UNION ALL SELECT 'ne', 'सुनको पाताको कास्तेरा', 'सुनको पाता राखेको स्पन्ज केक।' UNION ALL SELECT 'si', 'රන් පත්‍ර කැස්ටෙලා', 'රන් පත්‍ර සහිත ස්පොන්ජ් කේක්.' UNION ALL SELECT 'bn', 'সোনার পাতার কাস্তেরা', 'সোনার পাতা দেওয়া স্পঞ্জ কেক।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Lacquer Coaster Set (2)', 'Wajima-style coasters.', 3200, 12 FROM stores s WHERE s.slug = 'kanazawa-gold' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Lacquer Coaster Set (2)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '漆塗りコースター（2枚）' AS n, '輪島塗風のコースター。' AS d UNION ALL SELECT 'ne', 'लाह कोस्टर सेट (२)', 'वाजिमा शैलीका कोस्टर।' UNION ALL SELECT 'si', 'ලැකර් කෝස්ටර් කට්ටලය (2)', 'වජිමා ආකාරයේ කෝස්ටර්.' UNION ALL SELECT 'bn', 'লাক্ষা কোস্টার সেট (২টি)', 'ওয়াজিমা স্টাইলের কোস্টার।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Gold Leaf Bookmark', 'A small gift with gold leaf.', 900, 40 FROM stores s WHERE s.slug = 'kanazawa-gold' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Gold Leaf Bookmark');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '金箔しおり' AS n, '金箔を使った小さなギフト。' AS d UNION ALL SELECT 'ne', 'सुनको पाताको बुकमार्क', 'सुनको पाता भएको सानो उपहार।' UNION ALL SELECT 'si', 'රන් පත්‍ර පොත් සලකුණ', 'රන් පත්‍ර සහිත කුඩා තෑග්ගක්.' UNION ALL SELECT 'bn', 'সোনার পাতার বুকমার্ক', 'সোনার পাতার ছোট উপহার।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Kutani Ware Plate', 'Colorful hand-painted plate.', 4500, 8 FROM stores s WHERE s.slug = 'kanazawa-gold' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Kutani Ware Plate');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '九谷焼の小皿' AS n, '色あざやかな手描きの小皿。' AS d UNION ALL SELECT 'ne', 'कुतानी प्लेट', 'रंगीन हातले चित्र बनाएको प्लेट।' UNION ALL SELECT 'si', 'කුටනි පිඟාන', 'වර්ණවත් අතින් ඇඳි පිඟාන.' UNION ALL SELECT 'bn', 'কুতানি প্লেট', 'রঙিন হাতে আঁকা প্লেট।') t WHERE @pid IS NOT NULL;
-- okinawa-island
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Okinawa Soba Kit (2)', 'Noodles, soup and pork.', 1300, 30 FROM stores s WHERE s.slug = 'okinawa-island' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Okinawa Soba Kit (2)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '沖縄そばセット（2食）' AS n, '麺・スープ・豚肉入り。' AS d UNION ALL SELECT 'ne', 'ओकिनावा सोबा किट (२)', 'चाउचाउ, सुप र सुँगुरको मासु।' UNION ALL SELECT 'si', 'ඔකිනාවා සෝබා කට්ටලය (2)', 'නූඩ්ල්ස්, සුප් සහ ඌරුමස්.' UNION ALL SELECT 'bn', 'ওকিনাওয়া সোবা কিট (২টি)', 'নুডলস, স্যুপ ও শূকরের মাংস।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Goya Chips', 'Light bitter melon chips.', 500, 50 FROM stores s WHERE s.slug = 'okinawa-island' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Goya Chips');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'ゴーヤチップス' AS n, '軽い食感のゴーヤチップス。' AS d UNION ALL SELECT 'ne', 'करेला चिप्स', 'हलुका करेलाको चिप्स।' UNION ALL SELECT 'si', 'කරවිල චිප්ස්', 'සැහැල්ලු කරවිල චිප්ස්.' UNION ALL SELECT 'bn', 'করলা চিপস', 'হালকা করলার চিপস।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Pineapple Cake (6)', 'Sweet Okinawa pineapple cakes.', 1100, 35 FROM stores s WHERE s.slug = 'okinawa-island' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Pineapple Cake (6)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'パイナップルケーキ（6個）' AS n, '沖縄パイナップルの焼き菓子。' AS d UNION ALL SELECT 'ne', 'अनानास केक (६)', 'ओकिनावाको गुलियो अनानास केक।' UNION ALL SELECT 'si', 'අන්නාසි කේක් (6)', 'පැණිරස ඔකිනාවා අන්නාසි කේක්.' UNION ALL SELECT 'bn', 'আনারস কেক (৬টি)', 'ওকিনাওয়ার মিষ্টি আনারস কেক।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Shisa Mini Figure', 'Lucky guardian lion.', 1500, 20 FROM stores s WHERE s.slug = 'okinawa-island' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Shisa Mini Figure');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'シーサー置物（ミニ）' AS n, '幸運を呼ぶ守り神。' AS d UNION ALL SELECT 'ne', 'सिसा सानो मूर्ति', 'भाग्य ल्याउने रक्षक सिंह।' UNION ALL SELECT 'si', 'ෂීසා කුඩා රූපය', 'වාසනාව ගෙනෙන ආරක්ෂක සිංහයා.' UNION ALL SELECT 'bn', 'শিসা মিনি মূর্তি', 'সৌভাগ্যের রক্ষক সিংহ।') t WHERE @pid IS NOT NULL;
-- hakata-mentaiko
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Mentaiko Pasta Sauce (3)', 'Just mix with pasta.', 780, 45 FROM stores s WHERE s.slug = 'hakata-mentaiko' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Mentaiko Pasta Sauce (3)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '明太子パスタソース（3袋）' AS n, 'パスタにあえるだけ。' AS d UNION ALL SELECT 'ne', 'मेन्ताइको पास्ता सस (३)', 'पास्तामा मिसाउनुहोस् मात्र।' UNION ALL SELECT 'si', 'මෙන්ටයිකෝ පැස්ටා සෝස් (3)', 'පැස්ටා සමඟ මිශ්‍ර කරන්න පමණි.' UNION ALL SELECT 'bn', 'মেন্তাইকো পাস্তা সস (৩টি)', 'শুধু পাস্তার সাথে মেশান।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Mild Mentaiko 200g', 'Less spicy, good for kids.', 2700, 20 FROM stores s WHERE s.slug = 'hakata-mentaiko' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Mild Mentaiko 200g');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '甘口明太子 200g' AS n, '辛さ控えめで子どもにも。' AS d UNION ALL SELECT 'ne', 'कम पिरो मेन्ताइको २०० ग्राम', 'कम पिरो, बच्चालाई पनि।' UNION ALL SELECT 'si', 'අඩු සැර මෙන්ටයිකෝ 200g', 'අඩු සැර, ළමුන්ට ද සුදුසුයි.' UNION ALL SELECT 'bn', 'কম ঝাল মেন্তাইকো ২০০ গ্রাম', 'কম ঝাল, বাচ্চাদের জন্যও।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Motsunabe Kit (2)', 'Hakata hot pot with soup.', 3200, 15 FROM stores s WHERE s.slug = 'hakata-mentaiko' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Motsunabe Kit (2)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'もつ鍋セット（2人前）' AS n, 'スープ付きの博多もつ鍋。' AS d UNION ALL SELECT 'ne', 'मोत्सुनाबे किट (२)', 'सुपसहितको हाकाता हटपट।' UNION ALL SELECT 'si', 'මොට්සුනබේ කට්ටලය (2)', 'සුප් සහිත හකාටා හොට්පොට්.' UNION ALL SELECT 'bn', 'মোৎসুনাবে কিট (২ জন)', 'স্যুপসহ হাকাতা হটপট।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Mentaiko Senbei (Large)', 'Big crunchy rice cracker.', 1000, 30 FROM stores s WHERE s.slug = 'hakata-mentaiko' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Mentaiko Senbei (Large)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '明太子せんべい（大）' AS n, '大きくてパリパリのせんべい。' AS d UNION ALL SELECT 'ne', 'मेन्ताइको सेन्बेई (ठूलो)', 'ठूलो कुरकुरे चामलको बिस्कुट।' UNION ALL SELECT 'si', 'මෙන්ටයිකෝ සෙන්බෙයි (විශාල)', 'විශාල හැපෙන බත් බිස්කට්.' UNION ALL SELECT 'bn', 'মেন্তাইকো সেনবেই (বড়)', 'বড় মচমচে চালের বিস্কুট।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Hakata Tonkotsu Ramen (5)', 'Creamy pork bone soup ramen.', 2000, 25 FROM stores s WHERE s.slug = 'hakata-mentaiko' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Hakata Tonkotsu Ramen (5)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '博多とんこつラーメン（5食）' AS n, '濃厚な豚骨スープのラーメン。' AS d UNION ALL SELECT 'ne', 'हाकाता तोन्कोत्सु रामेन (५)', 'गाढा सुँगुर हड्डीको सुप रामेन।' UNION ALL SELECT 'si', 'හකාටා ටොන්කොට්සු රාමෙන් (5)', 'ඝන ඌරු ඇට සුප් රාමෙන්.' UNION ALL SELECT 'bn', 'হাকাতা তনকোৎসু রামেন (৫টি)', 'ঘন শূকরের হাড়ের স্যুপ রামেন।') t WHERE @pid IS NOT NULL;
-- nara-deer
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Deer Keychain', 'Cute deer keychain.', 600, 60 FROM stores s WHERE s.slug = 'nara-deer' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Deer Keychain');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '鹿のキーホルダー' AS n, 'かわいい鹿のキーホルダー。' AS d UNION ALL SELECT 'ne', 'मृगको किचेन', 'राम्रो मृगको किचेन।' UNION ALL SELECT 'si', 'මුවා යතුරු පටිය', 'ලස්සන මුවා යතුරු පටිය.' UNION ALL SELECT 'bn', 'হরিণের কিচেইন', 'সুন্দর হরিণের কিচেইন।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Nara Kaki Leaf Tea', 'Persimmon leaf tea, no caffeine.', 900, 30 FROM stores s WHERE s.slug = 'nara-deer' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Nara Kaki Leaf Tea');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '柿の葉茶' AS n, 'カフェインなしの柿の葉茶。' AS d UNION ALL SELECT 'ne', 'हलुवाबेदको पातको चिया', 'क्याफिन नभएको चिया।' UNION ALL SELECT 'si', 'කකි කොළ තේ', 'කැෆේන් නැති කකි කොළ තේ.' UNION ALL SELECT 'bn', 'পার্সিমন পাতার চা', 'ক্যাফেইনমুক্ত চা।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Great Buddha Cookies (10)', 'Cookies shaped like the Great Buddha.', 1000, 40 FROM stores s WHERE s.slug = 'nara-deer' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Great Buddha Cookies (10)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '大仏クッキー（10枚）' AS n, '大仏の形のクッキー。' AS d UNION ALL SELECT 'ne', 'महाबुद्ध कुकिज (१०)', 'महाबुद्धको आकारका कुकिज।' UNION ALL SELECT 'si', 'මහා බුදු කුකීස් (10)', 'මහා බුදු පිළිමයේ හැඩැති කුකීස්.' UNION ALL SELECT 'bn', 'মহাবুদ্ধ কুকিজ (১০টি)', 'মহাবুদ্ধের আকৃতির কুকিজ।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Deer Tenugui Towel', 'Cotton hand towel with deer pattern.', 1200, 25 FROM stores s WHERE s.slug = 'nara-deer' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Deer Tenugui Towel');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '鹿柄の手ぬぐい' AS n, '鹿の柄の綿の手ぬぐい。' AS d UNION ALL SELECT 'ne', 'मृग बुट्टाको तेनुगुई', 'मृगको बुट्टा भएको सुती रुमाल।' UNION ALL SELECT 'si', 'මුවා රටා තෙනුගුයි තුවාය', 'මුවා රටා සහිත කපු තුවාය.' UNION ALL SELECT 'bn', 'হরিণ নকশার তেনুগুই', 'হরিণের নকশার সুতির তোয়ালে।') t WHERE @pid IS NOT NULL;
-- akihabara-gadget
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Phone Stand', 'Adjustable aluminum stand.', 1500, 40 FROM stores s WHERE s.slug = 'akihabara-gadget' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Phone Stand');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'スマホスタンド' AS n, '角度を変えられるアルミのスタンド。' AS d UNION ALL SELECT 'ne', 'फोन स्ट्यान्ड', 'कोण मिलाउन मिल्ने एल्युमिनियम स्ट्यान्ड।' UNION ALL SELECT 'si', 'දුරකථන ස්ථාවරය', 'සකස් කළ හැකි ඇලුමිනියම් ස්ථාවරය.' UNION ALL SELECT 'bn', 'ফোন স্ট্যান্ড', 'কোণ বদলানো যায় এমন অ্যালুমিনিয়াম স্ট্যান্ড।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'USB Hub 4 Ports', 'USB-C to 4 USB-A ports.', 2200, 30 FROM stores s WHERE s.slug = 'akihabara-gadget' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'USB Hub 4 Ports');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'USBハブ 4ポート' AS n, 'USB-C から USB-A 4ポート。' AS d UNION ALL SELECT 'ne', 'USB हब ४ पोर्ट', 'USB-C बाट ४ वटा USB-A पोर्ट।' UNION ALL SELECT 'si', 'USB හබ් පෝට් 4', 'USB-C සිට USB-A පෝට් 4ට.' UNION ALL SELECT 'bn', 'USB হাব ৪ পোর্ট', 'USB-C থেকে ৪টি USB-A পোর্ট।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Wireless Mouse', 'Quiet clicks, long battery life.', 2600, 35 FROM stores s WHERE s.slug = 'akihabara-gadget' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Wireless Mouse');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'ワイヤレスマウス' AS n, '静かなクリック、電池長持ち。' AS d UNION ALL SELECT 'ne', 'वायरलेस माउस', 'आवाज कम, ब्याट्री लामो चल्ने।' UNION ALL SELECT 'si', 'රැහැන් රහිත මූසිකය', 'නිහඬ ක්ලික්, දිගු බැටරි ආයුෂ.' UNION ALL SELECT 'bn', 'ওয়্যারলেস মাউস', 'শব্দহীন ক্লিক, দীর্ঘ ব্যাটারি।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'LED Desk Lamp', 'Three brightness levels.', 3900, 18 FROM stores s WHERE s.slug = 'akihabara-gadget' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'LED Desk Lamp');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'LEDデスクライト' AS n, '明るさ3段階。' AS d UNION ALL SELECT 'ne', 'LED डेस्क बत्ती', 'तीन तहको उज्यालो।' UNION ALL SELECT 'si', 'LED මේස ලාම්පුව', 'දීප්තිය මට්ටම් 3ක්.' UNION ALL SELECT 'bn', 'LED ডেস্ক ল্যাম্প', 'তিন মাত্রার আলো।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Raspberry Pi Case', 'Case with cooling fan.', 1800, 25 FROM stores s WHERE s.slug = 'akihabara-gadget' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Raspberry Pi Case');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'ラズベリーパイ用ケース' AS n, '冷却ファン付きのケース。' AS d UNION ALL SELECT 'ne', 'रास्पबेरी पाई केस', 'चिसो पार्ने पंखा भएको केस।' UNION ALL SELECT 'si', 'රාස්ප්බෙරි පයි කවරය', 'සිසිලන පංකාව සහිත කවරය.' UNION ALL SELECT 'bn', 'রাস্পবেরি পাই কেস', 'ঠান্ডা করার ফ্যানসহ কেস।') t WHERE @pid IS NOT NULL;
-- shizuoka-wasabi
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Wasabi Salad Dressing', 'Fresh and spicy dressing.', 700, 40 FROM stores s WHERE s.slug = 'shizuoka-wasabi' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Wasabi Salad Dressing');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'わさびドレッシング' AS n, 'さわやかでピリッとしたドレッシング。' AS d UNION ALL SELECT 'ne', 'वासाबी सलाद ड्रेसिङ', 'ताजा र पिरो ड्रेसिङ।' UNION ALL SELECT 'si', 'වසාබි සලාද ඩ්‍රෙසිං', 'නැවුම් හා සැර ඩ්‍රෙසිං.' UNION ALL SELECT 'bn', 'ওয়াসাবি সালাদ ড্রেসিং', 'তাজা ও ঝাল ড্রেসিং।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Genmaicha 200g', 'Green tea with roasted rice.', 900, 45 FROM stores s WHERE s.slug = 'shizuoka-wasabi' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Genmaicha 200g');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '玄米茶 200g' AS n, '香ばしい玄米入りの緑茶。' AS d UNION ALL SELECT 'ne', 'गेन्माइचा २०० ग्राम', 'भुटेको चामल मिसाएको हरियो चिया।' UNION ALL SELECT 'si', 'ගෙන්මයිචා 200g', 'බැදපු සහල් සහිත කොළ තේ.' UNION ALL SELECT 'bn', 'গেনমাইচা ২০০ গ্রাম', 'ভাজা চালসহ সবুজ চা।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Wasabi Chocolate Bites', 'Sweet and a little spicy.', 800, 50 FROM stores s WHERE s.slug = 'shizuoka-wasabi' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Wasabi Chocolate Bites');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'わさびチョコ菓子' AS n, '甘くて少しピリッとするお菓子。' AS d UNION ALL SELECT 'ne', 'वासाबी चकलेट बाइट्स', 'गुलियो र अलिकति पिरो।' UNION ALL SELECT 'si', 'වසාබි චොකලට් කෑලි', 'පැණිරස හා ටිකක් සැරයි.' UNION ALL SELECT 'bn', 'ওয়াসাবি চকোলেট বাইটস', 'মিষ্টি ও একটু ঝাল।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Tea Cup Set (2)', 'Simple ceramic cups for green tea.', 2600, 15 FROM stores s WHERE s.slug = 'shizuoka-wasabi' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Tea Cup Set (2)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '湯のみセット（2個）' AS n, '緑茶用のシンプルな湯のみ。' AS d UNION ALL SELECT 'ne', 'चिया कप सेट (२)', 'हरियो चियाका लागि सरल कप।' UNION ALL SELECT 'si', 'තේ කෝප්ප කට්ටලය (2)', 'කොළ තේ සඳහා සරල කෝප්ප.' UNION ALL SELECT 'bn', 'চায়ের কাপ সেট (২টি)', 'সবুজ চায়ের জন্য সাধারণ কাপ।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Wasabi Salt 50g', 'Salt mixed with real wasabi.', 650, 35 FROM stores s WHERE s.slug = 'shizuoka-wasabi' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Wasabi Salt 50g');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'わさび塩 50g' AS n, '本わさびを混ぜた塩。' AS d UNION ALL SELECT 'ne', 'वासाबी नुन ५० ग्राम', 'असली वासाबी मिसाएको नुन।' UNION ALL SELECT 'si', 'වසාබි ලුණු 50g', 'සැබෑ වසාබි මිශ්‍ර ලුණු.' UNION ALL SELECT 'bn', 'ওয়াসাবি লবণ ৫০ গ্রাম', 'আসল ওয়াসাবি মেশানো লবণ।') t WHERE @pid IS NOT NULL;
-- miyajima-momiji
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Momiji Manju (Matcha) (10)', 'Maple cakes with matcha bean paste.', 1300, 30 FROM stores s WHERE s.slug = 'miyajima-momiji' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Momiji Manju (Matcha) (10)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'もみじ饅頭 抹茶（10個）' AS n, '抹茶あん入りのもみじ饅頭。' AS d UNION ALL SELECT 'ne', 'मोमिजी मान्जु माच्चा (१०)', 'माच्चा बीन पेस्ट भएको मेपल केक।' UNION ALL SELECT 'si', 'මොමිජි මන්ජු මචා (10)', 'මචා බෝංචි පේස්ට් සහිත කේක්.' UNION ALL SELECT 'bn', 'মোমিজি মানজু মাচা (১০টি)', 'মাচা বিনপেস্টসহ ম্যাপল কেক।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Anago Rice Crackers', 'Senbei with grilled eel flavor.', 900, 35 FROM stores s WHERE s.slug = 'miyajima-momiji' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Anago Rice Crackers');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'あなごせんべい' AS n, '焼きあなご風味のせんべい。' AS d UNION ALL SELECT 'ne', 'आनागो चामलको बिस्कुट', 'पोलेको इल माछाको स्वाद।' UNION ALL SELECT 'si', 'අනගෝ බත් බිස්කට්', 'පුළුස්සන ලද ආඳා රසය.' UNION ALL SELECT 'bn', 'আনাগো চালের বিস্কুট', 'ভাজা বাইন মাছের স্বাদ।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Torii Gate Magnet', 'Souvenir magnet of the floating torii.', 500, 60 FROM stores s WHERE s.slug = 'miyajima-momiji' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Torii Gate Magnet');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '大鳥居マグネット' AS n, '海に浮かぶ大鳥居のマグネット。' AS d UNION ALL SELECT 'ne', 'तोरी गेट म्याग्नेट', 'पानीमा तैरिने तोरीको चुम्बक।' UNION ALL SELECT 'si', 'ටොරී දොරටු චුම්බකය', 'පාවෙන ටොරී දොරටුවේ චුම්බකය.' UNION ALL SELECT 'bn', 'তোরি গেট ম্যাগনেট', 'ভাসমান তোরির চুম্বক।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Oyster Sauce 150ml', 'Made with Hiroshima oysters.', 800, 30 FROM stores s WHERE s.slug = 'miyajima-momiji' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Oyster Sauce 150ml');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, 'かきソース 150ml' AS n, '広島の牡蠣を使ったソース。' AS d UNION ALL SELECT 'ne', 'अयस्टर सस १५० मि.लि.', 'हिरोशिमाको अयस्टरबाट बनेको।' UNION ALL SELECT 'si', 'බෙල්ලන් සෝස් 150ml', 'හිරෝෂිමා බෙල්ලන්ගෙන් සෑදූ.' UNION ALL SELECT 'bn', 'ঝিনুক সস ১৫০ মিলি', 'হিরোশিমার ঝিনুক দিয়ে তৈরি।') t WHERE @pid IS NOT NULL;
-- sendai-gyutan
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Gyutan Curry (2)', 'Retort curry with beef tongue.', 1200, 40 FROM stores s WHERE s.slug = 'sendai-gyutan' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Gyutan Curry (2)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '牛たんカレー（2食）' AS n, '牛たん入りのレトルトカレー。' AS d UNION ALL SELECT 'ne', 'ग्युतान करी (२)', 'गाईको जिब्रो हालेको तयारी करी।' UNION ALL SELECT 'si', 'ග්‍යුටාන් කරි (2)', 'හරක් දිව සහිත සූදානම් කරි.' UNION ALL SELECT 'bn', 'গিউতান কারি (২টি)', 'গরুর জিভসহ রেডি কারি।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Sasa Kamaboko (5)', 'Fish cakes shaped like bamboo leaves.', 1000, 35 FROM stores s WHERE s.slug = 'sendai-gyutan' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Sasa Kamaboko (5)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '笹かまぼこ（5枚）' AS n, '笹の葉の形のかまぼこ。' AS d UNION ALL SELECT 'ne', 'सासा कामाबोको (५)', 'बाँसको पातको आकारको माछाको केक।' UNION ALL SELECT 'si', 'සාසා කමබොකෝ (5)', 'උණ කොළ හැඩැති මාළු කේක්.' UNION ALL SELECT 'bn', 'সাসা কামাবোকো (৫টি)', 'বাঁশপাতার আকারের মাছের কেক।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Hagi no Tsuki (6)', 'Soft sponge cake with custard.', 1400, 25 FROM stores s WHERE s.slug = 'sendai-gyutan' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Hagi no Tsuki (6)');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '萩の月（6個）' AS n, 'カスタード入りのふんわりケーキ。' AS d UNION ALL SELECT 'ne', 'हागि नो त्सुकी (६)', 'कस्टर्ड भएको नरम केक।' UNION ALL SELECT 'si', 'හගි නො ට්සුකි (6)', 'කස්ටර්ඩ් සහිත මෘදු කේක්.' UNION ALL SELECT 'bn', 'হাগি নো ৎসুকি (৬টি)', 'কাস্টার্ডসহ নরম কেক।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Gyutan Jerky', 'Smoked beef tongue snack.', 900, 30 FROM stores s WHERE s.slug = 'sendai-gyutan' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Gyutan Jerky');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '牛たんジャーキー' AS n, 'いぶした牛たんのおつまみ。' AS d UNION ALL SELECT 'ne', 'ग्युतान जर्की', 'धुवाँमा पकाएको गाईको जिब्रोको खाजा।' UNION ALL SELECT 'si', 'ග්‍යුටාන් ජර්කි', 'දුම් ගැසූ හරක් දිව කෑම.' UNION ALL SELECT 'bn', 'গিউতান জার্কি', 'ধোঁয়ায় রান্না গরুর জিভের স্ন্যাক।') t WHERE @pid IS NOT NULL;
INSERT INTO products (store_id, name, description, price, stock) SELECT s.id, 'Date Masamune Sake Cup', 'Glass cup with a samurai design.', 1600, 20 FROM stores s WHERE s.slug = 'sendai-gyutan' AND NOT EXISTS (SELECT 1 FROM products p WHERE p.store_id = s.id AND p.name = 'Date Masamune Sake Cup');
SET @pid = IF(ROW_COUNT() > 0, LAST_INSERT_ID(), NULL);
INSERT INTO product_translations (product_id, lang, name, description) SELECT @pid, t.l, t.n, t.d FROM (SELECT 'ja' AS l, '伊達政宗のぐい呑み' AS n, '武将デザインのガラスのおちょこ。' AS d UNION ALL SELECT 'ne', 'दाते मासामुने साके कप', 'समुराई डिजाइनको गिलास कप।' UNION ALL SELECT 'si', 'ඩාටේ මසමුනේ සාකේ කෝප්පය', 'සමුරායි මෝස්තරය සහිත වීදුරු කෝප්පය.' UNION ALL SELECT 'bn', 'দাতে মাসামুনে সাকে কাপ', 'সামুরাই নকশার কাচের কাপ।') t WHERE @pid IS NOT NULL;

-- ---------------------------------------------------------------- customers -> members of one store
-- 店舗ごとの会員 (members per store): every customer belongs to ONE store.
-- a) a customer becomes a member of the store of their FIRST order
--    (customers without orders: the first store)
UPDATE users u
SET u.store_id = COALESCE(
      (SELECT o.store_id FROM orders o WHERE o.customer_id = u.id ORDER BY o.created_at, o.id LIMIT 1),
      (SELECT MIN(s.id) FROM stores s))
WHERE u.role = 'CUSTOMER' AND u.store_id IS NULL;

-- b) for every OTHER store they ordered from, a separate member account with the same
--    email, name and password is made (same email in two stores = two accounts)
INSERT INTO users (email, password_hash, name, role, is_active, language, email_notify, email_verified, created_at, store_id)
SELECT DISTINCT u.email, u.password_hash, u.name, 'CUSTOMER', u.is_active, u.language, u.email_notify, u.email_verified,
       u.created_at, o.store_id
FROM orders o JOIN users u ON u.id = o.customer_id
WHERE u.role = 'CUSTOMER' AND o.store_id <> u.store_id;

-- c) those orders, reviews and wishlist rows move to the member account of the right store
UPDATE orders o
  JOIN users old ON old.id = o.customer_id
  JOIN users n ON n.email = old.email AND n.store_id = o.store_id AND n.role = 'CUSTOMER'
SET o.customer_id = n.id
WHERE old.role = 'CUSTOMER' AND o.store_id <> old.store_id;

UPDATE reviews r
  JOIN users old ON old.id = r.customer_id
  JOIN users n ON n.email = old.email AND n.store_id = r.store_id AND n.role = 'CUSTOMER'
SET r.customer_id = n.id
WHERE r.store_id <> old.store_id;
DELETE r FROM reviews r JOIN users u ON u.id = r.customer_id WHERE r.store_id <> u.store_id;

UPDATE wishlists w
  JOIN products p ON p.id = w.product_id
  JOIN users old ON old.id = w.customer_id
  JOIN users n ON n.email = old.email AND n.store_id = p.store_id AND n.role = 'CUSTOMER'
SET w.customer_id = n.id
WHERE p.store_id <> old.store_id;
DELETE w FROM wishlists w JOIN products p ON p.id = w.product_id JOIN users u ON u.id = w.customer_id
WHERE p.store_id <> u.store_id;

-- ---------------------------------------------------------------- v7 sample data
-- price before discount = total (these sample orders used no coupon)
UPDATE orders SET subtotal = total;

-- order progress history (注文状況) that matches each order's status
INSERT INTO order_status_history (order_id, status, changed_by, changed_at)
  SELECT id, 'PENDING', 'CUSTOMER', created_at FROM orders;
INSERT INTO order_status_history (order_id, status, changed_by, changed_at)
  SELECT id, 'CONFIRMED', 'OWNER', DATE_ADD(created_at, INTERVAL 3 HOUR) FROM orders WHERE status IN ('CONFIRMED', 'SHIPPED', 'COMPLETED');
INSERT INTO order_status_history (order_id, status, changed_by, changed_at)
  SELECT id, 'SHIPPED', 'OWNER', DATE_ADD(created_at, INTERVAL 1 DAY) FROM orders WHERE status IN ('SHIPPED', 'COMPLETED');
INSERT INTO order_status_history (order_id, status, changed_by, changed_at)
  SELECT id, 'COMPLETED', 'OWNER', DATE_ADD(created_at, INTERVAL 3 DAY) FROM orders WHERE status = 'COMPLETED';
INSERT INTO order_status_history (order_id, status, changed_by, changed_at)
  SELECT id, 'CANCELLED', 'OWNER', DATE_ADD(created_at, INTERVAL 2 HOUR) FROM orders WHERE status = 'CANCELLED';
UPDATE orders SET tracking_no = CONCAT('JP', LPAD(id, 10, '0')) WHERE status IN ('SHIPPED', 'COMPLETED');

-- coupons: every store has WELCOME10, two stores also have a spring sale, one example is already expired
INSERT INTO coupons (store_id, code, percent_off, min_total, max_uses, expires_at)
  SELECT id, 'WELCOME10', 10, 0, NULL, NULL FROM stores;
INSERT INTO coupons (store_id, code, percent_off, min_total, max_uses, expires_at)
  SELECT id, 'SPRING20', 20, 3000, 50, DATE_ADD(CURDATE(), INTERVAL 60 DAY) FROM stores WHERE slug IN ('kyoto-matcha', 'hokkaido-milk');
INSERT INTO coupons (store_id, code, percent_off, min_total, max_uses, expires_at, used_count)
  SELECT id, 'SUMMER15', 15, 0, 100, DATE_SUB(CURDATE(), INTERVAL 10 DAY), 12 FROM stores WHERE slug = 'kyoto-matcha';

-- reviews from customers who received the products (shipped / completed orders)
INSERT IGNORE INTO reviews (product_id, store_id, customer_id, rating, comment, created_at)
  SELECT i.product_id, o.store_id, o.customer_id, 3 + MOD(i.product_id + o.customer_id, 3),
         CASE MOD(i.product_id + o.customer_id, 3)
           WHEN 2 THEN 'とても良かったです！また注文します。'
           WHEN 1 THEN 'Good quality and fast delivery. Thank you!'
           ELSE '丁寧に梱包されていました。少し高いけど満足です。' END,
         DATE_ADD(o.created_at, INTERVAL 5 DAY)
  FROM orders o JOIN order_items i ON i.order_id = o.id
  WHERE o.status IN ('SHIPPED', 'COMPLETED') AND i.product_id IS NOT NULL;
UPDATE reviews SET reply = 'ご購入ありがとうございました！またのご利用をお待ちしております。' WHERE rating = 5 ORDER BY id LIMIT 3;

-- wishlist (お気に入り): every member account of customer1 saved the first product of its store
INSERT INTO wishlists (customer_id, product_id)
  SELECT u.id, (SELECT MIN(p.id) FROM products p WHERE p.store_id = u.store_id)
  FROM users u WHERE u.email = 'customer1@example.com';

-- the two new free templates are used by two sample stores
UPDATE stores SET template_id = (SELECT id FROM templates WHERE template_key = 'cafe') WHERE slug = 'asakusa-bakery';
UPDATE stores SET template_id = (SELECT id FROM templates WHERE template_key = 'pop')  WHERE slug = 'nara-deer';

-- a few audit log lines (操作ログ) so the admin page is not empty
INSERT INTO audit_logs (actor_id, actor_email, action, detail, ip, created_at) VALUES
  (NULL, 'unknown@example.com', 'LOGIN_FAIL', 'wrong email or password', '192.168.0.23', DATE_SUB(NOW(), INTERVAL 2 DAY)),
  ((SELECT id FROM users WHERE email = 'cartn040@gmail.com'), 'cartn040@gmail.com', 'ADMIN_LOGIN', 'password + email code', '127.0.0.1', DATE_SUB(NOW(), INTERVAL 1 DAY)),
  ((SELECT id FROM users WHERE email = 'customer1@example.com' ORDER BY id LIMIT 1), 'customer1@example.com', 'LOGIN', 'CUSTOMER @kyoto-matcha', '127.0.0.1', DATE_SUB(NOW(), INTERVAL 5 HOUR));

-- sample accounts are already confirmed (no confirmation code needed)
UPDATE users SET email_verified = TRUE;

COMMIT;

SELECT 'WebNest database is ready.' AS result, (SELECT COUNT(*) FROM stores) AS stores, (SELECT COUNT(*) FROM products) AS products, (SELECT COUNT(*) FROM orders) AS orders, (SELECT SUM(commission) FROM orders WHERE status <> 'CANCELLED') AS commission_yen, (SELECT SUM(amount) FROM subscription_payments) AS plan_fees_yen, (SELECT COUNT(*) FROM reviews) AS reviews, (SELECT COUNT(*) FROM coupons) AS coupons;
