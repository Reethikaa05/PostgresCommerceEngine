-- ============================================================
-- PostgreSQL Demo Project - Advanced Features
-- ============================================================

-- ══════════════════════════════════════════════════════════════
-- SECTION 8 ── WINDOW FUNCTIONS
-- ══════════════════════════════════════════════════════════════

-- 8a. Running total revenue per day
CREATE OR REPLACE FUNCTION fn_running_revenue(
    p_from DATE DEFAULT CURRENT_DATE - 30,
    p_to   DATE DEFAULT CURRENT_DATE
)
RETURNS TABLE (
    period         DATE,
    daily_revenue  NUMERIC,
    running_total  NUMERIC,
    order_count    BIGINT
) LANGUAGE sql STABLE AS $$
    WITH daily AS (
        SELECT
            DATE(created_at)    AS period,
            SUM(total_amount)   AS daily_revenue,
            COUNT(*)            AS order_count
        FROM   orders
        WHERE  status NOT IN ('cancelled')
          AND  DATE(created_at) BETWEEN p_from AND p_to
        GROUP  BY DATE(created_at)
    )
    SELECT
        period,
        daily_revenue,
        SUM(daily_revenue) OVER (ORDER BY period ROWS UNBOUNDED PRECEDING) AS running_total,
        order_count
    FROM   daily
    ORDER  BY period;
$$;

-- 8b. Customer rank by spend (dense_rank)
CREATE OR REPLACE FUNCTION fn_customer_rank()
RETURNS TABLE (
    rank         BIGINT,
    customer_id  INT,
    full_name    TEXT,
    total_spent  NUMERIC,
    tier         TEXT
) LANGUAGE sql STABLE AS $$
    WITH ltv AS (
        SELECT
            c.customer_id,
            c.first_name || ' ' || c.last_name AS full_name,
            COALESCE(SUM(o.total_amount), 0)   AS total_spent
        FROM   customers c
        LEFT   JOIN orders o ON o.customer_id = c.customer_id
                            AND o.status NOT IN ('cancelled')
        GROUP  BY c.customer_id, c.first_name, c.last_name
    )
    SELECT
        DENSE_RANK() OVER (ORDER BY total_spent DESC) AS rank,
        customer_id,
        full_name,
        total_spent,
        CASE
            WHEN total_spent >= 200 THEN 'Gold'
            WHEN total_spent >= 100 THEN 'Silver'
            ELSE                         'Bronze'
        END AS tier
    FROM   ltv
    ORDER  BY rank;
$$;

-- 8c. Month-over-month growth
CREATE OR REPLACE FUNCTION fn_mom_growth()
RETURNS TABLE (
    month         TEXT,
    revenue       NUMERIC,
    prev_revenue  NUMERIC,
    growth_pct    NUMERIC
) LANGUAGE sql STABLE AS $$
    WITH monthly AS (
        SELECT
            TO_CHAR(DATE_TRUNC('month', created_at), 'YYYY-MM') AS month,
            SUM(total_amount) AS revenue
        FROM   orders
        WHERE  status NOT IN ('cancelled')
        GROUP  BY DATE_TRUNC('month', created_at)
    )
    SELECT
        month,
        revenue,
        LAG(revenue) OVER (ORDER BY month) AS prev_revenue,
        ROUND(
            (revenue - LAG(revenue) OVER (ORDER BY month))
            / NULLIF(LAG(revenue) OVER (ORDER BY month), 0) * 100,
        2) AS growth_pct
    FROM   monthly
    ORDER  BY month;
$$;

-- 8d. Product sales percentile
CREATE OR REPLACE FUNCTION fn_product_percentile()
RETURNS TABLE (
    product_name VARCHAR,
    revenue      NUMERIC,
    percentile   NUMERIC
) LANGUAGE sql STABLE AS $$
    WITH prod_rev AS (
        SELECT
            p.name,
            SUM(oi.subtotal) AS revenue
        FROM   order_items oi
        JOIN   products p USING (product_id)
        JOIN   orders   o USING (order_id)
        WHERE  o.status NOT IN ('cancelled')
        GROUP  BY p.name
    )
    SELECT
        name AS product_name,
        revenue,
        ROUND(PERCENT_RANK() OVER (ORDER BY revenue) * 100, 1) AS percentile
    FROM   prod_rev
    ORDER  BY revenue DESC;
