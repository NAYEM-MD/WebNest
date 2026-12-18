# WebNest database setup

## Prerequisites

- MySQL 8.0 running locally (or reachable from your machine)
- A MySQL user that can create/drop databases for local development (for example `root`)

## Create the database and load the schema

`files/webnest_all.sql` is the team's all-in-one setup script. It drops and recreates the `webnest` database, creates all tables, and inserts the team's demo data (plans, templates, users, stores, products, and more).

> **Warning:** because it starts with `DROP DATABASE IF EXISTS webnest;`, re-running it deletes all local WebNest data. Only run it against a local/development database.

```bash
mysql -u root -p < files/webnest_all.sql
```

## Optional extra demo seed

`db/seed.sql` adds one more clearly-marked demo admin, shop owner, shop (`demo-seed-store`), and three products. It is safe to re-run — inserts are guarded so duplicates are not created. The password hashes in it are placeholders and will not log in; replace them with a real hash before any use outside a local demo.

```bash
mysql -u root -p webnest < db/seed.sql
```

Load order matters: always run `files/webnest_all.sql` first, then `db/seed.sql`.

## Reset

To reset to a clean demo state, re-run the all-in-one script (this drops and recreates the database), then optionally re-run the seed:

```bash
mysql -u root -p < files/webnest_all.sql
mysql -u root -p webnest < db/seed.sql
```

## Tables overview

Created by `files/webnest_all.sql`:

| Table | Purpose |
| --- | --- |
| `plans` | Subscription plans (FREE / STANDARD / PREMIUM) |
| `templates` | Storefront templates |
| `users` | Customers, shop owners, and platform admins (`role`) |
| `stores` | Shops, each owned by a user, with a unique `slug` |
| `store_pages` | Editable pages per store |
| `products` | Products per store |
| `orders` | Customer orders per store |
| `order_items` | Line items per order |
| `favorites` | Customer favourite stores |
| `cart_items` | Customer cart items |
| `product_reviews` | Product reviews |
| `store_reviews` | Store reviews |
| `product_images` | Product images |
| `coupons` | Store coupons |
| `announcements` | Platform announcements |
| `inquiries` | Customer inquiries to stores |
| `inquiry_replies` | Replies to inquiries |
| `audit_logs` | Admin audit log |
| `password_reset_tokens` | Password reset tokens |

Money columns (`products.price`, `orders.total_amount`, `order_items.unit_price`, plan prices) are integer yen. Passwords are stored in `users.password_hash` using the team's `pbkdf2$210000$...` format in the demo data.
