# 🐘 PostgreSQL Demo Project

A complete, production-style PostgreSQL demo with **functions, stored procedures, triggers, views, and seed data** — plus ready-to-run Node.js and Python integrations.

---

## 📁 Project Structure

```
postgresql-demo/
├── sql/
│   ├── 01_schema.sql          # Tables, indexes, constraints
│   ├── 02_functions.sql       # All functions, procedures & triggers
│   ├── 03_seed_data.sql       # Demo data
│   └── 04_example_queries.sql # Ready-to-run SQL examples
├── src/
│   ├── app.js                 # Node.js integration
│   └── app.py                 # Python integration
├── config/
│   └── .env.example           # Environment variables template
├── docker-compose.yml         # PostgreSQL + pgAdmin via Docker
├── package.json
├── requirements.txt
└── README.md
```

---

## 🚀 Quick Start

### Option A — Docker (Recommended, no install needed)

```bash
# 1. Start PostgreSQL + pgAdmin
docker compose up -d

# 2. Wait ~10 seconds for DB to initialize, then connect:
#    Host: localhost  Port: 5432
#    DB: demo_db  User: postgres  Pass: postgres

# pgAdmin UI → http://localhost:5050
#    Email: admin@demo.com  Password: admin
```

> SQL files in `sql/` are **auto-executed** on first container start (alphabetical order).

---

### Option B — Manual PostgreSQL

```bash
# Create database
createdb demo_db

# Run SQL files in order
psql -d demo_db -f sql/01_schema.sql
psql -d demo_db -f sql/02_functions.sql
psql -d demo_db -f sql/03_seed_data.sql

# Try example queries
psql -d demo_db -f sql/04_example_queries.sql
```

---

## 🟢 Node.js

```bash
cp config/.env.example .env    # edit DB credentials if needed
npm install
npm start
```

---

## 🐍 Python

```bash
cp config/.env.example .env    # edit DB credentials if needed
pip install -r requirements.txt
python src/app.py
```

---

## 🗄️ Database Design

### Tables

| Table        | Description                        |
|--------------|------------------------------------|
| `customers`  | Registered customers               |
| `categories` | Product categories                 |
| `products`   | Product catalog with stock         |
| `orders`     | Customer orders with status flow   |
| `order_items`| Line items (subtotal auto-computed)|
| `audit_logs` | Generic audit trail (JSONB diffs)  |

### Order Status Flow

```
pending → confirmed → shipped → delivered
pending → cancelled
confirmed → cancelled
```

---

## ⚙️ Functions Reference

### Customer Functions

| Function | Description |
|---|---|
| `fn_create_customer(first, last, email, phone, address)` | Create customer, returns id |
| `fn_get_customer(id)` | Fetch single customer |
| `fn_search_customers(query)` | Partial-match search |
| `fn_deactivate_customer(id)` | Soft-delete customer |

### Product Functions

| Function | Description |
|---|---|
| `fn_create_product(name, price, stock, ...)` | Create product, returns id |
| `fn_adjust_stock(product_id, delta)` | ±stock with validation |
| `fn_low_stock_products(threshold)` | List products below threshold |
| `fn_search_products(query, category, max_price, in_stock)` | Multi-filter search |

### Order Functions

| Function | Description |
|---|---|
| `fn_create_order(customer_id, notes)` | Create order, returns id |
| `fn_add_order_item(order_id, product_id, qty)` | Add item + deduct stock |
| `fn_update_order_status(order_id, status)` | Status machine transition |
| `fn_recalculate_order_total(order_id)` | Recompute total from items |
| `fn_get_order_detail(order_id)` | Full order with customer + items |
| `fn_customer_order_history(customer_id, limit)` | Paginated history |
| `fn_list_orders(status, limit, offset)` | Paginated order list |

### Report Functions

| Function | Description |
|---|---|
| `fn_sales_summary(from, to)` | Daily revenue + order counts |
| `fn_top_products(limit)` | Best sellers by revenue |
| `fn_customer_ltv()` | Lifetime value per customer |
| `fn_revenue_by_category()` | Revenue share by category |

### Triggers

| Trigger | On | Description |
|---|---|---|
| `trg_customers_updated_at` | UPDATE customers | Auto-sets `updated_at` |
| `trg_products_updated_at` | UPDATE products | Auto-sets `updated_at` |
| `trg_orders_updated_at` | UPDATE orders | Auto-sets `updated_at` |
| `trg_customers_audit` | INSERT/UPDATE/DELETE customers | Writes to `audit_logs` |

### Utility

| Object | Type | Description |
|---|---|---|
| `fn_purge_audit_logs(days)` | Function | Delete old audit rows |
| `vw_db_stats` | View | pg_stat_user_tables summary |

---

## 💡 Example SQL Snippets

```sql
-- Place a full order in one transaction
DO $$
DECLARE v_order INT;
BEGIN
    v_order := fn_create_order(1, 'Gift wrap please');
    PERFORM fn_add_order_item(v_order, 1, 2);
    PERFORM fn_add_order_item(v_order, 6, 1);
    PERFORM fn_update_order_status(v_order, 'confirmed');
END;
$$;

-- Revenue report last 7 days
SELECT * FROM fn_sales_summary(CURRENT_DATE - 7, CURRENT_DATE);

-- Top customers by spend
SELECT full_name, total_orders, total_spent FROM fn_customer_ltv() LIMIT 5;

-- Products running low
SELECT * FROM fn_low_stock_products(15);
```

---

## 🔒 Key Patterns Used

- **CHECK constraints** — price ≥ 0, qty ≥ 0, valid status values
- **GENERATED ALWAYS AS** — `subtotal` auto-calculated from qty × price
- **ON CONFLICT / RETURNING** — safe inserts and ID retrieval
- **JSONB audit trail** — full before/after diff stored per row change
- **Status machine validation** — only legal transitions allowed
- **Stock guard** — cancel order restores stock automatically
- **STABLE functions** — read-only functions marked for query optimization

---

## 🛠️ Reset Database

```bash
# Docker
docker compose down -v && docker compose up -d

# Manual
psql -d demo_db -c "DROP SCHEMA public CASCADE; CREATE SCHEMA public;"
psql -d demo_db -f sql/01_schema.sql
psql -d demo_db -f sql/02_functions.sql
psql -d demo_db -f sql/03_seed_data.sql
```