$$;


-- ══════════════════════════════════════════════════════════════
-- SECTION 9 ── RECURSIVE CTE — CATEGORY HIERARCHY
-- ══════════════════════════════════════════════════════════════

-- First, add parent_id to categories for tree support
ALTER TABLE categories ADD COLUMN IF NOT EXISTS parent_id INT REFERENCES categories(category_id);

-- Insert sub-categories
INSERT INTO categories (name, description, parent_id)
SELECT 'Smartphones',  'Flagship and budget phones',  category_id FROM categories WHERE name = 'Electronics'
ON CONFLICT DO NOTHING;

INSERT INTO categories (name, description, parent_id)
SELECT 'Laptops',      'Portable computers',          category_id FROM categories WHERE name = 'Electronics'
ON CONFLICT DO NOTHING;

INSERT INTO categories (name, description, parent_id)
SELECT 'Audio',        'Headphones and speakers',     category_id FROM categories WHERE name = 'Electronics'
ON CONFLICT DO NOTHING;

-- Recursive function to get full category tree
CREATE OR REPLACE FUNCTION fn_category_tree(p_root_id INT DEFAULT NULL)
RETURNS TABLE (
    category_id   INT,
    name          VARCHAR,
    parent_id     INT,
    depth         INT,
    path          TEXT
) LANGUAGE sql STABLE AS $$
    WITH RECURSIVE tree AS (
        -- Base: root categories (or specific root)
        SELECT category_id, name, parent_id, 0 AS depth, name::TEXT AS path
        FROM   categories
        WHERE  (p_root_id IS NULL AND parent_id IS NULL)
            OR (p_root_id IS NOT NULL AND category_id = p_root_id)

        UNION ALL

        -- Recursive: children
        SELECT c.category_id, c.name, c.parent_id,
               t.depth + 1,
               t.path || ' > ' || c.name
        FROM   categories c
        JOIN   tree t ON t.category_id = c.parent_id
    )
    SELECT * FROM tree ORDER BY path;
$$;


-- ══════════════════════════════════════════════════════════════
-- SECTION 10 ── MATERIALIZED VIEW — DASHBOARD SNAPSHOT
-- ══════════════════════════════════════════════════════════════

CREATE MATERIALIZED VIEW IF NOT EXISTS mv_dashboard AS
SELECT
    -- Revenue metrics
    (SELECT COALESCE(SUM(total_amount), 0)
     FROM orders WHERE status NOT IN ('cancelled'))              AS total_revenue,

    -- Order counts by status
    COUNT(*) FILTER (WHERE status = 'pending')                  AS pending_orders,
    COUNT(*) FILTER (WHERE status = 'confirmed')                AS confirmed_orders,
    COUNT(*) FILTER (WHERE status = 'shipped')                  AS shipped_orders,
    COUNT(*) FILTER (WHERE status = 'delivered')                AS delivered_orders,
    COUNT(*) FILTER (WHERE status = 'cancelled')                AS cancelled_orders,

    -- Today's revenue
    (SELECT COALESCE(SUM(total_amount), 0)
     FROM orders
     WHERE DATE(created_at) = CURRENT_DATE
       AND status NOT IN ('cancelled'))                         AS today_revenue,

    -- Customer counts
    (SELECT COUNT(*) FROM customers WHERE is_active)            AS active_customers,
    (SELECT COUNT(*) FROM customers
     WHERE DATE(created_at) = CURRENT_DATE)                     AS new_customers_today,

    -- Products
    (SELECT COUNT(*) FROM products WHERE is_active)             AS active_products,
    (SELECT COUNT(*) FROM products WHERE stock_qty = 0 AND is_active) AS out_of_stock,

    NOW() AS refreshed_at
FROM orders;

-- Function to refresh the dashboard snapshot
CREATE OR REPLACE FUNCTION fn_refresh_dashboard()
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    REFRESH MATERIALIZED VIEW mv_dashboard;
    RAISE NOTICE 'Dashboard refreshed at %', NOW();
END;
$$;

-- Usage: SELECT * FROM mv_dashboard;
--        SELECT fn_refresh_dashboard();


-- ══════════════════════════════════════════════════════════════
-- SECTION 11 ── JSONB OPERATIONS
-- ══════════════════════════════════════════════════════════════

-- 11a. Get diffs from audit log for a customer
CREATE OR REPLACE FUNCTION fn_customer_audit_trail(p_customer_id INT)
RETURNS TABLE (
    operation   VARCHAR,
    changed_at  TIMESTAMPTZ,
    field       TEXT,
    old_value   TEXT,
    new_value   TEXT
) LANGUAGE sql STABLE AS $$
    SELECT
        al.operation,
        al.changed_at,
        kv.key                      AS field,
        al.old_data ->> kv.key      AS old_value,
        al.new_data ->> kv.key      AS new_value
    FROM   audit_logs al,
           LATERAL jsonb_each_text(COALESCE(al.new_data, al.old_data)) AS kv
    WHERE  al.table_name = 'customers'
      AND  al.record_id  = p_customer_id
    ORDER  BY al.changed_at DESC, kv.key;
$$;

-- 11b. Store flexible product metadata (JSONB column demo)
ALTER TABLE products ADD COLUMN IF NOT EXISTS metadata JSONB DEFAULT '{}';

-- Update with structured metadata
UPDATE products SET metadata = jsonb_build_object(
    'weight_kg',   0.25,
    'color',       'Black',
    'warranty',    '1 year',
    'tags',        '["wireless","audio","premium"]'::jsonb
) WHERE sku = 'ELEC-001';

UPDATE products SET metadata = jsonb_build_object(
    'weight_kg',   1.20,
    'color',       'White',
    'layout',      'TKL',
    'tags',        '["mechanical","rgb","gaming"]'::jsonb
) WHERE sku = 'ELEC-002';

-- Query JSONB fields
CREATE OR REPLACE FUNCTION fn_products_by_tag(p_tag TEXT)
RETURNS TABLE (
    product_id INT,
    name       VARCHAR,
    price      NUMERIC,
    tags       JSONB
) LANGUAGE sql STABLE AS $$
    SELECT product_id, name, price, metadata->'tags' AS tags
    FROM   products
    WHERE  metadata->'tags' ? p_tag
      AND  is_active = TRUE;
$$;

-- Usage: SELECT * FROM fn_products_by_tag('wireless');


-- ══════════════════════════════════════════════════════════════
-- SECTION 12 ── BATCH OPERATIONS PROCEDURE
-- ══════════════════════════════════════════════════════════════

-- 12a. Bulk price update by category with percentage
CREATE OR REPLACE PROCEDURE proc_bulk_price_update(
    p_category_id  INT,
    p_pct_change   NUMERIC   -- e.g. 10 = +10%, -5 = -5%
)
LANGUAGE plpgsql AS $$
DECLARE
    v_count  INT;
    v_name   VARCHAR;
BEGIN
    SELECT name INTO v_name FROM categories WHERE category_id = p_category_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Category % not found', p_category_id;
    END IF;

    UPDATE products
    SET    price = ROUND(price * (1 + p_pct_change / 100.0), 2)
    WHERE  category_id = p_category_id AND is_active;

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RAISE NOTICE 'Updated % products in category "%" by %%.', v_count, v_name, p_pct_change;
END;
$$;

-- Usage: CALL proc_bulk_price_update(1, 5);  -- +5% on all Electronics


-- 12b. Monthly archive procedure (move old orders to archive table)
CREATE TABLE IF NOT EXISTS orders_archive (LIKE orders INCLUDING ALL);

CREATE OR REPLACE PROCEDURE proc_archive_old_orders(p_months INT DEFAULT 12)
LANGUAGE plpgsql AS $$
DECLARE
    v_count INT;
BEGIN
    -- Move delivered/cancelled orders older than p_months
    WITH moved AS (
        DELETE FROM orders
        WHERE  status IN ('delivered', 'cancelled')
          AND  created_at < NOW() - (p_months || ' months')::INTERVAL
        RETURNING *
    )
    INSERT INTO orders_archive SELECT * FROM moved;

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RAISE NOTICE 'Archived % orders older than % months.', v_count, p_months;
END;
$$;

-- Usage: CALL proc_archive_old_orders(6);
